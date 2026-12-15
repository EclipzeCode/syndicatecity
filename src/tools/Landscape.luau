--!nocheck
-- v0.8 The lie of the land, built over the finished map with its own random seeds: the mountains
-- north of the docks, the rocky riverbanks, greenery in the empty stretches, and the motel's and
-- the gas station's paved blocks.
--
-- The rock is three shades of one terrain material, in slots of their own (Terrain:SetMaterialSlot),
-- so it can lie in bands. MapBuilder passes in its helpers (`kit`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)

local Landscape = {}

local rgb = Color3.fromRGB

-- as in MapBuilder: terrain shows its surface this far above where its fill ends
local LIFT = 2
local VOXEL = 4
local SEA_FLOOR = -26
local WATER_TOP = -8

local ROCK_SLOTS = {
	{ slot = 40, color = rgb(144, 135, 130) }, -- the main rock
	{ slot = 41, color = rgb(108, 100, 102) }, -- darker bands
	{ slot = 42, color = rgb(186, 178, 168) }, -- pale bands, and the tops
	{ slot = 43, color = rgb(112, 178, 86) }, -- grass on the mountains, a little deeper than the plain's
}
local ROCK, ROCK_DARK, ROCK_PALE, TURF = 40, 41, 42, 43

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

function Landscape.materials()
	local terrain = workspace.Terrain
	for _, def in ROCK_SLOTS do
		if def.slot == TURF then
			terrain:SetMaterialSlot(def.slot, Enum.Material.LeafyGrass, "FlatLeafyGrass", def.color)
		else
			terrain:SetMaterialSlot(def.slot, Enum.Material.Slate, "", def.color)
		end
	end
end

local terrainRay = RaycastParams.new()
terrainRay.FilterType = Enum.RaycastFilterType.Include
terrainRay.FilterDescendantsInstances = { workspace.Terrain }
terrainRay.IgnoreWater = true

-- The ground as the terrain shows it: where, and which way it faces.
local function surface(x: number, z: number): (Vector3?, Vector3?)
	local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -500, 0), terrainRay)
	if hit then
		return hit.Position, hit.Normal
	end
	return nil, nil
end

-- A rock tipped any old way, for cliffs and banks.
-- `tall` stretches it upward.
local function boulder(parent: Instance, kit, rng: Random, position: Vector3, scale: number, tall: number?)
	local template = kit.natureTemplate(({ "RockA", "RockB", "RockC" })[rng:NextInteger(1, 3)])
	if not template then
		return
	end
	local model = template:Clone()
	model:ScaleTo(scale)
	if tall then
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				p.Size *= Vector3.new(1, tall, 1)
				p.Color = ROCK_SLOTS[rng:NextInteger(1, 2)].color:Lerp(p.Color, 0.5)
			end
		end
	end
	-- (the moss lies flat on top, which these aren't)
	local moss = model:FindFirstChild("Moss")
	if moss then
		moss:Destroy()
	end
	local tip = CFrame.Angles(math.rad(rng:NextNumber(-42, 42)), 0, math.rad(rng:NextNumber(-42, 42)))
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0) * tip)
	model.Parent = parent
end

-- The slot a default terrain material is in.
function Landscape.slotOf(material: Enum.Material): number
	for slot = 2, 22 do
		local def = workspace.Terrain:GetMaterialSlot(slot)
		if def == material then
			return slot
		end
	end
	error(`no terrain slot for {material}`)
end

local function grid(nx: number, ny: number)
	local out = table.create(nx)
	for i = 1, nx do
		out[i] = table.create(ny)
		for j = 1, ny do
			out[i][j] = {}
		end
	end
	return out
end

-- Which shade of rock shows at a height: bands that dip and wander.
local function strata(x: number, y: number, z: number): number
	local n = (y + math.noise(x / 130, z / 130, 8.1) * 34) / 17
	local f = n % 3
	return if f < 1.5 then ROCK elseif f < 2.2 then ROCK_DARK else ROCK_PALE
end

---------------------------------------------------------------------------------------------------
-- The mountains north of the docks
---------------------------------------------------------------------------------------------------

