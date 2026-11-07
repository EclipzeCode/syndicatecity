--!strict
-- The dealership: legal cars and paint, bought with clean money (the bank's) from the phone's
-- Bank app. What's on sale is Config.Dealership; what the player owns is in their save (cars,
-- paint). VehicleService asks here whether a player may take a car from a spawn pad, and what
-- colour to paint it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local DEALER = Config.Dealership

export type CarView = { type: string, price: number, owned: boolean }
export type DealerView = { cars: { CarView }, paint: number, paintPrice: number, clean: number }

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

function DealershipService.view(player: Player): DealerView
	local cars = {}
	for _, car in DEALER.Cars do
		table.insert(cars, { type = car.Type, price = car.Price, owned = DealershipService.owns(player, car.Type) })
	end
	local data = PlayerDataService.get(player)
	return {
		cars = cars,
		paint = if data then data.paint else 0,
		paintPrice = DEALER.PaintPrice,
		clean = EconomyService.balance(player, "clean"),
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

function DealershipService.init()
	Remotes.func("GetDealer").OnServerInvoke = function(player: Player)
		return DealershipService.view(player)
	end
	Remotes.func("BuyCar").OnServerInvoke = function(player: Player, carType: unknown)
		return DealershipService.buyCar(player, carType)
	end
	Remotes.func("BuyPaint").OnServerInvoke = function(player: Player, index: unknown)
		return DealershipService.buyPaint(player, index)
	end
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

function DealershipService.debugReset(player: Player)
	last[player] = nil
end

return DealershipService
