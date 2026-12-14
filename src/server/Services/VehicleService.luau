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
-- v0.4 boats and planes: a Captain takes a boat from a marina pad and a Kingpin a plane from the
-- airstrip (pads whose VehicleType is Boat or Plane; the tuning's Rank, not the dealership,
-- decides who may). Boats float (shared/BoatPhysics) and never flood; planes fly
-- (shared/PlanePhysics), and one that loses Config CrashSpeedLoss of its speed in half a second
-- has hit something: it's wrecked like a sunk car (everyone's put out, the cargo's lost).

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)
local CarFactory = require(script.Parent.Parent.Vehicles.CarFactory)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local DealershipService = require(script.Parent.DealershipService)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local Progression = require(script.Parent.Parent.Jobs.Progression)

local VehicleService = {}

local VEHICLE_TAG = "Vehicle"
local WATER = Config.Vehicles.Water
local EVIDENCE = Config.Evidence
local FUEL = Config.Vehicles.Fuel
local BOOST = Config.Dealership.Boost

local carsFolder: Folder
local playerCars: { [Player]: Model } = {}
local lastSpawn: { [Player]: number } = {}
local aiInputs: { [Model]: VehiclePhysics.Input } = {}
local upsideDownSince: { [Model]: number } = {}
-- flooded cars on their way down: when each went under, how it's still drifting and where it stops
type Sinking = { since: number, drift: Vector3, floorY: number }
local sinking: { [Model]: Sinking } = {}
local sankListeners: { (owner: Player) -> () } = {}
-- player cars: their speed last frame (for knocks) and since when their owner has been far away
local lastSpeed: { [Model]: number } = {}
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

function VehicleService.getPlayerCar(player: Player): Model?
	return playerCars[player]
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
	if car:GetAttribute("Abandoned") == true or car:GetAttribute("Sinking") == true or not VehicleService.isSuspect(car) then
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

-- Removes a player's car. `left`: they're walking away from it (a new car, leaving the game), so
-- it may be evidence; not when it's impounded or replaced in a test.
local function despawnPlayerCar(player: Player, left: boolean?)
	local car = playerCars[player]
	playerCars[player] = nil
	if car then
		if left then
			abandon(player, car)
		end
		car:Destroy()
	end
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
	if owner then
		local data = PlayerDataService.get(owner)
		local vehicleType = car:GetAttribute("VehicleType")
		if data and typeof(vehicleType) == "string" then
			data.fuel[vehicleType] = math.floor(fuel * 10) / 10
		end
		if before > FUEL.LowAt and fuel <= FUEL.LowAt then
			notice:FireClient(owner, "fuelLow", if fuel <= 0 then "You're out of fuel." else "Fill up at a gas station soon.")
		end
	end
end

function VehicleService.getFuel(car: Model): number
	return fuelLeft[car] or ((car:GetAttribute("Fuel") :: number?) or 100)
end

local function carKeyFor(player: Player, vehicleType: string, paint: number?): string
	local data = PlayerDataService.get(player)
	return Evidence.carKey(vehicleType, paint or (if data then data.paint else 0))
end

local function updateCargoVisual(player: Player)
	local car = playerCars[player]
	local crate = car and car:FindFirstChild("CargoCrate") :: BasePart?
	if crate then
		-- JobService sets CargoInBoot once the crate has actually been put in
		crate.Transparency = if player:GetAttribute("CargoInBoot") == true then 0 else 1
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
	local passengerSeat = car:FindFirstChild("PassengerSeat") :: Seat?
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
		-- only the owner drives; anyone can ride along
		if who == player then
			sit(who, driverSeat)
		elseif passengerSeat then
			sit(who, passengerSeat)
		end
	end)

	driverSeat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local driver = VehicleService.getDriver(car)
		drive.Enabled = driver == nil
		-- a flooded car is anchored, and stays the server's
		if chassis:IsDescendantOf(workspace) and not chassis.Anchored then
			-- the driver simulates their own car so steering feels instant
			chassis:SetNetworkOwner(driver)
		end
	end)
	updateCargoVisual(player)
end

