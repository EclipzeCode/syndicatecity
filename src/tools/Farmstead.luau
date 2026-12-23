--!nocheck
-- The farm on the south farm road. The drive comes in under a gateway to a dirt yard (the "Farmstead
-- Barn" drop-off is in the middle of it) with the barn at its head, open at both ends and big enough
-- to drive through, and a lane around behind it. The farmhouse and its garden are on the west side,
-- the cow pasture and the pigs on the east, the orchard past the house, and the fields behind,
-- with sunflowers along the road.
--
-- The ground is painted into the terrain (Farmstead.paint): dirt for the yard and its lanes and
-- tracks, soil for the fields, longer grass round them, so their edges blend instead of stopping
-- at a line. Uncut verges, hedgerows with gates, a stone wall and power poles along the road, and
-- shrubs and long grass along every fence carry the farm out into the country.
--
-- The models are from art/blender/farm.py, farm_props.py and farm_edges.py (Tools.Meshes). MapBuilder passes in its helpers (`kit`).

local CollectionService = game:GetService("CollectionService")

local Palette = require(game:GetService("ReplicatedStorage").Shared.Palette)
local Meshes = require(script.Parent.Meshes)

local Farmstead = {}

-- { x0, z0, x1, z1 }: old trees and hills are cleared off this
Farmstead.GROUND = { -1200, 1740, -605, 2150 }

local rgb = Color3.fromRGB
local CREAM = rgb(250, 240, 214)
local WARM = rgb(255, 214, 150)
local DIRT_TOP = 0
-- (near-white wood blooms in full sun)
local FENCE = { tints = { Body = rgb(206, 202, 194) } }
local WOOL = rgb(222, 217, 206)
local TILE = 24 -- a crop tile's side (farm_props.py)

local NORTH, SOUTH, EAST, WEST = Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0)

-- { crop, middle x, middle z, tiles along x, tiles along z }
local FIELDS = {
	{ "CropSunflower", -880, 1758, 6, 1 },
	{ "CropCorn", -1040, 2076, 6, 4 },
	{ "CropWheat", -862, 2086, 5, 4 },
	{ "CropPumpkin", -710, 2052, 4, 2 },
	{ "CropCabbage", -710, 2112, 4, 2 },
}

-- The painted ground: terrain slots of its own (Terrain:SetMaterialSlot), so the colors are the
-- farm's and nothing else's.
local DIRT, SOIL, VERGE = 48, 49, 50
local WORN = 51 -- (no longer painted: a rerun turns any left back to grass)
local SLOTS = {
	{ slot = DIRT, material = Enum.Material.Ground, color = rgb(214, 174, 122) },
	{ slot = SOIL, material = Enum.Material.Mud, color = rgb(122, 88, 62) },
	{ slot = VERGE, material = Enum.Material.Grass, color = rgb(140, 196, 92) },
}

-- Where the ground is dirt: { kind, ... }. "box" x0, z0, x1, z1, corner radius; "path" width, points.
local YARD = {
	{ "box", -982, 1778, -778, 1923, 18 }, -- the yard
	{ "path", 13, { -778, 1712 }, { -778.5, 1746 }, { -780, 1784 } }, -- in from the road, under the gateway
	{ "box", -923, 1915, -877, 1994, 5 }, -- through the barn
	{ "path", 16, { -900, 1990 }, { -928, 2006 }, { -960, 2000 }, { -967, 1960 }, { -966, 1915 } }, -- the lane round behind it
	{ "path", 11, { -1112, 2012 }, { -660, 2012 } }, -- the track along the fields
	{ "path", 9, { -944, 2008 }, { -944, 2156 } }, -- out to the gates
	{ "path", 9, { -781, 2008 }, { -781, 2156 } },
	{ "path", 7, { -1028, 1906 }, { -985, 1900 } }, -- to the henhouse
	{ "path", 10, { -785, 1879 }, { -762, 1879 } }, -- through the pasture gate
	{ "box", -1060, 1912, -1016, 1958, 10 }, -- the hens' run
}

