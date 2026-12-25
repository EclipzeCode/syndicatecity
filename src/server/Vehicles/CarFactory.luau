--!strict
-- Builds car models: a collision chassis and cabin, a driver VehicleSeat and a passenger Seat,
-- plus the visuals. Visuals come from the Blender mesh template in ServerStorage.Assets.Vehicles
-- (imported by Tools.MeshImporter) when there is one; otherwise graybox parts stand in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Looks = require(ReplicatedStorage.Shared.Looks)
local Palette = require(ReplicatedStorage.Shared.Palette)

local CarFactory = {}

local TIRE = Color3.fromRGB(34, 34, 38)
local TRIM = Color3.fromRGB(70, 72, 80)

-- graybox parts that only exist for looks; a mesh template replaces all of them
local GRAYBOX_VISUALS = {
	Windows = true,
	Roof = true,
	Bumper = true,
	Headlight = true,
	Taillight = true,
	Wheel = true,
	Hubcap = true,
	DoorStripe = true,
	LightBarBase = true,
	SirenRed = true,
	SirenBlue = true,
}

local function addHeadlightBeam(part: BasePart)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Range = 50
	light.Angle = 60
	light.Brightness = 2
	light.Color = Color3.fromRGB(255, 236, 200)
	light.Parent = part
end

-- The flashing light a siren throws on the street round the car. It hangs a little above the
-- light bar and casts shadows, so the car's own roof keeps it off the body: only the siren itself
-- glows, not the whole car.
local function addSirenLight(part: BasePart)
	local above = Instance.new("Attachment")
	above.Name = "SirenGlow"
	above.Position = Vector3.new(0, 1.6, 0)
	above.Parent = part
	local light = Instance.new("PointLight")
	light.Color = part.Color
	light.Range = 14
	light.Brightness = 0.6
	light.Shadows = true
	light.Enabled = false
	light.Parent = above
end

local HEADLIGHT_ON = Color3.fromRGB(255, 244, 214)
local HEADLIGHT_OFF = Color3.fromRGB(196, 192, 178)

-- Turns the headlights (glowing lenses and the beam) on or off and records it in the car's
-- "Headlights" attribute. Works on both mesh and graybox cars.
function CarFactory.setHeadlights(car: Model, on: boolean)
	car:SetAttribute("Headlights", on)
	for _, part in car:GetChildren() do
		if part:IsA("BasePart") and string.sub(part.Name, 1, 9) == "Headlight" then
			part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			part.Color = if on then HEADLIGHT_ON else HEADLIGHT_OFF
			local beam = part:FindFirstChildOfClass("SpotLight")
			if beam then
				beam.Enabled = on
			end
		end
	end
end

