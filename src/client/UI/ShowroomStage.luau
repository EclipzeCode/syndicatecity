--!strict
-- The room vehicles are shown in: a turntable under studio lights in a round hall of its own, under
-- the map, built on this client only and only while it's open. The camera moves there; the
-- vehicle turns slowly by itself, and can be turned, tipped and zoomed (DealerController passes the
-- drags on). Models come from ReplicatedStorage.Showroom (server: DealershipService).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GunFinishes = require(ReplicatedStorage.Shared.GunFinishes)
local Looks = require(ReplicatedStorage.Shared.Looks)
local LightingPresets = require(ReplicatedStorage.Shared.LightingPresets)

local BoostFx = require(script.Parent.Parent.Controllers.BoostFx)

local ShowroomStage = {}

-- its middle: this far under wherever the player is (somewhere far off, the engine takes seconds to
-- light it, and it opens dark)
local HOME = CFrame.new(0, -170, 0)
local UNDER = 170
local FOV = 38
local ROOM = 125
local HEIGHT = 80
local SIDES = 28
-- how fast it turns by itself (radians a second), and how long after a drag it starts again
local IDLE_TURN = 0.28
local IDLE_AFTER = 2.5

local rgb = Color3.fromRGB
-- how strong the key, fill and back lights are, from 22 studs off
local POWER = { 0.7, 0.3, 0.6 }
local FLOOR = rgb(64, 52, 96)
local WALL = rgb(58, 46, 104)
local AMBIENT = rgb(142, 138, 158)

-- a gun room's: much darker
local DEN_FLOOR, DEN_WALL, DEN_DISC = rgb(74, 58, 48), rgb(80, 60, 50), rgb(104, 84, 72)

type Look = { accent: Color3, water: boolean?, den: boolean? }

local room: Model? = nil
local rim: { BasePart } = {}
local glow: { BasePart } = {}
local walls: { BasePart } = {}
local floor: BasePart? = nil
local lights: { Light } = {}
local disc: BasePart? = nil
local current: Model? = nil
local restore: (() -> ())? = nil

-- how the vehicle is turned: `yaw` moves toward `yawGoal`
local yaw, yawGoal = 0, 0
local pitch, pitchGoal = 0, 0
local zoom, zoomGoal = 1, 1
local touchedAt = -math.huge
-- its back is to the camera, for its flames or smoke, and it stays that way rather than going round
local behind = false
local reach, tall = 9, 5
-- how high the middle of it is, and whether it's a gun: held over a snugger turntable, and swung
-- from side to side rather than all the way round
local aim = 2.1
local held, shownAt = false, 0
local SWAY, SWAY_SPEED = 0.7, 0.55
-- its paint, for a pearl finish (which turns with it)
local pearl: Color3? = nil
-- an underglow, or smoke, whose color moves
local moving: Looks.Look? = nil
local puffs: { ParticleEmitter } = {}
-- where on the screen it should sit: the middle (-1 to 1 across and up) and share of the free space
local spot = { x = 0, y = 0, width = 1, height = 1 }
local shift = { x = 0, y = 0 }

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local UP = CFrame.Angles(0, 0, math.rad(90)) -- lays a cylinder's length along Y

