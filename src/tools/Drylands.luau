--!nocheck
-- v0.10 The dry country round Joule Junction and Joule Heights, so the green plains turn into the
-- sandy coast by degrees instead of stopping at the town's fence. How dry a place is (`dryness`, 0 to
-- 1) falls off with distance from the two of them, unevenly, and everything follows from it:
--   * the ground's color: grass, then gold, straw and tan, then the beach's own sand. Its slots are
--     all the grass's flat material in other colors, so it drives and sounds like the plains did
--   * low dunes, from halfway in
--   * what grows: oaks, golden grass and poppies in the hills; sagebrush, Joshua trees and red
--     rock; then saguaros, prickly pears and agaves. The plains' own trees are cleared from the
--     dry part
-- By hand: three mesas, a natural arch over the boulevard, billboards, two picnic shades, fences, and
-- beds of agaves and barrel cactus by the avenue in.
--
-- The models are from art/blender/desert.py (the Desert bundle; Tools.Meshes). Until they're imported
-- only the ground changes. MapBuilder.rebuildDrylands redoes all of it.

local Palette = require(game:GetService("ReplicatedStorage").Shared.Palette)
local Airfield = require(script.Parent.Airfield)
local JobSites = require(script.Parent.JobSites)
local Meshes = require(script.Parent.Meshes)

local Drylands = {}

local rgb = Color3.fromRGB

-- as in MapBuilder: terrain shows its surface this far above where its fill ends
local LIFT = 2
local VOXEL = 4

-- fully dry in here (the towns, out over their beaches), and gone FADE studs outside it
local CORE = { -4500, 1235, -2040, 2700 }
local FADE = 560
-- what's looked at: { x0, z0, x1, z1 }
local REGION = { -4352, 528, -1344, 2496 }
-- the grass that's level (the shore slopes): dunes keep to it
local LEVEL = { -3990, 560, -1360, 2310 }
-- inside the town's fence and the gated community's wall
local TOWNS = { { -3956, 1349, -2968, 2350 }, { -2840, 1751, -2090, 2290 } }

local BANDS = {
	{ slot = 52, from = 0.06, color = rgb(146, 194, 90) },
	{ slot = 53, from = 0.2, color = rgb(168, 192, 100) },
	{ slot = 54, from = 0.33, color = rgb(190, 188, 120) },
	{ slot = 55, from = 0.47, color = rgb(208, 192, 138) },
	{ slot = 56, from = 0.62, color = rgb(222, 204, 150) },
	{ slot = 57, from = 0.78, color = Palette.Sand },
}

function Drylands.materials()
	for _, band in BANDS do
		workspace.Terrain:SetMaterialSlot(band.slot, Enum.Material.LeafyGrass, "FlatLeafyGrass", band.color)
	end
end

local function dryness(x: number, z: number): number
	local dx, dz = math.max(CORE[1] - x, 0, x - CORE[3]), math.max(CORE[2] - z, 0, z - CORE[4])
	local d = math.sqrt(dx * dx + dz * dz)
	if d > FADE * 1.3 then
		return 0
	end
	local wander = math.noise(x / 270, z / 270, 3.3) * 0.3 + math.noise(x / 80, z / 80, 8.1) * 0.13 + math.noise(x / 24, z / 24, 5.7) * 0.05
	return math.clamp(1 - d / FADE + wander, 0, 1)
end
Drylands.dryness = dryness

local function within(r: { number }, x: number, z: number, margin: number): boolean
	return x > r[1] - margin and x < r[3] + margin and z > r[2] - margin and z < r[4] + margin
end

-- Off the towns, the airfield and wherever a job is done, by `room`.
local function isFree(x: number, z: number, room: number): boolean
	for _, r in TOWNS do
		if within(r, x, z, room) then
			return false
		end
	end
	if within(Airfield.GROUND, x, z, room) then
		return false
	end
	for _, list in { JobSites.Air, JobSites.Road } do
		for _, site in list do
			local dx, dz = site.position.X - x, site.position.Z - z
			if dx * dx + dz * dz < (room + 45) ^ 2 then
				return false
			end
		end
	end
	return true
end

