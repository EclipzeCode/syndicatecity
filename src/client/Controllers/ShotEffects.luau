--!strict
-- What a gunshot looks and sounds like, local to each client and kept cartoonish (no blood):
--   * the gun: a star of flame and a wisp of smoke at the muzzle, a brass casing, the bang
--   * the bullet: a short streak to whatever it hit
--   * cars: what happens depends on what it struck. Bodywork sparks and is left with a hole,
--     windows shatter outward and crack, a police car's light bar bursts and shorts out, tires
--     thud. The whole car flashes white so a hit is never in doubt
--   * cars (the police's, the syndicates', and a player's who's fair game) wear their damage (the ShotDamage attribute, 0 to 1): smoke from the hood, then
--     darker smoke, stray sparks and flames, and a big finish when it breaks down (BrokenDown),
--     which leaves a wreck (Wrecks). Repaired, they're clean again

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local CrashEffects = require(script.Parent.CrashEffects)
local Wrecks = require(script.Parent.Wrecks)

local ShotEffects = {}

local burst = CrashEffects.burst

local TEXTURES = {
	smoke = "rbxasset://textures/particles/smoke_main.dds",
	sparks = "rbxasset://textures/particles/fire_sparks_main.dds",
	star = "rbxasset://textures/particles/sparkles_main.dds",
	ring = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	chip = "rbxasset://textures/particles/SquareParticle.png",
}
local FLAME = Color3.fromRGB(255, 205, 92)
local HOT = Color3.fromRGB(255, 246, 214)
local GLASS = Color3.fromRGB(196, 230, 255)
local BRASS = Color3.fromRGB(226, 176, 72)

-- the streak: how fast it flies (studs a second) and how long it is
local TRACER_SPEED, TRACER_LENGTH = 900, 16
-- nothing further from the camera than this gets more than the streak and the sound
local DETAIL_RANGE = 260
-- bullet marks left on one car before the oldest goes
local MAX_MARKS = 14
-- how shot up a police car is when it starts to smoke, and when that gets worse
local SMOKE_AT, BAD_AT = 0.4, 0.75
local WRECK_WORDS = { "BUSTED!", "KABLAM!", "KAPUT!" }

local rng = Random.new()
local folder: Folder
local marks: { [Instance]: { Instance } } = {}