-- { x, z, radius, height }
local PEAKS = {
	{ 1600, -2130, 300, 150 },
	{ 1870, -1850, 320, 190 },
	{ 2230, -2120, 360, 235 },
	{ 2260, -1600, 280, 140 },
	{ 2600, -1830, 350, 205 },
	{ 2930, -2120, 350, 225 },
	{ 2920, -1560, 270, 130 },
	{ 3220, -1840, 260, 165 },
}
local RANGE = { 1300, -2492, 3456, -1235 }
-- the stretches of Ridge Road that run past
local ROAD = { { Vector2.new(1350, -1650), Vector2.new(2000, -1150) }, { Vector2.new(500, -1450), Vector2.new(1350, -1650) } }

-- How high the mountains stand at a point (0 outside them).
local function mountainAt(x: number, z: number): number
	if x < RANGE[1] or x > RANGE[3] or z < RANGE[2] or z > RANGE[4] then
		return 0
	end
	local wx = x + math.noise(x / 110, z / 110, 1.3) * 70
	local wz = z + math.noise(x / 110, z / 110, 5.7) * 70
	local sum = 0
	for _, p in PEAKS do
		local dx, dz = wx - p[1], wz - p[2]
		local d = math.sqrt(dx * dx + dz * dz) / p[3]
		if d < 1 then
			local h = p[4] * (1 - d) ^ 1.35
			sum += h * h
		end
	end
	-- (peaks blend where they overlap)
	local h = math.sqrt(sum)
	if h <= 0 then
		return 0
	end
	-- ridges and gullies
	local ridge = 1 - math.abs(math.noise(x / 85, z / 85, 3.3)) * 2.4
	h += ridge * 26 * smooth(8, 60, h) + math.noise(x / 24, z / 24, 9.9) * 20 * smooth(12, 50, h)
	-- stepped, so there are cliffs and ledges rather than one even slope
	local STEP = 24
	local t = h / STEP
	local ledge = (math.floor(t) + smooth(0.45, 1, t % 1)) * STEP
	h += (ledge - h) * 0.75 * smooth(10, 30, h) * (1 - 0.6 * smooth(110, 170, h))
	-- clear of the road, the docks and the edges of the ground
	local here = Vector2.new(x, z)
	local away = math.huge
	for _, road in ROAD do
		local ab = road[2] - road[1]
		local s = math.clamp((here - road[1]):Dot(ab) / ab:Dot(ab), 0, 1)
		away = math.min(away, (here - road[1] - ab * s).Magnitude)
	end
	h *= smooth(34, 130, away)
	h *= smooth(RANGE[1], RANGE[1] + 130, x) * smooth(-RANGE[3], -RANGE[3] + 130, -x)
	h *= smooth(RANGE[2], RANGE[2] + 110, z) * smooth(-RANGE[4], -RANGE[4] + 150, -z)
	return math.max(h, 0)
end

