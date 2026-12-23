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
-- v0.6 landing help: within FlareHeight studs of the ground (measured straight down) the plane
-- flares by itself. Its bank and nose-down pitch fade out, so a wingtip or the nose can't hit
-- the runway first, and however steeply or slowly it comes in it sinks no faster than
-- TouchdownSink as the wheels reach the ground. A stall close to the ground mushes down gently.
--
-- Banking eases in and out: A/D set the bank the plane rolls toward (it takes about half a second
-- to get there, and as long to roll level again), and it turns as hard as it's banked, so a turn
-- builds up and unwinds instead of snapping. Climbing and diving ease in the same way.
--
-- v0.11 on the ground it tilts with the slope (level, its nose dug into a hillside and held it
-- there), and with the throttle closed, S held from a standstill backs it up, away from whatever
-- it's nosed into. An empty tank cuts the throttle.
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
	cut: boolean?, -- the engine's dead (an empty tank): the throttle falls to nothing
}

-- how fast W/S move the throttle setting (full range per second)
local THROTTLE_RATE = 0.7
-- how fast the plane bleeds speed off the throttle in the air, studs/s²
local AIR_DRAG = 10
local BANK = math.rad(32)
-- A/D are eased in first (STEER_RESPONSE, 1/s), and the bank follows that (ROLL_RESPONSE), so a
-- roll starts gently, builds, and settles: about half a second to bank fully. MAX_ROLL_RATE caps
-- how fast it rolls, so a full left-to-right reversal takes a moment
local STEER_RESPONSE = 7
local ROLL_RESPONSE = 4.5
local MAX_ROLL_RATE = math.rad(75)
-- how quickly climbing and diving follow E/Q (1/s)
local PITCH_RESPONSE = 3

-- the steepest ground the plane tilts to; anything steeper is something in its way
local MAX_SLOPE = math.rad(18)
-- how quickly it tilts (1/s)
local SLOPE_RESPONSE = 10
-- under this speed (studs/s) it counts as standing still
local STANDSTILL = 1

type State = {
	throttle: number,
	bank: number,
	pitchIn: number,
	steerIn: number,
	slope: number, -- the tilt of the ground it's rolling on
	grounded: boolean,
	braking: boolean, -- S is down
	reverse: boolean, -- and was pressed at a standstill, so it backs up
}
local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any
local paramsByPlane: { [Model]: RaycastParams } = setmetatable({}, { __mode = "k" }) :: any

local function stateOf(plane: Model): State
	local state = states[plane]
	if not state then
		state = { throttle = 0, bank = 0, pitchIn = 0, steerIn = 0, slope = 0, grounded = false, braking = false, reverse = false }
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

-- The plane's bank on this machine (radians, positive rolling left), for tests.
function PlanePhysics.bank(plane: Model): number
	return stateOf(plane).bank
end

-- The throttle setting (0-1) on this machine, for the HUD.
function PlanePhysics.throttle(plane: Model): number
	return stateOf(plane).throttle
end

-- A new pilot takes the controls: the throttle is set to the speed it's going, not to wherever
-- they left it the last time they flew this plane.
function PlanePhysics.takeControls(plane: Model, chassis: BasePart, tuning: Tuning)
	local velocity = chassis.AssemblyLinearVelocity
	local state = stateOf(plane)
	state.throttle = math.clamp(Vector3.new(velocity.X, 0, velocity.Z).Magnitude / tuning.MaxSpeed, 0, 1)
	if state.throttle < 0.02 then
		state.throttle = 0
	end
	state.pitchIn, state.steerIn = 0, 0
	state.braking, state.reverse = false, false
end

-- The slope of the ground from the plane's tail to its nose (radians, positive uphill) and how
-- high it is halfway between them; nil if there's no such ground, or it's too steep to roll on.
local function slopeBelow(plane: Model, chassis: BasePart, forward: Vector3, groundY: number): (number?, number)
	local reach = chassis.Size.Z / 2
	local params = raycastParams(plane)
	local heights = {}
	for i, side in { 1, -1 } do
		local over = Vector3.new(chassis.Position.X, groundY, chassis.Position.Z) + forward * (side * reach)
		local up = reach * math.tan(MAX_SLOPE) + 1
		local hit = workspace:Raycast(over + Vector3.new(0, up, 0), Vector3.new(0, -2 * up, 0), params)
		if not hit then
			return nil, groundY
		end
		heights[i] = hit.Position.Y
	end
	local slope = math.atan2(heights[1] - heights[2], 2 * reach)
	if math.abs(slope) > MAX_SLOPE then
		return nil, groundY
	end
	return slope, (heights[1] + heights[2]) / 2
end

-- The ground under the plane, if it's within reach of the gear.
local function groundBelow(plane: Model, chassis: BasePart, tuning: Tuning): number?
	local reach = chassis.Size.Y / 2 + tuning.RideHeight + 3
	local hit = workspace:Raycast(chassis.Position, Vector3.new(0, -reach, 0), raycastParams(plane))
	return if hit then hit.Position.Y else nil
end

local FLARE_PROBE = 200

-- How high the plane's wheels are over whatever is straight below it (the sea counts as
-- nothing), up to FLARE_PROBE studs; nil if higher than that. Also for the flight display.
function PlanePhysics.heightAboveGround(plane: Model, chassis: BasePart, tuning: Tuning): number?
	local hit = workspace:Raycast(chassis.Position, Vector3.new(0, -FLARE_PROBE, 0), raycastParams(plane))
	if not hit then
		return nil
	end
	local gearBottom = chassis.Position.Y - chassis.Size.Y / 2 - tuning.RideHeight
	return math.max(0, gearBottom - hit.Position.Y)
