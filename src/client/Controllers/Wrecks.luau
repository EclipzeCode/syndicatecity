--!strict
-- A car that's been shot up until it broke down, looking like it: the body jumps and comes down
-- crooked on its springs, the hood flies up over a burning engine, the paint's scorched and the glass
-- black, a front wheel comes off and bounces away, and bits of it end up lying about in the road.
-- Local to each client and only for show.
--
-- What's seen is a copy of the car that can be bent out of shape; the real one's hidden under it, and
-- is as it was once it's been mended. How bad it gets (the third thing `show` is given):
--   "mild"   broken down, not blown up (somebody at the roadside, a story's): the hood's up
--   "hurt"   it'll be mended in a while (a player's, a police car): no wheel lost
--   "wreck"  everything
-- ShotEffects says when, and does the bang.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local CrashEffects = require(script.Parent.CrashEffects)
local SpeedController = require(script.Parent.SpeedController)

local Wrecks = {}

export type Level = "mild" | "hurt" | "wreck"

-- Where each car's hood is, on its chassis: the hinge, the front edge (height, how far forward) and
-- how wide. Measured off the models.
local HOODS: { [string]: { hinge: Vector2, front: Vector2, width: number } } = {
	Sedan = { hinge = Vector2.new(1.42, -3.5), front = Vector2.new(1.09, -6.9), width = 5.3 },
	Police = { hinge = Vector2.new(1.43, -3.6), front = Vector2.new(1.09, -7), width = 5.3 },
	Van = { hinge = Vector2.new(1.8, -5), front = Vector2.new(1.36, -7.8), width = 5.6 },
	Kestrel = { hinge = Vector2.new(1.24, -3.3), front = Vector2.new(0.52, -6.8), width = 4.7 },
	Seraph = { hinge = Vector2.new(1.37, -3), front = Vector2.new(0.92, -7.3), width = 5 },
	Voltaic = { hinge = Vector2.new(1.12, -3.1), front = Vector2.new(0.66, -6.9), width = 4.7 },
}
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKS = "rbxasset://textures/particles/fire_sparks_main.dds"
local SOOT = Color3.fromRGB(34, 32, 36)
local METAL = Color3.fromRGB(122, 126, 136)
local DARK = Color3.fromRGB(24, 24, 28)
-- how long the body's in the air, until it's settled, and the fire's at its biggest
local HOP, SETTLE, BLAZE = 0.46, 1.1, 14
-- how open the hood ends up
local HOOD_OPEN = math.rad(54)

type Piece = { part: BasePart, offset: CFrame, wheel: string? }
type Flying = { parts: { { part: BasePart, offset: CFrame } }, from: CFrame, to: CFrame, lift: number, seconds: number, spin: Vector3, knocks: number }
type Shell = {
	car: Model,
	chassis: BasePart,
	model: Model,
	level: Level,
	-- (os.clock)
	born: number,
	pieces: { Piece },
	-- the hood, on its hinge
	hood: { Piece },
	hinge: CFrame,
	flying: { Flying },
	-- which front corner went down, -1 left or 1 right
	side: number,
	rest: CFrame,
	hidden: { [Instance]: boolean },
	flame: ParticleEmitter?,
	light: PointLight?,
	last: CFrame?,
}

local shells: { [Model]: Shell } = {}
local rng = Random.new()

local function newPart(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material?, class: string?): BasePart
	local p = Instance.new(class or "Part") :: BasePart
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = size
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function ignoring()
	local list: { Instance } = { workspace:FindFirstChild("Vehicles") :: any, workspace:FindFirstChild("LocalEffects") :: any, workspace:FindFirstChild("CrashEffects") :: any }
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	local there = {}
	for _, thing in list do
		if thing then
			table.insert(there, thing)
		end
	end
	rayParams.FilterDescendantsInstances = there
end

local function ground(at: Vector3): (Vector3?, Vector3)
	local hit = workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -16, 0), rayParams)
	return if hit then hit.Position else nil, if hit then hit.Normal else Vector3.yAxis
end

---------------------------------------------------------------------------------------------------
-- Making it
---------------------------------------------------------------------------------------------------

