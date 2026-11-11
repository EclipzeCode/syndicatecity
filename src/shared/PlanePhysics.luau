--!strict
-- Arcade flight (v0.4, the Kingpin's plane), run wherever the plane is simulated like
-- VehiclePhysics: on the pilot's client, on the server when it's parked or nobody's flying it.
--
-- The throttle is a setting that W and S move up and down (it stays where it's left), and the
-- airspeed follows it. On the ground the plane rolls on its gear and steers like a slow car;
-- past TakeoffSpeed, climbing (E) lifts it off. In the air A/D bank it round, E climbs and Q
-- dives, as fast as ClimbRate allows at full lift. Lift fades out between TakeoffSpeed and
-- StallSpeed, and below that it sinks at SinkRate. The height is capped at MaxAltitude.
--
-- Everything is set directly on the chassis each step: the speed is read back from its
-- velocity, so hitting something takes the speed off (VehicleService calls a big enough loss
-- a crash).

local Types = require(script.Parent.Types)

type Tuning = Types.VehicleTuning

local PlanePhysics = {}

export type Input = {
	throttle: number,
	steer: number,
	pitch: number?,
	parked: boolean?,
	handbrake: boolean?,
}

-- how fast W/S move the throttle setting (full range per second)
local THROTTLE_RATE = 0.7
-- how fast the plane bleeds speed off the throttle in the air, studs/s²
local AIR_DRAG = 10
local BANK = math.rad(32)

type State = { throttle: number }
local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any
local paramsByPlane: { [Model]: RaycastParams } = setmetatable({}, { __mode = "k" }) :: any

local function stateOf(plane: Model): State
	local state = states[plane]
	if not state then
		state = { throttle = 0 }
		states[plane] = state
	end
	return state
end

local function raycastParams(plane: Model): RaycastParams
	local params = paramsByPlane[plane]
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { plane }
		-- the sea holds nothing up: a plane that comes down on it floods (VehicleService)
		params.IgnoreWater = true
		params.RespectCanCollide = true
		paramsByPlane[plane] = params
	end
	return params
end

-- The throttle setting (0-1) on this machine, for the HUD.
function PlanePhysics.throttle(plane: Model): number
	return stateOf(plane).throttle
end

-- The ground under the plane, if it's within reach of the gear.
local function groundBelow(plane: Model, chassis: BasePart, tuning: Tuning): number?
	local reach = chassis.Size.Y / 2 + tuning.RideHeight + 3
	local hit = workspace:Raycast(chassis.Position, Vector3.new(0, -reach, 0), raycastParams(plane))
	return if hit then hit.Position.Y else nil
end

-- Returns whether the plane is on the ground, and its airspeed.
function PlanePhysics.step(plane: Model, chassis: BasePart, tuning: Tuning, input: Input, dt: number): (boolean, number)
	dt = math.min(dt, 1 / 20)
	local state = stateOf(plane)
	local _, yaw, _ = chassis.CFrame:ToEulerAnglesYXZ()
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local speed = math.max(0, chassis.AssemblyLinearVelocity:Dot(forward))
	local gravity = workspace.Gravity
	local takeoff = tuning.TakeoffSpeed or 80
	local stall = tuning.StallSpeed or 55
	local climb = tuning.ClimbRate or 40
	local pitchInput = math.clamp(input.pitch or 0, -1, 1)
	local steer = math.clamp(input.steer, -1, 1)

	if input.parked then
		state.throttle = 0
	else
		state.throttle = math.clamp(state.throttle + math.clamp(input.throttle, -1, 1) * THROTTLE_RATE * dt, 0, 1)
	end

	local groundY = groundBelow(plane, chassis, tuning)
	local gearBottom = chassis.Position.Y - chassis.Size.Y / 2
	local onGround = groundY ~= nil and gearBottom - groundY <= tuning.RideHeight + 0.4

	-- airspeed follows the throttle; on the ground with the throttle closed, the brakes work
	local target = state.throttle * tuning.MaxSpeed
	if speed < target then
		speed = math.min(target, speed + tuning.Acceleration * dt)
	else
		local slow = if onGround and (state.throttle <= 0 or input.handbrake) then tuning.Brake else AIR_DRAG
		speed = math.max(target, speed - slow * dt)
	end
	if onGround and input.handbrake then
		speed = math.max(0, speed - tuning.Brake * dt)
	end

	local lift = math.clamp((speed - stall) / math.max(1, takeoff - stall), 0, 1)
	local position = chassis.Position
	local vy, yawRate, roll, pitch = 0, 0, 0, 0
	if onGround then
		yawRate = -steer * (tuning.TaxiTurnRate or 1) * math.clamp(speed / 12, 0, 1)
		if speed >= takeoff and pitchInput > 0 then
			-- rotate and lift off
			vy = pitchInput * climb * 0.6
			pitch = math.rad(8)
		else
			-- rolling on the gear
			local rest = (groundY :: number) + tuning.RideHeight + chassis.Size.Y / 2
			position = Vector3.new(position.X, rest, position.Z)
		end
	else
		vy = pitchInput * climb * lift - (1 - lift) * (tuning.SinkRate or 35)
		if position.Y >= (tuning.MaxAltitude or 600) and vy > 0 then
			vy = 0
		end
		yawRate = -steer * tuning.TurnRate
		roll = -steer * BANK
		pitch = math.atan2(vy, math.max(speed, 20))
	end

	local newYaw = yaw + yawRate * dt
	chassis.CFrame = CFrame.new(position) * CFrame.fromEulerAnglesYXZ(pitch, newYaw, roll)
	local newForward = Vector3.new(-math.sin(newYaw), 0, -math.cos(newYaw))
	-- the step's gravity is added back, so level flight stays level
	chassis.AssemblyLinearVelocity = newForward * speed + Vector3.new(0, vy + gravity * dt, 0)
	chassis.AssemblyAngularVelocity = Vector3.zero
	return onGround, speed
end

return PlanePhysics
