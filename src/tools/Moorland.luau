--!nocheck
-- The country round Slackwater and the docks. The green runs out on the way to either: round
-- Slackwater into a gray salt fen (peat, black pools, reeds, dead and leaning trees, a beach of
-- shingle), and round the docks into cinders and dry scrub with what's been dumped there. How far gone
-- the ground is comes from Shared/Mood, which the light goes by as well. Built over the finished map
-- with its own random seeds, like Tools.Drylands. MapBuilder passes in its helpers (`kit`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JobSites = require(script.Parent.JobSites)
local Meshes = require(script.Parent.Meshes)
local ParkedCars = require(script.Parent.ParkedCars)
local Mood = require(ReplicatedStorage.Shared.Mood)

local Moorland = {}

local rgb = Color3.fromRGB

-- as in MapBuilder: terrain shows its surface this far above where its fill ends
local LIFT = 2
local VOXEL = 4
-- what's looked at: { x0, z0, x1, z1 }
local AIRSTRIP = { 1430, 1370, 2420, 1700 }
local REGION = { 1536, -1664, 4096, 2688 }

-- the grass, by how far gone it is
local GROUND = {
	gloom = {
		{ slot = 23, from = 0.06, color = rgb(92, 143, 70) },
		{ slot = 24, from = 0.19, color = rgb(92, 127, 72) },
		{ slot = 25, from = 0.33, color = rgb(94, 113, 74) },
		{ slot = 26, from = 0.47, color = rgb(94, 101, 76) },
		{ slot = 27, from = 0.62, color = rgb(86, 89, 76) },
		{ slot = 28, from = 0.8, color = rgb(75, 76, 73) },
	},
	smog = {
		{ slot = 29, from = 0.06, color = rgb(114, 157, 77) },
		{ slot = 30, from = 0.22, color = rgb(130, 149, 86) },
		{ slot = 31, from = 0.4, color = rgb(130, 134, 98) },
		{ slot = 32, from = 0.58, color = rgb(123, 120, 106) },
		{ slot = 33, from = 0.78, color = rgb(109, 107, 107) },
	},
}
-- bare peat, in patches of the fen
local PEAT = { slot = 34, color = rgb(56, 54, 57) }
-- and the beach
local SHINGLE = {
	{ slot = 35, from = 0.16, color = rgb(204, 184, 148) },
	{ slot = 36, from = 0.42, color = rgb(164, 157, 147) },
	{ slot = 37, from = 0.7, color = rgb(122, 121, 124) },
}
local WATER = rgb(36, 44, 50)

function Moorland.materials()
	local terrain = workspace.Terrain
	for _, bands in GROUND do
		for _, band in bands do
			terrain:SetMaterialSlot(band.slot, Enum.Material.LeafyGrass, "FlatLeafyGrass", band.color)
		end
	end
	terrain:SetMaterialSlot(PEAT.slot, Enum.Material.LeafyGrass, "FlatLeafyGrass", PEAT.color)
	for _, band in SHINGLE do
		terrain:SetMaterialSlot(band.slot, Enum.Material.Sand, "", band.color)
	end
end

local function wander(x: number, z: number): number
	return math.noise(x / 260, z / 260, 11.3) * 0.26 + math.noise(x / 84, z / 84, 4.1) * 0.13 + math.noise(x / 26, z / 26, 9.7) * 0.05
end

-- Which of the two it is at a point, and how far gone.
local function moodAt(x: number, z: number): (string, number)
	local gloom, smog = Mood.at("gloom", x, z), Mood.at("smog", x, z)
	if gloom <= 0 and smog <= 0 then
		return "gloom", 0
	end
	local n = wander(x, z)
	local kind = if gloom + math.noise(x / 60, z / 60, 2.2) * 0.12 > smog then "gloom" else "smog"
	local base = math.max(gloom, smog)
	-- (it only wanders where it's begun, so it never starts out of nowhere)
	return kind, math.clamp(base + n * math.min(1, base * 5), 0, 1)
end

local function bandOf(bands, t: number): number?
	local slot
	for _, band in bands do
		if t >= band.from then
			slot = band.slot
		end
	end
	return slot
end

local function within(r: { number }, x: number, z: number, margin: number): boolean
	return x > r[1] - margin and x < r[3] + margin and z > r[2] - margin and z < r[4] + margin
end

-- Off the airfield and wherever a job is done, by `room`.
local function isFree(x: number, z: number, room: number): boolean
	if within(AIRSTRIP, x, z, room) then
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

local function isOpen(kit, x: number, z: number, room: number): boolean
	return isFree(x, z, room)
		and kit.offRoads(Vector3.new(x, 0, z), room)
		and #workspace:GetPartBoundsInBox(CFrame.new(x, 6, z), Vector3.new(room * 2, 11, room * 2)) == 0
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
-- The ground
---------------------------------------------------------------------------------------------------

type Pool = { x: number, z: number, long: number, wide: number, cos: number, sin: number }

-- Shallow pools on the flat of the fen: hollows in the ground with still, dark water in them.
local function layPools(kit): { Pool }
	local rng = Random.new(5107)
	local pools = {}
	for _ = 1, 1400 do
		if #pools >= 34 then
			break
		end
		local x, z = rng:NextNumber(2560, 3560), rng:NextNumber(380, 2160)
		local kind, t = moodAt(x, z)
		local long = rng:NextNumber(18, 44)
		if kind ~= "gloom" or t < 0.42 then
			continue
		end
		local clear = isOpen(kit, x, z, long + 7)
		for _, p in pools do
			clear = clear and (p.x - x) ^ 2 + (p.z - z) ^ 2 > (p.long + long + 16) ^ 2
		end
		for i = 0, 7 do
			local a = i * math.pi / 4
			local y = clear and surface(x + math.cos(a) * long, z + math.sin(a) * long)
			-- (the hills' feet are out: water lies level)
			clear = clear and y ~= nil and y > -1.5 and y < 0.7
		end
		if clear then
			local turn = rng:NextNumber(0, math.pi)
			table.insert(pools, { x = x, z = z, long = long, wide = long * rng:NextNumber(0.5, 0.85), cos = math.cos(turn), sin = math.sin(turn) })
		end
	end
	return pools
end

-- How far down the ground goes at a point, and whether it's in or by a pool.
local function poolDepth(pools: { Pool }, x: number, z: number): (number, boolean)
	for _, p in pools do
		local dx, dz = x - p.x, z - p.z
		if math.abs(dx) < p.long + 8 and math.abs(dz) < p.long + 8 then
			local u, v = (dx * p.cos + dz * p.sin) / p.long, (dz * p.cos - dx * p.sin) / p.wide
			-- (a ragged edge)
			local q = math.sqrt(u * u + v * v) + math.noise(x / 13, z / 13, 6.6) * 0.3
			if q < 1 then
				return 3.4 * math.min(1, (1 - q) * 2.2), true
			elseif q < 1.22 then
				return 0, true
			end
		end
	end
	return 0, false
end

-- Paints the ground and hollows out the pools. Only the plain's grass, the mountains' feet, the beach
-- and its own slots are touched, so running it again is safe.
local function shape(kit, pools: { Pool }): number
	local terrain = workspace.Terrain
	local ground, sand = { [kit.grassSlot] = true, [PEAT.slot] = true }, { [kit.sandSlot] = true }
	for _, bands in GROUND do
		for _, band in bands do
			ground[band.slot] = true
		end
	end
	for _, band in SHINGLE do
		sand[band.slot] = true
	end
	-- (Tools.Landscape's turf: painted over where it's gone, otherwise left as it is)
	local TURF = { [43] = true, [44] = true }
	local painted = 0
	local CHUNK = 256
	local y0, y1 = -32, 64
	local top = (0 - y0) / VOXEL -- the layer whose top is at 0
	for cx = REGION[1], REGION[3] - 1, CHUNK do
		for cz = REGION[2], REGION[4] - 1, CHUNK do
			local region = Region3.new(Vector3.new(cx, y0, cz), Vector3.new(cx + CHUNK, y1, cz + CHUNK))
			local channels = terrain:ReadVoxelChannels(region, VOXEL, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
			local material, occupancy = channels.SolidMaterialIndex, channels.SolidOccupancy
			local before = painted
			for i = 1, #material do
				local x = cx + (i - 0.5) * VOXEL
				for k = 1, #material[i][1] do
					local z = cz + (k - 0.5) * VOXEL
					local kind, t = moodAt(x, z)
					local band = bandOf(GROUND[kind], t)
					local depth, wet = 0, false
					if kind == "gloom" and t > 0.3 then
						depth, wet = poolDepth(pools, x, z)
						if wet or t > 0.44 and math.noise(x / 46, z / 46, 17.5) > 0.42 - t * 0.14 then
							band = PEAT.slot
						end
					end
					local beach = bandOf(SHINGLE, if kind == "gloom" then t else t * 0.6)
					for j = 1, #material[i] do
						local now = material[i][j][k]
						local want = if ground[now] then band or kit.grassSlot elseif sand[now] then beach or kit.sandSlot elseif TURF[now] then band or now else now
						if want ~= now then
							material[i][j][k] = want
							painted += 1
						end
					end
					if depth > 0 and ground[material[i][top][k]] then
						for j = top - 1, top do
							local fill = math.clamp((-depth - LIFT - (y0 + (j - 1) * VOXEL)) / VOXEL, 0, 1)
							occupancy[i][j][k] = fill
							if fill == 0 then
								material[i][j][k] = 0
							end
						end
						painted += 1
					end
				end
			end
			if painted > before then
				terrain:WriteVoxelChannels(region, VOXEL, { SolidMaterialIndex = material, SolidOccupancy = occupancy, LiquidOccupancy = channels.LiquidOccupancy })
			end
			task.wait()
		end
	end
	return painted
end

-- Fills last time's pools back in, so a rebuild starts level.
local function fillPools(map: Instance, kit)
	local old = map:FindFirstChild("Moorland")
	for _, p in (if old then old:GetDescendants() else {}) do
		if p.Name == "PoolWater" then
			local at, r = p.Position, p.Size.X / 2 + 4
			local region = Region3.new(Vector3.new(at.X - r, -8, at.Z - r), Vector3.new(at.X + r, 0, at.Z + r)):ExpandToGrid(VOXEL)
			local corner = region.CFrame.Position - region.Size / 2
			local size = region.Size / VOXEL
			local c = workspace.Terrain:ReadVoxelChannels(region, VOXEL, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
			for i = 1, size.X do
				for k = 1, size.Z do
					for j = 1, size.Y do
						local fill = math.clamp((-LIFT - (corner.Y + (j - 1) * VOXEL)) / VOXEL, 0, 1)
						if c.SolidOccupancy[i][j][k] < fill then
							c.SolidOccupancy[i][j][k] = fill
							c.SolidMaterialIndex[i][j][k] = kit.grassSlot
						end
					end
				end
			end
			workspace.Terrain:WriteVoxelChannels(region, VOXEL, { SolidMaterialIndex = c.SolidMaterialIndex, SolidOccupancy = c.SolidOccupancy, LiquidOccupancy = c.LiquidOccupancy })
		end
	end
end

---------------------------------------------------------------------------------------------------
-- What grows, and what's been left
---------------------------------------------------------------------------------------------------

local DEAD = { Trunk = rgb(104, 96, 94), Roots = rgb(84, 78, 78) }
local BLACK = { Trunk = rgb(70, 65, 68), Roots = rgb(58, 54, 58) }
local MURK = { Leaves = rgb(80, 90, 62), LeavesDark = rgb(62, 71, 54), LeavesLight = rgb(100, 106, 72), Trunk = rgb(76, 68, 66) }
local FIR = { Leaves = rgb(50, 78, 70), LeavesShade = rgb(38, 60, 58), Trunk = rgb(72, 64, 62) }
local RUSSET = { Leaves = rgb(112, 92, 64), LeavesShade = rgb(88, 72, 56), Trunk = rgb(176, 172, 168), Bark = rgb(62, 56, 58) }
local REED = { Grass = rgb(144, 135, 98), GrassDry = rgb(112, 104, 80), GrassLight = rgb(170, 160, 120), Seeds = rgb(104, 78, 62) }
local HEATHER = { Leaves = rgb(92, 96, 78), LeavesDark = rgb(74, 78, 66), LeavesLight = rgb(112, 112, 92), Blossom = rgb(128, 98, 140), Twigs = rgb(78, 68, 64) }
local BRACKEN = { Leaves = rgb(102, 86, 60) }
local LOG = { Body = rgb(82, 74, 72), Caps = rgb(168, 160, 142), Leaves = rgb(86, 98, 68), LogEnds = rgb(142, 130, 114), Stalks = rgb(190, 184, 168) }
local STONE = { Rock = rgb(110, 110, 114), RockDark = rgb(82, 82, 88), RockPale = rgb(142, 142, 142) }
local CINDER = { Rock = rgb(142, 132, 122), RockDark = rgb(112, 104, 100), RockPale = rgb(170, 160, 146) }
local STRAW = { Grass = rgb(190, 172, 108), GrassDry = rgb(160, 138, 88), GrassLight = rgb(212, 196, 138), Seeds = rgb(214, 200, 160) }
local DUSTY = { Leaves = rgb(136, 144, 108), LeavesDark = rgb(110, 118, 90), LeavesLight = rgb(162, 166, 128), Blossom = rgb(196, 176, 120), Twigs = rgb(116, 102, 88) }
local DRYOAK = { Leaves = rgb(126, 134, 74), LeavesDark = rgb(100, 108, 64), LeavesLight = rgb(152, 154, 90), Trunk = rgb(108, 90, 76) }

-- { asset, room, smallest, biggest scale, how likely, colors }, by how far gone it is: the big things...
local BIG = {
	gloom = {
		{ 0.1, { { "DesertOakB", 10, 0.85, 1.2, 3, MURK }, { "TreeBirch", 7, 0.8, 1.1, 2, RUSSET }, { "FirYoung", 6, 0.9, 1.4, 2, FIR } } },
		{ 0.34, { { "DesertOakB", 10, 0.75, 1, 2, MURK }, { "TreeBirch", 7, 0.7, 1, 2, RUSSET }, { "DesertSnag", 6, 1.1, 1.8, 3, DEAD }, { "FirTall", 8, 0.6, 0.85, 1.5, FIR }, { "FallenLog", 9, 0.8, 1.1, 1, LOG } } },
		{ 0.58, { { "DesertSnag", 6, 1.1, 2, 5, BLACK }, { "DesertSnag", 6, 0.9, 1.5, 3, DEAD }, { "RockSandA", 6, 0.7, 1.3, 2, STONE }, { "FallenLog", 9, 0.8, 1.2, 1.5, LOG }, { "TreeBirch", 7, 0.7, 0.9, 0.8, RUSSET } } },
	},
	smog = {
		{ 0.1, { { "DesertOakB", 10, 0.8, 1.1, 4, DRYOAK }, { "FirYoung", 6, 0.8, 1.2, 1, FIR } } },
		{ 0.4, { { "DesertOakB", 10, 0.7, 0.95, 2, DRYOAK }, { "DesertSnag", 6, 0.9, 1.4, 2, DEAD }, { "RockSandA", 6, 0.7, 1.2, 2, CINDER } } },
		{ 0.66, { { "RockSandA", 6, 0.7, 1.4, 2, CINDER }, { "DesertSnag", 6, 0.8, 1.2, 1, DEAD }, { "Tires", 6, 1, 1.2, 1.2 }, { "Drums", 6, 1, 1, 1 }, { "Pallets", 5, 1, 1, 1 } } },
	},
}
-- ...and what comes up between them
local SMALL = {
	gloom = {
		{ 0.1, { { "DesertGrassTall", 4, 0.8, 1.2, 3, REED }, { "Fern", 4, 0.8, 1.3, 2, BRACKEN }, { "DesertSage", 4, 0.8, 1.2, 1.5, HEATHER } } },
		{ 0.4, { { "DesertGrassTall", 4, 0.9, 1.5, 5, REED }, { "DesertGrass", 3, 0.9, 1.4, 3, REED }, { "Fern", 4, 0.8, 1.2, 1.5, BRACKEN }, { "DesertSage", 4, 0.8, 1.3, 2, HEATHER }, { "DesertSageB", 4, 0.8, 1.3, 2, HEATHER } } },
	},
	smog = {
		{ 0.1, { { "DesertGrass", 3, 0.9, 1.3, 4, STRAW }, { "DesertSage", 4, 0.8, 1.2, 2, DUSTY } } },
		{ 0.45, { { "DesertGrass", 3, 0.8, 1.2, 4, STRAW }, { "DesertSage", 4, 0.7, 1.2, 2, DUSTY }, { "DesertSageB", 4, 0.7, 1.2, 2, DUSTY } } },
	},
}

-- By hand, on the way in: { asset, x, z, degrees, scale, colors }
local LEFT = {
	{ "RustyCar", 2640, 1533, 62, 1 }, { "Tires", 2654, 1540, 20, 1 },
	{ "SlackJunk", 2905, 1466, 170, 1 }, { "RustyCar", 3386, 640, 205, 1 },
	{ "SlackJunk", 3372, 652, 40, 1 }, { "RustyCar", 3060, 1538, 250, 1 },
	{ "RockStack", 2600, 1462, 40, 0.8, STONE }, { "RockStack", 3346, 740, 100, 0.7, STONE },
}
-- the ways in, for the old fences and the poles beside them: { x0, z0, x1, z1 }
local WAYS = { { 2570, 1500, 3130, 1500 }, { 2438, 1200, 2450, 1290 }, { 2458, 1322, 2512, 1480 }, { 3312, 548, 3408, 772 } }

local function choose(rng: Random, zones, t: number)
	local list
	for _, zone in zones do
		if t >= zone[1] then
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

-- A color a thing has on the way to the one it'd have right in the middle. (The first is kept on it, so
-- doing it again doesn't add up.)
local function fade(p: BasePart, to: Color3, t: number)
	local was = p:GetAttribute("GreenColor") or p.Color
	p:SetAttribute("GreenColor", was)
	p.Color = was:Lerp(to, t)
end

-- The plains' trees and bushes, out of the far-gone part; the ones that stay on lose their color.
local function clearPlains(map: Instance, kit): (number, number)
	local rng = Random.new(5108)
	local cleared, faded = 0, 0
	for _, name in { "Greenery", "Outskirts" } do
		local folder = map:FindFirstChild(name)
		for _, d in (if folder then folder:GetDescendants() else {}) do
			if d:IsA("Model") and kit.isNature(d.Name) then
				local p = d:GetPivot().Position
				local kind, t = moodAt(p.X, p.Z)
				if t > 0.3 + rng:NextNumber() * 0.14 then
					d:Destroy()
					cleared += 1
				elseif t > 0.04 then
					for _, part in d:GetChildren() do
						if part:IsA("BasePart") and part.Name ~= "Trunk" and part.Name ~= "Rock" then
							fade(part, if kind == "gloom" then rgb(82, 94, 66) else rgb(140, 144, 92), math.min(1, t * 2.4))
						end
					end
					faded += 1
				end
			end
		end
	end
	return cleared, faded
end

-- The beach's own pieces of sand, to match the shingle under them.
local function grayBeach(map: Instance)
	local beach = map:FindFirstChild("Beach")
	for _, p in (if beach then beach:GetDescendants() else {}) do
		if p:IsA("BasePart") and (p.Name == "Sand" or p.Name == "Grass") then
			local kind, t = moodAt(p.Position.X, p.Position.Z)
			if t > 0.06 then
				t = if kind == "gloom" then t else t * 0.6
				fade(p, if p.Name == "Sand" then rgb(122, 121, 124) else rgb(110, 106, 82), math.min(1, t * 1.25))
			end
		end
	end
end

function Moorland.build(map: Instance, kit): string
	Moorland.materials()
	fillPools(map, kit)
	local old = map:FindFirstChild("Moorland")
	if old then
		old:Destroy()
	end
	local cleared, faded = clearPlains(map, kit)
	grayBeach(map)
	local pools = layPools(kit)
	local painted = shape(kit, pools)

	local folder = Instance.new("Folder")
	folder.Name = "Moorland"
	local rng = Random.new(5109)
	local placed = 0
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
	local function put(asset: string, cf: CFrame, scale: number?, tints)
		if Meshes.place(folder, asset, cf, { scale = Vector3.one * (scale or 1), tints = tints }) then
			placed += 1
		end
	end
	local function plant(entry, x: number, z: number): boolean
		local scale = rng:NextNumber(entry[3], entry[4])
		local room = entry[2] * scale
		if crowded(x, z, room) or not isOpen(kit, x, z, room) then
			return false
		end
		local y, normal = surface(x, z)
		if not y or y < -0.7 or normal.Y < 0.86 then
			return false
		end
		claim(x, z, room)
		-- (nothing stands quite straight out here)
		local lean = if entry[1] == "DesertSnag" or entry[1] == "TreeBirch" then rng:NextNumber(0, 0.16) else 0
		put(entry[1], CFrame.new(x, y - 0.1 - lean * 2, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * CFrame.Angles(lean, 0, 0), scale, entry[6])
		return true
	end

	for _, p in pools do
		local across = p.long * 2 + 6
		kit.part(folder, {
			Name = "PoolWater",
			Size = Vector3.new(across, 0.2, across),
			CFrame = CFrame.new(p.x, -1.25, p.z),
			Color = WATER,
			Material = Enum.Material.SmoothPlastic,
			Reflectance = 0.06,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
			CastShadow = false,
		})
		claim(p.x, p.z, p.wide)
		-- reeds round the edge, thicker on one side
		local turn = rng:NextNumber(0, math.pi * 2)
		for _ = 1, 9 do
			local a = turn + rng:NextNumber(-1.5, 1.5)
			local u, v = math.cos(a) * p.long * 1.08, math.sin(a) * p.wide * 1.08
			local x, z = p.x + u * p.cos - v * p.sin, p.z + u * p.sin + v * p.cos
			local y = surface(x, z)
			if y and y > -2.4 and kit.offRoads(Vector3.new(x, 0, z), 4) then
				put("DesertGrassTall", CFrame.new(x, y - 0.2, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), rng:NextNumber(1.1, 1.7), REED)
			end
		end
	end
	for _, l in LEFT do
		if isOpen(kit, l[2], l[3], 6) then
			local y = surface(l[2], l[3]) or 0
			local at = CFrame.new(l[2], y - 0.15, l[3]) * CFrame.Angles(0, math.rad(l[4]), 0)
			if l[1] == "RustyCar" then
				ParkedCars.wreck(folder, at, ParkedCars.seedAt(at))
			else
				put(l[1], at, l[5], l[6])
			end
			claim(l[2], l[3], 9)
		end
	end
	for w, way in WAYS do
		local from, to = Vector3.new(way[1], 0, way[2]), Vector3.new(way[3], 0, way[4])
		local along, length = (to - from).Unit, (to - from).Magnitude
		local out = Vector3.new(-along.Z, 0, along.X) * (if w % 2 == 0 then -1 else 1)
		for d = 12, length - 12, 12 do
			local at = from + along * d + out * 34
			-- (more gone than standing)
			if math.noise(d / 50, w * 7.7, 1.5) > -0.05 and rng:NextNumber() > 0.15 and isOpen(kit, at.X, at.Z, 5) and not crowded(at.X, at.Z, 6) then
				local y = surface(at.X, at.Z) or 0
				put("SlackFence", CFrame.fromMatrix(at + Vector3.new(0, y - 0.1, 0), along, Vector3.yAxis) * CFrame.Angles(rng:NextNumber(-0.12, 0.12), 0, rng:NextNumber(-0.03, 0.03)), 1)
				claim(at.X, at.Z, 6)
			end
		end
		for d = 30, length - 20, 96 do
			local at = from + along * d - out * 32
			if isOpen(kit, at.X, at.Z, 4) and not crowded(at.X, at.Z, 4) then
				local y = surface(at.X, at.Z) or 0
				put("SlackPole", CFrame.fromMatrix(at + Vector3.new(0, y - 0.5, 0), out, Vector3.yAxis) * CFrame.Angles(rng:NextNumber(-0.08, 0.08), 0, rng:NextNumber(-0.1, 0.1)), 1)
				claim(at.X, at.Z, 5)
			end
		end
	end

	local function scatter(zones, tries: number, clumps: number, reach: number)
		for n = 1, tries do
			if n % 150 == 0 then
				task.wait()
			end
			local x, z = rng:NextNumber(REGION[1], 3640), rng:NextNumber(-1500, 2240)
			local kind, t = moodAt(x, z)
			local entry = choose(rng, zones[kind], t)
			-- (fewer out where nobody drives past)
			if not entry or (kit.offRoads(Vector3.new(x, 0, z), 190) and rng:NextNumber() < 0.5) then
				continue
			end
			if plant(entry, x, z) then
				for _ = 1, rng:NextInteger(0, clumps) do
					local a, r = rng:NextNumber() * math.pi * 2, rng:NextNumber(0.4, 1) * reach
					local more = if rng:NextNumber() < 0.6 then entry else choose(rng, zones[kind], t)
					plant(more, x + math.cos(a) * r, z + math.sin(a) * r)
				end
			end
		end
	end
	scatter(BIG, 900, 2, 32)
	scatter(SMALL, 1300, 4, 15)

	kit.flush(folder, map)
	return `Moorland: {painted} voxels painted, {#pools} pools, {cleared} of the plains' plants cleared and {faded} faded, {placed} things put down`
end

return Moorland
