--!strict
-- The black market on the phone: buy and use items for dirty cash (catalog in Market/Items,
-- prices in Market/Pricing, tunables in Config.Market). Items live in the player's save, under
-- inventory (item id -> count). Nothing from the client is trusted: every request is checked
-- here (types, item, quantity, balance, cooldowns, ownership) and charged through EconomyService.
--
-- What the items do:
--   scanner      owners get every patrol car's position and PoliceState on the GPS
--                ("ScannerUpdate", only ever sent to players who own one)
--   plates       HeatService.clear, refused while a patrol watches, tails or chases the player;
--                the player's car gets FakePlates, which halves later evidence about it
--   compartment  JobService.getCargoRisk is 0 while the player drives their own car
--   disguise     HeatService.boostDecay for a few minutes; DisguiseUntil (server time) on the
--                player for the phone's countdown, which also cuts what witnesses can say
--   jerrycan     burns the player's own car (VehicleService.burn) and wipes the evidence about
--                it; adds heat, and anyone around is a witness to the fire
--   burner       wipes witness and informant evidence, the run-pattern evidence and the phone's
--                run history (and any contact who hasn't talked yet loses the number)
--
-- The fence buys the stolen goods item payments hand out (Market/Goods, GoodsService) for dirty
-- cash. It pays less for hot goods and for kinds it's been sold a lot of lately, spots fakes only
-- when they're sold, and won't deal while the police are on the player.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Items = require(script.Parent.Parent.Market.Items)
local Goods = require(script.Parent.Parent.Market.Goods)
local GoodsService = require(script.Parent.GoodsService)
local Pricing = require(script.Parent.Parent.Market.Pricing)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local VehicleService = require(script.Parent.VehicleService)
local WitnessService = require(script.Parent.WitnessService)

local MARKET = Config.Market
-- the fence's offers drift down the way market prices drift up (Market/Pricing's drift rules)
local FENCE_DRIFT: Pricing.Config = {
	DriftPerPurchase = Config.Fence.DriftPerSale,
	MaxDrift = Config.Fence.MaxDrift,
	DriftHalfLifeSeconds = Config.Fence.DriftHalfLifeSeconds,
	HeatPremium = 0,
	RoundTo = Config.Fence.RoundTo,
}

export type ItemView = {
	id: string,
	name: string,
	blurb: string,
	kind: Items.Kind,
	icon: string,
	color: Color3,
	-- one unit for this player right now
	price: number,
	-- the price with no drift and no heat
	basePrice: number,
	owned: number,
	maxOwned: number,
}

-- goods as the player sees them: clean and fake units look the same
export type GoodsView = {
	id: string,
	name: string,
	icon: string,
	color: Color3,
	variant: "clean" | "hot",
	count: number,
	-- what the fence pays for one right now (as if clean, for clean-looking units)
	offer: number,
}

export type SaleResult = { sold: number, paid: number, fakes: number }

export type MarketView = {
	items: { ItemView },
	goods: { GoodsView },
	cash: number,
	-- server time the disguise wears off (0 when not wearing one)
	disguiseUntil: number,
}

export type PatrolBlip = { position: Vector3, state: string }

local MarketService = {}

-- server-wide price drift per item, as of `at` (os.clock)
local drift: { [string]: { value: number, at: number } } = {}
local lastBuy: { [Player]: number } = {}
local lastUse: { [Player]: number } = {}
local lastSale: { [Player]: number } = {}
-- what's been sold to the fence lately, per kind of goods (lowers its offers)
local fenceDrift: { [string]: { value: number, at: number } } = {}

local scannerUpdate = Remotes.event("ScannerUpdate")

local function driftOf(id: string): number
	local entry = drift[id]
	if not entry then
		return 0
	end
	local now = os.clock()
	entry.value = Pricing.decay(entry.value, now - entry.at, MARKET)
	entry.at = now
	return entry.value
end

local function heatFraction(player: Player): number
	return HeatService.getHeat(player) / Config.Heat.Max
end

local function owned(player: Player, id: string): number
	local data = PlayerDataService.get(player)
	return if data then data.inventory[id] or 0 else 0
end