-- Whether the player may take a `vehicleType` from a pad: boats and planes by rank, cars by
-- owning one. Returns why not if they may not.
function VehicleService.canTakeOut(player: Player, vehicleType: string): (boolean, string?)
	local tuning = Config.Vehicles.Types[vehicleType]
	if tuning and tuning.Rank then
		if ProgressionService.hasRank(player, tuning.Rank) then
			return true, nil
		end
		local needed = Progression.get(tuning.Rank)
		return false, `Only a {if needed then needed.Name else tuning.Rank} takes a {string.lower(vehicleType)} out. You're a {ProgressionService.rank(player).Name}.`
	end
	-- cars that cost money have to be bought at the dealership first
	if not DealershipService.owns(player, vehicleType) then
		return false, `You don't own a {vehicleType}. Buy one at the dealership in your phone's Bank app.`
	end
	return true, nil
end

-- The pad nearest `position` that gives out `vehicleType` (its Lot name and position), if any.
function VehicleService.nearestPad(vehicleType: string, position: Vector3): (string?, Vector3?)
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, pad in CollectionService:GetTagged(Config.Tags.CarSpawn) do
		if pad:IsA("BasePart") and pad:GetAttribute("VehicleType") == vehicleType then
			local distance = (pad.Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = pad, distance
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

-- Boat and plane pads are bare spots on the water and the runway: mark them so players can find
-- them (a glowing outline where the vehicle appears, and a sign over it that says who may take
-- one). Car pads are painted bays MapBuilder builds.
local PAD_SIGNS: { [string]: { icon: string, title: string, color: Color3 } } = {
	Boat = { icon = "⛵", title = "BOATS", color = Color3.fromRGB(80, 200, 255) },
	Plane = { icon = "✈", title = "PLANES", color = Color3.fromRGB(255, 190, 70) },
}

local function markPad(pad: BasePart, vehicleType: string)
	local sign = PAD_SIGNS[vehicleType]
	local tuning = Config.Vehicles.Types[vehicleType]
	if not sign or pad:FindFirstChild("PadMarker") then
		return
	end
	local surfaceY = if tuning and tuning.Kind == "boat" then WATER.SurfaceY + 0.15 else pad.Position.Y + 0.12
	local flat = pad.CFrame.Rotation + Vector3.new(pad.Position.X, surfaceY, pad.Position.Z)
	local marker = Instance.new("Model")
	marker.Name = "PadMarker"
	-- four glowing edges round the spot
	local w, l, t = pad.Size.X + 2, pad.Size.Z + 2, 0.6
	for _, edge in { { 0, l / 2, w, t }, { 0, -l / 2, w, t }, { w / 2, 0, t, l }, { -w / 2, 0, t, l } } do
		local line = Instance.new("Part")
		line.Name = "Edge"
		line.Anchored = true
		line.CanCollide = false
		line.CanQuery = false
		line.CanTouch = false
		line.CastShadow = false
		line.Material = Enum.Material.Neon
		line.Color = sign.color
		line.Transparency = 0.25
		line.Size = Vector3.new(edge[3], 0.1, edge[4])
		line.CFrame = flat * CFrame.new(edge[1], 0, edge[2])
		line.Parent = marker
	end
	local post = Instance.new("Part")
	post.Name = "SignAnchor"
	post.Anchored = true
	post.CanCollide = false
	post.CanQuery = false
	post.CanTouch = false
	post.Transparency = 1
	post.Size = Vector3.new(1, 1, 1)
	post.CFrame = flat * CFrame.new(0, 9, 0)
	post.Parent = marker
	local board = Instance.new("BillboardGui")
	board.Name = "PadSign"
	board.Size = UDim2.fromOffset(200, 56)
	board.LightInfluence = 0
	board.MaxDistance = 300
	board.Parent = post
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 32)
	title.Font = Enum.Font.FredokaOne
	title.TextSize = 28
	title.TextColor3 = sign.color
	title.TextStrokeTransparency = 0.3
	title.Text = `{sign.icon} {sign.title}`
	title.Parent = board
	local needed = tuning and tuning.Rank and Progression.get(tuning.Rank)
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(0, 32)
	sub.Size = UDim2.new(1, 0, 0, 20)
	sub.Font = Enum.Font.FredokaOne
	sub.TextSize = 16
	sub.TextColor3 = Color3.new(1, 1, 1)
	sub.TextStrokeTransparency = 0.3
	sub.Text = if needed then `{needed.Name}s · hold E here` else "Hold E here"
	sub.Parent = board
	marker.Parent = pad
