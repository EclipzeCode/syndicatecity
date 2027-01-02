--!strict
-- Local-only car sounds for every car near the camera, all 3D from the car's chassis:
--   * engine: pitch rises with speed; pulling hard sounds louder and higher than coasting
--   * tires: a different loop on pavement, dirt, grass and sand, louder the faster the car goes
--   * a tire screech when braking hard or sliding sideways
--   * the police siren while a patrol car's Siren attribute is on
--   * crashes: running into something (shared/CrashSense) plays a short bang (one for another car,
--     one for anything else solid) and cartoon effects at the point of impact (CrashEffects)
-- The local player's own throttle comes from their seat; for other cars (AI cars are simulated
-- on the server) it's read from how the car is speeding up. Nothing here replicates.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local CrashEffects = require(script.Parent.CrashEffects)
local CrashSense = require(ReplicatedStorage.Shared.CrashSense)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)

local CarSoundController = {}

-- cars further than this from the camera are silent (sirens carry further)
local RANGE = 260
local SIREN_RANGE = 600
local SURFACE_INTERVAL = 0.2
-- a car well out of earshot is only looked at this often, to see whether it still is
local FAR_SECONDS = 0.25
-- which tire loop plays on each surface
local ROLL_SOUNDS: { [string]: string } = {
	asphalt = "RollPaved",
	concrete = "RollPaved",
	paved = "RollPaved",
	dirt = "RollDirt",
	grass = "RollGrass",
	sand = "RollSand",
}
-- slowing faster than this (studs/s²) above SCREECH_MIN_SPEED screeches; so does a slide
local SCREECH_DECEL = 45
local SCREECH_MIN_SPEED = 18
local SCREECH_SLIDE = 16
-- A change in horizontal velocity this big within CRASH_WINDOW seconds, whatever the frame rate (the
-- physics spreads a knock over a few frames), might be a crash: a hard turn or the brakes can be as
-- big, so CrashSense then looks for what was hit. Other cars' velocities come over the network in
-- steps, so theirs has to be bigger.
local CRASH_WINDOW = 0.09
local CRASH_DELTA_V = 70
local CRASH_DELTA_V_OTHERS = 87
-- the driver's own car also looks this far ahead, in seconds: long enough to make up for the time a
-- sound takes to reach the speakers, too short to steer clear of anything
local CRASH_AHEAD = 0.09
local CRASH_CLOSING = 95
-- a crash that turns out harder than its first frame gets louder for this long
local CRASH_SWELL = 0.15
local CRASH_COOLDOWN = 0.7

type CarSound = {
	car: Model,
	chassis: BasePart,
	maxSpeed: number,
	engine: Sound?,
	rolls: { [string]: Sound },
	screech: Sound?,
	siren: Sound?,
	surface: string,
	nextSurfaceCheck: number,
	lastVelocity: Vector3,
	lastVelocityAt: number,
	accel: number,
	load: number,
	screechLevel: number,
	lastCrash: number,
	-- recent velocity changes, { when, change }, and the crash they're still adding to
	changes: { { at: number, change: Vector3 } },
	bang: Sound?,
	bangLoudness: number,
	active: boolean,
	hiss: Sound?,
	brokenDown: boolean,
}

local cars: { [Model]: CarSound } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false

local player = game:GetService("Players").LocalPlayer

local function engineRunning(car: Model): boolean
	if car:GetAttribute("BrokenDown") == true then
		return false
	end
	-- out of fuel (player cars only carry the attribute)
	local fuel = car:GetAttribute("Fuel")
	if typeof(fuel) == "number" and fuel <= 0 then
		return false
	end
	if car:GetAttribute("Traffic") == true or car:GetAttribute("VehicleType") == "Police" then
		return true
	end
	local seat = car:FindFirstChild("DriverSeat")
	return seat ~= nil and seat:IsA("VehicleSeat") and seat.Occupant ~= nil
end

