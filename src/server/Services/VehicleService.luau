--!strict
-- Player cars: spawning from CarSpawn pads, seating, network ownership, cargo visuals, resets.
-- Also simulates every car nobody is driving (parked cars and AI-driven police cars).
--
-- Evidence (v0.3): every player car carries a CarKey attribute (its model and paint, see
-- Police/Evidence.carKey) that evidence about it points at. Knocks add up on the car (Damage),
-- and a car that was used on a job or in a chase lately, or is damaged, is evidence once its
-- owner walks away from it, replaces it or leaves the game (Config.Evidence).
--
-- Fuel: player cars burn fuel as they cover ground (the Fuel attribute, 0-100; clients won't
-- drive an empty car) and fill up at the pumps (Config.Vehicles.Fuel). What's left is saved per
-- car type, so swapping cars at the motel doesn't give a free tank.
--
-- Boost: a car with the boost mod (Boost attribute; fitted at Pinehaven's back-lot garage) can
-- fire it from the driver's seat ("Boost" remote): a few seconds faster, for a chunk of fuel
-- (Config.Dealership.Boost). The server sets BoostUntil (server time); the driver's client
-- drives faster until then.
--
-- v0.4 boats and planes: boats float (shared/BoatPhysics) and never flood; planes fly
-- (shared/PlanePhysics), and one that loses Config CrashSpeedLoss of its speed in half a second
-- has hit something: it's wrecked like a sunk car (everyone's put out, the cargo's lost).
--
-- v0.6 two slots: a player has at most one car (Sedan, Van) and one craft (Boat, Plane) out at
-- once. A car from a pad replaces their car only; a craft replaces their craft only. Boats and
-- planes are bought (DealershipService) and taken out at their office (parts tagged
-- CraftDealer, "TakeOutCraft"), onto the pad with the office's Lot. A wrecked craft is marked
-- in the save until it's repaired at an office. A craft nobody's sitting in is put away after
-- Config.Vehicles.Craft.IdleSeconds (its owner is warned first).

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local FuelZones = require(ReplicatedStorage.Shared.FuelZones)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)
local CarFactory = require(script.Parent.Parent.Vehicles.CarFactory)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local DealershipService = require(script.Parent.DealershipService)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local VehicleService = {}

local VEHICLE_TAG = "Vehicle"
local WATER = Config.Vehicles.Water
local EVIDENCE = Config.Evidence
local FUEL = Config.Vehicles.Fuel
local BOOST = Config.Dealership.Boost

local carsFolder: Folder
-- each player's car (Sedan, Van) and craft (Boat, Plane)
local playerCars: { [Player]: Model } = {}
local playerCraft: { [Player]: Model } = {}
-- crafts: since when nobody's been sitting in one, and whether its owner was warned
local idleSince: { [Model]: number } = {}
local idleWarned: { [Model]: boolean } = {}
-- which of a player's vehicles the cargo crate went into
local cargoVehicle: { [Player]: Model } = {}
-- vehicles of someone who's been arrested, with the partner who's finishing the job in them (lend)
local borrowed: { [Player]: Model } = {}
local CRAFT = Config.Vehicles.Craft
local lastSpawn: { [Player]: number } = {}
local aiInputs: { [Model]: VehiclePhysics.Input } = {}
local upsideDownSince: { [Model]: number } = {}
-- flooded cars on their way down: when each went under, how it's still drifting and where it stops
type Sinking = { since: number, drift: Vector3, floorY: number }
local sinking: { [Model]: Sinking } = {}
local sankListeners: { (owner: Player) -> () } = {}
local knockListeners: { (owner: Player, car: Model, change: number, before: Vector3) -> () } = {}
-- player cars: their speed last frame (for knocks) and since when their owner has been far away
local lastSpeed: { [Model]: number } = {}
local lastVelocity: { [Model]: Vector3 } = {}
local awaySince: { [Model]: number } = {}
-- player cars: exact fuel left (the attribute is rounded) and where the chassis was last frame
local fuelLeft: { [Model]: number } = {}
local lastSpot: { [Model]: Vector3 } = {}
-- planes: their speed a moment ago and when, for spotting crashes
local planeSpeed: { [Model]: { at: number, speed: number } } = {}

local notice = Remotes.event("Notice")

local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.FilterDescendantsInstances = { workspace.Terrain }
waterParams.IgnoreWater = false
local bedParams = RaycastParams.new()
bedParams.FilterType = Enum.RaycastFilterType.Include
bedParams.FilterDescendantsInstances = { workspace.Terrain }
bedParams.IgnoreWater = true

local function setupCollisionGroups()
	for _, group in { "Vehicles", "Characters", "WheelRay" } do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end
	-- suspension rays pass through people instead of lifting the car onto them
	PhysicsService:CollisionGroupSetCollidable("WheelRay", "Characters", false)
end

local function setCharacterGroup(character: Model)
	local function apply(part: Instance)
		if part:IsA("BasePart") then
			part.CollisionGroup = "Characters"
		end
	end
	for _, d in character:GetDescendants() do
		apply(d)
	end
	character.DescendantAdded:Connect(apply)
end

function VehicleService.getDriver(car: Model): Player?
	local seat = car:FindFirstChild("DriverSeat") :: VehicleSeat?
	local humanoid = seat and seat.Occupant
	return if humanoid then Players:GetPlayerFromCharacter(humanoid.Parent) else nil
end

-- Whether a vehicle type is a craft (boat or plane) rather than a car.
local function isCraftType(vehicleType: unknown): boolean
	local tuning = if typeof(vehicleType) == "string" then Config.Vehicles.Types[vehicleType] else nil
	return tuning ~= nil and (tuning.Kind == "boat" or tuning.Kind == "plane")
end

-- The slot a vehicle type goes in.
local function slotFor(vehicleType: unknown): { [Player]: Model }
	return if isCraftType(vehicleType) then playerCraft else playerCars
end

-- The player's car (Sedan or Van), if they have one out.
function VehicleService.getPlayerCar(player: Player): Model?
	return playerCars[player]
end

-- The player's craft (Boat or Plane), if they have one out.
function VehicleService.getPlayerCraft(player: Player): Model?
	return playerCraft[player]
end

-- Every vehicle the player has out (their car and their craft).
function VehicleService.getPlayerVehicles(player: Player): { Model }
	local list = {}
	if playerCars[player] then
		table.insert(list, playerCars[player])
	end
	if playerCraft[player] then
		table.insert(list, playerCraft[player])
	end
	if borrowed[player] then
		table.insert(list, borrowed[player])
	end
	return list
end

-- Whether `units` of cargo will go in the vehicle (a motorcycle only takes so much).
function VehicleService.fits(car: Model, units: number, heavy: boolean?): boolean
	local tuning: any = Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
	return not tuning or not tuning.MaxUnits or (units <= tuning.MaxUnits and not heavy)
end

-- The player's own vehicle nearest `position` within `reach` studs (of `vehicleType`, if given).
function VehicleService.nearestOwnVehicle(player: Player, position: Vector3, reach: number, vehicleType: string?): Model?
	local best: Model? = nil
	local bestDistance = reach
	for _, car in VehicleService.getPlayerVehicles(player) do
		local chassis = car.PrimaryPart
		if chassis and (vehicleType == nil or car:GetAttribute("VehicleType") == vehicleType) then
			local distance = (chassis.Position - position).Magnitude
			if distance <= bestDistance then
				best, bestDistance = car, distance
			end
		end
	end
	return best
end