-- Whether nothing at all is built within `room` studs.
local function isOpen(kit, x: number, z: number, room: number): boolean
	return isFree(x, z, room)
		and kit.offRoads(Vector3.new(x, 0, z), room)
		and #workspace:GetPartBoundsInBox(CFrame.new(x, 5, z), Vector3.new(room * 2, 9, room * 2)) == 0
end

---------------------------------------------------------------------------------------------------
-- By hand
---------------------------------------------------------------------------------------------------

-- { asset, x, z, degrees, scale, room to leave round it }
local LANDMARKS = {
	{ "MesaButte", -2440, 1358, 8, 1, 78 },
	{ "MesaButte", -1790, 1730, 74, 1.2, 92 },
	{ "MesaButte", -1880, 1070, -38, 0.72, 58 },
	{ "MesaArch", -2330, 1530, 90, 1.6, 60 }, -- (the boulevard runs through it)
	{ "MesaArch", -1960, 1960, 25, 1.1, 45 },
	{ "RockStack", -2880, 1430, 30, 1.2, 14 },
	{ "RockStack", -2240, 1330, 160, 1.35, 16 },
	{ "RockStack", -2060, 1690, 80, 1.1, 14 },
	{ "RockStack", -3560, 1110, 210, 1, 14 },
	{ "RockStack", -2010, 1380, 300, 0.9, 12 },
}

-- { x, z, degrees, the two lines on it }: beside the ways in, facing whoever's coming
local BILLBOARDS = {
	{ -2184, 860, 8, "JOULE JUNCTION", "SUN, SAND & HIGH STAKES" },
	{ -3664, 1070, -8, "GOLDEN VOLT CASINO", "FORTUNE STRIKES TWICE" },
	{ -1890, 1348, -117, "JOULE HEIGHTS", "LIFE BEHIND THE GATES" },
}

local RAMADAS = { { -2094, 1010, 90 }, { -2620, 1130, 180 } }

-- old fences along the roads, { x0, z0, x1, z1 }
local FENCES = {
	{ -2990, 1150, -2700, 1150 }, { -2540, 1150, -2220, 1150 }, { -2960, 1210, -2560, 1210 },
	{ -2108, 1080, -2108, 1168 }, { -2172, 600, -2172, 790 }, { -3668, 700, -3668, 940 },
}

-- beds either side of the avenue to the arch (x -3400): { x, z }
local BEDS = { { -3444, 1226 }, { -3356, 1226 }, { -3448, 1272 }, { -3352, 1272 }, { -3444, 1318 }, { -3356, 1318 } }

-- where sand has blown up against a wall, { x0, z0, x1, z1 }
local WALLS = { { -3930, 1348, -3450, 1348 }, { -3350, 1348, -2990, 1348 }, { -2966, 1370, -2966, 1500 }, { -2966, 1560, -2966, 2300 }, { -2830, 1750, -2560, 1750 }, { -2500, 1750, -2100, 1750 }, { -2086, 1770, -2086, 2280 } }

---------------------------------------------------------------------------------------------------
-- The ground
---------------------------------------------------------------------------------------------------

type Dune = { x: number, z: number, long: number, wide: number, cos: number, sin: number, height: number }

local function layDunes(kit): { Dune }
	local rng = Random.new(9107)
	local dunes = {}
	for _ = 1, 900 do
		if #dunes >= 54 then
			break
		end
		local x, z = rng:NextNumber(LEVEL[1], LEVEL[3]), rng:NextNumber(LEVEL[2], LEVEL[4])
		local dry = dryness(x, z)
		local long = rng:NextNumber(42, 92)
		if dry < 0.42 or not within(LEVEL, x, z, -long) then
			continue
		end
		local wide = long * rng:NextNumber(0.55, 0.8)
		local clear = isOpen(kit, x, z, long + 4)
		-- (nor under a landmark, which stands on the flat)
		for _, l in LANDMARKS do
			clear = clear and math.sqrt((l[2] - x) ^ 2 + (l[3] - z) ^ 2) > long + l[6]
		end
		for _, r in RAMADAS do
			clear = clear and math.sqrt((r[1] - x) ^ 2 + (r[2] - z) ^ 2) > long + 24
		end
		if clear then
			-- (all lying roughly the way the wind blows)
			local turn = math.rad(rng:NextNumber(15, 50))
			table.insert(dunes, { x = x, z = z, long = long, wide = wide, cos = math.cos(turn), sin = math.sin(turn), height = wide * rng:NextNumber(0.13, 0.19) })
		end
	end
	return dunes
