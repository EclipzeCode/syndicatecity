--!strict
-- Day/night cycle. Street lights (tagged "StreetLight" by MapBuilder) switch on after dusk, and so
-- do the headlights of AI cars (police and traffic, registered with autoHeadlights) and, one by
-- one, the lit windows of the buildings (tagged "NightWindow").
--
-- Also the GPS's places: the spots worth driving to (fuel, the bank, police, black-market
-- vendors, the dealership and garage, the motel, the jail), found from the map's tags and
-- published as ReplicatedStorage.GpsPlaces (one Vector3Value each, Name = what the GPS calls it,
-- Kind attribute), since the parts themselves may not be streamed in on a client.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local FuelZones = require(ReplicatedStorage.Shared.FuelZones)
local CarFactory = require(script.Parent.Parent.Vehicles.CarFactory)

local WorldService = {}

local AUTO_TAG = "AutoHeadlights"

local function isNight(clock: number): boolean
	return clock >= 18.3 or clock < 6.2
end

function WorldService.isNight(): boolean
	return isNight(Lighting.ClockTime)
end

-- Lets the day/night cycle drive this car's headlights from now on (AI cars; players use L).
function WorldService.autoHeadlights(car: Model)
	CollectionService:AddTag(car, AUTO_TAG)
	CarFactory.setHeadlights(car, WorldService.isNight())
end