function Landscape.mountains(map: Instance, kit)
	local terrain = workspace.Terrain
	-- the woods that were there, under what's coming
	for _, d in map:GetDescendants() do
		if d:IsA("Model") and kit.isNature(d.Name) then
			local p = d:GetPivot().Position
			if mountainAt(p.X, p.Z) > 0.4 then
				d:Destroy()
			end
		end
	end

	local CHUNK = 128
	local n = CHUNK / VOXEL
	local Y0 = -8
	local x0, z0 = math.floor(RANGE[1] / VOXEL) * VOXEL, math.floor(RANGE[2] / VOXEL) * VOXEL
	local written = 0
	for cx = x0, RANGE[3], CHUNK do
		for cz = z0, RANGE[4], CHUNK do
			local heights, top = {}, 0
			-- (a ring wider than the chunk, for the slopes)
			for i = 0, n + 1 do
				heights[i] = {}
				for k = 0, n + 1 do
					local x, z = cx + (i - 0.5) * VOXEL, cz + (k - 0.5) * VOXEL
					local h = mountainAt(x, z)
					heights[i][k] = h
					top = math.max(top, h)
				end
			end
			if top < 0.3 then
				continue
			end
			local layers = math.ceil((top + 8 - Y0) / VOXEL)
			local material, occupancy = grid(n, layers), grid(n, layers)
			for i = 1, n do
				for k = 1, n do
					local x, z = cx + (i - 0.5) * VOXEL, cz + (k - 0.5) * VOXEL
					local h = math.max(heights[i][k], kit.groundHeight(x, z))
					local slope = math.max(math.abs(heights[i + 1][k] - heights[i - 1][k]), math.abs(heights[i][k + 1] - heights[i][k - 1])) / (2 * VOXEL)
					-- grass on the ledges and the lower slopes, bare rock on the cliffs and tops
					local green = slope < 0.46 + math.noise(x / 34, z / 34, 2.2) * 0.25 and h < 120 + math.noise(x / 60, z / 60, 6.1) * 40
					for j = 1, layers do
						local bottom = Y0 + (j - 1) * VOXEL
						local fill = math.clamp((h - LIFT - bottom) / VOXEL, 0, 1)
						occupancy[i][j][k] = fill
						material[i][j][k] = if fill <= 0 then 0
							elseif green and h - bottom < 10 then TURF
							elseif h > 150 and h - bottom < 14 then ROCK_PALE
							else strata(x, bottom, z)
					end
				end
			end
			local region = Region3.new(Vector3.new(cx, Y0, cz), Vector3.new(cx + CHUNK, Y0 + layers * VOXEL, cz + CHUNK))
			terrain:WriteVoxelChannels(region, VOXEL, { SolidMaterialIndex = material, SolidOccupancy = occupancy })
			written += 1
			if written % 3 == 0 then
				task.wait()
			end
		end
	end

	-- pines on the ledges, boulders at the foot of the cliffs
	local folder = Instance.new("Folder")
	folder.Name = "Mountains"
	local rng = Random.new(8801)
	kit.withRng(8802, function()
		local trees, rocks, tries = 0, 0, 0
		while (trees < 250 or rocks < 60) and tries < 5000 do
			tries += 1
			local x, z = rng:NextNumber(RANGE[1], RANGE[3]), rng:NextNumber(RANGE[2], RANGE[4])
			local h = mountainAt(x, z)
			if h < 3 or h > 140 then
				continue
			end
			local at, normal = surface(x, z)
			if not at then
				continue
			end
			if normal.Y > 0.86 and trees < 250 then
				kit.tree(folder, at - Vector3.new(0, 0.6, 0), rng:NextNumber(0.9, 1.7))
				trees += 1
				if trees % 3 == 0 then
					kit.smallProp(folder, if trees % 2 == 0 then "Bush" else "GrassTuft", at + Vector3.new(rng:NextNumber(-3, 3), -0.4, 7), rng:NextNumber(0.9, 1.5))
				end
			elseif normal.Y < 0.8 and normal.Y > 0.5 and rocks < 60 then
				boulder(folder, kit, rng, at - Vector3.new(0, 1.5, 0), rng:NextNumber(1.6, 3.6))
				rocks += 1
			end
		end
	end)
	kit.flush(folder, map)
end

---------------------------------------------------------------------------------------------------
-- The riverbanks
---------------------------------------------------------------------------------------------------

-- where a dock, a jetty or the marina's office needs the old straight bank: { side, z, half width }
local QUAYS = { { -1, -2000, 30 }, { -1, 694, 62 }, { 1, 900, 30 } }

-- 0 next to a quay, 1 well away from them all.
local function wild(side: number, z: number): number
	local out = 1
	for _, q in QUAYS do
		if q[1] == side then
			out = math.min(out, smooth(q[3], q[3] + 44, math.abs(z - q[2])))
		end
	end
	return out
end

-- How far out from the old straight edge the bank breaks off (less than 0: cut back into the land).
local function lipAt(side: number, z: number): number
	local s = side * 37.7
	return math.clamp(-12 + math.noise(z / 31, s) * 12 + math.noise(z / 9, s, 4.4) * 10, -19, -2) * wild(side, z)
end

-- The bank's height `d` studs out from the old straight edge, over the river (less than 0 is back
-- on the land, which is `land` high): a ragged lip, then ledges of rock down to the bed.
local function bankAt(side: number, d: number, z: number, land: number): number
	local free = wild(side, z)
	local s = side * 37.7
	local lip = lipAt(side, z)
	local width = 3 + (math.clamp(34 + math.noise(z / 47, s, 2.5) * 22, 24, 46) - 3) * free
	local t = (d - lip) / width
	if t <= 0 then
		return land
	elseif t >= 1 then
		return SEA_FLOOR
	end
	-- ledges about 5 high, with knuckles of rock in and out of them: a short drop to the water,
	-- then shallows, then the bed
	local y = land + (SEA_FLOOR - land) * (if t < 0.45 then t * 0.8 else 0.36 + (t - 0.45) * 1.164)
	local crag = (math.noise(d / 6.5, z / 7.5, s) * 11 + math.noise(d / 15, z / 19, s + 3) * 8) * free
	y += crag * math.min(1, t * 8) * math.min(1, (1 - t) * 4)
	local step = y / 5
	y += ((math.floor(step) + smooth(0.55, 1, step % 1)) * 5 - y) * 0.75 * free
	return math.clamp(y, SEA_FLOOR, land)