local function near(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude < DETAIL_RANGE
end

local function size(...: number): NumberSequence
	local values = { ... }
	if #values == 1 then
		return NumberSequence.new(values[1])
	end
	local points = {}
	for i, v in values do
		points[i] = NumberSequenceKeypoint.new((i - 1) / (#values - 1), v)
	end
	return NumberSequence.new(points)
end

local function ghostPart(name: string, dimensions: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = material
	p.Color = color
	p.Size = dimensions
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- A point facing `direction` for particles to fly out along.
local function emitPoint(position: Vector3, direction: Vector3, seconds: number): Attachment
	local holder = CrashEffects.anchor(position)
	holder.Size = Vector3.one * 0.1
	holder.CFrame = CFrame.lookAlong(position, direction)
	local at = Instance.new("Attachment")
	at.Parent = holder
	Debris:AddItem(holder, seconds)
	return at
end

local function glow(parent: Instance, color: Color3, range: number, brightness: number, seconds: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	TweenService:Create(light, TweenInfo.new(seconds), { Brightness = 0 }):Play()
	Debris:AddItem(light, seconds)
end

---------------------------------------------------------------------------------------------------
-- The gun
---------------------------------------------------------------------------------------------------

-- Flash, smoke and bang from `at`, whose LookVector is the way the barrel points.
local function bang(at: Attachment, flashSize: number, pitch: number?)
	Sounds.play("Gunshot", at, nil, (0.95 + rng:NextNumber() * 0.1) * (pitch or 1))
	glow(at, FLAME, 14, 5, 0.09)
	local s = flashSize
	-- a spinning star with a hot middle, gone in a couple of frames
	burst(at, {
		Texture = TEXTURES.star,
		Color = ColorSequence.new(HOT, FLAME),
		LightEmission = 1,
		Brightness = 3,
		Lifetime = NumberRange.new(0.05, 0.08),
		Speed = NumberRange.new(0),
		LockedToPart = true,
		Rotation = NumberRange.new(0, 360),
		Size = size(1.5 * s, 2.6 * s),
		Transparency = size(0, 0.2, 1),
		ZOffset = 0.5,
	}, 2)
	-- the tongue of flame out of the end
	burst(at, {
		Texture = TEXTURES.smoke,
		Color = ColorSequence.new(HOT, Color3.fromRGB(255, 140, 40)),
		LightEmission = 1,
		Brightness = 4,
		EmissionDirection = Enum.NormalId.Front,
		Lifetime = NumberRange.new(0.05, 0.09),
		Speed = NumberRange.new(14 * s, 26 * s),
		SpreadAngle = Vector2.new(7, 7),
		Rotation = NumberRange.new(0, 360),
		Size = size(0.85 * s, 0.15),
		Transparency = size(0, 0.3, 1),
	}, 7)
	burst(at, {
		Texture = TEXTURES.smoke,
		Color = ColorSequence.new(Color3.fromRGB(236, 236, 240)),
		LightInfluence = 0.6,
		EmissionDirection = Enum.NormalId.Front,
		Lifetime = NumberRange.new(0.35, 0.7),
		Speed = NumberRange.new(2, 7),
		SpreadAngle = Vector2.new(14, 14),
		Acceleration = Vector3.new(0, 3, 0),
		Drag = 4,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-80, 80),
		Size = size(0.3, 1.5 * s),
		Transparency = size(0.55, 0.8, 1),
	}, 4)
end

local function attachmentOf(tool: Instance, name: string): Attachment?
	local handle = tool:FindFirstChild("Handle")
	local at = handle and handle:FindFirstChild(name)
	return if at and at:IsA("Attachment") then at else nil
end

-- A brass casing thrown out of the side of the gun; it falls and fades by itself.
local function casing(port: Attachment, carried: Vector3)
	local p = ghostPart("Casing", Vector3.new(0.26, 0.11, 0.11), BRASS, Enum.Material.Metal)
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = false
	p.CFrame = port.WorldCFrame * CFrame.Angles(0, math.rad(90), 0)
	p.Parent = folder
	p.AssemblyLinearVelocity = carried
		+ port.WorldCFrame:VectorToWorldSpace(Vector3.new(rng:NextNumber(7, 11), rng:NextNumber(11, 16), rng:NextNumber(1, 4)))
	p.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-30, 30), rng:NextNumber(-30, 30), rng:NextNumber(-30, 30))
	Debris:AddItem(p, 0.9)
end

-- How big each gun's flash is, and how deep it sounds.
local FLASH: { [string]: number } = { Shotgun = 1.8, Rifle = 0.9, Marksman = 1.6, Revolver = 1.3, DoubleBarrel = 2.1, Smg = 0.7, Lever = 1.35 }
local PITCH: { [string]: number } = { Shotgun = 0.72, Rifle = 1.18, Marksman = 0.6, Revolver = 0.84, DoubleBarrel = 0.64, Smg = 1.34, Lever = 0.78 }

-- A character's own gun going off.
function ShotEffects.muzzle(tool: Tool)
	local at = attachmentOf(tool, "Muzzle")
	if not at then
		return
	end
	bang(at, FLASH[tool.Name] or 1, PITCH[tool.Name])
	local port = attachmentOf(tool, "Port")
	local handle = port and port.Parent
	if port and handle and handle:IsA("BasePart") and near(port.WorldPosition) then
		casing(port, handle.AssemblyLinearVelocity)
	end
end

-- A shot from somewhere without a gun to see (a police car's window).
function ShotEffects.muzzleAt(origin: Vector3, hit: Vector3)
	local direction = hit - origin
	if direction.Magnitude > 0.1 then
		bang(emitPoint(origin, direction.Unit, 2), 1.2)
	end
end

-- Where the end of this character's barrel is.
function ShotEffects.muzzlePosition(shooter: Model?): Vector3?
	local tool = Weapons.held(shooter)
	local at = tool and attachmentOf(tool, "Muzzle")
	return if at then at.WorldPosition else nil
end

-- A stun baton through the air, and (`hit`) crackling on somebody.
function ShotEffects.swing(tool: Tool)
	local handle = tool:FindFirstChild("Handle")
	if handle then
		Sounds.play("Swing", handle, nil, 0.92 + rng:NextNumber() * 0.16)
	end
end

function ShotEffects.zap(position: Vector3)
	Sounds.hit("BulletHitLights", position, nil, 1.25)
	if not near(position) then
		return
	end
	local blue = Color3.fromRGB(120, 200, 255)
	local at = emitPoint(position, Vector3.new(0.01, 1, 0), 0.8)
	glow(at, blue, 14, 6, 0.3)
	burst(at, {
		Texture = TEXTURES.sparks,
		Color = ColorSequence.new(Color3.new(1, 1, 1), blue),
		LightEmission = 1,
		Brightness = 3,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.12, 0.35),
		Speed = NumberRange.new(10, 26),
		SpreadAngle = Vector2.new(180, 180),
		Size = size(0.8, 0.1),
	}, 26)
	CrashEffects.flash(position, 1.6)
end

function ShotEffects.reload(tool: Tool)
	local handle = tool:FindFirstChild("Handle")
	if handle then
		task.delay(0.2, function()
			if handle.Parent then
				Sounds.play("Reload", handle)
			end
		end)
	end
end

-- The empty magazine falling out of the grip.
function ShotEffects.dropMag(mag: BasePart)
	local p = ghostPart("Mag", Vector3.new(0.32, 0.8, 0.46), mag.Color, mag.Material)
	p.Anchored = false
	p.CanCollide = true
	p.CollisionGroup = mag.CollisionGroup
	p.CFrame = mag.CFrame * CFrame.new(0, -0.5, 0)
	p.Parent = folder
	p.AssemblyLinearVelocity = mag.AssemblyLinearVelocity + Vector3.new(0, -4, 0)
	p.AssemblyAngularVelocity = Vector3.new(2, 0, 3)
	task.delay(1.6, function()
		TweenService:Create(p, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	end)
	Debris:AddItem(p, 2.1)
end

-- A streak from `from` to `hit`. Returns how long it takes to get there.
function ShotEffects.tracer(from: Vector3, hit: Vector3): number
	local path = hit - from
	local distance = path.Magnitude
	if distance < 3 then
		return 0
	end
	local length = math.min(TRACER_LENGTH, distance * 0.6)
	local flight = distance / TRACER_SPEED
	local way = path.Unit
	local p = ghostPart("Tracer", Vector3.new(0.14, 0.14, length), Color3.fromRGB(255, 232, 160), Enum.Material.Neon)
	p.CFrame = CFrame.lookAlong(from + way * length / 2, way)
	p.Parent = folder
	TweenService:Create(p, TweenInfo.new(flight, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAlong(hit - way * length / 2, way) }):Play()
	task.delay(flight, function()
		TweenService:Create(p, TweenInfo.new(0.06), { Transparency = 1, Size = Vector3.new(0.02, 0.02, length) }):Play()
	end)
	Debris:AddItem(p, flight + 0.1)
	return flight
end

---------------------------------------------------------------------------------------------------
-- What it hits
---------------------------------------------------------------------------------------------------

-- A hit on a person is a bright white "pop" with a ring and a few stars, never blood.
function ShotEffects.hitCharacter(hit: Vector3)
	CrashEffects.flash(hit, 2)
	if not near(hit) then
		return
	end
	local at = emitPoint(hit, Vector3.new(0.01, 1, 0), 0.8)
	burst(at, {
		Texture = TEXTURES.ring,
		LightEmission = 0.6,
		Lifetime = NumberRange.new(0.16),
		Speed = NumberRange.new(0),
		Size = size(0.4, 4.2),
		Transparency = size(0.15, 1),
		ZOffset = 1,
	}, 1)
	burst(at, {
		Texture = TEXTURES.star,
		Color = ColorSequence.new(HOT, Color3.fromRGB(255, 196, 70)),
		LightEmission = 0.8,
		Lifetime = NumberRange.new(0.25, 0.45),
		Speed = NumberRange.new(10, 20),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-300, 300),
		Size = size(0.9, 0.1),
		ZOffset = 1,
	}, 6)
end

local function sparks(at: Attachment, count: number, speed: number)
	burst(at, {
		Texture = TEXTURES.sparks,
		Color = ColorSequence.new(HOT, Color3.fromRGB(255, 160, 50)),
		LightEmission = 1,
		Brightness = 3,
		EmissionDirection = Enum.NormalId.Front,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.15, 0.45),
		Speed = NumberRange.new(speed * 0.4, speed),
		SpreadAngle = Vector2.new(48, 48),
		Acceleration = Vector3.new(0, -70, 0),
		Size = size(0.75, 0.1),
	}, count)
end

-- Little flat bits of whatever it was, tumbling down.
local function chips(at: Attachment, colors: ColorSequence, count: number, bigness: number, shine: number)
	burst(at, {
		Texture = TEXTURES.chip,
		Color = colors,
		LightEmission = shine,
		LightInfluence = 1 - shine,
		EmissionDirection = Enum.NormalId.Front,
		Lifetime = NumberRange.new(0.5, 0.95),
		Speed = NumberRange.new(7, 19),
		SpreadAngle = Vector2.new(55, 55),
		Acceleration = Vector3.new(0, -55, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-500, 500),
		Size = size(bigness, bigness * 0.7, 0),
		Squash = NumberSequence.new(-0.4),
	}, count)
end

local function puff(at: Attachment, color: Color3, count: number, bigness: number)
	burst(at, {
		Texture = TEXTURES.smoke,
		Color = ColorSequence.new(color),
		LightInfluence = 0.7,
		EmissionDirection = Enum.NormalId.Front,
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(2, 7),
		SpreadAngle = Vector2.new(30, 30),
		Drag = 3,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		Size = size(0.4, bigness),
		Transparency = size(0.35, 0.7, 1),
	}, count)
end

-- The ground, a wall, a tree: a puff of dust and a couple of sparks.
function ShotEffects.hitWorld(origin: Vector3, hit: Vector3)
	if not near(hit) or (hit - origin).Magnitude < 0.5 then
		return
	end
	local at = emitPoint(hit, (origin - hit).Unit, 1.2)
	puff(at, Color3.fromRGB(214, 206, 194), 5, 2)
	sparks(at, 4, 22)
end

-- The car parts bullets really hit are plain boxes nobody sees (the physics body). This finds the
-- spot on the car as it's drawn, by making what's drawn solid to rays for a moment.
local function surfaceOf(car: Model, origin: Vector3, hit: Vector3): RaycastResult?
	local drawn: { Instance } = {}
	local restore: { BasePart } = {}
	for _, p in car:GetChildren() do
		if p:IsA("BasePart") and p.Transparency < 0.95 and p.Name ~= "Interior" and p.Name ~= "CargoCrate" then
			table.insert(drawn, p)
			if not p.CanQuery then
				p.CanQuery = true
				table.insert(restore, p)
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = drawn
	local way = (hit - origin).Unit
	local from, reach = hit - way * 6, way * 18
	local result = workspace:Raycast(from, reach, params)
	for _, p in restore do
		p.CanQuery = false
	end
	-- (the light bar and tires stop bullets themselves, so if the bullet landed right on one,
	-- that's it, whatever rough outline is in front)
	params.FilterDescendantsInstances = drawn
	local exact = workspace:Raycast(from, reach, params)
	if exact and (exact.Position - hit).Magnitude < 0.3 then
		return exact
	end
	return result
end

local function weldTo(part: BasePart, to: BasePart)
	part.Anchored = false
	part.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = part
	weld.Parent = part
end

local function keepMark(car: Model, mark: Instance)
	local list = marks[car]
	if not list then
		list = {}
		marks[car] = list
		car.Destroying:Once(function()
			marks[car] = nil
		end)
	end
	table.insert(list, mark)
	if #list > MAX_MARKS then
		table.remove(list, 1):Destroy()
	end
end

local function clearMarks(car: Model)
	for _, mark in marks[car] or {} do
		mark:Destroy()
	end
	marks[car] = nil
end

-- Bits of the panel knocked off it, tumbling away over the road.
local function shards(position: Vector3, out: Vector3, carried: Vector3, color: Color3, count: number)
	for _ = 1, count do
		local p = ghostPart("Shard", Vector3.new(rng:NextNumber(0.2, 0.5), 0.08, rng:NextNumber(0.15, 0.4)), color, Enum.Material.SmoothPlastic)
		p.Anchored = false
		p.CFrame = CFrame.new(position + out * 0.3) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		p.Parent = folder
		p.AssemblyLinearVelocity = carried * 0.6 + out * rng:NextNumber(9, 18) + Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(8, 17), rng:NextNumber(-7, 7))
		p.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-25, 25), rng:NextNumber(-25, 25), rng:NextNumber(-25, 25))
		Debris:AddItem(p, 0.85)
	end
