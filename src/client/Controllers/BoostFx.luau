--!strict
-- What a boost looks like from outside, on any car near the camera: flame and a pop of sparks from the
-- exhausts, glowing trails off the tail lights, and smoke off the back tires as it goes. Planes get thin
-- trails off the wingtips in a hard turn. The body shop's flames and smoke (Shared/Looks) color all of it:
-- a car with flames also spits some when its driver lifts off at speed, and a plane with smoke trails it
-- in any turn worth the name. CarEffectsController calls it for every car it animates.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Looks = require(ReplicatedStorage.Shared.Looks)

local BoostFx = {}

type Fx = { flames: { ParticleEmitter }, trails: { Trail }, sparks: { ParticleEmitter }, smoke: { ParticleEmitter }, light: PointLight?, on: boolean, plane: boolean, look: string?, speed: number, push: number, at: number, popped: number }
local built: { [BasePart]: Fx } = setmetatable({}, { __mode = "k" }) :: any

-- Where each car's exhausts end, from the middle of its chassis (one side; the other's mirrored). The
-- Voltaic has none: its back end crackles blue instead.
local PIPES: { [string]: { at: { Vector3 }, electric: boolean? } } = {
	Sedan = { at = { Vector3.new(2, -1.36, 7.6), Vector3.new(-2, -1.36, 7.6) } },
	Police = { at = { Vector3.new(2, -1.36, 7.85), Vector3.new(-2, -1.36, 7.85) } },
	Van = { at = { Vector3.new(2.6, -1.6, 8.6) } },
	Kestrel = { at = { Vector3.new(0.42, -0.6, 7.95), Vector3.new(-0.42, -0.6, 7.95) } },
	Seraph = { at = { Vector3.new(1.75, -0.68, 8.3), Vector3.new(-1.75, -0.68, 8.3) } },
	Voltaic = { at = { Vector3.new(1.4, -0.5, 8.2), Vector3.new(-1.4, -0.5, 8.2) }, electric = true },
}

local WHITE = Color3.new(1, 1, 1)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local function sequence(...: number): NumberSequence
	local keys = {}
	local list = { ... }
	for i = 1, #list, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(list[i], list[i + 1]))
	end
	return NumberSequence.new(keys)
end

local function attach(chassis: BasePart, name: string, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = at
	a.Parent = chassis
	return a
end

local function ribbon(chassis: BasePart, at: Vector3, high: number, color: Color3, seconds: number, alpha: number): Trail
	local trail = Instance.new("Trail")
	trail.Name = "BoostTrail"
	trail.Attachment0 = attach(chassis, "TrailTop", at + Vector3.new(0, high / 2, 0))
	trail.Attachment1 = attach(chassis, "TrailLow", at - Vector3.new(0, high / 2, 0))
	trail.Lifetime = seconds
	trail.MinLength = 0.2
	trail.LightEmission = 0.8
	trail.LightInfluence = 0
	trail.Color = ColorSequence.new(color)
	trail.Transparency = sequence(0, alpha, 1, 1)
	trail.WidthScale = sequence(0, 1, 1, 0.3)
	trail.Enabled = false
	trail.Parent = chassis
	return trail
end

-- Colors an exhaust's flame, and the sparks with it (nil: its own colors).
local function colorFlame(flame: ParticleEmitter, spark: ParticleEmitter?, electric: boolean, look: Looks.Look?)
	local color = look and look.color
	flame.LightEmission = if color then 0.4 else 1
	if look and color then
		-- (its light color only at the mouth: laid over each other they'd burn out to white)
		flame.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color:Lerp(look.second or WHITE, 0.45)),
			ColorSequenceKeypoint.new(0.2, color),
			ColorSequenceKeypoint.new(1, color),
		})
	elseif electric then
		flame.Color = ColorSequence.new(Color3.fromRGB(190, 240, 255), Color3.fromRGB(60, 120, 255))
	else
		flame.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 206, 255)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 190, 90)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 96, 40)),
		})
	end
	if spark then
		spark.Color = ColorSequence.new(if look and color then look.second or color elseif electric then Color3.fromRGB(150, 220, 255) else Color3.fromRGB(255, 214, 130))
	end
end

local function flameEmitter(pipe: Attachment): ParticleEmitter
	local flame = Instance.new("ParticleEmitter")
	flame.Name = "BoostFlame"
	flame.Texture = SMOKE
	flame.LightEmission = 1
	flame.LightInfluence = 0
	flame.Size = sequence(0, 0.9, 0.3, 1.15, 1, 0.2)
	flame.Transparency = sequence(0, 0.35, 0.6, 0.6, 1, 1)
	flame.Lifetime = NumberRange.new(0.12, 0.24)
	flame.Speed = NumberRange.new(12, 20)
	flame.SpreadAngle = Vector2.new(6, 6)
	flame.Rate = 70
	flame.LockedToPart = true
	flame.EmissionDirection = Enum.NormalId.Back
	flame.Enabled = false
	flame.Parent = pipe
	return flame