end

local function onSpawnPad(pad: BasePart)
	local vehicleType = (pad:GetAttribute("VehicleType") :: string?) or "Sedan"
	markPad(pad, vehicleType)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = `Get {vehicleType}`
	prompt.ObjectText = (pad:GetAttribute("Lot") :: string?) or "Motel parking"
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	prompt.Triggered:Connect(function(player)
		local now = os.clock()
		if lastSpawn[player] and now - lastSpawn[player] < Config.Vehicles.SpawnCooldown then
			return
		end
		local allowed, why = VehicleService.canTakeOut(player, vehicleType)
		if not allowed then
			Remotes.event("Notice"):FireClient(player, "info", why or "You can't take that out")
			return
		end
		lastSpawn[player] = now
		despawnPlayerCar(player, true)
		local color = DealershipService.colorFor(player)
		-- set down on its wheels in the bay rather than dropped in from above (boats: afloat)
		local cframe, bay = padSpot(pad, vehicleType)
		local car = VehicleService.spawn(vehicleType, color, cframe, bay)
		car.Name = vehicleType
		car:SetAttribute("CarKey", carKeyFor(player, vehicleType))
		if DealershipService.hasMod(player, vehicleType, "boost") then
			car:SetAttribute("Boost", true)
		end
		playerCars[player] = car
		setFuel(car, startingFuel(player, vehicleType))
		setupPlayerCar(player, car)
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
		setFuel(car, VehicleService.getFuel(car) - moved / tank * 100)
	end
end

-- Fills the player's car at `pump` with as much as they can pay for (dirty cash first, then
-- clean). Returns ok and the percent added, or false and why not.
function VehicleService.refuel(player: Player, pump: BasePart): (boolean, number | string)
	local car = playerCars[player]
	local chassis = car and car.PrimaryPart
	if not car or not chassis or car:GetAttribute("Burning") == true then
		return false, "You don't have a car here"
	end
	if (chassis.Position - pump.Position).Magnitude > FUEL.PumpReach then
		return false, "Bring your car up to the pump"
	end
	local fuel = VehicleService.getFuel(car)
	local wanted = math.floor(100 - fuel)
	if wanted < 1 then
		return false, "The tank is full"
	end
	local dirty = EconomyService.balance(player, "dirty")
	local clean = EconomyService.balance(player, "clean")
	local affordable = math.floor((dirty + clean) / FUEL.PricePerPercent)
	local amount = math.min(wanted, affordable)
	if amount < 1 then
		return false, "You can't pay for any fuel"
	end
	local cost = amount * FUEL.PricePerPercent
	local fromDirty = math.min(cost, dirty)
	if fromDirty > 0 then
		EconomyService.spend(player, "dirty", fromDirty, "fuel")
	end
	if cost - fromDirty > 0 then
		EconomyService.spend(player, "clean", cost - fromDirty, "fuel")
	end
	setFuel(car, fuel + amount)
	return true, amount
end