-- The local player's throttle when they're driving this car, else nil.
local function ownThrottle(car: Model): number?
	local seat = car:FindFirstChild("DriverSeat")
	if not seat or not seat:IsA("VehicleSeat") then
		return nil
	end
	local occupant = seat.Occupant
	if occupant and occupant.Parent == player.Character then
		return seat.ThrottleFloat
	end
	return nil
end

local function stopAll(fx: CarSound)
	for _, sound in { fx.engine, fx.screech, fx.siren, fx.hiss } do
		if sound and sound.Playing then
			sound:Stop()
		end
	end
	for _, sound in fx.rolls do
		if sound.Playing then
			sound:Stop()
		end
	end
end

-- Keeps a looped sound playing at `volume`, or stopped when it's (nearly) silent.
local function hold(sound: Sound, volume: number)
	sound.Volume = volume
	if volume > 0.01 then
		if not sound.Playing then
			sound:Play()
		end
	elseif sound.Playing then
		sound:Stop()
	end
end

---------------------------------------------------------------------------------------------------
-- Crashes
---------------------------------------------------------------------------------------------------

local NATURE_NAMES = { "Tree", "Rock", "Bush", "Trunk", "Canopy", "Leaves", "Stump", "Log" }

local function isNature(instance: Instance): boolean
	local node: Instance? = instance
	while node and node ~= workspace do
		for _, prefix in NATURE_NAMES do
			if string.sub(node.Name, 1, #prefix) == prefix then
				return true
			end
		end
		node = node.Parent
	end
	return false
end

-- The ground, roads and the edge of the map: running into those isn't a crash.
local function isGround(instance: BasePart): boolean
	if instance:IsA("Terrain") or instance:GetAttribute("Surface") ~= nil then
		return true
	end
	local map = workspace:FindFirstChild("Map")
	if map then
		for _, name in { "Ground", "Roads", "Beach", "GpsAreas" } do
			local folder = map:FindFirstChild(name)
			if folder and instance:IsDescendantOf(folder) then
				return true
			end
		end
	end
	return false
end

local function vehicleOf(instance: Instance): Model?
	local node = instance.Parent
	while node and node ~= workspace do
		if node:IsA("Model") and CollectionService:HasTag(node, "Vehicle") then
			return node
		end
		node = node.Parent
	end
	return nil
end

local hitParams = RaycastParams.new()
hitParams.FilterType = Enum.RaycastFilterType.Exclude
hitParams.RespectCanCollide = true
hitParams.IgnoreWater = true

local function paramsFor(fx: CarSound): RaycastParams
	local ignored: { Instance } = { fx.car }
	if player.Character then
		table.insert(ignored, player.Character)
	end
	hitParams.FilterDescendantsInstances = ignored
	return hitParams
end

-- What something struck counts as: "car" (and which car), "nature", "building", or nil for what isn't
-- a crash (a person, the ground).
local function kindOf(part: BasePart): (string?, Model?)
	local other = vehicleOf(part)
	if other then
		return "car", other
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if isGround(part) or (model and model:FindFirstChildOfClass("Humanoid")) then
		return nil, nil
	end
	return if isNature(part) then "nature" else "building", nil
end

-- trees and rocks thud like walls do
local CRASH_SOUNDS = { car = "CrashCar", nature = "CrashBuilding", building = "CrashBuilding" }
-- effects only for crashes this close to the camera
local EFFECTS_RANGE = 250

local function loudnessOf(change: number): number
	return math.clamp(change / 75, 0.5, 1.3)
end

local function crash(fx: CarSound, change: number, now: number, kind: string, other: Model?, where: Vector3)
	fx.lastCrash = now
	fx.bang = nil
	if other then
		-- one bang per collision, not one from each car
		local otherFx = cars[other]
		if otherFx then
			if now - otherFx.lastCrash < CRASH_COOLDOWN then
				return
			end
			otherFx.lastCrash = now
		end
	end
	local loudness = loudnessOf(change)
	-- (where they touched, at body height)
	local at = Vector3.new(where.X, fx.chassis.Position.Y + 1, where.Z)
	fx.bang = Sounds.hit(CRASH_SOUNDS[kind], at, loudness, 0.92 + math.random() * 0.16)
	fx.bangLoudness = loudness
	if kind == "car" and loudness > 0.8 then
		-- a heavy crunch under the clang of a hard one
		Sounds.hit("CrashBuilding", at, loudness * 0.45, 0.8 + math.random() * 0.1)
	end
	local camera = workspace.CurrentCamera
	if camera and (camera.CFrame.Position - fx.chassis.Position).Magnitude < EFFECTS_RANGE then
		CrashEffects.play(at, kind, loudness)
	end
end

-- `change`: the horizontal velocity change since the last frame, to `velocity`.
local function checkCrash(fx: CarSound, velocity: Vector3, change: Vector3, now: number, own: boolean)
	local changes = fx.changes
	table.insert(changes, { at = now, change = change })
	while changes[1].at < now - CRASH_WINDOW do
		table.remove(changes, 1)
	end
	local sum = Vector3.zero
	for _, c in changes do
		sum += c.change
	end
	local total = sum.Magnitude
	if now - fx.lastCrash < CRASH_COOLDOWN then
		local bang = fx.bang
		if bang and now - fx.lastCrash < CRASH_SWELL and loudnessOf(total) > fx.bangLoudness then
			fx.bangLoudness = loudnessOf(total)
			bang.Volume = Sounds.Defs[bang.Name].volume * fx.bangLoudness
		end
		return
	end
	if total < (if own then CRASH_DELTA_V else CRASH_DELTA_V_OTHERS) then
		return
	end
	local hit = CrashSense.struck(fx.chassis, velocity * Vector3.new(1, 0, 1) - sum, sum, paramsFor(fx))
	if hit then
		local kind, other = kindOf(hit.Instance :: BasePart)
		if kind then
			crash(fx, total, now, kind, other, hit.Position)
		end
	end
end

-- The driver's own car, about to hit something hard: crashes a frame or two early.
local function checkAhead(fx: CarSound, velocity: Vector3, now: number)
	if (velocity * Vector3.new(1, 0, 1)).Magnitude < CRASH_CLOSING or now - fx.lastCrash < CRASH_COOLDOWN then
		return
	end
	local hit, closing = CrashSense.ahead(fx.chassis, velocity, CRASH_AHEAD, paramsFor(fx))
	if hit and closing >= CRASH_CLOSING then
		local kind, other = kindOf(hit.Instance :: BasePart)
		if kind then
			crash(fx, closing, now, kind, other, hit.Position)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Per car
---------------------------------------------------------------------------------------------------

-- With streaming on, a car's parts come and go as it moves in and out of range (and come back
-- as new instances), so every tagged car is kept here and its sounds are rebuilt on whichever
-- chassis it has now.
local known: { [Model]: boolean } = {}

