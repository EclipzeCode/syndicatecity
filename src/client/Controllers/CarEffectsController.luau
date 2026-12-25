--!strict
-- Local-only car effects for every car near the camera:
--   * wheels roll with the car's speed and the front ones steer into turns (CarFactory hangs the
--     wheels on Motor6Ds named WheelMotor; this sets their Transform)
--   * at speed the spokes blur: a see-through disc over each rim, thicker the faster it turns
--   * boat and plane propellers (on Motor6Ds named PropellerMotor) spin up while someone is at
--     the controls, faster with speed
--   * a trail behind the rear wheels that depends on the ground: dust and tire tracks on dirt,
--     grass and sand, nothing on pavement
--   * a boost's flames, trails and smoke (BoostFx)
--   * a car just taken from a parking bay (VehicleService marks it SpawnedAt) fades in over a
--     puff of dust
-- Nothing here replicates or affects physics.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Looks = require(ReplicatedStorage.Shared.Looks)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)

local BoostFx = require(script.Parent.BoostFx)
local SpeedController = require(script.Parent.SpeedController)

local CarEffectsController = {}

-- only cars this close to the camera are animated
local RANGE = 350
-- how often each car checks the ground under it
local SURFACE_INTERVAL = 0.15
-- underglow is only lit on cars this close (it's four lights each)
local GLOW_RANGE = 130
-- slower than this, no dust or tracks
local MIN_TRAIL_SPEED = 6
local MAX_STEER = math.rad(30)
local MAX_LEAN = math.rad(Config.Vehicles.Types.Motorcycle.MaxLean)
-- sideways faster than this, the tires smoke
local SMOKE_SPEED = 13
-- propeller speed (radians a second): idling with a driver aboard, and extra per stud a second
local PROP_IDLE = 28
local PROP_PER_SPEED = 0.9
local PROP_MAX = 80

-- How each surface looks behind a car. Paved surfaces leave nothing.
type SurfaceLook = { dust: Color3, track: Color3, rate: number, size: number }
local LOOKS: { [string]: SurfaceLook } = {
	dirt = { dust = Color3.fromRGB(196, 160, 116), track = Color3.fromRGB(92, 70, 48), rate = 36, size = 4.5 },
	grass = { dust = Color3.fromRGB(164, 150, 102), track = Color3.fromRGB(70, 96, 48), rate = 24, size = 3.2 },
	-- (tires smoking on pavement)
	slide = { dust = Color3.fromRGB(232, 232, 236), track = Color3.fromRGB(40, 40, 44), rate = 40, size = 5 },
	sand = { dust = Color3.fromRGB(240, 222, 176), track = Color3.fromRGB(176, 150, 104), rate = 32, size = 4 },
}

-- the spokes start to blur at the first of these speeds and are nearly gone by the second; only close by
local BLUR_FROM, BLUR_TO = 45, 120
local BLUR_RANGE = 110

type Wheel = { motor: Motor6D, front: boolean, radius: number, spin: number }
type CarFx = {
	car: Model,
	chassis: BasePart,
	wheels: { Wheel },
	propellers: { Motor6D },
	-- the discs over its rims, once it's gone fast enough near enough to need them
	blurs: { BasePart }?,
	-- a motorcycle's, and how far it's leaning
	leanMotor: Motor6D?,
	lean: number,
	propSpin: number,
	propRate: number,
	steer: number,
	emitters: { ParticleEmitter },
	trails: { Trail },
	surface: string,
	nextSurfaceCheck: number,
	active: boolean,
	-- which underglow is lit (Shared/Looks)
	glow: string?,
	-- whether its color's being turned (a pearl finish)
	pearl: boolean?,
}

local cars: { [Model]: CarFx } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false

local function setTrail(fx: CarFx, look: SurfaceLook?, speed: number)
	local on = look ~= nil and speed > MIN_TRAIL_SPEED
	for _, emitter in fx.emitters do
		emitter.Enabled = on
		if look then
			emitter.Color = ColorSequence.new(look.dust)
			emitter.Rate = look.rate * math.clamp(speed / 50, 0.3, 1.5)
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, look.size * 0.4),
				NumberSequenceKeypoint.new(1, look.size),
			})
		end
	end
	for _, trail in fx.trails do
		trail.Enabled = on
		if look then
			trail.Color = ColorSequence.new(look.track)
		end
	end
end

