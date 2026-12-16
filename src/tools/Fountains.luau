--!nocheck
-- The parks' fountain: the mesh from art/blender/fountain.py with water in it. A jet goes up from the
-- top, eight more arch in from the rim, and it all splashes into the basin. The arches are Beams and
-- the spray ParticleEmitters, so nothing here needs a script in game.
--
-- Fountains.build(kit, parent, base, stone, jewel): `base` is the middle of it on the ground, `stone`
-- its color, and `jewel` leaves out the top bowl (Joule Junction hangs its jewel there).

local CollectionService = game:GetService("CollectionService")

local Fountains = {}

local FOAM = Color3.fromRGB(236, 250, 255)
local STREAM = Color3.fromRGB(190, 234, 247)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local JETS = 8
local POOL = 2.75 -- the basin's water level

-- still water and streams: how see-through, and the faces nothing should trip over
local WATER = { Water = 0.15, WaterTop = 0.15, Fall = 0.4, FallTop = 0.4 }

local function emitter(at: Instance, props)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE
	e.Color = ColorSequence.new(FOAM)
	e.LightInfluence = 0.75
	e.Rotation = NumberRange.new(0, 360)
	for key, value in props do
		e[key] = value
	end
	e.Parent = at
	return e
end

local function fade(from: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(0.65, from + 0.2), NumberSequenceKeypoint.new(1, 1) })
end

local function swell(from: number, to: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(1, to) })
end

function Fountains.build(kit, parent: Instance, base: Vector3, stone: Color3?, jewel: boolean?)
	local template = kit.buildingTemplate("Fountain")
	local model
	if template then
		model = template:Clone()
		model:PivotTo(CFrame.new(base))
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				-- (the stone stops people and the camera; the water does neither)
				local solid = WATER[p.Name] == nil
				p.CanCollide, p.CanTouch, p.CanQuery = solid, false, solid
				if WATER[p.Name] then
					p.Transparency, p.Reflectance, p.CastShadow = WATER[p.Name], 0.05, false
				elseif stone and string.sub(p.Name, 1, 5) == "Stone" then
					p.Color = stone
				end
			end
		end
		if jewel then
			for _, name in { "StoneTop", "WaterTop", "FallTop" } do
				model:FindFirstChild(name):Destroy()
			end
		end
	else
		model = Instance.new("Model")
	end
	model.Name = "Fountain"

	local function drum(name: string, tall: number, across: number, y: number, hidden: boolean)
		return kit.part(model, {
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(tall, across, across),
			CFrame = CFrame.new(base + Vector3.new(0, y + tall / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = stone or Color3.fromRGB(214, 206, 192),
			Transparency = if hidden then 1 else 0,
			CastShadow = not hidden,
		})
	end
	-- what players and cars bump into
	drum("Basin", POOL, 27, 0, template ~= nil)
	drum("Column", if jewel then 5.6 else 9.6, 4, POOL, template ~= nil)

	-- carries the water's effects (an unseen disc on the pool)
	local pool = kit.part(model, {
		Name = "Splash",
		Size = Vector3.new(15, 0.2, 15),
		Position = base + Vector3.new(0, POOL + 0.1, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	local function point(at: Vector3, along: Vector3): Attachment
		local a = Instance.new("Attachment")
		a.Parent = pool
		a.WorldCFrame = CFrame.lookAlong(base + at, along) * CFrame.Angles(0, math.rad(90), 0)
		return a
	end

	-- the jet on top (attachments send particles out of their Top)
	local spout = Instance.new("Attachment")
	spout.Name = "Spout"
	spout.Position = Vector3.new(0, (if jewel then 8.4 else 13.7) - POOL, 0)
	spout.Parent = pool
	local up = if jewel then 9 else 25
	emitter(spout, {
		Name = "Jet",
		Rate = 46,
		Speed = NumberRange.new(up * 0.86, up),
		Acceleration = Vector3.new(0, -44, 0),
		SpreadAngle = if jewel then Vector2.new(34, 34) else Vector2.new(7, 7),
		Lifetime = NumberRange.new(if jewel then 0.4 else 1, if jewel then 0.55 else 1.3),
		Size = swell(0.75, 1.7),
		Transparency = fade(0.1),
	})

	for i = 1, JETS do
		local a = (i + 0.5) / JETS * math.pi * 2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = point(out * 11.6 + Vector3.new(0, POOL, 0), -out + Vector3.yAxis * 2.4)
		local to = point(out * 7.6 + Vector3.new(0, POOL, 0), -out - Vector3.yAxis * 2.4)
		local beam = Instance.new("Beam")
		beam.Name = "Arch"
		-- (a Beam leaves and arrives along its attachments' X axes)
		beam.Attachment0, beam.Attachment1 = from, to
		beam.CurveSize0, beam.CurveSize1 = 5.5, 5.5
		beam.Width0, beam.Width1 = 0.4, 0.75
		beam.Segments = 12
		beam.FaceCamera = true
		beam.Color = ColorSequence.new(STREAM)
		beam.LightInfluence = 0.8
		beam.Transparency = NumberSequence.new(0.2, 0.35)
		beam.Parent = pool
		-- droplets riding the arch
		local nozzle = Instance.new("Attachment")
		nozzle.Parent = pool
		nozzle.WorldCFrame = CFrame.new(from.WorldPosition) * CFrame.lookAlong(Vector3.zero, -out).Rotation * CFrame.Angles(math.rad(-16), 0, 0)
		emitter(nozzle, {
			Name = "Drops",
			Rate = 8,
			Speed = NumberRange.new(16, 18),
			Acceleration = Vector3.new(0, -44, 0),
			SpreadAngle = Vector2.new(4, 4),
			Lifetime = NumberRange.new(0.6, 0.75),
			Size = swell(0.5, 1),
			Transparency = fade(0.25),
		})
	end

	-- where the streams land
	emitter(pool, {
		Name = "Foam",
		Shape = Enum.ParticleEmitterShape.Cylinder,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		EmissionDirection = Enum.NormalId.Top,
		Rate = 44,
		Speed = NumberRange.new(2, 5),
		Acceleration = Vector3.new(0, -12, 0),
		SpreadAngle = Vector2.new(25, 25),
		Lifetime = NumberRange.new(0.4, 0.7),
		Size = swell(0.8, 2),
		Transparency = fade(0.35),
	})

	-- a soft light in the water after dark
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(150, 222, 240)
	light.Range = 22
	light.Brightness = 0.9
	light.Enabled = false
	light.Parent = pool
	CollectionService:AddTag(pool, "StreetLight")
	model.Parent = parent
	return model
end

return Fountains