end

function Landscape.riverbanks(map: Instance, kit)
	local terrain = workspace.Terrain
	local x0, x1 = kit.riverX0, kit.riverX1
	local z0, z1 = kit.worldZ0 - 640, kit.worldZ1 + 640
	local CHUNK = 128
	local nz = CHUNK / VOXEL
	-- (out to the middle of the river, so the whole bed lies at one depth)
	local BACK, OUT = 24, (x1 - x0) / 2
	local nx = (BACK + OUT) / VOXEL
	local Y0, Y1 = -36, 4
	local ny = (Y1 - Y0) / VOXEL

	-- nothing growing where the edge is cut back
	for _, d in map:GetDescendants() do
		if d:IsA("Model") and kit.isNature(d.Name) then
			local p = d:GetPivot().Position
			if p.X > x0 - 26 and p.X < x1 + 26 then
				d:Destroy()
			end
		end
	end

	for _, side in { -1, 1 } do
		local edge = if side < 0 then x0 else x1
		local left = if side < 0 then x0 - BACK else x1 - OUT
		for cz = math.floor(z0 / CHUNK) * CHUNK, z1, CHUNK do
			local material, occupancy, water = grid(nx, ny), grid(nx, ny), grid(nx, ny)
			for k = 1, nz do
				local z = cz + (k - 0.5) * VOXEL
				for i = 1, nx do
					local x = left + (i - 0.5) * VOXEL
					local land = kit.landHeight(if side < 0 then math.min(x, x0 - 1) else math.max(x, x1 + 1), z)
					local d = (x - edge) * -side
					local y = if land <= SEA_FLOOR then land else bankAt(side, d, z, land)
					for j = 1, ny do
						local bottom = Y0 + (j - 1) * VOXEL
						local fill = math.clamp((y - LIFT - bottom) / VOXEL, 0, 1)
						local under = bottom + VOXEL <= WATER_TOP
						if bottom + VOXEL <= SEA_FLOOR then -- (dark rock for a bed: pale sand showed through the water in patches)
							fill = 1
						end
						occupancy[i][j][k] = fill
						-- water fills whatever the rock leaves below the surface
						water[i][j][k] = if under and fill < 1 then 1 else 0
						material[i][j][k] = if fill <= 0 then 0
							elseif y >= land - 0.8 and d < lipAt(side, z) - 2 - 5 * math.abs(math.noise(x / 9, z / 11, 1.7)) * wild(side, z) then (if land < -1.5 then kit.sandSlot else kit.grassSlot)
							elseif bottom < -26 then ROCK_DARK
							else (if math.noise(x / 12, bottom / 5, z / 12) > 0.12 then ROCK_DARK elseif bottom > -8 then ROCK_PALE else ROCK)
					end
				end
			end
			local region = Region3.new(Vector3.new(left, Y0, cz), Vector3.new(left + BACK + OUT, Y1, cz + CHUNK))
			terrain:WriteVoxelChannels(region, VOXEL, { SolidMaterialIndex = material, SolidOccupancy = occupancy, LiquidOccupancy = water })
			if (cz / CHUNK) % 6 == 0 then
				task.wait()
			end
		end
	end

	-- crags all along the lip and boulders in the shallows, some with foam round them
	local folder = Instance.new("Folder")
	folder.Name = "Riverbanks"
	local rng = Random.new(8811)
	for _, side in { -1, 1 } do
		local edge = if side < 0 then x0 else x1
		local z = kit.worldZ0 - 60
		while z < kit.worldZ1 + 60 do
			z += rng:NextNumber(7, 12)
			if wild(side, z) < 0.9 then
				continue
			end
			local lip = lipAt(side, z)
			-- under a bridge they have to stay below its deck
			local low = rng:NextNumber() < 0.34
			local d = lip + (if low then rng:NextNumber(15, 24) else rng:NextNumber(0, 7))
			local x = edge - side * d
			local at = surface(x, z)
			if not at or at.Y < -22 or at.Y > 2 then
				continue
			end
			local bridged = not kit.offRoads(Vector3.new(x, 0, z), 10)
			local scale = rng:NextNumber(1, 2.3)
			local tall = if bridged then 1 else rng:NextNumber(1.1, 2.1)
			local rise = if low then WATER_TOP - 1 elseif bridged then math.min(at.Y, -9) else at.Y - 0.5
			if bridged then
				scale = math.min(scale, 1.3)
			end
			boulder(folder, kit, rng, Vector3.new(x, rise - 1.2 * scale, z), scale, tall)
			if low and rng:NextNumber() < 0.7 then
				local across = scale * 7
				kit.part(folder, {
					Name = "RockFoam",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.1, across, across * 0.8),
					CFrame = CFrame.new(x, WATER_TOP + 0.15, z) * CFrame.Angles(0, rng:NextNumber(0, 6), 0) * CFrame.Angles(0, 0, math.rad(90)),
					Color = rgb(214, 240, 248),
					Transparency = 0.62,
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					CastShadow = false,
				})
			end
		end
		task.wait()
	end
	kit.flush(folder, map)