-- the fields' soil, { x0, z0, x1, z1 } with their margins (see FIELDS)
local function fieldBox(f): { number }
	local w, d = f[4] * TILE, f[5] * TILE
	return { f[2] - w / 2 - 2, f[3] - d / 2 - 2, f[2] + w / 2 + 2, f[3] + d / 2 + 2 }
end

-- The uncut edges of the fields (FieldVerge runs), { x0, z0, x1, z1 } along their middle lines.
local VERGES = {
	{ -954, 1740, -806, 1740 }, { -958, 1744, -958, 1772 }, { -802, 1744, -802, 1772 }, -- sunflowers
	{ -1114, 2022, -966, 2022 }, { -1114, 2130, -966, 2130 }, { -1118, 2026, -1118, 2126 }, { -962, 2026, -962, 2126 }, -- corn
	{ -924, 2032, -800, 2032 }, { -924, 2140, -800, 2140 }, { -928, 2036, -928, 2136 }, { -796, 2036, -796, 2136 }, -- wheat
	{ -760, 2022, -660, 2022 }, { -760, 2142, -660, 2142 }, { -760, 2082, -660, 2082 }, -- pumpkins and cabbages
	{ -764, 2026, -764, 2138 }, { -656, 2026, -656, 2138 },
}

-- Hedgerows round the back and sides, gaps for the gates; and the stone wall along the road.
local HEDGES = {
	{ -1196, 2152, -952, 2152 }, { -936, 2152, -789, 2152 }, { -773, 2152, -620, 2152 },
	{ -1198, 1746, -1198, 2150 }, { -618, 1746, -618, 2150 },
}
local GATES = { { -944, 2152 }, { -781, 2152 } }
local WALLS = { { -1192, 1733, -796, 1733 }, { -761, 1733, -616, 1733 } }

-- { animal, x, z, degrees, scale }
local ANIMALS = {
	{ "Cow", -735, 1822, 40, 1 },
	{ "Cow", -712, 1846, 160, 1.05 },
	{ "Cow", -676, 1812, -70, 0.95 },
	{ "Cow", -690, 1884, 15, 1 },
	{ "Cow", -681, 1874, 70, 0.62 }, -- her calf
	{ "Sheep", -738, 1902, 120, 1 },
	{ "Sheep", -730, 1911, 60, 0.9 },
	{ "Sheep", -722, 1899, -150, 1 },
	{ "Sheep", -711, 1915, 20, 1.05 },
	{ "Sheep", -716, 1921, 100, 0.6 },
	{ "Pig", -748, 1968, 30, 1.1 },
	{ "Pig", -736, 1978, -110, 1 },
	{ "Pig", -726, 1967, 170, 1.15 },
	{ "Pig", -719, 1980, 70, 0.6 },
	{ "Pig", -723, 1984, 110, 0.6 },
	{ "Chicken", -1046, 1921, 20, 1 },
	{ "Chicken", -1041, 1926, 140, 1 },
	{ "Chicken", -1034, 1919, -60, 1.1 },
	{ "Chicken", -1029, 1928, 200, 0.95 },
	{ "Chicken", -1050, 1930, 90, 1 },
	{ "Chicken", -1024, 1921, -120, 1 },
	{ "Chicken", -1004, 1903, 60, 1 },
	{ "Chicken", -999, 1905, -20, 1 },
}

-- Signed distance from a point to a box with round corners (negative inside).
local function boxDistance(x: number, z: number, x0: number, z0: number, x1: number, z1: number, radius: number): number
	local qx = math.abs(x - (x0 + x1) / 2) - ((x1 - x0) / 2 - radius)
	local qz = math.abs(z - (z0 + z1) / 2) - ((z1 - z0) / 2 - radius)
	return math.sqrt(math.max(qx, 0) ^ 2 + math.max(qz, 0) ^ 2) + math.min(math.max(qx, qz), 0) - radius