end

-- Where a type's exhausts are, and whether what comes out of them is electric.
local function pipesOf(kind: string, size: Vector3): ({ Vector3 }, boolean)
	local pipes = PIPES[kind]
	-- (anything else, the motorcycle: one, low on the right)
	return if pipes then pipes.at else { Vector3.new(0.35 * size.X, -size.Y / 2 + 0.35, size.Z / 2 + 0.35) }, pipes ~= nil and pipes.electric == true
end

-- Flames burning on a model in the showroom (its own, if the look has no color): on `body`, whose chassis' middle is at `center` from it.
function BoostFx.showFlames(body: BasePart, center: CFrame, kind: string, look: Looks.Look)
	local tuning = Config.Vehicles.Types[kind] :: any
	local list, electric = pipesOf(kind, tuning.Size)
	for _, at in list do
		local pipe = Instance.new("Attachment")
		pipe.Name = "ShowFx"
		pipe.CFrame = center * CFrame.new(at)
		pipe.Parent = body
		local flame = flameEmitter(pipe)
		colorFlame(flame, nil, electric, look)
		flame.Enabled = true
	end
end

local function build(car: Model, chassis: BasePart): Fx
	local kind = car:GetAttribute("VehicleType") :: string
	local tuning = Config.Vehicles.Types[kind] :: any
	local size = if tuning then tuning.Size :: Vector3 else chassis.Size
	local half = size / 2
	local fx: Fx = { flames = {}, trails = {}, sparks = {}, smoke = {}, light = nil, on = false, plane = kind == "Plane", look = nil, speed = 0, push = 0, at = 0, popped = 0 }
	if fx.plane then
		local body = car:FindFirstChild("Trim") or car:FindFirstChild("Body")
		local reach = 17
		for _, name in { "Body", "Fuselage", "Trim" } do
			local part = car:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				reach = math.max(reach, math.min(part.Size.X, 60) / 2)
				body = body or part
			end
		end
		for _, x in { -1, 1 } do
			local trail = ribbon(chassis, Vector3.new(x * (reach - 0.4), 1.5, 0), 0.25, Color3.new(1, 1, 1), 1.1, 0.35)
			trail.LightEmission = 0.2
			table.insert(fx.trails, trail)
		end
		return fx
	end
	local pipes, electric = pipesOf(kind, size)
	for _, at in pipes do
		local pipe = attach(chassis, "ExhaustAt", at)
		-- (Back of an attachment is +Z: out behind the car)
		local flame = flameEmitter(pipe)
		table.insert(fx.flames, flame)
		local spark = Instance.new("ParticleEmitter")
		spark.Name = "BoostSparks"
		spark.Texture = SPARK
		colorFlame(flame, spark, electric, nil)
		spark.LightEmission = 1
		spark.Size = sequence(0, 0.45, 1, 0)
		spark.Lifetime = NumberRange.new(0.25, 0.5)
		spark.Speed = NumberRange.new(14, 30)
		spark.SpreadAngle = Vector2.new(22, 22)
		spark.Acceleration = Vector3.new(0, -30, 0)
		spark.EmissionDirection = Enum.NormalId.Back
		spark.Rate = 0
		spark.Parent = pipe
		table.insert(fx.sparks, spark)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "BoostSmoke"
		smoke.Texture = SMOKE
		smoke.Color = ColorSequence.new(Color3.fromRGB(226, 226, 232))
		smoke.LightInfluence = 0.6
		smoke.Size = sequence(0, 1.4, 1, 6)
		smoke.Transparency = sequence(0, 0.35, 0.5, 0.7, 1, 1)
		smoke.Lifetime = NumberRange.new(0.6, 1.1)
		smoke.Speed = NumberRange.new(4, 11)
		smoke.SpreadAngle = Vector2.new(35, 20)
		smoke.RotSpeed = NumberRange.new(-60, 60)
		smoke.Rotation = NumberRange.new(0, 360)
		smoke.Drag = 2
		smoke.EmissionDirection = Enum.NormalId.Back
		smoke.Rate = 0
		smoke.Parent = pipe
		table.insert(fx.smoke, smoke)
	end
	-- where its tail lights are, or near enough
	local red = Color3.fromRGB(255, 58, 48)
	local found = false
	for _, name in { "TaillightL", "TaillightR", "Taillight" } do
		local lamp = car:FindFirstChild(name)
		if lamp and lamp:IsA("BasePart") then
			found = true
			table.insert(fx.trails, ribbon(chassis, chassis.CFrame:PointToObjectSpace(lamp.Position) + Vector3.new(0, 0, 0.2), 0.45, red, 0.45, 0.25))
		end
	end
	if not found then
		for _, x in { -0.4, 0.4 } do
			table.insert(fx.trails, ribbon(chassis, Vector3.new(x * size.X, 0.3, half.Z), 0.45, red, 0.45, 0.25))
		end
	end
	local light = Instance.new("PointLight")
	light.Color = if electric then Color3.fromRGB(110, 170, 255) else Color3.fromRGB(255, 160, 80)
	light.Range = 10
	light.Brightness = 0
	light.Parent = attach(chassis, "FlameLight", Vector3.new(0, 0, half.Z + 4))
	fx.light = light
	return fx
