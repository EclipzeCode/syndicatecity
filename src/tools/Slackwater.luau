--!nocheck
-- Slackwater: a half-legal port town by the sea, behind the Old Airstrip and south of the docks (see
-- "Slackwater Plan.md"). Three streets by four:
--   * Main Street, up the middle: the gun shop, the pawn shop and the rooming house on its west side,
--     the body shop and the bar across from them. The four shops can be walked into
--   * a rival syndicate's place on three of the corners, each like nothing else: the Rooks' keep
--     (northwest), the Copperheads' smelter (southwest) and the Saltline Crew's upturned ship (on the quay)
--   * five walled lots down the road to the south (Tools.SlackForts)
--   * houses on what's left, some kept up and some not, and a quay along the shore with moorings
--     (MapBuilder's MARINAS) and a fish shed
--
-- Two roads in: from the farm road round the north of the airstrip and through the gap in the hills,
-- and down the coast from the docks.
--
-- The models are art/blender/slackwater.py's and slackyards.py's (the Slackwater and SlackYards
-- bundles); what isn't imported yet is left out. MapBuilder passes in its helpers (`kit`), and the
-- road helpers (`plan`).

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Palette = require(game:GetService("ReplicatedStorage").Shared.Palette)

local Meshes = require(script.Parent.Meshes)
local ParkedCars = require(script.Parent.ParkedCars)
local SlackForts = require(script.Parent.SlackForts)

local Slackwater = {}

local rgb = Color3.fromRGB
local X = { 3230, 3420, 3610 } -- Back, Main and Harbor Street
local Z = { 975, 1150, 1325, 1500 }
local HALF = 18 -- half a street
local TOP = 1.2 -- the sidewalk
local QUAY = { X[3] + HALF, Z[1] - HALF, 3740, Z[4] + HALF }
local DEPTH = 60 -- how far back the lots outside the streets go
local PAVING = rgb(88, 88, 96)
local EARTH = rgb(94, 90, 86)
local PLANKS = rgb(104, 88, 76)
local WARM = rgb(255, 206, 146)
local RACK = 16.5 -- how far back the gun shop's pegs are
local NORTH, SOUTH, EAST, WEST = Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0)

Slackwater.CENTER = Vector3.new(X[2], 0, (Z[2] + Z[3]) / 2)
-- { x0, z0, x1, z1 }: trees are cleared off this
Slackwater.GROUND = { X[1] - HALF - DEPTH - 12, Z[1] - HALF - DEPTH - 8, QUAY[3] + 6, Z[4] + HALF + DEPTH + 8 }

-- the two roads in, for the ground under them: each point to the next
local WAYS = {
	{ { 1687, 1180 }, { 2430, 1180 }, { 2450, 1300 }, { 2520, Z[4] }, { X[1], Z[4] } },
	{ { 3300, 520 }, { X[2], 800 }, { X[2], Z[1] } },
}
-- the town, and the lots south of it
local PLACES = { Slackwater.GROUND, SlackForts.GROUND }

function Slackwater.roads(plan)
	local function id(xi: number, zi: number): string
		return `SL{xi}_{zi}`
	end
	for xi, x in X do
		for zi, z in Z do
			plan.node(id(xi, zi), x, z, "Slackwater")
		end
	end
	for xi = 1, #X do
		for zi = 1, #Z do
			if xi < #X then
				plan.link(id(xi, zi), id(xi + 1, zi), "street", true)
			end
			if zi < #Z then
				plan.link(id(xi, zi), id(xi, zi + 1), "street", true)
			end
		end
	end
	-- from the farm road, between the airstrip and the hills (WAYS, with where it leaves the farm road)
	plan.split("S6", "HE2", "SA1", 1687, 1180, "Outskirts")
	plan.node("SA2", 2430, 1180, "Outskirts")
	plan.node("SA3", 2450, 1300, "Outskirts")
	plan.node("SA4", 2520, Z[4], "Outskirts")
	for _, pair in { { "SA1", "SA2" }, { "SA2", "SA3" }, { "SA3", "SA4" }, { "SA4", id(1, 4) } } do
		plan.link(pair[1], pair[2], "street", true)
	end
	-- and down the coast from the docks
	plan.node("SB1", 3300, 520, "Outskirts")
	plan.node("SB2", X[2], 800, "Outskirts")
	for _, pair in { { "I4_4", "SB1" }, { "SB1", "SB2" }, { "SB2", id(2, 1) } } do
		plan.link(pair[1], pair[2], "street", true)
	end
	SlackForts.roads(plan)
end

-- the houses' paint, so no two neighbors match: tints for their Body (and Brick) and Trim
local PAINT = {
	coal = { Body = rgb(58, 58, 66) },
	wine = { Body = rgb(82, 50, 56) },
	navy = { Body = rgb(52, 62, 82) },
	moss = { Body = rgb(74, 82, 74), Trim = rgb(150, 150, 140) },
	slate = { Body = rgb(88, 94, 104) },
	umber = { Body = rgb(88, 78, 72), Trim = rgb(164, 156, 146) },
	brick = { Body = rgb(82, 74, 78), Brick = rgb(100, 88, 90) },
	soot = { Body = rgb(62, 62, 70), Brick = rgb(78, 78, 88) },
	rust = { Body = rgb(92, 66, 62), Brick = rgb(110, 80, 74) },
}