end

-- From a point to a path `width` wide (negative on it).
local function pathDistance(x: number, z: number, width: number, points: { { number } }): number
	local best = math.huge
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local abx, abz = b[1] - a[1], b[2] - a[2]
		local t = math.clamp(((x - a[1]) * abx + (z - a[2]) * abz) / (abx * abx + abz * abz), 0, 1)
		best = math.min(best, math.sqrt((x - a[1] - abx * t) ^ 2 + (z - a[2] - abz * t) ^ 2))
	end
	return best - width / 2
end

-- What the farm's ground is at a point: a slot, or nil for the plain grass.
local function groundAt(x: number, z: number): number?
	-- (edges wander, at more than one scale)
	local wobble = math.noise(x / 26, z / 26, 4.1) * 5 + math.noise(x / 9, z / 9, 9.3) * 2
	for _, f in FIELDS do
		local b = fieldBox(f)
		local d = boxDistance(x, z, b[1], b[2], b[3], b[4], 3)
		if d < math.noise(x / 7, z / 7, 2.2) * 1.2 then
			return SOIL
		end
	end
	local yard = math.huge
	for _, shape in YARD do
		yard = math.min(yard, if shape[1] == "box" then boxDistance(x, z, shape[2], shape[3], shape[4], shape[5], shape[6]) else pathDistance(x, z, shape[2], { select(3, table.unpack(shape)) }))
	end
	if yard < wobble * 0.6 then
		return DIRT
	end
	if boxDistance(x, z, -757, 1959, -711, 1989, 6) < 0 then -- the pigs' pen
		return SOIL
	end
	for _, f in FIELDS do -- longer grass round the fields
		local b = fieldBox(f)
		if boxDistance(x, z, b[1], b[2], b[3], b[4], 3) < 8 + wobble * 0.6 then
			return VERGE
		end
	end
	return nil
end

