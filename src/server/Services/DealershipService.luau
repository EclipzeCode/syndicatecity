--!strict
-- Pinehaven Motors, out west: legal cars and paint, bought in person at its counter (parts
-- tagged Config.Tags.Dealer) with clean money (the bank's). Next door, the back-lot garage (parts
-- tagged ChopShop) fits illegal mods for dirty cash: the boost (Config.Dealership.Boost), per
-- car type. What's on sale is Config.Dealership; what the player owns is in their save (cars,
-- paint, mods). VehicleService asks here whether a player may take a car from a spawn pad, what
-- colour to paint it and what's fitted to it.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local DEALER = Config.Dealership

export type CarView = { type: string, price: number, owned: boolean, boost: boolean }
export type DealerView = {
	cars: { CarView },
	paint: number,
	paintPrice: number,
	boostPrice: number,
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
	return nil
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

-- The colour the player's cars get: their paint, or one picked from their user id.
function DealershipService.colorFor(player: Player): Color3
	local data = PlayerDataService.get(player)
	local paint = if data then data.paint else 0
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
	local cars = {}
	for _, car in DEALER.Cars do
		table.insert(cars, {
			type = car.Type,
			price = car.Price,
			owned = DealershipService.owns(player, car.Type),
			boost = DealershipService.hasMod(player, car.Type, "boost"),
		})
	end
	local data = PlayerDataService.get(player)
	return {
		cars = cars,
		paint = if data then data.paint else 0,
		paintPrice = DEALER.PaintPrice,
		boostPrice = DEALER.Boost.Price,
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
	local err = ready(player)
	if err then
		return false, err
	end
	if not EconomyService.spend(player, "clean", price, "dealership") then
		return false, "Not enough clean money. Deposit some at the bank."
	end
	(PlayerDataService.get(player) :: PlayerDataService.Data).cars[carType] = true
	return true, nil
end

function DealershipService.buyPaint(player: Player, index: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #Palette.CarColors then
		return false, "Bad request"
	end
	local data = PlayerDataService.get(player)
	if data and data.paint == index then
		return false, "Your cars are already that colour"
	end
	local err = ready(player)
	if err then
		return false, err
	end
	if not EconomyService.spend(player, "clean", DEALER.PaintPrice, "dealership") then
		return false, "Not enough clean money. Deposit some at the bank."
	end
	(PlayerDataService.get(player) :: PlayerDataService.Data).paint = index
	return true, nil
end

-- Fits a mod (only "boost" so far) to the player's cars of a type they own, at the back-lot
-- garage, for dirty cash. Their next car of that type comes with it.
function DealershipService.buyMod(player: Player, carType: unknown, mod: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(carType) ~= "string" or mod ~= "boost" then
		return false, "Bad request"
	end
	if priceOf(carType) == nil then
		return false, "They don't touch those"
	end
	if not DealershipService.owns(player, carType) then
		return false, `You don't own a {carType}`
	end
	if DealershipService.hasMod(player, carType, mod) then
		return false, "It's already fitted"
	end
	local err = ready(player)
	if err then
		return false, err
	end
	if not EconomyService.spend(player, "dirty", DEALER.Boost.Price, "chopShop") then
		return false, "Not enough dirty cash"
	end
	local data = PlayerDataService.get(player) :: PlayerDataService.Data
	data.mods[carType] = data.mods[carType] or {}
	data.mods[carType][mod] = true
	return true, nil
end

function DealershipService.init()
	-- the phone can't buy anything here: the counter and the garage are in Pinehaven, in person
	Remotes.func("GetDealer").OnServerInvoke = function(player: Player)
		return DealershipService.view(player)
	end
	Remotes.func("BuyCar").OnServerInvoke = function(player: Player, carType: unknown)
		if not DealershipService.isAt(player, Config.Tags.Dealer) then
			return false, "Buy cars at Pinehaven Motors"
		end
		return DealershipService.buyCar(player, carType)
	end
	Remotes.func("BuyPaint").OnServerInvoke = function(player: Player, index: unknown)
		if not DealershipService.isAt(player, Config.Tags.Dealer) then
			return false, "Paint jobs are done at Pinehaven Motors"
		end
		return DealershipService.buyPaint(player, index)
	end
	Remotes.func("BuyMod").OnServerInvoke = function(player: Player, carType: unknown, mod: unknown)
		if not DealershipService.isAt(player, Config.Tags.ChopShop) then
			return false, "Mods are fitted at the back-lot garage in Pinehaven"
		end
		return DealershipService.buyMod(player, carType, mod)
	end
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

function DealershipService.debugReset(player: Player)
	last[player] = nil
end

return DealershipService