end

local function duneHeight(dunes: { Dune }, x: number, z: number): number
	local y = 0
	for _, d in dunes do
		local dx, dz = x - d.x, z - d.z
		if math.abs(dx) < d.long and math.abs(dz) < d.long then
			local u, v = (dx * d.cos + dz * d.sin) / d.long, (dz * d.cos - dx * d.sin) / d.wide
			local q = math.sqrt(u * u + v * v)
			if q < 1 then
				y = math.max(y, d.height * (1 + math.cos(math.pi * q)) / 2)
			end
		end
	end
	return y
end

-- Paints the ground and heaps up the dunes. Only the plain's grass and its own slots are touched, so
-- running it again is safe.
local function shape(kit, dunes: { Dune }): number
	local terrain = workspace.Terrain
	local mine = { [kit.grassSlot] = true }
	for _, band in BANDS do
		mine[band.slot] = true
	end
	local painted = 0
	local CHUNK = 256
	local y0, y1 = -32, 32
	local ground = (0 - y0) / VOXEL -- the layer whose top is at 0
	for cx = REGION[1], REGION[3] - 1, CHUNK do
		for cz = REGION[2], REGION[4] - 1, CHUNK do
			local region = Region3.new(Vector3.new(cx, y0, cz), Vector3.new(math.min(cx + CHUNK, REGION[3]), y1, math.min(cz + CHUNK, REGION[4])))
			local channels = terrain:ReadVoxelChannels(region, VOXEL, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
			local material, occupancy = channels.SolidMaterialIndex, channels.SolidOccupancy
			for i = 1, #material do
				local x = cx + (i - 0.5) * VOXEL
				for k = 1, #material[i][1] do
					local z = cz + (k - 0.5) * VOXEL
					local dry = dryness(x, z)
					local slot = kit.grassSlot
					for _, band in BANDS do
						if dry >= band.from then
							slot = band.slot
						end
					end
					for j = 1, #material[i] do
						if mine[material[i][j][k]] and material[i][j][k] ~= slot then
							material[i][j][k] = slot
							painted += 1
						end
					end
					if mine[material[i][ground][k]] and within(LEVEL, x, z, 0) then
						local h = duneHeight(dunes, x, z)
						-- (something else's hill is left alone: only what's in its own colors comes down)
						for j = ground, #material[i] do
							local fill = math.clamp((h - LIFT - (y0 + (j - 1) * VOXEL)) / VOXEL, 0, 1)
							if fill > 0 or mine[material[i][j][k]] then
								occupancy[i][j][k] = fill
								material[i][j][k] = if fill > 0 then slot else 0
							end
						end
					end
				end
			end
			terrain:WriteVoxelChannels(region, VOXEL, { SolidMaterialIndex = material, SolidOccupancy = occupancy, LiquidOccupancy = channels.LiquidOccupancy })
		end
		task.wait()
	end
	return painted
end

local terrainRay = RaycastParams.new()
terrainRay.FilterType = Enum.RaycastFilterType.Include
terrainRay.FilterDescendantsInstances = { workspace.Terrain }
terrainRay.IgnoreWater = true

local function surface(x: number, z: number): (number?, Vector3?)
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -260, 0), terrainRay)
	if hit then
		return hit.Position.Y, hit.Normal
	end
	return nil, nil
end

---------------------------------------------------------------------------------------------------
-- What grows
---------------------------------------------------------------------------------------------------