end

---------------------------------------------------------------------------------------------------
-- Greenery in the empty stretches
---------------------------------------------------------------------------------------------------

-- { x0, z0, x1, z1, clumps }
local STRETCHES = {
	{ 975, -1320, 1070, 400, 22 }, -- between the city and the river
	{ -480, -1720, 1076, -1300, 34 }, -- either side of Ridge Road
	{ -960, -1300, -520, -860, 16 },
	{ -1700, -150, -1010, 440, 26 },
	{ -1500, 455, 1076, 900, 62 }, -- from the highway to Joule Junction
	{ -1000, 900, -500, 1650, 22 },
	{ 190, 900, 1076, 1720, 34 },
	{ -800, 1780, 1076, 2180, 26 },
	{ 1400, -1420, 3440, -1190, 44 }, -- between the mountains and the docks
	{ 1284, -1100, 1960, 360, 40 }, -- across the river
	{ 1284, 420, 3440, 1240, 56 }, -- south of the docks
}

-- Whether something `room` studs each way could grow here, with nothing built there.
local function isOpen(kit, x: number, z: number, room: number): boolean
	if not kit.offRoads(Vector3.new(x, 0, z), room) or not kit.isClear(Vector3.new(x, 0, z), room) then
		return false
	end
	return #workspace:GetPartBoundsInBox(CFrame.new(x, kit.groundHeight(x, z) + 3, z), Vector3.new(room * 2, 8, room * 2)) == 0
end

function Landscape.greenery(map: Instance, kit)
	local folder = Instance.new("Folder")
	folder.Name = "Greenery"
	local rng = Random.new(8821)
	kit.withRng(8822, function()
		for _, s in STRETCHES do
			for _ = 1, s[5] do
				local cx, cz = rng:NextNumber(s[1], s[3]), rng:NextNumber(s[2], s[4])
				local function place(name: string, reach: number, room: number, scale: number)
					local a, r = rng:NextNumber() * math.pi * 2, math.sqrt(rng:NextNumber()) * reach
					local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
					if x < s[1] or x > s[3] or z < s[2] or z > s[4] or not isOpen(kit, x, z, room) then
						return
					end
					local at = surface(x, z)
					if not at or at.Y < -0.5 then
						return
					end
					if name == "Tree" then
						kit.tree(folder, at - Vector3.new(0, 0.5, 0), scale)
					elseif name == "Rock" then
						kit.rock(folder, at - Vector3.new(0, 0.6, 0), scale)
					else
						kit.smallProp(folder, name, at - Vector3.new(0, 0.1, 0), scale)
					end
				end
				for _ = 1, rng:NextInteger(0, 3) do
					place("Tree", 26, 9, rng:NextNumber(0.8, 1.35))
				end
				for _ = 1, rng:NextInteger(1, 2) do
					place("Bush", 30, 6, rng:NextNumber(0.8, 1.5))
				end
				for _ = 1, rng:NextInteger(3, 6) do
					place("GrassTuft", 38, 3, rng:NextNumber(1, 1.9))
				end
				if rng:NextNumber() < 0.3 then
					place("Rock", 34, 6, rng:NextNumber(0.6, 1.4))
				end
			end
			task.wait()
		end
	end)
	kit.flush(folder, map)
end

---------------------------------------------------------------------------------------------------
-- The motel's and the gas station's blocks: paved from street to street (MotelLot, GasLot)
---------------------------------------------------------------------------------------------------

