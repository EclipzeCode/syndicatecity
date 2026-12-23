--!strict
-- The looks players put on their cars (Shared/Looks): what they own, what each of their cars has on,
-- and the horn. Bought with clean money at a car showroom's counter, or earned (FeatService); one
-- that's theirs goes on every car they own. The car that's out changes straight away.
--
-- Data.looks (what's bought) and Data.worn (car type -> slot -> look).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Looks = require(ReplicatedStorage.Shared.Looks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local DealershipService = require(script.Parent.DealershipService)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local VehicleService = require(script.Parent.VehicleService)

local LooksService = {}

local hornEvent = Remotes.event("Horn")
local lastHorn: { [Player]: number } = {}

-- The models the rims are cloned from, once they've been imported.
local function template(name: string): Instance?
	local assets = ServerStorage:FindFirstChild("Assets")
	local vehicles = assets and assets:FindFirstChild("Vehicles")
	return vehicles and vehicles:FindFirstChild(name)
end

-- Whether there are models for this slot's looks.
function LooksService.available(slot: string): boolean
	return Looks.modeled(slot, template("Sedan"), template("Rims"))
end

function LooksService.unlocked(player: Player, look: Looks.Look): boolean
	if Looks.isFree(look) then
		return true
	end
	local data = PlayerDataService.get(player)
	local feat = Feats.forLook(look.id)
	return data ~= nil and (data.looks[look.id] == true or (feat ~= nil and FeatService.isDone(player, feat.id)))
end

-- What the player's cars of this type have on.
function LooksService.wornOn(player: Player, carType: string): Looks.Worn
	local data = PlayerDataService.get(player)
	return if data and Looks.Enabled then data.worn[carType] or {} else {}
end

local function dress(player: Player, car: Model, carType: string)
	local tuning = Config.Vehicles.Types[carType]
	if tuning and not tuning.Kind then
		local body = car:FindFirstChild("Body") :: BasePart?
		Looks.dress(car, LooksService.wornOn(player, carType), if body then body.Color else DealershipService.colorFor(player, carType), template("Rims"))
	end
end

-- Puts a look on the player's cars of a type, paying for it first if it's one they'd have to buy.
-- `price` is what they were told it costs.
function LooksService.set(player: Player, carType: unknown, id: unknown, price: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	local look = Looks.get(id)
	if not Looks.Enabled or not look or typeof(carType) ~= "string" then
		return false, "Bad request"
	end
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	elseif DealershipService.isCraft(carType) or not DealershipService.owns(player, carType) then
		return false, "You don't own that one"
	elseif (look.slot == "livery" or look.slot == "wheels") and (Config.Vehicles.Types[carType] :: any).Class == "bike" then
		return false, "They don't make those for motorcycles"
	elseif not LooksService.available(look.slot) then
		return false, "They're out of those"
	end
	if not LooksService.unlocked(player, look) then
		local cost = look.price
		if not cost then
			local feat = Feats.forLook(look.id)
			return false, if feat then `{feat.text} for that one` else "Not for sale"
		elseif price ~= cost then
			return false, "Check the price first"
		elseif not EconomyService.spend(player, "clean", cost, "looks") then
			return false, "Not enough clean money. Deposit some at the bank."
		end
		data.looks[look.id] = true
		Analytics.event(player, "LookBought", cost, { look.id })
	end
	local worn = data.worn[carType] or {}
	worn[look.slot] = if look == Looks.stock(look.slot) then nil :: any else look.id
	data.worn[carType] = if next(worn) then worn else nil :: any
	local car = VehicleService.getPlayerCar(player)
	if car and car:GetAttribute("VehicleType") == carType then
		dress(player, car, carType)
	end
	return true, nil
end

export type LooksView = {
	enabled: boolean,
	-- slot -> whether there's anything to pick in it
	available: { [string]: boolean },
	unlocked: { [string]: boolean },
	-- look id -> how far along the feat that gives it is
	progress: { [string]: number },
	worn: { [string]: Looks.Worn },
}

function LooksService.view(player: Player): LooksView
	local data = PlayerDataService.get(player)
	local view: LooksView = { enabled = Looks.Enabled, available = {}, unlocked = {}, progress = {}, worn = {} }
	for _, slot in Looks.Slots do
		view.available[slot] = LooksService.available(slot)
	end
	for _, look in Looks.List do
		view.unlocked[look.id] = LooksService.unlocked(player, look)
		local feat = Feats.forLook(look.id)
		if feat and data then
			view.progress[look.id] = Feats.progress(data.feats, feat.id)
		end
	end
	if data and Looks.Enabled then
		view.worn = data.worn
	end
	return view
end

-- The driver sounds the horn. Everyone near enough hears it (the driver's own client plays it at
-- once). Returns whether it went off.
function LooksService.horn(player: Player): boolean
	local car = VehicleService.getOccupiedCar(player)
	local chassis = car and car.PrimaryPart
	if not car or not chassis or VehicleService.getDriver(car) ~= player then
		return false
	end
	local now = os.clock()
	if now - (lastHorn[player] or -math.huge) < Config.Looks.HornCooldown - 0.1 then
		return false
	end
	lastHorn[player] = now
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= player and character and (character:GetPivot().Position - chassis.Position).Magnitude < Config.Looks.HornReach then
			hornEvent:FireClient(other, car)
		end
	end
	return true
end

function LooksService.init()
	VehicleService.onFitted(dress)
	Remotes.func("GetLooks").OnServerInvoke = LooksService.view
	Remotes.func("SetLook").OnServerInvoke = function(player: Player, carType: unknown, id: unknown, price: unknown)
		if not DealershipService.isAt(player, Config.Tags.Dealer) then
			return false, "That's done at a car showroom"
		end
		return LooksService.set(player, carType, id, price)
	end
	hornEvent.OnServerEvent:Connect(function(player)
		LooksService.horn(player)
	end)
	PlayerDataService.onLeft(function(player)
		lastHorn[player] = nil
	end)
	-- the showroom shows the rims too
	local rims = template("Rims")
	local stock = ReplicatedStorage:FindFirstChild("Showroom")
	if rims and stock then
		rims:Clone().Parent = stock
	end
end

return LooksService
