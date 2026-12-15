--!nocheck
-- v0.7 What fills the docks and the industrial lots: a freighter at the quay, fishing boats at the
-- piers, container rows, a tank farm, forklifts, trucks, pallets, drums, pipes, light masts, the
-- fish market and so on. Laid out by hand where it's big, then scattered round the lots' edges
-- wherever there's room. Built after everything else in the district and never near a job point,
-- a vendor, a camera, the marina or a pier's entrance (KEEP_CLEAR), so every lane still drives.
--
-- MapBuilder passes in its helpers (`kit`).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)

local DocksDetail = {}

local LOT = 0.5 -- the lots' concrete
local QUAY = 1.2 -- the quay and the piers
local WATER = -8
local COAST_X = 3480
local rgb = Color3.fromRGB

local YELLOW = Palette.CraneYellow
local DARK = rgb(46, 50, 58)
local STEEL = rgb(142, 152, 162)

-- { x, z, radius }: ground nothing may stand on
local KEEP_CLEAR = {
	{ 2200, 120, 42 }, -- Rail Yard pickup
	{ 3100, -860, 42 }, -- Cold Storage pickup
	{ 2750, -840, 42 }, -- Warehouse 9 dropoff
	{ 3370, 120, 30 }, -- Container Yard dropoff
	{ 3640, -550, 24 }, -- Pier 4 pickup
	{ 3336, -150, 14 }, -- fish market vendor
	{ 2032, -470, 22 }, -- scrapyard vendor
	{ 3335, -4, 22 }, -- docks gate
	{ 3455, -340, 34 }, -- marina office
	{ 3466, -1000, 18 }, -- the piers' entrances
	{ 3466, -550, 18 },
	{ 3466, -100, 18 },
}

