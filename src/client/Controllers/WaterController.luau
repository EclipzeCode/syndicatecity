--!strict
-- The cartoon side of the water, drawn locally on each client over the flat turquoise terrain
-- water (MapBuilder sets it up). Nothing here replicates.
--   * wave crests: bowed white strokes near the camera that fade in, ride the swell downwind and
--     fade out, with a small glint here and there
--   * boats: a trail of foam rings spreading in a V behind each one, churn at the stern, and
--     spray off the bow at speed or when it drops back into the water
--   * rings round your own character while swimming

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoatPhysics = require(ReplicatedStorage.Shared.BoatPhysics)
local Config = require(ReplicatedStorage.Shared.Config)

local WaterController = {}

-- wave crests: how many at once, how far from the camera, and how long each lasts
local WAVE_COUNT = 54
local WAVE_RANGE = NumberRange.new(20, 280)
local WAVE_LIFE = NumberRange.new(3, 5)
local WIND = Vector3.new(1, 0, 0.35).Unit
local DRIFT_SPEED = 4
-- one wave card in this many is a glint instead of a crest
local GLINT_EVERY = 4

local CREST_DAY = Color3.fromRGB(240, 252, 255)
local CREST_NIGHT = Color3.fromRGB(120, 146, 190)

-- foam rings: how many there can be at once, and boats further than this make none
local FOAM_COUNT = 210
local FOAM_RANGE = 450
-- a boat lays foam every this many studs, going at least this fast
local FOAM_SPACING = 2.4
local FOAM_SPEED = 7
-- drawn this far over the water, so the terrain's own ripples don't cover it
local LIFT = 0.22

type Wave = {
	part: Part,
	gui: SurfaceGui,
	group: CanvasGroup,
	strokes: { Frame },
	glint: boolean,
	born: number,
	life: number,
	position: Vector3,
	yaw: number,
	alive: boolean,
}
type Foam = { part: Part, born: number, life: number, at: Vector3, drift: Vector3, from: number, to: number, alive: boolean }
type Boat = { model: Model, chassis: BasePart, spray: { ParticleEmitter }, last: Vector3, travelled: number, fall: number }

local waves: { Wave } = {}
local foam: { Foam } = {}
local nextFoam = 1
local boats: { [Model]: Boat } = {}
local folder: Folder
local rng = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }
rayParams.IgnoreWater = false

-- Where the water's surface is at (x, z), or nil over land.
local function waterY(x: number, z: number): number?
	local hit = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -120, 0), rayParams)
	return if hit and hit.Material == Enum.Material.Water then hit.Position.Y else nil
end