-- Dust emitters and track ribbons at the bottom of the two rear wheels (worked out from the car's
-- tuning, the same way CarFactory places the wheels).
local function buildTrail(fx: CarFx)
	local chassis = fx.chassis
	local tuning = Config.Vehicles.Types[fx.car:GetAttribute("VehicleType") :: string]
	if not tuning then
		return
	end
	local half = tuning.Size / 2
	local rear: { Vector3 } = {}
	for _, x in { -1, 1 } do
		table.insert(rear, Vector3.new(x * (half.X - 0.5), -half.Y - tuning.RideHeight + 0.15, half.Z - ((tuning :: any).WheelInset or 2.6)))
	end
	for _, bottom in rear do
		local dustPoint = Instance.new("Attachment")
		dustPoint.Name = "DustPoint"
		-- just behind and outside the tire, so the body doesn't hide it
		dustPoint.Position = bottom + Vector3.new(math.sign(bottom.X) * 0.6, 0.8, 1.8)
		dustPoint.Parent = chassis
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Dust"
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Lifetime = NumberRange.new(0.7, 1.4)
		emitter.Speed = NumberRange.new(3, 7)
		emitter.SpreadAngle = Vector2.new(40, 40)
		emitter.Acceleration = Vector3.new(0, 5, 0)
		emitter.Drag = 2
		emitter.RotSpeed = NumberRange.new(-40, 40)
		emitter.LightInfluence = 0.4
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.6, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.EmissionDirection = Enum.NormalId.Back
		emitter.Enabled = false
		emitter.Parent = dustPoint
		table.insert(fx.emitters, emitter)

		-- a flat ribbon the width of the tire, lying on the ground behind it
		local a0 = Instance.new("Attachment")
		a0.Position = bottom + Vector3.new(-0.7, 0, 0)
		a0.Parent = chassis
		local a1 = Instance.new("Attachment")
		a1.Position = bottom + Vector3.new(0.7, 0, 0)
		a1.Parent = chassis
		local trail = Instance.new("Trail")
		trail.Name = "TireTrack"
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 2.5
		trail.MinLength = 0.3
		trail.FaceCamera = false
		trail.LightInfluence = 1
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Enabled = false
		trail.Parent = chassis
		table.insert(fx.trails, trail)
	end
end

-- Tires' smoke on pavement, in the color a car's wearing (Shared/Looks).
local function slideLook(fx: CarFx): SurfaceLook
	local look = Looks.get(fx.car:GetAttribute("Smoke"))
	local color = look and Looks.colorAt(look, workspace:GetServerTimeNow())
	return if color then { dust = color, track = LOOKS.slide.track, rate = 52, size = 6 } else LOOKS.slide
end