-- Paints the farm's ground into the terrain (run after Landscape, which shapes the land).
-- `grass` is the plain's grass slot (kit.grassSlot); only voxels of that, or of the farm's own
-- slots, are repainted, so running it again is safe.
function Farmstead.paint(grass: number)
	local terrain = workspace.Terrain
	for _, def in SLOTS do
		terrain:SetMaterialSlot(def.slot, def.material, "", def.color)
	end
	local mine = { [grass] = true, [DIRT] = true, [SOIL] = true, [VERGE] = true, [WORN] = true }
	local x0, z0, x1, z1 = -1216, 1720, -596, 2168
	local region = Region3.new(Vector3.new(x0, -12, z0), Vector3.new(x1, 8, z1)):ExpandToGrid(4)
	local channels = terrain:ReadVoxelChannels(region, 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
	local material = channels.SolidMaterialIndex
	local corner = region.CFrame.Position - region.Size / 2
	local painted = 0
	for i = 1, #material do
		local x = corner.X + (i - 0.5) * 4
		for k = 1, #material[i][1] do
			local z = corner.Z + (k - 0.5) * 4
			local slot = groundAt(x, z) or grass
			for j = 1, #material[i] do
				if mine[material[i][j][k]] and material[i][j][k] ~= slot then
					material[i][j][k] = slot
					painted += 1
				end
			end
		end
	end
	terrain:WriteVoxelChannels(region, 4, { SolidMaterialIndex = material, SolidOccupancy = channels.SolidOccupancy, LiquidOccupancy = channels.LiquidOccupancy })
	return painted
end

function Farmstead.build(map: Instance, kit)
	local farm = Instance.new("Folder")
	farm.Name = "Farmstead"
	local part = kit.part
	local rng = Random.new(8124)

	local function facing(x: number, z: number, dir: Vector3, y: number?): CFrame
		local at = Vector3.new(x, y or 0, z)
		return CFrame.lookAt(at, at + dir)
	end
	local function turned(x: number, z: number, degrees: number, y: number?): CFrame
		return CFrame.new(x, y or 0, z) * CFrame.Angles(0, math.rad(degrees), 0)
	end
	local function put(asset: string, cf: CFrame, look): Model?
		return Meshes.place(farm, asset, cf, look)
	end
	-- A row of `asset` from a to b, `each` studs a piece, along a straight line.
	local function run(asset: string, each: number, a: { number }, b: { number }, look)
		local from, to = Vector3.new(a[1], 0, a[2]), Vector3.new(b[1], 0, b[2])
		local along = (to - from).Unit
		Meshes.run(farm, asset, CFrame.fromMatrix((from + to) / 2, along, Vector3.yAxis), (to - from).Magnitude, each, look)
	end
	-- Whether nothing stands within `r` of a point (the ground doesn't count).
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { workspace.Terrain }
	local function free(x: number, z: number, r: number): boolean
		for _, hit in workspace:GetPartBoundsInBox(CFrame.new(x, 4, z), Vector3.new(r * 2, 6, r * 2), overlap) do
			if hit.CanCollide or hit.Transparency < 1 then
				return false
			end
		end
		for _, hit in farm:GetDescendants() do
			if hit:IsA("BasePart") and math.abs(x - hit.Position.X) < hit.Size.X / 2 + r and math.abs(z - hit.Position.Z) < hit.Size.Z / 2 + r then
				return false
			end
		end
		return true
	end
	-- Long grass, a flower patch or a shrub at a point, if there's room.
	local function plant(x: number, z: number, shrubs: number?)
		local roll = rng:NextNumber()
		if roll < (shrubs or 0) then
			if free(x, z, 3) then
				put(if rng:NextNumber() < 0.5 then "ShrubWhite" else "ShrubPink", turned(x, z, rng:NextNumber(0, 360)), { scale = Vector3.one * rng:NextNumber(0.75, 1.15) })
			end
		elseif free(x, z, 1.5) then
			put(if roll < 0.7 then "MeadowClump" else "MeadowClumpB", turned(x, z, rng:NextNumber(0, 360)), { scale = Vector3.one * rng:NextNumber(0.8, 1.3) })
		end
	end
	-- Fence around a list of corners; `gaps` = { [side] = { from, to } } leaves part of a side open, in
	-- studs along it.
	local function fence(asset: string, each: number, corners: { { number } }, gaps)
		for i, a in corners do
			local b = corners[i % #corners + 1]
			local from, to = Vector3.new(a[1], 0, a[2]), Vector3.new(b[1], 0, b[2])
			local long = (to - from).Magnitude
			local along = (to - from).Unit
			local gap = gaps and gaps[i]
			for _, run in if gap then { { 0, gap[1] }, { gap[2], long } } else { { 0, long } } do
				if run[2] - run[1] > 1 then
					local middle = from + along * ((run[1] + run[2]) / 2)
					-- (its rails are on the outside: the corners go around clockwise from above)
					local cf = CFrame.fromMatrix(middle, along, Vector3.yAxis)
					Meshes.run(farm, asset, cf, run[2] - run[1], each, FENCE)
				end
			end
		end
	end

	-----------------------------------------------------------------------------------------------
	-- The gateway and the yard (the yard itself is buildOutskirts' "Lot")
	-----------------------------------------------------------------------------------------------

	local gate = put("FarmGateway", facing(-778.3, 1746, Vector3.new(0.05, 0, -1)), { light = { 24, 1, WARM } })
	if gate then
		for _, side in { 1, -1 } do
			local board = part(gate, {
				Name = "NameSign",
				Size = Vector3.new(17.6, 3.2, 0.1),
				CFrame = gate:GetPivot() * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0) * CFrame.new(0, 14.6, -0.48),
				Color = rgb(186, 62, 52),
				CastShadow = false,
			})
			kit.letterSign(board, Enum.NormalId.Front, Vector2.new(352, 64), "MEADOW FARM", Enum.Font.GothamBlack, CREAM, 0.4)
		end
	end
	for _, x in { -800, -756 } do
		kit.smallProp(farm, "Bush", Vector3.new(x, 0, 1746), 0.9)
	end

	-- the barn: a dirt floor in it, and the lane around behind it and back
	local barn = put("FarmBarn", facing(-900, 1955, NORTH))
	if barn then
		kit.nightWindows(barn)
		-- its lanterns are always lit, as it's dark in there by day too
		for _, z in { -16, 16 } do
			local at = Instance.new("Attachment")
			at.Position = barn.PrimaryPart.CFrame:PointToObjectSpace(Vector3.new(-900, 19, 1955 + z))
			at.Parent = barn.PrimaryPart
			local light = Instance.new("PointLight")
			light.Range, light.Brightness, light.Color = 40, 0.5, WARM
			light.Parent = at
		end
		-- purlins under the bend in the roof
		for _, side in { -1, 1 } do
			part(barn, {
				Name = "Purlin",
				Size = Vector3.new(1.4, 1.2, 59),
				Position = Vector3.new(-900 + side * 13.9, 27.6, 1955),
				Color = rgb(112, 78, 56),
			})
		end
	end
	-- hay in the stalls and up in the lofts
	for _, b in { { -16.2, 7, 0.2 }, { -16.2, -7, 0.2 }, { 16.2, 21, 0.2 }, { -16.2, 14, 14.4 }, { 16.2, 2, 14.4 }, { 16.2, 18, 14.4 }, { -16.2, -14, 14.4 } } do
		put("HayStack", CFrame.new(-900, 0, 1955) * CFrame.new(b[1], b[3], b[2]) * CFrame.Angles(0, math.rad(90), 0), { scale = if b[3] > 10 then Vector3.one * 0.85 else nil })
	end
	put("Cow", CFrame.new(-884.5, 0.2, 1948) * CFrame.Angles(0, math.rad(90), 0))
	put("ProduceCrates", turned(-926, 1921, 10, DIRT_TOP))

	-- silos beside it
	put("FarmSilo", facing(-862, 1938, NORTH))
	put("FarmSilo", facing(-843, 1942, NORTH), { scale = Vector3.new(0.86, 0.78, 0.86) })
	put("GrainBin", facing(-852, 1968, NORTH))

	put("FarmTractor", turned(-940, 1906, -35, DIRT_TOP))
	put("HayWagon", turned(-818, 1904, 65, DIRT_TOP))
	put("HayRound", turned(-798, 1912, 20, DIRT_TOP))
	put("HayRound", turned(-792, 1906, -15, DIRT_TOP))
	put("HayRound", turned(-789, 1914, 70, DIRT_TOP))
	for _, at in { { -976, 1822 }, { -790, 1862 }, { -928, 1914 } } do
		kit.lampPost(farm, Vector3.new(at[1], 0, at[2]), 13, rgb(255, 226, 170))
	end

	-----------------------------------------------------------------------------------------------
	-- The farmhouse and its garden, the windmill, the henhouse
	-----------------------------------------------------------------------------------------------

	local house = put("FarmHouse", facing(-1040, 1850, EAST), { light = { 22, 1, WARM } })
	if house then
		kit.nightWindows(house)
	end
	-- a stepping-stone path from the porch to the yard
	for i = 0, 5 do
		part(farm, {
			Name = "Paver",
			Size = Vector3.new(4.6, 0.3, 6),
			CFrame = CFrame.new(-1013.5 + i * 5.6, 0.1, 1850) * CFrame.Angles(0, math.rad(if i % 2 == 0 then 3 else -4), 0),
			Color = rgb(162, 156, 148),
			CastShadow = false,
		})
	end
	-- (clockwise from the northwest corner; the gate's in the side toward the yard)
	fence("PicketFence", 8, { { -1092, 1800 }, { -996, 1800 }, { -996, 1896 }, { -1092, 1896 } }, { [2] = { 45, 55 } })
	put("StoneWell", turned(-1010, 1818, 30))
	put("ProduceCrates", turned(-1008, 1864, 80))
	put("AppleTree", turned(-1012, 1884, 40), { scale = Vector3.one * 1.1 })
	put("AppleTree", turned(-1076, 1812, 100), { scale = Vector3.one * 1.15 })
	for _, side in { -1, 1 } do
		for i = 0, 3 do
			put(if i % 2 == 0 then "FlowersWhite" else "FlowersPurple", turned(-1011 + i * 4, 1850 + side * 5.5, i * 70 + side * 20), { scale = Vector3.one * 0.9 })
		end
	end
	kit.displayCar(farm, facing(-970, 1806, SOUTH, DIRT_TOP), rgb(70, 112, 150), "Van")

	-- the windmill: its wheel is turned by WindmillController
	local MILL = 1.35
	local mill = facing(-990, 1950, Vector3.new(0.5, 0, -1).Unit)
	put("WindmillTower", mill, { scale = Vector3.one * MILL })
	local wheel = put("WindmillWheel", mill * CFrame.new(0, 34 * MILL, -2.4 * MILL), { scale = Vector3.one * MILL })
	if wheel then
		wheel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		wheel:SetAttribute("Axle", wheel:GetPivot())
		CollectionService:AddTag(wheel, "Windmill")
	end
	put("WaterTrough", turned(-980, 1960, 20))

	put("ChickenCoop", facing(-1038, 1946, NORTH))
	fence("FarmFence", 12, { { -1062, 1910 }, { -1014, 1910 }, { -1014, 1960 }, { -1062, 1960 } }, { [1] = { 30, 38 } })

	-----------------------------------------------------------------------------------------------
	-- Pasture, pigs, orchard, fields
	-----------------------------------------------------------------------------------------------

	fence("FarmFence", 12, { { -768, 1792 }, { -636, 1792 }, { -636, 1946 }, { -768, 1946 } }, { [4] = { 60, 74 } })
	put("WaterTrough", turned(-756, 1846, 90))
	put("HayRound", turned(-700, 1830, 30))
	put("HayRound", turned(-660, 1900, 100))
	kit.tree(farm, Vector3.new(-655, 0, 1925), 1.1)
	kit.tree(farm, Vector3.new(-650, 0, 1806), 1)

	fence("FarmFence", 12, { { -760, 1956 }, { -708, 1956 }, { -708, 1992 }, { -760, 1992 } })
	put("WaterTrough", turned(-734, 1961, 0))

	for _, a in ANIMALS do
		put(a[1], turned(a[2], a[3], a[4], 0), { scale = Vector3.one * a[5], tints = if a[1] == "Sheep" then { Body = WOOL } else nil })
	end

	for i = 0, 2 do
		for j = 0, 5 do
			local x, z = -1178 + i * 30 + rng:NextNumber(-1.5, 1.5), 1782 + j * 33 + rng:NextNumber(-1.5, 1.5)
			put("AppleTree", turned(x, z, rng:NextNumber(0, 360)), { scale = Vector3.one * rng:NextNumber(0.9, 1.15) })
		end
	end
	for i = 0, 3 do
		put("Beehive", turned(-1162 + i * 7, 1965 + (i % 2) * 3, i * 12 - 20))
	end
	put("ProduceCrates", turned(-1163, 1832, 50))

	for _, f in FIELDS do
		local crop, cx, cz, nx, nz = f[1], f[2], f[3], f[4], f[5]
		local w, d = nx * TILE, nz * TILE
		for i = 1, nx do
			for j = 1, nz do
				-- every other tile back to front, so they don't look the same (sunflowers all face the road)
				local back = crop ~= "CropSunflower" and (i * 3 + j * 5) % 4 < 2
				put(crop, CFrame.new(cx - w / 2 + (i - 0.5) * TILE, 0, cz - d / 2 + (j - 0.5) * TILE) * CFrame.Angles(0, if back then math.pi else 0, 0))
			end
		end
		task.wait()
	end
	put("Scarecrow", facing(-862, 2033, NORTH), { scale = Vector3.one * 1.15 })
	put("Scarecrow", facing(-710, 2082, WEST), { scale = Vector3.one * 1.1 })
	for _, at in { { -794, 2046, 10 }, { -790, 2070, 80 }, { -794, 2098, 40 }, { -954, 2022, 60 } } do
		put("HayRound", turned(at[1], at[2], at[3]))
	end
	-----------------------------------------------------------------------------------------------
	-- The edges: verges round the fields, hedges and gates, the wall and poles along the road
	-----------------------------------------------------------------------------------------------

	for _, v in VERGES do
		run("FieldVerge", TILE, { v[1], v[2] }, { v[3], v[4] })
	end
	for _, f in FIELDS do -- long grass at the fields' corners
		local box = fieldBox(f)
		for _, c in { { box[1] - 4, box[2] - 4 }, { box[3] + 4, box[2] - 4 }, { box[1] - 4, box[4] + 4 }, { box[3] + 4, box[4] + 4 } } do
			put("MeadowClump", turned(c[1], c[2], rng:NextNumber(0, 360)), { scale = Vector3.one * 1.2 })
		end
	end
	for _, h in HEDGES do
		run("Hedgerow", 24, { h[1], h[2] }, { h[3], h[4] })
	end
	for _, g in GATES do
		put("FieldGate", facing(g[1], g[2], NORTH))
	end
	for _, w in WALLS do
		run("StoneWall", 12, { w[1], w[2] }, { w[3], w[4] })
	end
	-- an old tree in the hedge now and then, as hedgerows have
	for _, at in { { -1150, 2150 }, { -1020, 2151 }, { -860, 2150 }, { -700, 2152 }, { -1197, 1840 }, { -1196, 2040 }, { -620, 1990 }, { -617, 2100 }, { -619, 1780 } } do
		kit.tree(farm, Vector3.new(at[1] + rng:NextNumber(-3, 3), 0, at[2] + rng:NextNumber(-3, 3)), rng:NextNumber(1.1, 1.5))
	end

	-- power poles along the road, wired up
	local poles = {}
	for x = -1186, -610, 64 do
		if math.abs(x - -778) > 14 then
			local pole = put("UtilityPole", facing(x, if x > -640 then 1732 else 1726, NORTH)) -- (the road bends in at the end)
			if pole then
				table.insert(poles, pole)
			end
		end
	end
	local function wirePoint(pole: Model, wx: number): Attachment
		local post = pole:FindFirstChild("Pole") :: BasePart
		local a = Instance.new("Attachment")
		a.Name = "Wire"
		a.Position = post.CFrame:PointToObjectSpace(pole:GetPivot() * Vector3.new(wx, 28.1, 0))
		a.Parent = post
		return a
	end
	for i = 1, #poles - 1 do
		for _, wx in { -4, 0.9, 4 } do
			local a0, a1 = wirePoint(poles[i], wx), wirePoint(poles[i + 1], wx)
			local wire = Instance.new("Beam")
			wire.Name = "Wire"
			wire.Attachment0, wire.Attachment1 = a0, a1
			wire.Width0, wire.Width1 = 0.14, 0.14
			wire.Color = ColorSequence.new(rgb(46, 48, 54))
			wire.LightInfluence = 1
			wire.FaceCamera = true
			wire.Segments = 12
			-- (a sag in the middle)
			wire.CurveSize0, wire.CurveSize1 = -6, 6
			wire.Parent = a0.Parent
		end
	end

	-- the woodpile and a barrow by the house
	put("WoodPile", turned(-1084, 1878, 90))
	put("Wheelbarrow", turned(-990, 1874, 125))
	put("Wheelbarrow", turned(-1094, 2004, -30))
	put("HayRound", turned(-1124, 2006, 15))
	put("HayRound", turned(-1128, 2014, -40))

	-- long grass, flowers and shrubs along the fences, the hedges, the wall and the yard's edge
	local function along(a: { number }, b: { number }, step: number, offset: number, shrubs: number)
		local from, to = Vector3.new(a[1], 0, a[2]), Vector3.new(b[1], 0, b[2])
		local dir = (to - from).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		for t = 0, (to - from).Magnitude, step do
			for _, s in { -1, 1 } do
				if rng:NextNumber() < 0.65 then
					local p = from + dir * (t + rng:NextNumber(-step / 3, step / 3)) + side * s * (offset + rng:NextNumber(0, 2.5))
					plant(p.X, p.Z, shrubs)
				end
			end
		end
	end
	for _, line in {
		{ { -768, 1792 }, { -636, 1792 } }, { { -636, 1792 }, { -636, 1946 } }, { { -768, 1946 }, { -636, 1946 } }, { { -768, 1792 }, { -768, 1870 } },
		{ { -1092, 1800 }, { -996, 1800 } }, { { -1092, 1800 }, { -1092, 1896 } }, { { -1092, 1896 }, { -996, 1896 } },
		{ { -1062, 1960 }, { -1014, 1960 } }, { { -1062, 1910 }, { -1062, 1960 } },
		{ { -760, 1956 }, { -708, 1956 } }, { { -708, 1956 }, { -708, 1992 } },
	} do
		along(line[1], line[2], 9, 2, 0.12)
	end
	for _, h in HEDGES do
		along({ h[1], h[2] }, { h[3], h[4] }, 14, 4.5, 0.25)
	end
	for _, w in WALLS do
		along({ w[1], w[2] }, { w[3], w[4] }, 12, 3, 0.15)
	end
	-- round the yard, where the dirt gives way to grass
	for t = 0, 1, 1 / 70 do
		local a = t * math.tau
		local x, z = -880 + math.cos(a) * 112, 1850 + math.sin(a) * 82
		x, z = math.clamp(x, -995, -765), math.clamp(z, 1765, 1936)
		if rng:NextNumber() < 0.55 then
			plant(x + rng:NextNumber(-3, 3), z + rng:NextNumber(-3, 3), 0.1)
		end
	end
	task.wait()

	-- grass and flowers along the fences
	for _ = 1, 70 do
		local x, z = rng:NextNumber(-1190, -615), rng:NextNumber(1775, 2140)
		local free = true
		for _, hit in workspace:GetPartBoundsInBox(CFrame.new(x, 3, z), Vector3.new(5, 5, 5)) do
			free = free and hit == workspace.Terrain
		end
		for _, hit in farm:GetChildren() do
			if hit:IsA("BasePart") and math.abs(x - hit.Position.X) < hit.Size.X / 2 + 3 and math.abs(z - hit.Position.Z) < hit.Size.Z / 2 + 3 then
				free = false
			end
		end
		-- (the yard)
		if free and not (x > -984 and x < -776 and z < 1924) then
			local roll = rng:NextNumber()
			if roll < 0.6 then
				kit.smallProp(farm, "GrassTuft", Vector3.new(x, 0, z), rng:NextNumber(1, 1.6))
			else
				put(if roll < 0.8 then "FlowersWhite" else "FlowersPurple", turned(x, z, roll * 900), { scale = Vector3.one * rng:NextNumber(0.8, 1.2) })
			end
		end
	end

	farm.Parent = map
	task.wait()
end

return Farmstead