local function isWholeNumber(value: unknown, min: number, max: number): boolean
	return typeof(value) == "number" and value == value and value % 1 == 0 and value >= min and value <= max
end

-- One unit of `id` for this player right now (nil for an unknown item).
function MarketService.priceFor(player: Player, id: string, quantity: number?): number?
	local item = Items.get(id)
	if not item then
		return nil
	end
	return Pricing.total(item.price, driftOf(id), heatFraction(player), quantity or 1, MARKET)
end

local function fenceDriftOf(id: string): number
	local entry = fenceDrift[id]
	if not entry then
		return 0
	end
	local now = os.clock()
	entry.value = Pricing.decay(entry.value, now - entry.at, FENCE_DRIFT)
	entry.at = now
	return entry.value
end

-- The player's goods, grouped as they see them, with the fence's current offers.
local function goodsView(player: Player): { GoodsView }
	local out = {}
	for _, good in Goods.List do
		local drift = fenceDriftOf(good.id)
		local looksClean = GoodsService.count(player, Goods.key(good.id, "clean")) + GoodsService.count(player, Goods.key(good.id, "fake"))
		local hot = GoodsService.count(player, Goods.key(good.id, "hot"))
		for _, entry in { { "clean", looksClean }, { "hot", hot } } do
			local variant, count = entry[1] :: "clean" | "hot", entry[2] :: number
			if count > 0 then
				table.insert(out, {
					id = good.id,
					name = good.name,
					icon = good.icon,
					color = good.color,
					variant = variant,
					count = count,
					offer = Goods.offer(good, variant, drift),
				})
			end
		end
	end
	return out
end

function MarketService.view(player: Player): MarketView
	local items = {}
	for _, item in Items.List do
		table.insert(items, {
			id = item.id,
			name = item.name,
			blurb = item.blurb,
			kind = item.kind,
			icon = item.icon,
			color = item.color,
			price = MarketService.priceFor(player, item.id) :: number,
			basePrice = item.price,
			owned = owned(player, item.id),
			maxOwned = item.maxOwned,
		})
	end
	return {
		items = items,
		goods = goodsView(player),
		cash = EconomyService.balance(player, "dirty"),
		disguiseUntil = (player:GetAttribute("DisguiseUntil") :: number?) or 0,
	}
end

-- Buys `quantity` of `id`. `maxTotal`, if given, is the most the player agreed to pay (the price
-- they saw); a price that has drifted past it is refused rather than charged.
function MarketService.buy(player: Player, id: unknown, quantity: unknown, maxTotal: unknown): (boolean, string?)
	local item = Items.get(id)
	if not item then
		return false, "Unknown item"
	end
	local count = if quantity == nil then 1 else quantity
	if not isWholeNumber(count, 1, MARKET.MaxQuantity) then
		return false, "Bad quantity"
	end
	if maxTotal ~= nil and not (typeof(maxTotal) == "number" and maxTotal == maxTotal) then
		return false, "Bad request"
	end
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	local now = os.clock()
	if now - (lastBuy[player] or -math.huge) < MARKET.BuyCooldown then
		return false, "Slow down"
	end
	local n = count :: number
	local have = data.inventory[item.id] or 0
	if have + n > item.maxOwned then
		return false, if item.maxOwned == 1 then "You already have one" else `You can carry {item.maxOwned} at most`
	end
	local total = Pricing.total(item.price, driftOf(item.id), heatFraction(player), n, MARKET)
	if maxTotal ~= nil and total > (maxTotal :: number) then
		return false, "The price went up. Check it again."
	end
	if not EconomyService.spend(player, "dirty", total, "market") then
		return false, "Not enough dirty cash"
	end
	lastBuy[player] = now
	data.inventory[item.id] = have + n
	drift[item.id] = { value = Pricing.bump(driftOf(item.id), n, MARKET), at = os.clock() }
	return true, nil
end

-- Whether a patrol is watching, tailing or chasing the player (PoliceService keeps
-- PoliceAttention current; a wanted player has pursuers on them).
local function policeOnPlayer(player: Player): boolean
	local attention = player:GetAttribute("PoliceAttention")
	return HeatService.isWanted(player) or (typeof(attention) == "string" and attention ~= "")
