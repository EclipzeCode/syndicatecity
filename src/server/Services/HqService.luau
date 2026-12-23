--!strict
-- Inside a syndicate's headquarters (OutfitService holds what it is and what's been added; HqRooms builds
-- it). Members go in at its door; the room is far under it, so the map still says where they are. It's
-- put up when the first of them goes in and taken down once it's empty.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Outfits = require(script.Parent.Parent.Jobs.Outfits)
local HqRooms = require(script.Parent.Parent.Vehicles.HqRooms)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local DealershipService = require(script.Parent.DealershipService)
local HeatService = require(script.Parent.HeatService)
local OutfitService = require(script.Parent.OutfitService)
local PvpService = require(script.Parent.PvpService)
local VehicleService = require(script.Parent.VehicleService)

-- how far under its door a room is, and what's between one and the next
local DOWN, APART = 220, 30
local EMPTY_SECONDS = 45

local HqService = {}

local notice = Remotes.event("Notice")
type Open = { room: HqRooms.Room, base: CFrame, slot: number, looks: string, emptyAt: number? }
local rooms: { [string]: Open } = {}
-- who's inside which
local inside: { [Player]: string } = {}
local home: Folder

local function carsOf(player: Player): { HqRooms.Car }
	local list = {}
	-- everyone's best, dearest first
	for _, member in OutfitService.members(player) do
		local best, price = nil, -1
		for _, car in Config.Dealership.Cars do
			if car.Price > price and DealershipService.owns(member, car.Type) then
				best, price = car.Type, car.Price
			end
		end
		if best then
			table.insert(list, { type = best, color = DealershipService.colorFor(member, best), owner = member.DisplayName, price = price })
		end
	end
	table.sort(list, function(a, b)
		return if a.price ~= b.price then a.price > b.price else a.owner < b.owner
	end)
	return list :: any
end

