--!strict
-- Filling up without getting out: the glowing border round a gas station's forecourt (or an airfield's
-- lot, or a mooring) for whoever's driving something that fills up there, and the prompt at the wheel
-- once they're in it and slow. The server does the filling (VehicleService.fill). The border shows
-- from a little way off, brighter when the tank's low, and only to the driver.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local FuelZones = require(ReplicatedStorage.Shared.FuelZones)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehicleController = require(script.Parent.VehicleController)

local FuelController = {}

local FUEL = Config.Vehicles.Fuel
local fillUp = Remotes.event("FillUp")

-- seen from this far outside the zone, and at its fullest from this far
local SEEN = 170
local FULL = 60
local WALL = 10
local COLOR = Color3.fromRGB(255, 196, 72)
local LOW_COLOR = Color3.fromRGB(255, 128, 58)
local FILL_COLOR = Color3.fromRGB(112, 236, 132)

type Border = { folder: Folder, lines: { Part }, fades: { Frame } }
local borders: { [FuelZones.Zone]: Border } = {}
local shown: FuelZones.Zone? = nil
local strength = 0

local function plain(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

-- A bright line on the ground along each side, with light rising off it and fading out.
local function build(zone: FuelZones.Zone): Border
	local folder = Instance.new("Folder")
	folder.Name = "FuelBorder"
	local border: Border = { folder = folder, lines = {}, fades = {} }
	local h = zone.half
	for i, side in { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } } do
		local along = if side[1] == 0 then h.X * 2 else h.Y * 2
		local middle = CFrame.new(zone.at + Vector3.new(side[1] * h.X, 0, side[2] * h.Y)) * CFrame.Angles(0, if side[1] == 0 then 0 else math.pi / 2, 0)
		table.insert(border.lines, plain({
			Name = "Line",
			Size = Vector3.new(along + (if i <= 2 then 0.7 else -0.7), 0.12, 0.7),
			CFrame = middle * CFrame.new(0, 0.1, 0),
			Material = Enum.Material.Neon,
			Parent = folder,
		}))
		local wall = plain({
			Name = "Wall",
			Size = Vector3.new(along, WALL, 0.05),
			CFrame = middle * CFrame.new(0, WALL / 2 + 0.1, 0),
			Transparency = 1,
			Parent = folder,
		})
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.LightInfluence = 0
			gui.Brightness = 2.5
			gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			gui.CanvasSize = Vector2.new(64, 64)
			gui.Parent = wall
			local fade = Instance.new("Frame")
			fade.Size = UDim2.fromScale(1, 1)
			fade.BorderSizePixel = 0
			fade.Parent = gui
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = 90
			gradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.8),
				NumberSequenceKeypoint.new(1, 0.1),
			})
			gradient.Parent = fade
			table.insert(border.fades, fade)
		end
	end
	return border
end

local function paint(border: Border, alpha: number, color: Color3)
	for _, line in border.lines do
		line.Transparency = 1 - alpha
		line.Color = color
	end
	for _, fade in border.fades do
		fade.BackgroundTransparency = 1 - alpha * 0.85
		fade.BackgroundColor3 = color
	end
end

-- The border that's showing and how brightly (0 to 1), for tests.
function FuelController.showing(): (FuelZones.Zone?, number)
	return shown, strength
end

local prompt: ProximityPrompt
local perch: Attachment

local function setPrompt(car: Model?, on: boolean, fillingUp: boolean, price: number)
	local chassis = car and car.PrimaryPart
	if on and chassis then
		if perch.Parent ~= chassis then
			perch.Parent = chassis
			perch.Position = Vector3.new(0, 1.5, 0)
		end
		prompt.ActionText = if fillingUp then "Stop" else "Fill up"
		prompt.ObjectText = if fillingUp then "Filling up…" else `Fuel · ${price}`
	end
	prompt.Enabled = on and chassis ~= nil
end

-- (the pumps' own prompts are for someone on foot)
local pumpsOn = true
local function setPumps(on: boolean)
	if on == pumpsOn then
		return
	end
	pumpsOn = on
	for _, pump in CollectionService:GetTagged(Config.Tags.FuelPump) do
		local own = pump:FindFirstChildOfClass("ProximityPrompt")
		if own then
			own.Enabled = on
		end
	end
end

local function update(dt: number)
	local state = VehicleController.getState()
	local car = state and state.isDriver and state.car or nil
	local chassis = car and car.PrimaryPart
	local fuel = car and car:GetAttribute("Fuel")
	if not car or not chassis or typeof(fuel) ~= "number" then
		setPumps(true)
		setPrompt(nil, false, false, 0)
		strength = 0
		if shown then
			borders[shown].folder.Parent = nil
			shown = nil
		end
		return
	end
	setPumps(false)
	local kind = FuelZones.kindOf(car:GetAttribute("VehicleType") :: string?)
	local zone, gap = FuelZones.nearest(kind, chassis.Position)
	local target = if zone then math.clamp((SEEN - gap) / (SEEN - FULL), 0, 1) else 0
	local want = if target > 0 then zone else nil
	if want ~= shown then
		if shown then
			borders[shown].folder.Parent = nil
		end
		shown = want
		strength = 0
		if want then
			local border = borders[want] or build(want)
			borders[want] = border
			border.folder.Parent = workspace
		end
	end
	local fillingUp = car:GetAttribute("Filling") == true
	if shown then
		local low = fuel <= FUEL.LowAt
		-- (a full tank only needs a hint of it; a low one pulses)
		local level = if low then 0.9 + math.sin(os.clock() * 4) * 0.1 elseif fuel > 90 and not fillingUp then 0.45 else 0.85
		strength += (target * level - strength) * math.min(1, dt * 5)
		paint(borders[shown], strength * (if fillingUp then 0.6 else 1), if fillingUp then FILL_COLOR elseif low then LOW_COLOR else COLOR)
	end
	local inside = zone ~= nil and FuelZones.inside(kind, chassis.Position) ~= nil
	local slow = chassis.AssemblyLinearVelocity.Magnitude <= FUEL.FillSpeed
	setPrompt(car, inside and slow and (fillingUp or fuel <= 99), fillingUp, math.max(1, math.floor(100 - fuel)) * FUEL.PricePerPercent)
end

function FuelController.init()
	perch = Instance.new("Attachment")
	perch.Name = "FillUpAt"
	prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FillUp"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = perch
	prompt.Triggered:Connect(function()
		fillUp:FireServer()
	end)
	-- (it went with the last car, if that's gone)
	perch.Destroying:Connect(function()
		task.defer(FuelController.init)
	end)
	if not FuelController.started then
		FuelController.started = true
		RunService.Heartbeat:Connect(update)
	end
end
FuelController.started = false

return FuelController
