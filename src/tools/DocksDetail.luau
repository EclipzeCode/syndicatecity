--!nocheck
-- v0.7 What fills the docks and the industrial lots: a freighter at the quay, fishing boats at the
-- piers, container rows, a tank farm, forklifts, trucks, pallets, drums, pipes, light masts, the
-- fish market and so on. Laid out by hand where it's big, then scattered round the lots' edges
-- wherever there's room. Built after everything else in the district and never near a job point,
-- a vendor, a camera, the marina or a pier's entrance (KEEP_CLEAR), so every lane still drives.
--
-- The things themselves are models from art/blender/docks.py (Tools.Meshes).
--
-- MapBuilder passes in its helpers (`kit`).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Meshes = require(script.Parent.Meshes)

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

	-- A thing that's one model, `tints` (if any) giving its colors anew each time.
	local function thing(name: string, size: Vector3, asset: string | { string }, tints: (() -> any)?, light)
		things[name] = {
			size = size,
			make = function(cf)
				Meshes.place(docks, if typeof(asset) == "table" then pick(asset) else asset, cf, { tints = tints and tints(), light = light })
			end,
		}
	end
	local function body(colors)
		return function()
			return { Body = pick(colors) }
		end
	end
	thing("forklift", Vector3.new(7, 8, 13), "Forklift", body({ YELLOW, YELLOW, rgb(222, 112, 52) }))
	thing("pallets", Vector3.new(6, 6, 6), "Pallets")
	thing("goods", Vector3.new(6, 7, 6), { "GoodsCartons", "GoodsCartons", "GoodsSacks" })
	thing("drums", Vector3.new(9, 5, 9), "Drums", body({ rgb(62, 112, 172), rgb(198, 74, 64), rgb(82, 142, 92), YELLOW }))
	thing("crates", Vector3.new(11, 9, 6), "CratesSmall")
	thing("pipes", Vector3.new(13, 9, 26), "Pipes", body({ STEEL, rgb(156, 96, 64), rgb(64, 132, 142) }))
	thing("reel", Vector3.new(7, 8, 7), "CableReel", body({ DARK, rgb(198, 74, 64), rgb(62, 112, 172) }))
	thing("tires", Vector3.new(8, 5, 8), "Tires")
	thing("barriers", Vector3.new(26, 4, 3), "Barriers")
	thing("dumpster", Vector3.new(13, 6, 7), "Dumpster", body({ rgb(52, 104, 74), rgb(58, 92, 130) }))
	thing("office", Vector3.new(28, 12, 14), "SiteOffice", body({ Palette.PoliceWhite, rgb(222, 192, 142), rgb(152, 192, 172) }))
	thing("truck", Vector3.new(10, 15, 48), "Truck", function()
		return { Body = pick(Palette.Containers), Trailer = pick(Palette.Containers):Lerp(Palette.PoliceWhite, 0.6) }
	end)
	-- (lights reach 60 studs at most, so the mast's is enough for the ground round it)
	thing("lightMast", Vector3.new(6, 44, 6), "LightMast", nil, { 60, 3, rgb(255, 232, 196), true })
	thing("traps", Vector3.new(11, 8, 7), "LobsterTraps")
	thing("rope", Vector3.new(6, 2, 6), "RopeCoil")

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

	-- A round storage tank.
	local function tank(x: number, z: number, across: number, height: number, color: Color3)
		local cf = CFrame.new(x, LOT, z)
		if fits(cf, Vector3.new(across, height, across), 1) then
			Meshes.place(docks, "StorageTank", cf, { tints = { Body = color }, scale = Vector3.new(across / 42, height / 30, across / 42) })
		end
	end

	---------------------------------------------------------------------------------------------
	-- The water's edge
	---------------------------------------------------------------------------------------------

	-- A container ship moored along the quay between the north pier and Pier 4, with a gangway up.
	local function freighter()
		local ship = Instance.new("Model")
		ship.Name = "Freighter"
		-- bow to -Z (north)
		local frame = CFrame.new(COAST_X + 36, WATER, -775)
		local w, deck = 52, 17
		Meshes.place(ship, "Freighter", frame, { name = "Ship", light = { 40, 1.5, rgb(255, 232, 196) } })
		local nameSign = box(ship, frame, "ShipName", Vector3.new(-w / 2 - 0.25, deck - 8.2, -80), Vector3.new(0.2, 4, 40), rgb(34, 58, 92), DECOR)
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
		Meshes.place(ship, "Gangway", CFrame.lookAt((quayPoint + deckPoint) / 2, deckPoint), { scale = Vector3.new(1, 1, (run.Magnitude + 3) / 35) })
		-- mooring lines to the quay
		for _, z in { -890, -850, -680, -650 } do
			local a, b = Vector3.new(COAST_X + 10, WATER + deck, z), Vector3.new(COAST_X - 5, QUAY + 1.4, z + (if z < -775 then -14 else 14))
			part(ship, { Name = "MooringLine", Size = Vector3.new(0.35, 0.35, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b), Color = rgb(206, 180, 124), CanCollide = false, CastShadow = false })
		end
		ship.Parent = docks
	end

	-- A fishing boat tied up, bow to the frame's -Z.
	local function fishingBoat(x: number, z: number, angle: number, color: Color3)
		Meshes.place(docks, "FishingBoat", CFrame.new(x, WATER, z) * CFrame.Angles(0, math.rad(angle), 0), { tints = { Body = color } })
	end

	-- A market stall: a counter of ice and fish under a striped awning, open to -X.
	local function fishStall(x: number, z: number, color: Color3)
		local frame = CFrame.new(x, QUAY, z) * CFrame.Angles(0, math.rad(90), 0)
		if fits(frame, Vector3.new(16, 10, 10), 0.5) then
			Meshes.place(docks, "FishStall", frame, { tints = { Body = color } })
		end
	end

	freighter()
	-- mooring bollards down the quay's edge, tire fenders where boats lie against it (the rest of its
	-- foot is rock: Landscape.harborShore), and lifebuoys on posts
	for z = -1230, 340, 30 do
		local bollard = CFrame.new(COAST_X - 5, QUAY, z)
		if fits(bollard, Vector3.new(2, 2, 2), 1) then
			Meshes.place(docks, "Bollard", bollard * CFrame.Angles(0, math.rad(90), 0))
		end
		if math.abs(z + 330) > 30 and math.abs(z + 330) < 46 then
			Meshes.place(docks, "Fender", CFrame.new(COAST_X + 0.7, -2.4, z))
		end
	end
	for _, z in { -1060, -620, -450, -200, 20, 260 } do
		local post = CFrame.new(COAST_X - 10, QUAY, z)
		if fits(post, Vector3.new(3, 6, 3), 1) then
			Meshes.place(docks, "Lifebuoy", post * CFrame.Angles(0, math.rad(90), 0))
		end
	end

	-- the piers: lamps and clutter along one side (the other stays clear to walk), boats alongside
	for _, z in { -1000, -550, -100 } do
		for x = COAST_X + 30, COAST_X + 250, 55 do
			local cf = CFrame.new(x, QUAY, z - 10)
			if fits(cf, Vector3.new(2, 14, 2), 1) then
				-- (its arm over the planks)
				Meshes.place(docks, "PierLamp", cf * CFrame.Angles(0, math.pi, 0), { light = { 30, 1.25, rgb(255, 220, 170) } })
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
					Meshes.place(docks, "Reefer", CFrame.new(x, LOT + stack * 8.6, z))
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
			Meshes.place(docks, "Locomotive", loco, { tints = { Body = color } })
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