-- What a car's looks need done here: its underglow lit while it's near (and moving, if it's one that
-- does), and a pearl finish turning with the way it's seen.
local function paintLooks(fx: CarFx, eye: Vector3)
	local body = fx.car:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then
		return
	end
	local offset = eye - body.Position
	local want = fx.car:GetAttribute("Glow") :: string?
	if want == "glow.none" or offset.Magnitude > GLOW_RANGE then
		want = nil
	end
	if want ~= fx.glow then
		local tire = (fx.car:FindFirstChild("WheelFL") or fx.car:FindFirstChild("WheelF")) :: BasePart?
		local boat = fx.car:GetAttribute("VehicleType") == "Boat"
		if want and not tire and not boat then
			return
		end
		fx.glow = want
		-- (a boat's lights the water round it)
		local ground = if tire then body.CFrame:PointToObjectSpace(tire.Position).Y * -1 + tire.Size.Y / 2 elseif boat then body.CFrame:PointToObjectSpace(fx.chassis.Position).Y * -1 else 2
		Looks.glow(body, ground, want)
	end
	local look = Looks.get(fx.glow)
	if look and (look.pulse or look.cycle) then
		Looks.glowColor(body, Looks.colorAt(look, workspace:GetServerTimeNow()) :: Color3)
	end
	local paint = fx.car:GetAttribute("Paint")
	if fx.car:GetAttribute("Finish") == "finish.pearl" and typeof(paint) == "Color3" and offset.Magnitude > 1 then
		body.Color = Looks.pearl(paint, math.abs(offset.Unit:Dot(body.CFrame.RightVector)))
		fx.pearl = true
	elseif fx.pearl and typeof(paint) == "Color3" then
		body.Color = paint
		fx.pearl = nil
	end
end

-- A disc just outside each rim, in the rim's color, that turns with the tire.
local function buildBlurs(fx: CarFx): { BasePart }
	local list = {}
	for _, corner in { "FL", "FR", "RL", "RR" } do
		local tire = fx.car:FindFirstChild("Wheel" .. corner)
		local rim = fx.car:FindFirstChild("Hubcap" .. corner)
		if not (tire and rim and tire:IsA("BasePart") and rim:IsA("BasePart")) then
			continue
		end
		local side = if string.sub(corner, 2) == "L" then -1 else 1
		local worn = fx.car:FindFirstChild("RimPart") :: BasePart?
		local disc = Instance.new("Part")
		disc.Name = "WheelBlur"
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(0.05, tire.Size.Y * 0.72, tire.Size.Y * 0.72)
		disc.Color = ((worn or rim) :: BasePart).Color:Lerp(Color3.fromRGB(40, 40, 46), 0.45)
		disc.Material = Enum.Material.SmoothPlastic
		disc.Transparency = 1
		disc.CastShadow = false
		disc.Massless = true
		disc.CanCollide, disc.CanTouch, disc.CanQuery = false, false, false
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1 = tire, disc
		weld.C0 = CFrame.new(side * (tire.Size.X / 2 - 0.04), 0, 0)
		weld.Parent = disc
		disc.Parent = fx.car
		table.insert(list, disc)
	end
	return list
end

local function blurWheels(fx: CarFx, speed: number, near: boolean)
	local amount = if near and SpeedController.mode() < 3 then math.clamp((speed - BLUR_FROM) / (BLUR_TO - BLUR_FROM), 0, 1) else 0
	if not fx.blurs then
		if amount <= 0 or fx.car:GetAttribute("VehicleType") == "Motorcycle" then
			return
		end
		fx.blurs = buildBlurs(fx)
	end
	for _, disc in fx.blurs :: { BasePart } do
		disc.Transparency = if amount <= 0 then 1 else 0.85 - 0.6 * amount
	end
end

local function track(car: Instance)
	if not car:IsA("Model") or cars[car] then
		return
	end
	local chassis = car.PrimaryPart or car:WaitForChild("Chassis", 5)
	if not chassis or not chassis:IsA("BasePart") or not car.Parent then
		return
	end
	local fx: CarFx = {
		car = car,
		chassis = chassis,
		wheels = {},
		propellers = {},
		leanMotor = nil,
		lean = 0,
		propSpin = 0,
		propRate = 0,
		steer = 0,
		emitters = {},
		trails = {},
		surface = "paved",
		nextSurfaceCheck = 0,
		active = true,
	}
	-- wheel parts can stream in after the car itself
	local function addMotor(motor: Instance)
		if motor:IsA("Motor6D") and motor.Name == "WheelMotor" then
			table.insert(fx.wheels, {
				motor = motor,
				front = motor:GetAttribute("Front") == true,
				radius = (motor:GetAttribute("Radius") :: number?) or 1.5,
				spin = 0,
			})
		elseif motor:IsA("Motor6D") and motor.Name == "PropellerMotor" then
			table.insert(fx.propellers, motor)
		elseif motor:IsA("Motor6D") and motor.Name == "LeanMotor" then
			fx.leanMotor = motor
		end
	end
	for _, d in car:GetDescendants() do
		addMotor(d)
	end
	car.DescendantAdded:Connect(addMotor)
	buildTrail(fx)
	cars[car] = fx
end

local function untrack(car: Instance)
	cars[car :: Model] = nil
end

local function update(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	for car, fx in cars do
		local chassis = fx.chassis
		if not car.Parent or not chassis.Parent then
			cars[car] = nil
			continue
		end
		if (chassis.Position - eye).Magnitude > RANGE then
			if fx.active then
				fx.active = false
				setTrail(fx, nil, 0)
				paintLooks(fx, eye)
			end
			continue
		end
		fx.active = true

		local cf = chassis.CFrame
		local velocity = chassis.AssemblyLinearVelocity
		local forwardSpeed = velocity:Dot(cf.LookVector)
		local yawRate = chassis.AssemblyAngularVelocity:Dot(cf.UpVector)

		-- steer angle from how fast the car is turning for its speed (bicycle model), so it
		-- works the same for every car whoever simulates it
		local target = 0
		if math.abs(forwardSpeed) > 2 then
			target = math.clamp(math.atan(yawRate * 9 / forwardSpeed), -MAX_STEER, MAX_STEER)
		end
		fx.steer += (target - fx.steer) * math.min(1, dt * 10)

		for _, wheel in fx.wheels do
			-- rolling forward (-Z) turns the top of the wheel toward the front
			wheel.spin = (wheel.spin - forwardSpeed / wheel.radius * dt) % (math.pi * 2)
			local steer = if wheel.front then CFrame.Angles(0, fx.steer, 0) else CFrame.identity
			wheel.motor.Transform = steer * CFrame.Angles(wheel.spin, 0, 0)
		end

		blurWheels(fx, math.abs(forwardSpeed), (chassis.Position - eye).Magnitude < BLUR_RANGE)
		BoostFx.update(car, chassis)

		if fx.leanMotor then
			-- into the turn, further the faster it's going; on its stand with nobody aboard
			local seat = car:FindFirstChild("DriverSeat") :: VehicleSeat?
			local tip = if seat and seat.Occupant then math.clamp(math.atan(yawRate * forwardSpeed / 110), -MAX_LEAN, MAX_LEAN) else math.rad(9)
			fx.lean += (tip - fx.lean) * math.min(1, dt * 7)
			fx.leanMotor.Transform = CFrame.Angles(0, 0, fx.lean)
		end

		if #fx.propellers > 0 then
			local seat = car:FindFirstChild("DriverSeat") :: VehicleSeat?
			local driven = seat ~= nil and seat.Occupant ~= nil
			local target = if driven then math.min(PROP_MAX, PROP_IDLE + math.abs(forwardSpeed) * PROP_PER_SPEED) else 0
			-- spool up quickly, wind down slowly
			fx.propRate += (target - fx.propRate) * math.min(1, dt * (if target > fx.propRate then 3 else 0.8))
			fx.propSpin = (fx.propSpin + fx.propRate * dt) % (math.pi * 2)
			for _, motor in fx.propellers do
				motor.Transform = CFrame.Angles(0, 0, fx.propSpin)
			end
		end

		if now >= fx.nextSurfaceCheck then
			fx.nextSurfaceCheck = now + SURFACE_INTERVAL
			rayParams.FilterDescendantsInstances = { car }
			local result = workspace:Raycast(cf.Position, -cf.UpVector * 8, rayParams)
			fx.surface = if result then VehiclePhysics.surfaceOf(result) else "air"
			local sliding = math.abs(velocity:Dot(cf.RightVector)) > SMOKE_SPEED and fx.surface ~= "air"
			setTrail(fx, LOOKS[fx.surface] or (if sliding then slideLook(fx) else nil), if sliding then velocity.Magnitude else math.abs(forwardSpeed))
			paintLooks(fx, eye)
		end
	end
end

-- how long a freshly spawned car takes to fade in
local SPAWN_FADE = 0.55

-- Fades a car in that was spawned a moment ago, with a ring of dust kicked up round it.
local function spawnIn(car: Instance)
	local spawnedAt = car:GetAttribute("SpawnedAt")
	if not car:IsA("Model") or typeof(spawnedAt) ~= "number" or workspace:GetServerTimeNow() - spawnedAt > 1.5 then
		return
	end
	-- the car's parts may still be streaming in
	task.wait()
	local parts: { BasePart } = {}
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
			table.insert(parts, d)
		end
	end
	local box, size = car:GetBoundingBox()
	local puff = Instance.new("Part")
	puff.Name = "SpawnPuff"
	puff.Anchored = true
	puff.CanCollide = false
	puff.CanQuery = false
	puff.CanTouch = false
	puff.Transparency = 1
	puff.Size = Vector3.new(size.X + 2, 0.2, size.Z + 2)
	puff.CFrame = box * CFrame.new(0, -size.Y / 2 + 0.3, 0)
	local dust = Instance.new("ParticleEmitter")
	dust.Color = ColorSequence.new(Color3.fromRGB(214, 210, 200))
	dust.LightEmission = 0.1
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(1, 4),
	})
	dust.Lifetime = NumberRange.new(0.6, 1)
	dust.Speed = NumberRange.new(3, 7)
	dust.SpreadAngle = Vector2.new(80, 80)
	dust.Drag = 3
	dust.Rate = 0
	dust.Parent = puff
	puff.Parent = workspace
	dust:Emit(28)
	game:GetService("Debris"):AddItem(puff, 1.5)
	local started = os.clock()
	while true do
		local alpha = math.clamp((os.clock() - started) / SPAWN_FADE, 0, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)
		for _, part in parts do
			part.LocalTransparencyModifier = 1 - eased
		end
		if alpha >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
end

function CarEffectsController.init()
	CollectionService:GetInstanceAddedSignal("Vehicle"):Connect(function(car)
		task.spawn(track, car)
		task.spawn(spawnIn, car)
	end)
	CollectionService:GetInstanceRemovedSignal("Vehicle"):Connect(untrack)
	for _, car in CollectionService:GetTagged("Vehicle") do
		task.spawn(track, car)
	end
	RunService.RenderStepped:Connect(update)
end

return CarEffectsController