local function ghost(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Parent = folder
	return p
end

---------------------------------------------------------------------------------------------------
-- Wave crests
---------------------------------------------------------------------------------------------------

local function pill(parent: Instance, size: UDim2, position: UDim2, rotation: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = position
	f.Rotation = rotation
	f.BackgroundColor3 = CREST_DAY
	f.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = f
	f.Parent = parent
	return f
end

-- An invisible flat card with the drawing on its top face.
local function newWave(glint: boolean): Wave
	local p = ghost("Wave")
	p.Size = Vector3.new(18, 0.05, 6)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0.4
	gui.CanvasSize = if glint then Vector2.new(80, 80) else Vector2.new(360, 120)
	-- (off until it's on the water: an invisible one costs as much to draw as any other)
	gui.Enabled = false
	gui.Parent = p
	local group = Instance.new("CanvasGroup")
	group.BackgroundTransparency = 1
	group.Size = UDim2.fromScale(1, 1)
	group.GroupTransparency = 1
	group.Parent = gui
	local strokes: { Frame } = {}
	if glint then
		-- a little four-pointed sparkle
		table.insert(strokes, pill(group, UDim2.fromScale(0.9, 0.14), UDim2.fromScale(0.5, 0.5), 0))
		table.insert(strokes, pill(group, UDim2.fromScale(0.14, 0.9), UDim2.fromScale(0.5, 0.5), 0))
	else
		-- the crest: five short strokes end to end along a shallow bow, thickest in the middle
		for i = -2, 2 do
			local bend = i * 9
			local y = 0.3 + (i * i) * 0.06
			table.insert(strokes, pill(group, UDim2.new(0.23, 0, 0, 15 - math.abs(i) * 4), UDim2.fromScale(0.5 + i * 0.18, y), bend))
		end
		-- and a shorter one trailing behind it
		for i = -1, 1 do
			table.insert(strokes, pill(group, UDim2.new(0.13, 0, 0, 6), UDim2.fromScale(0.56 + i * 0.1, 0.72 + i * i * 0.04), i * 9))
		end
	end
	return { part = p, gui = gui, group = group, strokes = strokes, glint = glint, born = 0, life = 1, position = Vector3.zero, yaw = 0, alive = false }
end

-- Puts a wave on open water somewhere around the camera, if it finds some.
local function spawnWave(wave: Wave, eye: Vector3, now: number)
	local angle = rng:NextNumber() * math.pi * 2
	-- (the square root would spread them evenly; this keeps more of them close by)
	local distance = WAVE_RANGE.Min + rng:NextNumber() ^ 0.8 * (WAVE_RANGE.Max - WAVE_RANGE.Min)
	local x, z = eye.X + math.cos(angle) * distance, eye.Z + math.sin(angle) * distance
	local y = waterY(x, z)
	if not y then
		wave.alive = false
		return
	end
	wave.alive = true
	wave.born = now
	wave.position = Vector3.new(x, y, z)
	if wave.glint then
		wave.life = rng:NextNumber(0.6, 1.2)
		wave.yaw = rng:NextNumber(-0.3, 0.3)
		local size = rng:NextNumber(1.4, 2.8)
		wave.part.Size = Vector3.new(size, 0.05, size)
	else
		wave.life = rng:NextNumber(WAVE_LIFE.Min, WAVE_LIFE.Max)
		-- crests run across the wind, with a little wobble
		wave.yaw = math.atan2(WIND.X, WIND.Z) + rng:NextNumber(-0.35, 0.35)
		local length = rng:NextNumber(9, 22)
		wave.part.Size = Vector3.new(length, 0.05, length / 3)
	end
end

-- Far from any water, looking for some goes on only now and then.
local DRY_LOOKS = 90
local DRY_EVERY = 0.25
local dryLooks = 0
local nextLook = 0

local function updateWaves(eye: Vector3, now: number, swellClock: number, color: Color3)
	-- only a few new waves per frame keeps the raycasts cheap
	local spawned = 0
	local most = 3
	if dryLooks >= DRY_LOOKS then
		if now < nextLook then
			return
		end
		nextLook = now + DRY_EVERY
	end
	for _, wave in waves do
		local age = now - wave.born
		if not wave.alive or age > wave.life then
			if spawned < most then
				spawned += 1
				spawnWave(wave, eye, now)
				dryLooks = if wave.alive then 0 else dryLooks + 1
			end
			if not wave.alive then
				if wave.gui.Enabled then
					wave.gui.Enabled = false
				end
				continue
			end
			age = 0
			wave.gui.Enabled = true
			for _, stroke in wave.strokes do
				stroke.BackgroundColor3 = color
			end
		end
		local t = age / wave.life
		local fade = math.clamp(math.min(t / 0.3, 1, (1 - t) / 0.4), 0, 1)
		wave.group.GroupTransparency = 1 - fade * (if wave.glint then 0.95 else 0.8)
		local position = wave.position + (if wave.glint then Vector3.zero else WIND * DRIFT_SPEED * age)
		local swell = BoatPhysics.waveAt(position.X, position.Z, swellClock)
		wave.part.CFrame = CFrame.new(position + Vector3.new(0, LIFT + math.max(swell, 0) * 0.5, 0)) * CFrame.Angles(0, wave.yaw, 0)
	end
end

---------------------------------------------------------------------------------------------------
-- Foam and boats
---------------------------------------------------------------------------------------------------

local function layFoam(at: Vector3, drift: Vector3, from: number, to: number, life: number)
	local f = foam[nextFoam]
	nextFoam = nextFoam % FOAM_COUNT + 1
	f.alive = true
	f.born = os.clock()
	f.at, f.drift = at, drift
	f.from, f.to, f.life = from, to, life
end

local function updateFoam(now: number, color: Color3)
	for i, f in foam do
		if not f.alive then
			continue
		end
		local t = (now - f.born) / f.life
		if t >= 1 then
			f.alive = false
			f.part.Transparency = 1
			continue
		end
		-- spreads quickly, then slows as it fades
		local eased = 1 - (1 - t) * (1 - t)
		local size = f.from + (f.to - f.from) * eased
		f.part.Size = Vector3.new(0.06, size, size)
		f.part.Color = color
		f.part.Transparency = 0.5 + 0.5 * t
		-- (each a hair above the last, so overlapping ones don't flicker)
		local position = f.at + f.drift * eased + Vector3.new(0, LIFT + i * 0.0006, 0)
		f.part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	end
end

local function newSpray(chassis: BasePart, side: number): ParticleEmitter
	local at = Instance.new("Attachment")
	at.Name = "SprayPoint"
	at.CFrame = CFrame.new(side * chassis.Size.X * 0.42, -chassis.Size.Y * 0.3, -chassis.Size.Z * 0.3)
		* CFrame.Angles(0, 0, math.rad(-side * 38))
	at.Parent = chassis
	local e = Instance.new("ParticleEmitter")
	e.Name = "Spray"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(240, 251, 255))
	e.LightInfluence = 0.7
	e.Lifetime = NumberRange.new(0.28, 0.5)
	e.Speed = NumberRange.new(11, 19)
	e.SpreadAngle = Vector2.new(16, 16)
	e.Acceleration = Vector3.new(0, -44, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 2.2) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.6, 0.5), NumberSequenceKeypoint.new(1, 1) })
	e.Rate = 0
	e.Parent = at
	return e