local function cornerOf(name: string, offset: Vector3): string?
	if string.match(name, "^Wheel[FR][LR]$") or string.match(name, "^Hubcap") or name == "RimPart" then
		return (if offset.Z < 0 then "F" else "R") .. (if offset.X < 0 then "L" else "R")
	end
	return nil
end

-- The car as it's seen, in parts of its own; the real one's hidden.
local function copy(shell: Shell)
	local base = shell.chassis.CFrame
	for _, d in shell.car:GetDescendants() do
		if not d:IsA("BasePart") or d.Transparency > 0.95 or d == shell.chassis then
			continue
		end
		local archivable = d.Archivable
		d.Archivable = true
		local part = d:Clone()
		d.Archivable = archivable
		for _, child in part:GetDescendants() do
			if not (child:IsA("SurfaceAppearance") or child:IsA("Decal") or child:IsA("SpecialMesh") or child:FindFirstAncestorOfClass("SurfaceGui") or child:IsA("SurfaceGui")) then
				child:Destroy()
			end
		end
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.LocalTransparencyModifier = 0
		local offset = base:ToObjectSpace(d.CFrame)
		local name = part.Name
		local corner = cornerOf(name, offset.Position)
		if shell.level ~= "mild" then
			if name == "Windows" then
				part.Color, part.Transparency = Color3.fromRGB(30, 32, 38), math.min(part.Transparency, 0.12)
			elseif string.find(name, "Headlight") or string.find(name, "Taillight") or string.find(name, "Siren") or name == "Amber" then
				part.Color, part.Material = part.Color:Lerp(DARK, 0.72), Enum.Material.SmoothPlastic
			elseif not corner then
				part.Color = part.Color:Lerp(SOOT, if shell.level == "wreck" then 0.66 else 0.36)
			end
		end
		part.Parent = shell.model
		table.insert(shell.pieces, { part = part, offset = offset, wheel = corner })
	end
end

local function hide(shell: Shell)
	for _, d in shell.car:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = 1
			shell.hidden[d] = true
		elseif (d:IsA("SurfaceGui") or d:IsA("Light")) and d.Enabled then
			d.Enabled = false
			shell.hidden[d] = true
		end
	end
end

local function unhide(shell: Shell)
	for thing in shell.hidden do
		if thing:IsA("BasePart") or thing:IsA("Decal") then
			(thing :: any).LocalTransparencyModifier = 0
		else
			(thing :: any).Enabled = true
		end
	end
end