-- { model, x, z, the way it faces, paint }: x and z are the middle of its footprint
local T, W, R, L = "SlackHouseTall", "SlackHouseWorn", "SlackHouseRow", "SlackHouseLow"
local HOUSES = {
	-- behind the gun shop, on Back Street
	{ W, 3275, 1190, WEST, "slate" },
	{ L, 3271, 1250, WEST, "umber" },
	{ T, 3275, 1288, WEST, "coal" },
	-- Main Street's north end, and Harbor Street behind it
	{ R, 3462, 1017, WEST, "brick" },
	{ T, 3464, 1056, WEST, "wine" },
	{ L, 3459, 1110, WEST, "moss" },
	{ W, 3567, 1012, EAST, "umber" },
	{ R, 3568, 1054, EAST, "soot" },
	{ L, 3571, 1098, EAST, "slate" },
	-- Harbor Street, behind the body shop
	{ W, 3567, 1188, EAST, "moss" },
	{ T, 3566, 1224, EAST, "navy" },
	{ R, 3568, 1268, EAST, "rust" },
	-- Main Street's south end, and Harbor Street behind it
	{ W, 3463, 1363, WEST, "umber" },
	{ "SlackRooms", 3461, 1405, WEST },
	{ R, 3462, 1455, WEST, "soot" },
	{ T, 3566, 1360, EAST, "coal" },
	{ L, 3571, 1402, EAST, "umber" },
	{ W, 3567, 1462, EAST, "slate" },
	-- the far side of the south street
	{ L, 3268, 1539, NORTH, "slate" },
	{ W, 3325, 1545, NORTH, "moss" },
	{ R, 3372, 1542, NORTH, "brick" },
	{ T, 3462, 1544, NORTH, "coal" },
	{ W, 3500, 1545, NORTH, "umber" },
	{ L, 3537, 1539, NORTH, "moss" },
	{ T, 3592, 1544, NORTH, "wine" },
	-- the far side of the north street
	{ W, 3264, 930, SOUTH, "slate" },
	{ T, 3302, 931, SOUTH, "navy" },
	{ R, 3346, 933, SOUTH, "rust" },
	{ L, 3490, 936, SOUTH, "umber" },
	{ W, 3532, 930, SOUTH, "moss" },
	{ T, 3570, 931, SOUTH, "coal" },
	-- up against the hills
	{ R, 3188, 1197, EAST, "soot" },
	{ W, 3186, 1242, EAST, "umber" },
	{ T, 3186, 1280, EAST, "wine" },
	{ L, 3191, 1364, EAST, "moss" },
	{ R, 3188, 1420, EAST, "brick" },
	{ W, 3186, 1464, EAST, "slate" },
}

-- What stands about: { model, x, z, degrees }
local PROPS = {
	-- the alley behind the gun shop
	{ "SlackDumpster", 3356, 1192, 90 },
	{ "SlackDumpster", 3357, 1232, 90 },
	{ "SlackJunk", 3356, 1250, 60 },
	{ "RustyCar", 3324, 1291, 84 },
	{ "SlackJunk", 3307, 1299, -30 },
	{ "SlackDumpster", 3350, 1284, 90 },
	-- behind the body shop, and the yard beside the bar
	{ "RustyCar", 3508, 1186, 4 },
	{ "RustyCar", 3524, 1212, 172 },
	{ "SlackJunk", 3503, 1222, 100 },
	{ "SlackDumpster", 3488, 1258, -90 },
	{ "SlackJunk", 3456, 1297, 0 },
	{ "SlackDumpster", 3478, 1301, 0 },
	-- the back yards at either end
	{ "SlackJunk", 3514, 1022, 25 },
	{ "RustyCar", 3516, 1082, 95 },
	{ "SlackDumpster", 3489, 1405, -90 },
	{ "SlackJunk", 3520, 1452, -70 },
	-- the quay
	{ "SlackJunk", 3728, 986, 90 },
	{ "SlackJunk", 3727, 1036, 70 },
	{ "SlackDumpster", 3650, 1040, -90 },
	{ "SlackJunk", 3728, 1128, 100 },
	{ "RustyCar", 3642, 972, 88 },
}

-- Runs of board fence: { from x, from z, to x, to z }
local FENCES = {
	{ 3300, 1172, 3300, 1220 },
	{ 3300, 1264, 3300, 1304 },
	{ 3536, 1172, 3536, 1304 },
	{ 3440, 1306, 3536, 1306 },
	{ 3440, 1283, 3440, 1306 },
	{ 3514, 1096, 3514, 1130 },
	{ 3514, 1346, 3514, 1436 },
	{ 3398, 1579, 3250, 1579 },
	{ 3442, 1579, 3612, 1579 },
}

-- How far (x, z) is outside the town and the roads into it: 0 on them.
local function outside(x: number, z: number): number
	local best = math.huge
	for _, g in PLACES do
		local dx, dz = math.max(g[1] + 4 - x, 0, x - g[3]), math.max(g[2] + 4 - z, 0, z - g[4] + 4)
		best = math.min(best, math.sqrt(dx * dx + dz * dz))
	end
	for _, way in WAYS do
		for i = 1, #way - 1 do
			local a, b = way[i], way[i + 1]
			local ux, uz = b[1] - a[1], b[2] - a[2]
			local t = math.clamp(((x - a[1]) * ux + (z - a[2]) * uz) / (ux * ux + uz * uz), 0, 1)
			best = math.min(best, math.max(0, math.sqrt((x - a[1] - ux * t) ^ 2 + (z - a[2] - uz * t) ^ 2) - HALF - 10))
		end
	end
	return best
end

