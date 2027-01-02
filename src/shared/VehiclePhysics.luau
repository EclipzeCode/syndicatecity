--!strict
-- Arcade raycast car physics, shared so it runs wherever the car is simulated: on the driver's client
-- for player-driven cars (they own the physics), on the server for parked and police cars.
--
-- The chassis floats on four raycast springs; driving, grip and steering are impulses on the chassis.
-- Wheels are visual only. Front of the car is the chassis LookVector (-Z).
--
-- Off the road (grass, sand, terrain) the car is much slower: each wheel checks what it's
-- standing on, and the top speed and acceleration scale with the share of wheels off-road
-- (Config.Vehicles.Offroad).
--
-- v0.6 garage parts (Tires and Brakes attributes on the car, Config.Dealership.Parts) change the
-- tuning a car drives with: see withParts.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)
local BoatPhysics = require(script.Parent.BoatPhysics)
local PlanePhysics = require(script.Parent.PlanePhysics)

local OFFROAD = Config.Vehicles.Offroad
local PARTS = Config.Dealership.Parts
local SPIKES = Config.Pvp.Gadgets.Spikes

type Tuning = Types.VehicleTuning

local VehiclePhysics = {}

export type Input = {
	throttle: number, -- -1..1
	steer: number, -- -1 (left) .. 1 (right)
	parked: boolean?, -- strong brake when nobody is driving
	handbrake: boolean?, -- strong brake while held (Space)
	pitch: number?, -- planes: -1 (dive) .. 1 (climb)
	cut: boolean?, -- planes: out of fuel, so the throttle closes
}

-- Coasting slows the car like engine braking plus drag, studs/s² (constant + per stud/s), so a
-- car you stop driving comes to rest in a few seconds instead of sliding forever.
local COAST_DECEL = 6
local COAST_DRAG = 0.25
-- Below this speed with no throttle the car holds still, like a car in gear with the brake on.
local HOLD_SPEED = 1.5
-- Share of gravity's pull along the slope that's canceled while the wheels are down: Roblox
-- gravity is far stronger than a car's acceleration, so without help no car could climb a hill.
local HILL_ASSIST = 0.85

-- Sliding: the handbrake with the wheel turned, at speed, lets the back go (a drift). How little the
-- tires hold then, how much more it turns, what it costs in speed, and how long they take to bite again.
local SLIDE_SPEED = 28
local SLIDE_GRIP = 0.2
local SLIDE_TURN = 1.25
local SLIDE_DRAG = 10
local SLIDE_RECOVER = 1.6
local slides: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Until when each car floats after a stunt ramp (Config.Stunts.Ramp).
local RAMP = Config.Stunts.Ramp
local floatUntil: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

-- what's left of grip and brakes on a wet road (each client's own: WeatherController)
local roadGrip, roadBrake = 1, 1
function VehiclePhysics.setRoad(grip: number, brake: number)
	roadGrip, roadBrake = grip, brake
end

-- cars on a stunt ramp that haven't left it yet
local onRamp: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local paramsByCar: { [Model]: RaycastParams } = setmetatable({}, { __mode = "k" }) :: any

local function raycastParams(car: Model): RaycastParams
	local params = paramsByCar[car]
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { car }
		params.CollisionGroup = "WheelRay"
		-- water holds nothing up: the wheels reach through it to the bed below, and a car that goes
		-- in too deep sinks (VehicleService)
		params.IgnoreWater = true
		-- drive over pads and other non-solid markers instead of bumping up onto them
		params.RespectCanCollide = true
		paramsByCar[car] = params
	end
	return params
end