end

local function disguiseActive(player: Player): boolean
	return HeatService.getDecayMultiplier(player) > 1
end

-- Spends one of `id`. Only "use" items can be used.
function MarketService.use(player: Player, id: unknown): (boolean, string?)
	local item = Items.get(id)
	if not item then
		return false, "Unknown item"
	end
	if not Items.isUsable(item) then
		return false, if item.kind == "upgrade" then "It's already fitted to your car" else "It's always on"
	end
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	if (data.inventory[item.id] or 0) < 1 then
		return false, "You don't have any"
	end
	local now = os.clock()
	if now - (lastUse[player] or -math.huge) < MARKET.UseCooldown then
		return false, "Slow down"
	end

	if item.id == "plates" then
		if policeOnPlayer(player) then
			return false, "Not with the police on you"
		end
		if HeatService.getHeat(player) < 1 then
			return false, "You have no heat to clear"
		end
		HeatService.clear(player)
		-- the plates stay on the car: whatever's recorded about it from now on counts for half
		local car = VehicleService.getPlayerCar(player)
		if car then
			car:SetAttribute("FakePlates", true)
		end
	elseif item.id == "disguise" then
		if disguiseActive(player) then
			return false, "You're already in disguise"
		end
		local cfg = MARKET.Items.disguise
		HeatService.boostDecay(player, cfg.DecayMultiplier, cfg.Seconds)
		player:SetAttribute("DisguiseUntil", workspace:GetServerTimeNow() + cfg.Seconds)
		task.delay(cfg.Seconds, function()
			if player.Parent and not disguiseActive(player) then
				player:SetAttribute("DisguiseUntil", nil)
			end
		end)
	elseif item.id == "jerrycan" then
		local cfg = MARKET.Items.jerrycan
		local car = VehicleService.getPlayerCar(player)
		local chassis = car and car.PrimaryPart
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not car or not chassis or car:GetAttribute("Burning") == true then
			return false, "You don't have a car to burn"
		end
		if VehicleService.getOccupiedCar(player) then
			return false, "Get out of the car first"
		end
		if not root or (root.Position - chassis.Position).Magnitude > cfg.Reach then
			return false, "Get closer to your car"
		end
		if player:GetAttribute("CargoInBoot") == true then
			return false, "Not with the cargo in the boot"
		end
		local position = chassis.Position
		local key = VehicleService.burn(player, cfg.BurnSeconds)
		if key then
			EvidenceService.remove(player, function(piece)
				return piece.car == key
			end)
		end
		HeatService.add(player, cfg.Heat)
		WitnessService.saw(player, "arson", position)
	elseif item.id == "burner" then
		if JobService.isOnJob(player) then
			return false, "Finish the job first"
		end
		local removed = EvidenceService.remove(player, function(piece)
			return piece.kind == "informant" or piece.kind == "samePlace" or string.sub(piece.kind, 1, 8) == "witness:"
		end)
		local forgotten = WitnessService.forgetInformants(player)
		if removed <= 0 and forgotten == 0 and #data.runs == 0 then
			return false, "Your phone is already clean"
		end
		table.clear(data.runs)
	else
		return false, "Can't use that"
	end

	lastUse[player] = now
	local count = data.inventory[item.id] - 1
	data.inventory[item.id] = if count > 0 then count else nil
	return true, nil
end

