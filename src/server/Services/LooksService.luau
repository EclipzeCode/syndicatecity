--!strict
-- The looks players put on their cars (Shared/Looks): what they own, what each of their cars has on,
-- and the horn. Bought with clean money at a car showroom's counter, for dirty cash at the body shop
-- (BodyShopService; the looks only it sells), or earned (FeatService); one that's theirs goes on
-- everything they own that takes it. What's out changes straight away.
--
-- Data.looks (what's bought), Data.worn (vehicle type -> slot -> look) and Data.plates (vehicle type ->
-- what its plate says). A plate's words are filtered for everyone before they're shown, every session.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TextService = game:GetService("TextService")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Looks = require(ReplicatedStorage.Shared.Looks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Analytics = require(script.Parent.Parent.Analytics)
local DealershipService = require(script.Parent.DealershipService)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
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

-- What everyone may see of the words `userId` typed: nil if the filter changed them, or couldn't say.
local function filtered(text: string, userId: number): string?
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync()
	end)
	return if ok and result == text then result else nil
end
-- player -> words -> whether they may be shown (this session), and when they last asked for new ones
local passed: { [Player]: { [string]: boolean } } = {}
local lastPlate: { [Player]: number } = {}

-- Whether there are models for this slot's looks.
function LooksService.available(slot: string): boolean
	return Looks.modeled(slot, template("Sedan"), template("Rims"))
end

-- Whether they can fit this one: the wraps wait for their models (art/blender/wraps.py).
function LooksService.stocked(look: Looks.Look): boolean
	if look.wrap then
		return template("Wraps") ~= nil
	end
	return LooksService.available(look.slot)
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

local dress: (player: Player, car: Model, carType: string) -> ()