end

local function trackBoat(model: Instance)
	if not model:IsA("Model") or boats[model] then
		return
	end
	local tuning = Config.Vehicles.Types[(model:GetAttribute("VehicleType") or "") :: string]
	if not tuning or tuning.Kind ~= "boat" then
		return
	end
	local chassis = model.PrimaryPart or model:WaitForChild("Chassis", 5)
	if chassis and chassis:IsA("BasePart") and model.Parent then
		boats[model] = {
			model = model,
			chassis = chassis,
			spray = { newSpray(chassis, -1), newSpray(chassis, 1) },
			last = chassis.Position,
			travelled = 0,
			fall = 0,
		}
	end
end

local function updateBoats(eye: Vector3)
	for model, boat in boats do
		local chassis = boat.chassis
		if not model.Parent or not chassis.Parent then
			boats[model] = nil
			continue
		end
		local cf = chassis.CFrame
		local velocity = chassis.AssemblyLinearVelocity
		local flat = Vector3.new(velocity.X, 0, velocity.Z)
		local speed = flat.Magnitude
		local moved = cf.Position - boat.last
		boat.last = cf.Position
		local near = (cf.Position - eye).Magnitude < FOAM_RANGE
		if not near then
			for _, e in boat.spray do
				e.Rate = 0
			end
			continue
		end
		local half = chassis.Size / 2
		local surface = Config.Vehicles.Water.SurfaceY
		local afloat = math.abs(cf.Position.Y - BoatPhysics.floatY(chassis, Config.Vehicles.Types.Boat)) < 2

		-- dropping into the water: a ring of foam and a burst of spray
		if afloat and boat.fall < -14 then
			for i = 1, 8 do
				local a = i * math.pi / 4
				layFoam(Vector3.new(cf.X, surface, cf.Z) + Vector3.new(math.cos(a), 0, math.sin(a)) * half.Z * 0.5, Vector3.new(math.cos(a), 0, math.sin(a)) * 7, 3, 8, 1.3)
			end
			for _, e in boat.spray do
				e:Emit(16)
			end
		end
		boat.fall = if afloat then 0 else velocity.Y

		local pace = math.clamp(speed / 95, 0, 1)
		for _, e in boat.spray do
			e.Rate = if afloat and pace > 0.25 then 70 * pace else 0
		end
		if not afloat or speed < FOAM_SPEED then
			continue
		end
		boat.travelled += Vector3.new(moved.X, 0, moved.Z).Magnitude
		if boat.travelled < FOAM_SPACING then
			continue
		end
		boat.travelled = 0
		local heading = flat.Unit
		local side = Vector3.new(-heading.Z, 0, heading.X)
		local middle = Vector3.new(cf.X, surface, cf.Z)
		-- the V off the bow, and the churn behind the stern
		for _, s in { -1, 1 } do
			layFoam(middle + heading * half.Z * 0.35 + side * s * half.X * 0.95, side * s * (4 + 8 * pace), 1, 2.4 + 2 * pace, 1 + 0.6 * pace)
		end
		local jitter = side * rng:NextNumber(-1, 1) * half.X * 0.5
		layFoam(middle - heading * (half.Z + 0.5) + jitter, jitter * 0.4, 1.8, 4 + 2.2 * pace, 1.1 + 0.9 * pace)
	end