end

-- A round dark hole with a rim of bare metal, red hot for a moment.
local function bulletHole(car: Model, on: BasePart, position: Vector3, normal: Vector3)
	local model = Instance.new("Model")
	model.Name = "BulletMark"
	local across = rng:NextNumber(0.24, 0.32)
	-- (cylinders lie along X)
	local facing = CFrame.lookAlong(position, normal) * CFrame.Angles(0, math.rad(90), 0)
	for i, ring in { { across * 1.75, Color3.fromRGB(176, 180, 190) }, { across, Color3.fromRGB(22, 22, 28) } } do
		local p = ghostPart("Hole", Vector3.new(0.03 + i * 0.02, ring[1] :: number, ring[1] :: number), ring[2] :: Color3, Enum.Material.SmoothPlastic)
		p.Shape = Enum.PartType.Cylinder
		p.CFrame = facing
		weldTo(p, on)
		p.Parent = model
		if i == 1 then
			p.Color, p.Material = Color3.fromRGB(255, 150, 50), Enum.Material.Neon
			TweenService:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Color = Color3.fromRGB(120, 60, 50) }):Play()
			task.delay(0.7, function()
				p.Material, p.Color = Enum.Material.SmoothPlastic, ring[2] :: Color3
			end)
		end
	end
	model.Parent = car
	keepMark(car, model)
