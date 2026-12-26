--!strict
-- The black market on the phone: buy and use items for dirty cash (catalog in Market/Items,
-- prices in Market/Pricing, tunables in Config.Market). Items live in the player's save, under
-- inventory (item id -> count). Nothing from the client is trusted: every request is checked
-- here (types, item, quantity, balance, cooldowns, ownership) and charged through EconomyService.
--
-- Buying pays for an order; the goods are picked up in person. Each order waits with the vendor
-- nearest the player when they ordered (NPCs at the map's VendorSpot parts, with a Collect
-- prompt), saved in the player's orders until collected. Only then do they reach the inventory.
--
-- What the items do:
--   scanner      owners get every patrol car's position and PoliceState on the GPS
--                ("ScannerUpdate", only ever sent to players who own one, or are a heist's lookout)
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
-- Vendor trust (v0.4): the player picks which vendor an order waits with (nearest by default).
-- Each vendor has a hidden reliability (Market/Vendors): a pickup can come up short, hand over
-- duds (kept in the inventory as "<item>:dud@<vendor>", counted like the real thing until
-- used, when they do nothing), or the vendor doesn't show for a while. The Market app shows a
-- street rumor about each vendor and the player's own history with them (Data.vendorTrust).
-- In person, the vendor says something as the player walks up, and a vendor about to short them
-- or hand over duds usually looks jumpy (Vendors.nervous). Each pickup is settled when the player
-- first comes by and stays so for a while, so walking away only helps if they come back later.
-- One vendor is an outright scammer: now and then they take the money and run, everything
-- waiting with them is lost, and they're gone for that player for a while (Config.VendorTrust).
-- Getting money back: a short pickup or a dud leaves the player a claim on that vendor (what the
-- missing or dud units cost). Confronting the vendor in person ("Demand your money", a second
-- prompt shown only to players with a claim there: the RefundAt attribute lists the vendors)
-- settles it: paid back, refused, or refused with a scene (Vendors.refund).
--
-- The fence buys the stolen goods item payments hand out (Market/Goods, GoodsService) for dirty
-- cash. It pays less for hot goods and for kinds it's been sold a lot of lately, spots fakes only
-- when they're sold, and won't deal while the police are on the player.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local Items = require(script.Parent.Parent.Market.Items)
local Goods = require(script.Parent.Parent.Market.Goods)
local GoodsService = require(script.Parent.GoodsService)
local Pricing = require(script.Parent.Parent.Market.Pricing)
local Vendors = require(script.Parent.Parent.Market.Vendors)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local PvpService = require(script.Parent.PvpService)
local SettingsService = require(script.Parent.SettingsService)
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
	-- paid for, waiting with a vendor
	ordered: number,
	maxOwned: number,
	-- the rank it takes to buy it, if the player isn't there yet
	needsRank: string?,
}

-- an order waiting to be collected: what, how many, and where (the vendor and their position)
export type OrderView = { item: string, name: string, count: number, vendor: string, position: Vector3? }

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

-- a vendor as the player sees them: where, what the street says, and how it's gone for them
export type VendorView = { name: string, position: Vector3, rumor: string, history: string, nearest: boolean }

