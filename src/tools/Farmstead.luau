--!nocheck
-- The farm on the south farm road. The drive comes in under a gateway to a dirt yard (the "Farmstead
-- Barn" drop-off is in the middle of it) with the barn at its head, open at both ends and big enough
-- to drive through, and a lane around behind it. The farmhouse and its garden are on the west side,
-- the cow pasture and the pigs on the east, the orchard past the house, and the fields behind,
-- with sunflowers along the road.
--
-- The models are from art/blender/farm.py and farm_props.py (Tools.Meshes). MapBuilder passes in its helpers (`kit`).

local CollectionService = game:GetService("CollectionService")

local Palette = require(game:GetService("ReplicatedStorage").Shared.Palette)
local Meshes = require(script.Parent.Meshes)

local Farmstead = {}

-- { x0, z0, x1, z1 }: old trees and hills are cleared off this
Farmstead.GROUND = { -1200, 1740, -605, 2150 }

local rgb = Color3.fromRGB
local CREAM = rgb(250, 240, 214)
local WARM = rgb(255, 214, 150)
local SOIL = rgb(96, 68, 50)
local DIRT_TOP = 0.2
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
	-- Flat ground of one color between two corners.
	local function ground(name: string, x0: number, z0: number, x1: number, z1: number, color: Color3, top: number?)
		local p = part(farm, {
			Name = name,
			Size = Vector3.new(x1 - x0, 1, z1 - z0),
			Position = Vector3.new((x0 + x1) / 2, (top or DIRT_TOP) - 0.5, (z0 + z1) / 2),
			Color = color,
			CastShadow = false,
		})
		p:SetAttribute("Surface", "dirt")
		return p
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
	ground("Lot", -921, 1919, -879, 1986, Palette.Dirt, 0.16)
	ground("Lot", -976, 1986, -880, 2010, Palette.Dirt, 0.18)
	ground("Lot", -976, 1918, -952, 1987, Palette.Dirt, 0.17)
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

	ground("Mud", -757, 1959, -711, 1989, rgb(118, 84, 62), 0.12)
	fence("FarmFence", 12, { { -760, 1956 }, { -708, 1956 }, { -708, 1992 }, { -760, 1992 } })
	put("WaterTrough", turned(-734, 1961, 0))

	for _, a in ANIMALS do
		put(a[1], turned(a[2], a[3], a[4], if a[1] == "Pig" then 0.12 else 0), { scale = Vector3.one * a[5], tints = if a[1] == "Sheep" then { Body = WOOL } else nil })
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
		ground("Field", cx - w / 2 - 2, cz - d / 2 - 2, cx + w / 2 + 2, cz + d / 2 + 2, SOIL, 0.14)
		for i = 1, nx do
			for j = 1, nz do
				-- every other tile back to front, so they don't look the same (sunflowers all face the road)
				local back = crop ~= "CropSunflower" and (i * 3 + j * 5) % 4 < 2
				put(crop, CFrame.new(cx - w / 2 + (i - 0.5) * TILE, 0.1, cz - d / 2 + (j - 0.5) * TILE) * CFrame.Angles(0, if back then math.pi else 0, 0))
			end
		end
		task.wait()
	end
	put("Scarecrow", facing(-862, 2033, NORTH), { scale = Vector3.one * 1.15 })
	put("Scarecrow", facing(-710, 2082, WEST), { scale = Vector3.one * 1.1 })
	for _, at in { { -794, 2046, 10 }, { -790, 2070, 80 }, { -794, 2098, 40 }, { -954, 2022, 60 } } do
		put("HayRound", turned(at[1], at[2], at[3]))
	end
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