end

-- A white star of cracks.
local function crack(car: Model, on: BasePart, position: Vector3, normal: Vector3)
	local model = Instance.new("Model")
	model.Name = "BulletMark"
	local flat = CFrame.lookAlong(position, normal) * CFrame.Angles(0, 0, rng:NextNumber(0, math.pi))
	local spokes = 7
	for i = 1, spokes do
		local length = rng:NextNumber(0.35, 0.95)
		local p = ghostPart("Crack", Vector3.new(0.05, length, 0.04), Color3.fromRGB(240, 248, 255), Enum.Material.SmoothPlastic)
		p.Transparency = 0.15
		p.CFrame = flat * CFrame.Angles(0, 0, (i + rng:NextNumber(-0.25, 0.25)) / spokes * math.pi * 2) * CFrame.new(0, length / 2, 0)
		weldTo(p, on)
		p.Parent = model
	end
	local hole = ghostPart("Hole", Vector3.new(0.06, 0.2, 0.2), Color3.fromRGB(22, 26, 36), Enum.Material.SmoothPlastic)
	hole.Shape = Enum.PartType.Cylinder
	hole.CFrame = flat * CFrame.Angles(0, math.rad(90), 0)
	weldTo(hole, on)
	hole.Parent = model
	model.Parent = car
	keepMark(car, model)
