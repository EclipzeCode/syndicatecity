--!strict
-- Pinehaven Motors, out west: legal cars and paint, bought in person at its counter (parts
-- tagged Config.Tags.Dealer) with clean money (the bank's). Next door, the back-lot garage (parts
-- tagged ChopShop) fits illegal mods for dirty cash: the boost (Config.Dealership.Boost), per
-- car type; Midnight Body Shop (BodyCounter) fits them too. What's on sale is Config.Dealership; what the player owns is in their save (cars,
-- paint, mods). VehicleService asks here whether a player may take a car from a spawn pad, what
-- color to paint it and what's fitted to it.
--
-- v0.6 boats and planes are sold too, at their own offices (parts tagged CraftDealer: the
-- marinas and the airstrip's hangar), to players of the type's rank (Config.Vehicles.Types
-- Rank), for clean money (Config.Dealership.Craft). A wrecked one (VehicleService reports it)
-- is marked in the save and has to be repaired at an office before it goes out again.
--
-- v0.6 the garage also fits parts (Config.Dealership.Parts): off-road or sports tires (one set at
-- a time) and improved brakes, per car type for dirty cash like the boost. VehicleService puts
-- them on the car (Tires and Brakes attributes), the one out now included.
--
-- v0.10 supercars are sold at Joule Exotics, a second counter (tagged Dealer like Pinehaven
-- Motors', with a Shop attribute): each car is sold only at its Shop (Config.Dealership.Cars;
-- DefaultShop when it has none). The garage fits supercars two more parts of their own: the
-- engine tune and the aero kit (Parts with a Class).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local VehicleStats = require(ReplicatedStorage.Shared.VehicleStats)
local Analytics = require(script.Parent.Parent.Analytics)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local Progression = require(script.Parent.Parent.Jobs.Progression)
local CarFactory = require(script.Parent.Parent.Vehicles.CarFactory)

local DEALER = Config.Dealership

-- mods: what the garage has fitted to the player's cars of this type (boost, offroad, sports,
-- brakes)
-- (v0.10 shop: where it's sold; class: "supercar" or nil)
export type CarView = {
	type: string,
	price: number,
	owned: boolean,
	boost: boolean,
	mods: { [string]: boolean },
	shop: string,
	blurb: string?,
	class: string?,
}
-- v0.6 a boat or plane at its office: the price, the rank it needs (and whether the player has
-- it), whether they own one, and whether it's wrecked (and what the repair costs)
export type CraftView = {
	type: string,
	price: number,
	owned: boolean,
	rankName: string,
	rankOk: boolean,
	wrecked: boolean,
	repairPrice: number,
	-- (paint as in CarView)
	paint: number,
	color: Color3,
}
-- (v0.10 shop: the counter the player is standing at, if any)
export type DealerView = {
	shop: string?,
	cars: { CarView },
	craft: { CraftView },
	paint: number,
	paintPrice: number,
	boostPrice: number,
	discount: number,
	-- what their cars are painted now
	color: Color3,
	clean: number,
	dirty: number,
}

local DealershipService = {}

local last: { [Player]: number } = {}

local function priceOf(carType: string): number?
	for _, car in DEALER.Cars do
		if car.Type == carType then
			return car.Price
		end
	end
	local craft = DEALER.Craft[carType]
	return if craft then craft.Price else nil
end

-- v0.10 Where a car is sold (Pinehaven Motors unless it says otherwise).
function DealershipService.shopOf(carType: string): string
	for _, car in DEALER.Cars do
		if car.Type == carType then
			return car.Shop or DEALER.DefaultShop
		end
	end
	return DEALER.DefaultShop
end

-- v0.10 The dealership counter the player is standing at, and which shop it is, if any.
function DealershipService.counterAt(player: Player): (BasePart?, string?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local position = character:GetPivot().Position
	for _, part in CollectionService:GetTagged(Config.Tags.Dealer) do
		if part:IsA("BasePart") and (part.Position - position).Magnitude <= DEALER.Reach then
			return part, (part:GetAttribute("Shop") :: string?) or DEALER.DefaultShop
		end
	end
	return nil, nil
end

-- Whether `vehicleType` is a boat or plane (sold at the offices) rather than a car.
function DealershipService.isCraft(vehicleType: string): boolean
	return DEALER.Craft[vehicleType] ~= nil
end

-- The rank a boat or plane needs, and whether the player has it.
local function craftRank(player: Player, vehicleType: string): (string, boolean)
	local tuning = Config.Vehicles.Types[vehicleType]
	local rankId = tuning and tuning.Rank
	if not rankId then
		return "", true
	end
	local rank = Progression.get(rankId)
	return if rank then rank.Name else rankId, ProgressionService.hasRank(player, rankId)
end

-- Whether the player's boat or plane of this type is wrecked and needs repairing.
function DealershipService.isWrecked(player: Player, vehicleType: string): boolean
	local data = PlayerDataService.get(player)
	local wrecked = data and data.wrecked
	return wrecked ~= nil and wrecked[vehicleType] == true
end

-- VehicleService: the player's boat or plane was wrecked (a crash, a sinking).
function DealershipService.markWrecked(player: Player, vehicleType: string)
	local data = PlayerDataService.get(player)
	if data and DealershipService.isCraft(vehicleType) then
		data.wrecked = data.wrecked or {}
		data.wrecked[vehicleType] = true
	end
end

-- Whether the player may take this boat or plane out now, and why not if they may not.
function DealershipService.canTakeCraft(player: Player, vehicleType: string): (boolean, string?)
	local rankName, rankOk = craftRank(player, vehicleType)
	local what = string.lower(vehicleType)
	if not rankOk then
		return false, `Only a {rankName} takes a {what} out. You're a {ProgressionService.rank(player).Name}.`
	end
	if not DealershipService.owns(player, vehicleType) then
		return false, `You don't own a {what}. Buy one at the office.`
	end
	if DealershipService.isWrecked(player, vehicleType) then
		return false, `Your {what} is wrecked. Pay for the repair at the office first.`
	end
	return true, nil
end

function DealershipService.owns(player: Player, carType: string): boolean
	local price = priceOf(carType)
	if price == nil then
		-- cars the dealership doesn't sell (police) aren't the player's to take
		return false
	end
	if price <= 0 then
		return true
	end
	local data = PlayerDataService.get(player)
	return data ~= nil and data.cars[carType] == true
end

-- The paint on the player's cars of this type (an index into Palette.CarColors; 0 for none picked).
-- Paint used to go on all of them at once (Data.paint): that's still what the rest have.
function DealershipService.paintOf(player: Player, carType: string?): number
	local data = PlayerDataService.get(player)
	return if data then (if carType then data.paints[carType] else nil) or data.paint else 0
end

-- The color those cars get: their paint, or one picked from the player's user id.
function DealershipService.colorFor(player: Player, carType: string?): Color3
	local paint = DealershipService.paintOf(player, carType)
	if paint >= 1 and paint <= #Palette.CarColors then
		return Palette.CarColors[paint]
	end
	return Palette.CarColors[(player.UserId % #Palette.CarColors) + 1]
end

-- Whether the player's cars of this type have the mod fitted.
function DealershipService.hasMod(player: Player, carType: string, mod: string): boolean
	local data = PlayerDataService.get(player)
	local mods = data and data.mods[carType]
	return mods ~= nil and mods[mod] == true
end

-- Whether the player is standing at one of the parts with this tag (the counter or the garage).
function DealershipService.isAt(player: Player, tag: string): boolean
	local character = player.Character
	if not character then
		return false
	end
	local position = character:GetPivot().Position
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") and (part.Position - position).Magnitude <= DEALER.Reach then
			return true
		end
	end
	return false
end

function DealershipService.view(player: Player): DealerView
	local data = PlayerDataService.get(player)
	local cars = {}
	for _, car in DEALER.Cars do
		local tuning = Config.Vehicles.Types[car.Type]
		table.insert(cars, {
			type = car.Type,
			price = car.Price,
			owned = DealershipService.owns(player, car.Type),
			boost = DealershipService.hasMod(player, car.Type, "boost"),
			mods = table.clone(data and data.mods[car.Type] or {}),
			shop = car.Shop or DEALER.DefaultShop,
			blurb = car.Blurb,
			class = tuning and tuning.Class,
			paint = DealershipService.paintOf(player, car.Type),
			color = DealershipService.colorFor(player, car.Type),
		})
	end
	local craft = {}
	for _, vehicleType in { "Boat", "Plane" } do
		local deal = DEALER.Craft[vehicleType]
		if deal then
			local rankName, rankOk = craftRank(player, vehicleType)
			table.insert(craft, {
				type = vehicleType,
				price = deal.Price,
				owned = DealershipService.owns(player, vehicleType),
				rankName = rankName,
				rankOk = rankOk,
				wrecked = DealershipService.isWrecked(player, vehicleType),
				repairPrice = deal.Repair,
				paint = DealershipService.paintOf(player, vehicleType),
				color = DealershipService.colorFor(player, vehicleType),
			})
		end
	end
	local data = PlayerDataService.get(player)
	local _, shop = DealershipService.counterAt(player)
	return {
		shop = shop,
		cars = cars,
		craft = craft,
		paint = if data then data.paint else 0,
		paintPrice = DEALER.PaintPrice,
		boostPrice = DEALER.Boost.Price,
		-- the share a workshop at their syndicate's headquarters takes off parts
		discount = if discount then discount(player) else 0,
		color = DealershipService.colorFor(player),
		clean = EconomyService.balance(player, "clean"),
		dirty = EconomyService.balance(player, "dirty"),
	}
end

local function ready(player: Player): string?
	if not PlayerDataService.get(player) then
		return "Still loading your save"
	end
	local now = os.clock()
	if now - (last[player] or -math.huge) < DEALER.Cooldown then
		return "Slow down"
	end
	last[player] = now
	return nil
end

function DealershipService.buyCar(player: Player, carType: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(carType) ~= "string" then
		return false, "Bad request"
	end
	local price = priceOf(carType)
	if price == nil then
		return false, "Not for sale"
	end
	if DealershipService.owns(player, carType) then
		return false, "You already own one"
	end
	local locked = Unlocks.why(ProgressionService.rank(player).Id, Unlocks.car(carType))
	if locked then
		return false, locked
	end
	local err = ready(player)
	if err then
		return false, err
	end
	if not EconomyService.spend(player, "clean", price, "dealership") then
		return false, "Not enough clean money. Deposit some at the bank."
	end
	(PlayerDataService.get(player) :: PlayerDataService.Data).cars[carType] = true
	Analytics.event(player, "CarBought", price, { carType })
	return true, nil
end

-- Paints the player's cars of a type they own. `dirtyPrice`: at the body shop (BodyShopService), which
-- takes dirty cash and does boats and planes too.
function DealershipService.buyPaint(player: Player, index: unknown, carType: unknown, dirtyPrice: number?): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #Palette.CarColors then
		return false, "Bad request"
	end
	if typeof(carType) ~= "string" or (DealershipService.isCraft(carType) and not dirtyPrice) or not DealershipService.owns(player, carType) then
		return false, "You don't own that one"
	end
	if DealershipService.paintOf(player, carType) == index then
		return false, "It's already that color"
	end
	local err = ready(player)
	if err then
		return false, err
	end
	if dirtyPrice then
		if not EconomyService.spend(player, "dirty", dirtyPrice, "bodyShop") then
			return false, "Not enough dirty cash"
		end
	elseif not EconomyService.spend(player, "clean", DEALER.PaintPrice, "dealership") then
		return false, "Not enough clean money. Deposit some at the bank."
	end
	(PlayerDataService.get(player) :: PlayerDataService.Data).paints[carType] = index
	return true, nil
end

-- Repairs the player's wrecked boat or plane, for clean money.
function DealershipService.repair(player: Player, vehicleType: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(vehicleType) ~= "string" or not DealershipService.isCraft(vehicleType) then
		return false, "Bad request"
	end
	if not DealershipService.isWrecked(player, vehicleType) then
		return false, "Nothing to repair"
	end
	local err = ready(player)
	if err then
		return false, err
	end
	if not EconomyService.spend(player, "clean", DEALER.Craft[vehicleType].Repair, "repair") then
		return false, "Not enough clean money. Deposit some at the bank."
	end
	(PlayerDataService.get(player) :: PlayerDataService.Data).wrecked[vehicleType] = nil
	return true, nil
end

-- The boat or plane office the player is standing at: its part (VehicleType and Lot
-- attributes), if any.
function DealershipService.craftOfficeAt(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local position = character:GetPivot().Position
	for _, part in CollectionService:GetTagged(Config.Tags.CraftDealer) do
		if part:IsA("BasePart") and (part.Position - position).Magnitude <= DEALER.Reach then
			return part
		end
	end
	return nil
end

-- What fitting a mod costs (dirty cash), or nil for one the garage doesn't fit.
function DealershipService.modPrice(mod: unknown): number?
	if mod == "boost" then
		return DEALER.Boost.Price
	end
	local part = if typeof(mod) == "string" then (DEALER.Parts :: any)[mod] else nil
	return if part then part.Price else nil
end

-- What it costs this player (their headquarters may have a workshop: HqService).
local discount: ((Player) -> number)? = nil
function DealershipService.setDiscount(share: (Player) -> number)
	discount = share
end
function DealershipService.priceFor(player: Player, mod: string): number?
	local price = DealershipService.modPrice(mod)
	return if price then math.floor(price * (1 - (if discount then discount(player) else 0))) else nil
end

-- Called with (player, car type) when the garage fits something (VehicleService puts it on the
-- car that's out).
local modsListener: ((Player, string) -> ())? = nil
function DealershipService.onModsChanged(listener: (Player, string) -> ())
	modsListener = listener
end

-- Fits a mod (the boost, or a part) to the player's cars of a type they own, at the back-lot garage,
-- for dirty cash, or takes off one that's on. It replaces whatever's in the same place, which they
-- keep. Their car out now and every one after has it.
function DealershipService.buyMod(player: Player, carType: unknown, mod: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	local price = if typeof(mod) == "string" then DealershipService.priceFor(player, mod) else nil
	if typeof(carType) ~= "string" or typeof(mod) ~= "string" or not price then
		return false, "Bad request"
	end
	if priceOf(carType) == nil or DealershipService.isCraft(carType) then
		return false, "They don't touch those"
	end
	if not DealershipService.owns(player, carType) then
		return false, `You don't own a {carType}`
	end
	-- (v0.10 the tune and the aero kit are made for supercars)
	local part = (DEALER.Parts :: any)[mod]
	local tuning = Config.Vehicles.Types[carType]
	if part and part.Class and (not tuning or tuning.Class ~= part.Class) then
		return false, `That's only fitted to {part.Class}s`
	elseif part and part.NotBike and tuning and tuning.Class == "bike" then
		return false, "Not on a motorcycle"
	end
	local data = PlayerDataService.get(player)
	-- (one that's theirs already goes on and off whatever their rank)
	local locked = Unlocks.why(ProgressionService.rank(player).Id, Unlocks.part(mod))
	if locked and data and (data.mods[carType] or {})[mod] == nil then
		return false, locked
	end
	local err = ready(player)
	if err or not data then
		return false, err
	end
	local fitted = data.mods[carType] or {}
	-- (one that's been taken off is false: it's theirs, and goes back on for nothing)
	if fitted[mod] == nil then
		if not EconomyService.spend(player, "dirty", price, "chopShop") then
			return false, "Not enough dirty cash"
		end
		Analytics.event(player, "CarPart", price, { carType, mod })
	end
	data.mods[carType] = VehicleStats.with(fitted, mod)
	if modsListener then
		modsListener(player, carType)
	end
	return true, nil
end

-- Models of everything that's sold, where the client's showroom can get at them.
local function stockShowroom()
	local folder = Instance.new("Folder")
	folder.Name = "Showroom"
	for _, car in DEALER.Cars do
		CarFactory.display(car.Type).Parent = folder
	end
	for vehicleType in DEALER.Craft do
		CarFactory.display(vehicleType).Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

function DealershipService.init()
	stockShowroom()
	-- the phone can't buy anything here: the counter and the garage are in Pinehaven, in person
	Remotes.func("GetDealer").OnServerInvoke = function(player: Player)
		return DealershipService.view(player)
	end
	Remotes.func("BuyCar").OnServerInvoke = function(player: Player, carType: unknown)
		-- boats and planes at their own office, cars at the showroom
		if typeof(carType) == "string" and DealershipService.isCraft(carType) then
			local office = DealershipService.craftOfficeAt(player)
			if not office or office:GetAttribute("VehicleType") ~= carType then
				return false, `Buy a {string.lower(carType)} at its office`
			end
			return DealershipService.buyCar(player, carType)
		end
		local counter, shop = DealershipService.counterAt(player)
		if not counter then
			return false, "Buy cars at a dealership"
		end
		if typeof(carType) == "string" and DealershipService.shopOf(carType) ~= shop then
			return false, `The {carType} is sold at {DealershipService.shopOf(carType)}`
		end
		return DealershipService.buyCar(player, carType)
	end
	Remotes.func("RepairCraft").OnServerInvoke = function(player: Player, vehicleType: unknown)
		local office = DealershipService.craftOfficeAt(player)
		if not office or office:GetAttribute("VehicleType") ~= vehicleType then
			return false, "Repairs are done at the office"
		end
		return DealershipService.repair(player, vehicleType)
	end
	Remotes.func("BuyPaint").OnServerInvoke = function(player: Player, index: unknown, carType: unknown)
		if not DealershipService.isAt(player, Config.Tags.Dealer) then
			return false, "Paint jobs are done at a dealership"
		end
		return DealershipService.buyPaint(player, index, carType)
	end
	Remotes.func("BuyMod").OnServerInvoke = function(player: Player, carType: unknown, mod: unknown)
		local body = DealershipService.isAt(player, Config.Tags.BodyCounter)
		if not body and not DealershipService.isAt(player, Config.Tags.ChopShop) then
			return false, "Mods are fitted at a repair shop: Pinehaven, Joule Junction or Slackwater"
		end
		local attention = player:GetAttribute("PoliceAttention")
		if body and (player:GetAttribute("Wanted") == true or (typeof(attention) == "string" and attention ~= "")) then
			return false, "Not with the police on you"
		end
		return DealershipService.buyMod(player, carType, mod)
	end
	PlayerDataService.onLeft(function(player)
		last[player] = nil
	end)
end

function DealershipService.debugReset(player: Player)
	last[player] = nil
end

return DealershipService