-- The lots, by their road center lines (MapBuilder's IND_X, IND_Z): { x0, z0, x1, z1 } inside the
-- roads, with a little room along the curb.
local LOTS = {
	depot = { 2032, -1118, 2418, -732 },
	apron = { 2032, -668, 2418, -282 },
	warehouse9 = { 2482, -1118, 2868, -282 },
	coldStorage = { 2932, -1118, 3268, -732 },
	containers = { 2932, -668, 3268, -282 },
	railYard = { 2032, -218, 2868, 218 },
	dockside = { 2932, -218, 3268, 218 },
	quayNorth = { 3340, -1240, 3468, -420 },
	quaySouth = { 3340, -270, 3468, 340 },
}

function DocksDetail.build(map: Instance, kit)
	local docks = Instance.new("Folder")
	docks.Name = "DocksDetail"
	-- in the map from the start, so fits() sees what's already been put down
	docks.Parent = map
	local rng = Random.new(6174)
	local part = kit.part

	local function pick(list)
		return list[rng:NextInteger(1, #list)]
	end

	-- A part in a frame: `at` is the middle of its underside.
	local function box(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = frame * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	local function disk(parent: Instance, frame: CFrame, name: string, at: Vector3, height: number, across: number, color: Color3, props)
		local p = {
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(height, across, across),
			CFrame = frame * CFrame.new(at + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
		}
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	-- A cylinder lying along the frame's Z (wheels lie along X: turn the frame).
	local function roller(parent: Instance, cf: CFrame, name: string, length: number, across: number, color: Color3, props)
		local p = { Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(length, across, across), CFrame = cf * CFrame.Angles(0, math.rad(90), 0), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	local DECOR = { CanCollide = false, CastShadow = false }

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { map }

	-- Whether something `size` across can stand at `cf` (its middle, on the ground).
	local function fits(cf: CFrame, size: Vector3, margin: number?): boolean
		local p = cf.Position
		local reach = math.max(size.X, size.Z) / 2
		for _, k in KEEP_CLEAR do
			if Vector2.new(p.X - k[1], p.Z - k[2]).Magnitude < k[3] + reach then
				return false
			end
		end
		local m = margin or 2
		return #workspace:GetPartBoundsInBox(cf * CFrame.new(0, size.Y / 2 + 1, 0), Vector3.new(size.X + m * 2, size.Y, size.Z + m * 2), overlap) == 0
	end

	---------------------------------------------------------------------------------------------
	-- Things. Each takes a frame on the ground and returns nothing; `size` is its footprint.
	---------------------------------------------------------------------------------------------

	local things = {}

	things.forklift = {
		size = Vector3.new(7, 8, 12),
		make = function(cf)
			local m = Instance.new("Model")
			m.Name = "Forklift"
			box(m, cf, "Body", Vector3.new(0, 1, 1.5), Vector3.new(4.6, 2.6, 6), YELLOW)
			box(m, cf, "Counterweight", Vector3.new(0, 1.2, 5), Vector3.new(4.4, 3.2, 1.6), DARK)
			box(m, cf, "Seat", Vector3.new(0, 3.6, 2.2), Vector3.new(2, 1.6, 1.6), DARK)
			for _, x in { -2, 2 } do
				for _, z in { -0.9, 3.6 } do
					box(m, cf, "Post", Vector3.new(x, 3.6, z), Vector3.new(0.3, 4, 0.3), DARK)
				end
				box(m, cf, "Mast", Vector3.new(x * 0.6, 0.6, -2), Vector3.new(0.5, 8, 0.6), DARK)
				box(m, cf, "Fork", Vector3.new(x * 0.5, 0.4, -4.2), Vector3.new(0.7, 0.25, 4), STEEL)
				for _, z in { -0.8, 3.8 } do
					roller(m, cf * CFrame.new(x * 1.1, 1.1, z) * CFrame.Angles(0, math.rad(90), 0), "Wheel", 0.9, 2.2, rgb(34, 34, 38))
				end
			end
			box(m, cf, "Roof", Vector3.new(0, 7.6, 1.4), Vector3.new(4.6, 0.3, 5), YELLOW)
			m.Parent = docks
		end,
	}

	things.pallets = {
		size = Vector3.new(6, 6, 6),
		make = function(cf)
			for i = 0, rng:NextInteger(2, 7) do
				local at = cf * CFrame.Angles(0, math.rad(rng:NextNumber(-6, 6)), 0)
				box(docks, at, "Pallet", Vector3.new(0, i * 0.75, 0), Vector3.new(5, 0.2, 5), Palette.Wood)
				for _, x in { -2, 0, 2 } do
					box(docks, at, "PalletRunner", Vector3.new(x, i * 0.75 + 0.2, 0), Vector3.new(0.5, 0.5, 5), Palette.Trunk, DECOR)
				end
			end
		end,
	}

	things.goods = {
		size = Vector3.new(6, 7, 6),
		make = function(cf)
			box(docks, cf, "Pallet", Vector3.zero, Vector3.new(5.4, 0.6, 5.4), Palette.Wood)
			local wrap = pick({ rgb(196, 178, 148), rgb(176, 196, 206), rgb(206, 190, 160) })
			local high = rng:NextInteger(1, 2)
			for y = 0, high do
				for _, x in { -1.3, 1.3 } do
					for _, z in { -1.3, 1.3 } do
						box(docks, cf, "Carton", Vector3.new(x, 0.6 + y * 2, z), Vector3.new(2.5, 1.95, 2.5), wrap:Lerp(Palette.Trunk, rng:NextNumber(0, 0.2)))
					end
				end
			end
			box(docks, cf, "Strap", Vector3.new(0, 0.6, 0), Vector3.new(5.2, high * 2 + 2, 0.4), DARK, DECOR)
		end,
	}

	things.drums = {
		size = Vector3.new(9, 4, 9),
		make = function(cf)
			local color = pick({ rgb(62, 112, 172), rgb(198, 74, 64), rgb(82, 142, 92), YELLOW })
			for x = -1, 1 do
				for z = -1, 1 do
					if rng:NextNumber() < 0.75 then
						local at = Vector3.new(x * 2.7, 0, z * 2.7)
						disk(docks, cf, "Drum", at, 3.6, 2.4, color)
						disk(docks, cf, "DrumBand", at + Vector3.new(0, 1.6, 0), 0.4, 2.55, color:Lerp(Color3.new(), 0.3), DECOR)
					end
				end
			end
		end,
	}

	things.crates = {
		size = Vector3.new(11, 9, 6),
		make = function(cf)
			kit.crateStack(docks, cf.Position, rng:NextInteger(2, 5))
		end,
	}

	things.pipes = {
		size = Vector3.new(13, 9, 26),
		make = function(cf)
			local color = pick({ STEEL, rgb(156, 96, 64), rgb(64, 132, 142) })
			for layer = 0, 2 do
				for i = 1, 4 - layer do
					roller(docks, cf * CFrame.new((i - (5 - layer) / 2) * 2.8, 1.4 + layer * 2.4, 0), "Pipe", 24, 2.7, color)
				end
			end
			for _, x in { -6, 6 } do
				for _, z in { -8, 8 } do
					box(docks, cf, "PipeStake", Vector3.new(x, 0, z), Vector3.new(0.5, 6, 0.5), DARK)
				end
			end
		end,
	}

	things.reel = {
		size = Vector3.new(7, 8, 7),
		make = function(cf)
			for _, z in { -2, 2 } do
				roller(docks, cf * CFrame.new(0, 3.5, z), "ReelSide", 0.5, 7, Palette.Wood)
			end
			roller(docks, cf * CFrame.new(0, 3.5, 0), "Cable", 3.6, 5, pick({ DARK, rgb(198, 74, 64), rgb(62, 112, 172) }))
		end,
	}

	things.tires = {
		size = Vector3.new(8, 5, 8),
		make = function(cf)
			for _, at in { Vector3.new(-2, 0, -1.6), Vector3.new(2, 0, -1), Vector3.new(0, 0, 2.2) } do
				for i = 0, rng:NextInteger(1, 4) do
					disk(docks, cf, "Tire", at + Vector3.new(0, i * 1.05, 0), 1, 3.6, rgb(38, 38, 42))
				end
				disk(docks, cf, "TireHole", at, 0.2, 2, rgb(20, 20, 22), DECOR)
			end
		end,
	}

	things.barriers = {
		size = Vector3.new(26, 4, 3),
		make = function(cf)
			for i = -1, 1 do
				box(docks, cf, "Barrier", Vector3.new(i * 8.4, 0, 0), Vector3.new(8, 1, 2.6), Palette.Sidewalk)
				box(docks, cf, "Barrier", Vector3.new(i * 8.4, 1, 0), Vector3.new(8, 2, 1.2), if i == 0 then rgb(222, 122, 52) else Palette.Sidewalk)
			end
		end,
	}

	things.dumpster = {
		size = Vector3.new(12, 6, 7),
		make = function(cf)
			local color = pick({ rgb(52, 104, 74), rgb(58, 92, 130) })
			box(docks, cf, "Dumpster", Vector3.new(0, 0.5, 0), Vector3.new(11, 4, 6), color)
			box(docks, cf, "DumpsterLid", Vector3.new(0, 4.5, 0), Vector3.new(11.4, 0.5, 6.4), color:Lerp(Color3.new(), 0.35))
			for _, x in { -4, 0, 4 } do
				box(docks, cf, "DumpsterRib", Vector3.new(x, 0.6, 0), Vector3.new(0.5, 3.8, 6.4), color:Lerp(Color3.new(), 0.2), DECOR)
			end
		end,
	}

	things.office = {
		size = Vector3.new(28, 12, 14),
		make = function(cf)
			local color = pick({ Palette.PoliceWhite, rgb(222, 192, 142), rgb(152, 192, 172) })
			box(docks, cf, "SiteOffice", Vector3.new(0, 1, 1), Vector3.new(26, 9, 10), color)
			box(docks, cf, "SiteOfficeRoof", Vector3.new(0, 10, 1), Vector3.new(27, 0.8, 11), Palette.Roof)
			for _, x in { -11, 0, 11 } do
				box(docks, cf, "Skid", Vector3.new(x, 0, 1), Vector3.new(1.2, 1, 10), DARK)
			end
			for _, x in { -8, 1 } do
				box(docks, cf, "SiteWindow", Vector3.new(x, 4.4, -4.1), Vector3.new(6, 3.4, 0.4), Palette.Glass, { Reflectance = 0.1 })
			end
			box(docks, cf, "SiteDoor", Vector3.new(8.6, 1, -4.1), Vector3.new(3.6, 7, 0.4), rgb(62, 112, 172))
			box(docks, cf, "Step", Vector3.new(8.6, 0, -5.4), Vector3.new(4.6, 0.5, 2.6), STEEL)
			box(docks, cf, "AirCon", Vector3.new(-6, 10.8, 2), Vector3.new(4, 2, 3), STEEL)
		end,
	}

	things.truck = {
		size = Vector3.new(10, 15, 48),
		make = function(cf)
			local color = pick(Palette.Containers)
			-- the tractor, nose to -Z, with a box on its trailer
			box(docks, cf, "Cab", Vector3.new(0, 2.4, -17.5), Vector3.new(8, 8, 6), color)
			box(docks, cf, "Hood", Vector3.new(0, 2.4, -21.8), Vector3.new(7, 4, 3), color)
			box(docks, cf, "Windshield", Vector3.new(0, 6.4, -20.6), Vector3.new(7, 3.2, 0.4), Palette.Glass)
			box(docks, cf, "Bumper", Vector3.new(0, 1.2, -23.4), Vector3.new(8, 1.4, 0.8), STEEL)
			box(docks, cf, "Chassis", Vector3.new(0, 1.8, 0), Vector3.new(4, 0.9, 42), DARK)
			box(docks, cf, "TrailerBox", Vector3.new(0, 3.2, 5), Vector3.new(8.4, 9.6, 34), pick(Palette.Containers):Lerp(Palette.PoliceWhite, 0.5))
			for _, z in { -20, -12, 12, 17 } do
				for _, x in { -3.6, 3.6 } do
					roller(docks, cf * CFrame.new(x, 1.6, z) * CFrame.Angles(0, math.rad(90), 0), "TruckWheel", 1.4, 3.2, rgb(34, 34, 38))
				end
			end
			for _, x in { -4.4, 4.4 } do
				disk(docks, cf, "Exhaust", Vector3.new(x, 3, -14), 9, 0.7, STEEL, DECOR)
			end
		end,
	}

	things.lightMast = {
		size = Vector3.new(6, 44, 6),
		make = function(cf)
			box(docks, cf, "MastFoot", Vector3.zero, Vector3.new(5, 2.4, 5), YELLOW)
			disk(docks, cf, "MastPole", Vector3.new(0, 2.4, 0), 40, 1.4, STEEL)
			box(docks, cf, "MastHead", Vector3.new(0, 42.4, 0), Vector3.new(9, 0.6, 9), DARK)
			local lamps = {}
			for _, x in { -3.4, 3.4 } do
				for _, z in { -3.4, 3.4 } do
					local lamp = box(docks, cf, "MastLamp", Vector3.new(x, 41.7, z), Vector3.new(2.4, 0.7, 2.4), rgb(255, 240, 206), { Material = Enum.Material.Neon, CastShadow = false, CanCollide = false })
					CollectionService:AddTag(lamp, "StreetLight")
					table.insert(lamps, lamp)
				end
			end
			-- (lights reach 60 studs at most, so the mast's is enough for the ground round it)
			local light = Instance.new("SpotLight")
			light.Face = Enum.NormalId.Bottom
			light.Angle = 130
			light.Range = 60
			light.Brightness = 3
			light.Color = rgb(255, 232, 196)
			light.Enabled = false
			light.Parent = lamps[1]
		end,
	}

	things.traps = {
		size = Vector3.new(11, 8, 6),
		make = function(cf)
			for row = 0, 2 do
				for i = -1, 1 do
					if row < 2 or i ~= 1 then
						local at = Vector3.new(i * 3.4, row * 2.2, 0)
						box(docks, cf, "LobsterTrap", at, Vector3.new(3, 2, 4.6), rgb(176, 146, 92))
						for _, z in { -1.4, 0, 1.4 } do
							box(docks, cf, "TrapSlat", at + Vector3.new(0, 0.1, z), Vector3.new(3.15, 1.8, 0.4), rgb(84, 106, 92), DECOR)
						end
					end
				end
			end
			part(docks, { Name = "Float", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8), CFrame = cf * CFrame.new(5.2, 0.9, 2.6), Color = rgb(232, 92, 52) })
		end,
	}

	things.rope = {
		size = Vector3.new(6, 2, 6),
		make = function(cf)
			for i = 0, 2 do
				disk(docks, cf, "RopeCoil", Vector3.new(0, i * 0.5, 0), 0.5, 4.6 - i * 0.4, rgb(206, 180, 124):Lerp(Palette.Trunk, i * 0.12))
			end
			disk(docks, cf, "RopeHole", Vector3.new(0, 1.35, 0), 0.2, 1.8, DARK, DECOR)
		end,
	}

	-- Puts `name` down if there's room. `angle` in degrees.
	local function put(name: string, x: number, z: number, y: number, angle: number?, margin: number?): boolean
		local thing = things[name]
		local cf = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(angle or 0), 0)
		if not fits(cf, thing.size, margin) then
			return false
		end
		thing.make(cf)
		return true
	end

	-- A row of stacked containers along x (or z), leaving out any that don't fit.
	local function containerRow(x: number, z: number, y: number, count: number, alongX: boolean, highest: number)
		for i = 0, count - 1 do
			local at = if alongX then Vector3.new(x + i * 26, y, z) else Vector3.new(x, y, z + i * 26)
			local turn = CFrame.Angles(0, if alongX then math.rad(90) else 0, 0)
			if fits(CFrame.new(at) * turn, Vector3.new(8, 9, 24), 0.5) then
				for stack = 1, rng:NextInteger(1, highest) do
					kit.container(docks, CFrame.new(at + Vector3.new(0, 4.3 + (stack - 1) * 8.6, 0)) * turn)
				end
			end
		end
	end

	-- A round storage tank with a ring, a ladder and a cap.
	local function tank(x: number, z: number, across: number, height: number, color: Color3)
		local cf = CFrame.new(x, LOT, z)
		if not fits(cf, Vector3.new(across, height, across), 1) then
			return
		end
		disk(docks, cf, "Tank", Vector3.zero, height, across, color)
		disk(docks, cf, "TankCap", Vector3.new(0, height, 0), 1.6, across * 0.94, color:Lerp(Color3.new(), 0.15))
		for _, f in { 0.06, 0.5, 0.94 } do
			disk(docks, cf, "TankRing", Vector3.new(0, height * f - 0.4, 0), 0.8, across + 0.6, color:Lerp(Color3.new(), 0.25), DECOR)
		end
		for _, dx in { -0.9, 0.9 } do
			box(docks, cf, "TankLadder", Vector3.new(dx, 0, -across / 2 - 0.5), Vector3.new(0.25, height + 3, 0.25), DARK, DECOR)
		end
		for i = 1, math.floor(height / 3) do
			box(docks, cf, "TankRung", Vector3.new(0, i * 3, -across / 2 - 0.5), Vector3.new(1.8, 0.2, 0.2), DARK, DECOR)
		end
	end

	---------------------------------------------------------------------------------------------
	-- The water's edge
	---------------------------------------------------------------------------------------------

	-- A container ship moored along the quay between the north pier and Pier 4, with a gangway up.
	local function freighter()
		local ship = Instance.new("Model")
		ship.Name = "Freighter"
		local hull, belly = rgb(34, 58, 92), rgb(150, 50, 46)
		-- bow to -Z (north)
		local frame = CFrame.new(COAST_X + 36, WATER, -775)
		local w, deck = 52, 17
		box(ship, frame, "Belly", Vector3.new(0, -9, 14), Vector3.new(w - 1, 11, 264), belly)
		box(ship, frame, "Hull", Vector3.new(0, 2, 14), Vector3.new(w, deck - 2, 264), hull)
		box(ship, frame, "HullStripe", Vector3.new(0, deck - 3, 14), Vector3.new(w + 0.4, 1, 264.4), Palette.PoliceWhite, DECOR)
		-- the bow: two wedges meeting at the stem
		for _, side in { -1, 1 } do
			for _, run in { { -9, 11, belly, 0.5 }, { 2, deck - 2, hull, 0 } } do
				local wedge = Instance.new("WedgePart")
				wedge.Name = "Bow"
				wedge.Anchored = true
				wedge.Material = Enum.Material.SmoothPlastic
				wedge.Color = run[3]
				-- a wedge on its side: thick as half the ship at the back, nothing at the stem
				wedge.Size = Vector3.new(run[2], w / 2 - run[4], 40)
				local up = Vector3.new(side, 0, 0)
				local back = Vector3.new(0, 0, 1)
				wedge.CFrame = frame * CFrame.fromMatrix(Vector3.new(side * (w / 4 - run[4] / 2), run[1] + run[2] / 2, -138), up:Cross(back), up, back)
				wedge.Parent = ship
			end
		end
		-- rails, the bridge at the stern, its funnel and mast
		for _, side in { -1, 1 } do
			box(ship, frame, "ShipRail", Vector3.new(side * (w / 2 - 0.5), deck + 2.6, 14), Vector3.new(0.4, 0.4, 262), Palette.PoliceWhite, DECOR)
			for i = 0, 16 do
				-- (a gap where the gangway comes aboard)
				box(ship, frame, "RailPost", Vector3.new(side * (w / 2 - 0.5), deck, -115 + i * 16), Vector3.new(0.4, 2.8, 0.4), Palette.PoliceWhite, DECOR)
			end
		end
		local bridge = frame * CFrame.new(0, deck, 122)
		box(ship, bridge, "Bridge", Vector3.zero, Vector3.new(44, 26, 26), Palette.PoliceWhite)
		for floor = 0, 2 do
			box(ship, bridge, "BridgeWindows", Vector3.new(0, 5 + floor * 7, 0), Vector3.new(40, 2.4, 26.4), Palette.Glass, DECOR)
		end
		box(ship, bridge, "Wheelhouse", Vector3.new(0, 26, -3), Vector3.new(52, 7, 16), Palette.PoliceWhite)
		box(ship, bridge, "WheelhouseGlass", Vector3.new(0, 28, -3), Vector3.new(50, 3.2, 16.4), Palette.Glass, { Reflectance = 0.15 })
		box(ship, bridge, "WheelhouseRoof", Vector3.new(0, 33, -3), Vector3.new(54, 0.8, 18), belly)
		disk(ship, bridge, "Funnel", Vector3.new(0, 26, 9), 17, 8, belly)
		disk(ship, bridge, "FunnelTop", Vector3.new(0, 41, 9), 2.4, 8.4, DARK)
		box(ship, bridge, "RadarMast", Vector3.new(0, 33.8, -4), Vector3.new(0.8, 12, 0.8), STEEL)
		box(ship, bridge, "Radar", Vector3.new(0, 44, -4), Vector3.new(9, 0.8, 0.8), Palette.PoliceWhite)
		local nameSign = box(ship, frame, "ShipName", Vector3.new(-w / 2 - 0.2, deck - 8, -80), Vector3.new(0.2, 4, 40), hull, DECOR)
		kit.letterSign(nameSign, Enum.NormalId.Left, Vector2.new(800, 80), "MV SALTLINE STAR", Enum.Font.GothamBlack, Palette.PoliceWhite)
		-- cargo: bays of containers across the deck, a walkway left down the quay side
		for bay = 0, 6 do
			for row = 0, 4 do
				for stack = 1, rng:NextInteger(1, 3) do
					kit.container(ship, frame * CFrame.new(-11 + row * 8.2, deck + 4.3 + (stack - 1) * 8.6, -100 + bay * 29))
				end
			end
		end
		-- the gangway: from the quay up to the deck, alongside (it's a walkable slope)
		local quayPoint = Vector3.new(COAST_X - 6, QUAY, -700)
		local deckPoint = Vector3.new(COAST_X + 11, WATER + deck, -728)
		local run = deckPoint - quayPoint
		part(ship, { Name = "Gangway", Size = Vector3.new(6, 0.6, run.Magnitude + 3), CFrame = CFrame.lookAt((quayPoint + deckPoint) / 2, deckPoint) * CFrame.new(0, -0.3, 0), Color = STEEL })
		for _, side in { -1, 1 } do
			part(ship, { Name = "GangwayRail", Size = Vector3.new(0.3, 0.3, run.Magnitude), CFrame = CFrame.lookAt((quayPoint + deckPoint) / 2, deckPoint) * CFrame.new(side * 2.9, 3, 0), Color = YELLOW, CanCollide = false })
		end
		-- mooring lines to the quay
		for _, z in { -890, -850, -680, -650 } do
			local a, b = Vector3.new(COAST_X + 10, WATER + deck, z), Vector3.new(COAST_X - 5, QUAY + 1.4, z + (if z < -775 then -14 else 14))
			part(ship, { Name = "MooringLine", Size = Vector3.new(0.35, 0.35, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b), Color = rgb(206, 180, 124), CanCollide = false, CastShadow = false })
		end
		ship.Parent = docks
	end

	-- A fishing boat tied up, bow to the frame's -Z.
	local function fishingBoat(x: number, z: number, angle: number, color: Color3)
		local boat = Instance.new("Model")
		boat.Name = "FishingBoat"
		local frame = CFrame.new(x, WATER, z) * CFrame.Angles(0, math.rad(angle), 0)
		box(boat, frame, "Hull", Vector3.new(0, -1.6, 3), Vector3.new(11, 5.4, 24), color)
		box(boat, frame, "Gunwale", Vector3.new(0, 3.8, 3), Vector3.new(11.6, 0.6, 24.6), Palette.PoliceWhite)
		box(boat, frame, "BoatDeck", Vector3.new(0, 4.1, 3), Vector3.new(10, 0.4, 23), Palette.Wood)
		for _, side in { -1, 1 } do
			for _, run in { { -1.6, 5.4, color }, { 3.8, 0.6, Palette.PoliceWhite } } do
				local wedge = Instance.new("WedgePart")
				wedge.Name = "Bow"
				wedge.Anchored = true
				wedge.Material = Enum.Material.SmoothPlastic
				wedge.Color = run[3]
				wedge.Size = Vector3.new(run[2], 5.5, 9)
				local up, back = Vector3.new(side, 0, 0), Vector3.new(0, 0, 1)
				wedge.CFrame = frame * CFrame.fromMatrix(Vector3.new(side * 2.75, run[1] + run[2] / 2, -13.5), up:Cross(back), up, back)
				wedge.Parent = boat
			end
		end
		box(boat, frame, "BoatCabin", Vector3.new(0, 4.4, -3), Vector3.new(7.4, 7, 8), Palette.PoliceWhite)
		box(boat, frame, "CabinGlass", Vector3.new(0, 8, -3), Vector3.new(7.7, 2.2, 8.3), Palette.Glass)
		box(boat, frame, "CabinRoof", Vector3.new(0, 11.4, -3), Vector3.new(8.6, 0.6, 9.4), color)
		disk(boat, frame, "BoatMast", Vector3.new(0, 4.4, 4), 18, 0.6, Palette.Trunk)
		part(boat, { Name = "BoatBoom", Size = Vector3.new(0.5, 0.5, 13), CFrame = frame * CFrame.new(0, 14, 9) * CFrame.Angles(math.rad(-28), 0, 0), Color = Palette.Trunk, CanCollide = false })
		box(boat, frame, "Nets", Vector3.new(0, 4.5, 11), Vector3.new(7, 2, 5), rgb(64, 118, 108))
		boat.Parent = docks
	end

	-- A market stall: a counter of ice and fish under a striped awning, open to -X.
	local function fishStall(x: number, z: number, color: Color3)
		local frame = CFrame.new(x, QUAY, z) * CFrame.Angles(0, math.rad(90), 0)
		if not fits(frame, Vector3.new(16, 10, 10), 0.5) then
			return
		end
		box(docks, frame, "StallCounter", Vector3.new(0, 0, -2), Vector3.new(14, 3, 4), Palette.Wood)
		box(docks, frame, "Ice", Vector3.new(0, 3, -2), Vector3.new(13.4, 0.5, 3.6), rgb(214, 236, 244))
		for i = -4, 4 do
			local fish = ({ rgb(126, 152, 172), rgb(232, 140, 112), rgb(168, 178, 186) })[(i + 4) % 3 + 1]
			part(docks, { Name = "Fish", Size = Vector3.new(0.6, 0.35, 2), CFrame = frame * CFrame.new(i * 1.4, 3.65, -2) * CFrame.Angles(0, math.rad(rng:NextNumber(-14, 14)), 0), Color = fish, CanCollide = false, CastShadow = false })
		end
		for _, dx in { -7, 7 } do
			for _, dz in { -4, 4 } do
				box(docks, frame, "StallPost", Vector3.new(dx, 0, dz), Vector3.new(0.5, if dz < 0 then 8 else 10, 0.5), Palette.Trunk)
			end
		end
		for i = 0, 6 do
			part(docks, { Name = "Awning", Size = Vector3.new(2.2, 0.3, 11), CFrame = frame * CFrame.new(-6.6 + i * 2.2, 9.2, -0.4) * CFrame.Angles(math.rad(14), 0, 0), Color = if i % 2 == 0 then color else Palette.PoliceWhite, CanCollide = false })
		end
		box(docks, frame, "FishCrate", Vector3.new(4, 0, 2.6), Vector3.new(4, 2, 3), rgb(62, 112, 172))
	end

	freighter()
	-- mooring bollards and tire fenders down the quay's edge, and lifebuoys on posts
	for z = -1230, 340, 30 do
		local bollard = CFrame.new(COAST_X - 5, QUAY, z)
		if fits(bollard, Vector3.new(2, 2, 2), 1) then
			disk(docks, bollard, "Bollard", Vector3.zero, 1.8, 1.8, DARK)
			disk(docks, bollard, "BollardCap", Vector3.new(0, 1.8, 0), 0.6, 2.6, YELLOW)
		end
		if (z < -950 or z > -600) and math.abs(z + 330) > 30 and math.abs(z + 100) > 16 and math.abs(z + 550) > 16 and math.abs(z + 1000) > 16 then
			part(docks, { Name = "Fender", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 5, 5), CFrame = CFrame.new(COAST_X + 0.7, -2.4, z), Color = rgb(34, 34, 38), CanCollide = false })
		end
	end
	for _, z in { -1060, -620, -450, -200, 20, 260 } do
		local post = CFrame.new(COAST_X - 10, QUAY, z)
		if fits(post, Vector3.new(3, 6, 3), 1) then
			box(docks, post, "BuoyPost", Vector3.zero, Vector3.new(0.6, 6, 0.6), Palette.PoliceWhite)
			roller(docks, post * CFrame.new(0, 4.4, -0.6), "Lifebuoy", 0.6, 3, rgb(232, 92, 52), DECOR)
			roller(docks, post * CFrame.new(0, 4.4, -0.65), "LifebuoyHole", 0.65, 1.5, Palette.PoliceWhite, DECOR)
		end
	end

	-- the piers: lamps and clutter along one side (the other stays clear to walk), boats alongside
	for _, z in { -1000, -550, -100 } do
		for x = COAST_X + 30, COAST_X + 250, 55 do
			local cf = CFrame.new(x, QUAY, z - 10)
			if fits(cf, Vector3.new(2, 14, 2), 1) then
				box(docks, cf, "PierPost", Vector3.zero, Vector3.new(0.7, 11, 0.7), Palette.Trunk)
				local lamp = box(docks, cf, "PierLamp", Vector3.new(0, 11, 0), Vector3.new(1.8, 1.6, 1.8), rgb(255, 232, 180), { Material = Enum.Material.Neon, CastShadow = false })
				local light = Instance.new("PointLight")
				light.Range = 30
				light.Brightness = 1.25
				light.Color = rgb(255, 220, 170)
				light.Enabled = false
				light.Parent = lamp
				CollectionService:AddTag(lamp, "StreetLight")
			end
			put(pick({ "traps", "rope", "rope", "drums", "goods" }), x + 24, z - 6.6, QUAY, 0, 0)
		end
	end
	for _, b in {
		{ 3560, -1026, 90, rgb(62, 112, 172) },
		{ 3690, -974, -90, rgb(198, 74, 64) },
		{ 3580, -524, 90, rgb(82, 142, 92) },
		{ 3710, -576, 90, rgb(222, 172, 62) },
		{ 3600, -126, -90, rgb(64, 132, 142) },
		{ 3670, -74, 90, rgb(62, 112, 172) },
	} do
		fishingBoat(b[1], b[2], b[3], b[4])
	end

	---------------------------------------------------------------------------------------------
	-- The quay
	---------------------------------------------------------------------------------------------

	for i, z in { -250, -228, -206, -184 } do
		fishStall(3392, z, ({ rgb(198, 74, 64), rgb(62, 112, 172), rgb(82, 142, 92), rgb(222, 172, 62) })[i])
	end
	for _, z in { -240, -214, -188, -166 } do
		put(pick({ "traps", "goods" }), 3438, z, QUAY, 90)
	end
	put("office", 3400, -1060, QUAY, 0)
	put("office", 3390, 280, QUAY, 180)
	for _, x in { 3436, 3446, 3456 } do
		containerRow(x, -1210, QUAY, 5, false, 3)
	end
	containerRow(3440, -935, QUAY, 3, false, 2)
	containerRow(3450, -935, QUAY, 3, false, 3)
	containerRow(3362, -990, QUAY, 5, false, 2)
	containerRow(3362, -700, QUAY, 5, false, 3)
	containerRow(3372, -700, QUAY, 5, false, 2)
	containerRow(3440, -510, QUAY, 3, false, 2)
	containerRow(3420, 220, QUAY, 2, true, 3)
	containerRow(3420, 232, QUAY, 2, true, 2)
	for _, z in { -1150, -880, -640, -430, -60, 200, 330 } do
		if not put("lightMast", 3350, z, QUAY) then
			put("lightMast", 3350, z + 18, QUAY)
		end
	end
	put("truck", 3400, -905, QUAY, 0)
	put("truck", 3402, -600, QUAY, 180)
	put("truck", 3400, -470, QUAY, 0)

	---------------------------------------------------------------------------------------------
	-- The lots
	---------------------------------------------------------------------------------------------

	-- the truck depot: more trucks nose out, a dispatch office, containers along the back
	for _, x in { 2080, 2110, 2340, 2370 } do
		put("truck", x, -930, LOT, if x < 2200 then 0 else 180)
	end
	for x = 2170, 2290, 24 do
		put("truck", x, -925, LOT, 180)
	end
	put("office", 2225, -765, LOT, 180)
	containerRow(2050, -1100, LOT, 14, true, 2)
	containerRow(2044, -1070, LOT, 3, false, 2)
	containerRow(2406, -1070, LOT, 3, false, 2)
	put("pipes", 2060, -770, LOT, 90)

	-- the two warehouses' apron: trailers at the doors, container rows across the yard
	for _, x in { 2116, 2140, 2164, 2286, 2310, 2334 } do
		put("truck", x, -462, LOT, 180, 1)
	end
	containerRow(2075, -310, LOT, 12, true, 3)
	containerRow(2075, -322, LOT, 12, true, 2)
	containerRow(2110, -380, LOT, 4, true, 2)
	containerRow(2270, -380, LOT, 4, true, 2)
	put("office", 2225, -420, LOT, 0)

	-- Warehouse 9: a tank farm at the south end and a long container wall down the east side
	local tankColors = { Palette.PoliceWhite, rgb(214, 208, 190), STEEL }
	for i, x in { 2525, 2585, 2645 } do
		tank(x, -345, 42, 30, tankColors[i])
		tank(x, -420, 42, if i == 2 then 38 else 30, tankColors[i % 3 + 1])
	end
	for _, z in { -382 } do
		roller(docks, CFrame.new(2585, LOT + 3, z) * CFrame.Angles(0, math.rad(90), 0), "TankPipe", 170, 1.6, YELLOW)
		for x = 2510, 2660, 30 do
			box(docks, CFrame.new(x, LOT, z), "PipeStand", Vector3.zero, Vector3.new(1, 2.4, 2), DARK)
		end
	end
	containerRow(2856, -1090, LOT, 7, false, 3)
	containerRow(2845, -1090, LOT, 7, false, 2)
	containerRow(2856, -770, LOT, 10, false, 3)
	containerRow(2730, -1100, LOT, 4, true, 2)
	containerRow(2700, -620, LOT, 4, true, 2)
	containerRow(2700, -608, LOT, 4, true, 3)
	put("pipes", 2740, -330, LOT, 90)
	put("pipes", 2740, -350, LOT, 90)
	put("office", 2735, -500, LOT, 90)
	put("truck", 2700, -960, LOT, 90)
	put("truck", 2700, -720, LOT, 90)

	-- Cold Storage: reefers down both sides
	for z = -1090, -770, 26 do
		for _, x in { 2945, 2957 } do
			if fits(CFrame.new(x, LOT, z), Vector3.new(8, 9, 24), 0.5) then
				for stack = 0, rng:NextInteger(0, 1) do
					box(docks, CFrame.new(x, LOT + stack * 8.6, z), "Reefer", Vector3.zero, Vector3.new(8, 8.5, 24), Palette.PoliceWhite)
					box(docks, CFrame.new(x, LOT + stack * 8.6, z - 12.2), "ReeferUnit", Vector3.new(0, 2.5, 0), Vector3.new(6, 5, 0.6), STEEL, DECOR)
				end
			end
		end
	end
	for _, x in { 3060, 3084, 3116, 3140 } do
		put("truck", x, -912, LOT, 180, 0.5)
	end
	containerRow(3256, -1090, LOT, 8, false, 2)
	put("office", 3020, -760, LOT, 180)
	for _, z in { -800, -770 } do
		put("goods", 3150, z, LOT)
		put("goods", 3160, z, LOT)
	end

	-- the container yard: a wall of them round the stacks already there, and a yard crane
	for _, x in { 2944, 2955 } do
		containerRow(x, -650, LOT, 14, false, 3)
	end
	for _, x in { 3245, 3256 } do
		containerRow(x, -650, LOT, 14, false, 3)
	end
	containerRow(2990, -650, LOT, 9, true, 3)
	containerRow(2990, -638, LOT, 9, true, 2)
	containerRow(2990, -300, LOT, 9, true, 3)
	containerRow(2990, -312, LOT, 9, true, 2)

	-- the Rail Yard: a locomotive on each track, a loading shed and stacks on the platform
	for t, z in { -150, -90, -30 } do
		local loco = CFrame.new(2075 + t * 20, LOT + 0.8, z) * CFrame.Angles(0, math.rad(90), 0)
		local color = ({ rgb(198, 74, 64), rgb(62, 112, 172), YELLOW })[t]
		if fits(loco, Vector3.new(9, 12, 36), 0) then
			box(docks, loco, "LocoFrame", Vector3.new(0, 0.8, 0), Vector3.new(9, 1.6, 36), DARK)
			box(docks, loco, "LocoHood", Vector3.new(0, 2.4, -4), Vector3.new(6.4, 7, 26), color)
			box(docks, loco, "LocoCab", Vector3.new(0, 2.4, 12), Vector3.new(9, 10, 8), color)
			box(docks, loco, "LocoGlass", Vector3.new(0, 7.6, 12), Vector3.new(9.3, 2.8, 8.3), Palette.Glass)
			box(docks, loco, "LocoStripe", Vector3.new(0, 4.4, -4), Vector3.new(6.7, 1, 26.3), Palette.PoliceWhite, DECOR)
			disk(docks, loco, "LocoStack", Vector3.new(0, 9.4, -10), 2, 2, DARK)
			for _, wz in { -13, -8, 8, 13 } do
				roller(docks, loco * CFrame.new(0, 0.9, wz) * CFrame.Angles(0, math.rad(90), 0), "LocoWheel", 6.4, 2.6, DARK)
			end
		end
		-- more boxcars down the rest of the track
		containerRow(2360 + t * 30, z, LOT + 1, 12, true, 1)
	end
	if fits(CFrame.new(2480, LOT, 130), Vector3.new(132, 30, 132), 2) then
		kit.warehouse(docks, Vector3.new(2480, LOT, 130), Vector3.new(120, 28, 110), Palette.Industrial[3], Vector3.new(0, 0, -1))
	end
	containerRow(2580, 190, LOT, 8, true, 3)
	containerRow(2580, 178, LOT, 8, true, 2)
	containerRow(2600, 110, LOT, 6, true, 2)
	containerRow(2300, 195, LOT, 4, true, 2)
	containerRow(2300, 60, LOT, 4, true, 2)
	for x = 2640, 2740, 26 do
		put("truck", x, 60, LOT, 0)
	end
	-- sleepers and gravel beside the tracks
	for _, x in { 2060, 2130 } do
		for layer = 0, 2 do
			for i = 0, 4 do
				box(docks, CFrame.new(x, LOT, 30), "Sleeper", Vector3.new(0, layer * 1.1, -6 + i * 3), Vector3.new(16, 1, 1.8), Palette.Trunk)
			end
		end
	end
	for _, p in { { 2300, 20, 4 }, { 2340, 24, 5 }, { 2850, 60, 4 } } do
		if fits(CFrame.new(p[1], LOT, p[2]), Vector3.new(24, 12, 24), 0) then
			kit.rock(docks, Vector3.new(p[1], LOT, p[2]), p[3])
		end
	end

	-- the dockside lot: a second warehouse facing the first across a truck yard, and stacks
	if fits(CFrame.new(3010, LOT, 140), Vector3.new(132, 30, 132), 2) then
		kit.warehouse(docks, Vector3.new(3010, LOT, 140), Vector3.new(120, 34, 110), Palette.Industrial[1], Vector3.new(0, 0, -1))
	end
	for z = 60, 200, 14 do
		containerRow(3130, z, LOT, 4, true, 2)
	end
	for _, x in { 3070, 3100, 3130 } do
		put("truck", x, 26, LOT, 0, 1)
	end
	containerRow(2946, -205, LOT, 7, false, 3)
	containerRow(3256, -205, LOT, 8, false, 3)
	containerRow(2975, -200, LOT, 10, true, 2)

	-- light masts in each lot's corners
	for name, r in LOTS do
		if string.sub(name, 1, 4) ~= "quay" then
			for _, x in { r[1] + 8, (r[1] + r[3]) / 2, r[3] - 8 } do
				for _, z in { r[2] + 8, (r[2] + r[4]) / 2, r[4] - 8 } do
					if rng:NextNumber() < 0.75 then
						put("lightMast", x, z, LOT)
					end
				end
			end
		end
	end
	task.wait()

	-- small things in between, most of them against something or near the edges
	local small = { "forklift", "pallets", "pallets", "goods", "goods", "drums", "crates", "reel", "tires", "barriers", "dumpster", "pipes" }
	local onQuay = { "forklift", "pallets", "goods", "goods", "drums", "crates", "traps", "traps", "rope", "barriers" }
	local scattered = 0
	for _, name in { "depot", "apron", "warehouse9", "coldStorage", "containers", "railYard", "dockside", "quayNorth", "quaySouth" } do
		local r = LOTS[name]
		local quay = string.sub(name, 1, 4) == "quay"
		local area = (r[3] - r[1]) * (r[4] - r[2])
		local want = math.floor(area / (if quay then 2600 else 4200))
		local tries = 0
		while want > 0 and tries < 900 do
			tries += 1
			local x, z = rng:NextNumber(r[1] + 8, r[3] - 8), rng:NextNumber(r[2] + 8, r[4] - 8)
			-- (not standing on the rails)
			if name == "railYard" and z > -165 and z < -15 then
				continue
			end
			if put(pick(if quay then onQuay else small), x, z, if quay then QUAY else LOT, 90 * rng:NextInteger(0, 3) + rng:NextNumber(-8, 8), 3.5) then
				want -= 1
				scattered += 1
			end
		end
		task.wait()
	end
	print(`DocksDetail: {scattered} small things scattered`)
end

return DocksDetail