-- Takes the feet of the hills off the town and its roads, back at a gentle slope; what grows there
-- comes down with them. It only ever lowers, so running it again changes nothing.
function Slackwater.level(map: Instance, kit)
	local SLOPE, REACH, VOXEL, LIFT = 0.32, 90, 4, 2
	local x0, z0, x1, z1 = 2432, 768, 3392, 2304
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { workspace.Terrain }
	local function surface(p: Vector3): number?
		local hit = workspace:Raycast(Vector3.new(p.X, 200, p.Z), Vector3.new(0, -260, 0), ray)
		return if hit then hit.Position.Y else nil
	end
	local plants = {}
	for _, d in map:GetDescendants() do
		if d:IsA("Model") and kit.isNature(d.Name) then
			local p = d:GetPivot().Position
			if p.X > x0 and p.X < x1 and p.Z > z0 and p.Z < z1 and outside(p.X, p.Z) < REACH then
				table.insert(plants, { model = d, at = p, y = surface(p) })
			end
		end
	end
	local terrain = workspace.Terrain
	local y0, y1 = -8, 40
	for cx = x0, x1 - 1, 192 do
		for cz = z0, z1 - 1, 128 do
			local region = Region3.new(Vector3.new(cx, y0, cz), Vector3.new(cx + 192, y1, cz + 128))
			local channels = terrain:ReadVoxelChannels(region, VOXEL, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
			local material, occupancy = channels.SolidMaterialIndex, channels.SolidOccupancy
			local changed = false
			for i = 1, #occupancy do
				for k = 1, #occupancy[i][1] do
					local far = outside(cx + (i - 0.5) * VOXEL, cz + (k - 0.5) * VOXEL)
					if far >= REACH then
						continue
					end
					for j = 1, #occupancy[i] do
						local most = math.clamp((far * SLOPE - LIFT - (y0 + (j - 1) * VOXEL)) / VOXEL, 0, 1)
						-- (the least bit left over the ground would stand up in a spike)
						if occupancy[i][j][k] > most + (if most > 0 then 0.005 else 0) then
							occupancy[i][j][k] = most
							material[i][j][k] = if most > 0 then material[i][j][k] else 0
							changed = true
						end
					end
				end
			end
			if changed then
				terrain:WriteVoxelChannels(region, VOXEL, { SolidMaterialIndex = material, SolidOccupancy = occupancy, LiquidOccupancy = channels.LiquidOccupancy })
			end
		end
		task.wait()
	end
	for _, plant in plants do
		local y = surface(plant.at)
		if y and plant.y and plant.y - y > 0.05 then
			plant.model:PivotTo(plant.model:GetPivot() + Vector3.new(0, y - plant.y, 0))
		end
	end
end

function Slackwater.build(map: Instance, kit): Instance
	Slackwater.level(map, kit)
	local town = Instance.new("Folder")
	town.Name = "Slackwater"
	local part = kit.part

	-- the woods come down, and the dunes where the quay goes
	for _, d in map:GetDescendants() do
		if d:IsA("Model") and d.Parent and (kit.isNature(d.Name) or string.sub(d.Name, 1, 4) == "Sand" or d.Name == "Starfish") then
			local p = d:GetPivot().Position
			for _, g in PLACES do
				if p.X > g[1] and p.X < g[3] and p.Z > g[2] and p.Z < g[4] then
					d:Destroy()
					break
				end
			end
		end
	end

	-- A part in a frame: `at` is the middle of its underside.
	local function box(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = frame * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	-- Flat ground from (x0, z0) to (x1, z1), its top at `top`.
	local function slab(name: string, x0: number, z0: number, x1: number, z1: number, top: number, thick: number, color: Color3)
		return box(town, CFrame.new((x0 + x1) / 2, top - thick, (z0 + z1) / 2), name, Vector3.zero, Vector3.new(x1 - x0, thick, z1 - z0), color, { CastShadow = false })
	end
	-- Something solid that isn't seen: the walls and counters of a room whose model is only looks.
	local function solid(parent: Instance, frame: CFrame, at: Vector3, size: Vector3)
		Meshes.unseen(box(parent, frame, "Solid", at, size, PAVING))
	end
	local function facing(x: number, y: number, z: number, way: Vector3): CFrame
		local at = Vector3.new(x, y, z)
		return CFrame.lookAt(at, at + way)
	end
	local function place(parent: Instance, asset: string, cf: CFrame, look): Model?
		if not kit.buildingTemplate(asset) then
			return nil
		end
		local model = Meshes.place(parent, asset, cf, look)
		if model then
			kit.nightWindows(model)
		end
		return model
	end
	local function letters(parent: Instance, frame: CFrame, at: Vector3, size: Vector2, text: string, color: Color3, rear: boolean?)
		local board = box(parent, frame, "Sign", at, Vector3.new(size.X, size.Y, 0.05), Color3.new(), { Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
		kit.letterSign(board, if rear then Enum.NormalId.Back else Enum.NormalId.Front, size * 24, text, Enum.Font.GothamBlack, color, 0.3)
	end

	-----------------------------------------------------------------------------------------------
	-- The ground
	-----------------------------------------------------------------------------------------------

	for xi = 1, #X - 1 do
		for zi = 1, #Z - 1 do
			kit.blockBase(town, X[xi], Z[zi], X[xi + 1], Z[zi + 1], PAVING)
		end
	end
	local x0, x1, z0, z1 = X[1] - HALF, X[2] - HALF, Z[1] - HALF, Z[4] + HALF
	local gap = X[2] + HALF
	slab("Sidewalk", x0, z0 - DEPTH, x1, z0, TOP, 2.2, PAVING)
	slab("Sidewalk", gap, z0 - DEPTH, X[3] + HALF, z0, TOP, 2.2, PAVING)
	slab("Sidewalk", x0, z1, x1, z1 + DEPTH, TOP, 2.2, PAVING)
	slab("Sidewalk", gap, z1, X[3] + HALF, z1 + DEPTH, TOP, 2.2, PAVING)
	slab("Sidewalk", x0 - DEPTH, Z[2] + HALF, x0, Z[4] - HALF, TOP, 2.2, PAVING)
	-- the quay: a wall down into the beach, planked along its edge
	slab("Quay", QUAY[1], QUAY[2], QUAY[3], QUAY[4], TOP, 9, PAVING)
	slab("Planks", QUAY[3] - 12, QUAY[2], QUAY[3] + 1, Z[3] + 8, TOP + 0.1, 1, PLANKS)
	-- parking on it (a Lot, so there's a car kiosk)
	slab("Lot", 3634, 1218, 3722, 1320, TOP + 0.1, 0.4, Palette.AsphaltLight)
	for i = 0, 8 do
		for _, x in { 3646, 3710 } do
			slab("Stripe", x - 10, 1222 + i * 11.75, x + 10, 1222.4 + i * 11.75, TOP + 0.15, 0.1, Palette.LineWhite)
		end
	end

	-----------------------------------------------------------------------------------------------
	-- Houses, and what's lying about
	-----------------------------------------------------------------------------------------------

	local PORCH = { 18, 0.8, WARM }
	for _, h in HOUSES do
		place(town, h[1], facing(h[2], TOP, h[3], h[4]), { tints = h[5] and PAINT[h[5]], light = PORCH })
	end
	kit.flush(town, map)
	for _, p in PROPS do
		local at = CFrame.new(p[2], TOP, p[3]) * CFrame.Angles(0, math.rad(p[4]), 0)
		if p[1] == "RustyCar" then
			ParkedCars.wreck(town, at, ParkedCars.seedAt(at))
		else
			place(town, p[1], at)
		end
	end
	if kit.buildingTemplate("SlackFence") then
		for _, f in FENCES do
			local a, b = Vector3.new(f[1], TOP, f[2]), Vector3.new(f[3], TOP, f[4])
			Meshes.run(town, "SlackFence", CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), (b - a).Magnitude, 12)
		end
	end
	-----------------------------------------------------------------------------------------------
	-- The shops
	-----------------------------------------------------------------------------------------------

	-- A shop to walk into: its model for looks, and unseen walls `w` by `d` inside it. `door` is
	-- { x, width, height } for each way in; `things` = { x, z, width, height, depth }; `lights` =
	-- { x, y, z }.
	local function shop(name: string, asset: string, cf: CFrame, w: number, d: number, high: number, doors, things, lights, sign): Model
		local model = Instance.new("Model")
		model.Name = name
		if kit.buildingTemplate(asset) then
			local shell = place(model, asset, cf, { name = "Shell" })
			for _, p in shell:GetDescendants() do
				if p:IsA("BasePart") then
					p.CanCollide, p.CanTouch = false, false
				end
			end
			box(model, cf, "ShopFloor", Vector3.new(0, 0.02, 0), Vector3.new(w - 1.6, 0.26, d - 0.4), PAVING, { CastShadow = false })
			solid(model, cf, Vector3.new(0, 0, d / 2 - 0.6), Vector3.new(w, high, 1.2))
			for _, side in { -1, 1 } do
				solid(model, cf, Vector3.new(side * (w / 2 - 0.6), 0, 0), Vector3.new(1.2, high, d))
			end
			solid(model, cf, Vector3.new(0, high, 0), Vector3.new(w, 5, d))
			local from = -w / 2
			for _, door in doors do
				local a, b = door[1] - door[2] / 2, door[1] + door[2] / 2
				solid(model, cf, Vector3.new((from + a) / 2, 0, -d / 2 + 0.6), Vector3.new(a - from, high, 1.2))
				solid(model, cf, Vector3.new(door[1], door[3], -d / 2 + 0.6), Vector3.new(door[2], high - door[3], 1.2))
				from = b
			end
			solid(model, cf, Vector3.new((from + w / 2) / 2, 0, -d / 2 + 0.6), Vector3.new(w / 2 - from, high, 1.2))
			for _, t in things do
				solid(model, cf, Vector3.new(t[1], 0.28, t[2]), Vector3.new(t[3], t[4], t[5]))
			end
			for _, l in lights do
				local holder = box(model, cf, "RoomLight", Vector3.new(l[1], l[2], l[3]), Vector3.one * 0.2, WARM, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
				local light = Instance.new("PointLight")
				light.Range, light.Brightness, light.Color = l[4] or 24, 0.7, WARM
				light.Parent = holder
			end
			letters(model, cf, sign[1], sign[2], sign[3], sign[4])
		end
		model.Parent = town
		return model
	end

	shop("GunShop", "SlackGuns", facing(3379, TOP, 1194, EAST), 44, 36, 13, { { 0, 9, 9.6 } }, {
		{ 0, 15.8, 34, 13, 2.8 }, -- the racks
		{ 0, 5.6, 30, 3.6, 3.2 }, -- the counter
		{ 0, -4.5, 4, 3.2, 4 }, -- the turntable
		{ -17.6, 1, 4.4, 3.6, 3 },
		{ -17.8, -3.4, 4.4, 3.6, 3 },
		{ 17.6, 0, 4.4, 5.4, 3 },
	}, { { -11, 9.5, 4 }, { 11, 9.5, 4 }, { 0, 9.5, -5 } }, { Vector3.new(0, 11.8, -19.05), Vector2.new(28, 3.4), "DEAD RECKONING ARMS", rgb(255, 208, 128) })
	-- what's on its racks, under the glass and on the turntable: the guns themselves, for looks
	local gear = ServerStorage:FindFirstChild("Assets") and ServerStorage.Assets:FindFirstChild("Gear")
	local gunShop = town:FindFirstChild("GunShop")
	if gear and gunShop and gunShop:FindFirstChild("Shell") then
		local cf, stock = facing(3379, TOP, 1194, EAST), Instance.new("Folder")
		stock.Name = "Stock"
		-- A gun broadside, its barrel toward the shop's +X and its middle at `at`; `flat` lays it on its side.
		local function show(name: string, at: Vector3, flat: boolean?)
			local template = gear:FindFirstChild(name)
			if not template then
				return
			end
			local model = Instance.new("Model")
			model.Name = name
			local near, far = math.huge, -math.huge
			for _, p in template:GetChildren() do
				if p:IsA("BasePart") then
					near, far = math.min(near, p.Position.Z - p.Size.Z / 2), math.max(far, p.Position.Z + p.Size.Z / 2)
				end
			end
			local frame = cf * CFrame.new(at) * CFrame.Angles(0, math.rad(-90), 0) * CFrame.Angles(0, 0, math.rad(if flat then 90 else 0)) * CFrame.new(0, 0, -(near + far) / 2)
			for _, p in template:GetChildren() do
				if p:IsA("BasePart") then
					local c = p:Clone()
					c.CFrame = frame * p.CFrame
					c.Anchored, c.CanCollide, c.CanTouch, c.CanQuery, c.CastShadow = true, false, false, false, false
					c.Parent = model
				end
			end
			model.Parent = stock
		end
		local RACKS = {
			{ 10.7, { "Lever", "Marksman", "Shotgun" } },
			{ 8.7, { "DoubleBarrel", "Rifle", "Lever" } },
			{ 4.8, { "Smg", "Shotgun", "Smg" } },
		}
		for _, row in RACKS do
			for i, name in row[2] do
				show(name, Vector3.new((i - 2) * 11.5, row[1], RACK))
			end
		end
		for i, name in { "Revolver", "Pistol", "Pistol", "Revolver", "Revolver", "Pistol" } do
			show(name, Vector3.new(((i - 1) // 2 - 1) * 11.5 + (if i % 2 == 0 then 2.6 else -2.6), 6.8, RACK))
		end
		for i, name in { "Pistol", "Revolver", "Smg", "Revolver", "Pistol" } do
			show(name, Vector3.new(-12.4 + (i - 1) * 4.9, 2.95, 5.2), true)
		end
		show("Revolver", Vector3.new(0, 3.75, -4.8), true)
		stock.Parent = gunShop
	end
	-- (its counter's there even before the shop's model is: it's the only place that sells them)
	kit.counter(town, "Dead Reckoning Arms", "GunCounter", facing(3379, TOP, 1194, EAST) * Vector3.new(8, 0.28, -0.2), "Browse", rgb(255, 170, 90))
	-- its range, out back: in from the north street, shooting south
	if kit.buildingTemplate("GunRange") then
		local range = Instance.new("Model")
		range.Name = "GunRange"
		local cf = CFrame.new(3328, TOP, 1224)
		for _, p in (place(range, "GunRange", cf, { name = "Shell", tints = { RoofUnits = rgb(92, 90, 98), Plinth = rgb(92, 90, 94), Gravel = rgb(86, 82, 80) } }) :: Model):GetDescendants() do
			if p:IsA("BasePart") then
				-- (nor stop a shot: a mesh's rough shape fills in the gaps you shoot through)
				p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
			end
		end
		solid(range, cf, Vector3.new(0, 0, -41), Vector3.new(43.4, 0.35, 21.6))
		solid(range, cf, Vector3.new(0, 0, 11), Vector3.new(43.4, 0.2, 81.8))
		solid(range, cf, Vector3.new(0, 0, 45), Vector3.new(41.2, 13, 14))
		solid(range, cf, Vector3.new(0, 11.6, -40.7), Vector3.new(45.2, 0.6, 22))
		solid(range, cf, Vector3.new(0, 2.9, -35), Vector3.new(41, 0.4, 2.2))
		for _, side in { -1, 1 } do
			solid(range, cf, Vector3.new(side * 21.3, 0, 0), Vector3.new(1.3, 11.8, 104))
			solid(range, cf, Vector3.new(side * 14, 0, -51.4), Vector3.new(15.2, 5, 0.9))
			solid(range, cf, Vector3.new(side * 10, 0.3, -36.6), Vector3.new(0.7, 7.9, 7.4))
		end
		solid(range, cf, Vector3.new(0, 0.3, -36.6), Vector3.new(0.7, 7.9, 7.4))
		-- (nobody climbs over the benches; shots go over)
		solid(range, cf, Vector3.new(0, 0, -35), Vector3.new(41, 3.3, 0.5))
		local unseen = { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
		CollectionService:AddTag(box(range, cf, "RangeArea", Vector3.new(0, -1, 0), Vector3.new(44, 18, 104), PAVING, unseen), "RangeArea")
		for i, x in { -15, -5, 5, 15 } do
			CollectionService:AddTag(box(range, cf * CFrame.new(x, 0.35, -40.2) * CFrame.Angles(0, math.pi, 0), "RangeLane", Vector3.zero, Vector3.new(5.4, 0.12, 4.4), PAVING, unseen), "RangeLane")
			-- a near, a middling and a far one to each lane, clear of each other
			for k, z in { -13, 9, 30 } do
				local target = place(range, "RangeTarget", cf * CFrame.new(x + ({ -2.9, 2.9, 0 })[k], 0.2, z + (i % 2) * 3), { name = "RangeTarget" })
				if target then
					for _, p in target:GetDescendants() do
						if p:IsA("BasePart") then
							p.CanQuery = true
						end
					end
					CollectionService:AddTag(target, "RangeTarget")
				end
			end
			local holder = box(range, cf, "RoomLight", Vector3.new(x, 9, -39), Vector3.one * 0.2, WARM, unseen)
			local light = Instance.new("PointLight")
			light.Range, light.Brightness, light.Color = 20, 0.7, WARM
			light.Parent = holder
		end
		letters(range, cf, Vector3.new(0, 13.0, -52.5), Vector2.new(22, 2.6), "FIRING RANGE", rgb(255, 208, 128))
		range.Parent = town
	end
	shop("PawnShop", "SlackPawn", facing(3381, TOP, 1234, EAST), 26, 32, 12, { { 6.5, 6, 9 } }, {
		{ 0, 6, 18.4, 9.4, 2.8 },
		{ -11.1, -4, 2.2, 9.6, 14.6 },
		{ 11.1, -4, 2.2, 9.6, 14.6 },
	}, { { -4, 8.5, -5 }, { 4, 8.5, 9 } }, { Vector3.new(0, 11.4, -17.05), Vector2.new(20.5, 2.4), "LAST CHANCE PAWN", rgb(240, 204, 120) })
	shop("BodyShop", "SlackBody", facing(3473, TOP, 1200, WEST), 60, 42, 15, { { -18, 17, 9.9 }, { 4, 17, 9.9 } }, {
		-- the lifts' posts
		{ -24.6, 1, 1.3, 11, 1.5 },
		{ -11.4, 1, 1.3, 11, 1.5 },
		{ -2.6, 1, 1.3, 11, 1.5 },
		{ 10.6, 1, 1.3, 11, 1.5 },
		{ -27.5, -4, 3.4, 3.4, 22 }, -- benches
		{ -27.6, 13, 2.8, 4.6, 5 },
		{ -18, 18.8, 16.8, 10.5, 2.6 }, -- tires
		{ 22, -6, 10.4, 3.7, 3 },
		{ 15.2, 12, 0.5, 12, 16 },
	}, { { -18, 11, -9, 30 }, { 4, 11, -9, 30 }, { -18, 11, 9, 30 }, { 4, 11, 9, 30 }, { 22, 10, -8 } }, { Vector3.new(-7, 15.7, -22.05), Vector2.new(32, 3.4), "MIDNIGHT BODY SHOP", rgb(150, 224, 255) })
	-- (in front of its desk; like the gun shop's, it's there before the model is)
	kit.counter(town, "Midnight Body Shop", "BodyCounter", facing(3473, TOP, 1200, WEST) * Vector3.new(20.5, 0.28, -11), "Browse", rgb(120, 220, 255))
	shop("Bar", "SlackBar", facing(3462, TOP, 1262, WEST), 38, 34, 12, { { 9, 6.4, 9.2 } }, {
		{ 11.4, 5, 3.6, 4.2, 19.6 }, -- the bar, and the shelves behind it
		{ 17.6, 5, 1.8, 11, 19.4 },
		{ -15, -10.5, 6.2, 2.6, 7.4 },
		{ -15, -2.5, 6.2, 2.6, 7.4 },
		{ -15, 5.5, 6.2, 2.6, 7.4 },
		{ -1.5, 11, 5.4, 3, 5.4 },
	}, { { -14.6, 7, -8 }, { -14.6, 7, 4 }, { 10, 7.6, 4 }, { -1.5, 8, 11 } }, { Vector3.new(-5.5, 11.0, -18.05), Vector2.new(19.5, 2.4), "THE DROWNED ANCHOR", rgb(172, 240, 214) })
	-- the umbrella stand by the bar's door, which used to be a kettle (Shared/Tales/kettle), and the night
	-- market's stalls on the quay (SlackwaterService). art/blender/slacknight.py's models (the SlackNight
	-- bundle), or blocks until they're imported
	local function plain(name: string, asset: string, cf: CFrame, blocks: (Model) -> ()): Model
		local model = place(town, asset, cf, { name = name, light = { 24, 0.6, WARM } })
		if not model then
			model = Instance.new("Model")
			model.Name = name
			blocks(model)
			model.WorldPivot = cf
			model.Parent = town
		end
		return model
	end
	local stand = CFrame.new(3447.4, TOP + 0.28, 1259)
	plain("UmbrellaKettle", "UmbrellaKettle", stand, function(model)
		box(model, stand, "Copper", Vector3.zero, Vector3.new(1.8, 1.8, 1.8), rgb(206, 116, 72), { Shape = Enum.PartType.Cylinder })
	end)
	for i, at in { { 3656, 1066, EAST }, { 3656, 1090, EAST }, { 3706, 1066, WEST }, { 3706, 1090, WEST } } do
		local cf = facing(at[1], TOP, at[2], at[3])
		local stall = plain("NightStall", if i == 1 or i == 4 then "NightStallA" else "NightStallB", cf, function(model)
			box(model, cf, "Table", Vector3.zero, Vector3.new(9.6, 3.1, 3), rgb(112, 80, 58))
			box(model, cf, "Awning", Vector3.new(0, 8, -0.3), Vector3.new(11.4, 0.3, 5), if i % 2 == 1 then rgb(44, 104, 108) else rgb(96, 62, 108))
			for _, s in { -1, 1 } do
				box(model, cf, "Post", Vector3.new(s * 5.2, 0, 1.9), Vector3.new(0.3, 8, 0.3), rgb(58, 60, 70))
			end
		end)
		stall:SetAttribute("Index", i)
		CollectionService:AddTag(stall, "NightStall")
	end
	-- (the rooming house next to the pawn shop)
	place(town, "SlackRooms", facing(3377, TOP, 1275, EAST), { light = PORCH })
	kit.flush(town, map)

	-----------------------------------------------------------------------------------------------
	-- The three syndicates'
	-----------------------------------------------------------------------------------------------

	-- Their ground, walled in, with the gate in the middle of its street side. `r` is where the walls
	-- run: { x0, z0, x1, z1 }; `street` is EAST or WEST.
	local function yard(name: string, r, street: Vector3, floor: Color3, wall: string, gate: string, open: { [string]: boolean }?): Model
		local model = Instance.new("Model")
		model.Name = name
		model:SetAttribute("Syndicate", name)
		local ground = box(model, CFrame.new((r[1] + r[3]) / 2, TOP - 0.4, (r[2] + r[4]) / 2), "YardGround", Vector3.zero, Vector3.new(r[3] - r[1], 0.55, r[4] - r[2]), floor, { CastShadow = false })
		ground:SetAttribute("Syndicate", name)
		if kit.buildingTemplate(wall) then
			local function run(ax: number, az: number, bx: number, bz: number)
				local a, b = Vector3.new(ax, TOP, az), Vector3.new(bx, TOP, bz)
				Meshes.run(model, wall, CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), (b - a).Magnitude, 16)
			end
			local near, far = if street == EAST then r[3] else r[1], if street == EAST then r[1] else r[3]
			local middle = (r[2] + r[4]) / 2
			run(r[1], r[2], r[3], r[2])
			run(r[3], r[4], r[1], r[4])
			if not (open and open.back) then
				run(far, r[4], far, r[2])
			end
			run(near, r[2], near, middle - 18)
			run(near, r[4], near, middle + 18)
			place(model, gate, facing(near, TOP, middle, street))
		end
		model.Parent = town
		return model
	end

	local LANTERN = { 22, 1, rgb(196, 150, 255) }
	-- the Rooks: a keep, and a game left standing in front of it
	local rooks = yard("Rooks", { X[1] + 23, Z[1] + 23, X[2] - 23, Z[2] - 23 }, EAST, rgb(76, 72, 86), "RookWall", "RookGate")
	place(rooks, "RookKeep", facing(3290, TOP, 1062.5, EAST), { light = LANTERN })
	place(rooks, "RookCourt", CFrame.new(3354, TOP + 0.1, 1062.5) * CFrame.Angles(0, math.rad(90), 0))
	-- the Copperheads: the smelter, and what it's working on
	local copper = yard("Copperheads", { X[1] + 23, Z[3] + 23, X[2] - 23, Z[4] - 23 }, EAST, EARTH, "CopperWall", "CopperGate")
	place(copper, "CopperWorks", facing(3290, TOP, 1412.5, EAST))
	place(copper, "CopperYard", facing(3352, TOP + 0.1, 1374, SOUTH))
	place(copper, "SlackJunk", CFrame.new(3364, TOP + 0.1, 1456) * CFrame.Angles(0, math.rad(40), 0))
	-- the Saltline Crew: a ship turned over on the quay, open to the sea behind
	local salt = yard("Saltline", { QUAY[1] + 5, Z[3] + 14, QUAY[3] - 4, Z[4] - 12 }, WEST, PLANKS, "SaltWall", "SaltGate", { back = true })
	place(salt, "SaltHall", facing(3701, TOP, 1413.5, WEST))
	place(salt, "SaltYard", facing(3690, TOP + 0.1, 1360, SOUTH))
	place(salt, "SlackShed", facing(3690, TOP, 1470, NORTH))
	-- What each keeps in its yard (RivalYardService): a Shell, a Lid that turns on its hinge, and the Loot
	-- in it. art/blender/slackstash.py's models (the SlackStash bundle), or blocks until they're imported.
	local function stash(yardModel: Model, asset: string, lidAsset: string, cf: CFrame, hinge: Vector2, floorAt: number, fill: Vector3, color: Color3, lidColor: Color3)
		local model = Instance.new("Model")
		model.Name = "Stash"
		local function piece(name: string, which: string, at: CFrame, size: Vector3, off: Vector3, tint: Color3, scale: Vector3?): Model
			local made = place(model, which, at, { name = name, scale = scale })
			if not made then
				made = Instance.new("Model")
				made.Name = name
				box(made, at, "Block", off, size, tint)
				made.WorldPivot = at
				made.Parent = model
			end
			return made
		end
		piece("Shell", asset, cf, Vector3.new(6.4, hinge.X - 0.1, hinge.Y * 2), Vector3.zero, color)
		local lid = piece("Lid", lidAsset, cf * CFrame.new(0, hinge.X, hinge.Y), Vector3.new(6.8, 0.8, hinge.Y * 2 + 0.4), Vector3.new(0, 0, -hinge.Y), lidColor)
		local loot = piece("Loot", "StashLoot", cf * CFrame.new(0, floorAt, 0), Vector3.new(3.6, 1.2, 1.8), Vector3.zero, rgb(104, 152, 98), fill)
		for _, group in { lid, loot } do
			for _, d in group:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
				end
			end
		end
		model.WorldPivot = cf
		model:SetAttribute("Yard", yardModel.Name)
		CollectionService:AddTag(model, "YardStash")
		model.Parent = yardModel
	end
	-- (hinges and floors: RIM in slackstash.py; the loot's stretched to fill each to just under its lid)
	stash(rooks, "RookChest", "RookLid", facing(3290, TOP + 0.15, 1111, EAST), Vector2.new(3.5, 2.05), 0.9, Vector3.new(1.4, 1.5, 1.5), rgb(44, 42, 54), rgb(112, 82, 164))
	stash(copper, "CopperKettle", "CopperLid", facing(3292, TOP + 0.15, 1458, EAST), Vector2.new(3.9, 2.55), 1.65, Vector3.new(1, 1.3, 1.1), rgb(196, 104, 62), rgb(74, 146, 134))
	stash(salt, "SaltChest", "SaltLid", facing(3706, TOP + 0.15, 1446, WEST), Vector2.new(3.0, 1.9), 0.7, Vector3.new(1.4, 1.33, 1.4), rgb(48, 116, 124), rgb(112, 80, 58))
	-- the glow at a gate's lamps and a furnace's doors
	for _, model in { rooks, copper, salt } do
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and (d.Name == "Glow" or d.Name == "Ember" or d.Name == "Beacon") then
				local light = Instance.new("PointLight")
				light.Range, light.Brightness, light.Color, light.Enabled = 24, 0.8, d.Color, false
				light.Parent = d
				CollectionService:AddTag(d, "StreetLight")
			end
		end
	end
	-- the shop fronts' neon comes on with the street lamps too
	for _, d in town:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "Neon" or d.Name == "Neon2") then
			CollectionService:AddTag(d, "StreetLight")
		end
	end

	-----------------------------------------------------------------------------------------------
	-- The waterfront
	-----------------------------------------------------------------------------------------------

	place(town, "SlackShed", facing(3694, TOP, 1006, WEST))
	-- the pier, planked over the moorings' jetty (MapBuilder's MARINAS)
	if kit.buildingTemplate("SlackPier") then
		for i = 0, 6 do
			Meshes.place(town, "SlackPier", CFrame.new(QUAY[3] + (i + 0.5) * 25.2, 0.32, 1150) * CFrame.Angles(0, math.rad(90), 0), { name = "Pier", scale = Vector3.new(1, 1, 25.2 / 24) })
		end
	end
	town.Parent = map

	-----------------------------------------------------------------------------------------------
	-- Lamps, wires and the way in
	-----------------------------------------------------------------------------------------------

	-- lamps along both sides of every street, turn about
	local LAMP = { 46, 1.9, rgb(255, 214, 160), true }
	local around = OverlapParams.new()
	around.FilterType = Enum.RaycastFilterType.Include
	around.FilterDescendantsInstances = { town }
	-- (along the curb to the nearest spot that's clear of porches, steps and signs)
	local function lamp(x: number, z: number, way: Vector3)
		for _, along in { 0, 5, -5, 10, -10, 15, -15, 20, -20, 25, -25, 30, -30, 35, -35 } do
			local cf = facing(x, TOP, z, way) * CFrame.new(along, 0, 0)
			if #workspace:GetPartBoundsInBox(cf * CFrame.new(0, 10, -0.9), Vector3.new(3.4, 18, 4), around) == 0 then
				place(town, "SlackLamp", cf, { light = LAMP })
				return
			end
		end
	end
	local OFF = HALF + 1.2
	for zi = 1, #Z - 1 do
		for i, x in X do
			lamp(x - OFF, Z[zi] + 52, EAST)
			lamp(x + OFF, Z[zi] + 123, WEST)
		end
	end
	for xi = 1, #X - 1 do
		for _, z in Z do
			lamp(X[xi] + 62, z - OFF, SOUTH)
			lamp(X[xi] + 130, z + OFF, NORTH)
		end
	end
	-- the wires behind the houses at the foot of the hills
	local poles = {}
	for i = 0, 6 do
		local at = CFrame.new(X[1] - HALF - DEPTH + 4, TOP, Z[2] + 26 + i * 50)
		if math.abs(at.Z - Z[3]) > 20 and at.Z < Z[4] - 20 and place(town, "SlackPole", at * CFrame.Angles(0, 0, math.rad(if i % 2 == 0 then 1.2 else -1))) then
			table.insert(poles, at)
		end
	end
	for i = 1, #poles - 1 do
		for _, off in { -4.1, -2.2, 2.2, 4.1 } do
			local a, b = (poles[i] * CFrame.new(off, 28.8, -0.5)).Position, (poles[i + 1] * CFrame.new(off, 28.8, -0.5)).Position
			local last = a
			for k = 1, 6 do
				local t = k / 6
				local p = a:Lerp(b, t) - Vector3.new(0, 2.6 * math.sin(math.pi * t), 0)
				part(town, { Name = "Wire", Size = Vector3.new(0.12, 0.12, (p - last).Magnitude + 0.05), CFrame = CFrame.lookAt((p + last) / 2, p), Color = rgb(34, 34, 40), CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
				last = p
			end
		end
	end
	-- the name over both ways in
	for _, frame in { CFrame.new(X[2], 0.2, z0 - 40), facing(X[1] - HALF - DEPTH - 22, 0.2, Z[4], WEST) } do
		if place(town, "SlackArch", frame) then
			for _, rear in { false, true } do
				letters(town, frame, Vector3.new(0, 17.5, if rear then 0.5 else -0.5), Vector2.new(29, 3.2), "SLACKWATER", rgb(196, 236, 222), rear)
			end
		end
	end
	for _, z in { 985, 1080, 1210, 1300 } do
		lamp(QUAY[3] - 3, z, WEST)
	end
	SlackForts.build(town, map, kit)
	return town
end

return Slackwater