-- Wheels and hubcaps hang off the chassis on Motor6Ds instead of welds, so clients can spin and
-- steer them (CarEffectsController sets each motor's Transform). C0 is the wheel's position
-- relative to the chassis with no rotation; C1 carries the part's own orientation, so a
-- Transform about X spins it around the axle and one about Y steers it.
-- Wheels sit this far lower than the suspension holds the car, so the tires read as pressing on the
-- road instead of hovering a hair above it.
local WHEEL_SINK = 0.05

-- `pivot` is the hub relative to the part's center: a mesh hubcap sits on the tire's outer face, so
-- its center isn't on the axle, and it must steer and spin about the tire's hub with it.
local function wheelMotor(chassis: BasePart, p: BasePart, offset: CFrame, isFront: boolean, radius: number, pivot: Vector3?)
	local hub = pivot or Vector3.zero
	local motor = Instance.new("Motor6D")
	motor.Name = "WheelMotor"
	motor.Part0 = chassis
	motor.Part1 = p
	motor.C0 = CFrame.new(offset.Position + offset:VectorToWorldSpace(hub) - Vector3.new(0, WHEEL_SINK, 0))
	motor.C1 = CFrame.new(hub) * (offset - offset.Position):Inverse()
	motor:SetAttribute("Front", isFront)
	motor:SetAttribute("Radius", radius)
	motor.Parent = p
end

local function isWheelPart(name: string): boolean
	return string.sub(name, 1, 5) == "Wheel" or string.sub(name, 1, 6) == "Hubcap" or string.sub(name, 1, 9) == "GearWheel"
end

-- A propeller hangs off the chassis on a Motor6D named PropellerMotor that turns it about its
-- own forward axis (CarEffectsController spins it). `pivot` is the hub, relative to the part.
local function propellerMotor(chassis: BasePart, p: BasePart, offset: CFrame, pivot: Vector3)
	local motor = Instance.new("Motor6D")
	motor.Name = "PropellerMotor"
	motor.Part0 = chassis
	motor.Part1 = p
	motor.C0 = CFrame.new(offset.Position + pivot)
	motor.C1 = CFrame.new(pivot)
	motor.Parent = p
end

local function meshTemplate(vehicleType: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local vehicles = assets and assets:FindFirstChild("Vehicles")
	return if vehicles then vehicles:FindFirstChild(vehicleType) :: Model? else nil
end

-- Swaps the graybox visuals for the mesh template. Template parts are laid out around the
-- chassis center, so each is placed relative to the chassis and welded to it.
-- (a motorcycle passes the part that leans for `chassis`)
local function applyMeshes(model: Model, chassis: BasePart, template: Model, color: Color3)
	for _, child in model:GetChildren() do
		if GRAYBOX_VISUALS[child.Name] then
			child:Destroy()
		end
	end
	chassis.Transparency = 1
	local cabin = model:FindFirstChild("Cabin") :: BasePart?
	if cabin then
		cabin.Transparency = 1
	end
	for _, source in template:GetChildren() do
		if not source:IsA("BasePart") then
			continue
		end
		local p = source:Clone()
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanTouch = false
		-- (the light bar and tires stand clear of the physics body, so they stop bullets themselves)
		p.CanQuery = p.Name == "SirenRed" or p.Name == "SirenBlue" or string.sub(p.Name, 1, 5) == "Wheel"
		p.CFrame = chassis.CFrame * source.CFrame
		if p.Name == "Body" then
			p.Color = color
			-- (what goes on it later is measured from the chassis: Shared/Looks)
			p:SetAttribute("Centre", p.CFrame:Inverse() * chassis.CFrame)
		end
		if isWheelPart(p.Name) then
			-- car wheels are named ...FL / FR / RL / RR; the plane's are GearWheelN (nose), L and R
			local front = if string.sub(p.Name, 1, 9) == "GearWheel"
				then p.Name == "GearWheelN"
				else string.find(p.Name, "F", 6, true) ~= nil
			-- a hubcap and its nut roll with their tire (HubcapFL, HubcapNutFL with WheelFL), not at
			-- their own smaller radius
			local tire = if string.sub(p.Name, 1, 6) == "Hubcap"
				then template:FindFirstChild("Wheel" .. string.sub(p.Name, -2)) :: BasePart?
				-- (a motorcycle's wheels are WheelF and WheelR, each with its rim: WheelFRim)
				elseif string.sub(p.Name, 7) == "Rim" then template:FindFirstChild(string.sub(p.Name, 1, 6)) :: BasePart?
				else nil
			local radius = (tire or source).Size.Y / 2
			local pivot = source:GetAttribute("Pivot")
			wheelMotor(chassis, p, source.CFrame, front, radius, if typeof(pivot) == "Vector3" then pivot else nil)
		elseif p.Name == "Propeller" then
			local pivot = source:GetAttribute("Pivot")
			propellerMotor(chassis, p, source.CFrame, if typeof(pivot) == "Vector3" then pivot else Vector3.zero)
		else
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = chassis
			weld.Part1 = p
			weld.Parent = p
		end
		p.Parent = model
		-- cars light their right lamp; the boat and plane have a single one
		if p.Name == "HeadlightR" or p.Name == "Headlight" then
			addHeadlightBeam(p)
		elseif p.Name == "SirenRed" or p.Name == "SirenBlue" then
			addSirenLight(p)
		end
	end
end

local function weldedPart(model: Model, chassis: BasePart, props: { [string]: any }): Part
	local p = Instance.new("Part")
	if props.Shape then
		p.Shape = props.Shape
	end
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Massless = true
	p.CanCollide = false
	p.CanTouch = false
	for key, value in props do
		(p :: any)[key] = value
	end
	local offset = props.CFrame or CFrame.new()
	p.CFrame = chassis.CFrame * offset
	if isWheelPart(p.Name) then
		wheelMotor(chassis, p, offset, offset.Position.Z < 0, p.Size.Y / 2)
	else
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = chassis
		weld.Part1 = p
		weld.Parent = p
	end
	p.Parent = model
	return p
end

-- The parts every vehicle has: the model, its chassis (the PrimaryPart), a driver VehicleSeat
-- and a passenger Seat at the given offsets, and the CargoCrate (hidden until loaded).
local function frame(vehicleType: string, cframe: CFrame, chassisColor: Color3, seats: { CFrame }, crate: CFrame): (Model, Part)
	local tuning = Config.Vehicles.Types[vehicleType]
	local model = Instance.new("Model")
	model.Name = vehicleType
	model:SetAttribute("VehicleType", vehicleType)
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = tuning.Size
	chassis.CFrame = cframe
	chassis.Color = chassisColor
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.2, 0, 1, 1)
	chassis.CollisionGroup = "Vehicles"
	chassis.Parent = model
	model.PrimaryPart = chassis
	for i, offset in seats do
		local seat: BasePart = if i == 1 then Instance.new("VehicleSeat") else Instance.new("Seat")
		seat.Name = if i == 1 then "DriverSeat" else "PassengerSeat"
		seat.Size = Vector3.new(2, 0.4, 2)
		seat.CFrame = chassis.CFrame * offset
		seat.Transparency = 1
		seat.CanCollide = false
		seat.CanTouch = false
		seat.Massless = true
		if seat:IsA("VehicleSeat") then
			seat.HeadsUpDisplay = false
			seat.MaxSpeed = 0
			seat.Torque = 0
		end
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = chassis
		weld.Part1 = seat
		weld.Parent = seat
		seat.Parent = model
	end
	weldedPart(model, chassis, {
		Name = "CargoCrate",
		Size = Vector3.new(3.4, 2.2, 3),
		CFrame = crate,
		Color = Palette.Wood,
		Transparency = 1,
	})
	return model, chassis
end

local HULL_WHITE = Color3.fromRGB(240, 238, 230)

-- v0.4 Captain's boat: a white hull with a raked bow, a stripe in the owner's color, a console
-- and windshield, and an outboard at the stern. The crate rides on the aft deck.
local function buildBoat(color: Color3, cframe: CFrame): Model
	local size: Vector3 = Config.Vehicles.Types.Boat.Size
	local half = size / 2
	local model, chassis = frame("Boat", cframe, HULL_WHITE, {
		CFrame.new(-1.3, half.Y + 0.2, -1),
		CFrame.new(1.3, half.Y + 0.2, -1),
	}, CFrame.new(0, half.Y + 1.1, half.Z - 4))
	local template = meshTemplate("Boat")
	-- the bow: a wedge turned over, so the bottom rises to the point
	local bow = Instance.new("WedgePart")
	bow.Name = "Bow"
	bow.Size = Vector3.new(size.X, size.Y, 6)
	bow.Color = HULL_WHITE
	bow.Material = Enum.Material.SmoothPlastic
	bow.CanCollide = true
	bow.CollisionGroup = "Vehicles"
	bow.Massless = true
	bow.CFrame = chassis.CFrame * CFrame.new(0, 0, -half.Z - 3) * CFrame.Angles(0, 0, math.pi)
	local bowWeld = Instance.new("WeldConstraint")
	bowWeld.Part0 = chassis
	bowWeld.Part1 = bow
	bowWeld.Parent = bow
	bow.Parent = model
	if template then
		-- the speedboat mesh (hull, console, outboard with a spinning propeller); the chassis and
		-- the bow wedge stay as its invisible collision
		bow.Transparency = 1
		applyMeshes(model, chassis, template, color)
		CarFactory.setHeadlights(model, false)
		return model
	end
	for _, x in { -1, 1 } do
		weldedPart(model, chassis, {
			Name = "Stripe",
			Size = Vector3.new(0.2, 0.7, size.Z - 1),
			CFrame = CFrame.new(x * (half.X + 0.05), half.Y - 0.6, 0.5),
			Color = color,
		})
		weldedPart(model, chassis, {
			Name = "Gunwale",
			Size = Vector3.new(0.5, 0.6, size.Z - 2),
			CFrame = CFrame.new(x * (half.X - 0.25), half.Y + 0.3, 0.5),
			Color = color:Lerp(Color3.new(1, 1, 1), 0.2),
		})
	end
	weldedPart(model, chassis, {
		Name = "Console",
		Size = Vector3.new(size.X - 2, 1.4, 1.6),
		CFrame = CFrame.new(0, half.Y + 0.7, -3.2),
		Color = color,
	})
	weldedPart(model, chassis, {
		Name = "Windows",
		Size = Vector3.new(size.X - 2, 1.4, 0.25),
		CFrame = CFrame.new(0, half.Y + 2, -3.7) * CFrame.Angles(math.rad(-25), 0, 0),
		Color = Palette.Glass,
		Transparency = 0.35,
	})
	weldedPart(model, chassis, {
		Name = "Outboard",
		Size = Vector3.new(1.6, 3, 1.6),
		CFrame = CFrame.new(0, half.Y - 0.3, half.Z + 0.8),
		Color = TIRE,
	})
	weldedPart(model, chassis, {
		Name = "OutboardCowl",
		Size = Vector3.new(1.8, 1.2, 2),
		CFrame = CFrame.new(0, half.Y + 1.4, half.Z + 0.8),
		Color = color,
	})
	local lamp = weldedPart(model, chassis, {
		Name = "Headlight",
		Size = Vector3.new(1, 0.5, 0.3),
		CFrame = CFrame.new(0, half.Y + 1.5, -3.9),
		Color = Color3.fromRGB(255, 244, 214),
		Material = Enum.Material.Neon,
	})
	addHeadlightBeam(lamp)
	CarFactory.setHeadlights(model, false)
	return model
end

-- The plane's two cockpit seats, one behind the other down the middle (the fuselage is too
-- narrow for two abreast): the pilot in front, a passenger behind.
local PLANE_SEATS_Z = { -6, -2.5 }

-- A seat you can see through the canopy (cushion and backrest) under each of the plane's seats.
local function planeSeats(model: Model, chassis: BasePart, seatY: number)
	for _, z in PLANE_SEATS_Z do
		weldedPart(model, chassis, {
			Name = "SeatCushion",
			Size = Vector3.new(1.8, 0.45, 1.8),
			CFrame = CFrame.new(0, seatY - 0.42, z + 0.1),
			Color = Color3.fromRGB(58, 52, 48),
		})
		weldedPart(model, chassis, {
			Name = "SeatBack",
			Size = Vector3.new(1.8, 2.2, 0.35),
			CFrame = CFrame.new(0, seatY + 0.7, z + 1.15) * CFrame.Angles(math.rad(-12), 0, 0),
			Color = Color3.fromRGB(58, 52, 48),
		})
	end
end

-- v0.4 Kingpin's plane: a fuselage in the owner's color with a canopy, wings, a tail and a
-- propeller, on fixed gear (visual: the plane rides on raycasts like a car). Two seats in the
-- cockpit, one behind the other; the crate rides in the cabin behind them.
local function buildPlane(color: Color3, cframe: CFrame): Model
	local tuning = Config.Vehicles.Types.Plane
	local size: Vector3 = tuning.Size
	local half = size / 2
	local seatY = half.Y - 2.2
	local model, chassis = frame("Plane", cframe, color, {
		CFrame.new(0, seatY, PLANE_SEATS_Z[1]),
		CFrame.new(0, seatY, PLANE_SEATS_Z[2]),
	}, CFrame.new(0, -half.Y + 1.6, 4))
	planeSeats(model, chassis, seatY)
	local template = meshTemplate("Plane")
	if template then
		-- the bush-plane mesh (fuselage, wing, tail, spinning propeller and gear wheels); the
		-- chassis stays as its invisible collision
		applyMeshes(model, chassis, template, color)
		CarFactory.setHeadlights(model, false)
		return model
	end
	local light = color:Lerp(Color3.new(1, 1, 1), 0.55)
	weldedPart(model, chassis, {
		Name = "Windows",
		Size = Vector3.new(size.X - 1.4, 2, 9),
		CFrame = CFrame.new(0, half.Y + 0.7, -4.5),
		Color = Palette.Glass,
		Transparency = 0.3,
		Reflectance = 0.2,
	})
	weldedPart(model, chassis, {
		Name = "Nose",
		Size = Vector3.new(size.X - 0.6, size.Y - 0.6, 3),
		CFrame = CFrame.new(0, -0.1, -half.Z - 1.3),
		Color = light,
	})
	weldedPart(model, chassis, {
		Name = "Spinner",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2, 2, 2),
		CFrame = CFrame.new(0, -0.1, -half.Z - 3),
		Color = Color3.fromRGB(220, 60, 60),
	})
	weldedPart(model, chassis, {
		Name = "Propeller",
		Size = Vector3.new(0.4, 9, 0.8),
		CFrame = CFrame.new(0, -0.1, -half.Z - 3.4) * CFrame.Angles(0, 0, math.rad(20)),
		Color = TRIM,
	})
	weldedPart(model, chassis, {
		Name = "Wing",
		Size = Vector3.new(46, 0.8, 8),
		CFrame = CFrame.new(0, half.Y - 0.6, -3),
		Color = light,
	})
	for _, x in { -1, 1 } do
		weldedPart(model, chassis, {
			Name = "WingTip",
			Size = Vector3.new(2.5, 0.85, 8.05),
			CFrame = CFrame.new(x * 22, half.Y - 0.6, -3),
			Color = color,
		})
	end
	weldedPart(model, chassis, {
		Name = "Stabilizer",
		Size = Vector3.new(16, 0.5, 4.5),
		CFrame = CFrame.new(0, half.Y - 0.8, half.Z - 2.5),
		Color = light,
	})
	weldedPart(model, chassis, {
		Name = "TailFin",
		Size = Vector3.new(0.6, 6, 5),
		CFrame = CFrame.new(0, half.Y + 2.8, half.Z - 2.6),
		Color = color,
	})
	-- fixed gear: the nose wheel and two mains under the wings
	local gearY = -half.Y - tuning.RideHeight + 1
	for _, spot in { Vector3.new(0, gearY, -half.Z + 3), Vector3.new(-4, gearY, -2), Vector3.new(4, gearY, -2) } do
		weldedPart(model, chassis, {
			Name = "GearStrut",
			Size = Vector3.new(0.4, tuning.RideHeight, 0.4),
			CFrame = CFrame.new(spot.X, -half.Y - tuning.RideHeight / 2 + 0.6, spot.Z),
			Color = TRIM,
		})
		weldedPart(model, chassis, {
			Name = "GearWheel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9, 2, 2),
			CFrame = CFrame.new(spot),
			Color = TIRE,
		})
	end
	CarFactory.setHeadlights(model, false)
	return model