-- What they own and have out (not one they've borrowed).
local function theirs(player: Player): { Model }
	local list = {}
	table.insert(list, VehicleService.getPlayerCar(player))
	table.insert(list, VehicleService.getPlayerCraft(player))
	return list
end

-- What a vehicle's plate may say: what they typed, once the filter's passed it (it's put on then).
local function wordsOn(player: Player, carType: string): string?
	local data = PlayerDataService.get(player)
	local text = data and data.plates[carType]
	if not text or LooksService.wornOn(player, carType).plate ~= "plate.custom" then
		return nil
	end
	local known = passed[player] or {}
	passed[player] = known
	if known[text] == nil then
		known[text] = false
		task.spawn(function()
			local fine = filtered(text, player.UserId) ~= nil
			if passed[player] == known then
				-- (not now: asked again the next time it comes out)
				known[text] = if fine then true else nil :: any
				if fine then
					for _, car in theirs(player) do
						if car:GetAttribute("VehicleType") == carType then
							dress(player, car, carType)
						end
					end
				end
			end
		end)
	end
	return if known[text] then text else nil
end

dress = function(player: Player, car: Model, carType: string)
	if Config.Vehicles.Types[carType] then
		local body = car:FindFirstChild("Body") :: BasePart?
		local worn = LooksService.wornOn(player, carType)
		Looks.dress(car, worn, if body then body.Color else DealershipService.colorFor(player, carType), template("Rims"), template("Wraps"), wordsOn(player, carType))
	end
end

-- Puts what's just been changed on the one that's out.
local function redress(player: Player, carType: string)
	for _, car in theirs(player) do
		if car:GetAttribute("VehicleType") == carType then
			dress(player, car, carType)
		end
	end
end

-- Puts a look on the player's cars of a type, paying for it first if it's one they'd have to buy.
-- `price` is what they were told it costs, and `shop` where they are: "body", or nil for a showroom.
-- What the other one sells can be put on here, but not bought.
function LooksService.set(player: Player, carType: unknown, id: unknown, price: unknown, shop: string?): (boolean, string?)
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
	elseif not DealershipService.owns(player, carType) then
		return false, "You don't own that one"
	elseif not Looks.fitsLook(look, carType) then
		return false, if (Config.Vehicles.Types[carType] :: any).Class == "bike" then "They don't make those for motorcycles" else `They don't make those for a {string.lower(carType)}`
	elseif not LooksService.stocked(look) then
		return false, "They're out of those"
	elseif look.id == "plate.custom" and not data.plates[carType] then
		return false, "Say what goes on it first"
	end
	if not LooksService.unlocked(player, look) then
		local cost = look.price
		if not cost then
			local feat = Feats.forLook(look.id)
			return false, if feat then `{feat.text} for that one` else "Not for sale"
		elseif look.shop ~= shop then
			return false, if look.shop then `Only {Config.BodyShop.Name} does those` else "Car showrooms sell that one"
		elseif price ~= cost then
			return false, "Check the price first"
		elseif not Unlocks.allows(ProgressionService.rank(player).Id, look.rank) then
			return false, Unlocks.why(ProgressionService.rank(player).Id, look.rank)
		elseif shop == "body" then
			if not EconomyService.spend(player, "dirty", cost, "bodyShop") then
				return false, "Not enough dirty cash"
			end
		elseif not EconomyService.spend(player, "clean", cost, "looks") then
			return false, "Not enough clean money. Deposit some at the bank."
		end
		data.looks[look.id] = true
		Analytics.event(player, "LookBought", cost, { look.id })
	end
	local worn = data.worn[carType] or {}
	worn[look.slot] = if look == Looks.stock(look.slot) then nil :: any else look.id
	data.worn[carType] = if next(worn) then worn else nil :: any
	redress(player, carType)
	return true, nil
end

-- Tidies up what was typed for a plate: capitals, digits and single spaces. nil, and why, if it won't do.
function LooksService.plateWords(text: unknown, vehicleType: string): (string?, string?)
	if typeof(text) ~= "string" or #text > 60 then
		return nil, "Bad request"
	end
	local words = string.upper(string.gsub(string.gsub(text, "%s+", " "), "^%s*(.-)%s*$", "%1"))
	local most = if DealershipService.isCraft(vehicleType) then Config.BodyShop.NameLength else Config.BodyShop.PlateLength
	if words == "" then
		return nil, "Type something first"
	elseif string.find(words, "[^A-Z0-9 ]") then
		return nil, "Letters, numbers and spaces only"
	elseif #words > most then
		return nil, `{most} characters at most`
	end
	return words, nil
end

-- Has a plate made (or a boat's or plane's name painted on), buying plates first if they haven't: it's
-- paid for once, then every change is free, one a minute. Yields (the filter).
function LooksService.setPlate(player: Player, carType: unknown, text: unknown, price: unknown): (boolean, string?)
	local look = Looks.get("plate.custom") :: Looks.Look
	local data = PlayerDataService.get(player)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	elseif not Looks.Enabled or typeof(carType) ~= "string" then
		return false, "Bad request"
	elseif not data then
		return false, "Still loading your save"
	elseif not DealershipService.owns(player, carType) then
		return false, "You don't own that one"
	elseif not Looks.fits("plate", carType) then
		return false, "There's nowhere on it for one"
	end
	local words, why = LooksService.plateWords(text, carType)
	if not words then
		return false, why
	end
	local cost = look.price :: number
	if not LooksService.unlocked(player, look) then
		if price ~= cost then
			return false, "Check the price first"
		elseif EconomyService.balance(player, "dirty") < cost then
			return false, "Not enough dirty cash"
		end
	end
	local known = passed[player] or {}
	passed[player] = known
	if not known[words] then
		local wait = Config.BodyShop.PlateSeconds - (os.clock() - (lastPlate[player] or -math.huge))
		if wait > 0 then
			return false, `The next one's ready in {math.ceil(wait)} seconds`
		end
		lastPlate[player] = os.clock()
		if not filtered(words, player.UserId) then
			return false, "They won't make that one"
		end
		-- (they may have left, or spent it, meanwhile)
		if PlayerDataService.get(player) ~= data or passed[player] ~= known then
			return false, "Didn't go through"
		end
		known[words] = true
	end
	if not LooksService.unlocked(player, look) then
		if not EconomyService.spend(player, "dirty", cost, "bodyShop") then
			return false, "Not enough dirty cash"
		end
		data.looks[look.id] = true
		Analytics.event(player, "LookBought", cost, { look.id })
	end
	data.plates[carType] = words
	local worn = data.worn[carType] or {}
	worn.plate = look.id
	data.worn[carType] = worn
	redress(player, carType)
	return true, nil
end

export type LooksView = {
	enabled: boolean,
	-- slot -> whether there's anything to pick in it
	available: { [string]: boolean },
	-- whether there are wraps, and what each of their plates says
	wraps: boolean,
	plates: { [string]: string },
	unlocked: { [string]: boolean },
	-- look id -> how far along the feat that gives it is
	progress: { [string]: number },
	worn: { [string]: Looks.Worn },
}

function LooksService.view(player: Player): LooksView
	local data = PlayerDataService.get(player)
	local view: LooksView = { enabled = Looks.Enabled, available = {}, wraps = template("Wraps") ~= nil, plates = if data then data.plates else {}, unlocked = {}, progress = {}, worn = {} }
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
		lastHorn[player], passed[player], lastPlate[player] = nil, nil, nil
	end)
	-- the showroom shows the rims and wraps too
	local stock = ReplicatedStorage:FindFirstChild("Showroom")
	for _, name in { "Rims", "Wraps" } do
		local parts = template(name)
		if parts and stock then
			parts:Clone().Parent = stock
		end
	end
end
function LooksService.debugPlateReset(player: Player)
	lastPlate[player] = nil
end

return LooksService