-- The car a player is currently sitting in, if any.
function VehicleService.getOccupiedCar(player: Player): Model?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat then
		local model = seat:FindFirstAncestorOfClass("Model")
		if model and CollectionService:HasTag(model, VEHICLE_TAG) then
			return model
		end
	end
	return nil
end

-- AI-driven cars (police) set their inputs here; the server simulates them.
function VehicleService.setAIInput(car: Model, input: VehiclePhysics.Input?)
	aiInputs[car] = input
end

-- `bay`: a parking bay to set the car down in, on its wheels, instead of placing it at `cframe`;
-- clients fade it in (CarEffectsController).
function VehicleService.spawn(vehicleType: string, color: Color3, cframe: CFrame, bay: BasePart?): Model
	local car = CarFactory.build(vehicleType, color, cframe)
	if bay then
		local box, size = car:GetBoundingBox()
		local bayTop = bay.Position.Y + bay.Size.Y / 2
		car:PivotTo(car:GetPivot() - Vector3.new(0, (box.Position.Y - size.Y / 2) - (bayTop + 0.15), 0))
		car:SetAttribute("SpawnedAt", workspace:GetServerTimeNow())
	end
	CollectionService:AddTag(car, VEHICLE_TAG)
	car.Parent = carsFolder
	-- lock to the server; automatic ownership would hand parked/AI cars to nearby clients
	;(car.PrimaryPart :: BasePart):SetNetworkOwner(nil)
	return car
end

-- Marks a car as used on a job or in a chase just now: left behind in the next while, it's
-- evidence. `job` is the contract it was used on, if any.
function VehicleService.markUsed(car: Model, job: string?)
	car:SetAttribute("UsedAt", os.time())
	if job then
		car:SetAttribute("UsedJob", job)
	end
end

-- Whether leaving this car behind now would give the police something: it's damaged, or it was
-- used on a job or in a chase lately.
function VehicleService.isSuspect(car: Model): boolean
	local usedAt = car:GetAttribute("UsedAt")
	local used = typeof(usedAt) == "number" and os.time() - usedAt <= EVIDENCE.UsedWindow
	return used or car:GetAttribute("Damaged") == true
end

-- The owner has left their car behind: if it's suspect, the police find it (once per car).
local function abandon(player: Player, car: Model)
	if car:GetAttribute("Loaner") or car:GetAttribute("Abandoned") == true or car:GetAttribute("Sinking") == true or not VehicleService.isSuspect(car) then
		return
	end
	car:SetAttribute("Abandoned", true)
	local S = EVIDENCE.Strength
	local strength = S.AbandonedCar + (if car:GetAttribute("Damaged") == true then S.DamagedCar else 0)
	local sighting = EvidenceService.sight(player, car, false)
	local job = car:GetAttribute("UsedJob")
	sighting.job = if typeof(job) == "string" then job else nil
	EvidenceService.record(player, "car", strength, sighting)
end

-- Removes a player's car or craft (`slot`, playerCars or playerCraft). `left`: they're walking
-- away from it (a new one, leaving the game), so it may be evidence; not when it's impounded or
-- replaced in a test.
local function despawnSlot(slot: { [Player]: Model }, player: Player, left: boolean?)
	local car = slot[player]
	slot[player] = nil
	if car then
		if left then
			abandon(player, car)
		end
		car:Destroy()
	end
end

-- Removes both of a player's vehicles.
local function despawnPlayerCar(player: Player, left: boolean?)
	despawnSlot(playerCars, player, left)
	despawnSlot(playerCraft, player, left)
end

-- The fuel a fresh car of this type starts with: what the player's last one had, if they've had
-- one (at least FUEL.MinStart), or a full tank.
local function startingFuel(player: Player, vehicleType: string): number
	local data = PlayerDataService.get(player)
	local saved = data and data.fuel[vehicleType]
	return if saved then math.max(saved, FUEL.MinStart) else 100
end

local function setFuel(car: Model, fuel: number)
	local owner = Players:GetPlayerByUserId((car:GetAttribute("OwnerUserId") :: number?) or 0)
	local before = fuelLeft[car] or 100
	fuel = math.clamp(fuel, 0, 100)
	fuelLeft[car] = fuel
	-- the attribute only changes a whole percent at a time
	local shown = math.ceil(fuel)
	if car:GetAttribute("Fuel") ~= shown then
		car:SetAttribute("Fuel", shown)
	end
	-- (a plane that isn't theirs says nothing about their own)
	if owner and not car:GetAttribute("Loaner") then
		local data = PlayerDataService.get(owner)
		local vehicleType = car:GetAttribute("VehicleType")
		if data and typeof(vehicleType) == "string" then
			data.fuel[vehicleType] = math.floor(fuel * 10) / 10
		end
		if before > FUEL.LowAt and fuel <= FUEL.LowAt then
			notice:FireClient(owner, "fuelLow", if fuel <= 0 then "You're out of fuel." elseif isCraftType(car:GetAttribute("VehicleType") :: string) then "Fill up where you took it out." else "Fill up at a gas station soon.")
		end
	end
end

function VehicleService.getFuel(car: Model): number
	return fuelLeft[car] or ((car:GetAttribute("Fuel") :: number?) or 100)
end

local function carKeyFor(player: Player, vehicleType: string, paint: number?): string
	return Evidence.carKey(vehicleType, paint or DealershipService.paintOf(player, vehicleType))
end

-- Shows the crate in whichever of the player's vehicles it went into (JobService sets
-- CargoInBoot once the crate has actually been put in): the one nearest the player then.
local function updateCargoVisual(player: Player)
	local loaded = player:GetAttribute("CargoInBoot") == true
	local into = cargoVehicle[player]
	if loaded and not (into and into.Parent) then
		local character = player.Character
		local at = if character then character:GetPivot().Position else nil
		into = if at then VehicleService.nearestOwnVehicle(player, at, math.huge) else nil
		cargoVehicle[player] = into
	elseif not loaded then
		cargoVehicle[player] = nil
		into = nil
	end
	for _, car in VehicleService.getPlayerVehicles(player) do
		local crate = car:FindFirstChild("CargoCrate") :: BasePart?
		if crate then
			crate.Transparency = if car == into then 0 else 1
		end
	end
end

-- The vehicle the player's cargo went into, if it's in one.
function VehicleService.cargoCar(player: Player): Model?
	local car = cargoVehicle[player]
	return if car and car.Parent then car else nil
end

-- Puts what the garage has fitted to the player's cars of this type on a car of theirs: the
-- boost, the tires ("offroad" or "sports") and the brakes, as attributes the physics reads
-- (VehiclePhysics.withParts).
-- (and whatever onFitted's listener adds: LooksService's looks)
local fitted: ((Player, Model, string) -> ())? = nil
function VehicleService.onFitted(listener: (player: Player, car: Model, vehicleType: string) -> ())
	fitted = listener
end