local function sequence(...: { number }): NumberSequence
	local points = {}
	for _, point in { ... } do
		table.insert(points, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(points)
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- The hood on its hinge, what's under it, and the fire.
local function openUp(shell: Shell, paint: Color3)
	local hood = HOODS[(shell.car:GetAttribute("VehicleType") :: string?) or ""]
	if not hood then
		return
	end
	local hinge, front = Vector3.new(0, hood.hinge.X, hood.hinge.Y), Vector3.new(0, hood.front.X, hood.front.Y)
	local length = (front - hinge).Magnitude
	-- (looking from the hinge to the nose, along the hood as it was)
	shell.hinge = CFrame.lookAt(hinge, front)
	local function on(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): BasePart
		local p = newPart(shell.model, name, size, color, material)
		table.insert(shell.pieces, { part = p, offset = shell.hinge * offset, wheel = nil })
		return p
	end
	-- the engine bay: a dark well with an engine sitting in it
	local w = hood.width
	local bay = on("EngineBay", Vector3.new(w * 0.9, 0.12, length * 0.88), CFrame.new(0, 0.05, -length * 0.5), DARK)
	on("Block", Vector3.new(w * 0.36, 0.42, length * 0.5), CFrame.new(0, 0.28, -length * 0.5), METAL:Lerp(SOOT, 0.35), Enum.Material.Metal)
	on("Cover", Vector3.new(w * 0.2, 0.16, length * 0.42), CFrame.new(0, 0.56, -length * 0.5), Color3.fromRGB(150, 58, 50):Lerp(SOOT, 0.3))
	for _, side in { -1, 1 } do
		on("Battery", Vector3.new(w * 0.16, 0.34, length * 0.22), CFrame.new(side * w * 0.32, 0.27, -length * (0.5 + side * 0.16)), Color3.fromRGB(52, 54, 62))
		local pipe = on("Pipe", Vector3.new(length * 0.6, 0.16, 0.16), CFrame.new(side * w * 0.215, 0.34, -length * 0.5) * CFrame.Angles(0, math.rad(90), 0), METAL, Enum.Material.Metal) :: Part
		pipe.Shape = Enum.PartType.Cylinder
	end
	-- the hood: the skin, a darker lining and two ribs
	local function flap(name: string, size: Vector3, offset: CFrame, color: Color3)
		table.insert(shell.hood, { part = newPart(shell.model, name, size, color), offset = offset, wheel = nil })
	end
	flap("Hood", Vector3.new(w, 0.13, length), CFrame.new(0, 0.2, -length / 2), paint)
	flap("HoodLining", Vector3.new(w - 0.3, 0.07, length - 0.3), CFrame.new(0, 0.1, -length / 2), paint:Lerp(DARK, 0.55))
	for _, side in { -1, 1 } do
		flap("HoodRib", Vector3.new(0.22, 0.1, length - 0.7), CFrame.new(side * w * 0.24, 0.02, -length / 2), paint:Lerp(DARK, 0.75))
	end
	if shell.level == "mild" then
		return
	end
	local big = if shell.level == "wreck" then 1 else 0.65
	shell.flame = emitter(bay, {
		Name = "Flames", Texture = SMOKE, LightEmission = 0.9, LightInfluence = 0, Brightness = 2.6, Rate = 34 * big,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 150)), ColorSequenceKeypoint.new(0.3, Color3.fromRGB(255, 176, 52)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(240, 84, 34)), ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 34, 24)),
		}),
		Size = sequence({ 0, 1.5 * big }, { 0.3, 2.1 * big }, { 1, 0.2 }), Transparency = sequence({ 0, 0.25 }, { 0.6, 0.3 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.35, 0.75), Speed = NumberRange.new(4, 8), SpreadAngle = Vector2.new(14, 14), EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, 7, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-120, 120), ZOffset = 0.4,
	})
	emitter(bay, {
		Name = "Column", Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(38, 36, 40), Color3.fromRGB(98, 96, 104)), LightInfluence = 0.8, Rate = 11 * big,
		Size = sequence({ 0, 1.4 }, { 0.3, 3.6 * big }, { 1, 8.5 * big }), Transparency = sequence({ 0, 0.6 }, { 0.12, 0.25 }, { 0.6, 0.55 }, { 1, 1 }),
		Lifetime = NumberRange.new(2.4, 4), Speed = NumberRange.new(6, 10), SpreadAngle = Vector2.new(9, 9), EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(1.4, 2.5, 0.6), Drag = 0.4, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-40, 40),
	})
	emitter(bay, {
		Name = "Embers", Texture = SPARKS, Color = ColorSequence.new(Color3.fromRGB(255, 214, 110), Color3.fromRGB(255, 110, 40)), LightEmission = 1, Brightness = 3, Rate = 9 * big,
		Size = sequence({ 0, 0.4 }, { 1, 0.05 }), Lifetime = NumberRange.new(0.8, 1.8), Speed = NumberRange.new(5, 13), SpreadAngle = Vector2.new(32, 32),
		EmissionDirection = Enum.NormalId.Top, Acceleration = Vector3.new(0, 1, 0), Drag = 1.5,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 150, 60)
	light.Range = 20
	light.Shadows = false
	light.Parent = bay
	shell.light = light
end

-- Something thrown clear, to come down `out` studs off to `side` and `ahead` of the car's middle.
local function throw(shell: Shell, parts: { { part: BasePart, offset: CFrame } }, from: CFrame, side: number, out: number, ahead: number, high: number, lift: number, flat: CFrame)
	local base = shell.chassis.CFrame
	local level = CFrame.lookAlong(base.Position, (base.LookVector * Vector3.new(1, 0, 1) + Vector3.new(0, 0, 1e-4)).Unit)
	local target = (level * CFrame.new(side * out, 0, -ahead)).Position
	-- (not through a wall)
	local way = target - from.Position
	local wall = workspace:Raycast(from.Position, way * Vector3.new(1, 0, 1), rayParams)
	if wall then
		target = from.Position + way * Vector3.new(1, 0, 1) * math.max(0.1, (wall.Distance - 1.6) / math.max(1, (way * Vector3.new(1, 0, 1)).Magnitude))
	end
	local floor, normal = ground(target)
	if not floor then
		for _, p in parts do
			p.part:Destroy()
		end
		return
	end
	local lie = CFrame.lookAlong(floor + normal * high, (level.LookVector - normal * level.LookVector:Dot(normal)).Unit, normal)
	table.insert(shell.flying, {
		parts = parts, from = from, to = lie * CFrame.Angles(0, rng:NextNumber(-1.4, 1.4), 0) * flat, lift = lift,
		seconds = rng:NextNumber(1.25, 1.6), spin = Vector3.new(rng:NextInteger(2, 4) * -math.pi * 2, 0, 0), knocks = 0,
	})
end

local function scatter(shell: Shell, paint: Color3)
	ignoring()
	local base = shell.chassis.CFrame
	local half = shell.chassis.Size / 2
	-- the wheel
	local gone = "F" .. (if shell.side < 0 then "L" else "R")
	local middle: CFrame? = nil
	local parts = {}
	for i = #shell.pieces, 1, -1 do
		local piece = shell.pieces[i]
		if piece.wheel == gone then
			middle = if string.find(piece.part.Name, "^Wheel") then piece.offset else middle or piece.offset
			table.insert(parts, piece)
			table.remove(shell.pieces, i)
		end
	end
	if middle then
		local set = {}
		local wide = 0.8
		for _, piece in parts do
			if string.find(piece.part.Name, "^Wheel") then
				wide = piece.part.Size.X / 2
			end
			table.insert(set, { part = piece.part, offset = (middle :: CFrame):ToObjectSpace(piece.offset) })
		end
		-- (it ends up on its side, hubcap up)
		throw(shell, set, base * (middle :: CFrame), shell.side, half.X + rng:NextNumber(6, 8), half.Z * 0.75, wide, 5.5, CFrame.Angles(0, 0, math.rad(90) * shell.side))
	end
	-- bits of bodywork, trim and glass
	local function bit(name: string, size: Vector3, color: Color3, material: Enum.Material?, class: string?)
		local p = newPart(shell.model, name, size, color, material, class)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		throw(shell, { { part = p, offset = CFrame.identity } }, base * CFrame.new(side * half.X * 0.5, half.Y, -half.Z * 0.8), side, half.X + rng:NextNumber(1.5, 6), half.Z * rng:NextNumber(0.3, 1.45), size.Y / 2 + 0.02, rng:NextNumber(3, 7), CFrame.identity)
	end
	bit("Bumper", Vector3.new(4.6, 0.34, 0.5), METAL, Enum.Material.Metal)
	bit("Panel", Vector3.new(1.7, 0.12, 1.2), paint)
	bit("Panel", Vector3.new(0.3, 0.9, 1.5), paint, nil, "WedgePart")
	bit("Trim", Vector3.new(0.22, 0.16, 1.9), Color3.fromRGB(48, 48, 56))
	for _ = 1, 4 do
		bit("Glass", Vector3.new(rng:NextNumber(0.25, 0.5), 0.05, rng:NextNumber(0.25, 0.5)), Color3.fromRGB(206, 232, 248))
	end
end

-- Oil spreading out from under the engine, on a scorched patch of road.
local function stain(shell: Shell, live: boolean)
	ignoring()
	local at, normal = ground((shell.chassis.CFrame * CFrame.new(0, 0, -shell.chassis.Size.Z * 0.3)).Position)
	if not at then
		return
	end
	-- (the burn in rings, fainter toward the edge)
	for i, look in { { 14, SOOT, 0.86 }, { 11.5, SOOT, 0.8 }, { 9, SOOT, 0.72 }, { 6, Color3.fromRGB(14, 13, 18), 0.08 } } do
		local across = look[1] :: number
		local p = newPart(shell.model, if i < 4 then "Scorch" else "Oil", Vector3.new(0.05, across, across), look[2] :: Color3, Enum.Material.SmoothPlastic) :: Part
		p.Shape = Enum.PartType.Cylinder
		p.CastShadow = false
		p.Transparency = look[3] :: number
		p.CFrame = CFrame.lookAlong(at + normal * (0.01 + i * 0.03), normal) * CFrame.Angles(0, math.rad(90), 0)
		if live then
			p.Size = Vector3.new(0.05, 1, 1)
			TweenService:Create(p, TweenInfo.new(if i < 4 then 0.35 else 5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.05, across, across) }):Play()
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------------------------------------