-- Groups points closer than `radius` together; returns each group's middle.
local function cluster(points: { Vector3 }, radius: number): { Vector3 }
	local groups: { { Vector3 } } = {}
	for _, p in points do
		local home
		for _, g in groups do
			if (g[1] - p).Magnitude <= radius then
				home = g
				break
			end
		end
		if home then
			table.insert(home, p)
		else
			table.insert(groups, { p })
		end
	end
	local out = {}
	for _, g in groups do
		local sum = Vector3.zero
		for _, p in g do
			sum += p
		end
		table.insert(out, sum / #g)
	end
	return out
end

local function tagged(tag: string): { BasePart }
	local out = {}
	for _, p in CollectionService:GetTagged(tag) do
		if p:IsA("BasePart") then
			table.insert(out, p)
		end
	end
	return out
end

-- The name of the job point (pickup or dropoff) nearest `position` within `range`, if any.
local function nearbyPointName(position: Vector3, range: number): string?
	local best, bestName = range, nil
	for _, tag in { Config.Tags.Pickup, Config.Tags.Dropoff } do
		for _, p in tagged(tag) do
			local d = (p.Position - position).Magnitude
			if d < best then
				best, bestName = d, p.Name
			end
		end
	end
	return bestName
end

-- The name of the town (the GPS's place labels: Syndicate City, Pinehaven) nearest `position`.
local function townName(position: Vector3): string?
	local map = workspace:FindFirstChild("Map")
	local areas = map and map:FindFirstChild("GpsAreas")
	local best, bestName = math.huge, nil
	for _, value in (if areas then areas:GetChildren() else {}) do
		local text = value:GetAttribute("Text")
		if value:IsA("Vector3Value") and value:GetAttribute("Kind") == "label" and typeof(text) == "string" then
			local d = (value.Value - position).Magnitude
			if d < best then
				best, bestName = d, text
			end
		end
	end
	return bestName
end

-- Builds ReplicatedStorage.GpsPlaces from the map's tags. Returns how many places it found.
function WorldService.publishPlaces(): number
	local old = ReplicatedStorage:FindFirstChild("GpsPlaces")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "GpsPlaces"
	local count = 0
	local function add(name: string, kind: string, position: Vector3)
		local value = Instance.new("Vector3Value")
		value.Name = name
		value.Value = position
		value:SetAttribute("Kind", kind)
		value.Parent = folder
		count += 1
	end
	local T = Config.Tags
	local pumps = {}
	for _, p in tagged(T.FuelPump) do
		table.insert(pumps, p.Position)
	end
	for i, middle in cluster(pumps, 90) do
		local town = townName(middle)
		local zone, gap = FuelZones.nearest("car", middle)
		town = if zone and gap < 40 then zone.name else town
		add(nearbyPointName(middle, 160) or (if town then `{town} Gas` else `Gas pumps {i}`), "gas", middle)
	end
	for _, p in tagged(T.Bank) do
		add(p.Name, "bank", p.Position)
	end
	if Config.Backlot.Enabled then
		add("The Backlot", "hangout", Config.Backlot.At.Position + Config.Backlot.LotAt)
	end
	for _, p in tagged(T.PoliceRelease) do
		add("Central Precinct", "police", p.Position)
	end
	for _, p in tagged(T.JailRelease) do
		add("Ironhold Penitentiary", "jail", p.Position)
	end
	for _, p in tagged(T.Vendor) do
		add(p.Name, "market", p.Position)
	end
	for _, p in tagged(T.Dealer) do
		add(p.Name, "dealer", p.Position)
	end
	for _, p in tagged(T.ChopShop) do
		add(p.Name, "garage", p.Position)
	end
	for _, p in tagged(T.BodyCounter) do
		add(p.Name, "garage", p.Position)
	end
	-- Slackwater's: where to sell, where there's work, and where the stalls are at night
	local stalls = CollectionService:GetTagged(T.NightStall)
	if #stalls > 0 then
		local people = Config.Slackwater.Places
		add("Last Chance Pawn", "market", people.Pawn)
		add("The Drowned Anchor", "market", people.Bar)
		add("Night market", "market", people.Market)
	end
	-- v0.4 M5: the crash pads' doors
	for _, p in tagged(T.CrashPad) do
		add((p:GetAttribute("DisplayName") :: string?) or p.Name, "pad", p.Position)
	end
	-- v0.7 what can be robbed: one pin per place, the villas together
	local venues: { [string]: { Vector3 } } = {}
	for _, p in tagged(T.RobSpot) do
		local venue = (p:GetAttribute("Venue") :: string?) or p.Name
		local name = if string.sub(venue, 1, 6) == "Villa " then "Villas" else venue
		venues[name] = venues[name] or {}
		table.insert(venues[name], p.Position)
	end
	for name, positions in venues do
		local sum = Vector3.zero
		for _, position in positions do
			sum += position
		end
		add(name, "rob", sum / #positions)
	end
	-- v0.6 the boat and plane offices (where they're bought and taken out)
	local offices = tagged(T.CraftDealer)
	for _, p in offices do
		local vehicleType = p:GetAttribute("VehicleType")
		add((p:GetAttribute("Lot") :: string?) or p.Name, if vehicleType == "Boat" then "marina" else "airstrip", p.Position)
	end
	-- the motel's car kiosk (the dealership's own bays are the dealership)
	local bays = {}
	for _, p in tagged(T.CarSpawn) do
		-- v0.4 boat and plane pads are their own places (their offices, once there are any)
		local vehicleType = p:GetAttribute("VehicleType")
		if vehicleType == "Boat" or vehicleType == "Plane" then
			if #offices == 0 then
				add((p:GetAttribute("Lot") :: string?) or vehicleType, if vehicleType == "Boat" then "marina" else "airstrip", p.Position)
			end
			continue
		end
		local nearDealer = false
		for _, dealer in tagged(T.Dealer) do
			nearDealer = nearDealer or (dealer.Position - p.Position).Magnitude < 150
		end
		if not nearDealer then
			table.insert(bays, p.Position)
		end
	end
	for _, p in tagged(T.CarKiosk) do
		if p:GetAttribute("Lot") == "Motel parking" then
			table.insert(bays, p.Position)
		end
	end
	for _, middle in cluster(bays, 120) do
		add("Motel", "motel", middle)
	end
	folder.Parent = ReplicatedStorage
	return count
end

local function setStreetLights(on: boolean)
	for _, lamp in CollectionService:GetTagged("StreetLight") do
		local light = lamp:FindFirstChildWhichIsA("Light")
		if light then
			light.Enabled = on
		end
		if lamp:IsA("BasePart") then
			lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
	end
	for _, car in CollectionService:GetTagged(AUTO_TAG) do
		if car:IsA("Model") then
			CarFactory.setHeadlights(car, on)
		end
	end
end

-- Building windows that glow at night (tagged NightWindow by MapBuilder, which gives each its
-- OnAt and OffAt hours and its NightColor): they come on one by one through the dusk and some
-- go dark again after midnight, so the city never switches on or off all at once.
local function windowLit(glass: Instance, clock: number): boolean
	local onAt = glass:GetAttribute("OnAt")
	local offAt = glass:GetAttribute("OffAt")
	if typeof(onAt) ~= "number" or typeof(offAt) ~= "number" then
		return false
	end
	return clock >= onAt or clock < offAt
end

local function updateNightWindows(clock: number)
	for _, glass in CollectionService:GetTagged("NightWindow") do
		if not glass:IsA("BasePart") then
			continue
		end
		local lit = windowLit(glass, clock)
		if glass:GetAttribute("Lit") == lit then
			continue
		end
		glass:SetAttribute("Lit", lit)
		local color = glass:GetAttribute(if lit then "NightColor" else "DayColor")
		if typeof(color) == "Color3" then
			glass.Color = color
		end
		glass.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		local seeThrough = glass:GetAttribute("NightTransparency")
		glass.Transparency = if lit and typeof(seeThrough) == "number" then seeThrough else 0
	end
end

-- v0.10 Gates that open for whoever comes up (Joule Heights'): each leaf tagged AutoGate slides by its
-- Open attribute while a vehicle is within GATE_REACH of it, or somebody on foot within WALK_REACH, and
-- back once nobody is.
local GATE_REACH = 45
local WALK_REACH = 30
local GATE_SECONDS = 1.6
local gates: { [BasePart]: { closed: CFrame, open: boolean } } = {}

function WorldService.gateOpen(leaf: BasePart): boolean
	local gate = gates[leaf]
	return gate ~= nil and gate.open
end

-- Where a gate's leaf stands when it's shut (tests).
function WorldService.gateShutAt(leaf: BasePart): Vector3?
	local gate = gates[leaf]
	return if gate then gate.closed.Position else nil
end

local function updateGates()
	local vehicles = workspace:FindFirstChild("Vehicles")
	local spots = {}
	for _, car in (if vehicles then vehicles:GetChildren() else {}) do
		if car:IsA("Model") then
			table.insert(spots, car:GetPivot().Position)
		end
	end
	local walkers = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character.PrimaryPart
		if root then
			table.insert(walkers, root.Position)
		end
	end
	for leaf, gate in gates do
		if not leaf.Parent then
			gates[leaf] = nil
			continue
		end
		local near = false
		for _, at in spots do
			near = near or (at - gate.closed.Position).Magnitude < GATE_REACH
		end
		for _, at in walkers do
			near = near or (at - gate.closed.Position).Magnitude < WALK_REACH
		end
		if near ~= gate.open then
			gate.open = near
			local slide = leaf:GetAttribute("Open")
			local goal = if near and typeof(slide) == "Vector3" then gate.closed + slide else gate.closed
			TweenService:Create(leaf, TweenInfo.new(GATE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = goal }):Play()
		end
	end
end

function WorldService.init()
	WorldService.publishPlaces()
	for _, leaf in CollectionService:GetTagged(Config.Tags.AutoGate) do
		if leaf:IsA("BasePart") then
			gates[leaf] = { closed = leaf.CFrame, open = false }
		end
	end
	task.spawn(function()
		while true do
			task.wait(0.25)
			updateGates()
		end
	end)
	Lighting.ClockTime = Config.DayNight.StartClockTime
	local hoursPerSecond = 24 / (Config.DayNight.CycleMinutes * 60)
	local lightsOn = isNight(Lighting.ClockTime)
	setStreetLights(lightsOn)
	updateNightWindows(Lighting.ClockTime)

	local windowTimer = 0
	RunService.Heartbeat:Connect(function(dt)
		Lighting.ClockTime = (Lighting.ClockTime + dt * hoursPerSecond) % 24
		windowTimer += dt
		if windowTimer >= 1 then
			windowTimer = 0
			updateNightWindows(Lighting.ClockTime)
		end
		local night = isNight(Lighting.ClockTime)
		if night ~= lightsOn then
			lightsOn = night
			setStreetLights(night)
		end
	end)
end

return WorldService