-- Sells `quantity` (default all) of the player's goods of one kind to the fence. "clean" sells the
-- clean-looking units, fakes first: the fence spots those and pays next to nothing for them.
function MarketService.sell(player: Player, id: unknown, variant: unknown, quantity: unknown): (boolean, SaleResult | string)
	local good = Goods.get(id)
	if not good or (variant ~= "clean" and variant ~= "hot") then
		return false, "Bad request"
	end
	if quantity ~= nil and not isWholeNumber(quantity, 1, 1000) then
		return false, "Bad quantity"
	end
	if not PlayerDataService.get(player) then
		return false, "Still loading your save"
	end
	if policeOnPlayer(player) then
		return false, "The fence won't deal with the police on you"
	end
	local now = os.clock()
	if now - (lastSale[player] or -math.huge) < Config.Fence.SellCooldown then
		return false, "Slow down"
	end
	local keys = if variant == "hot" then { Goods.key(good.id, "hot") } else { Goods.key(good.id, "fake"), Goods.key(good.id, "clean") }
	local want = (quantity :: number?) or math.huge
	local sold, paid, fakes = 0, 0, 0
	for _, key in keys do
		local _, keyVariant = Goods.parse(key)
		while sold < want and GoodsService.count(player, key) > 0 do
			-- each unit sold lowers the next offer
			local offer = Goods.offer(good, keyVariant, fenceDriftOf(good.id))
			GoodsService.take(player, key, 1)
			paid += offer
			sold += 1
			fakes += if keyVariant == "fake" then 1 else 0
			fenceDrift[good.id] = { value = Pricing.bump(fenceDriftOf(good.id), 1, FENCE_DRIFT), at = os.clock() }
		end
	end
	if sold == 0 then
		return false, "You don't have any"
	end
	lastSale[player] = now
	EconomyService.grant(player, "dirty", paid, "fence")
	return true, { sold = sold, paid = paid, fakes = fakes }
end

-- The hidden compartment covers cargo while the player drives the car it's fitted to.
local function compartmentCovers(player: Player): boolean
	if owned(player, "compartment") < 1 then
		return false
	end
	local car = VehicleService.getPlayerCar(player)
	return car ~= nil and VehicleService.getOccupiedCar(player) == car
end

-- What a scanner shows: every patrol car's position and state.
local function patrolBlips(): { PatrolBlip }
	local blips = {}
	for _, chassis in CollectionService:GetTagged(Config.Tags.Patrol) do
		local car = chassis.Parent
		if chassis:IsA("BasePart") and car and car:IsA("Model") then
			table.insert(blips, {
				position = chassis.Position,
				state = (car:GetAttribute("PoliceState") :: string?) or "Patrolling",
			})
		end
	end
	return blips
end

function MarketService.init()
	JobService.addCargoCover(compartmentCovers)

	Remotes.func("GetMarket").OnServerInvoke = function(player: Player)
		return MarketService.view(player)
	end
	Remotes.func("BuyItem").OnServerInvoke = function(player: Player, id: unknown, quantity: unknown, maxTotal: unknown)
		return MarketService.buy(player, id, quantity, maxTotal)
	end
	Remotes.func("UseItem").OnServerInvoke = function(player: Player, id: unknown)
		return MarketService.use(player, id)
	end
	Remotes.func("SellGoods").OnServerInvoke = function(player: Player, id: unknown, variant: unknown, quantity: unknown)
		return MarketService.sell(player, id, variant, quantity)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastBuy[player] = nil
		lastUse[player] = nil
		lastSale[player] = nil
	end)

	-- the scanner feed, and the compartment marked on the cars it's fitted to
	task.spawn(function()
		while true do
			task.wait(MARKET.ScannerInterval)
			local blips: { PatrolBlip }? = nil
			for _, player in Players:GetPlayers() do
				if owned(player, "scanner") > 0 then
					blips = blips or patrolBlips()
					scannerUpdate:FireClient(player, blips)
				end
				local car = VehicleService.getPlayerCar(player)
				if car then
					local fitted = owned(player, "compartment") > 0
					if car:GetAttribute("HiddenCompartment") ~= fitted then
						car:SetAttribute("HiddenCompartment", fitted)
					end
				end
			end
		end
	end)
end

-- Studio test hooks (see Tools.ServerTests). debugReset forgets the player's cooldowns, and
-- with `prices` every item's drift too.
function MarketService.debugReset(player: Player, prices: boolean?)
	lastBuy[player] = nil
	lastUse[player] = nil
	lastSale[player] = nil
	if prices then
		table.clear(drift)
		table.clear(fenceDrift)
	end
end

function MarketService.debugDrift(id: string): number
	return driftOf(id)
end

-- What the scanner would send this player (nil if they don't own one).
function MarketService.debugScanner(player: Player): { PatrolBlip }?
	return if owned(player, "scanner") > 0 then patrolBlips() else nil
end

function MarketService.debugCovered(player: Player): boolean
	return compartmentCovers(player)
end

return MarketService
