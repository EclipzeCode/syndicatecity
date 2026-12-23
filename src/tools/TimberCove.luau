--!nocheck
-- Timber Cove: a lodge village in the woods on the north coast. A loop of
-- dirt road runs around a green with a pond and a campfire; the Grand Lodge stands at the head of it
-- (walk in) and the general store across the road (walk in too). Cabins stand back from the loop, from
-- the lane west to the fire lookout and from the trail down to the pier. Forest fills what's left and
-- carries on around it.
--
-- East of that, where the Gravel Quarry used to be, a second loop runs around a meadow with the
-- woodyard (a contract pickup) and the outfitters' store across from it.
--
-- The roads are ordinary dirt roads in MapBuilder's graph: in from the loop road across the
-- north four times, and from the sawmill road past the lookout. The models are from art/blender/timber.py (Tools.Meshes).
--
-- MapBuilder passes in its helpers (`kit`), and the road helpers (`plan`).

local CollectionService = game:GetService("CollectionService")

local Palette = require(game:GetService("ReplicatedStorage").Shared.Palette)
local Meshes = require(script.Parent.Meshes)

local TimberCove = {}

local rgb = Color3.fromRGB
local BEAM = rgb(92, 62, 46)
local HONEY = rgb(186, 130, 84)
local CREAM = rgb(246, 236, 206)
local WARM = rgb(255, 214, 150)
local GLASS = rgb(150, 196, 214)
local DIRT_TOP = 0.2 -- lots and driveways: a hair under the roads

TimberCove.CENTER = Vector3.new(-1300, 0, -2320)
-- { x0, z0, x1, z1 }: the old woods and hills are cleared off this, and the village's own planted
TimberCove.GROUND = { -1900, -2620, -400, -2050 }
-- where the forest grows: wherever one of these ovals reaches, { x, z, half its width, half its depth },
-- with an edge that wanders and thins out (see `forest`)
local GROVES = {
	{ -1650, -2260, 470, 430 },
	{ -1880, -1990, 300, 260 },
	{ -1270, -2180, 460, 470 },
	{ -1080, -1880, 330, 210 },
	{ -800, -2270, 500, 400 },
	{ -470, -2170, 330, 350 },
	{ -600, -1930, 260, 190 },
}
local FOREST = { -2300, -2680, -60, -1560 } -- all of that, and some

-- the dirt roads' nodes: the loop (T1-T6), the way up to the lodge (T7, T8), the lane west (T9, T10),
-- the trail to the pier (T11); then the east loop (U1-U6) and the way out east (V1)
local NODES = {
	T1 = { -1500, -2160 },
	T2 = { -1535, -2330 },
	T3 = { -1400, -2465 },
	T4 = { -1185, -2465 },
	T5 = { -1060, -2325 },
	T6 = { -1115, -2160 },
	T7 = { -1300, -2160 },
	T8 = { -1300, -2292 },
	T9 = { -1680, -2365 },
	T10 = { -1800, -2300 },
	T11 = { -1185, -2592 },
	U1 = { -800, -2215 },
	U2 = { -925, -2290 },
	U3 = { -905, -2405 },
	U4 = { -760, -2435 },
	U5 = { -620, -2375 },
	U6 = { -640, -2255 },
	V1 = { -480, -2190 },
}
-- nodes of other roads that the village's start from (D3 and D4 are MapBuilder's)
local ENDS = {
	D3 = { -1500, -1950 },
	D4 = { -800, -2100 },
	TS = { -1115, -2032 },
	TV = { -560, -1860 },
	TW = { -1790, -1763 },
}
local LINKS = {
	{ "T1", "T2" },
	{ "T2", "T3" },
	{ "T3", "T4" },
	{ "T4", "T5" },
	{ "T5", "T6" },
	{ "T6", "T7" },
	{ "T7", "T1" },
	{ "T7", "T8" },
	{ "T2", "T9" },
	{ "T9", "T10" },
	{ "T4", "T11" },
	{ "D3", "T1" },
	{ "T5", "U2" },
	{ "D4", "U1" },
	{ "U1", "U2" },
	{ "U2", "U3" },
	{ "U3", "U4" },
	{ "U4", "U5" },
	{ "U5", "U6" },
	{ "U6", "U1" },
	{ "U6", "V1" },
	-- (these three leave a road part way along)
	{ "TS", "T6" },
	{ "TW", "T10" },
	{ "TV", "V1" },
}

function TimberCove.roads(plan)
	for id, at in NODES do
		plan.node(id, at[1], at[2], "Outskirts")
	end
	for _, at in { { "D3", "D4", "TS" }, { "D2", "D3", "TW" }, { "D4", "D5", "TV" } } do
		plan.split(at[1], at[2], at[3], ENDS[at[3]][1], ENDS[at[3]][2], "Outskirts")
	end
	for _, pair in LINKS do
		plan.link(pair[1], pair[2], "dirt", true)
	end
end

