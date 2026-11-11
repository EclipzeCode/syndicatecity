--!strict
-- Arcade boat physics (v0.4, the Captain's boat), run wherever the boat is simulated like
-- VehiclePhysics: on the driver's client, on the server when it's moored.
--
-- Afloat, the hull sits on the water (Config.Vehicles.Water SurfaceY) at the boat's Draft: no
-- buoyancy simulation, the height is held directly, and the hull stays upright with a slight
-- lean into turns. Throttle and steering work like a car's, with less grip, so it drifts
-- through turns. Off the water (a beach, a slipway) it's aground: it barely moves, and only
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

-- The chassis height (centre) the boat floats at.
function BoatPhysics.floatY(chassis: BasePart, tuning: Tuning): number
	return SURFACE_Y - (tuning.Draft or 1) + chassis.Size.Y / 2
end

-- Returns what the boat is on ("water", "land" or "air").
function BoatPhysics.step(boat: Model, chassis: BasePart, tuning: Tuning, input: Input, dt: number): string
	dt = math.min(dt, 1 / 20)
	local under = BoatPhysics.under(boat, chassis, tuning)
	local cf = chassis.CFrame
	local _, yaw, _ = cf:ToEulerAnglesYXZ()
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
	local lean = 0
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
		-- the water holds the hull up at its float height
		vy = (BoatPhysics.floatY(chassis, tuning) - chassis.Position.Y) * FLOAT_STIFFNESS + gravity * dt
		sideways *= 1 - math.min(1, tuning.Grip * dt)
		-- a boat still turns a little when slow (the outboard swings), more with speed
		local steerFactor = math.clamp(math.abs(forwardSpeed) / 18, 0.25, 1)
		local direction = if forwardSpeed >= -1 then 1 else -1
		yawRate = -math.clamp(input.steer, -1, 1) * tuning.TurnRate * steerFactor * direction
		lean = math.clamp(input.steer, -1, 1) * math.rad(7) * math.clamp(math.abs(forwardSpeed) / tuning.MaxSpeed, 0, 1)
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
	-- bow up a touch under power, upright otherwise
	local pitch = if under == "water" then math.rad(4) * math.clamp(forwardSpeed / tuning.MaxSpeed, 0, 1) else 0
	chassis.CFrame = CFrame.new(position) * CFrame.fromEulerAnglesYXZ(pitch, newYaw, lean)
	local newForward = Vector3.new(-math.sin(newYaw), 0, -math.cos(newYaw))
	local newRight = Vector3.new(-newForward.Z, 0, newForward.X)
	chassis.AssemblyLinearVelocity = newForward * forwardSpeed + newRight * sideways + Vector3.new(0, vy, 0)
	chassis.AssemblyAngularVelocity = Vector3.new(0, yawRate, 0)
	return under
end

return BoatPhysics