local function fitParts(player: Player, car: Model, vehicleType: string)
	car:SetAttribute("Boost", if DealershipService.hasMod(player, vehicleType, "boost") then true else nil)
	for slot, ids in { Tires = { "offroad", "sports", "runflat" }, Engine = { "race", "torque" }, Suspension = { "low", "high" }, Armor = { "plates", "light" } } do
		local on: string? = nil
		for _, id in ids do
			on = if DealershipService.hasMod(player, vehicleType, id) then id else on
		end
		car:SetAttribute(slot, on)
	end
	car:SetAttribute("Brakes", if DealershipService.hasMod(player, vehicleType, "brakes") then true else nil)
	car:SetAttribute("Tank", if DealershipService.hasMod(player, vehicleType, "tank") then true else nil)
	-- v0.10 a supercar's engine tune and aero kit (whose wing shows)
	car:SetAttribute("Tune", if DealershipService.hasMod(player, vehicleType, "tune") then true else nil)
	local aero = DealershipService.hasMod(player, vehicleType, "aero")
	car:SetAttribute("Aero", if aero then true else nil)
	CarFactory.setAero(car, aero)
	-- (its springs hold it higher or lower: the wheels stay on the road)
	local suspension = car:GetAttribute("Suspension")
	local ride = if typeof(suspension) == "string" then (Config.Dealership.Parts :: any)[suspension].Ride else 0
	for _, motor in car:GetDescendants() do
		if motor:IsA("Motor6D") and motor.Name == "WheelMotor" then
			local base = motor:GetAttribute("Stock")
			if not base then
				base = motor.C0
				motor:SetAttribute("Stock", base)
			end
			motor.C0 = CFrame.new(0, -ride, 0) * (base :: CFrame)
		end
	end
	if fitted then
		fitted(player, car, vehicleType)
	end
end

local function sit(player: Player, seat: Seat | VehicleSeat)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and not seat.Occupant and not humanoid.SeatPart then
		seat:Sit(humanoid)
	end
end