-- { model, x, z, facing x, facing z, door's x, how far in front of its middle its drive starts, extras }
-- extras: car = a parked car's color; wood, picnic, fire = props beside it
local HOMES = {
	{ "CabinFamily", -1588, -2236, 0.98, -0.2, 0, 26, { car = rgb(60, 120, 200), wood = true } },
	{ "CabinAFrame", -1508, -2438, 0.71, 0.71, 0, 30, { fire = true } },
	{ "CabinRanch", -1322, -2530, 0, 1, 4, 22, { car = rgb(214, 70, 62), wood = true } },
	{ "CabinFamily", -1238, -2540, 1, 0, 0, 26, { wood = true } },
	{ "CabinAFrame", -1126, -2540, -1, 0, 0, 30, { picnic = true } },
	{ "CabinSmall", -1082, -2430, -0.75, 0.67, 5.4, 19, { wood = true } },
	{ "CabinChalet", -1032, -2228, -0.95, -0.32, 0, 24, { car = rgb(90, 170, 110), picnic = true } },
	{ "CabinChalet", -1210, -2104, 0, -1, 0, 24, { wood = true } },
	{ "CabinSmall", -1598, -2393, -0.235, 0.972, 5.4, 19, { picnic = true } },
	{ "CabinRanch", -1624, -2292, 0.235, -0.972, 4, 22, { car = rgb(240, 180, 50) } },
	{ "CabinAFrame", -1690, -2430, 0.1, 1, 0, 30, { wood = true } },
	{ "CabinFamily", -1766, -2384, 0.476, 0.879, 0, 26, { car = rgb(240, 240, 236), fire = true } },
	{ "CabinSmall", -1716, -2288, -0.476, -0.879, 5.4, 19, { wood = true } },
	-- the east loop, and the road out
	{ "CabinRanch", -958, -2369, 0.985, 0.171, 4, 22, { car = rgb(90, 120, 190), wood = true } },
	{ "CabinFamily", -863, -2465, 0.203, 0.979, 0, 26, { car = rgb(236, 232, 220), picnic = true } },
	{ "CabinChalet", -713, -2467, -0.394, 0.919, 0, 24, { wood = true } },
	{ "CabinAFrame", -638, -2441, -0.394, 0.919, 0, 30, { fire = true } },
	{ "CabinRanch", -585, -2307, -0.986, -0.164, 4, 22, { car = rgb(200, 84, 60), wood = true } },
	{ "CabinFamily", -522, -2261, -0.376, 0.926, 0, 26, { car = rgb(80, 150, 130) } },
	{ "CabinSmall", -569, -2178, 0.376, -0.926, 5.4, 19, { wood = true } },
	{ "CabinChalet", -451, -2106, -0.972, -0.236, 0, 24, { car = rgb(236, 180, 70), picnic = true } },
	{ "CabinAFrame", -560, -2091, 0.972, 0.236, 0, 30, { fire = true } },
	{ "CabinSmall", -477, -2015, -0.972, -0.236, 5.4, 19, { wood = true } },
	{ "CabinFamily", -888, -2210, 0.514, -0.857, 0, 26, { wood = true, picnic = true } },
	{ "CabinSmall", -979, -2259, 0.251, -0.968, 5.4, 19, { wood = true } },
}

-- no trees here: the green, the lodge's front, the store's lot
local OPEN = {
	{ -1470, -2320, -1150, -2174 },
	{ -1390, -2400, -1210, -2280 },
	{ -1440, -2150, -1340, -2080 },
	{ -1456, -2024, -1408, -1976 }, -- the Logging Camp's turnout (JobSites)
	{ -900, -2400, -660, -2262 }, -- the meadow
	{ -205, -2205, -95, -2095 }, -- air drops (JobSites)
	{ -2285, -2435, -2175, -2325 },
}

function TimberCove.build(map: Instance, kit)
	local village = Instance.new("Folder")
	village.Name = "TimberCove"
	local part = kit.part
	local rng = Random.new(4417)

	-- A part in a frame of its own: `at` is the middle of its underside.
	local function box(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = frame * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	-- Flat dirt with its top at DIRT_TOP.
	local function dirt(name: string, frame: CFrame, width: number, depth: number, lift: number?)
		local p = box(village, frame, name, Vector3.new(0, DIRT_TOP - 1 + (lift or 0), 0), Vector3.new(width, 1, depth), Palette.Dirt, { CastShadow = false })
		p:SetAttribute("Surface", "dirt")
		return p
	end
	local function nameplate(parent: Instance, frame: CFrame, at: Vector3, size: Vector2, text: string, back: Color3)
		local board = box(parent, frame, "NameSign", at, Vector3.new(size.X, size.Y, 0.3), back, { CastShadow = false })
		kit.letterSign(board, Enum.NormalId.Front, size * 18, text, Enum.Font.GothamBlack, CREAM, 0.3)
	end
	local function facing(x: number, z: number, fx: number, fz: number, y: number?): CFrame
		local at = Vector3.new(x, y or 0, z)
		return CFrame.lookAt(at, at + Vector3.new(fx, 0, fz))
	end
	-- A glow at a model's flame or lantern, by day and night.
	local function glow(model: Model?, name: string, range: number, brightness: number)
		local p = model and model:FindFirstChild(name)
		if p then
			local light = Instance.new("PointLight")
			light.Range, light.Brightness, light.Color = range, brightness, rgb(255, 170, 90)
			light.Parent = p
		end
	end

	-- A walk-in hall of plain Parts, log-colored, with a shell from Blender around it (as in
	-- JouleJunction.luau): `frame` is the middle of its floor with the door at -Z.
	local function hall(name: string, frame: CFrame, size: Vector3, gap: number, shell: string, lampRange: number): Model
		local model = Instance.new("Model")
		model.Name = name
		local w, h, d = size.X, size.Y, size.Z
		local wall, doorHeight = rgb(206, 160, 112), 10
		box(model, frame, "Floor", Vector3.zero, Vector3.new(w - 0.2, 0.3, d - 0.2), rgb(164, 112, 74), { CastShadow = false })
		for x = -w / 2 + 4, w / 2 - 2, 4 do
			box(model, frame, "FloorSeam", Vector3.new(x, 0.3, 0), Vector3.new(0.12, 0.02, d - 2), BEAM, { CastShadow = false, CanCollide = false })
		end
		box(model, frame, "Wall", Vector3.new(0, 0, d / 2 - 0.5), Vector3.new(w, h, 1), wall)
		for _, side in { -1, 1 } do
			box(model, frame, "Wall", Vector3.new(side * (w / 2 - 0.5), 0, 0), Vector3.new(1, h, d - 2), wall)
			local run = (w - gap) / 2 - 3
			local at = side * (gap / 2 + 0.5 + run / 2)
			box(model, frame, "Wall", Vector3.new(at, 0, -d / 2 + 0.5), Vector3.new(run, 1.6, 1), wall)
			box(model, frame, "Glass", Vector3.new(at, 1.6, -d / 2 + 0.5), Vector3.new(run, doorHeight - 1.6, 0.4), GLASS, { Transparency = 0.6, Reflectance = 0.1, CastShadow = false })
			-- (the camera goes through see-through glass, so it gets a pane of its own to stop at)
			Meshes.unseen(box(model, frame, "CameraPane", Vector3.new(at, 1.6, -d / 2 + 0.5), Vector3.new(run, doorHeight - 1.6, 0.3), GLASS))
			box(model, frame, "Pier", Vector3.new(side * (w / 2 - 1.25), 0, -d / 2 + 0.5), Vector3.new(2.6, h - 0.1, 1.4), BEAM)
			box(model, frame, "DoorPost", Vector3.new(side * (gap / 2 + 0.25), 0, -d / 2 + 0.5), Vector3.new(0.6, doorHeight, 1.2), BEAM)
			-- log courses up the side walls
			for y = 3, h - 2, 3 do
				box(model, frame, "LogLine", Vector3.new(side * (w / 2 - 1.05), y, 0), Vector3.new(0.12, 0.25, d - 2), HONEY:Lerp(BEAM, 0.35), { CastShadow = false, CanCollide = false })
			end
		end
		for y = 3, h - 2, 3 do
			box(model, frame, "LogLine", Vector3.new(0, y, d / 2 - 1.05), Vector3.new(w - 2, 0.25, 0.12), HONEY:Lerp(BEAM, 0.35), { CastShadow = false, CanCollide = false })
		end
		box(model, frame, "Lintel", Vector3.new(0, doorHeight, -d / 2 + 0.5), Vector3.new(w, h - doorHeight, 1), wall)
		box(model, frame, "Roof", Vector3.new(0, h, 0), Vector3.new(w, 1, d), BEAM)
		box(model, frame, "Ceiling", Vector3.new(0, h - 0.2, 0), Vector3.new(w - 2, 0.15, d - 2), rgb(222, 184, 138), { CastShadow = false })
		-- beams across it, and lights between them that are always on
		for z = -d / 2 + 6, d / 2 - 5, 9 do
			box(model, frame, "Beam", Vector3.new(0, h - 1.4, z), Vector3.new(w - 2, 1.2, 1.1), BEAM, { CastShadow = false })
		end
		for _, lx in { -w / 4, w / 4 } do
			for _, lz in { -d / 4, d / 4 } do
				local lamp = box(model, frame, "CeilingLight", Vector3.new(lx, h - 0.55, lz), Vector3.new(3, 0.3, 3), rgb(255, 232, 190), { Material = Enum.Material.Neon, CastShadow = false, CanCollide = false })
				local light = Instance.new("PointLight")
				light.Range, light.Brightness, light.Color = lampRange, 0.4, rgb(255, 222, 176)
				light.Parent = lamp
			end
		end
		local placed = Meshes.place(model, shell, frame, { name = "Shell", light = { 30, 1.1, WARM } })
		if placed then
			kit.nightWindows(placed)
		end
		model.Parent = village
		return model
	end
	-- things = { asset, x, z, degrees, scale, tints }: everything faces -Z
	local function furnish(model: Instance, frame: CFrame, things)
		for _, t in things do
			Meshes.place(model, t[1], frame * CFrame.new(t[2], 0.3, t[3]) * CFrame.Angles(0, math.rad(t[4] or 0), 0), { scale = t[5] and Vector3.one * t[5], tints = t[6] })
		end
	end

	-----------------------------------------------------------------------------------------------
	-- The Grand Lodge and the general store
	-----------------------------------------------------------------------------------------------

	-- rustic tints for furniture that's gilt and velvet in Joule Junction
	local LEATHER = { Cushion = rgb(150, 78, 50), Gold = BEAM, Pillow = rgb(196, 70, 58) }
	local PLAID = { Cushion = rgb(168, 60, 52), Gold = BEAM, Pillow = rgb(236, 220, 188) }
	local TABLE = { Cloth = rgb(178, 66, 58), Cushion = rgb(88, 118, 84), Gold = BEAM, Wood = HONEY }
	local DESK = { Gold = BEAM, Top = rgb(206, 160, 112), Wood = rgb(150, 98, 64), Dark = BEAM }

	local function grandLodge()
		local frame = facing(-1300, -2366, 0, 1, 0.1)
		local lodge = hall("GrandLodge", frame, Vector3.new(56, 18, 48), 14, "TimberLodge", 34)
		nameplate(lodge, frame, Vector3.new(0, 12.5, -47.75), Vector2.new(25.4, 4.2), "TIMBER COVE LODGE", rgb(46, 98, 100))
		glow(Meshes.place(lodge, "StoneHearth", frame * CFrame.new(0, 0.3, 20)), "Flame", 30, 1.2)
		-- a rug by the fire, with seats around it
		box(lodge, frame, "Rug", Vector3.new(0, 0.3, 5), Vector3.new(24, 0.06, 16), rgb(150, 54, 48), { CastShadow = false, CanCollide = false })
		box(lodge, frame, "Rug", Vector3.new(0, 0.34, 5), Vector3.new(21, 0.06, 13), rgb(226, 200, 156), { CastShadow = false, CanCollide = false })
		box(lodge, frame, "Rug", Vector3.new(0, 0.38, 5), Vector3.new(18, 0.06, 10), rgb(62, 98, 84), { CastShadow = false, CanCollide = false })
		furnish(lodge, frame, {
			{ "SofaLong", 0, -2, 180, 1, LEATHER },
			{ "Armchair", -9.5, 6, -90, 1, PLAID },
			{ "Armchair", 9.5, 6, 90, 1, PLAID },
			{ "ReceptionDesk", 21.5, -4, 90, 0.85, DESK },
			{ "Bookshelf", -26, 14, -90, 1, { Gold = BEAM } },
			{ "Bookshelf", -26, 5, -90, 1, { Gold = BEAM } },
			{ "Bookshelf", 14, 22.4, 0, 1, { Gold = BEAM } },
			{ "Bookshelf", -14, 22.4, 0, 1, { Gold = BEAM } },
			{ "DiningTable", -19, -11, 0, 1, TABLE },
			{ "PottedPlant", -25, -21, 0, 0.8 },
			{ "PottedPlant", 25, -21, 0, 0.8 },
			{ "PottedPlant", 25, 20, 0, 0.8 },
		})
		for _, x in { -14, 14 } do
			Meshes.place(lodge, "Chandelier", frame * CFrame.new(x, 17, 2), { tints = { Gold = BEAM, Glass = rgb(236, 214, 170) } })
		end
		-- the forecourt, at the head of the way up, and what stands on the porch
		dirt("Lot", CFrame.new(-1300, 0, -2297), 118, 34)
		for _, x in { -46, 46 } do
			for _, dx in { -9, 9 } do
				Meshes.place(lodge, "DeckChair", frame * CFrame.new(x + dx, 0, -22.5), { tints = { Paint = if dx < 0 then rgb(206, 88, 70) else rgb(70, 128, 120) } })
			end
		end
		for _, x in { -19, 19 } do
			Meshes.place(lodge, "PottedPlant", frame * CFrame.new(x, 0.2, -30), { scale = Vector3.one * 0.9 })
		end
		kit.displayCar(village, facing(-1344, -2296, 0, -1, DIRT_TOP), rgb(90, 110, 88), "Van")
		kit.displayCar(village, facing(-1330, -2296, 0, -1, DIRT_TOP), rgb(170, 60, 52), "Sedan")
	end

	local function store()
		local frame = facing(-1392, -2114, 0, -1, 0.1)
		local shop = hall("GeneralStore", frame, Vector3.new(44, 13, 30), 10, "TimberStore", 28)
		nameplate(shop, frame, Vector3.new(0, 15.5, -25.75), Vector2.new(25, 4.6), "COVE GENERAL STORE", rgb(48, 80, 104))
		furnish(shop, frame, {
			{ "StoreShelf", -20.3, -5, -90 },
			{ "StoreShelf", -20.3, 5.5, -90 },
			{ "StoreShelf", -11, 13.2, 0 },
			{ "StoreShelf", 0, 13.2, 0 },
			{ "StoreShelf", 11, 13.2, 0 },
			{ "StoreShelf", -8, 2.2, 0 },
			{ "StoreShelf", -8, -0.4, 180 },
			{ "ReceptionDesk", 16.5, 1, 90, 0.75, DESK },
			{ "GoodsSacks", 18, -10.5, 20, 0.8 },
			{ "GoodsCartons", -18.5, -11.8, 0, 0.7 },
		})
		-- its lot, off the road
		dirt("Lot", CFrame.new(-1392, 0, -2141), 70, 14)
	end

	-- The outfitters, facing the meadow from across the road.
	local function outfitters()
		local frame = facing(-709, -2190, -0.243, -0.97, 0.1)
		local shop = hall("Outfitters", frame, Vector3.new(44, 13, 30), 10, "TimberStore", 28)
		nameplate(shop, frame, Vector3.new(0, 15.5, -25.75), Vector2.new(25, 4.6), "COVE OUTFITTERS", rgb(46, 98, 72))
		furnish(shop, frame, {
			{ "CanoeRack", 0, 11, 0, 0.8 },
			{ "StoreShelf", -20.3, -5, -90 },
			{ "StoreShelf", -20.3, 5.5, -90 },
			{ "StoreShelf", -8, 2, 0 },
			{ "ReceptionDesk", 16.5, 1, 90, 0.75, DESK },
			{ "GoodsSacks", 18, -10.5, 20, 0.8 },
			{ "GoodsCartons", -18.5, -11.8, 0, 0.7 },
		})
		dirt("Lot", frame * CFrame.new(0, -0.1, -27), 70, 14)
		Meshes.place(village, "CanoeRack", frame * CFrame.new(-34, -0.1, -6) * CFrame.Angles(0, math.rad(90), 0))
	end

	-----------------------------------------------------------------------------------------------
	-- The cabins, each with a dirt drive to the road
	-----------------------------------------------------------------------------------------------

	-- (it runs on under the road's edge)
	local function drive(from: Vector3, dir: Vector3, width: number)
		local reach = 0
		while reach < 90 and kit.offRoads(from + dir * reach, -3) do
			reach += 1
		end
		dirt("Driveway", CFrame.lookAt(from + dir * (reach / 2 + 4), from + dir * (reach + 8)), width, reach + 8, -0.04)
		return reach
	end

	local function homes()
		for i, h in HOMES do
			local frame = facing(h[2], h[3], h[4], h[5])
			local cabin = Meshes.place(village, h[1], frame, { light = { 22, 1, WARM } })
			if not cabin then
				continue
			end
			kit.nightWindows(cabin)
			local extras = h[8]
			-- (a model's +X is on the left of somebody facing it, where `door` counts from)
			local start = frame * CFrame.new(-h[6], 0, -h[7])
			local reach = drive(start.Position, frame.LookVector, 10)
			if extras.car then
				-- a bay beside the drive, with a car in it: nose in, or along the front of the house where
				-- the road's too near for that (`room`: from the steps to its edge)
				local room = reach - 3
				local bay = start * CFrame.new(-13, 0, -11)
				if room < 21 then
					bay = start * CFrame.new(-16, 0, -room / 2 + 0.5) * CFrame.Angles(0, math.rad(90), 0)
				end
				dirt("Driveway", bay, if room < 21 then room else 18, 20, -0.06)
				kit.displayCar(village, bay * CFrame.new(-1, DIRT_TOP, 0) * CFrame.Angles(0, if i % 2 == 0 then math.pi else 0, 0), extras.car, if i % 4 == 0 then "Van" else "Sedan")
			end
			if extras.wood then
				Meshes.place(village, "WoodPile", frame * CFrame.new(8, 0, 26) * CFrame.Angles(0, math.pi, 0))
				Meshes.place(village, "Stump", frame * CFrame.new(-3, 0, 28))
			end
			if extras.picnic then
				Meshes.place(village, "PicnicTable", frame * CFrame.new(32, 0, -13) * CFrame.Angles(0, 0.5, 0))
			end
			if extras.fire then
				glow(Meshes.place(village, "CampFire", frame * CFrame.new(33, 0, -8), { scale = Vector3.one * 0.85 }), "Flame", 26, 1.4)
			end
			-- flowers and bushes along the front
			for _, side in { -1, 1 } do
				Meshes.place(village, if (i + side) % 4 < 2 then "FlowersWhite" else "FlowersPurple", start * CFrame.new(side * 8, 0, 1.5) * CFrame.Angles(0, i, 0))
				kit.smallProp(village, "Bush", (start * CFrame.new(side * 14 + (if extras.car and side < 0 then -14 else 0), 0, 4)).Position, 0.7)
			end
			task.wait()
		end
	end

	-----------------------------------------------------------------------------------------------
	-- The green, the gateways, the lookout, the pier
	-----------------------------------------------------------------------------------------------

	local function green()
		-- the pond: two overlapping bowls cut in the ground, with water lying in them
		local terrain = workspace.Terrain
		for _, dx in { -13, 13 } do
			local at = Vector3.new(-1395 + dx, 0, -2240)
			terrain:FillCylinder(CFrame.new(at + Vector3.new(0, -5, 0)), 8, 25, Enum.Material.Sand)
			terrain:FillCylinder(CFrame.new(at + Vector3.new(0, 1, 0)), 8, 21, Enum.Material.Air)
			part(village, {
				Name = "Pond",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.4, 48, 48),
				CFrame = CFrame.new(at + Vector3.new(0, -1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Palette.Water,
				Reflectance = 0.1,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			})
		end
		-- stones and reeds around it
		for i = 0, 25 do
			local a = i / 26 * math.pi * 2
			local p = Vector3.new(-1395 + math.cos(a) * 39, 0, -2240 + math.sin(a) * 26)
			if i % 3 == 0 then
				kit.rock(village, p - Vector3.new(0, 0.5, 0), rng:NextNumber(0.6, 1))
			elseif i % 3 == 1 then
				kit.smallProp(village, "GrassTuft", p, rng:NextNumber(1.1, 1.7))
			else
				Meshes.place(village, if i % 2 == 0 then "Fern" else "FlowersPurple", CFrame.new(p) * CFrame.Angles(0, i, 0))
			end
		end
		Meshes.place(village, "LogBench", facing(-1395, -2206, 0, -1))
		Meshes.place(village, "LogBench", facing(-1350, -2226, -1, -0.2))
		Meshes.place(village, "CanoeRack", facing(-1440, -2204, 0.4, -1))
		-- the campfire and the pavilion, on the other side of the way up
		glow(Meshes.place(village, "CampFire", facing(-1245, -2215, 0, 1)), "Flame", 34, 1.8)
		Meshes.place(village, "TimberPavilion", facing(-1200, -2262, -0.7, 0.7), { light = { 34, 1.2, WARM } })
		for _, p in { { -1222, -2196, 0.3 }, { -1206, -2212, 1.2 }, { -1184, -2202, -0.4 } } do
			Meshes.place(village, "PicnicTable", CFrame.new(p[1], 0, p[2]) * CFrame.Angles(0, p[3], 0))
		end
		-- birches on the grass
		for i, p in { { -1330, -2196 }, { -1272, -2262 }, { -1336, -2268 }, { -1164, -2236 }, { -1452, -2262 }, { -1270, -2190 } } do
			Meshes.place(village, "TreeBirch", CFrame.new(p[1], 0, p[2]) * CFrame.Angles(0, i * 1.9, 0), { scale = Vector3.one * (0.85 + i % 3 * 0.12) })
		end
		-- a rail fence along the road, open at the way up
		for _, run in { { -1474, -1324 }, { -1276, -1142 } } do
			local at = CFrame.new((run[1] + run[2]) / 2, 0, -2179)
			Meshes.run(village, "LogFence", at, run[2] - run[1], 12)
		end
	end

	local function meadow()
		-- the woodyard, off the road down the west side: stacks along the back, room to load in front
		dirt("Lot", CFrame.new(-868, 0, -2345), 78, 48)
		for i = 0, 3 do
			Meshes.place(village, "WoodPile", facing(-884 + i * 13, -2366, 0, 1, DIRT_TOP))
		end
		for i = 0, 2 do
			Meshes.place(village, "WoodPile", facing(-834, -2358 + i * 13, -1, 0, DIRT_TOP))
		end
		Meshes.place(village, "FallenLog", facing(-868, -2325, 0.1, 1, DIRT_TOP))
		for _, p in { { -846, -2327 }, { -852, -2323 } } do
			Meshes.place(village, "Stump", CFrame.new(p[1], DIRT_TOP, p[2]))
		end
		-- the meadow: a pavilion, a campfire, tables, birches and flowers
		Meshes.place(village, "TimberPavilion", facing(-690, -2340, -1, 0.2), { light = { 34, 1.2, WARM } })
		glow(Meshes.place(village, "CampFire", facing(-756, -2375, 0, 1)), "Flame", 34, 1.8)
		for _, p in { { -752, -2318, 0.3 }, { -728, -2302, 1.3 }, { -774, -2298, -0.5 } } do
			Meshes.place(village, "PicnicTable", CFrame.new(p[1], 0, p[2]) * CFrame.Angles(0, p[3], 0))
		end
		for i, p in { { -800, -2290 }, { -790, -2350 }, { -722, -2350 }, { -694, -2290 }, { -712, -2386 }, { -810, -2392 } } do
			Meshes.place(village, "TreeBirch", CFrame.new(p[1], 0, p[2]) * CFrame.Angles(0, i * 2.3, 0), { scale = Vector3.one * (0.85 + i % 3 * 0.12) })
		end
		for i = 1, 16 do
			local x, z = rng:NextNumber(-810, -670), rng:NextNumber(-2400, -2275)
			if #workspace:GetPartBoundsInBox(CFrame.new(x, 4, z), Vector3.new(7, 7.4, 7)) == 0 and kit.offRoads(Vector3.new(x, 0, z), 4) then
				Meshes.place(village, if i % 2 == 0 then "FlowersWhite" else "FlowersPurple", CFrame.new(x, 0, z) * CFrame.Angles(0, i, 0))
			end
		end
	end

	local function finger(at: Vector3, yaw: number, words: { string })
		local sign = Meshes.place(village, "TrailSign", CFrame.new(at) * CFrame.Angles(0, yaw, 0))
		for i, text in words do
			local board = sign and sign:FindFirstChild(`Board{i}`)
			if board then
				for _, side in { Enum.NormalId.Front, Enum.NormalId.Back } do
					kit.letterSign(board, side, Vector2.new(370, 70), text, Enum.Font.GothamBlack, CREAM, 0.3)
				end
			end
		end
	end

	local function landmarks()
		for _, g in { { -1500, -2078, 0, 1 }, { -1115, -2094, 0, 1 }, { -1797, -2110, 0.02, 1 }, { -800, -2152, 0, 1 }, { -543.5, -1928, -0.236, 0.972 } } do
			local gate = Meshes.place(village, "TimberGate", facing(g[1], g[2], g[3], g[4]), { light = { 30, 1.2, WARM } })
			local face = gate and gate:FindFirstChild("Face")
			if face then
				for _, side in { Enum.NormalId.Front, Enum.NormalId.Back } do
					kit.letterSign(face, side, Vector2.new(570, 100), "TIMBER COVE", Enum.Font.GothamBlack, CREAM, 0.3)
				end
			end
		end
		finger(Vector3.new(-1474, 0, -2136), math.pi, { "LODGE", "LOOKOUT", "STORE" })
		finger(Vector3.new(-1194, 0, -2439), math.pi * 0.5, { "PIER", "LODGE", "CABINS" })
		finger(Vector3.new(-1778, 0, -2284), math.pi * 1.25, { "LODGE", "LOOKOUT", "SAWMILL" })
		finger(Vector3.new(-776, 0, -2192), math.pi, { "WOODYARD", "LODGE", "OUTFITTERS" })
		Meshes.place(village, "TimberLookout", facing(-1846, -2318, 1, 0.3), { light = { 40, 1, WARM } })
		drive(Vector3.new(-1832, 0, -2313), Vector3.new(0.92, 0, 0.39), 9)
		-- the pier, off the end of the trail
		dirt("Lot", CFrame.new(-1185, 0, -2592), 44, 24)
		for i = 0, 12 do
			Meshes.place(village, "TimberPier", CFrame.new(-1185, 0.9, -2611 - i * 16))
		end
		-- (a ramp up onto it, so nothing catches on its first plank)
		box(village, CFrame.new(-1185, 0.1, -2601.6) * CFrame.Angles(math.rad(8), 0, 0), "PierRamp", Vector3.new(0, 0, 0), Vector3.new(14, 0.4, 6), rgb(170, 126, 88))
		Meshes.place(village, "CanoeRack", facing(-1218, -2600, 0, -1))
		for _, z in { -2640, -2736, -2796 } do
			Meshes.place(village, "LogBench", facing(-1190.4, z, 1, 0, 0.9))
		end
		for _, z in { -2650, -2714, -2778 } do
			Meshes.place(village, "TimberLamp", facing(-1179.6, z, -1, 0, 0.9), { light = { 30, 1.2, WARM } })
		end
	end

	-- Whether nothing solid stands within `room` of a spot on the grass.
	local function isFree(x: number, z: number, room: number): boolean
		return #workspace:GetPartBoundsInBox(CFrame.new(x, 4, z), Vector3.new(room * 2, 7.4, room * 2)) == 0
	end

	local function lamps()
		for _, pair in LINKS do
			local a = NODES[pair[1]] or ENDS[pair[1]]
			local from, to = Vector3.new(a[1], 0, a[2]), Vector3.new(NODES[pair[2]][1], 0, NODES[pair[2]][2])
			local along = (to - from).Unit
			local side = Vector3.new(-along.Z, 0, along.X)
			local length = (to - from).Magnitude
			local count = math.floor(length / 62)
			for i = 1, count do
				local s = if i % 2 == 0 then 1 else -1
				-- the first clear spot near where it should go
				for _, nudge in { 0, 8, -8, 16, -16 } do
					local p = from + along * (length * (i - 0.5) / count + nudge) + side * s * 18
					if kit.offRoads(p, 2) and isFree(p.X, p.Z, 1.6) then
						Meshes.place(village, "TimberLamp", CFrame.lookAt(p, p - side * s), { light = { 34, 1.3, WARM } })
						break
					end
				end
			end
		end
	end

	-----------------------------------------------------------------------------------------------
	-- The forest
	-----------------------------------------------------------------------------------------------

	local onLand = RaycastParams.new()
	onLand.FilterType = Enum.RaycastFilterType.Include
	onLand.FilterDescendantsInstances = { workspace.Terrain }
	local function soil(x: number, z: number): Vector3?
		local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), onLand)
		return if hit and hit.Material == kit.groundMaterial and hit.Position.Y > -0.6 then hit.Position else nil
	end
	local patches = {}
	local function inOpen(x: number, z: number): boolean
		for _, p in patches do
			if (p.X - x) ^ 2 + (p.Z - z) ^ 2 < 24 ^ 2 then
				return true
			end
		end
		for _, r in OPEN do
			if x > r[1] and x < r[3] and z > r[2] and z < r[4] then
				return true
			end
		end
		return false
	end

	local TREES = {
		{ "FirGiant", 0.3, 11, 0.8, 1.15 },
		{ "FirTall", 0.64, 9, 0.8, 1.2 },
		{ "TreeBirch", 0.8, 8, 0.8, 1.15 },
		{ "FirYoung", 1, 6, 0.7, 1.3 },
	}

	-- How far inside the forest a spot is: 0 at its edge, less outside. The edge wanders, in bays and
	-- headlands a few hundred studs across with smaller ones along them.
	local function depthAt(x: number, z: number): number
		local inside = -1
		for _, g in GROVES do
			inside = math.max(inside, 1 - math.sqrt(((x - g[1]) / g[3]) ^ 2 + ((z - g[2]) / g[4]) ^ 2))
		end
		return inside + math.noise(x / 210, z / 210, 7.7) * 0.42 + math.noise(x / 75, z / 75, 1.9) * 0.16
	end

	-- A few boulders, far apart, in the woods and out past them.
	local function boulders()
		local placed = {}
		for _ = 1, 600 do
			local x, z = rng:NextNumber(FOREST[1], FOREST[3]), rng:NextNumber(FOREST[2], FOREST[4])
			local at = soil(x, z)
			if #placed >= 24 or not at or inOpen(x, z) or depthAt(x, z) < -0.05 or not kit.offRoads(at, 12) or not isFree(x, z, 9) then
				continue
			end
			local near = false
			for _, p in placed do
				near = near or (p - at).Magnitude < 170
			end
			if not near then
				table.insert(placed, at)
				kit.rock(village, at - Vector3.new(0, 0.7, 0), rng:NextNumber(1, 2))
			end
		end
		return #placed
	end

	local function forest()
		local folder = Instance.new("Folder")
		folder.Name = "Woods"
		folder.Parent = village
		local STEP = 25
		local count = 0
		for gx = FOREST[1], FOREST[3], STEP do
			for gz = FOREST[2], FOREST[4], STEP do
				local x, z = gx + rng:NextNumber(0, STEP), gz + rng:NextNumber(0, STEP)
				local roll, size, turn = rng:NextNumber(), rng:NextNumber(), rng:NextNumber() * math.pi * 2
				local under = rng:NextNumber()
				-- thinner toward the edge, with strays past it, and glades here and there
				local chance = math.clamp(0.3 + depthAt(x, z) * 3.2, 0, 1)
				if rng:NextNumber() > chance then
					continue
				end
				local at = soil(x, z)
				if not at or inOpen(x, z) or math.noise(x / 130, z / 130, 3.3) > 0.42 or not (kit.isClear(at, 12) or z < -2050) then
					continue
				end
				for _, t in TREES do
					if roll <= t[2] then
						if kit.offRoads(at, t[3]) and isFree(x, z, t[3]) then
							local scale = t[4] + (t[5] - t[4]) * size
							Meshes.place(folder, t[1], CFrame.new(at - Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, turn, 0), { scale = Vector3.new(scale, scale * (0.94 + under * 0.14), scale) })
							count += 1
						end
						break
					end
				end
				-- and what grows under them
				for _ = 1, 2 do
					local ux, uz = x + rng:NextNumber(-14, 14), z + rng:NextNumber(-14, 14)
					local pick, uscale = rng:NextNumber(), rng:NextNumber(0.8, 1.4)
					local low = soil(ux, uz)
					if not low or inOpen(ux, uz) or not kit.offRoads(low, 3) or not isFree(ux, uz, 2.6) then
						continue
					end
					local here = CFrame.new(low) * CFrame.Angles(0, turn + ux, 0)
					if pick < 0.36 then
						Meshes.place(folder, "Fern", here, { scale = Vector3.one * uscale })
					elseif pick < 0.46 then
						Meshes.place(folder, if ux % 2 < 1 then "FlowersWhite" else "FlowersPurple", here, { scale = Vector3.one * uscale * 0.9 })
					elseif pick < 0.66 then
						kit.smallProp(folder, "Bush", low - Vector3.new(0, 0.1, 0), uscale)
					elseif pick < 0.85 then
						kit.smallProp(folder, "GrassTuft", low, uscale * 1.2)
					elseif pick < 0.885 and isFree(ux, uz, 9) and kit.offRoads(low, 9) then
						Meshes.place(folder, "FallenLog", here)
					end
				end
			end
			task.wait()
		end
		return count
	end

	-- dunes and sand patches where the pier and the trail go
	local beach = map:FindFirstChild("Beach")
	for _, d in if beach then beach:GetChildren() else {} do
		if d:IsA("Model") and string.sub(d.Name, 1, 4) == "Sand" then
			local p = d:GetPivot().Position
			if math.abs(p.X + 1185) < 48 and p.Z < -2540 and p.Z > -2700 then
				d:Destroy()
			else
				table.insert(patches, p)
			end
		end
	end

	village.Parent = map -- (the clear-space checks need it in the world)
	kit.withRng(4418, function()
		grandLodge()
		store()
		outfitters()
		homes()
		green()
		meadow()
		landmarks()
		lamps()
		print(`TimberCove: {boulders()} boulders, {forest()} trees`)
	end)
end

return TimberCove