function Landscape.forecourts(map: Instance, kit)
	local folder = Instance.new("Folder")
	folder.Name = "Forecourts"
	local TOP = kit.roadTop
	local rng = Random.new(8831)

	-- a long curbed bed with a tree and bushes in it
	local function bed(x: number, z: number, sx: number, sz: number, trees: number)
		kit.part(folder, { Name = "PlanterCurb", Size = Vector3.new(sx, 1.2, sz), Position = Vector3.new(x, TOP + 0.6, z), Color = Palette.Curb })
		kit.part(folder, { Name = "PlanterSoil", Size = Vector3.new(sx - 1.4, 0.3, sz - 1.4), Position = Vector3.new(x, TOP + 1.2, z), Color = Palette.Trunk, CastShadow = false })
		local long = math.max(sx, sz)
		local along = if sx > sz then Vector3.xAxis else Vector3.zAxis
		for i = 1, trees do
			local at = Vector3.new(x, TOP + 1.2, z) + along * ((i - 0.5) / trees - 0.5) * long
			kit.tree(folder, at, rng:NextNumber(0.6, 0.75))
			kit.smallProp(folder, "Bush", at + along * (long / trees * 0.38), rng:NextNumber(0.55, 0.75))
		end
	end
	-- a row of painted bays, opening toward -Z or (`flip`) +Z, a few with cars in
	local function bays(x: number, z: number, count: number, flip: boolean, cars: { number })
		for i = 0, count do
			kit.part(folder, { Name = "BayLine", Size = Vector3.new(0.5, 0.06, 20), Position = Vector3.new(x + (i - count / 2) * 13, TOP + 0.03, z), Color = Palette.LineWhite, CanCollide = false, CanQuery = false, CastShadow = false })
		end
		for _, i in cars do
			local at = Vector3.new(x + (i - 0.5 - count / 2) * 13, TOP, z)
			kit.displayCar(folder, CFrame.lookAt(at, at + Vector3.new(0, 0, if flip then 1 else -1)), Palette.CarColors[rng:NextInteger(1, #Palette.CarColors)], "Sedan")
		end
	end
	local function dumpster(x: number, z: number)
		kit.part(folder, { Name = "Dumpster", Size = Vector3.new(9, 4.6, 5), Position = Vector3.new(x, TOP + 2.3, z), Color = rgb(62, 104, 84) })
		kit.part(folder, { Name = "DumpsterLid", Size = Vector3.new(9.4, 0.5, 5.4), Position = Vector3.new(x, TOP + 4.8, z), Color = Palette.Roof })
	end
	local warm = rgb(224, 196, 150)

	kit.withRng(8832, function()
		-- the Sunset Motel: beds along the edges, bays behind and beside it
		bed(-60, 384, 110, 7, 4)
		bed(60, 384, 110, 7, 4)
		bed(134, 330, 7, 70, 3)
		bed(-134, 340, 7, 60, 2)
		bed(-100, 186, 50, 7, 2)
		bed(96, 186, 56, 7, 2)
		bays(30, 360, 12, true, { 2, 7, 11 })
		bays(-88, 300, 5, false, { 4 })
		dumpster(-40, 322)
		for _, at in { { -120, 250 }, { 124, 270 }, { -50, 350 }, { 110, 350 } } do
			kit.lampPost(folder, Vector3.new(at[1], TOP, at[2]), 13, warm)
		end
		-- the gas station
		bed(-390, 384, 110, 7, 4)
		bed(-250, 384, 110, 7, 4)
		bed(-454, 310, 7, 80, 3)
		bed(-186, 310, 7, 80, 3)
		bays(-320, 358, 12, true, { 3, 9 })
		bays(-225, 300, 4, false, { 2 })
		dumpster(-385, 296)
		-- air and water by the bays
		kit.part(folder, { Name = "AirPump", Size = Vector3.new(2.4, 5, 2), Position = Vector3.new(-405, TOP + 2.5, 240), Color = Palette.Containers[1] })
		kit.part(folder, { Name = "AirPumpTop", Size = Vector3.new(2.6, 1, 2.2), Position = Vector3.new(-405, TOP + 5.4, 240), Color = Palette.PoliceWhite })
		for _, at in { { -430, 230 }, { -210, 240 }, { -410, 340 }, { -230, 340 } } do
			kit.lampPost(folder, Vector3.new(at[1], TOP, at[2]), 13, warm)
		end
	end)
	kit.flush(folder, map)
end

function Landscape.build(map: Instance, kit)
	Landscape.mountains(map, kit)
	Landscape.riverbanks(map, kit)
	Landscape.forecourts(map, kit)
	Landscape.greenery(map, kit)
end

return Landscape
