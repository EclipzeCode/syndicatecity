--!nocheck
-- v0.7 Syndicate City's outer blocks. The original downtown (MapBuilder's 6 by 4 grid) sits in the
-- middle; this carries its streets on west to the woods, east toward the river and north toward
-- Ridge Road, with a short row of blocks down to the highway on each side, and (v0.8) three rows further
-- north up to Ridge Road. They're the same building meshes in new mixes, stretched to different heights
-- and colors, between towers of eight other shapes (Tools.Towers), so the skyline has
-- peaks (PEAKS) that fall away to brick and shops at the edges.
--
-- MapBuilder passes in its helpers (`kit`), and the road helpers (`plan`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Towers = require(script.Parent.Towers)

local CityBlocks = {}

local STEP = 160
local X0, X1 = -960, 960
local Z0, Z1 = -800, 160
-- the north side: three more rows up to Ridge Road, from the old grid's west edge to the river
local NORTH_X, NORTH_Z = -480, -1280
-- the old grid's edges, and the extra row of blocks between it and the highway
local OLD_X, OLD_Z = 480, -480
local SOUTH_Z = 320
local STREET = 36
local TOP = 1.2 -- the sidewalk

-- { x0, z0, x1, z1 }: trees and hills are cleared off this ground
CityBlocks.GROUND = { X0 - 45, Z0 - 45, X1 + 45, SOUTH_Z + 45 }
CityBlocks.NORTH = { NORTH_X - 45, NORTH_Z - 45, X1 + 45, Z0 }

local function isOld(x: number, z: number): boolean
	return math.abs(x) <= OLD_X and z >= OLD_Z and z <= Z1
end

-- The road node at a street corner: MapBuilder's own for the old grid.
local function id(x: number, z: number): string
	if isOld(x, z) then
		return `G{(x + OLD_X) / STEP + 1}_{(z - OLD_Z) / STEP + 1}`
	end
	return `C{(x - X0) / STEP + 1}_{(z - NORTH_Z) / STEP + 1}`
end

-- Whether there's a street corner at (x, z): the north side is narrower, and the last row south
-- is only either side of the motel.
local function hasCorner(x: number, z: number): boolean
	if z < Z0 then
		return x >= NORTH_X
	end
	return z <= Z1 or math.abs(x) > OLD_X
end

function CityBlocks.roads(plan)
	-- the roads out of the old grid's edges start from the new edges instead
	plan.unlink(id(-480, -160), "W1")
	plan.unlink(id(-480, -480), "WD")
	plan.unlink(id(0, -480), "N1")
	plan.unlink(id(480, -160), "HR1")
	plan.unlink("HR1", "HR2")
	plan.nodes.HR1 = nil

	for x = X0, X1, STEP do
		for z = NORTH_Z, SOUTH_Z, STEP do
			if not isOld(x, z) and hasCorner(x, z) then
				plan.node(id(x, z), x, z, "Downtown")
			end
		end
	end
	-- the last row's inner corners are on the old ramps down to the highway
	plan.split(id(-480, 160), "H2", id(-480, SOUTH_Z), -480, SOUTH_Z, "Downtown")
	plan.split(id(480, 160), "H5", id(480, SOUTH_Z), 480, SOUTH_Z, "Downtown")

	local function join(ax: number, az: number, bx: number, bz: number)
		local a, b = id(ax, az), id(bx, bz)
		if not plan.nodes[a] or not plan.nodes[b] or table.find(plan.nodes[a].links, b) then
			return
		end
		plan.link(a, b, "street", true)
	end
	for x = X0, X1, STEP do
		for z = NORTH_Z, SOUTH_Z, STEP do
			-- (not across the motel's side of town, between the two south rows)
			if not (z == SOUTH_Z and x == -480) then
				join(x, z, x + STEP, z)
			end
			join(x, z, x, z + STEP)
		end
	end

	plan.link(id(-960, -160), "W1", "street", true)
	plan.link(id(-960, -800), "WD", "dirt", true)
	-- Ridge Road runs past the city's north edge: two streets go up to it, and the dirt road from
	-- the quarry comes in between the towers
	plan.unlink("N1", "N2")
	plan.unlink("D5", "N1")
	plan.nodes.N1 = nil
	plan.link(id(480, NORTH_Z), "N2", "street", true)
	plan.split("N2", "N3", "N2B", 960, -1556, "Outskirts")
	plan.link(id(960, NORTH_Z), "N2B", "street", true)
	plan.link(id(0, NORTH_Z), "D5", "dirt", true)
	plan.link(id(960, -160), "HR2", "street", true)
	-- two more ways down to the highway
	plan.split("HW4", "H2", "HWC", -800, 440, "Highway")
	plan.link(id(-800, SOUTH_Z), "HWC", "street", true)
	plan.split("H5", "HE1", "HEC", 800, 440, "Highway")
	plan.link(id(800, SOUTH_Z), "HEC", "street", true)
end

-- Where the towers cluster: full height at the peak, none `reach` studs away.
local PEAKS = {
	{ at = Vector2.new(-240, -640), reach = 420 },
	{ at = Vector2.new(720, -400), reach = 430 },
	{ at = Vector2.new(-720, -240), reach = 400 },
	{ at = Vector2.new(240, -680), reach = 330 },
	{ at = Vector2.new(400, -1040), reach = 420 },
	{ at = Vector2.new(-160, -1060), reach = 300 },
}

-- Blocks with something particular on them, by their middle.
local SPECIAL: { [string]: string } = {
	["-560,-560"] = "park",
	["560,-240"] = "park",
	["80,-560"] = "plaza",
	["-880,-80"] = "park",
	["880,80"] = "park",
	["-560,80"] = "parking",
	["560,-720"] = "parking",
	["-880,-720"] = "parking",
	["720,-400"] = "plaza",
	["-720,-240"] = "plaza",
	["-560,240"] = "low",
	["-880,240"] = "brick",
	["560,240"] = "low",
	["880,240"] = "low",
	["80,-1040"] = "park",
	["400,-1040"] = "plaza",
	["-400,-1200"] = "parking",
	["880,-1200"] = "park",
	["720,-880"] = "parking",
	["240,-1200"] = "shops",
}

-- walls: the palette's, plus darker and paler towers
local WALLS = table.clone(Palette.Buildings)
for _, c in {
	Color3.fromRGB(70, 86, 116),
	Color3.fromRGB(94, 98, 110),
	Color3.fromRGB(226, 228, 232),
	Color3.fromRGB(126, 92, 84),
	Color3.fromRGB(88, 126, 132),
	Color3.fromRGB(176, 92, 78),
	Color3.fromRGB(96, 132, 168),
	Color3.fromRGB(214, 178, 120),
} do
	table.insert(WALLS, c)
end

function CityBlocks.build(map: Instance, kit)
	local rng = Random.new(2077)
	local city = Instance.new("Folder")
	city.Name = "CityBlocks"

	local function pick(list)
		return list[rng:NextInteger(1, #list)]
	end

	-- A building mesh `stretch` times its usual height (about its base).
	local function put(name: string, x: number, z: number, facing: Vector3, stretch: number, color: Color3?)
		local template = kit.buildingTemplate(name)
		if not template then
			-- graybox: the size its mesh would be
			return kit.building(city, Vector3.new(x, TOP, z), Vector3.new(50, 60 * stretch, 50), color or pick(WALLS), facing)
		end
		local base = Vector3.new(x, TOP, z)
		local model = kit.placeTemplate(city, template, base, facing, color or pick(WALLS), "Building")
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				local up = p.CFrame.UpVector
				-- parts stand upright in these meshes; anything that doesn't is left its own size
				if math.abs(up.Y) > 0.99 then
					p.Size *= Vector3.new(1, stretch, 1)
				end
				p.CFrame += Vector3.new(0, (p.Position.Y - TOP) * (stretch - 1), 0)
			end
		end
		return model
	end

	-- A mast with a red light on a tall roof.
	local function mast(model: Model)
		local cf, size = model:GetBoundingBox()
		local top = cf.Position.Y + size.Y / 2 - 1
		local height = rng:NextInteger(16, 34)
		for i, w in { 1.6, 0.8 } do
			kit.part(city, {
				Name = "Mast",
				Size = Vector3.new(w, height / 2, w),
				Position = Vector3.new(cf.Position.X, top + height / 2 * (i - 0.5), cf.Position.Z),
				Color = Palette.Roof,
				CanCollide = false,
			})
		end
		kit.part(city, {
			Name = "MastLight",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2, 2, 2),
			Position = Vector3.new(cf.Position.X, top + height, cf.Position.Z),
			Color = Palette.SirenRed,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- One of the part-built towers (Tools.Towers)
	local dealer = Towers.dealer(kit.part, rng)
	local function special(x: number, z: number, width: number, height: number, facing: Vector3)
		return dealer.build(city, Vector3.new(x, TOP, z), width, height, pick(WALLS), facing)
	end

	-- Four buildings back to back, facing the streets east and west. "Special" is a part-built one.
	local function quad(cx: number, cz: number, names: { string }, low: number, high: number)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local name, stretch = pick(names), rng:NextNumber(low, high)
				local x, z, facing = cx + sx * 30.5, cz + sz * 28, Vector3.new(sx, 0, 0)
				if name == "Special" then
					special(x, z, 48, 118 * stretch, facing)
				else
					put(name, x, z, facing, stretch)
				end
			end
		end
	end

	-- Two tall offices either side of a paved square with planters.
	local function plaza(cx: number, cz: number, height: number)
		for _, sx in { -1, 1 } do
			mast(put("OfficeTall", cx + sx * 30.5, cz + 30, Vector3.new(sx, 0, 0), height * rng:NextNumber(0.85, 1.1)))
		end
		kit.part(city, {
			Name = "Paving",
			Size = Vector3.new(116, 0.1, 54),
			Position = Vector3.new(cx, TOP + 0.05, cz - 31),
			Color = Palette.Sidewalk:Lerp(Palette.Roof, 0.2),
			CastShadow = false,
		})
		for _, dx in { -42, -14, 14, 42 } do
			local at = Vector3.new(cx + dx, TOP, cz - 34)
			kit.part(city, { Name = "Planter", Size = Vector3.new(9, 1.8, 9), Position = at + Vector3.new(0, 0.9, 0), Color = Palette.Curb })
			kit.tree(city, at + Vector3.new(0, 1.6, 0), 0.6)
			kit.part(city, { Name = "Bench", Size = Vector3.new(8, 0.5, 2), Position = at + Vector3.new(0, 1.8, 10), Color = Palette.Wood })
			for _, lx in { -3, 3 } do
				kit.part(city, { Name = "BenchLeg", Size = Vector3.new(0.6, 1.6, 1.8), Position = at + Vector3.new(lx, 0.8, 10), Color = Palette.Roof })
			end
		end
	end

	local function block(x0: number, z0: number)
		local x1, z1 = x0 + STEP, z0 + STEP
		local cx, cz = x0 + STEP / 2, z0 + STEP / 2
		local height = 0
		for _, peak in PEAKS do
			height = math.max(height, 1 - (Vector2.new(cx, cz) - peak.at).Magnitude / peak.reach)
		end
		local kind = SPECIAL[`{cx},{cz}`]
		if not kind then
			local roll = rng:NextNumber()
			if height > 0.55 then
				kind = if roll < 0.45 then "tower" elseif roll < 0.8 then "high" else "plaza"
			elseif height > 0.2 then
				kind = if roll < 0.15 then "tower" elseif roll < 0.85 then "mid" else "brick"
			else
				kind = if roll < 0.35 then "brick" elseif roll < 0.8 then "shops" else "low"
			end
		end

		if kind == "park" then
			kit.parkBlock(city, x0, z0, x1, z1)
			return
		elseif kind == "parking" then
			kit.parkingBlock(city, x0, z0, x1, z1)
			-- some of the bays taken
			for row = -1, 1, 2 do
				for i = -4, 3 do
					if rng:NextNumber() < 0.45 then
						local at = Vector3.new(cx + (i + 0.5) * 11, TOP + 0.2, cz + row * 28)
						kit.displayCar(city, CFrame.lookAt(at, at + Vector3.new(0, 0, -row)), pick(Palette.CarColors), if rng:NextNumber() < 0.2 then "Van" else "Sedan")
					end
				end
			end
			return
		elseif kind == "low" then
			kit.lowBlock(city, x0, z0, x1, z1)
			return
		end

		kit.blockBase(city, x0, z0, x1, z1)
		if kind == "tower" then
			local facing, stretch = pick({ Vector3.new(0, 0, -1), Vector3.new(0, 0, 1) }), rng:NextNumber(0.8, 1.05) + height * 0.25
			if rng:NextNumber() < 0.75 then
				special(cx, cz, rng:NextNumber(84, 100), 190 * stretch, facing)
			else
				mast(put("Tower", cx, cz, facing, stretch))
			end
		elseif kind == "plaza" then
			plaza(cx, cz, 0.95 + height * 0.3)
		elseif kind == "high" then
			quad(cx, cz, { "OfficeTall", "Special", "Special", "Special", "Office" }, 0.85, 1.35)
		elseif kind == "mid" then
			quad(cx, cz, { "Office", "Midrise", "Special", "Special", "OfficeTall" }, 0.7, 1.15)
		elseif kind == "brick" then
			put("BrickBlock", cx, cz, pick({ Vector3.new(0, 0, -1), Vector3.new(0, 0, 1) }), rng:NextNumber(0.7, 1.1), pick(Palette.Industrial))
		else
			quad(cx, cz, { "Midrise", "Midrise", "Office" }, 0.6, 0.9)
		end
	end

	kit.withRng(2078, function()
		for x0 = X0, X1 - STEP, STEP do
			for z0 = NORTH_Z, SOUTH_Z - STEP, STEP do
				if z0 < Z0 and x0 < NORTH_X then
					continue
				end
				local old = x0 >= -OLD_X and x0 < OLD_X and z0 >= OLD_Z
				if old or (z0 >= Z1 and math.abs(x0 + STEP / 2) < OLD_X) then
					continue
				end
				block(x0, z0)
				-- a lamp on the corner and one halfway along two sides, as downtown
				local inset = STREET / 2 + 2
				kit.streetLight(city, Vector3.new(x0 + inset, 0, z0 + inset), Vector3.new(-1, 0, 0))
				kit.streetLight(city, Vector3.new(x0 + STEP / 2, 0, z0 + inset), Vector3.new(0, 0, -1))
				kit.streetLight(city, Vector3.new(x0 + inset, 0, z0 + STEP / 2 + 12), Vector3.new(-1, 0, 0))
			end
			task.wait()
		end
		-- the empty lot beside the Sunset Motel: a long park, down to the highway
		kit.parkBlock(city, 160, 160, 480, 394)
		for _, side in { -1, 1 } do
			for i = -1, 1 do
				kit.tree(city, Vector3.new(320 + side * rng:NextNumber(104, 124), TOP, 277 + i * 62), rng:NextNumber(0.8, 1.1))
			end
			kit.part(city, { Name = "Path", Size = Vector3.new(112, 0.2, 8), Position = Vector3.new(320 + side * 76, TOP + 0.4, 277), Color = Palette.Sidewalk, CastShadow = false })
			for _, dz in { -7, 7 } do
				kit.part(city, { Name = "Bench", Size = Vector3.new(8, 0.5, 2), Position = Vector3.new(320 + side * 60, TOP + 1.8, 277 + dz), Color = Palette.Wood })
				for _, lx in { -3, 3 } do
					kit.part(city, { Name = "BenchLeg", Size = Vector3.new(0.6, 1.6, 1.8), Position = Vector3.new(320 + side * 60 + lx, TOP + 0.8, 277 + dz), Color = Palette.Roof })
				end
			end
		end
	end)
	kit.flush(city, map)
end

return CityBlocks