-- What a ray hit, as a surface name: "asphalt", "concrete" or "paved" (roads, lots, anything
-- unlabelled), "dirt" (dirt roads and yards), "grass", "sand" or "water" (only for rays that
-- don't ignore it, like the tire sounds). MapBuilder labels map
-- parts with a Surface attribute; terrain goes by its material.
function VehiclePhysics.surfaceOf(result: RaycastResult): string
	local instance = result.Instance
	if instance:IsA("Terrain") then
		local material = result.Material
		if material == Enum.Material.Sand then
			return "sand"
		elseif material == Enum.Material.Water then
			return "water"
		elseif material == Enum.Material.Ground or material == Enum.Material.Mud then
			return "dirt"
		end
		return "grass"
	end
	local surface = instance:GetAttribute("Surface")
	return if typeof(surface) == "string" then surface else "paved"
end

-- Whether a surface counts as off the road (dirt roads and yards are still roads).
function VehiclePhysics.isOffroad(surface: string): boolean
	return surface == "grass" or surface == "sand" or surface == "water"
end

-- Where a parked car's wheels last met the ground. While it sits still that's looked up again only
-- now and then, so a street of parked cars costs next to nothing; the springs still hold it up and
-- it's still pushed when something hits it.
type Rest = { at: CFrame, till: number, hits: { RaycastResult | false } }
local REST_SECONDS = 0.5
local REST_MOVE = 0.05
local resting: { [Model]: Rest } = setmetatable({}, { __mode = "k" }) :: any

-- Returns how many wheels touched the ground.
function VehiclePhysics.step(car: Model, chassis: BasePart, tuning: Tuning, input: Input, dt: number): number
	dt = math.min(dt, 1 / 20)
	local cf = chassis.CFrame
	local up = cf.UpVector
	local size = tuning.Size
	local mass = chassis.AssemblyMass
	local gravity = workspace.Gravity

	-- spring sized so the car rests with the chassis RideHeight above the ground
	local restLength = tuning.RideHeight + tuning.SpringTravel
	local stiffness = mass * gravity / (4 * tuning.SpringTravel)
	local damping = 2 * 0.55 * math.sqrt(stiffness * mass / 4)
	local params = raycastParams(car)
	local rest = resting[car]
	local still = false
	if input.parked then
		local now = os.clock()
		still = rest ~= nil and now < rest.till and (rest.at.Position - cf.Position).Magnitude < REST_MOVE
			and rest.at.UpVector:Dot(up) > 0.9999 and rest.at.LookVector:Dot(cf.LookVector) > 0.9999
		if not still then
			rest = { at = cf, till = now + REST_SECONDS, hits = {} }
			resting[car] = rest
		end
	elseif rest then
		resting[car] = nil
		rest = nil
	end

	local wheel = 0
	local grounded = 0
	local offroad = 0
	local isBike = tuning.Class == "bike"
	local cornerX = size.X / 2 - (if isBike then 0.7 else 0.8)
	local cornerZ = size.Z / 2 - ((tuning :: any).WheelInset or 2.6)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local corner = cf:PointToWorldSpace(Vector3.new(sx * cornerX, -size.Y / 2 + 0.3, sz * cornerZ))
			wheel += 1
			local result = if still then rest.hits[wheel] or nil else workspace:Raycast(corner, -up * (restLength + 0.3), params)
			if rest and not still then
				rest.hits[wheel] = result or false
			end
			if result then
				local distance = (corner - result.Position):Dot(up) - 0.3
				local compression = restLength - distance
				if compression > 0 then
					local pointVelocity = chassis:GetVelocityAtPosition(corner)
					local force = stiffness * compression - damping * pointVelocity:Dot(up)
					if force > 0 then
						chassis:ApplyImpulseAtPosition(up * force * dt, corner)
					end
				end
				grounded += 1
				if result.Instance:GetAttribute("Launch") then
					floatUntil[car] = os.clock() + RAMP.Seconds
					onRamp[car] = true
				end
				if VehiclePhysics.isOffroad(VehiclePhysics.surfaceOf(result)) then
					offroad += 1
				end
			end
		end
	end

	local velocity = chassis.AssemblyLinearVelocity
	local angular = chassis.AssemblyAngularVelocity
	local yawRate = angular:Dot(up)

	if grounded >= 2 then
		local forward = cf.LookVector
		local right = cf.RightVector
		local forwardSpeed = velocity:Dot(forward)
		local throttle = math.clamp(input.throttle, -1, 1)

		-- off the road: lower top speed and weaker acceleration, by the share of wheels off it
		local rough = offroad / grounded
		local speedFactor = tuning.OffroadSpeedFactor or OFFROAD.SpeedFactor
		local accelFactor = tuning.OffroadAccelFactor or OFFROAD.AccelFactor
		local maxSpeed = tuning.MaxSpeed * (1 - rough * (1 - speedFactor))
		local reverseSpeed = tuning.ReverseSpeed * (1 - rough * (1 - speedFactor))
		local acceleration = tuning.Acceleration * (1 - rough * (1 - accelFactor))

		-- slow toward 0 at `rate` without overshooting, so braking ends at exactly 0
		local function brakeToStop(rate: number): number
			return -math.sign(forwardSpeed) * math.min(math.abs(forwardSpeed) / dt, rate)
		end

		local holding = false
		local accel = 0
		local slide = slides[car] or 0
		if input.handbrake and not input.parked and not isBike and math.abs(input.steer) > 0.2 and velocity.Magnitude > SLIDE_SPEED then
			slide = 1
		else
			slide = math.max(0, slide - SLIDE_RECOVER * dt)
		end
		slides[car] = if slide > 0 then slide else nil
		if slide == 1 then
			accel = (if throttle > 0 and forwardSpeed < maxSpeed then acceleration * 0.7 * throttle else 0) - SLIDE_DRAG
		elseif input.parked or input.handbrake then
			accel = brakeToStop(tuning.Brake * 1.2 * roadBrake)
			holding = math.abs(forwardSpeed) < HOLD_SPEED
		elseif throttle > 0 then
			if forwardSpeed < -2 then
				accel = tuning.Brake * throttle
			elseif forwardSpeed < maxSpeed then
				-- engine falls off toward top speed
				accel = acceleration * throttle * (1 - 0.6 * math.max(forwardSpeed, 0) / maxSpeed)
			end
		elseif throttle < 0 then
			if forwardSpeed > 2 then
				accel = tuning.Brake * roadBrake * throttle
			elseif forwardSpeed > -reverseSpeed then
				accel = acceleration * 0.6 * throttle
			end
		else
			accel = brakeToStop(COAST_DECEL + COAST_DRAG * math.abs(forwardSpeed))
			holding = math.abs(forwardSpeed) < HOLD_SPEED
		end
		-- leaving the road at speed bogs the car down to the off-road limit
		if forwardSpeed > maxSpeed then
			accel = math.min(accel, -math.min(OFFROAD.Drag, (forwardSpeed - maxSpeed) / dt))
		elseif forwardSpeed < -reverseSpeed then
			accel = math.max(accel, math.min(OFFROAD.Drag, (-reverseSpeed - forwardSpeed) / dt))
		end
		chassis:ApplyImpulse(forward * accel * mass * dt)
		-- arcade hill assist: take most of the slope out of gravity along the car
		chassis:ApplyImpulse(forward * forward.Y * gravity * HILL_ASSIST * mass * dt)

		-- tires resist sliding sideways; a held car doesn't creep sideways either
		local sideways = velocity:Dot(right)
		local grip = if holding then 1 else math.min(1, tuning.Grip * roadGrip * (1 - slide * (1 - SLIDE_GRIP)) * dt)
		chassis:ApplyImpulse(-right * sideways * grip * mass)

		-- steering sets the yaw rate directly for a responsive arcade feel
		local turnFactor = math.clamp(math.abs(forwardSpeed) / 20, 0, 1)
		local highSpeedDamp = 1 - 0.4 * math.clamp(math.abs(forwardSpeed) / tuning.MaxSpeed, 0, 1)
		local direction = if forwardSpeed >= 0 then 1 else -1
		local desiredYaw = -math.clamp(input.steer, -1, 1) * tuning.TurnRate * (1 + slide * (SLIDE_TURN - 1)) * turnFactor * highSpeedDamp * direction
		local newYaw = yawRate + (desiredYaw - yawRate) * math.min(1, 8 * dt)
		-- also calm roll and pitch so bumps don't flip the car
		local tilt = angular - up * yawRate
		chassis.AssemblyAngularVelocity = tilt * (1 - math.min(1, 3 * dt)) + up * newYaw
	elseif grounded == 0 and (floatUntil[car] or 0) > os.clock() then
		-- off a stunt ramp: it hangs in the air a while, and keeps its nose where it was
		local flat = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		if onRamp[car] then
			-- (the springs level it out at the lip: send it up the way the ramp was going)
			onRamp[car] = nil
			chassis.AssemblyLinearVelocity = Vector3.new(velocity.X, math.max(velocity.Y, flat * RAMP.Kick), velocity.Z)
		end
		chassis:ApplyImpulse(Vector3.yAxis * gravity * RAMP.Float * mass * dt)
		-- the nose follows the way it's flying, a little
		local climb = math.atan2(velocity.Y, math.max(flat, 10)) * 0.5
		local pitch = math.asin(math.clamp(cf.LookVector.Y, -1, 1))
		chassis.AssemblyAngularVelocity = angular * (1 - math.min(1, 6 * dt)) + cf.RightVector * math.clamp(climb - pitch, -0.6, 0.6) * math.min(1, 6 * dt) * 2.5
	end
	-- two wheels stay up on their own (the lean is only for show: CarEffectsController)
	if isBike then
		local look = chassis.CFrame.LookVector
		local level = Vector3.yAxis - look * look.Y
		if level.Magnitude > 0.2 then
			local roll = math.atan2(chassis.CFrame.UpVector:Cross(level.Unit):Dot(look), chassis.CFrame.UpVector:Dot(level.Unit))
			local spin = chassis.AssemblyAngularVelocity
			chassis.AssemblyAngularVelocity = spin - look * spin:Dot(look) + look * math.clamp(roll * 10, -8, 8)
		end
	end

	return grounded
end

-- The parts fitted to a car that change how it drives, off its attributes: Tires, Engine, Suspension
-- and Armor (part ids), and Brakes, Tune and Aero (true).
function VehiclePhysics.partsOn(car: Model): { any }
	local list = {}
	for _, slot in { "Tires", "Engine", "Suspension", "Armor" } do
		local id = car:GetAttribute(slot)
		local part = if typeof(id) == "string" then (PARTS :: any)[id] else nil
		if part then
			table.insert(list, part)
		end
	end
	if car:GetAttribute("Brakes") == true then
		table.insert(list, PARTS.brakes)
	end
	if car:GetAttribute("Tune") == true then
		table.insert(list, PARTS.tune)
	end
	if car:GetAttribute("Aero") == true then
		table.insert(list, PARTS.aero)
	end
	if car:GetAttribute("Tank") == true then
		table.insert(list, PARTS.tank)
	end
	return list
end

-- What a car's parts multiply something by (Fuel, CarHealth).
function VehiclePhysics.factor(car: Model, key: string): number
	local all = 1
	for _, part in VehiclePhysics.partsOn(car) do
		all *= part[key] or 1
	end
	return all
end

-- The tuning a car drives with once its garage parts are counted. The same table when it has none.
function VehiclePhysics.withParts(car: Model, tuning: Tuning): Tuning
	if tuning.Kind then
		return tuning
	end
	local parts = VehiclePhysics.partsOn(car)
	-- it's been over some spikes (GadgetService)
	local flat = car:GetAttribute("Flat") == true
	if #parts == 0 and not flat then
		return tuning
	end
	local fitted = table.clone(tuning)
	local offroad = 1
	for _, part in parts do
		fitted.MaxSpeed *= (part.MaxSpeed or 1) * (part.RoadSpeed or 1)
		fitted.Acceleration *= part.Acceleration or 1
		fitted.Brake *= part.Brake or 1
		fitted.TurnRate *= part.TurnRate or 1
		fitted.Grip *= part.Grip or 1
		fitted.RideHeight += part.Ride or 0
		fitted.OffroadSpeedFactor = part.OffroadSpeed or fitted.OffroadSpeedFactor
		fitted.OffroadAccelFactor = part.OffroadAccel or fitted.OffroadAccelFactor
		offroad *= part.OffroadScale or 1
	end
	if offroad ~= 1 then
		fitted.OffroadSpeedFactor = math.min(0.9, (fitted.OffroadSpeedFactor or OFFROAD.SpeedFactor) * offroad)
	end
	if flat then
		fitted.MaxSpeed *= SPIKES.SpeedFactor
		fitted.Grip *= SPIKES.GripFactor
	end
	return fitted
end

-- The tuning a car or van drives with under a heavy load (Config.Runs.Traits "heavy").
function VehiclePhysics.withLoad(tuning: Tuning, acceleration: number, brake: number): Tuning
	if tuning.Kind then
		return tuning
	end
	local loaded = table.clone(tuning)
	loaded.Acceleration *= acceleration
	loaded.Brake *= brake
	return loaded
end

-- Steps any vehicle by its kind: cars here, boats in BoatPhysics and planes in PlanePhysics
-- (v0.4).
function VehiclePhysics.stepAny(car: Model, chassis: BasePart, tuning: Tuning, input: Input, dt: number)
	if tuning.Kind == "boat" then
		BoatPhysics.step(car, chassis, tuning, input, dt)
	elseif tuning.Kind == "plane" then
		PlanePhysics.step(car, chassis, tuning, input, dt)
	else
		VehiclePhysics.step(car, chassis, tuning, input, dt)
	end
end

return VehiclePhysics