end

-- Returns whether the plane is on the ground, and its airspeed.
function PlanePhysics.step(plane: Model, chassis: BasePart, tuning: Tuning, input: Input, dt: number): (boolean, number)
	dt = math.min(dt, 1 / 20)
	local state = stateOf(plane)
	local _, yaw, _ = chassis.CFrame:ToEulerAnglesYXZ()
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local rolling = chassis.AssemblyLinearVelocity:Dot(forward)
	local gravity = workspace.Gravity
	local takeoff = tuning.TakeoffSpeed or 80
	local stall = tuning.StallSpeed or 55
	local climb = tuning.ClimbRate or 40
	local steer = math.clamp(input.steer, -1, 1)
	-- E/Q ease in
	state.pitchIn += (math.clamp(input.pitch or 0, -1, 1) - state.pitchIn) * (1 - math.exp(-PITCH_RESPONSE * dt))
	local pitchInput = state.pitchIn

	if input.parked then
		state.throttle = 0
	elseif input.cut then
		state.throttle = math.max(0, state.throttle - THROTTLE_RATE * dt)
	else
		state.throttle = math.clamp(state.throttle + math.clamp(input.throttle, -1, 1) * THROTTLE_RATE * dt, 0, 1)
	end

	local groundY = groundBelow(plane, chassis, tuning)
	local gearBottom = chassis.Position.Y - chassis.Size.Y / 2
	local onGround = groundY ~= nil and gearBottom - groundY <= tuning.RideHeight
		-- (too slow to fly, it stays on its gear over the brow of a hill)
		+ (if state.grounded and math.abs(rolling) < takeoff then 1 else 0.4)
	state.grounded = onGround
	local speed = if onGround then rolling else math.max(0, rolling)

	-- backing up: S pressed when it's already standing still, so braking to a stop doesn't
	local braking = input.throttle < -0.1 and not input.parked
	if braking and not state.braking then
		state.reverse = math.abs(rolling) < STANDSTILL
	elseif not braking then
		state.reverse = false
	end
	state.braking = braking
	local backingUp = onGround and state.reverse and state.throttle <= 0 and not input.cut

	-- airspeed follows the throttle; on the ground with the throttle closed, the brakes work
	local target = state.throttle * tuning.MaxSpeed
	if backingUp then
		speed = math.max(-tuning.ReverseSpeed, speed - tuning.Acceleration * 0.5 * dt)
	elseif speed < 0 and target <= 0 then
		speed = math.min(0, speed + tuning.Brake * dt)
	elseif speed < target then
		speed = math.min(target, speed + tuning.Acceleration * dt)
	else
		local slow = if onGround and (state.throttle <= 0 or input.handbrake) then tuning.Brake else AIR_DRAG
		speed = math.max(target, speed - slow * dt)
	end
	if onGround and input.handbrake then
		speed = if speed > 0 then math.max(0, speed - tuning.Brake * dt) else math.min(0, speed + tuning.Brake * dt)
	end

	local lift = math.clamp((speed - stall) / math.max(1, takeoff - stall), 0, 1)
	local position = chassis.Position
	local vy, yawRate, roll, pitch = 0, 0, 0, 0
	-- the bank rolls toward where A/D want it (level on the ground), never faster than
	-- MAX_ROLL_RATE
	state.steerIn += (steer - state.steerIn) * (1 - math.exp(-STEER_RESPONSE * dt))
	local wantBank = if onGround then 0 else -state.steerIn * BANK
	local change = (wantBank - state.bank) * (1 - math.exp(-ROLL_RESPONSE * dt))
	state.bank += math.clamp(change, -MAX_ROLL_RATE * dt, MAX_ROLL_RATE * dt)
	if onGround then
		yawRate = -steer * (tuning.TaxiTurnRate or 1) * math.clamp(speed / 12, -1, 1)
		local slope, middle = slopeBelow(plane, chassis, forward, groundY :: number)
		state.slope += ((slope or 0) - state.slope) * (1 - math.exp(-SLOPE_RESPONSE * dt))
		-- (once E is most of the way in: the eased input never quite settles back to zero)
		if speed >= takeoff and pitchInput > 0.2 then
			-- rotate and lift off
			vy = pitchInput * climb * 0.6
			pitch = state.slope + math.rad(8)
		else
			-- rolling on the gear
			pitch = state.slope
			local rest = math.max(groundY :: number, middle) + tuning.RideHeight + chassis.Size.Y / 2
			position = Vector3.new(position.X, rest, position.Z)
		end
	else
		state.slope = 0
		vy = pitchInput * climb * lift - (1 - lift) * (tuning.SinkRate or 35)
		if position.Y >= (tuning.MaxAltitude or 600) and vy > 0 then
			vy = 0
		end
		-- it turns as hard as it's banked
		yawRate = tuning.TurnRate * state.bank / BANK
		roll = state.bank
		pitch = math.atan2(vy, math.max(speed, 20))
		-- the landing help: close to the ground, level out and sink gently
		local flare = tuning.FlareHeight or 0
		local height = if flare > 0 then PlanePhysics.heightAboveGround(plane, chassis, tuning) else nil
		if height and height < flare then
			local k = height / flare
			local gentle = tuning.TouchdownSink or 7
			-- the sink allowed grows from TouchdownSink at the wheels to a steep dive at the top
			vy = math.max(vy, -(gentle + k * k * (climb + (tuning.SinkRate or 35))))
			roll *= 0.25 + 0.75 * k
			pitch = math.max(math.atan2(vy, math.max(speed, 20)), -math.rad(3 + 25 * k))
		end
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