local function setupPlayerCar(player: Player, car: Model)
	local chassis = car.PrimaryPart :: BasePart
	local driverSeat = car:FindFirstChild("DriverSeat") :: VehicleSeat
	car:SetAttribute("OwnerUserId", player.UserId)

	local drive = Instance.new("ProximityPrompt")
	drive.ActionText = "Drive"
	drive.ObjectText = `{player.DisplayName}'s {car.Name}`
	drive.KeyboardKeyCode = Enum.KeyCode.F
	-- a boat sits low beside the jetty
	drive.MaxActivationDistance = if car:GetAttribute("VehicleType") == "Boat" then 18 else 12
	drive.RequiresLineOfSight = false
	drive.Parent = chassis
	drive.Triggered:Connect(function(who)
		-- only the owner drives (or whoever it's been lent to); anyone can ride along
		if who == player or borrowed[who] == car then
			sit(who, driverSeat)
		else
			-- the front seat first, then the back (a van has two there)
			for _, name in { "PassengerSeat", "RearSeat" } do
				for _, seat in car:GetChildren() do
					if seat.Name == name and seat:IsA("Seat") and not seat.Occupant then
						sit(who, seat)
						return
					end
				end
			end
		end
	end)

	-- once someone's at the wheel the Drive prompt goes, so riding along gets its own, on the
	-- first passenger seat, for as long as there's a seat free
	local passengerSeats: { Seat } = {}
	for _, name in { "PassengerSeat", "RearSeat" } do
		for _, seat in car:GetChildren() do
			if seat.Name == name and seat:IsA("Seat") then
				table.insert(passengerSeats, seat)
			end
		end
	end
	local ride: ProximityPrompt? = nil
	local function updateRide()
		if not ride then
			return
		end
		local free = false
		for _, seat in passengerSeats do
			free = free or seat.Occupant == nil
		end
		ride.Enabled = VehicleService.getDriver(car) ~= nil and free
	end
	if #passengerSeats > 0 then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "RidePrompt"
		prompt.ActionText = "Ride along"
		prompt.ObjectText = `{player.DisplayName}'s {car.Name}`
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.MaxActivationDistance = drive.MaxActivationDistance
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Parent = passengerSeats[1]
		prompt.Triggered:Connect(function(who)
			for _, seat in passengerSeats do
				if not seat.Occupant then
					sit(who, seat)
					return
				end
			end
		end)
		ride = prompt
		for _, seat in passengerSeats do
			seat:GetPropertyChangedSignal("Occupant"):Connect(updateRide)
		end
	end

	driverSeat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local driver = VehicleService.getDriver(car)
		drive.Enabled = driver == nil
		updateRide()
		-- a flooded car is anchored, and stays the server's
		if chassis:IsDescendantOf(workspace) and not chassis.Anchored then
			-- the driver simulates their own car so steering feels instant
			if chassis:CanSetNetworkOwnership() then
				chassis:SetNetworkOwner(driver)
			else
				-- (whoever's in it is being held still a moment, just put down somewhere: Landing)
				task.delay(1.2, function()
					if driver and VehicleService.getDriver(car) == driver and chassis:CanSetNetworkOwnership() then
						chassis:SetNetworkOwner(driver)
					end
				end)
			end
		end
	end)
	updateCargoVisual(player)
end

-- Whether the player may take a `vehicleType` out: boats and planes by rank, owning one and it
-- not being wrecked (v0.6), cars by owning one. Returns why not if they may not.
function VehicleService.canTakeOut(player: Player, vehicleType: string): (boolean, string?)
	if DealershipService.isCraft(vehicleType) then
		return DealershipService.canTakeCraft(player, vehicleType)
	end
	-- cars that cost money have to be bought at the dealership first
	if not DealershipService.owns(player, vehicleType) then
		return false, `You don't own a {vehicleType}. Buy one at the dealership in your phone's Bank app.`
	end
	return true, nil
end

-- Where to get a `vehicleType` nearest `position` (its Lot name and position), if anywhere: for
-- boats and planes their office (v0.6), for cars the pad or the kiosk.
function VehicleService.nearestPad(vehicleType: string, position: Vector3): (string?, Vector3?)
	local best: BasePart? = nil
	local bestDistance = math.huge
	local tag = Config.Tags.CarSpawn
	if DealershipService.isCraft(vehicleType) then
		for _, office in CollectionService:GetTagged(Config.Tags.CraftDealer) do
			if office:GetAttribute("VehicleType") == vehicleType then
				tag = Config.Tags.CraftDealer
				break
			end
		end
	end
	for _, pad in CollectionService:GetTagged(tag) do
		if pad:IsA("BasePart") and pad:GetAttribute("VehicleType") == vehicleType then
			local distance = (pad.Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = pad, distance
			end
		end
	end
	-- (any car can be had at a parking lot's kiosk)
	if tag == Config.Tags.CarSpawn then
		for _, screen in CollectionService:GetTagged(Config.Tags.CarKiosk) do
			local distance = if screen:IsA("BasePart") then (screen.Position - position).Magnitude else math.huge
			if distance < bestDistance then
				best, bestDistance = screen, distance
			end
		end
	end
	if not best then
		return nil, nil
	end
	return (best:GetAttribute("Lot") :: string?) or vehicleType, best.Position
end

-- Where a fresh vehicle goes on its pad: a boat afloat on the water over it, anything else
-- above it (and then set down in the bay).
local function padSpot(pad: BasePart, vehicleType: string): (CFrame, BasePart?)
	local tuning = Config.Vehicles.Types[vehicleType]
	if tuning and tuning.Kind == "boat" then
		local y = WATER.SurfaceY - (tuning.Draft or 1) + tuning.Size.Y / 2
		return CFrame.new(pad.Position.X, y, pad.Position.Z) * pad.CFrame.Rotation, nil
	end
	return pad.CFrame * CFrame.new(0, 5, 0), pad
end

-- Takes a `vehicleType` out for the player onto `pad`, replacing the one in its slot (their car,
-- or their craft). Checks the cooldown and whether they may; returns why not if it didn't.
local function takeOut(player: Player, vehicleType: string, pad: BasePart): (boolean, string?)
	local now = os.clock()
	if lastSpawn[player] and now - lastSpawn[player] < Config.Vehicles.SpawnCooldown then
		return false, "Slow down"
	end
	local allowed, why = VehicleService.canTakeOut(player, vehicleType)
	if not allowed then
		return false, why or "You can't take that out"
	end
	local slot = slotFor(vehicleType)
	-- a boat or plane spot holds one at a time: don't drop a new one onto someone else's
	if isCraftType(vehicleType) then
		for _, other in CollectionService:GetTagged(VEHICLE_TAG) do
			local chassis = (other :: Model).PrimaryPart
			if other ~= slot[player] and chassis and (chassis.Position - pad.Position).Magnitude < 24 then
				local whose = if other:GetAttribute("OwnerUserId") == player.UserId then "Your" else "Someone's"
				return false, `{whose} {string.lower((other :: Model).Name)} is in the way. Move it off the spot first.`
			end
		end
	end
	lastSpawn[player] = now
	despawnSlot(slot, player, true)
	local color = DealershipService.colorFor(player, vehicleType)
	-- set down on its wheels in the bay rather than dropped in from above (boats: afloat)
	local cframe, bay = padSpot(pad, vehicleType)
	local car = VehicleService.spawn(vehicleType, color, cframe, bay)
	car.Name = vehicleType
	car:SetAttribute("CarKey", carKeyFor(player, vehicleType))
	fitParts(player, car, vehicleType)
	slot[player] = car
	setFuel(car, startingFuel(player, vehicleType))
	setupPlayerCar(player, car)
	return true, nil
end

-- Takes a car the player owns out at `cframe`, wherever that is (HandService: their driver brings it).
-- Not while somebody's in the one that's out.
function VehicleService.takeOutAt(player: Player, vehicleType: string, cframe: CFrame): (Model?, string?)
	local allowed, why = VehicleService.canTakeOut(player, vehicleType)
	if not allowed or isCraftType(vehicleType) then
		return nil, why or "You can't take that out"
	end
	local slot = slotFor(vehicleType)
	local old = slot[player]
	if old then
		for _, seat in old:GetChildren() do
			if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant then
				return nil, "There's somebody in your car"
			end
		end
	end
	despawnSlot(slot, player, true)
	local car = VehicleService.spawn(vehicleType, DealershipService.colorFor(player, vehicleType), cframe)
	car.Name = vehicleType
	car:SetAttribute("CarKey", carKeyFor(player, vehicleType))
	fitParts(player, car, vehicleType)
	slot[player] = car
	setFuel(car, startingFuel(player, vehicleType))
	setupPlayerCar(player, car)
	return car, nil
end

-- Puts `percent` of a tank in (HandService).
function VehicleService.topUp(car: Model, percent: number)
	setFuel(car, VehicleService.getFuel(car) + percent)
end

-- Takes the player's boat or plane out at the office they're standing at, onto that office's
-- pad (the CarSpawn with its Lot and VehicleType).
function VehicleService.takeOutCraft(player: Player, vehicleType: unknown): (boolean, string?)
	if typeof(vehicleType) ~= "string" or not isCraftType(vehicleType) then
		return false, "Bad request"
	end
	local office = DealershipService.craftOfficeAt(player)
	if not office or office:GetAttribute("VehicleType") ~= vehicleType then
		return false, `Take a {string.lower(vehicleType)} out at its office`
	end
	local lot = office:GetAttribute("Lot")
	for _, pad in CollectionService:GetTagged(Config.Tags.CarSpawn) do
		if pad:IsA("BasePart") and pad:GetAttribute("VehicleType") == vehicleType and pad:GetAttribute("Lot") == lot then
			return takeOut(player, vehicleType, pad)
		end
	end
	return false, "Nowhere to put it right now"
end

-- v0.10 The kiosk (Tools.CarKiosks) the player is standing at, if any.
local KIOSK_REACH = 14
function VehicleService.kioskAt(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local at = character:GetPivot().Position
	for _, screen in CollectionService:GetTagged(Config.Tags.CarKiosk) do
		if screen:IsA("BasePart") and (screen.Position - at).Magnitude <= KIOSK_REACH then
			return screen
		end
	end
	return nil
end

-- A kiosk put up while the game runs (a headquarters' garage: HqService): `out` is told when somebody
-- takes a car out at it.
local insideOut: ((Player, BasePart, Model) -> ())? = nil
function VehicleService.onInsideOut(out: (Player, BasePart, Model) -> ())
	insideOut = out
end

-- v0.10 Takes a car the player owns out at the parking lot's kiosk they're standing at, onto
-- one of its bays nobody else's vehicle is on (their own car there doesn't count: it's put away).
function VehicleService.takeOutAtKiosk(player: Player, vehicleType: unknown): (boolean, string?)
	if typeof(vehicleType) ~= "string" or isCraftType(vehicleType) or not Config.Vehicles.Types[vehicleType] then
		return false, "Bad request"
	end
	local screen = VehicleService.kioskAt(player)
	if not screen then
		return false, "Walk up to the parking lot's car kiosk"
	end
	local mine = slotFor(vehicleType)[player]
	for _, pad in screen:GetChildren() do
		if pad.Name ~= "Bay" or not pad:IsA("BasePart") then
			continue
		end
		local taken = false
		for _, other in CollectionService:GetTagged(VEHICLE_TAG) do
			local chassis = (other :: Model).PrimaryPart
			if other ~= mine and chassis and (chassis.Position - pad.Position).Magnitude < 10 then
				taken = true
				break
			end
		end
		if not taken then
			local ok, why = takeOut(player, vehicleType, pad)
			local car = slotFor(vehicleType)[player]
			if ok and car and insideOut and screen:GetAttribute("Inside") then
				task.spawn(insideOut, player, screen, car)
			end
			return ok, why
		end
	end
	return false, "Every bay is taken. Wait for one to clear."
end

local function onKiosk(screen: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Get a car"
	prompt.ObjectText = (screen:GetAttribute("Lot") :: string?) or "Parking"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = screen
end

function VehicleService.addKiosk(screen: BasePart)
	onKiosk(screen)
end

local function onSpawnPad(pad: BasePart)
	local vehicleType = (pad:GetAttribute("VehicleType") :: string?) or "Sedan"
	-- boats and planes are taken out at their office (VehicleService.takeOutCraft)
	if isCraftType(vehicleType) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = `Get {vehicleType}`
	prompt.ObjectText = (pad:GetAttribute("Lot") :: string?) or "Motel parking"
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	prompt.Triggered:Connect(function(player)
		local ok, why = takeOut(player, vehicleType, pad)
		if not ok and why ~= "Slow down" then
			notice:FireClient(player, "info", why or "You can't take that out")
		end
	end)
end

local lastBoost: { [Model]: number } = {}

-- The driver fires their car's boost. Returns whether it went off (it needs the mod, the
-- fuel, and a rest since the last one).
function VehicleService.boost(player: Player): boolean
	local car = VehicleService.getOccupiedCar(player)
	if not car or VehicleService.getDriver(car) ~= player or car:GetAttribute("Boost") ~= true then
		return false
	end
	local now = os.clock()
	if now - (lastBoost[car] or -math.huge) < BOOST.Cooldown then
		return false
	end
	local fuel = VehicleService.getFuel(car)
	if fuel < BOOST.FuelPerUse then
		return false
	end
	lastBoost[car] = now
	setFuel(car, fuel - BOOST.FuelPerUse)
	car:SetAttribute("BoostUntil", workspace:GetServerTimeNow() + BOOST.Seconds)
	return true
end

-- Fuel burnt for the ground the car covered since last frame (only with someone at the wheel;
-- a jump of more than 60 studs in a frame is a teleport, not driving).
local function burnFuel(car: Model, chassis: BasePart)
	local position = chassis.Position
	local last = lastSpot[car]
	lastSpot[car] = position
	if not last or VehicleService.getDriver(car) == nil then
		return
	end
	local moved = Vector3.new(position.X - last.X, 0, position.Z - last.Z).Magnitude
	local tank = FUEL.TankStuds[(car:GetAttribute("VehicleType") :: string?) or ""] or FUEL.TankStuds.Sedan
	if moved > 0.05 and moved < 60 and (fuelLeft[car] or 100) > 0 then
		setFuel(car, VehicleService.getFuel(car) - moved / tank * 100 * VehiclePhysics.factor(car, "Fuel"))
	end
end

-- Dirty cash first, then clean.
local function payForFuel(player: Player, percent: number, price: number)
	local cost = percent * price
	local fromDirty = math.min(cost, EconomyService.balance(player, "dirty"))
	if fromDirty > 0 then
		EconomyService.spend(player, "dirty", fromDirty, "fuel")
	end
	if cost - fromDirty > 0 then
		EconomyService.spend(player, "clean", cost - fromDirty, "fuel")
	end
end

-- Fills the player's car at `pump` with as much as they can pay for (dirty cash first, then
-- clean). Returns ok, the percent added and what it came to, or false and why not.
function VehicleService.refuel(player: Player, pump: BasePart): (boolean, number | string, number?)
	if #VehicleService.getPlayerVehicles(player) == 0 then
		return false, "You don't have a car here"
	end
	local car = VehicleService.nearestOwnVehicle(player, pump.Position, FUEL.PumpReach)
	if not car or car:GetAttribute("Burning") == true then
		return false, "Bring your car up to the pump"
	end
	local fuel = VehicleService.getFuel(car)
	local wanted = math.floor(100 - fuel)
	if wanted < 1 then
		return false, "The tank is full"
	end
	local dirty = EconomyService.balance(player, "dirty")
	local clean = EconomyService.balance(player, "clean")
	local price = FuelZones.priceOf(car:GetAttribute("VehicleType") :: string?)
	local affordable = math.floor((dirty + clean) / price)
	local amount = math.min(wanted, affordable)
	if amount < 1 then
		return false, "You can't pay for any fuel"
	end
	payForFuel(player, amount, price)
	setFuel(car, fuel + amount)
	return true, amount, amount * price
end

-- Filling up from the driver's seat, anywhere in a fuel zone (Shared/FuelZones): the tank rises over a
-- few seconds, paid for as it goes, until it's full, the money's gone, they set off or they ask to stop.
local filling: { [Player]: boolean } = {}

function VehicleService.fillZone(player: Player): (Model?, FuelZones.Zone?)
	local car = VehicleService.getOccupiedCar(player)
	local chassis = car and car.PrimaryPart
	if not car or not chassis or VehicleService.getDriver(car) ~= player or typeof(car:GetAttribute("Fuel")) ~= "number" then
		return nil, nil
	end
	return car, FuelZones.inside(FuelZones.kindOf(car:GetAttribute("VehicleType") :: string?), chassis.Position)
end

local function slowEnough(car: Model): boolean
	local chassis = car.PrimaryPart
	return chassis ~= nil and chassis.AssemblyLinearVelocity.Magnitude <= FUEL.FillSpeed
end

-- Starts it (or stops it, if it's under way). Returns whether it started, or false and why not.
-- `done` hears how much went in, what stopped it, and the price of a percent.
function VehicleService.fill(player: Player, done: ((number, string, number) -> ())?): (boolean, string?)
	if filling[player] then
		filling[player] = nil
		return false, nil
	end
	local car, zone = VehicleService.fillZone(player)
	local price = FuelZones.priceOf(if car then car:GetAttribute("VehicleType") :: string? else nil)
	if not car then
		return false, nil
	elseif not zone then
		return false, "Pull into the glowing box to fill up"
	elseif car:GetAttribute("Burning") == true then
		return false, "Not while it's on fire!"
	elseif not slowEnough(car) then
		return false, "Slow down to fill up"
	elseif VehicleService.getFuel(car) > 99 then
		return false, "The tank is full"
	elseif EconomyService.balance(player, "dirty") + EconomyService.balance(player, "clean") < price then
		return false, "You can't pay for any fuel"
	end
	filling[player] = true
	car:SetAttribute("Filling", true)
	task.spawn(function()
		local total, owed = 0, 0
		local why = "full"
		while true do
			local dt = task.wait(0.1)
			local at, still = VehicleService.fillZone(player)
			if not filling[player] then
				why = "stopped"
				break
			elseif at ~= car or not still or not slowEnough(car) or car:GetAttribute("Burning") == true then
				why = "left"
				break
			end
			local fuel = VehicleService.getFuel(car)
			local room = 100 - fuel
			local add = math.min(room, dt / FUEL.FillSeconds * 100)
			-- (whole percents are paid for as they come up)
			local due = math.floor(owed + add + 0.001)
			local money = EconomyService.balance(player, "dirty") + EconomyService.balance(player, "clean")
			local affordable = math.floor(money / price)
			if due > affordable then
				add, due = math.max(0, affordable - owed), affordable
				why = "broke"
			end
			if due > 0 then
				payForFuel(player, due, price)
			end
			owed = owed + add - due
			total += add
			setFuel(car, fuel + add)
			if why == "broke" or fuel + add >= 99.99 then
				break
			end
		end
		filling[player] = nil
		if car.Parent then
			car:SetAttribute("Filling", nil)
		end
		if done and player.Parent then
			done(math.floor(total + 0.5), why, price)
		end
	end)
	return true, nil
end

local function setupPump(pump: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Refuel"
	prompt.ObjectText = "Fuel"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = pump
	prompt.Triggered:Connect(function(player)
		local ok, result, cost = VehicleService.refuel(player, pump)
		if ok then
			notice:FireClient(player, "fuel", `+{result}% fuel for ${cost or 0}.`)
		else
			notice:FireClient(player, "info", result :: string)
		end
	end)
end

-- Knocks: a sudden change in a player car's speed adds to its Damage; past DamagedAt it's
-- Damaged.
local function checkKnocks(owner: Player, car: Model, chassis: BasePart, dt: number)
	local velocity = chassis.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local before = lastSpeed[car]
	lastSpeed[car] = speed
	-- (the way it was going, for whoever's thrown off a motorcycle)
	local way = lastVelocity[car] or velocity
	lastVelocity[car] = velocity
	if before and math.abs(before - speed) > EVIDENCE.CrashSpeed and dt < 0.2 then
		local damage = ((car:GetAttribute("Damage") :: number?) or 0) + math.abs(before - speed)
		car:SetAttribute("Damage", math.floor(damage))
		if damage >= EVIDENCE.DamagedAt then
			car:SetAttribute("Damaged", true)
		end
		for _, listener in knockListeners do
			listener(owner, car, math.abs(before - speed), way)
		end
	end
end

-- Run every half second for each player car: is its owner far away, and for how long?
local function checkAbandoned(car: Model, chassis: BasePart, owner: Player, now: number)
	local character = owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local far = not root or (root.Position - chassis.Position).Magnitude > EVIDENCE.AbandonDistance
	if not far then
		awaySince[car] = nil
		return
	end
	local since = awaySince[car] or now
	awaySince[car] = since
	if now - since >= EVIDENCE.AbandonSeconds then
		abandon(owner, car)
	end
end

local function removeCar(car: Model)
	for _, slot in { playerCars, playerCraft, borrowed } do
		for player, owned in slot do
			if owned == car then
				slot[player] = nil
			end
		end
	end
	car:Destroy()
end

-- Whether the chassis floor is under the water: shallows at the beach are fine to drive through.
local function isFlooded(chassis: BasePart): boolean
	local floor = chassis.Position.Y - chassis.Size.Y / 2
	if floor > WATER.SurfaceY - 0.2 then
		return false
	end
	-- low down is not enough (a dip in the land): there has to be water here
	local above = Vector3.new(chassis.Position.X, WATER.SurfaceY + 2, chassis.Position.Z)
	local hit = workspace:Raycast(above, Vector3.new(0, -6, 0), waterParams)
	return hit ~= nil and hit.Material == Enum.Material.Water
end

-- Puts everyone in the car out on the water beside it, where they can swim (or, from a wrecked
-- plane, on the ground beside it).
local function bailOut(car: Model, chassis: BasePart, onLand: boolean?)
	for _, seat in car:GetChildren() do
		if not seat:IsA("Seat") and not seat:IsA("VehicleSeat") then
			continue
		end
		local humanoid = seat.Occupant
		local seatWeld = seat:FindFirstChild("SeatWeld")
		if seatWeld then
			seatWeld:Destroy()
		end
		local character = humanoid and humanoid.Parent
		if humanoid and character and character:IsA("Model") then
			humanoid.Sit = false
			local side = if chassis.CFrame:PointToObjectSpace(seat.Position).X < 0 then -1 else 1
			local beside = chassis.CFrame:PointToWorldSpace(Vector3.new(side * (chassis.Size.X / 2 + 3), 0, 0))
			local y = if onLand then chassis.Position.Y + 2 else WATER.SurfaceY + 1
			character:PivotTo(CFrame.new(beside.X, y, beside.Z))
		end
	end
end

-- The car has gone under: from here the server moves it (see updateSinking), with nobody at the
-- wheel. The owner loses the car, and any cargo on board goes down with it. `wrecked`: a plane
-- that crashed on land, which smokes where it stopped instead.
local function startSinking(car: Model, chassis: BasePart, wrecked: boolean?)
	local velocity = chassis.AssemblyLinearVelocity
	local bed = workspace:Raycast(chassis.Position, Vector3.new(0, -300, 0), bedParams)
	sinking[car] = {
		since = os.clock(),
		drift = if wrecked then Vector3.zero else Vector3.new(velocity.X, 0, velocity.Z),
		floorY = if wrecked then chassis.Position.Y else (if bed then bed.Position.Y else chassis.Position.Y - 40) + chassis.Size.Y,
	}
	car:SetAttribute("Sinking", true)
	CarFactory.setHeadlights(car, false)
	local prompt = chassis:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt:Destroy()
	end
	chassis:SetNetworkOwner(nil)
	chassis.Anchored = true

	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "Bubbles"
	bubbles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	bubbles.Color = ColorSequence.new(Color3.fromRGB(226, 244, 250))
	bubbles.Size = NumberSequence.new(0.5, 0.15)
	bubbles.Lifetime = NumberRange.new(0.8, 1.6)
	bubbles.Rate = 45
	bubbles.Speed = NumberRange.new(6, 12)
	bubbles.SpreadAngle = Vector2.new(20, 20)
	bubbles.EmissionDirection = Enum.NormalId.Top
	if wrecked then
		-- stylized: a puff of gray smoke, nothing worse
		bubbles.Name = "Smoke"
		bubbles.Texture = "rbxasset://textures/particles/smoke_main.dds"
		bubbles.Color = ColorSequence.new(Color3.fromRGB(120, 120, 128))
		bubbles.Size = NumberSequence.new(3, 8)
		bubbles.Speed = NumberRange.new(4, 8)
		bubbles.Rate = 20
	end
	bubbles.Parent = chassis

	task.delay(WATER.ExitSeconds, function()
		if car.Parent then
			bailOut(car, chassis, wrecked)
		end
	end)
	local vehicleType = car:GetAttribute("VehicleType")
	local craft = isCraftType(vehicleType)
	local again = if vehicleType == "Plane" then "the airstrip" elseif vehicleType == "Boat" then "the marina" else "the motel"
	for _, slot in { playerCars, playerCraft } do
		for player, owned in slot do
			if owned == car then
				if car:GetAttribute("Loaner") then
					notice:FireClient(player, "info", "The plane's wrecked. It wasn't yours, so there's nothing to repair.")
				elseif craft then
					-- v0.6 a boat or plane is the player's own: it has to be repaired, not replaced
					DealershipService.markWrecked(player, vehicleType :: string)
					local repair = Config.Dealership.Craft[vehicleType :: string].Repair
					local what = if vehicleType == "Plane" then "plane's wrecked" else "boat's gone under"
					notice:FireClient(player, "carSank", `Your {what}. Repair it at {again} for ${repair} before it goes out again.`)
				else
					notice:FireClient(player, "carSank", `Get another at {again}.`)
				end
				for _, listener in sankListeners do
					task.spawn(listener, player)
				end
			end
		end
	end
	for player, lent in borrowed do
		if lent == car then
			local owner = Players:GetPlayerByUserId((car:GetAttribute("OwnerUserId") :: number?) or 0)
			if craft and owner and not car:GetAttribute("Loaner") then
				DealershipService.markWrecked(owner, vehicleType :: string)
			end
			for _, listener in sankListeners do
				task.spawn(listener, player)
			end
		end
	end
end

-- Water slows the car, the heavy engine pulls the nose down and it settles at a steady rate until
-- it reaches the bed. Moved by hand: real water drag and buoyancy all but stop it.
local function updateSinking(car: Model, chassis: BasePart, state: Sinking, now: number, dt: number)
	local age = now - state.since
	if age > WATER.SinkSeconds then
		removeCar(car)
		return
	end
	state.drift *= 1 - math.min(1, 1.6 * dt)
	local position = chassis.Position + state.drift * dt
	local y = math.max(position.Y - WATER.SinkSpeed * dt, state.floorY)
	local _, yaw, _ = chassis.CFrame:ToEulerAnglesYXZ()
	local pitch = math.rad(-22) * math.min(1, age / 2.5)
	car:PivotTo(CFrame.new(position.X, y, position.Z) * CFrame.fromEulerAnglesYXZ(pitch, yaw, 0))
end

-- Flips cars that have been upside down for a few seconds, sinks ones that went in the water and
-- removes ones that fell out of the world.
local function checkCarHealth(car: Model, chassis: BasePart, now: number)
	-- boats float
	if car:GetAttribute("VehicleType") ~= "Boat" and isFlooded(chassis) then
		startSinking(car, chassis)
		return
	end
	if chassis.Position.Y < -10 then
		removeCar(car)
		return
	end
	if chassis.CFrame.UpVector.Y < 0.3 and chassis.AssemblyLinearVelocity.Magnitude < 8 then
		local since = upsideDownSince[car]
		if not since then
			upsideDownSince[car] = now
		elseif now - since > 3 then
			upsideDownSince[car] = nil
			local _, yaw, _ = chassis.CFrame:ToOrientation()
			car:PivotTo(CFrame.new(chassis.Position + Vector3.new(0, 6, 0)) * CFrame.Angles(0, yaw, 0))
			chassis.AssemblyLinearVelocity = Vector3.zero
			chassis.AssemblyAngularVelocity = Vector3.zero
		end
	else
		upsideDownSince[car] = nil
	end
end

-- Whether anyone is sitting in the vehicle.
local function occupied(car: Model): boolean
	for _, seat in car:GetChildren() do
		if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant then
			return true
		end
	end
	return false
end

-- v0.6 run every half second for each player's craft: one nobody's sat in for
-- CRAFT.IdleSeconds is put away (its owner warned CRAFT.WarnSeconds before).
local function checkIdle(car: Model, owner: Player, now: number)
	if occupied(car) or car:GetAttribute("Sinking") == true then
		idleSince[car] = nil
		idleWarned[car] = nil
		return
	end
	local since = idleSince[car] or now
	idleSince[car] = since
	local idle = now - since
	if idle >= CRAFT.IdleSeconds then
		idleSince[car] = nil
		idleWarned[car] = nil
		if playerCraft[owner] == car then
			despawnSlot(playerCraft, owner, true)
			notice:FireClient(owner, "info", `Your {string.lower(car.Name)} was left too long and has been put away.{if car:GetAttribute("Loaner") then "" else " Take it out again at its office."}`)
		end
	elseif idle >= CRAFT.IdleSeconds - CRAFT.WarnSeconds and not idleWarned[car] then
		idleWarned[car] = true
		local minutes = math.max(1, math.floor((CRAFT.IdleSeconds - idle) / 60 + 0.5))
		notice:FireClient(owner, "info", `Your {string.lower(car.Name)} gets put away in {minutes} minute{if minutes == 1 then "" else "s"} unless you get back in.`)
	end
end

local healthTimer = 0

-- What each car nobody's driving drives with, worked out again every so often: reading all its parts off
-- it every step adds up over every car in town.
local FITTED_SECONDS = 0.25
local fittedFor: { [Model]: { tuning: any, base: any, till: number } } = setmetatable({}, { __mode = "k" }) :: any
local function fitted(car: Model, base: any, now: number): any
	local have = fittedFor[car]
	if not have or have.base ~= base or now >= have.till then
		have = { tuning = VehiclePhysics.withParts(car, base), base = base, till = now + FITTED_SECONDS }
		fittedFor[car] = have
	end
	return have.tuning
end

local PARKED = { throttle = 0, steer = 0, parked = true }

local function simulate(dt: number)
	healthTimer += dt
	local checkHealth = healthTimer > 0.5
	if checkHealth then
		healthTimer = 0
	end
	local now = os.clock()
	for _, instance in CollectionService:GetTagged(VEHICLE_TAG) do
		local car = instance :: Model
		local chassis = car.PrimaryPart
		if not chassis or not car:IsDescendantOf(workspace) then
			continue
		end
		local tuning = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
		if not tuning then
			continue
		end
		local flooded = sinking[car]
		if flooded then
			updateSinking(car, chassis, flooded, now, dt)
			continue
		end
		-- player-driven cars are simulated by their driver's client
		local driver = VehicleService.getDriver(car)
		if driver == nil then
			VehiclePhysics.stepAny(car, chassis, fitted(car, tuning, now), aiInputs[car] or PARKED, dt)
		end
		-- a plane that suddenly loses a lot of forward speed has hit something (v0.6: not counting
		-- the sink it stops as its wheels touch down)
		if tuning.Kind == "plane" then
			local velocity = chassis.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			local before = planeSpeed[car]
			if not before or now - before.at >= 0.5 then
				planeSpeed[car] = { at = now, speed = speed }
			end
			if before and before.speed - speed > (tuning.CrashSpeedLoss or 55) then
				startSinking(car, chassis, true)
				continue
			end
		end
		local ownerId = car:GetAttribute("OwnerUserId")
		local owner = if typeof(ownerId) == "number" then Players:GetPlayerByUserId(ownerId) else nil
		if owner then
			checkKnocks(if driver and borrowed[driver] == car then driver else owner, car, chassis, dt)
			burnFuel(car, chassis)
		end
		if checkHealth then
			checkCarHealth(car, chassis, now)
			if owner and (playerCars[owner] == car or playerCraft[owner] == car) then
				checkAbandoned(car, chassis, owner, now)
			end
			if owner and playerCraft[owner] == car and car.Parent then
				checkIdle(car, owner, now)
			end
		end
	end
end

local lastHeadlightToggle: { [Player]: number } = {}

-- Only the driver can switch their car's headlights.
local function onToggleHeadlights(player: Player)
	local now = os.clock()
	if lastHeadlightToggle[player] and now - lastHeadlightToggle[player] < 0.25 then
		return
	end
	local car = VehicleService.getOccupiedCar(player)
	if not car or VehicleService.getDriver(car) ~= player then
		return
	end
	lastHeadlightToggle[player] = now
	CarFactory.setHeadlights(car, car:GetAttribute("Headlights") ~= true)
end

function VehicleService.init()
	-- parts fitted at the garage go on the car that's out at once
	DealershipService.onModsChanged(function(player, carType)
		local car = playerCars[player]
		if car and car.Parent and car:GetAttribute("VehicleType") == carType then
			fitParts(player, car, carType)
		end
	end)
	setupCollisionGroups()
	Remotes.event("ToggleHeadlights").OnServerEvent:Connect(onToggleHeadlights)
	Remotes.event("Boost").OnServerEvent:Connect(function(player)
		VehicleService.boost(player)
	end)
	Remotes.event("FillUp").OnServerEvent:Connect(function(player)
		local ok, why = VehicleService.fill(player, function(percent, ended, price)
			if percent < 1 then
				return
			end
			local line = `+{percent}% fuel for ${percent * price}.`
			notice:FireClient(player, "fuel", if ended == "broke" then line .. " That's all you can pay for." else line)
		end)
		if not ok and why then
			notice:FireClient(player, "info", why)
		end
	end)
	PlayerDataService.onLeft(function(player)
		lastHeadlightToggle[player] = nil
		filling[player] = nil
	end)

	carsFolder = Instance.new("Folder")
	carsFolder.Name = "Vehicles"
	carsFolder.Parent = workspace

	CollectionService:GetInstanceRemovedSignal(VEHICLE_TAG):Connect(function(instance)
		aiInputs[instance :: Model] = nil
		upsideDownSince[instance :: Model] = nil
		sinking[instance :: Model] = nil
		lastSpeed[instance :: Model] = nil
		lastVelocity[instance :: Model] = nil
		awaySince[instance :: Model] = nil
		fuelLeft[instance :: Model] = nil
		lastSpot[instance :: Model] = nil
		lastBoost[instance :: Model] = nil
		planeSpeed[instance :: Model] = nil
		idleSince[instance :: Model] = nil
		idleWarned[instance :: Model] = nil
	end)
	Remotes.func("TakeOutCraft").OnServerInvoke = function(player: Player, vehicleType: unknown)
		return VehicleService.takeOutCraft(player, vehicleType)
	end
	Remotes.func("KioskTakeOut").OnServerInvoke = function(player: Player, vehicleType: unknown)
		return VehicleService.takeOutAtKiosk(player, vehicleType)
	end
	for _, screen in CollectionService:GetTagged(Config.Tags.CarKiosk) do
		if screen:IsA("BasePart") then
			onKiosk(screen)
		end
	end

	for _, pad in CollectionService:GetTagged(Config.Tags.CarSpawn) do
		if pad:IsA("BasePart") then
			onSpawnPad(pad)
		end
	end
	for _, pump in CollectionService:GetTagged(Config.Tags.FuelPump) do
		if pump:IsA("BasePart") then
			setupPump(pump)
		end
	end

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(setCharacterGroup)
		if player.Character then
			setCharacterGroup(player.Character)
		end
		player:GetAttributeChangedSignal("CargoInBoot"):Connect(function()
			updateCargoVisual(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	-- leaving the game walks away from the car (while the save can still take the evidence)
	PlayerDataService.onLeaving(function(player)
		for _, car in VehicleService.getPlayerVehicles(player) do
			abandon(player, car)
		end
	end)
	PlayerDataService.onLeft(function(player)
		despawnPlayerCar(player)
		VehicleService.endLoan(player)
		lastSpawn[player] = nil
		cargoVehicle[player] = nil
	end)

	RunService.PreSimulation:Connect(simulate)
end

-- Studio test hook: gives the player a car of their own at `cframe` (in `paint`, an index into
-- Palette.CarColors, if given). `walkAway`: the old one counts as left behind. Replaces the
-- vehicle in its slot (their car, or their craft).
function VehicleService.debugGive(player: Player, vehicleType: string, cframe: CFrame, paint: number?, walkAway: boolean?): Model
	local slot = slotFor(vehicleType)
	despawnSlot(slot, player, walkAway)
	local color = Palette.CarColors[paint or ((player.UserId % #Palette.CarColors) + 1)] or Palette.CarColors[1]
	local car = VehicleService.spawn(vehicleType, color, cframe)
	car:SetAttribute("CarKey", carKeyFor(player, vehicleType, paint))
	fitParts(player, car, vehicleType)
	slot[player] = car
	setFuel(car, 100)
	setupPlayerCar(player, car)
	return car
end

-- Studio test hook: runs the idle check on the player's craft as if nobody had sat in it for
-- `seconds`.
-- Lets the player take a car out again straight away (the spawn cooldown forgotten).
function VehicleService.debugClearCooldown(player: Player)
	lastSpawn[player] = nil
end

function VehicleService.debugIdle(player: Player, seconds: number)
	local car = playerCraft[player]
	if car then
		idleSince[car] = os.clock() - seconds
		checkIdle(car, player, os.clock())
	end
end

-- Studio test hooks: the fuel a new car of this type would get; burning fuel as if the car had
-- driven `studs`; setting it outright.
function VehicleService.debugStartingFuel(player: Player, vehicleType: string): number
	return startingFuel(player, vehicleType)
end

function VehicleService.debugDrive(car: Model, studs: number)
	local tank = FUEL.TankStuds[(car:GetAttribute("VehicleType") :: string?) or ""] or FUEL.TankStuds.Sedan
	setFuel(car, VehicleService.getFuel(car) - studs / tank * 100)
end

function VehicleService.debugSetFuel(car: Model, fuel: number)
	setFuel(car, fuel)
end

-- Studio test hook: runs the walked-away check on the player's car now, as if they'd been away
-- `seconds` already.
function VehicleService.debugAway(player: Player, seconds: number)
	local car = playerCars[player]
	local chassis = car and car.PrimaryPart
	if car and chassis then
		awaySince[car] = os.clock() - seconds
		checkAbandoned(car, chassis, player, os.clock())
	end
end

-- Calls `listener` whenever a player's car takes a hard knock (one crash can be several).
-- `change` is how much speed it lost, `before` how it was moving.
function VehicleService.onKnock(listener: (owner: Player, car: Model, change: number, before: Vector3) -> ())
	table.insert(knockListeners, listener)
end

-- Calls `listener` with the owner whenever a player's car goes under.
function VehicleService.onCarSank(listener: (owner: Player) -> ())
	table.insert(sankListeners, listener)
end

-- Sets fire to a player's car (the market's jerry can): it chars, burns for `seconds` and is
-- gone, and nothing is left to find. `car`: which of their vehicles (default their car). Returns
-- its CarKey, or nil if they have no such vehicle.
function VehicleService.burn(player: Player, seconds: number, which: Model?): string?
	local car = which or playerCars[player]
	if car and car ~= playerCars[player] and car ~= playerCraft[player] then
		return nil
	end
	local chassis = car and car.PrimaryPart
	if not car or not chassis or car:GetAttribute("Burning") == true then
		return nil
	end
	-- burnt out, not abandoned: there's nothing for the police to trace
	car:SetAttribute("Burning", true)
	car:SetAttribute("Abandoned", true)
	local prompt = chassis:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = false
	end
	CarFactory.setHeadlights(car, false)
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") then
			d.Color = d.Color:Lerp(Color3.fromRGB(28, 24, 22), 0.75)
		end
	end
	local fire = Instance.new("Fire")
	fire.Size = 14
	fire.Heat = 18
	fire.Parent = chassis
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(40, 40, 40)
	smoke.Size = 6
	smoke.RiseVelocity = 8
	smoke.Parent = chassis
	local key = car:GetAttribute("CarKey")
	task.delay(seconds, function()
		removeCar(car)
	end)
	return if typeof(key) == "string" then key else nil
end

-- `owner` has been arrested, and `to` is finishing the job for them: the vehicle they were using
-- (the nearest within `reach` of `to`) is `to`'s to drive until endLoan, instead of being impounded.
-- If `to` was in the passenger seat they slide over to the wheel. Returns the vehicle, if any.
function VehicleService.lend(owner: Player, to: Player, reach: number): Model?
	local character = to.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local car = if character then VehicleService.nearestOwnVehicle(owner, character:GetPivot().Position, reach) else nil
	if not car or not humanoid or car:GetAttribute("Sinking") == true or car:GetAttribute("Burning") == true then
		return nil
	end
	VehicleService.endLoan(to)
	for _, slot in { playerCars, playerCraft } do
		if slot[owner] == car then
			slot[owner] = nil
		end
	end
	borrowed[to] = car
	local driverSeat = car:FindFirstChild("DriverSeat")
	-- (from any of the other seats)
	if humanoid.SeatPart and humanoid.SeatPart.Parent == car and humanoid.SeatPart ~= driverSeat and driverSeat and driverSeat:IsA("VehicleSeat") then
		task.spawn(function()
			humanoid:UnequipTools()
			local giveUp = os.clock() + 4
			while borrowed[to] == car and humanoid.Health > 0 and humanoid.SeatPart ~= driverSeat and os.clock() < giveUp do
				if not driverSeat.Occupant then
					if humanoid.SeatPart then
						humanoid.Sit = false
					else
						driverSeat:Sit(humanoid)
					end
				end
				task.wait(0.2)
			end
		end)
	end
	return car
end

-- Leaves a `vehicleType` at `cframe` for the player to use as their own until it's put away
-- (HeistService): it needn't be one they own, and wrecking it costs them nothing. Replaces the
-- vehicle in its slot, unless they're in it (then nil).
function VehicleService.loan(player: Player, vehicleType: string, cframe: CFrame, color: Color3?): Model?
	local slot = slotFor(vehicleType)
	local old = slot[player]
	if old and occupied(old) then
		return nil
	end
	despawnSlot(slot, player, true)
	local car = VehicleService.spawn(vehicleType, color or Palette.CarColors[1], cframe)
	car:SetAttribute("Loaner", true)
	car:SetAttribute("CarKey", carKeyFor(player, vehicleType, 1))
	slot[player] = car
	setFuel(car, 100)
	setupPlayerCar(player, car)
	return car
end

-- Takes a loaned vehicle back, unless someone's in it.
function VehicleService.takeBack(car: Model)
	if car.Parent and car:GetAttribute("Loaner") and not occupied(car) then
		removeCar(car)
	end
end

-- Takes a lent vehicle away (impounded like any other). Safe to call more than once.
function VehicleService.endLoan(to: Player, delaySeconds: number?)
	local car = borrowed[to]
	if not car then
		return
	end
	if delaySeconds then
		task.delay(delaySeconds, function()
			if borrowed[to] == car then
				VehicleService.endLoan(to)
			end
		end)
		return
	end
	borrowed[to] = nil
	car:Destroy()
end

-- Removes a player's car and craft (impounded on arrest).
function VehicleService.impound(player: Player)
	despawnPlayerCar(player)
end

return VehicleService