local function newCarSound(car: Model, chassis: BasePart): CarSound
	local tuning = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
	return {
		car = car,
		chassis = chassis,
		maxSpeed = if tuning then tuning.MaxSpeed else 100,
		engine = nil,
		rolls = {},
		screech = nil,
		siren = nil,
		surface = "paved",
		nextSurfaceCheck = 0,
		lastVelocity = chassis.AssemblyLinearVelocity,
		lastVelocityAt = os.clock(),
		accel = 0,
		load = 0,
		screechLevel = 0,
		lastCrash = 0,
		changes = {},
		bang = nil,
		bangLoudness = 0,
		active = false,
		hiss = nil,
		-- a car already broken down when it comes into range doesn't replay the engine dying
		brokenDown = car:GetAttribute("BrokenDown") == true,
	}
end

-- A car that's broken down (a police car shot out of action): the engine dies once, then steam
-- hisses from under the hood until it's running again.
local function updateBreakdown(fx: CarSound)
	local broken = fx.car:GetAttribute("BrokenDown") == true
	if broken and not fx.brokenDown then
		Sounds.play("EngineDie", fx.chassis, nil, 0.95 + math.random() * 0.1)
	end
	fx.brokenDown = broken
	if broken and not fx.hiss then
		fx.hiss = Sounds.make("SteamHiss", fx.chassis)
	end
	local hiss = fx.hiss
	if hiss then
		if broken and not hiss.Playing then
			hiss:Play()
		elseif not broken and hiss.Playing then
			hiss:Stop()
		end
	end