-- { asset, room, smallest, biggest scale, how likely }: the big things, by how dry it is...
local BIG = {
	{ 0.16, { { "DesertOak", 13, 0.85, 1.25, 5 }, { "DesertOakB", 10, 0.85, 1.2, 5 }, { "RockSandA", 6, 0.7, 1.1, 1 } } },
	{ 0.4, { { "DesertOakB", 10, 0.7, 1, 2 }, { "DesertJoshua", 7, 0.8, 1.15, 4 }, { "DesertJoshuaB", 7, 0.8, 1.15, 4 }, { "DesertSnag", 6, 0.9, 1.3, 1.5 }, { "RockSandA", 6, 0.8, 1.4, 3 }, { "RockSandB", 12, 0.7, 1.1, 1.5 } } },
	{ 0.6, { { "DesertJoshua", 7, 0.8, 1.2, 2 }, { "CactusYoung", 5, 0.8, 1.2, 3 }, { "CactusTall", 6, 0.8, 1.1, 2 }, { "DesertOcotillo", 6, 0.8, 1.15, 3 }, { "DesertSnag", 6, 0.8, 1.2, 1 }, { "RockSandA", 6, 0.8, 1.5, 2 }, { "RockSandB", 12, 0.8, 1.3, 2 } } },
	{ 0.8, { { "CactusTall", 6, 0.8, 1.2, 4 }, { "CactusYoung", 5, 0.8, 1.3, 4 }, { "DesertOcotillo", 6, 0.8, 1.1, 2 }, { "DesertAgaveTall", 5, 0.9, 1.3, 2 }, { "RockSandA", 6, 0.8, 1.5, 2 }, { "RockSandB", 12, 0.7, 1.2, 1 } } },
}
-- ...and what comes up between them
local SMALL = {
	{ 0.08, { { "DesertGrass", 3, 0.9, 1.4, 5 }, { "DesertGrassTall", 4, 0.8, 1.2, 3 }, { "DesertPoppies", 5, 0.9, 1.4, 3 } } },
	{ 0.36, { { "DesertGrass", 3, 0.9, 1.4, 4 }, { "DesertGrassTall", 4, 0.8, 1.3, 3 }, { "DesertSage", 4, 0.8, 1.3, 3 }, { "DesertSageB", 4, 0.8, 1.3, 3 }, { "DesertPoppies", 5, 0.8, 1.2, 1.5 } } },
	{ 0.6, { { "DesertSage", 4, 0.8, 1.4, 3 }, { "DesertSageB", 4, 0.8, 1.4, 3 }, { "DesertGrass", 3, 0.8, 1.2, 3 }, { "CactusPear", 5, 0.8, 1.2, 1.5 }, { "DesertAgave", 4, 0.8, 1.3, 1.5 } } },
	{ 0.8, { { "DesertSage", 4, 0.7, 1.1, 2 }, { "CactusPear", 5, 0.8, 1.3, 2 }, { "CactusBarrel", 5, 0.8, 1.3, 2 }, { "DesertAgave", 4, 0.8, 1.4, 3 }, { "DesertGrass", 3, 0.7, 1.1, 2 } } },
}