end

-- The bodywork blinks white.
local function blink(car: Model, strength: number)
	local body = car:FindFirstChild("Body") or car.PrimaryPart
	if not body then
		return
	end
	local old = car:FindFirstChild("HitBlink")
	if old then
		old:Destroy()
	end
	local h = Instance.new("Highlight")
	h.Name = "HitBlink"
	h.Adornee = body
	h.FillColor = Color3.new(1, 1, 1)
	h.FillTransparency = 1 - strength
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = car
	TweenService:Create(h, TweenInfo.new(0.14), { FillTransparency = 1 }):Play()
	Debris:AddItem(h, 0.15)
end

local function startsWith(text: string, prefix: string): boolean
	return string.sub(text, 1, #prefix) == prefix
end

-- A bullet striking a car: `origin` is where it came from, `hit` where the server says it landed.
function ShotEffects.hitCar(car: Model, origin: Vector3, hit: Vector3)
	if (hit - origin).Magnitude < 0.1 then
		return
	end
	local surface = surfaceOf(car, origin, hit)
	local position = if surface then surface.Position else hit
	local normal = if surface then surface.Normal else (origin - hit).Unit
	local on = if surface then surface.Instance :: BasePart else nil
	-- (the windows' rough outline takes in the edge of the roof above them, which is metal)
	local body = car:FindFirstChild("Body")
	if on and on.Name == "Windows" and body and body:IsA("BasePart") then
		if on.CFrame:PointToObjectSpace(position).Y > on.Size.Y * 0.4 then
			on = body
		end
	end
	local name = if on then on.Name else "Body"
	-- off the surface, leaning back the way the bullet came
	local out = normal + (origin - hit).Unit * 0.35
	local pitch = 0.92 + rng:NextNumber() * 0.2

	if not near(position) then
		Sounds.hit("BulletHitMetal", position, nil, pitch)
		return
	end
	local at = emitPoint(position + normal * 0.1, out.Unit, 1.5)
	blink(car, 0.4)

	if name == "Windows" then
		Sounds.hit("BulletHitGlass", position, nil, pitch)
		CrashEffects.flash(position, 0.9)
		chips(at, ColorSequence.new(Color3.new(1, 1, 1), GLASS), 26, 0.24, 0.15)
		puff(at, Color3.fromRGB(228, 242, 255), 3, 1.6)
		if not Wrecks.has(car) then
			crack(car, on :: BasePart, position, normal)
		end
	elseif name == "SirenRed" or name == "SirenBlue" then
		local color = (on :: BasePart).Color
		Sounds.hit("BulletHitLights", position, nil, pitch)
		Sounds.hit("BulletHitGlass", position, 0.6, pitch * 1.2)
		glow(at, color, 20, 8, 0.35)
		CrashEffects.flash(position, 1.6)
		chips(at, ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color), 20, 0.3, 0.5)
		sparks(at, 18, 44)
	elseif startsWith(name, "Wheel") then
		Sounds.hit("BulletHitMetal", position, 0.8, pitch * 0.6)
		chips(at, ColorSequence.new(Color3.fromRGB(44, 44, 50)), 8, 0.4, 0)
		puff(at, Color3.fromRGB(190, 190, 196), 8, 2.6)
	elseif startsWith(name, "Headlight") or startsWith(name, "Taillight") then
		Sounds.hit("BulletHitGlass", position, 0.8, pitch * 1.15)
		glow(at, (on :: BasePart).Color, 12, 5, 0.2)
		chips(at, ColorSequence.new((on :: BasePart).Color), 14, 0.4, 0.6)
		sparks(at, 8, 34)
	else
		Sounds.hit("BulletHitMetal", position, nil, pitch)
		-- some of them sing off into the distance
		if rng:NextNumber() < 0.4 then
			Sounds.hit("Ricochet", position, nil, 0.9 + rng:NextNumber() * 0.35)
		end
		glow(at, FLAME, 9, 4, 0.1)
		CrashEffects.flash(position, 1.3)
		-- a hot star right on the metal, and a shower of sparks off it
		burst(at, {
			Texture = TEXTURES.star,
			Color = ColorSequence.new(HOT, FLAME),
			LightEmission = 1,
			Brightness = 3,
			Lifetime = NumberRange.new(0.08, 0.13),
			Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 360),
			Size = size(1.4, 3.4, 0.4),
			ZOffset = 1,
		}, 2)
		sparks(at, 28, 62)
		shards(position, out.Unit, if car.PrimaryPart then car.PrimaryPart.AssemblyLinearVelocity else Vector3.zero, if on then on.Color else Color3.fromRGB(150, 154, 164), 3)
		local paint = if on then on.Color else Color3.new(1, 1, 1)
		chips(at, ColorSequence.new(paint, Color3.fromRGB(150, 154, 164)), 7, 0.38, 0)
		puff(at, Color3.fromRGB(200, 200, 206), 3, 1.5)
		if on and not startsWith(name, "Hubcap") and not Wrecks.has(car) then
			bulletHole(car, on, position, normal)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Police cars wearing their damage