end

-- Where a motorcycle's rider and passenger hold on and put their feet, from the middle of its body
-- (BikeService reaches their hands and feet to these).
CarFactory.BikeHolds = {
	Driver = { LeftHand = Vector3.new(-1.25, 1.75, -1.75), RightHand = Vector3.new(1.25, 1.75, -1.75), LeftFoot = Vector3.new(-0.95, -1.15, -0.5), RightFoot = Vector3.new(0.95, -1.15, -0.5) },
	Passenger = { LeftHand = Vector3.new(-0.6, 1.1, 0.7), RightHand = Vector3.new(0.6, 1.1, 0.7), LeftFoot = Vector3.new(-0.95, -0.95, 1.7), RightFoot = Vector3.new(0.95, -0.95, 1.7) },
}

-- A motorcycle: a thin body on two wheels. Everything you see, and whoever's on it, hangs off "Lean",
-- which tips it into its turns about where the tires meet the road (CarEffectsController); the body
-- the physics moves stays upright.
local function buildBike(vehicleType: string, color: Color3, cframe: CFrame): Model
	local tuning: any = Config.Vehicles.Types[vehicleType]
	local size: Vector3 = tuning.Size
	local half = size / 2
	local model, chassis = frame(vehicleType, cframe, color, {
		CFrame.new(0, half.Y - 0.25, 0.55),
		CFrame.new(0, half.Y + 0.1, 2.35),
	}, CFrame.new(0, half.Y + 1, half.Z - 0.5))
	chassis.Transparency = 1
	local road = CFrame.new(0, -half.Y - tuning.RideHeight, 0)
	local lean = Instance.new("Part")
	lean.Name = "Lean"
	lean.Size = Vector3.new(0.4, 0.4, 0.4)
	lean.CFrame = chassis.CFrame
	lean.Transparency = 1
	lean.Massless = true
	lean.CanCollide, lean.CanTouch, lean.CanQuery = false, false, false
	local motor = Instance.new("Motor6D")
	motor.Name = "LeanMotor"
	motor.Part0, motor.Part1 = chassis, lean
	motor.C0, motor.C1 = road, road
	motor.Parent = lean
	lean.Parent = model
	for _, part in model:GetChildren() do
		local weld = part:FindFirstChildOfClass("WeldConstraint")
		if weld then
			weld.Part0 = lean
		end
	end
	local crate = model:FindFirstChild("CargoCrate") :: BasePart
	crate.Size = Vector3.new(1.9, 1.3, 1.5)
	for who, holds in CarFactory.BikeHolds do
		for limb, at in holds do
			local hold = Instance.new("Attachment")
			hold.Name = who .. limb
			hold.Position = at
			hold.Parent = lean
		end
	end

	local template = meshTemplate(vehicleType)
	if template then
		applyMeshes(model, lean, template, color)
	else
		local dark = Color3.fromRGB(48, 50, 58)
		local wheelY = -half.Y - tuning.RideHeight + tuning.WheelRadius
		local inset = half.Z - tuning.WheelInset
		for name, z in { WheelF = -inset, WheelR = inset } do
			for _, p in { { name, 0.7, 2, TIRE }, { name .. "Rim", 0.76, 1.25, Color3.fromRGB(196, 198, 204) } } do
				local wheel = weldedPart(model, lean, { Name = p[1], Shape = Enum.PartType.Cylinder, Size = Vector3.new(p[2], tuning.WheelRadius * p[3], tuning.WheelRadius * p[3]), CFrame = CFrame.new(0, wheelY, z), Color = p[4] })
				-- (its front is told by name, and its rim turns with it)
				local hub = wheel:FindFirstChildOfClass("Motor6D") :: Motor6D
				hub:SetAttribute("Front", name == "WheelF")
				hub:SetAttribute("Radius", tuning.WheelRadius)
			end
		end
		weldedPart(model, lean, { Name = "Body", Size = Vector3.new(1.3, 1.05, 2.5), CFrame = CFrame.new(0, 0.55, -0.95) * CFrame.Angles(math.rad(6), 0, 0), Color = color })
		weldedPart(model, lean, { Name = "Engine", Size = Vector3.new(1.25, 1.2, 1.9), CFrame = CFrame.new(0, -0.6, -0.2), Color = dark })
		weldedPart(model, lean, { Name = "Saddle", Size = Vector3.new(1.15, 0.4, 3.2), CFrame = CFrame.new(0, 0.55, 1.75) * CFrame.Angles(math.rad(5), 0, 0), Color = Color3.fromRGB(58, 44, 40) })
		for _, x in { -0.5, 0.5 } do
			weldedPart(model, lean, { Name = "Fork", Size = Vector3.new(0.2, 3, 0.2), CFrame = CFrame.new(x, 0.25, -2.3) * CFrame.Angles(math.rad(22), 0, 0), Color = Color3.fromRGB(196, 198, 204) })
			weldedPart(model, lean, { Name = "Exhaust", Size = Vector3.new(0.3, 0.35, 3), CFrame = CFrame.new(x * 1.5, -0.95, 1.4), Color = Color3.fromRGB(196, 198, 204) })
		end
		weldedPart(model, lean, { Name = "Handlebar", Size = Vector3.new(2.7, 0.2, 0.2), CFrame = CFrame.new(0, 1.65, -1.75), Color = dark })
		local lamp = weldedPart(model, lean, { Name = "Headlight", Size = Vector3.new(0.8, 0.8, 0.3), CFrame = CFrame.new(0, 1.05, -2.45), Color = HEADLIGHT_OFF })
		addHeadlightBeam(lamp)
		weldedPart(model, lean, { Name = "Taillight", Size = Vector3.new(0.8, 0.3, 0.2), CFrame = CFrame.new(0, 0.55, 3.35), Color = Color3.fromRGB(220, 40, 40) })
	end
	CarFactory.setHeadlights(model, false)
	return model