local function choose(rng: Random, zones, dry: number)
	local list
	for _, zone in zones do
		if dry >= zone[1] then
			list = zone[2]
		end
	end
	if not list then
		return nil
	end
	local total = 0
	for _, entry in list do
		total += entry[5]
	end
	local roll = rng:NextNumber() * total
	for _, entry in list do
		roll -= entry[5]
		if roll <= 0 then
			return entry
		end
	end
	return list[#list]
end

-- The plains' trees and bushes, out of the dry part. (Past the edge of it a few stay on.)
local function clearPlains(map: Instance, kit): number
	local rng = Random.new(9108)
	local count = 0
	for _, name in { "Greenery", "Outskirts" } do
		local folder = map:FindFirstChild(name)
		for _, d in (if folder then folder:GetDescendants() else {}) do
			if d:IsA("Model") and kit.isNature(d.Name) then
				local p = d:GetPivot().Position
				local dry = if within(REGION, p.X, p.Z, 0) then dryness(p.X, p.Z) else 0
				if dry > 0.2 + rng:NextNumber() * 0.16 then
					d:Destroy()
					count += 1
				end
			end
		end
	end
	return count
end

function Drylands.build(map: Instance, kit): string
	Drylands.materials()
	local cleared = clearPlains(map, kit)
	local dunes = layDunes(kit)
	local painted = shape(kit, dunes)

	local folder = Instance.new("Folder")
	folder.Name = "Drylands"
	local rng = Random.new(9109)
	local placed, missing = 0, {}
	-- what's been put down: circles, looked up by 40-stud squares
	local taken: { [string]: { { number } } } = {}
	local function claim(x: number, z: number, r: number)
		for i = (x - r) // 40, (x + r) // 40 do
			for k = (z - r) // 40, (z + r) // 40 do
				local key = `{i} {k}`
				taken[key] = taken[key] or {}
				table.insert(taken[key], { x, z, r })
			end
		end
	end
	local function crowded(x: number, z: number, r: number): boolean
		for i = (x - r) // 40, (x + r) // 40 do
			for k = (z - r) // 40, (z + r) // 40 do
				for _, c in taken[`{i} {k}`] or {} do
					if (c[1] - x) ^ 2 + (c[2] - z) ^ 2 < (c[3] + r) ^ 2 then
						return true
					end
				end
			end
		end
		return false
	end
	local function put(asset: string, cf: CFrame, scale: number?): Model?
		local model = Meshes.place(folder, asset, cf, { scale = Vector3.one * (scale or 1) })
		if model then
			placed += 1
		end
		return model
	end
	-- stood on the ground, turned any way
	local function plant(entry, x: number, z: number): boolean
		local scale = rng:NextNumber(entry[3], entry[4])
		local room = entry[2] * scale
		if crowded(x, z, room) or not isOpen(kit, x, z, room) then
			return false
		end
		local y, normal = surface(x, z)
		if not y or y < -0.5 or normal.Y < 0.9 then
			return false
		end
		claim(x, z, room)
		put(entry[1], CFrame.new(x, y - 0.1, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), scale)
		return true
	end

	-----------------------------------------------------------------------------------------------
	-- by hand first: the rest grows round it
	-----------------------------------------------------------------------------------------------
	for _, l in LANDMARKS do
		local overRoad = l[1] == "MesaArch" and l[5] > 1.5
		if not overRoad and not isOpen(kit, l[2], l[3], l[6] * 0.8) then
			table.insert(missing, `{l[1]} at {l[2]}, {l[3]}`)
			continue
		end
		put(l[1], CFrame.new(l[2], 0, l[3]) * CFrame.Angles(0, math.rad(l[4]), 0), l[5])
		claim(l[2], l[3], l[6])
	end
	for _, b in BILLBOARDS do
		local model = put("TrailBillboard", CFrame.new(b[1], 0, b[2]) * CFrame.Angles(0, math.rad(b[3]), 0))
		claim(b[1], b[2], 17)
		local board = model and model:FindFirstChild("Face")
		if board then
			-- (the top two thirds and the bottom third, as two boards of their own)
			for i, line in { b[4], b[5] } do
				local panel = kit.part(folder, {
					Name = "BillboardText",
					Size = Vector3.new(board.Size.X - 2, if i == 1 then 5 else 2.6, 0.05),
					CFrame = board.CFrame * CFrame.new(0, if i == 1 then 1.3 else -3, -board.Size.Z / 2 - 0.04),
					Color = board.Color,
					CanCollide = false,
					CanQuery = false,
					CastShadow = false,
				})
				kit.letterSign(panel, Enum.NormalId.Front, Vector2.new(panel.Size.X, panel.Size.Y) * 20, line, Enum.Font.GothamBlack, if i == 1 then rgb(255, 244, 214) else rgb(255, 204, 112), 0.2)
			end
		end
	end
	for _, r in RAMADAS do
		put("TrailRamada", CFrame.new(r[1], 0, r[2]) * CFrame.Angles(0, math.rad(r[3]), 0))
		claim(r[1], r[2], 16)
	end
	for _, f in FENCES do
		local from, to = Vector3.new(f[1], 0, f[2]), Vector3.new(f[3], 0, f[4])
		local along, length = (to - from).Unit, (to - from).Magnitude
		local count = math.floor(length / 12)
		for i = 0, count - 1 do
			local at = from + along * (i * 12 + 6)
			-- (here and there a length has gone)
			if kit.offRoads(at, 8) and rng:NextNumber() > 0.1 then
				put("TrailFence", CFrame.fromMatrix(at, along, Vector3.yAxis))
				claim(at.X, at.Z, 6)
			end
		end
	end
	for i, b in BEDS do
		for k, e in { { "CactusBarrel", 0, 0, 1.2 }, { "DesertAgave", 6.5, 3, 1.2 }, { "DesertAgave", -6.5, -2, 1 }, { "DesertAgaveTall", 1, -7, 1.1 }, { "RockSandA", -2, 8, 0.9 }, { "DesertPoppies", 6.5, -5, 1.1 } } do
			local x, z = b[1] + e[2], b[2] + e[3]
			if kit.offRoads(Vector3.new(x, 0, z), 3) then
				put(e[1], CFrame.new(x, -0.1, z) * CFrame.Angles(0, i * 1.7 + k, 0), e[4])
			end
		end
		claim(b[1], b[2], 13)
	end

	-----------------------------------------------------------------------------------------------
	-- sand against the walls and along the roads
	-----------------------------------------------------------------------------------------------
	local function drifts(from: Vector3, to: Vector3, step: number, offset: number)
		local long = (to - from).Magnitude
		local along = (to - from).Unit
		local out = Vector3.new(-along.Z, 0, along.X)
		for d = step / 2, long, step do
			local at = from + along * (d + rng:NextNumber(-0.35, 0.35) * step) + out * offset
			local s = rng:NextNumber(0.7, 1.4)
			-- (it's the sand's color, so only where the ground is too)
			if dryness(at.X, at.Z) > 0.8 and rng:NextNumber() < 0.75 and not crowded(at.X, at.Z, 4) and kit.offRoads(at, 1) then
				local tilt = CFrame.fromMatrix(Vector3.new(at.X, surface(at.X, at.Z) or 0, at.Z), along, Vector3.yAxis)
				local turn, high = rng:NextNumber(-0.12, 0.12), rng:NextNumber(0.8, 1.6)
				-- (clear of the junctions, where the curbs curve out, and of any other road)
				local clear = offset == 0 or math.min(d, long - d) > 36
				for _, tip in { -9 * s, 9 * s } do
					clear = clear and kit.offRoads(at + along * tip, 2)
				end
				if clear then
					Meshes.place(folder, "SandDrift", tilt * CFrame.Angles(0, turn, 0), { scale = Vector3.new(s, high, s * 0.9) })
				end
			end
		end
	end
	for _, w in WALLS do
		drifts(Vector3.new(w[1], 0, w[2]), Vector3.new(w[3], 0, w[4]), 26, 0)
	end
	for _, line in kit.roadLines() do
		local mid = (line.a + line.b) / 2
		if within(REGION, mid.X, mid.Z, 0) and not within(TOWNS[1], mid.X, mid.Z, 0) and not within(TOWNS[2], mid.X, mid.Z, 0) then
			for _, side in { -1, 1 } do
				drifts(line.a, line.b, 34, side * (line.half + 4))
			end
		end
	end

	-----------------------------------------------------------------------------------------------
	-- and everything that grows by itself
	-----------------------------------------------------------------------------------------------
	local function scatter(zones, tries: number, clumps: number, reach: number)
		for n = 1, tries do
			if n % 150 == 0 then
				task.wait()
			end
			local x, z = rng:NextNumber(REGION[1], REGION[3]), rng:NextNumber(REGION[2], REGION[4])
			local dry = dryness(x, z)
			local entry = if within(LEVEL, x, z, 0) then choose(rng, zones, dry) else nil
			-- (fewer out where nobody drives past)
			if not entry or (kit.offRoads(Vector3.new(x, 0, z), 170) and rng:NextNumber() < 0.5) then
				continue
			end
			if plant(entry, x, z) then
				for _ = 1, rng:NextInteger(0, clumps) do
					local a, r = rng:NextNumber() * math.pi * 2, rng:NextNumber(0.4, 1) * reach
					local more = if rng:NextNumber() < 0.6 then entry else choose(rng, zones, dry)
					plant(more, x + math.cos(a) * r, z + math.sin(a) * r)
				end
			end
		end
	end
	scatter(BIG, 700, 2, 34)
	scatter(SMALL, 1000, 4, 15)

	kit.flush(folder, map)
	return `Drylands: {painted} voxels painted, {#dunes} dunes, {cleared} of the plains' plants cleared, {placed} things put down{if #missing > 0 then `, no room for {table.concat(missing, "; ")}` else ""}`
end

return Drylands