-- A knock to the camera, for those who have the whole of the game's motion on.
local shakeUntil, shakeBy = 0, 0
local function shake(at: Vector3)
	local camera = workspace.CurrentCamera
	local near = if camera then 1 - math.clamp((camera.CFrame.Position - at).Magnitude / 130, 0, 1) else 0
	if near > 0 and SpeedController.mode() == 1 then
		shakeUntil, shakeBy = os.clock() + 0.45, near
	end
end

-- 0 at `from`, 1 at `to`, easing off.
local function ease(t: number, from: number, to: number): number
	local x = 1 - math.clamp((t - from) / (to - from), 0, 1)
	return 1 - x * x * x
end

local function pose(shell: Shell, t: number)
	local base = shell.chassis.CFrame
	local still = t > 3 and shell.last ~= nil and (shell.last :: CFrame).Position:FuzzyEq(base.Position, 0.01) and (shell.last :: CFrame).LookVector:FuzzyEq(base.LookVector, 0.001)
	if not still then
		shell.last = base
		-- up, down, and one small bounce
		local up, tumble = 0, CFrame.identity
		if shell.level ~= "mild" then
			local height = if shell.level == "wreck" then 2 else 0.8
			if t < HOP then
				local u = t / HOP
				up = height * 4 * u * (1 - u)
				tumble = CFrame.Angles(math.rad(6) * math.sin(u * math.pi), 0, math.rad(-5) * shell.side * math.sin(u * math.pi))
			elseif t < HOP + 0.24 then
				local u = (t - HOP) / 0.24
				up = height * 0.16 * 4 * u * (1 - u)
			end
		end
		local air = base * CFrame.new(0, up, 0)
		local body = air * tumble * CFrame.identity:Lerp(shell.rest, ease(t, HOP * 0.8, SETTLE))
		local splay = if shell.level == "wreck" then math.rad(9) * ease(t, HOP, SETTLE) else 0
		local parts, places = {}, {}
		for _, piece in shell.pieces do
			table.insert(parts, piece.part)
			-- (the wheels stay on the road, leaning out from under it)
			table.insert(places, if piece.wheel then air * piece.offset * CFrame.Angles(0, 0, splay * (if string.sub(piece.wheel, 2) == "L" then -1 else 1)) else body * piece.offset)
		end
		-- the hood bangs open and rocks on its hinge
		local open = HOOD_OPEN * (1 - math.exp(-t * 7) * math.cos(t * 13))
		local flap = body * shell.hinge * CFrame.Angles(open, 0, 0) * CFrame.Angles(0, 0, math.rad(4) * shell.side * (if shell.level == "mild" then 0 else 1))
		for _, piece in shell.hood do
			table.insert(parts, piece.part)
			table.insert(places, flap * piece.offset)
		end
		workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function fly(shell: Shell, t: number)
	for i = #shell.flying, 1, -1 do
		local f = shell.flying[i]
		local u = math.clamp(t / f.seconds, 0, 1)
		-- three bounces, each lower than the last
		local lift, knocks
		if u < 0.5 then
			local v = u / 0.5
			lift, knocks = f.lift * 4 * v * (1 - v), 0
		elseif u < 0.8 then
			local v = (u - 0.5) / 0.3
			lift, knocks = f.lift * 0.26 * 4 * v * (1 - v), 1
		else
			local v = (u - 0.8) / 0.2
			lift, knocks = f.lift * 0.07 * 4 * v * (1 - v), 2
		end
		local along = 1 - (1 - u) ^ 1.7
		local turn = f.from.Rotation * CFrame.Angles(f.spin.X * along, 0, 0)
		local at = CFrame.new(f.from.Position:Lerp(f.to.Position, along) + Vector3.new(0, lift, 0)) * turn:Lerp(f.to.Rotation, ease(u, 0.55, 1))
		for _, p in f.parts do
			p.part.CFrame = at * p.offset
		end
		if knocks > f.knocks then
			f.knocks = knocks
			if #f.parts > 1 then
				Sounds.hit("CrashCar", at.Position, 0.4 / knocks, 1.5 + rng:NextNumber() * 0.2)
				CrashEffects.flash(at.Position - Vector3.new(0, 1, 0), 1.2)
			end
		end
		if u >= 1 then
			table.remove(shell.flying, i)
		end
	end