end

-- A still model of a vehicle, for the showroom (client: UI/ShowroomStage): only its looks, anchored,
-- standing on its pivot. Its Body takes the paint; a supercar's AeroWing parts are hidden.
function CarFactory.display(vehicleType: string): Model
	local model = CarFactory.build(vehicleType, Color3.fromRGB(200, 60, 60), CFrame.new())
	model.Name = vehicleType
	local wheels = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 then
			wheels[d.Part1] = d.Part0.CFrame * d.C0 * d.C1:Inverse()
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if wheels[d] then
				d.CFrame = wheels[d]
			end
			-- (the wing and the liveries are hidden until they're picked)
			local hidden = string.sub(d.Name, 1, 8) == "AeroWing" or string.sub(d.Name, 1, 6) == "Livery"
			if d.Transparency >= 1 and not hidden then
				d:SetAttribute("Gone", true)
			else
				d.Anchored = true
				d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
				d.CollisionGroup = "Default"
			end
		end
	end
	for _, d in model:GetDescendants() do
		if d.Parent and (d:GetAttribute("Gone") or d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("WeldConstraint") or d:IsA("Light") or d:IsA("Attachment") or d:IsA("Sound")) then
			d:Destroy()
		end
	end
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local half = p.ExtentsSize / 2
			low, high = low:Min(p.Position - half), high:Max(p.Position + half)
		end
	end
	model.PrimaryPart = nil
	model.WorldPivot = CFrame.new((low.X + high.X) / 2, low.Y, (low.Z + high.Z) / 2)
	model:SetAttribute("Extents", high - low)
	return model
end

-- v0.10 Shows or hides a supercar's rear wing (parts named AeroWing...), for the aero kit.
function CarFactory.setAero(model: Model, fitted: boolean)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and string.sub(p.Name, 1, 8) == "AeroWing" then
			p.Transparency = if fitted then 0 else 1
		end
	end
end

function CarFactory.build(vehicleType: string, color: Color3, cframe: CFrame): Model
	local tuning = Config.Vehicles.Types[vehicleType]
	assert(tuning, `unknown vehicle type {vehicleType}`)
	if tuning.Kind == "boat" then
		return buildBoat(color, cframe)
	elseif tuning.Kind == "plane" then
		return buildPlane(color, cframe)
	elseif tuning.Class == "bike" then
		return buildBike(vehicleType, color, cframe)
	end
	local size: Vector3 = tuning.Size
	local isVan = vehicleType == "Van"
	local isPolice = vehicleType == "Police"

	local model = Instance.new("Model")
	model.Name = vehicleType
	model:SetAttribute("VehicleType", vehicleType)

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = size
	chassis.CFrame = cframe
	chassis.Color = color
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.2, 0, 1, 1)
	chassis.CollisionGroup = "Vehicles"
	chassis.Parent = model
	model.PrimaryPart = chassis

	local half = size / 2
	-- (v0.10 a supercar says where its low cabin goes)
	local cabinLength = size.Z * (tuning.CabinLength or if isVan then 0.78 else 0.5)
	local cabinOffsetZ = size.Z * (tuning.CabinOffset or if isVan then 0.1 else 0.04)
	local cabinHeight: number = tuning.CabinHeight
	local cabin = weldedPart(model, chassis, {
		Name = "Cabin",
		Size = Vector3.new(size.X - 0.5, cabinHeight, cabinLength),
		CFrame = CFrame.new(0, half.Y + cabinHeight / 2, cabinOffsetZ),
		Color = color,
		CanCollide = true,
		CollisionGroup = "Vehicles",
	})
	weldedPart(model, chassis, {
		Name = "Windows",
		Size = Vector3.new(size.X - 0.3, cabinHeight * 0.55, if isVan then 4 else cabinLength + 0.2),
		CFrame = CFrame.new(
			0,
			half.Y + cabinHeight * 0.55,
			if isVan then cabinOffsetZ - cabinLength / 2 + 1.9 else cabinOffsetZ
		),
		Color = Palette.Glass,
		Reflectance = 0.2,
	})
	weldedPart(model, chassis, {
		Name = "Roof",
		Size = Vector3.new(size.X - 0.2, 0.4, cabinLength + 0.2),
		CFrame = CFrame.new(0, half.Y + cabinHeight + 0.1, cabinOffsetZ),
		Color = color:Lerp(Color3.new(0, 0, 0), 0.15),
	})

	for _, z in { -half.Z - 0.3, half.Z + 0.3 } do
		weldedPart(model, chassis, {
			Name = "Bumper",
			Size = Vector3.new(size.X + 0.2, 0.9, 0.8),
			CFrame = CFrame.new(0, -half.Y + 0.6, z),
			Color = TRIM,
		})
	end
	for _, x in { -1, 1 } do
		local head = weldedPart(model, chassis, {
			Name = "Headlight",
			Size = Vector3.new(1.6, 0.7, 0.3),
			CFrame = CFrame.new(x * (half.X - 1.2), half.Y - 0.6, -half.Z - 0.1),
			Color = Color3.fromRGB(255, 244, 214),
			Material = Enum.Material.Neon,
		})
		if x == 1 then
			addHeadlightBeam(head)
		end
		weldedPart(model, chassis, {
			Name = "Taillight",
			Size = Vector3.new(1.6, 0.7, 0.3),
			CFrame = CFrame.new(x * (half.X - 1.2), half.Y - 0.6, half.Z + 0.1),
			Color = Color3.fromRGB(220, 40, 40),
			Material = Enum.Material.Neon,
		})
	end

	-- wheels (visual only; the raycast suspension holds the car up)
	local radius: number = tuning.WheelRadius
	local wheelY = -half.Y - tuning.RideHeight + radius
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local wheelCf = CFrame.new(x * (half.X - 0.5), wheelY, z * (half.Z - 2.6))
			weldedPart(model, chassis, {
				Name = "Wheel",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.5, radius * 2, radius * 2),
				CFrame = wheelCf,
				Color = TIRE,
			})
			weldedPart(model, chassis, {
				Name = "Hubcap",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.6, radius, radius),
				CFrame = wheelCf,
				Color = Color3.fromRGB(196, 198, 204),
			})
		end
	end

	-- cargo sits on the rear deck (sedan) or in the load bay (van), where cops can spot it through
	-- the windows; the van's crate sits well inside the body so it doesn't poke out the back doors
	weldedPart(model, chassis, {
		Name = "CargoCrate",
		Size = Vector3.new(3.4, 2.2, 3),
		CFrame = if isVan
			then CFrame.new(0, half.Y + 1.1, half.Z - 2.6)
			else CFrame.new(0, half.Y + 1.1, half.Z - 2),
		Color = Palette.Wood,
		Transparency = 1,
	})

	if isPolice then
		weldedPart(model, chassis, {
			Name = "DoorStripe",
			Size = Vector3.new(size.X + 0.1, 1, size.Z * 0.6),
			CFrame = CFrame.new(0, 0.1, 0),
			Color = Palette.PoliceNavy,
		})
		weldedPart(model, chassis, {
			Name = "LightBarBase",
			Size = Vector3.new(4.6, 0.4, 1.2),
			CFrame = CFrame.new(0, half.Y + cabinHeight + 0.5, cabinOffsetZ),
			Color = TRIM,
		})
		for _, x in { -1, 1 } do
			local siren = weldedPart(model, chassis, {
				Name = if x < 0 then "SirenRed" else "SirenBlue",
				Size = Vector3.new(2, 0.6, 1),
				CFrame = CFrame.new(x * 1.1, half.Y + cabinHeight + 0.95, cabinOffsetZ),
				Color = if x < 0 then Palette.SirenRed else Palette.SirenBlue,
				Material = Enum.Material.SmoothPlastic,
			})
			addSirenLight(siren)
		end
	end

	-- Seats sit low in the chassis so a seated R15 character's head (about 3.5 studs above the seat
	-- top) clears the mesh roof, and close enough to the middle that the arms stay inside the glass.
	local seatX, seatY = 1.1, half.Y - 1.3 - (tuning.SeatDrop or 0)
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2, 0.4, 2)
	seat.CFrame = chassis.CFrame * CFrame.new(-seatX, seatY, cabinOffsetZ - 0.5)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanTouch = false
	seat.Massless = true
	seat.HeadsUpDisplay = false
	seat.MaxSpeed = 0
	seat.Torque = 0
	local seatWeld = Instance.new("WeldConstraint")
	seatWeld.Part0 = chassis
	seatWeld.Part1 = seat
	seatWeld.Parent = seat
	seat.Parent = model

	if not isPolice then
		local passenger = Instance.new("Seat")
		passenger.Name = "PassengerSeat"
		passenger.Size = Vector3.new(2, 0.4, 2)
		passenger.CFrame = chassis.CFrame * CFrame.new(seatX, seatY, cabinOffsetZ - 0.5)
		passenger.Transparency = 1
		passenger.CanCollide = false
		passenger.CanTouch = false
		passenger.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = chassis
		weld.Part1 = passenger
		weld.Parent = passenger
		passenger.Parent = model
		-- a van seats two more behind them, ahead of the load bay (Config.Partners.Seats)
		if isVan then
			for _, x in { -seatX, seatX } do
				local rear = Instance.new("Seat")
				rear.Name = "RearSeat"
				rear.Size = Vector3.new(2, 0.4, 2)
				rear.CFrame = chassis.CFrame * CFrame.new(x, seatY, cabinOffsetZ + 2.1)
				rear.Transparency = 1
				rear.CanCollide = false
				rear.CanTouch = false
				rear.Massless = true
				local rearWeld = Instance.new("WeldConstraint")
				rearWeld.Part0 = chassis
				rearWeld.Part1 = rear
				rearWeld.Parent = rear
				rear.Parent = model
			end
		end
	end

	local template = meshTemplate(vehicleType)
	if template then
		applyMeshes(model, chassis, template, color)
	end
	-- v0.10 a supercar's rear wing only shows once the garage has fitted the aero kit
	CarFactory.setAero(model, false)
	-- (no livery until one's picked: Shared/Looks)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and string.sub(p.Name, 1, 6) == "Livery" then
			p.Transparency = 1
			p.CastShadow = false
		end
	end
	-- lights start off: players switch theirs with L, and WorldService turns AI cars' on at night
	CarFactory.setHeadlights(model, false)

	return model
end

-- (before anything clones one: the older models' rims stand out past their tires)
if RunService:IsRunning() then
	local assets = ServerStorage:FindFirstChild("Assets")
	local vehicles = assets and assets:FindFirstChild("Vehicles")
	for _, template in if vehicles then vehicles:GetChildren() else {} do
		Looks.tuck(template)
		Looks.mend(template)
	end
end

return CarFactory