end

-- A plane's trails in its smoke's color: longer, thicker, and white again without.
local function colorTrails(fx: Fx, look: Looks.Look?)
	local color = look and Looks.colorAt(look, workspace:GetServerTimeNow())
	for _, trail in fx.trails do
		trail.Color = ColorSequence.new(color or WHITE)
		trail.Lifetime = if color then 3.2 else 1.1
		trail.WidthScale = if color then sequence(0, 2, 1, 9) else sequence(0, 1, 1, 0.3)
		trail.Transparency = sequence(0, if color then 0.15 else 0.35, 1, 1)
	end
end

-- Whether a car's driver has just lifted off at speed: it was pulling, or
-- holding its speed, and now it's slowing.
local LIFT_SPEED, LIFT_EVERY = 42, 0.7
local function lifted(fx: Fx, chassis: BasePart): boolean
	local now = os.clock()
	local dt = now - fx.at
	if dt < 0.08 then
		return false
	end
	local speed = chassis.AssemblyLinearVelocity:Dot(chassis.CFrame.LookVector)
	local push = if dt < 0.5 then (speed - fx.speed) / dt else 0
	local was = fx.push
	fx.at, fx.speed = now, speed
	-- (it eases off over a few readings, so what it was pulling a moment ago is held on to)
	fx.push = if push > was then push else was + (push - was) * 0.35
	if was > -2 and push < -6 and speed > LIFT_SPEED and now - fx.popped > LIFT_EVERY then
		fx.popped, fx.push = now, push
		return true
	end
	return false
end

-- Each frame for a car that's near.
function BoostFx.update(car: Model, chassis: BasePart)
	local kind = car:GetAttribute("VehicleType")
	local fx = built[chassis]
	if kind == "Plane" then
		local cf = chassis.CFrame
		local smoke = Looks.get(car:GetAttribute("Smoke"))
		smoke = if smoke and smoke.color then smoke else nil
		local hard = chassis.AssemblyLinearVelocity.Magnitude > 60 and math.abs(cf.RightVector.Y) > (if smoke then 0.17 else 0.42)
		if not fx and not hard then
			return
		end
		if not fx then
			fx = build(car, chassis)
			built[chassis] = fx
		end
		local id = smoke and smoke.id
		if fx.look ~= id or (hard and smoke and smoke.cycle) then
			fx.look = id
			colorTrails(fx, smoke)
		end
		if fx.on ~= hard then
			fx.on = hard
			for _, trail in fx.trails do
				trail.Enabled = hard
			end
		end
		return
	end
	local untilTime = car:GetAttribute("BoostUntil")
	local on = typeof(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
	local flames = Looks.get(car:GetAttribute("Flame"))
	flames = if flames and flames.color then flames else nil
	if not fx then
		if not on and not flames then
			return
		end
		fx = build(car, chassis)
		built[chassis] = fx
	end
	local id = flames and flames.id
	if fx.look ~= id then
		fx.look = id
		for i, flame in fx.flames do
			colorFlame(flame, fx.sparks[i], kind == "Voltaic", flames)
		end
		if fx.light and flames then
			fx.light.Color = flames.color :: Color3
		end
	end
	if flames and not on and lifted(fx, chassis) then
		for i, flame in fx.flames do
			flame:Emit(9)
			fx.sparks[i]:Emit(4)
		end
	end
	if on ~= fx.on then
		fx.on = on
		for _, list in { fx.flames, fx.trails } :: { { any } } do
			for _, thing in list do
				thing.Enabled = on
			end
		end
		-- off with a bang, and a pop as it lets go
		for _, spark in fx.sparks do
			spark:Emit(if on then 14 else 6)
		end
		if on then
			for _, smoke in fx.smoke do
				smoke:Emit(12)
			end
		end
	end
	if fx.light then
		fx.light.Brightness = if on then 0.35 + math.random() * 0.25 else 0
	end
end

return BoostFx