end

local nextRing = 0
local function updateSwimmer(now: number)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not humanoid or not root or now < nextRing or humanoid:GetState() ~= Enum.HumanoidStateType.Swimming then
		return
	end
	nextRing = now + (if humanoid.MoveDirection.Magnitude > 0.1 then 0.28 else 0.8)
	local surface = Config.Vehicles.Water.SurfaceY
	if math.abs(root.Position.Y - surface) < 3 then
		layFoam(Vector3.new(root.Position.X, surface, root.Position.Z), Vector3.zero, 1.5, 5.5, 1.2)
	end
end

local function update(_dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local eye = camera.CFrame.Position
	local day = math.clamp((Lighting:GetSunDirection().Y + 0.1) / 0.35, 0, 1)
	local color = CREST_NIGHT:Lerp(CREST_DAY, day)
	updateWaves(eye, now, workspace:GetServerTimeNow(), color)
	updateBoats(eye)
	updateSwimmer(now)
	updateFoam(now, color)
end

function WaterController.init()
	folder = Instance.new("Folder")
	folder.Name = "Waves"
	folder.Parent = workspace.CurrentCamera
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if workspace.CurrentCamera then
			folder.Parent = workspace.CurrentCamera
		end
	end)
	for i = 1, WAVE_COUNT do
		table.insert(waves, newWave(i % GLINT_EVERY == 0))
	end
	for _ = 1, FOAM_COUNT do
		local p = ghost("Foam")
		p.Shape = Enum.PartType.Cylinder
		p.Material = Enum.Material.SmoothPlastic
		table.insert(foam, { part = p, born = 0, life = 1, at = Vector3.zero, drift = Vector3.zero, from = 1, to = 1, alive = false })
	end
	CollectionService:GetInstanceAddedSignal("Vehicle"):Connect(function(model)
		task.spawn(trackBoat, model)
	end)
	CollectionService:GetInstanceRemovedSignal("Vehicle"):Connect(function(model)
		boats[model :: Model] = nil
	end)
	for _, model in CollectionService:GetTagged("Vehicle") do
		task.spawn(trackBoat, model)
	end
	RunService.RenderStepped:Connect(update)
end

return WaterController