-- The bays of the two parking lots nearest a door: that's where the garage comes out.
local function baysNear(position: Vector3): { CFrame }
	local lots: { { screen: Instance, distance: number } } = {}
	for _, screen in CollectionService:GetTagged(Config.Tags.CarKiosk) do
		if screen:IsA("BasePart") and not screen:GetAttribute("Inside") and screen:FindFirstChild("Bay") then
			table.insert(lots, { screen = screen, distance = (screen.Position - position).Magnitude })
		end
	end
	table.sort(lots, function(a, b)
		return a.distance < b.distance
	end)
	local list = {}
	for i = 1, math.min(2, #lots) do
		for _, bay in lots[i].screen:GetChildren() do
			if bay.Name == "Bay" and bay:IsA("BasePart") then
				table.insert(list, bay.CFrame)
			end
		end
	end
	return list
end

-- What the room shows, so it's only built again when that changes.
local function looksOf(outfit: Outfits.Outfit, cars: { HqRooms.Car }): string
	local bits = { outfit.hq, outfit.name, tostring(outfit.color) }
	for _, upgrade in Config.Outfits.HQ.Upgrades do
		table.insert(bits, if outfit.hqUp[upgrade.Id] then "1" else "0")
	end
	if outfit.hqUp.trophies then
		for _, trophy in Outfits.trophies(outfit) do
			table.insert(bits, tostring(trophy.have))
		end
	end
	if outfit.hqUp.garage then
		for i = 1, math.min(3, #cars) do
			table.insert(bits, cars[i].type .. cars[i].owner .. cars[i].color:ToHex())
		end
	end
	return table.concat(bits, "|")
end

local function step(player: Player, to: CFrame)
	local character = player.Character
	if character then
		pcall(function()
			player:RequestStreamAroundAsync(to.Position, 4)
		end)
		character:PivotTo(to)
	end
end

local function leave(player: Player)
	if not inside[player] then
		return
	end
	local door = OutfitService.hqDoor(player)
	local open = rooms[inside[player]]
	inside[player] = nil
	player:SetAttribute("InHq", nil)
	local at = if door then door.CFrame elseif open then open.base * CFrame.new(0, DOWN + open.slot * APART, 0) else nil
	if at then
		local out = at.Position + at.LookVector * 5 + Vector3.new(0, 3, 0)
		step(player, CFrame.lookAlong(out, at.LookVector))
	end
end

-- Puts the room up, or brings it up to date.
local function open(player: Player, outfit: Outfits.Outfit, door: BasePart): Open
	local cars = if outfit.hqUp.garage then carsOf(player) else {}
	local looks = looksOf(outfit, cars)
	local have = rooms[outfit.id]
	if have and have.looks == looks then
		return have
	end
	local slot = if have then have.slot else 1
	if not have then
		local used = {}
		for _, other in rooms do
			used[other.slot] = true
		end
		while used[slot] do
			slot += 1
		end
	end
	local base = if have then have.base else CFrame.lookAlong(door.Position - Vector3.new(0, DOWN + slot * APART, 0), door.CFrame.LookVector * Vector3.new(1, 0, 1))
	local room = HqRooms.build(home, base, outfit, cars, baysNear(door.Position))
	room.exit.Triggered:Connect(leave)
	if room.kiosk then
		VehicleService.addKiosk(room.kiosk)
	end
	if have then
		have.room.model:Destroy()
	end
	local new: Open = { room = room, base = base, slot = slot, looks = looks, emptyAt = nil }
	rooms[outfit.id] = new
	return new
end

function HqService.enter(player: Player, name: string): (boolean, string?)
	local outfit, door = OutfitService.of(player), OutfitService.hqDoor(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not outfit or not door or door.Name ~= name then
		return false, "It's locked"
	elseif not character or not humanoid or humanoid.Health <= 0 or inside[player] or (character:GetPivot().Position - door.Position).Magnitude > 20 then
		return false, "Get to the door"
	elseif HeatService.isWanted(player) then
		return false, "Not with the police watching. Lose them first."
	elseif player:GetAttribute("HasCargo") then
		return false, "Drop the load off first"
	elseif player:GetAttribute("OnDuty") then
		return false, "Not on a police shift"
	end
	local there = open(player, outfit, door)
	inside[player] = outfit.id
	player:SetAttribute("InHq", true)
	step(player, there.room.inside)
	return true, nil
end

function HqService.isInside(player: Player): boolean
	return inside[player] ~= nil
end

local function tick_()
	for _, player in Players:GetPlayers() do
		local door = OutfitService.hqDoor(player)
		local name = if door then door.Name else nil
		if player:GetAttribute("HqDoor") ~= name then
			player:SetAttribute("HqDoor", name)
		end
		local id = inside[player]
		if not id then
			continue
		end
		local room, outfit = rooms[id], OutfitService.of(player)
		local character = player.Character
		-- (arrested, respawned or brought somewhere else)
		if not room or not character or (character:GetPivot().Position - room.base.Position).Magnitude > 70 then
			inside[player] = nil
			player:SetAttribute("InHq", nil)
		elseif not outfit or outfit.id ~= id or outfit.hq == "" or not door then
			-- it's been sold, or they've been thrown out
			leave(player)
		else
			open(player, outfit, door)
		end
	end
	local now = os.clock()
	for id, room in table.clone(rooms) do
		local someone = false
		for _, where in inside do
			someone = someone or where == id
		end
		if someone then
			room.emptyAt = nil
		else
			room.emptyAt = room.emptyAt or now
			if now - (room.emptyAt :: number) > EMPTY_SECONDS then
				room.room.model:Destroy()
				rooms[id] = nil
			end
		end
	end
end

function HqService.init()
	home = Instance.new("Folder")
	home.Name = "Headquarters"
	home.Parent = workspace
	for _, door in CollectionService:GetTagged(Config.Tags.HideoutDoor) do
		if door:IsA("BasePart") and (Config.Outfits.HQ :: any)[door:GetAttribute("Kind") :: string] then
			local prompt = PropKit.prompt(door, "HqEnter", "Go inside", "Your headquarters", { reach = 10, key = Enum.KeyCode.F, pad = Enum.KeyCode.ButtonB, down = -72 })
			prompt:SetAttribute("Door", door.Name)
			CollectionService:AddTag(prompt, "HqPrompt")
			prompt.Triggered:Connect(function(player)
				local ok, why = HqService.enter(player, door.Name)
				if not ok then
					notice:FireClient(player, "info", why or "Not right now")
				end
			end)
		end
	end
	OutfitService.setInside(HqService.isInside)
	DealershipService.setDiscount(function(player)
		local outfit = OutfitService.of(player)
		return if outfit and outfit.hq ~= "" and outfit.hqUp.workshop then Outfits.hqUpgrade("workshop").Discount else 0
	end)
	-- (nobody fights in there)
	PvpService.addGround({
		allow = function(attacker, victim)
			return if inside[attacker] or inside[victim] then false else nil
		end,
	})
	VehicleService.onInsideOut(function(player, _screen, car)
		local seat = car:FindFirstChild("DriverSeat")
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not inside[player] or not car.PrimaryPart or not humanoid then
			return
		end
		inside[player] = nil
		player:SetAttribute("InHq", nil)
		step(player, car.PrimaryPart.CFrame * CFrame.new(-7, 2, 0))
		task.wait(0.3)
		if seat and seat:IsA("VehicleSeat") and not seat.Occupant and humanoid.Health > 0 and car.Parent then
			seat:Sit(humanoid)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		inside[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1.5)
			tick_()
		end
	end)
end

-- Studio test hooks (see Tools.ServerTestsFronts)

function HqService.debugTick()
	tick_()
end

function HqService.debugRoom(player: Player): any
	local outfit = OutfitService.of(player)
	return if outfit then rooms[outfit.id] else nil
end

function HqService.debugLeave(player: Player)
	leave(player)
end

return HqService