export type MarketView = {
	items: { ItemView },
	orders: { OrderView },
	vendors: { VendorView },
	goods: { GoodsView },
	cash: number,
	-- server time the disguise wears off (0 when not wearing one)
	-- where guns are sold (GunShopService), if it's there
	guns: Vector3?,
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
-- whether the street's rumor about each vendor is true, this server
local rumorHonest: { [string]: boolean } = {}
-- vendors not showing up for a player until a time (os.time), after a no-show
local absentUntil: { [Player]: { [string]: number } } = {}
-- the scammer gone from a player until a time (os.time), after running off with their money
local goneUntil: { [Player]: { [string]: number } } = {}
-- what each vendor owes the player (dirty cash), until `expires` (os.time); and when each last
-- made a scene at them (no more complaints there until the claim time has passed)
local claims: { [Player]: { [string]: { amount: number, expires: number } } } = {}
local sceneUntil: { [Player]: { [string]: number } } = {}
-- the tests fix how the next complaint goes ("refund", "refuse", "scene")
local refundOverride: { [Player]: string } = {}
local rng = Random.new()
-- the tests fix how the next pickup goes ("full", "short", "dud", "noShow")
local outcomeOverride: { [Player]: string } = {}
-- how a pickup at each vendor will go, settled when the player first comes by: random numbers for
-- the visit (a no-show), for each item, and for the tell; until `expires` (os.time). `said`: when
-- the vendor last spoke to them (os.clock)
type Plan = { expires: number, visit: { number }, items: { [string]: { number } }, tell: number, line: number, scam: number, said: number? }
local plans: { [Player]: { [string]: Plan } } = {}
local vendorModels: { [string]: Model } = {}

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

-- The inventory keys for duds of `id` (one per vendor that sold them).
local function dudKeys(inventory: { [string]: number }, id: string): { string }
	local keys = {}
	local prefix = `{id}:dud@`
	for key in inventory do
		if string.sub(key, 1, #prefix) == prefix then
			table.insert(keys, key)
		end
	end
	return keys
end

-- How many of `id` the player holds, duds included (they can't tell them apart).
local function owned(player: Player, id: string): number
	local data = PlayerDataService.get(player)
	if not data then
		return 0
	end
	local count = data.inventory[id] or 0
	for _, key in dudKeys(data.inventory, id) do
		count += data.inventory[key]
	end
	return count
end

local function trustRecord(player: Player, vendorName: string): Vendors.Record?
	local data = PlayerDataService.get(player)
	if not data then
		return nil
	end
	local record = data.vendorTrust[vendorName]
	if not record then
		record = { orders = 0, shorted = 0, duds = 0, noShows = 0, at = 0 }
		data.vendorTrust[vendorName] = record
	end
	return record
end

-- How many of `id` the player has paid for and not collected yet.
local function ordered(player: Player, id: string): number
	local data = PlayerDataService.get(player)
	local count = 0
	for _, order in if data then data.orders else {} do
		count += if order.item == id then order.count else 0
	end
	return count
end

local function vendorSpots(): { BasePart }
	local spots = {}
	for _, spot in CollectionService:GetTagged(Config.Tags.Vendor) do
		if spot:IsA("BasePart") then
			table.insert(spots, spot)
		end
	end
	return spots
end

local function vendorNamed(name: string): BasePart?
	for _, spot in vendorSpots() do
		if spot.Name == name then
			return spot
		end
	end
	return nil
end

-- The vendor nearest the player (any vendor if they have no character), or nil if the map has
-- none.
local function nearestVendor(player: Player): BasePart?
	local character = player.Character
	local position = if character then character:GetPivot().Position else Vector3.zero
	local best, bestDistance = nil, math.huge
	for _, spot in vendorSpots() do
		local distance = (spot.Position - position).Magnitude
		local gone = goneUntil[player] and goneUntil[player][spot.Name]
		if distance < bestDistance and not (gone and os.time() < gone) then
			best, bestDistance = spot, distance
		end
	end
	return best
end

local function planFor(player: Player, vendorName: string): Plan
	local mine = plans[player] or {}
	plans[player] = mine
	local plan = mine[vendorName]
	if not plan or os.time() >= plan.expires then
		plan = {
			expires = os.time() + Config.VendorTrust.NoShowSeconds,
			visit = { rng:NextNumber(), rng:NextNumber() },
			items = {},
			tell = rng:NextNumber(),
			line = rng:NextNumber(),
			scam = rng:NextNumber(),
		}
		mine[vendorName] = plan
	end
	return plan
end

local function itemRolls(plan: Plan, item: string): { number }
	local rolls = plan.items[item] or { rng:NextNumber(), rng:NextNumber() }
	plan.items[item] = rolls
	return rolls
end

-- whether the scammer is about to take the money and run on this pickup
local function scamPlanned(player: Player, vendorName: string): boolean
	local override = outcomeOverride[player]
	if override then
		return override == "scam"
	end
	return planFor(player, vendorName).scam < Vendors.scamChance(vendorName)
end

-- Whether a vendor has run off from the player (after a scam), and is still gone.
local function goneFrom(player: Player, vendorName: string): boolean
	local away = goneUntil[player] and goneUntil[player][vendorName]
	return away ~= nil and os.time() < away
end

-- How the player's pickup at a vendor will go: whether the vendor doesn't show, and whether any
-- of it comes up short or dud (or worse).
local function planned(player: Player, vendorName: string): (boolean, boolean)
	if scamPlanned(player, vendorName) then
		return false, true
	end
	local override = outcomeOverride[player]
	if override then
		return override == "noShow", override ~= "full"
	end
	local data = PlayerDataService.get(player)
	local plan = planFor(player, vendorName)
	local reliability = Vendors.reliability(vendorName)
	if (Vendors.roll(reliability, 1, true, plan.visit[1], plan.visit[2])) == "noShow" then
		return true, true
	end
	for _, order in if data then data.orders else {} do
		if order.vendor == vendorName then
			local item = Items.get(order.item)
			local rolls = itemRolls(plan, order.item)
			local result = Vendors.roll(reliability, order.count, item ~= nil and Items.isUsable(item), rolls[1], rolls[2])
			if result == "short" or result == "dud" then
				return false, true
			end
		end
	end
	return false, false
end

-- What the vendor says as the player walks up, and whether they look jumpy.
local function tellFor(player: Player, vendorName: string): (string, boolean)
	local noShow, bad = planned(player, vendorName)
	local plan = planFor(player, vendorName)
	if noShow then
		return Vendors.line("away", plan.line), false
	end
	local nervous = Vendors.nervous(Vendors.reliability(vendorName), bad, plan.tell)
	return Vendors.line(if nervous then "nervous" else "calm", plan.line), nervous
end

-- The player's live claims, as the RefundAt attribute the client shows prompts by.
local function showClaims(player: Player)
	local names = {}
	for name, claim in claims[player] or {} do
		if os.time() < claim.expires then
			table.insert(names, name)
		end
	end
	table.sort(names)
	player:SetAttribute("RefundAt", if #names > 0 then table.concat(names, "|") else nil)
end

-- What `vendorName` owes the player now (0 for nothing).
local function owed(player: Player, vendorName: string): number
	local claim = claims[player] and claims[player][vendorName]
	return if claim and os.time() < claim.expires then claim.amount else 0
end

-- Adds to what a vendor owes the player for a short pickup or a dud.
local function addClaim(player: Player, vendorName: string, amount: number)
	if amount <= 0 or goneFrom(player, vendorName) then
		return
	end
	claims[player] = claims[player] or {}
	claims[player][vendorName] = {
		amount = owed(player, vendorName) + math.floor(amount + 0.5),
		expires = os.time() + Config.VendorTrust.Refund.ClaimSeconds,
	}
	showClaims(player)
end

-- What one unit of an order cost the player (what they paid, or the item's base price for
-- orders saved before that was kept).
local function unitPaid(order: { item: string, count: number, paid: number? }): number
	if order.paid and order.count > 0 then
		return order.paid / order.count
	end
	local item = Items.get(order.item)
	return if item then item.price else 0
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
		for _, variant: "clean" | "hot" in { "clean" :: "clean", "hot" :: "hot" } do
			-- (skimmed units can be worth different amounts: it says what they come to on average, with
			-- fakes at what they look like)
			local count, worth = 0, 0
			for _, key in GoodsService.keys(player, good.id, variant) do
				local n = GoodsService.count(player, key)
				local _, _, each = Goods.parse(key)
				count += n
				worth += Goods.offer(good, variant, drift, each) * n
			end
			if count > 0 then
				table.insert(out, {
					id = good.id,
					name = good.name,
					icon = good.icon,
					color = good.color,
					variant = variant,
					count = count,
					offer = math.floor(worth / count / Config.Fence.RoundTo + 0.5) * Config.Fence.RoundTo,
				})
			end
		end
	end
	return out
end

local function rankName(id: string): string
	for _, rank in Config.Progression.Ranks do
		if rank.Id == id then
			return rank.Name
		end
	end
	return id
end

-- Where guns are sold, if it's standing.
local function gunCounter(): Vector3?
	for _, counter in CollectionService:GetTagged(Config.Tags.GunCounter) do
		if counter:IsA("BasePart") and counter:IsDescendantOf(workspace) then
			return counter.Position
		end
	end
	return nil
end

function MarketService.view(player: Player): MarketView
	local items = {}
	for _, item in Items.List do
		if item.shop then
			continue
		end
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
			ordered = ordered(player, item.id),
			maxOwned = item.maxOwned,
			needsRank = if item.rank and not ProgressionService.hasRank(player, item.rank) then rankName(item.rank) else nil,
		})
	end
	local orders = {}
	local data = PlayerDataService.get(player)
	for _, order in if data then data.orders else {} do
		local item = Items.get(order.item)
		local spot = vendorNamed(order.vendor)
		table.insert(orders, {
			item = order.item,
			name = if item then item.name else order.item,
			count = order.count,
			vendor = order.vendor,
			position = if spot then spot.Position else nil,
		})
	end
	local vendors = {}
	local nearest = nearestVendor(player)
	for _, spot in vendorSpots() do
		local record = if data then data.vendorTrust[spot.Name] else nil
		table.insert(vendors, {
			name = spot.Name,
			position = spot.Position,
			rumor = Vendors.rumor(Vendors.reliability(spot.Name), rumorHonest[spot.Name] ~= false, Vendors.scamChance(spot.Name) > 0),
			history = if goneFrom(player, spot.Name)
				then "Gone. Nobody's seen them since they ran off with your money."
				elseif owed(player, spot.Name) > 0 then `{Vendors.historyText(record)} · they owe you ${owed(player, spot.Name)}`
				else Vendors.historyText(record),
			nearest = spot == nearest,
		})
	end
	return {
		items = items,
		orders = orders,
		vendors = vendors,
		goods = goodsView(player),
		cash = EconomyService.balance(player, "dirty"),
		guns = gunCounter(),
		disguiseUntil = (player:GetAttribute("DisguiseUntil") :: number?) or 0,
	}
end

-- Buys `quantity` of `id`: pays for an order to collect from `vendorName` (a vendor's name; the
-- nearest vendor if it's not one). `maxTotal`, if given, is the most the player agreed to pay
-- (the price they saw); a price that has drifted past it is refused rather than charged. Returns
-- true and the vendor's name, or false and why not.
function MarketService.buy(player: Player, id: unknown, quantity: unknown, maxTotal: unknown, vendorName: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	local item = Items.get(id)
	if not item then
		return false, "Unknown item"
	end
	if item.shop then
		return false, `Guns are sold at {Config.GunShop.Name} in Slackwater`
	end
	if item.rank and not ProgressionService.hasRank(player, item.rank) then
		return false, `They only sell that to a {rankName(item.rank)}`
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
	local have = owned(player, item.id) + ordered(player, item.id)
	if have + n > item.maxOwned then
		return false, if item.maxOwned == 1 then "You already have one" else `You can carry {item.maxOwned} at most`
	end
	local total = Pricing.total(item.price, driftOf(item.id), heatFraction(player), n, MARKET)
	if maxTotal ~= nil and total > (maxTotal :: number) then
		return false, "The price went up. Check it again."
	end
	local vendor = (if typeof(vendorName) == "string" then vendorNamed(vendorName) else nil) or nearestVendor(player)
	if not vendor then
		return false, "Nobody's selling right now"
	end
	if goneFrom(player, vendor.Name) then
		return false, "They're gone. Nobody's seen them since."
	end
	if not EconomyService.spend(player, "dirty", total, "market") then
		return false, "Not enough dirty cash"
	end
	lastBuy[player] = now
	-- one order per item and vendor: more of the same adds to it
	local merged = false
	for _, order in data.orders do
		if order.item == item.id and order.vendor == vendor.Name then
			order.paid = unitPaid(order) * order.count + total
			order.count += n
			merged = true
		end
	end
	if not merged then
		table.insert(data.orders, { item = item.id, count = n, vendor = vendor.Name, at = os.time(), paid = total })
	end
	drift[item.id] = { value = Pricing.bump(driftOf(item.id), n, MARKET), at = os.clock() }
	return true, vendor.Name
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
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	local item = Items.get(id)
	if not item then
		return false, "Unknown item"
	end
	if not Items.isUsable(item) then
		return false, if item.kind == "upgrade" then "It's already fitted to your car" elseif item.kind == "gear" then "It's in your backpack" elseif item.kind == "gadget" then "Use it at the wheel of a car" else "It's always on"
	end
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	if owned(player, item.id) < 1 then
		return false, "You don't have any"
	end
	local now = os.clock()
	if now - (lastUse[player] or -math.huge) < MARKET.UseCooldown then
		return false, "Slow down"
	end
	-- a dud from a shady vendor does nothing, and it's used up all the same (the more of the
	-- player's units are duds, the likelier this one is)
	local duds = dudKeys(data.inventory, item.id)
	if #duds > 0 then
		local dudCount = 0
		for _, key in duds do
			dudCount += data.inventory[key]
		end
		if rng:NextNumber() < dudCount / owned(player, item.id) then
			local key = duds[rng:NextInteger(1, #duds)]
			local left = data.inventory[key] - 1
			data.inventory[key] = if left > 0 then left else nil
			local from = string.match(key, "@(.+)$") or "the vendor"
			local record = trustRecord(player, from)
			if record then
				record.duds += 1
			end
			addClaim(player, from, item.price)
			lastUse[player] = now
			Analytics.event(player, "DudUsed", 1, { item.id, from })
			return false, `Junk. The {string.lower(item.name)} from {from} {if item.id == "plates" then "don't" else "doesn't"} work.`
		end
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
		for _, car in VehicleService.getPlayerVehicles(player) do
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
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		-- whichever of their vehicles they're standing by (their car, or their boat or plane)
		local car = if root then VehicleService.nearestOwnVehicle(player, root.Position, math.huge) else nil
		local chassis = car and car.PrimaryPart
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
		local key = VehicleService.burn(player, cfg.BurnSeconds, car)
		if key then
			EvidenceService.remove(player, function(piece)
				return piece.car == key
			end)
		end
		HeatService.add(player, cfg.Heat)
		WitnessService.saw(player, "arson", position)
	elseif item.id == "vest" then
		local ok, why = PvpService.wearVest(player)
		if not ok then
			return false, why
		end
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
	Analytics.event(player, "ItemUsed", 1, { item.id })
	return true, nil
end

-- Sells `quantity` (default all) of the player's goods of one kind to the fence. "clean" sells the
-- clean-looking units, fakes first: the fence spots those and pays next to nothing for them.
function MarketService.sell(player: Player, id: unknown, variant: unknown, quantity: unknown): (boolean, SaleResult | string)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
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
	local keys = GoodsService.keys(player, good.id, variant :: any)
	local want = (quantity :: number?) or math.huge
	local sold, paid, fakes = 0, 0, 0
	for _, key in keys do
		local _, keyVariant, worth = Goods.parse(key)
		while sold < want and GoodsService.count(player, key) > 0 do
			-- each unit sold lowers the next offer
			local offer = Goods.offer(good, keyVariant, fenceDriftOf(good.id), worth)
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

-- What Hester gives for everything the player's carrying, in one go (SlackwaterService): the fence's price
-- times Config.Slackwater.Pawn.Scale. `sell` takes it; otherwise it's a quote, with any fakes at what they
-- look like.
local function pawnAll(player: Player, sell: boolean): SaleResult
	local scale = Config.Slackwater.Pawn.Scale
	local sold, paid, fakes = 0, 0, 0
	for _, good in Goods.List do
		local drift = fenceDriftOf(good.id)
		for _, variant: "clean" | "hot" in { "clean" :: "clean", "hot" :: "hot" } do
			for _, key in GoodsService.keys(player, good.id, variant) do
				local _, is, worth = Goods.parse(key)
				for _ = 1, GoodsService.count(player, key) do
					if sell then
						GoodsService.take(player, key, 1)
						fakes += if is == "fake" then 1 else 0
					end
					paid += Goods.offer(good, if sell then is else variant, drift, worth) * scale
					sold += 1
					drift = Pricing.bump(drift, 1, FENCE_DRIFT)
				end
			end
		end
		if sell then
			fenceDrift[good.id] = { value = drift, at = os.clock() }
		end
	end
	return { sold = sold, paid = math.floor(paid / Config.Fence.RoundTo + 0.5) * Config.Fence.RoundTo, fakes = fakes }
end

function MarketService.pawnQuote(player: Player): (number, number)
	local quote = pawnAll(player, false)
	return quote.sold, quote.paid
end

function MarketService.pawn(player: Player): (boolean, SaleResult | string)
	if player:GetAttribute("Jailed") or not PlayerDataService.get(player) then
		return false, "Not right now"
	elseif policeOnPlayer(player) then
		return false, "Not with the police on you"
	end
	local sale = pawnAll(player, true)
	if sale.sold == 0 then
		return false, "You haven't got anything"
	end
	EconomyService.grant(player, "dirty", sale.paid, "pawn")
	return true, sale
end

-- Buys one of an item over the counter for `price` (the night market): it's theirs there and then.
function MarketService.buyHere(player: Player, id: string, price: number): (boolean, string?)
	local item, data = Items.get(id), PlayerDataService.get(player)
	if not item or not data or item.shop or player:GetAttribute("Jailed") then
		return false, "Not right now"
	elseif policeOnPlayer(player) then
		return false, "Not with the police on you"
	elseif item.rank and not ProgressionService.hasRank(player, item.rank) then
		return false, `They only sell that to a {rankName(item.rank)}`
	elseif owned(player, item.id) + ordered(player, item.id) >= item.maxOwned then
		return false, if item.maxOwned == 1 then "You already have one" else `You can carry {item.maxOwned} at most`
	elseif not EconomyService.spend(player, "dirty", price, "nightMarket") then
		return false, "Not enough dirty cash"
	end
	data.inventory[item.id] = (data.inventory[item.id] or 0) + 1
	Analytics.event(player, "NightMarketBuy", price, { item.id })
	return true, nil
end

-- The hidden compartment covers cargo while the player drives the car it's fitted to.
local function compartmentCovers(player: Player): boolean
	if owned(player, "compartment") < 1 or not SettingsService.enabled(player, "compartment") then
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

-- Hands over everything the player ordered from the vendor at `vendorName`, if they're standing
-- by them (and the vendor showed up). Returns true, how many items, and a note when it came up
-- short; or false and why not.
function MarketService.collect(player: Player, vendorName: string): (boolean, number | string, string?)
	local data = PlayerDataService.get(player)
	local spot = vendorNamed(vendorName)
	local character = player.Character
	if not data or not spot or not character then
		return false, "Nobody here"
	end
	if (character:GetPivot().Position - spot.Position).Magnitude > MARKET.VendorReach then
		return false, "Get closer"
	end
	if policeOnPlayer(player) then
		return false, "Not with the police on you."
	end
	local waiting = 0
	for _, order in data.orders do
		if order.vendor == vendorName then
			waiting += order.count
		end
	end
	if waiting == 0 then
		return false, "Nothing waiting for you here."
	end
	local now = os.time()
	local away = absentUntil[player] and absentUntil[player][vendorName]
	if away and now < away then
		return false, "Nobody's answering. Try again later."
	end
	-- how this pickup goes (Market/Vendors): as ordered, short, duds, or no show at all
	local override = outcomeOverride[player]
	outcomeOverride[player] = nil
	local reliability = Vendors.reliability(vendorName)
	local outcome: Vendors.Outcome = "full"
	local record = trustRecord(player, vendorName)
	if goneFrom(player, vendorName) then
		return false, "They're gone. Nobody's seen them since."
	end
	-- (settled when they came by: see planFor)
	local plan = planFor(player, vendorName)
	plans[player][vendorName] = nil
	-- the scammer takes the money and runs: everything waiting with them is lost
	if override == "scam" or (override == nil and plan.scam < Vendors.scamChance(vendorName)) then
		for i = #data.orders, 1, -1 do
			if data.orders[i].vendor == vendorName then
				table.remove(data.orders, i)
			end
		end
		goneUntil[player] = goneUntil[player] or {}
		goneUntil[player][vendorName] = now + Config.VendorTrust.GoneSeconds
		-- (and whatever they owed goes with them)
		if claims[player] then
			claims[player][vendorName] = nil
			showClaims(player)
		end
		if record then
			Vendors.note(record, "scam", now)
		end
		Analytics.event(player, "VendorOutcome", 0, { vendorName, "scam" })
		return false, "They never came back. Your money's gone, and so are they.", "scam"
	end
	if override == "noShow" or (override == nil and select(1, Vendors.roll(reliability, 1, true, plan.visit[1], plan.visit[2])) == "noShow") then
		absentUntil[player] = absentUntil[player] or {}
		absentUntil[player][vendorName] = now + Config.VendorTrust.NoShowSeconds
		if record then
			Vendors.note(record, "noShow", now)
		end
		Analytics.event(player, "VendorOutcome", 0, { vendorName, "noShow" })
		return false, "Nobody's here. The vendor didn't show. Try again later."
	end
	local handed = 0
	local short = false
	for i = #data.orders, 1, -1 do
		local order = data.orders[i]
		if order.vendor == vendorName then
			table.remove(data.orders, i)
			local item = Items.get(order.item)
			local usable = item ~= nil and Items.isUsable(item)
			local result, count
			if override then
				result = if override == "dud" and not usable then "short" else override
				count = if result == "short" then math.max(0, math.floor(order.count * Config.VendorTrust.ShortShare)) else order.count
				if result == "short" and count == order.count then
					count -= 1
				end
			else
				local rolls = itemRolls(plan, order.item)
				result, count = Vendors.roll(reliability, order.count, usable, rolls[1], rolls[2])
				-- (a no-show was rolled for the whole visit above)
				if result == "noShow" then
					result, count = "full", order.count
				end
			end
			if result == "dud" then
				local key = `{order.item}:dud@{vendorName}`
				data.inventory[key] = (data.inventory[key] or 0) + count
			elseif count > 0 then
				data.inventory[order.item] = (data.inventory[order.item] or 0) + count
			end
			short = short or result == "short"
			if result == "short" then
				addClaim(player, vendorName, unitPaid(order) * (order.count - count))
			end
			handed += count
			outcome = if result == "short" or outcome == "short" then "short" elseif result == "dud" then "dud" else outcome
		end
	end
	-- a dud looks fine until it's used (then it's on the record); a short count shows at once
	if record then
		Vendors.note(record, if outcome == "dud" then "full" else outcome, now)
	end
	Analytics.event(player, "VendorOutcome", handed, { vendorName, outcome })
	if short then
		return true, handed, `Picked up {handed} of {waiting}. The vendor came up short. Ask for your money back.`
	end
	return true, handed
end

-- Confronts the vendor at `vendorName` about what they owe the player, standing by them.
-- Returns how it went ("refund", "refuse" or "scene") and the amount, or nil and why not.
function MarketService.demand(player: Player, vendorName: string): (string?, number | string)
	local spot = vendorNamed(vendorName)
	local character = player.Character
	if not spot or not character then
		return nil, "Nobody here"
	end
	if (character:GetPivot().Position - spot.Position).Magnitude > MARKET.VendorReach then
		return nil, "Get closer"
	end
	if policeOnPlayer(player) then
		return nil, "Not with the police on you."
	end
	if goneFrom(player, vendorName) then
		return nil, "They're gone. Nobody's seen them since."
	end
	local amount = owed(player, vendorName)
	if amount <= 0 then
		return nil, "They don't owe you anything."
	end
	local scene = sceneUntil[player] and sceneUntil[player][vendorName]
	if scene and os.time() < scene then
		return nil, "They won't hear it. Not after last time."
	end
	local result = (refundOverride[player] :: any) or Vendors.refund(Vendors.reliability(vendorName), rng:NextNumber(), rng:NextNumber())
	refundOverride[player] = nil
	claims[player][vendorName] = nil
	showClaims(player)
	if result == "refund" then
		EconomyService.grant(player, "dirty", amount, "refund")
	elseif result == "scene" then
		HeatService.add(player, Config.VendorTrust.Refund.Heat)
		sceneUntil[player] = sceneUntil[player] or {}
		sceneUntil[player][vendorName] = os.time() + Config.VendorTrust.Refund.ClaimSeconds
	end
	Analytics.event(player, "VendorRefund", if result == "refund" then amount else 0, { vendorName, result })
	return result, amount
end

-- The vendors themselves: one avatar at each VendorSpot with a Collect prompt (and one to demand
-- money back, shown only to players owed some there).
local function placeVendors()
	local folder = Instance.new("Folder")
	folder.Name = "Vendors"
	folder.Parent = workspace
	local notice = Remotes.event("Notice")
	for _, spot in vendorSpots() do
		local model = Avatars.make("collector", spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0), folder)
		model.Name = `Vendor ({spot.Name})`
		vendorModels[spot.Name] = model
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Collect order"
		prompt.ObjectText = spot.Name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = spot
		local demand = Instance.new("ProximityPrompt")
		demand.ActionText = "Demand your money"
		demand.ObjectText = spot.Name
		demand.KeyboardKeyCode = Enum.KeyCode.F
		demand.GamepadKeyCode = Enum.KeyCode.ButtonY
		demand.HoldDuration = 0.8
		demand.MaxActivationDistance = 10
		demand.RequiresLineOfSight = false
		demand.Parent = spot
		CollectionService:AddTag(demand, "RefundPrompt")
		demand.Triggered:Connect(function(who)
			local result, amount = MarketService.demand(who, spot.Name)
			if not result then
				notice:FireClient(who, "info", amount :: string)
				return
			end
			Remotes.event("NpcSay"):FireClient(who, model, Vendors.line(result :: any, rng:NextNumber()), spot.Name)
			if result == "refund" then
				notice:FireClient(who, "refund", `{spot.Name} paid back ${amount}.`)
			elseif result == "scene" then
				notice:FireClient(who, "vendorScene", "They made a scene. People are looking, and so are the police.")
			else
				notice:FireClient(who, "vendorRefused", `{spot.Name} won't pay. That money's gone.`)
			end
		end)
		prompt.Triggered:Connect(function(who)
			local ok, result, note = MarketService.collect(who, spot.Name)
			if not ok and note == "scam" then
				-- they say their line, slip away (on this player's screen), and the bad news follows
				Remotes.event("NpcSay"):FireClient(who, model, Vendors.line("scam", rng:NextNumber()), spot.Name)
				Remotes.event("VendorGone"):FireClient(who, model, spot, Config.VendorTrust.GoneSeconds)
				task.delay(4, function()
					notice:FireClient(who, "vendorScam", result :: string)
				end)
			elseif ok and note then
				notice:FireClient(who, "vendorShort", note)
			elseif ok then
				notice:FireClient(who, "orderCollected", `Picked up {result} {if result == 1 then "item" else "items"} at {spot.Name}.`)
			else
				notice:FireClient(who, "info", result :: string)
			end
		end)
	end
end

function MarketService.init()
	-- what the street says about each vendor is true most of the time (this server)
	for _, spot in vendorSpots() do
		rumorHonest[spot.Name] = rng:NextNumber() < Config.VendorTrust.RumorAccuracy
	end
	-- the avatars take a moment to build (Jobs/Avatars); until then vendors would be blocky
	task.spawn(function()
		local started = os.clock()
		while Avatars.readyCount("collector") == 0 and os.clock() - started < 20 do
			task.wait(1)
		end
		placeVendors()
	end)
	JobService.addCargoCover(compartmentCovers)

	Remotes.func("GetMarket").OnServerInvoke = function(player: Player)
		return MarketService.view(player)
	end
	Remotes.func("BuyItem").OnServerInvoke = function(player: Player, id: unknown, quantity: unknown, maxTotal: unknown, vendorName: unknown)
		return MarketService.buy(player, id, quantity, maxTotal, vendorName)
	end
	Remotes.func("UseItem").OnServerInvoke = function(player: Player, id: unknown)
		return MarketService.use(player, id)
	end
	Remotes.func("SellGoods").OnServerInvoke = function(player: Player, id: unknown, variant: unknown, quantity: unknown)
		return MarketService.sell(player, id, variant, quantity)
	end

	PlayerDataService.onLeft(function(player)
		absentUntil[player] = nil
		outcomeOverride[player] = nil
		plans[player] = nil
		goneUntil[player] = nil
		claims[player] = nil
		sceneUntil[player] = nil
		refundOverride[player] = nil
		lastBuy[player] = nil
		lastUse[player] = nil
		lastSale[player] = nil
	end)

	-- vendors speak up as a player with an order waiting walks up to them
	local npcSay = Remotes.event("NpcSay")
	local TELL = Config.VendorTrust.Tell
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				local data = PlayerDataService.get(player)
				local character = player.Character
				if not data or not character or #data.orders == 0 then
					continue
				end
				local at = character:GetPivot().Position
				for _, order in data.orders do
					local spot = vendorNamed(order.vendor)
					local model = vendorModels[order.vendor]
					if spot and model and not goneFrom(player, order.vendor) and (spot.Position - at).Magnitude <= TELL.Range then
						local plan = planFor(player, order.vendor)
						if not plan.said or os.clock() - plan.said >= TELL.Repeat then
							plan.said = os.clock()
							local line = tellFor(player, order.vendor)
							npcSay:FireClient(player, model, line, order.vendor)
						end
					end
				end
			end
		end
	end)

	-- the scanner feed, and the compartment marked on the cars it's fitted to
	task.spawn(function()
		-- (a heist's lookout sees them too, while it's on: HeistService)
		local lookouts: { [Player]: boolean } = {}
		while true do
			task.wait(MARKET.ScannerInterval)
			local blips: { PatrolBlip }? = nil
			for _, player in Players:GetPlayers() do
				if player:GetAttribute("HeistSight") then
					lookouts[player] = true
					blips = blips or patrolBlips()
					scannerUpdate:FireClient(player, blips)
				elseif lookouts[player] and owned(player, "scanner") <= 0 then
					lookouts[player] = nil
					scannerUpdate:FireClient(player, {})
				elseif owned(player, "scanner") > 0 then
					-- switched off in Settings: an empty feed clears the GPS
					if SettingsService.enabled(player, "scanner") then
						blips = blips or patrolBlips()
						scannerUpdate:FireClient(player, blips)
					else
						scannerUpdate:FireClient(player, {})
					end
				end
				local car = VehicleService.getPlayerCar(player)
				if car then
					local fitted = owned(player, "compartment") > 0 and SettingsService.enabled(player, "compartment")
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
-- Studio test hook: hands over every order the player has waiting, wherever it is. Returns how
-- many items.
function MarketService.debugCollectAll(player: Player): number
	local data = PlayerDataService.get(player)
	local handed = 0
	if data then
		for _, order in data.orders do
			data.inventory[order.item] = (data.inventory[order.item] or 0) + order.count
			handed += order.count
		end
		table.clear(data.orders)
	end
	return handed
end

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

-- How the player's next pickup goes: "full", "short", "dud" or "noShow" (nil: rolled). Tests only.
function MarketService.debugVendorOutcome(player: Player, outcome: string?)
	outcomeOverride[player] = outcome
end

-- Lets every vendor show up for the player again. Tests only.
function MarketService.debugVendorsBack(player: Player)
	absentUntil[player] = nil
end

-- Whether the street's rumor about `vendorName` is true this server (sets it with `honest`).
function MarketService.debugRumor(vendorName: string, honest: boolean?): boolean
	if honest ~= nil then
		rumorHonest[vendorName] = honest
	end
	return rumorHonest[vendorName] ~= false
end

-- What the vendor would say to the player now, and whether they look jumpy. `tell`, if given,
-- fixes the tell's roll for the pickup. Tests only.
function MarketService.debugTell(player: Player, vendorName: string, tell: number?): (string, boolean)
	if tell then
		planFor(player, vendorName).tell = tell
	end
	return tellFor(player, vendorName)
end

-- Forgets how the player's pickups were settled, and brings back any vendor who ran off.
-- Tests only.
function MarketService.debugForgetPlans(player: Player)
	plans[player] = nil
	goneUntil[player] = nil
	claims[player] = nil
	sceneUntil[player] = nil
	showClaims(player)
end

-- What `vendorName` owes the player. Tests only.
function MarketService.debugOwed(player: Player, vendorName: string): number
	return owed(player, vendorName)
end

-- How the player's next complaint goes: "refund", "refuse" or "scene" (nil: rolled). Tests only.
function MarketService.debugRefundOutcome(player: Player, outcome: string?)
	refundOverride[player] = outcome
end

function MarketService.debugCovered(player: Player): boolean
	return compartmentCovers(player)
end

return MarketService