local function setupPump(pump: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Refuel"
	prompt.ObjectText = `Fuel · ${FUEL.PricePerPercent} a percent`
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = pump
	prompt.Triggered:Connect(function(player)
		local ok, result = VehicleService.refuel(player, pump)
		if ok then
			notice:FireClient(player, "fuel", `+{result}% fuel for ${(result :: number) * FUEL.PricePerPercent}.`)
		else
			notice:FireClient(player, "info", result :: string)
		end
	end)
end

-- Knocks: a sudden change in a player car's speed adds to its Damage; past DamagedAt it's
-- Damaged.
local function checkKnocks(car: Model, chassis: BasePart, dt: number)
	local velocity = chassis.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local before = lastSpeed[car]
	lastSpeed[car] = speed
	if before and math.abs(before - speed) > EVIDENCE.CrashSpeed and dt < 0.2 then
		local damage = ((car:GetAttribute("Damage") :: number?) or 0) + math.abs(before - speed)
		car:SetAttribute("Damage", math.floor(damage))
		if damage >= EVIDENCE.DamagedAt then
			car:SetAttribute("Damaged", true)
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
	for player, owned in playerCars do
		if owned == car then
			playerCars[player] = nil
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
	local again = if vehicleType == "Plane" then "the airstrip" elseif vehicleType == "Boat" then "the marina" else "the motel"
	for player, owned in playerCars do
		if owned == car then
			notice:FireClient(player, "carSank", if wrecked then `The plane's wrecked. Get another at {again}.` else `Get another at {again}.`)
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

local healthTimer = 0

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
		if VehicleService.getDriver(car) == nil then
			local input = aiInputs[car] or { throttle = 0, steer = 0, parked = true }
			VehiclePhysics.stepAny(car, chassis, tuning, input, dt)
		end
		-- a plane that suddenly loses a lot of speed has hit something
		if tuning.Kind == "plane" then
			local speed = chassis.AssemblyLinearVelocity.Magnitude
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
			checkKnocks(car, chassis, dt)
			burnFuel(car, chassis)
		end
		if checkHealth then
			checkCarHealth(car, chassis, now)
			if owner and playerCars[owner] == car then
				checkAbandoned(car, chassis, owner, now)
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
	setupCollisionGroups()
	Remotes.event("ToggleHeadlights").OnServerEvent:Connect(onToggleHeadlights)
	Remotes.event("Boost").OnServerEvent:Connect(function(player)
		VehicleService.boost(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastHeadlightToggle[player] = nil
	end)

	carsFolder = Instance.new("Folder")
	carsFolder.Name = "Vehicles"
	carsFolder.Parent = workspace

	CollectionService:GetInstanceRemovedSignal(VEHICLE_TAG):Connect(function(instance)
		aiInputs[instance :: Model] = nil
		upsideDownSince[instance :: Model] = nil
		sinking[instance :: Model] = nil
		lastSpeed[instance :: Model] = nil
		awaySince[instance :: Model] = nil
		fuelLeft[instance :: Model] = nil
		lastSpot[instance :: Model] = nil
		lastBoost[instance :: Model] = nil
		planeSpeed[instance :: Model] = nil
	end)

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
		local car = playerCars[player]
		if car then
			abandon(player, car)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		despawnPlayerCar(player)
		lastSpawn[player] = nil
	end)

	RunService.PreSimulation:Connect(simulate)
end

-- Studio test hook: gives the player a car of their own at `cframe` (in `paint`, an index into
-- Palette.CarColors, if given). `walkAway`: the old car counts as left behind.
function VehicleService.debugGive(player: Player, vehicleType: string, cframe: CFrame, paint: number?, walkAway: boolean?): Model
	despawnPlayerCar(player, walkAway)
	local color = Palette.CarColors[paint or ((player.UserId % #Palette.CarColors) + 1)] or Palette.CarColors[1]
	local car = VehicleService.spawn(vehicleType, color, cframe)
	car:SetAttribute("CarKey", carKeyFor(player, vehicleType, paint))
	if DealershipService.hasMod(player, vehicleType, "boost") then
		car:SetAttribute("Boost", true)
	end
	playerCars[player] = car
	setFuel(car, 100)
	setupPlayerCar(player, car)
	return car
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

-- Calls `listener` with the owner whenever a player's car goes under.
function VehicleService.onCarSank(listener: (owner: Player) -> ())
	table.insert(sankListeners, listener)
end

-- Sets fire to a player's car (the market's jerry can): it chars, burns for `seconds` and is
-- gone, and nothing is left to find. Returns the car's CarKey, or nil if they have no car.
function VehicleService.burn(player: Player, seconds: number): string?
	local car = playerCars[player]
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
		if playerCars[player] == car then
			playerCars[player] = nil
		end
		car:Destroy()
	end)
	return if typeof(key) == "string" then key else nil
end

-- Removes a player's car (impounded on arrest).
function VehicleService.impound(player: Player)
	despawnPlayerCar(player)
end

return VehicleService