end

local function burn(shell: Shell, t: number)
	-- it burns down to a few flames
	local left = 1 - 0.7 * math.clamp((t - BLAZE) / 6, 0, 1)
	local size = if shell.level == "wreck" then 1 else 0.65
	if shell.flame then
		shell.flame.Rate = 34 * size * left
	end
	if shell.light then
		shell.light.Brightness = (1.1 + math.noise(t * 7) * 0.8) * size * left
	end
end

local function remove(shell: Shell)
	shells[shell.car] = nil
	shell.model:Destroy()
end

-- Puts the car as it was.
function Wrecks.clear(car: Model)
	local shell = shells[car]
	if shell then
		remove(shell)
		unhide(shell)
	end
end

function Wrecks.has(car: Model): boolean
	return shells[car] ~= nil
end

-- Makes a wreck of it. `live`: it's happening now, rather than how it was found.
function Wrecks.show(car: Model, level: Level, live: boolean)
	local chassis = car.PrimaryPart
	if shells[car] or not chassis or not HOODS[(car:GetAttribute("VehicleType") :: string?) or ""] or not car:FindFirstChild("Body") then
		return
	end
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	local model = Instance.new("Model")
	model.Name = "Wreck"
	local shell: Shell = {
		car = car, chassis = chassis, model = model, level = level, born = if live then os.clock() else -100,
		pieces = {}, hood = {}, hinge = CFrame.identity, flying = {}, side = side, rest = CFrame.identity, hidden = {}, flame = nil, light = nil, last = nil,
	}
	if level == "wreck" then
		-- (down on the corner that's lost its wheel: turning about Z, the left side goes down)
		shell.rest = CFrame.new(0, -0.38, 0) * CFrame.Angles(math.rad(-3.4), 0, math.rad(6) * -side)
	elseif level == "hurt" then
		shell.rest = CFrame.new(0, -0.3, 0) * CFrame.Angles(math.rad(-1.5), 0, math.rad(1.6) * -side)
	end
	shells[car] = shell
	copy(shell)
	hide(shell)
	local body = car:FindFirstChild("Body") :: BasePart
	local paint = if level == "mild" then body.Color else body.Color:Lerp(SOOT, if level == "wreck" then 0.66 else 0.36)
	openUp(shell, paint)
	if level == "wreck" then
		scatter(shell, paint)
	end
	if level ~= "mild" then
		stain(shell, live)
	end
	model.Parent = workspace:FindFirstChild("LocalEffects") or workspace
	if live and level ~= "mild" then
		shake(chassis.Position)
	end
end

function Wrecks.init()
	RunService.PreRender:Connect(function()
		local now = os.clock()
		for car, shell in shells do
			if not car:IsDescendantOf(workspace) or not shell.chassis.Parent then
				-- (towed away: a puff where it was)
				local at = shell.last
				remove(shell)
				if at then
					local puff = CrashEffects.anchor(at.Position)
					CrashEffects.burst(puff, { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(150, 150, 158)), Size = NumberSequence.new(3, 8), Transparency = NumberSequence.new(0.3, 1), Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(5, 12), SpreadAngle = Vector2.new(180, 180), Drag = 3 }, 14)
					game:GetService("Debris"):AddItem(puff, 1.6)
				end
				continue
			end
			local t = now - shell.born
			pose(shell, t)
			fly(shell, t)
			burn(shell, t)
		end
	end)
	RunService:BindToRenderStep("WreckShake", Enum.RenderPriority.Camera.Value + 5, function()
		local left = shakeUntil - os.clock()
		local camera = workspace.CurrentCamera
		if left > 0 and camera then
			local much = math.rad(1.5) * shakeBy * left / 0.45
			local t = os.clock() * 26
			camera.CFrame *= CFrame.Angles(math.noise(t, 1) * much * 2, math.noise(t, 7) * much * 2, math.noise(t, 13) * much * 2)
		end
	end)
end

return Wrecks