---------------------------------------------------------------------------------------------------

-- The point over the middle of the hood that smoke comes from.
local function hoodPoint(car: Model): Attachment?
	local chassis = car.PrimaryPart
	if not chassis then
		return nil
	end
	local at = chassis:FindFirstChild("ShotSmoke")
	if at and at:IsA("Attachment") then
		return at
	end
	local made = Instance.new("Attachment")
	made.Name = "ShotSmoke"
	made.CFrame = CFrame.new(0, chassis.Size.Y / 2, -chassis.Size.Z * 0.36)
	made.Parent = chassis
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Enabled = false
	smoke.Texture = TEXTURES.smoke
	smoke.LightInfluence = 0.8
	smoke.Lifetime = NumberRange.new(1, 1.9)
	smoke.Speed = NumberRange.new(4, 8)
	smoke.SpreadAngle = Vector2.new(14, 14)
	smoke.Acceleration = Vector3.new(0, 4, 0)
	smoke.Drag = 1
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-50, 50)
	smoke.Parent = made
	local spit = Instance.new("ParticleEmitter")
	spit.Name = "Sparks"
	spit.Enabled = false
	spit.Texture = TEXTURES.sparks
	spit.Color = ColorSequence.new(HOT, Color3.fromRGB(255, 150, 40))
	spit.LightEmission = 1
	spit.Brightness = 3
	spit.Orientation = Enum.ParticleOrientation.VelocityParallel
	spit.Lifetime = NumberRange.new(0.2, 0.5)
	spit.Speed = NumberRange.new(10, 24)
	spit.SpreadAngle = Vector2.new(60, 60)
	spit.Acceleration = Vector3.new(0, -60, 0)
	spit.Size = size(0.6, 0.1)
	spit.Rate = 14
	spit.Parent = made
	-- (licking out from under the hood, once it's nearly done for)
	local flames = Instance.new("ParticleEmitter")
	flames.Name = "Flames"
	flames.Enabled = false
	flames.Texture = TEXTURES.smoke
	flames.Color = ColorSequence.new(Color3.fromRGB(255, 214, 96), Color3.fromRGB(236, 84, 34))
	flames.LightEmission = 0.9
	flames.LightInfluence = 0
	flames.Brightness = 2.4
	flames.Lifetime = NumberRange.new(0.25, 0.5)
	flames.Speed = NumberRange.new(2, 5)
	flames.SpreadAngle = Vector2.new(35, 35)
	flames.Acceleration = Vector3.new(0, 8, 0)
	flames.Rotation = NumberRange.new(0, 360)
	flames.Size = size(0.8, 1.2, 0.1)
	flames.Transparency = size(0.3, 0.4, 1)
	flames.Rate = 16
	flames.Parent = made
	return made
end

local function showDamage(car: Model)
	local damage = (car:GetAttribute("ShotDamage") :: number?) or 0
	if damage <= 0 then
		clearMarks(car)
	end
	local chassis = car.PrimaryPart
	if damage < SMOKE_AT and not (chassis and chassis:FindFirstChild("ShotSmoke")) then
		return
	end
	local at = hoodPoint(car)
	if not at then
		return
	end
	local smoke = at:FindFirstChild("Smoke") :: ParticleEmitter
	local spit = at:FindFirstChild("Sparks") :: ParticleEmitter
	local bad = damage >= BAD_AT
	smoke.Enabled = damage >= SMOKE_AT
	smoke.Rate = if bad then 18 else 9
	smoke.Size = if bad then size(0.9, 3, 5) else size(0.5, 1.8, 3)
	smoke.Transparency = if bad then size(0.25, 0.5, 1) else size(0.5, 0.75, 1)
	smoke.Color = ColorSequence.new(if bad then Color3.fromRGB(72, 72, 80) else Color3.fromRGB(206, 206, 212))
	spit.Enabled = bad
	-- (a wreck has a fire of its own; one that's only broken down doesn't have any)
	local broken = car:GetAttribute("BrokenDown") == true
	local flames = at:FindFirstChild("Flames") :: ParticleEmitter
	flames.Enabled = bad and not broken and not car:GetAttribute("Mild")
	if broken and Wrecks.has(car) and not car:GetAttribute("Mild") then
		smoke.Enabled, spit.Enabled = false, false
	end
end

-- Something gives as it gets worse: steam bursting out from under the hood, then a pop and a flare.
local function giveWay(car: Model, bad: boolean)
	local at = hoodPoint(car)
	if not at or not near(at.WorldPosition) then
		return
	end
	local up = emitPoint(at.WorldPosition + Vector3.new(0, 0.3, 0), Vector3.new(0.01, 1, 0), 1.6)
	Sounds.hit(if bad then "CarWrecked" else "BulletHitGlass", at.WorldPosition, if bad then 0.4 else 0.8, if bad then 1.7 else 0.8)
	puff(up, if bad then Color3.fromRGB(70, 68, 74) else Color3.fromRGB(236, 238, 242), 14, if bad then 5 else 4)
	sparks(up, if bad then 36 else 14, if bad then 60 else 40)
	if bad then
		CrashEffects.flash(at.WorldPosition, 3)
		glow(up, FLAME, 24, 6, 0.3)
	end
end

-- The shot that finishes it.
local function blast(car: Model)
	local at = hoodPoint(car)
	local chassis = car.PrimaryPart
	if not at or not chassis or not near(at.WorldPosition) then
		return
	end
	local position = at.WorldPosition
	local up = emitPoint(position + Vector3.new(0, 0.5, 0), Vector3.new(0.01, 1, 0), 2.6)
	Sounds.hit("CarWrecked", position, nil, 0.95 + rng:NextNumber() * 0.1)
	blink(car, 0.85)
	CrashEffects.flash(position, 7)
	glow(up, FLAME, 34, 8, 0.4)
	burst(up, {
		Texture = TEXTURES.ring,
		Color = ColorSequence.new(HOT),
		LightEmission = 0.8,
		Lifetime = NumberRange.new(0.3),
		Speed = NumberRange.new(0),
		Size = size(1, 20),
		Transparency = size(0.1, 1),
	}, 1)
	-- a rolling ball of orange smoke that turns gray
	burst(up, {
		Texture = TEXTURES.smoke,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 80)),
			ColorSequenceKeypoint.new(0.25, Color3.fromRGB(240, 110, 50)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 78, 84)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 60, 66)),
		}),
		LightEmission = 0.3,
		EmissionDirection = Enum.NormalId.Front,
		Lifetime = NumberRange.new(0.9, 1.9),
		Speed = NumberRange.new(5, 17),
		SpreadAngle = Vector2.new(60, 60),
		Acceleration = Vector3.new(0, 7, 0),
		Drag = 2.4,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-70, 70),
		Size = size(2, 6, 8),
		Transparency = size(0.05, 0.35, 1),
	}, 16)
	sparks(up, 40, 70)
	chips(up, ColorSequence.new(Color3.fromRGB(240, 240, 245), Color3.fromRGB(44, 56, 110)), 18, 0.8, 0)
	-- the light bar goes too
	for _, name in { "SirenRed", "SirenBlue" } do
		local siren = car:FindFirstChild(name)
		if siren and siren:IsA("BasePart") then
			local pop = emitPoint(siren.Position + Vector3.new(0, 0.4, 0), Vector3.new(0.01, 1, 0), 1.4)
			chips(pop, ColorSequence.new(siren.Color:Lerp(Color3.new(1, 1, 1), 0.3), siren.Color), 10, 0.35, 0.5)
			sparks(pop, 8, 36)
		end
	end
	CrashEffects.word(up.Parent :: BasePart, WRECK_WORDS, 1.2)