end

local function track(car: Instance)
	if car:IsA("Model") then
		known[car] = true
	end
end

local function drop(car: Model)
	local fx = cars[car]
	if fx then
		stopAll(fx)
		cars[car] = nil
	end
end

local function untrack(car: Instance)
	known[car :: Model] = nil
	drop(car :: Model)
end

local function updateSiren(fx: CarSound, distance: number)
	local on = fx.car:GetAttribute("Siren") == true and distance < SIREN_RANGE
	if on and not fx.siren then
		fx.siren = Sounds.make("Siren", fx.chassis)
	end
	local siren = fx.siren
	if siren then
		if on and not siren.Playing then
			siren:Play()
		elseif not on and siren.Playing then
			siren:Stop()
		end
	end
end

local function updateCar(fx: CarSound, dt: number, now: number, eye: Vector3)
	local chassis = fx.chassis
	local distance = (chassis.Position - eye).Magnitude
	updateSiren(fx, distance)

	local velocity = chassis.AssemblyLinearVelocity
	local cf = chassis.CFrame
	local forwardSpeed = velocity:Dot(cf.LookVector)
	local speed = math.abs(forwardSpeed)

	-- acceleration along the car, smoothed (velocity replicates in steps for server cars)
	local elapsed = now - fx.lastVelocityAt
	local flatChange = velocity - fx.lastVelocity
	flatChange = Vector3.new(flatChange.X, 0, flatChange.Z)
	local fresh = elapsed > 0 and elapsed < 0.2
	if fresh then
		local along = (velocity - fx.lastVelocity):Dot(cf.LookVector) / elapsed
		-- speeding up in reverse is acceleration too
		if forwardSpeed < 0 then
			along = -along
		end
		fx.accel += (along - fx.accel) * math.min(1, dt * 6)
		local own = ownThrottle(fx.car) ~= nil
		checkCrash(fx, velocity, flatChange, now, own)
		if own then
			checkAhead(fx, velocity, now)
		end
	end
	fx.lastVelocity = velocity
	fx.lastVelocityAt = now

	if distance > RANGE then
		if fx.active then
			fx.active = false
			stopAll(fx)
		end
		return
	end
	fx.active = true
	updateBreakdown(fx)

	-- engine
	if engineRunning(fx.car) then
		local engine = fx.engine or Sounds.make("Engine", chassis)
		fx.engine = engine
		local throttle = ownThrottle(fx.car)
		local targetLoad = if throttle then math.max(throttle, -throttle * 0.6) else math.clamp(fx.accel / 18, 0, 1)
		fx.load += (targetLoad - fx.load) * math.min(1, dt * 5)
		local speedFrac = math.clamp(speed / fx.maxSpeed, 0, 1.2)
		engine.PlaybackSpeed = 0.75 + speedFrac * 0.75 + fx.load * 0.18 + (if ((fx.car:GetAttribute("BoostUntil") :: number?) or 0) > workspace:GetServerTimeNow() then 0.22 else 0)
		hold(engine, Sounds.Defs.Engine.volume * (0.55 + fx.load * 0.45 + speedFrac * 0.15))
	elseif fx.engine and fx.engine.Playing then
		fx.engine:Stop()
	end

	-- tires on the ground
	if now >= fx.nextSurfaceCheck then
		fx.nextSurfaceCheck = now + SURFACE_INTERVAL
		rayParams.FilterDescendantsInstances = { fx.car }
		local result = workspace:Raycast(cf.Position, -cf.UpVector * 8, rayParams)
		fx.surface = if result then VehiclePhysics.surfaceOf(result) else "air"
	end
	local rollName = ROLL_SOUNDS[fx.surface]
	local rollVolume = math.clamp((speed - 3) / 50, 0, 1)
	for name, sound in fx.rolls do
		if name ~= rollName then
			hold(sound, 0)
		end
	end
	if rollName and rollVolume > 0.01 then
		local roll = fx.rolls[rollName] or Sounds.make(rollName, chassis)
		fx.rolls[rollName] = roll
		roll.PlaybackSpeed = 0.8 + math.clamp(speed / fx.maxSpeed, 0, 1) * 0.5
		hold(roll, Sounds.Defs[rollName].volume * rollVolume)
	elseif rollName and fx.rolls[rollName] then
		hold(fx.rolls[rollName], 0)
	end

	-- screech: hard braking or a sideways slide, on the ground
	local slide = math.abs(velocity:Dot(cf.RightVector))
	local target = 0
	if fx.surface ~= "air" and fx.surface ~= "water" then
		if speed > SCREECH_MIN_SPEED and -fx.accel > SCREECH_DECEL then
			target = math.clamp((-fx.accel - SCREECH_DECEL) / 50 + 0.4, 0, 1)
		end
		if slide > SCREECH_SLIDE then
			target = math.max(target, math.clamp((slide - SCREECH_SLIDE) / 20 + 0.3, 0, 1))
		end
		-- softer on loose ground
		if VehiclePhysics.isOffroad(fx.surface) or fx.surface == "dirt" then
			target *= 0.35
		end
	end
	-- quick to start, a moment to fade
	local rate = if target > fx.screechLevel then 12 else 4
	fx.screechLevel += (target - fx.screechLevel) * math.min(1, dt * rate)
	if fx.screechLevel > 0.02 and not fx.screech then
		fx.screech = Sounds.make("Screech", chassis)
	end
	local screech = fx.screech
	if screech then
		screech.PlaybackSpeed = 0.9 + fx.screechLevel * 0.2
		hold(screech, Sounds.Defs.Screech.volume * fx.screechLevel)
	end