local function build(): Model
	local model = Instance.new("Model")
	model.Name = "ShowroomStage"
	floor = part(model, { Name = "Floor", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, ROOM * 2 + 8, ROOM * 2 + 8), CFrame = HOME * CFrame.new(0, -2.2, 0) * UP, Color = FLOOR, Reflectance = 0.12 })
	part(model, { Name = "Ceiling", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, ROOM * 2 + 8, ROOM * 2 + 8), CFrame = HOME * CFrame.new(0, HEIGHT, 0) * UP, Color = rgb(24, 20, 44), CastShadow = true })
	disc = part(model, { Name = "Turntable", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 26, 26), CFrame = HOME * CFrame.new(0, -0.6, 0) * UP, Color = rgb(70, 62, 112), Reflectance = 0.1 })
	-- the walls: tall panels, every other one a little proud of the rest, over a strip of light
	local wide = 2 * ROOM * math.tan(math.pi / SIDES) + 0.5
	for i = 0, SIDES - 1 do
		local at = HOME * CFrame.Angles(0, i / SIDES * math.pi * 2, 0) * CFrame.new(0, 0, -ROOM)
		local proud = i % 2 == 0
		table.insert(walls, part(model, { Name = "Wall", Size = Vector3.new(wide, HEIGHT + 4, 2), CFrame = at * CFrame.new(0, HEIGHT / 2 - 2, if proud then 1.5 else 0), Color = if proud then WALL else WALL:Lerp(rgb(38, 32, 66), 0.35), CastShadow = true }))
		table.insert(glow, part(model, { Name = "WallGlow", Size = Vector3.new(wide, 0.8, 0.5), CFrame = at * CFrame.new(0, 0.6, 3), Material = Enum.Material.Neon }))
		if proud then
			table.insert(glow, part(model, { Name = "WallGlow", Size = Vector3.new(0.7, HEIGHT * 0.62, 0.4), CFrame = at * CFrame.new(0, HEIGHT * 0.36, 2.8), Material = Enum.Material.Neon }))
		end
	end
	-- the turntable's lit rim, in short bars
	for i = 0, 47 do
		table.insert(rim, part(model, { Name = "Rim", Size = Vector3.new(1, 0.35, 0.35), Material = Enum.Material.Neon }))
	end
	-- the lights: a key from the front, a cooler fill across from it, one behind for the edges and
	-- a soft one overhead (placed for each vehicle's size in fit)
	for _, def in { { "Key", POWER[1], rgb(255, 244, 226), true }, { "Fill", POWER[2], rgb(205, 214, 255), false }, { "Back", POWER[3], rgb(255, 255, 255), false } } do
		local lamp = part(model, { Name = def[1], Size = Vector3.one, Transparency = 1 })
		local light = Instance.new("SpotLight")
		light.Brightness = def[2] :: number -- (POWER, once it's placed)
		light.Color = def[3] :: Color3
		light.Shadows = def[4] :: boolean
		light.Angle = 75
		light.Range = 120
		light.Face = Enum.NormalId.Front
		light.Parent = lamp
		table.insert(lights, light)
	end
	local over = part(model, { Name = "Over", Size = Vector3.one, Transparency = 1 })
	local soft = Instance.new("PointLight")
	soft.Brightness = 0.25
	soft.Range = 60
	soft.Shadows = false
	soft.Parent = over
	table.insert(lights, soft)
	model.WorldPivot = HOME
	return model
end

-- Sizes the turntable, rim and lights round a vehicle `reach` studs from its middle to its corners. `dim`
-- turns the lights down, for the white ones.
local function fit(dim: number)
	local radius = if held then math.min(reach + 1, 6) else reach + 3.5
	if disc then
		disc.Size = Vector3.new(1.2, radius * 2, radius * 2)
	end
	for i, bar in rim do
		bar.Size = Vector3.new(2 * radius * math.tan(math.pi / #rim) + 0.05, 0.35, 0.35)
		bar.CFrame = HOME * CFrame.Angles(0, (i - 1) / #rim * math.pi * 2, 0) * CFrame.new(0, -0.35, -radius - 0.1)
	end
	local middle = HOME * Vector3.new(0, if held then aim else tall * 0.4, 0)
	local away = math.min(reach * 1.5 + 10, 50)
	for i, from in { Vector3.new(0.75, 0.95, 0.9), Vector3.new(-1, 0.45, 0.75), Vector3.new(-0.3, 0.8, -1.1) } do
		local lamp = lights[i].Parent :: BasePart
		local at = middle + from.Unit * away
		lamp.CFrame = CFrame.lookAt(at, middle);
		(lights[i] :: any).Brightness = POWER[i] * (away / 22) ^ 0.7 * dim
	end
	(lights[4].Parent :: BasePart).CFrame = HOME * CFrame.new(0, tall + reach * 0.9 + 4, 0)
end

-- The same light in here whatever the time outside: early afternoon, with a bright even fill. (The
-- lamps take a few seconds to come up after the camera jumps this far, and it's never dark meanwhile.
-- LightingController sets the real time's light again on its next pass once this stops.)
local function mood()
	LightingPresets.apply(Lighting, LightingPresets.at(13))
	Lighting.Ambient, Lighting.OutdoorAmbient = AMBIENT, AMBIENT
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity *= 0.5
	end
end

local function step(dt: number)
	mood()
	local camera = workspace.CurrentCamera
	local model = current
	if not camera or not room then
		return
	end
	if os.clock() - touchedAt > IDLE_AFTER then
		yawGoal += if held or behind then SWAY * SWAY_SPEED * math.cos((os.clock() - shownAt) * SWAY_SPEED) * dt else IDLE_TURN * dt
		pitchGoal += (0 - pitchGoal) * math.min(1, dt * 1.5)
	end
	local ease = 1 - math.exp(-9 * dt)
	yaw += (yawGoal - yaw) * ease
	pitch += (pitchGoal - pitch) * ease
	zoom += (zoomGoal - zoom) * ease
	shift.x += (spot.x - shift.x) * ease
	shift.y += (spot.y - shift.y) * ease
	if model then
		model:PivotTo(HOME * CFrame.Angles(0, yaw, 0))
		local body = model:FindFirstChild("Body")
		if pearl and body and body:IsA("BasePart") then
			local seen = camera.CFrame.Position - body.Position
			body.Color = Looks.pearl(pearl, math.abs(seen.Unit:Dot(body.CFrame.RightVector)))
		end
		local color = moving and Looks.colorAt(moving, os.clock())
		if color and body and body:IsA("BasePart") then
			Looks.glowColor(body, color)
			for _, puff in puffs do
				puff.Color = ColorSequence.new(color)
			end
		end
	end
	-- far enough back that it fits the free part of the screen, whichever way it's turned
	local size = camera.ViewportSize
	local up = math.tan(math.rad(FOV) / 2)
	local across = up * size.X / math.max(size.Y, 1)
	local back = math.max(reach * 1.04 / (across * spot.width), (tall * 0.75 + reach * 0.3) / (up * spot.height))
	back = math.min((back + reach * 0.35) * zoom, ROOM - 8)
	local middle = HOME * Vector3.new(0, aim, 0)
	local tip = math.rad(13) + pitch
	local at = CFrame.new(middle) * CFrame.Angles(-tip, 0, 0) * CFrame.new(0, 0, back)
	-- (slid sideways, so that it's off the screen's middle without being turned)
	at *= CFrame.new(-shift.x * across * back, -shift.y * up * back, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	camera.CFrame = if at.Y < HOME.Y + 0.6 then at + Vector3.new(0, HOME.Y + 0.6 - at.Y, 0) else at
	camera.Focus = CFrame.new(middle)
end

-- Opens the room. `look`: its accent color, and whether the turntable's a pool (for the boat).
function ShowroomStage.open(look: Look)
	local camera = workspace.CurrentCamera
	if not room then
		room = build()
	end
	local model = room :: Model
	local character = Players.LocalPlayer.Character
	local at = if character then character:GetPivot().Position else Vector3.zero
	HOME = CFrame.new(at.X, math.min(at.Y, 60) - UNDER, at.Z)
	model:PivotTo(HOME)
	local wall = if look.den then DEN_WALL else WALL
	for _, p in glow do
		p.Color = look.accent:Lerp(wall, if look.den then 0.6 else 0.45)
	end
	-- (every other one's proud of the rest: see build)
	for i, p in walls do
		p.Color = if i % 2 == 1 then wall else wall:Lerp(if look.den then rgb(40, 29, 26) else rgb(38, 32, 66), 0.35)
	end
	if floor then
		floor.Color = if look.den then DEN_FLOOR else FLOOR
	end
	for _, p in rim do
		p.Color = look.accent
	end
	if disc then
		disc.Color = if look.water then rgb(46, 150, 190) elseif look.den then DEN_DISC else rgb(70, 62, 112)
		disc.Material = if look.water then Enum.Material.Glass else Enum.Material.SmoothPlastic
	end
	model.Parent = workspace
	if not restore and camera then
		local cameraType, fov = camera.CameraType, camera.FieldOfView
		RunService:BindToRenderStep("ShowroomStage", Enum.RenderPriority.Camera.Value + 5, step)
		restore = function()
			RunService:UnbindFromRenderStep("ShowroomStage")
			local now = workspace.CurrentCamera
			if now then
				now.CameraType = if cameraType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else cameraType
				now.FieldOfView = fov
			end
		end
	end
	shift.x, shift.y = spot.x, spot.y
end

function ShowroomStage.close()
	if restore then
		restore()
		restore = nil
	end
	if current then
		current:Destroy()
		current = nil
	end
	if room then
		room.Parent = nil
	end
end

-- Puts a vehicle on the turntable (swinging in the way it came from: `from` 1 right, -1 left).
-- For a gun (server: GunShopService) `gun` is its Shared/Weapons id, and `finish` what it's in.
local function put(vehicleType: string, color: Color3, aero: boolean, from: number?, worn: Looks.Worn?, gun: string?, finish: string?, words: string?)
	local stock = ReplicatedStorage:WaitForChild("Showroom", 5)
	local source = stock and stock:FindFirstChild(vehicleType)
	if not source or not room then
		return
	end
	if current then
		current:Destroy()
	end
	local model = source:Clone() :: Model
	local extents = model:GetAttribute("Extents")
	if typeof(extents) == "Vector3" then
		reach = Vector3.new(extents.X, 0, extents.Z).Magnitude / 2
		tall = extents.Y
	end
	if vehicleType == "Boat" then
		-- afloat rather than on its keel
		model.WorldPivot *= CFrame.new(0, 1, 0)
		tall -= 1
	end
	aim = (model:GetAttribute("Aim") :: number?) or tall * 0.42
	held, behind, shownAt = gun ~= nil, false, os.clock()
	current = model
	fit(if vehicleType == "Boat" or vehicleType == "Plane" then 0.45 else 1)
	yawGoal = math.rad((model:GetAttribute("Facing") :: number?) or 145)
	yaw = yawGoal + (from or 1) * 1.6
	pitch, pitchGoal = 0, 0
	zoom, zoomGoal = 1.12, 1
	touchedAt = os.clock() - IDLE_AFTER + 1
	if gun then
		GunFinishes.apply(model, gun, finish)
	else
		ShowroomStage.dress(color, aero, worn, words)
	end
	model:PivotTo(HOME * CFrame.Angles(0, yaw, 0))
	model.Parent = room
end

function ShowroomStage.show(vehicleType: string, color: Color3, aero: boolean, from: number?, worn: Looks.Worn?, words: string?)
	put(vehicleType, color, aero, from, worn, nil, nil, words)
end

function ShowroomStage.showGun(id: string, finish: string?, from: number?)
	pearl, moving = nil, nil
	put(`Gun_{id}`, Color3.new(), false, from, nil, id, finish)
end

-- Puts a finish on the gun on show.
function ShowroomStage.dressGun(id: string, finish: string?)
	if current then
		GunFinishes.apply(current, id, finish)
	end
end

-- Smoke off the back tires (a plane's: off its wingtips) of what's on show: in the look's color, or
-- as it comes.
local function showSmoke(model: Model, body: BasePart, center: CFrame, look: Looks.Look)
	local spots: { CFrame } = {}
	for _, name in { "WheelRL", "WheelRR", "WheelR" } do
		local tire = model:FindFirstChild(name)
		if tire and tire:IsA("BasePart") then
			table.insert(spots, body.CFrame:ToObjectSpace(CFrame.new(tire.Position) * body.CFrame.Rotation) * CFrame.new(0, -tire.Size.Y * 0.4, tire.Size.Y * 0.45))
		end
	end
	local plane = #spots == 0
	if plane then
		spots = { center * CFrame.new(-22, 4.2, -2), center * CFrame.new(22, 4.2, -2) }
	end
	for _, at in spots do
		local point = Instance.new("Attachment")
		point.Name = "ShowFx"
		point.CFrame = at
		local puff = Instance.new("ParticleEmitter")
		puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
		puff.Color = ColorSequence.new(look.color or Color3.fromRGB(232, 232, 236))
		puff.LightInfluence = 0.3
		puff.Lifetime = NumberRange.new(0.9, 1.6)
		puff.Speed = if plane then NumberRange.new(14, 16) else NumberRange.new(4, 7)
		puff.SpreadAngle = if plane then Vector2.new(2, 2) else Vector2.new(24, 24)
		puff.Acceleration = Vector3.new(0, if plane then 0 else 2.5, 0)
		puff.Drag = if plane then 0 else 1.5
		puff.RotSpeed = NumberRange.new(-40, 40)
		puff.Rotation = NumberRange.new(0, 360)
		puff.Size = NumberSequence.new(if plane then 0.8 else 1.4, if plane then 2.6 else 4.4)
		puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.6, 0.5), NumberSequenceKeypoint.new(1, 1) })
		puff.Rate = if plane then 40 else 22
		if plane and not look.color then
			-- (without any, only thin streaks off the wingtips)
			puff.Size = NumberSequence.new(0.35, 0.6)
		end
		puff.EmissionDirection = Enum.NormalId.Back
		puff.Parent = point
		point.Parent = body
		table.insert(puffs, puff)
	end
end

-- Repaints what's on show, puts its aero kit on or takes it off, and the looks it's wearing. `words`:
-- what its plate says. `fx`: "smoke" or "flame" shows what those look like, going.
function ShowroomStage.dress(color: Color3, aero: boolean, worn: Looks.Worn?, words: string?, fx: string?)
	local model = current
	if not model then
		return
	end
	pearl, moving = nil, nil
	table.clear(puffs)
	local back = fx == "smoke" or fx == "flame"
	if back and not behind then
		-- (the shorter way round)
		local goal = math.rad(((model:GetAttribute("Facing") :: number?) or 145) + 195)
		yawGoal = yaw + (goal - yaw + math.pi) % (math.pi * 2) - math.pi
		shownAt = os.clock()
	end
	behind = back
	if worn then
		local stock = ReplicatedStorage.Showroom
		Looks.dress(model, worn, color, stock:FindFirstChild("Rims"), stock:FindFirstChild("Wraps"), words)
		local body, tire = model:FindFirstChild("Body"), model:FindFirstChild("WheelFL") or model:FindFirstChild("WheelF")
		if body and body:IsA("BasePart") then
			for _, child in body:GetChildren() do
				if child.Name == "ShowFx" then
					child:Destroy()
				end
			end
			local ground = if tire and tire:IsA("BasePart") then body.Position.Y - tire.Position.Y + tire.Size.Y / 2 else body.Position.Y - model:GetPivot().Position.Y
			local glows = Looks.on(worn, "glow")
			Looks.glow(body, ground, glows.id)
			moving = if glows.pulse or glows.cycle then glows else nil
			local center, look = Looks.center(body), fx and Looks.on(worn, fx)
			if center and look then
				if fx == "smoke" then
					showSmoke(model, body, center, look)
					moving = if look.cycle then look else moving
				elseif fx == "flame" then
					BoostFx.showFlames(body, center, model:GetAttribute("VehicleType") :: string, look)
				end
			end
		end
		pearl = if model:GetAttribute("Finish") == "finish.pearl" then color else nil
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "Body" and p.Color ~= color and not pearl then
				TweenService:Create(p, TweenInfo.new(if model.Parent then 0.25 else 0), { Color = color }):Play()
			elseif string.sub(p.Name, 1, 8) == "AeroWing" then
				p.Transparency = if aero then 0 else 1
			end
		end
	end
end

-- Turned by a drag of this many pixels.
function ShowroomStage.turn(dx: number, dy: number)
	touchedAt = os.clock()
	yawGoal += dx * 0.009
	pitchGoal = math.clamp(pitchGoal + dy * 0.004, -0.16, 0.6)
end

function ShowroomStage.zoom(by: number)
	touchedAt = os.clock()
	zoomGoal = math.clamp(zoomGoal * by, 0.62, 1.35)
end

-- The part of the screen that's free for it: its middle (-1 to 1 across, and up) and the share of the
-- screen's width and height it may fill.
function ShowroomStage.frame(x: number, y: number, width: number, height: number)
	spot.x, spot.y, spot.width, spot.height = x, y, width, height
end

return ShowroomStage