end

-- How bad it is, for one that's been shot until it broke down (not one that's only stalled).
local function wreckOf(car: Model): Wrecks.Level?
	if car:GetAttribute("BrokenDown") ~= true or ((car:GetAttribute("ShotDamage") :: number?) or 0) < 1 then
		return nil
	elseif car:GetAttribute("Mild") then
		return "mild"
	end
	return if car:GetAttribute("OwnerUserId") or car:GetAttribute("VehicleType") == "Police" then "hurt" else "wreck"
end

local function watchCar(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local car = instance :: Model
	local before = (car:GetAttribute("ShotDamage") :: number?) or 0
	-- (the two attributes change together, one after the other: looked at once both have)
	local waiting = false
	local function look()
		if waiting then
			return
		end
		waiting = true
		task.defer(function()
			waiting = false
			if not car:IsDescendantOf(workspace) then
				return
			end
			local level = wreckOf(car)
			if level and not Wrecks.has(car) then
				if level ~= "mild" then
					blast(car)
				end
				Wrecks.show(car, level, true)
			elseif not level then
				Wrecks.clear(car)
			end
			showDamage(car)
		end)
	end
	car:GetAttributeChangedSignal("ShotDamage"):Connect(function()
		local damage = (car:GetAttribute("ShotDamage") :: number?) or 0
		if damage < 1 and not car:GetAttribute("Mild") then
			if before < BAD_AT and damage >= BAD_AT then
				giveWay(car, true)
			elseif before < SMOKE_AT and damage >= SMOKE_AT then
				giveWay(car, false)
			end
		end
		before = damage
		look()
	end)
	car:GetAttributeChangedSignal("BrokenDown"):Connect(look)
	-- one that was already a wreck when it came into sight
	if wreckOf(car) then
		task.delay(0.5, function()
			local level = wreckOf(car)
			if level and car:IsDescendantOf(workspace) then
				Wrecks.show(car, level, false)
				showDamage(car)
			end
		end)
	end
	-- its parts come and go as the world streams
	car:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
		if car.PrimaryPart then
			showDamage(car)
		end
	end)
	showDamage(car)
end

function ShotEffects.init()
	folder = Instance.new("Folder")
	folder.Name = "LocalEffects"
	folder.Parent = workspace
	Wrecks.init()
	CollectionService:GetInstanceAddedSignal("Vehicle"):Connect(watchCar)
	for _, car in CollectionService:GetTagged("Vehicle") do
		watchCar(car)
	end
end

return ShotEffects