end

local farUntil: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function update(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	for car in known do
		if not car.Parent then
			untrack(car)
			continue
		end
		local chassis = car.PrimaryPart
		local fx = cars[car]
		if fx and fx.chassis ~= chassis then
			drop(car)
			fx = nil
		end
		if not chassis or (farUntil[car] or 0) > now then
			continue
		end
		if not fx then
			fx = newCarSound(car, chassis)
			cars[car] = fx
		end
		updateCar(fx :: CarSound, dt, now, eye)
		if (chassis.Position - eye).Magnitude > RANGE * 1.5 then
			farUntil[car] = now + FAR_SECONDS
		end
	end
end

function CarSoundController.init()
	CollectionService:GetInstanceAddedSignal("Vehicle"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("Vehicle"):Connect(untrack)
	for _, car in CollectionService:GetTagged("Vehicle") do
		track(car)
	end
	RunService.Heartbeat:Connect(update)
	-- so the first crash sounds the moment it happens, not after a download
	task.spawn(Sounds.preload)
end

-- Studio test hook: what each nearby car is playing.
function CarSoundController.debugSnapshot(): { [Model]: { [string]: any } }
	local snapshot = {}
	for car, fx in cars do
		local playing = {}
		for _, sound in { fx.engine, fx.screech, fx.siren } do
			if sound and sound.Playing then
				playing[sound.Name] = { volume = sound.Volume, pitch = sound.PlaybackSpeed }
			end
		end
		for name, sound in fx.rolls do
			if sound.Playing then
				playing[name] = { volume = sound.Volume, pitch = sound.PlaybackSpeed }
			end
		end
		snapshot[car] = { surface = fx.surface, accel = fx.accel, load = fx.load, playing = playing }
	end
	return snapshot
end

return CarSoundController
