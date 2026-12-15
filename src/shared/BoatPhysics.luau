--!strict
-- Arcade boat physics (v0.4, the Captain's boat), run wherever the boat is simulated like
-- VehiclePhysics: on the driver's client, on the server when it's moored.
--
-- Afloat, the hull follows the water (Config.Vehicles.Water SurfaceY, plus the swell waveAt gives
-- everyone alike) at the boat's Draft: no buoyancy simulation, the height is held directly, and
-- the hull tips with the swell under it. Throttle and steering work like a car's with weight
-- behind them: the bow rears up as it gets going, it comes up onto the plane and flattens out at
-- speed, swings into turns and leans into them, slides wide the faster it goes, and a hard turn
-- costs it speed. Off the water (a beach, a slipway) it's aground: it barely moves, and only
-- reversing gets it off.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

type Tuning = Types.VehicleTuning

local SURFACE_Y = Config.Vehicles.Water.SurfaceY
-- coasting: drag constant + per stud/s, studs/s²
local COAST_DECEL = 4
local COAST_DRAG = 0.18
-- how quickly the hull settles to its float height (1/s)
local FLOAT_STIFFNESS = 6
-- how quickly it swings into a turn, rolls and pitches (1/s)
local YAW_RESPONSE = 4.5
local ROLL_RESPONSE = 4
local PITCH_RESPONSE = 4
local LEAN = math.rad(13)
-- the bow's rise while it's climbing onto the plane, and once it's there
local BOW_RISE = math.rad(8)
local BOW_PLANING = math.rad(2)
-- how far out of the water it rides on the plane, and the share of its grip it loses by then
local PLANE_LIFT = 0.55
local DRIFT = 0.55

local BoatPhysics = {}

export type Input = {
	throttle: number,
	steer: number,
	parked: boolean?,
	handbrake: boolean?,
}

local paramsByBoat: { [Model]: RaycastParams } = setmetatable({}, { __mode = "k" }) :: any

local function raycastParams(boat: Model): RaycastParams
	local params = paramsByBoat[boat]
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { boat }
		params.IgnoreWater = false
		params.RespectCanCollide = true
		paramsByBoat[boat] = params
	end
	return params
end

-- What's under the hull: "water" (afloat), "land" (aground) or "air" (falling in).
function BoatPhysics.under(boat: Model, chassis: BasePart, tuning: Tuning): string
	local origin = chassis.Position + Vector3.new(0, 3, 0)
	local hit = workspace:Raycast(origin, Vector3.new(0, -(chassis.Size.Y / 2 + 3 + (tuning.Draft or 1) + 2), 0), raycastParams(boat))
	if not hit then
		return "air"
	end
	if hit.Instance:IsA("Terrain") and hit.Material == Enum.Material.Water then
		return "water"
	end
	return "land"
end

-- How far the swell lifts the water at (x, z): two slow waves crossing, at most 0.36 studs. The
-- same for everyone, since it runs on the server's clock (WaterController draws to it too).
function BoatPhysics.waveAt(x: number, z: number, now: number): number
	return 0.21 * math.sin(x * 0.055 + z * 0.018 + now * 1.25) + 0.15 * math.sin(z * 0.072 - x * 0.024 - now * 1.65)
end

-- The chassis height (center) the boat floats at on flat water.
function BoatPhysics.floatY(chassis: BasePart, tuning: Tuning): number
	return SURFACE_Y - (tuning.Draft or 1) + chassis.Size.Y / 2
end

-- Returns what the boat is on ("water", "land" or "air").
function BoatPhysics.step(boat: Model, chassis: BasePart, tuning: Tuning, input: Input, dt: number): string
	dt = math.min(dt, 1 / 20)
	local under = BoatPhysics.under(boat, chassis, tuning)
	local cf = chassis.CFrame
	local oldPitch, yaw, oldRoll = cf:ToEulerAnglesYXZ()
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local velocity = chassis.AssemblyLinearVelocity
	local forwardSpeed = velocity:Dot(forward)
	local sideways = velocity:Dot(right)
	local throttle = math.clamp(input.throttle, -1, 1)
	local gravity = workspace.Gravity

	local function brakeToStop(rate: number): number
		return -math.sign(forwardSpeed) * math.min(math.abs(forwardSpeed) / dt, rate)
	end

	local accel = 0
	local vy = velocity.Y
	local yawRate = 0
	local pitch, roll = 0, 0
	local function ease(from: number, to: number, rate: number): number
		return from + (to - from) * (1 - math.exp(-rate * dt))
	end
	if under == "water" then
		if input.parked or input.handbrake then
			accel = brakeToStop(tuning.Brake)
		elseif throttle > 0 then
			if forwardSpeed < -2 then
				accel = tuning.Brake * throttle
			elseif forwardSpeed < tuning.MaxSpeed then
				accel = tuning.Acceleration * throttle * (1 - 0.6 * math.max(forwardSpeed, 0) / tuning.MaxSpeed)
			end
		elseif throttle < 0 then
			if forwardSpeed > 2 then
				accel = tuning.Brake * throttle
			elseif forwardSpeed > -tuning.ReverseSpeed then
				accel = tuning.Acceleration * 0.5 * throttle
			end
		else
			accel = brakeToStop(COAST_DECEL + COAST_DRAG * math.abs(forwardSpeed))
		end
		local pace = math.clamp(math.abs(forwardSpeed) / tuning.MaxSpeed, 0, 1)
		local planing = math.clamp((pace - 0.3) / 0.4, 0, 1)
		planing = planing * planing * (3 - 2 * planing)
		local steer = math.clamp(input.steer, -1, 1)

		-- the swell under the bow, stern and sides, less of it the faster it skims over the top
		local now = workspace:GetServerTimeNow()
		local at = chassis.Position
		local half = chassis.Size / 2
		local function swell(along: number, across: number): number
			local p = at + forward * along + right * across
			return BoatPhysics.waveAt(p.X, p.Z, now)
		end
		local bow, stern = swell(half.Z, 0), swell(-half.Z, 0)
		local port, starboard = swell(0, -half.X), swell(0, half.X)
		-- a quick slap-slap over the chop at speed
		local chop = 0.09 * planing * math.sin(now * 11)
		local height = BoatPhysics.floatY(chassis, tuning) + (bow + stern + port + starboard) / 4 + PLANE_LIFT * planing + chop
		-- the water holds the hull up at that height
		vy = (height - at.Y) * FLOAT_STIFFNESS + gravity * dt

		-- it slides wide at speed, and scrubbing sideways slows it down
		sideways *= 1 - math.min(1, tuning.Grip * (1 - DRIFT * planing) * dt)
		if forwardSpeed > 2 then
			accel -= math.min(math.abs(sideways) * 0.3 + math.abs(steer) * pace * 9, forwardSpeed / dt)
		end
		-- a boat still turns a little when slow (the outboard swings), more with speed
		local steerFactor = math.clamp(math.abs(forwardSpeed) / 18, 0.25, 1)
		local direction = if forwardSpeed >= -1 then 1 else -1
		yawRate = ease(chassis.AssemblyAngularVelocity.Y, -steer * tuning.TurnRate * steerFactor * direction, YAW_RESPONSE)

		-- bow up under power until it's on the plane; down a touch when the throttle's cut
		local hump = math.sin(math.pi * math.clamp(pace / 0.6, 0, 1))
		local push = if throttle > 0 then 1 elseif forwardSpeed > 12 then -0.35 else 0
		pitch = ease(oldPitch, math.atan2(bow - stern, half.Z * 2) + BOW_RISE * hump * push + BOW_PLANING * planing, PITCH_RESPONSE)
		roll = ease(oldRoll, math.atan2(starboard - port, half.X * 2) - steer * LEAN * pace * direction, ROLL_RESPONSE)
	elseif under == "land" then
		-- aground: the hull digs in; only reversing (or a push) gets it off
		accel = brakeToStop(60)
		if throttle < 0 then
			accel = tuning.Acceleration * 0.3 * throttle
		end
		sideways *= 1 - math.min(1, 6 * dt)
	end
	forwardSpeed += accel * dt

	local position = chassis.Position
	local newYaw = yaw + yawRate * dt
	chassis.CFrame = CFrame.new(position) * CFrame.fromEulerAnglesYXZ(pitch, newYaw, roll)
	local newForward = Vector3.new(-math.sin(newYaw), 0, -math.cos(newYaw))
	local newRight = Vector3.new(-newForward.Z, 0, newForward.X)
	chassis.AssemblyLinearVelocity = newForward * forwardSpeed + newRight * sideways + Vector3.new(0, vy, 0)
	chassis.AssemblyAngularVelocity = Vector3.new(0, yawRate, 0)
	return under
end

return BoatPhysics
