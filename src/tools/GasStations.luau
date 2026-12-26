--!nocheck
-- v0.11 The island's gas stations, all Sundial's: South Strip, the highway rest stop, Pinehaven (whose
-- canopy is a shingled timber one over the town's own GAS & GROCERY), and three on lots of their own
-- beside the road: by Joule Junction, on the docks road and outside Slackwater.
--
-- The models are from art/blender/gas.py (the GasStations bundle; Tools.Meshes). They stand in for
-- what MapBuilder built there, which is taken away; until they're imported it all stays as it was.
-- MapBuilder.rebuildGasStations redoes just this.

local CollectionService = game:GetService("CollectionService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Meshes = require(script.Parent.Meshes)

local GasStations = {}

local NAMES = { "FuelCanopy", "FuelIsland", "FuelShop", "FuelSign", "FuelAir", "FuelCanopyTown" }
local CREAM = Color3.fromRGB(255, 244, 218)
local PRICES = { "REGULAR  2.89", "PLUS  3.19", "DIESEL  3.45" }
-- light panels by day, before they come on
local PANEL = Color3.fromRGB(212, 208, 195)

-- `center` is the middle of the canopy, whose islands stand `spread` either side of it; everything
-- faces -Z (or +Z, `turned`), but the road sign, which is read from both ends of the road. The rest are
-- offsets. `lot`: how far from the middle to the road's edge; the lot's paved from there back.
local SITES = {
	{ name = "GasStation", folder = "SouthStrip", center = Vector3.new(-330, 0.4, 240), spread = 20, canopy = "FuelCanopy", shop = 50, sign = Vector3.new(-42, 0, -40), air = Vector3.new(42, 0, 18) },
	{ name = "RestStopStation", folder = "SouthStrip", center = Vector3.new(-1950, 0.4, 585), spread = 20, canopy = "FuelCanopy", shop = 45, sign = Vector3.new(-56, 0, -23), air = Vector3.new(44, 0, 21) },
	{ name = "PinehavenStation", folder = "Pinehaven", center = Vector3.new(-2497, 1.4, 166), spread = 18, canopy = "FuelCanopyTown", sign = Vector3.new(-30, 0, 42), signScale = 0.75, air = Vector3.new(38, 0, 6) },
	{ name = "JouleStation", folder = "Services", center = Vector3.new(-2405, 0.4, 1587), spread = 20, canopy = "FuelCanopy", shop = 45, sign = Vector3.new(-49, 0, -29), air = Vector3.new(47, 0, 21), lot = 39 },
	{ name = "DocksStation", folder = "Services", center = Vector3.new(3115, 0.4, 313), spread = 20, canopy = "FuelCanopy", shop = 45, sign = Vector3.new(-49, 0, -29), air = Vector3.new(47, 0, 21), lot = 39 },
	{ name = "SlackwaterStation", folder = "Services", center = Vector3.new(3030, 0.4, 1443), turned = true, spread = 20, canopy = "FuelCanopy", shop = 45, sign = Vector3.new(-49, 0, -29), air = Vector3.new(47, 0, 21), lot = 39 },
}
local LOT = { half = 56, back = 64 } -- how wide each way, and how far behind the middle
local ASPHALT, EDGE = Color3.fromRGB(74, 76, 84), Color3.fromRGB(168, 166, 160)

-- what MapBuilder leaves on a station's forecourt
local PLAIN = { Canopy = true, CanopyTrim = true, CanopyPanel = true, CanopyLight = true, Pillar = true, DoorLight = true, FuelPump = true, PumpIsland = true, PumpScreen = true, PumpHose = true }

local function clear(map: Instance, folder: Instance, site)
	local function near(p: Vector3, reach: number): boolean
		return (Vector3.new(p.X, 0, p.Z) - Vector3.new(site.center.X, 0, site.center.Z)).Magnitude < reach
	end
	for _, home in { folder, map:FindFirstChild("Services") } do
		for _, d in home:GetChildren() do
			if d:IsA("BasePart") and PLAIN[d.Name] and near(d.Position, 62) then
				d:Destroy()
			elseif d:IsA("Model") and d.Name == site.name then
				d:Destroy()
			elseif site.shop and d:IsA("Model") and d.Name == "Building" and near(d:GetPivot().Position, site.shop + 5) then
				d:Destroy() -- (the rest stop's old shop)
			end
		end
	end
end

-- Makes the ground flat round `middle`, of whatever it is at the nearest flat place beside it.
local function level(middle: Vector3, wide: number, deep: number)
	local terrain = workspace.Terrain
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { terrain }
	local like: Vector3? = nil
	for out = 20, 90, 4 do
		for _, along in { 0, -20, 20, -40, 40 } do
			for _, s in { -1, 1 } do
				local at = Vector3.new(middle.X + s * (wide + out), 0, middle.Z + along)
				local hit = workspace:Raycast(at + Vector3.new(0, 60, 0), Vector3.new(0, -90, 0), params)
				if not like and hit and math.abs(hit.Position.Y) < 0.06 and hit.Normal.Y > 0.999 then
					like = at
				end
			end
		end
	end
	assert(like, "no flat ground by the lot")
	local x, z = like.X // 4 * 4, like.Z // 4 * 4
	-- (by channel, which keeps the ground's own painted materials)
	local column = terrain:ReadVoxelChannels(Region3.new(Vector3.new(x, -16, z), Vector3.new(x + 4, 32, z + 4)), 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
	local x0, z0 = (middle.X - wide) // 4 * 4, (middle.Z - deep) // 4 * 4
	local nx, nz = math.ceil((middle.X + wide - x0) / 4), math.ceil((middle.Z + deep - z0) / 4)
	local m, o, w = {}, {}, {}
	for i = 1, nx do
		m[i], o[i], w[i] = {}, {}, {}
		for j = 1, 12 do
			m[i][j] = table.create(nz, column.SolidMaterialIndex[1][j][1])
			o[i][j] = table.create(nz, column.SolidOccupancy[1][j][1])
			w[i][j] = table.create(nz, 0)
		end
	end
	terrain:WriteVoxelChannels(Region3.new(Vector3.new(x0, -16, z0), Vector3.new(x0 + nx * 4, 32, z0 + nz * 4)), 4, { SolidMaterialIndex = m, SolidOccupancy = o, LiquidOccupancy = w })
end

-- A station's own lot: the ground under it made level, whatever grew there taken away, and paved from
-- the road's edge back, with a curb on the three other sides.
local function pave(map: Instance, station: Model, site, base: CFrame, kit)
	local deep = site.lot + LOT.back
	local middle = base * CFrame.new(0, 0, (LOT.back - site.lot) / 2)
	for _, name in { "Greenery", "Moorland", "Drylands" } do
		-- (Tools.Optimize keeps it all in "Square" models: only what's in them goes)
		local wild = map:FindFirstChild(name)
		for _, d in if wild then wild:GetDescendants() else {} do
			if (d:IsA("Model") or d:IsA("BasePart")) and (d.Parent == wild or d.Parent and d.Parent.Parent == wild) and not string.match(d.Name, "^Square ") then
				local at, size = d:GetPivot(), if d:IsA("Model") then d:GetExtentsSize() else d.Size
				local off, reach = middle:PointToObjectSpace(at.Position), math.min(size.X, size.Z) / 2
				if math.abs(off.X) < LOT.half + 2 + reach and math.abs(off.Z) < deep / 2 + 2 + reach then
					d:Destroy()
				end
			end
		end
	end
	level(middle.Position, LOT.half + 6, deep / 2)
	local function slab(name: string, x: number, z: number, wide: number, long: number, top: number, color: Color3)
		kit.part(station, { Name = name, Size = Vector3.new(wide, 1.4, long), CFrame = middle * CFrame.new(x, top - 0.7, z), Color = color, Material = Enum.Material.SmoothPlastic, CanCollide = name == "Lot" })
	end
	slab("Lot", 0, 0, LOT.half * 2, deep, 0, ASPHALT)
	for _, s in { -1, 1 } do
		slab("LotCurb", s * (LOT.half + 0.75), 0, 1.5, deep, 0.5, EDGE)
	end
	slab("LotCurb", 0, deep / 2 + 0.75, LOT.half * 2 + 3, 1.5, 0.5, EDGE)
end

-- Whether the models are all there to be placed.
function GasStations.ready(kit): boolean
	for _, name in NAMES do
		if not kit.buildingTemplate(name) then
			return false
		end
	end
	return true
end

function GasStations.build(map: Instance, kit): string
	if not GasStations.ready(kit) then
		return "Gas stations: the models aren't imported yet, so the plain ones stay"
	end

	local function letter(model: Model, name: string, text: string, back: boolean?)
		local board = model:FindFirstChild(name) :: BasePart?
		if board then
			local canvas = Vector2.new(board.Size.X, board.Size.Y) * 30
			for _, side in if back then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Front } do
				kit.letterSign(board, side, canvas, text, Enum.Font.FredokaOne, CREAM, 0.3)
			end
		end
	end
	-- its Lamp comes on at dusk and is plain by day
	local function lamps(model: Model)
		local lamp = model:FindFirstChild("Lamp") :: BasePart?
		if lamp then
			lamp.Material, lamp.Color = Enum.Material.SmoothPlastic, PANEL
			CollectionService:AddTag(lamp, "StreetLight")
		end
	end

	for _, site in SITES do
		local folder = map:FindFirstChild(site.folder)
		clear(map, folder, site)
		local station = Instance.new("Model")
		station.Name = site.name
		local base = CFrame.new(site.center) * CFrame.Angles(0, if site.turned then math.pi else 0, 0)
		if site.lot then
			pave(map, station, site, base, kit)
		end

		local canopy = Meshes.place(station, site.canopy, base)
		letter(canopy, "Face", "SUNDIAL", true)
		lamps(canopy)
		kit.canopyGlow(station, base * CFrame.new(0, if site.shop then 16 else 14.3, 0), Vector2.new(56, if site.shop then 32 else 24))

		for _, s in { -1, 1 } do
			local at = base * CFrame.new(s * site.spread, 0, 0)
			Meshes.place(station, "FuelIsland", at)
			-- the Refuel prompt: one to an island, where either pump is in reach
			local marker = kit.part(station, {
				Name = "FuelPump",
				Size = Vector3.new(3, 6, 2),
				CFrame = at * CFrame.new(0, 3.6, 0),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			})
			CollectionService:AddTag(marker, Config.Tags.FuelPump)
		end

		if site.shop then
			local shop = Meshes.place(station, "FuelShop", base * CFrame.new(0, 0, site.shop))
			letter(shop, "Face", "SUNDIAL MART")
			lamps(shop)
			kit.doorLight(station, (base * CFrame.new(0, 9.4, site.shop - 15)).Position)
		end

		local k = site.signScale or 1
		local sign = Meshes.place(station, "FuelSign", base * CFrame.new(site.sign) * CFrame.Angles(0, math.rad(site.signYaw or 90), 0), { scale = Vector3.one * k })
		letter(sign, "Face", "SUNDIAL", true)
		for i, price in PRICES do
			letter(sign, `Price{i}`, price, true)
		end
		lamps(sign)
		Meshes.place(station, "FuelAir", base * CFrame.new(site.air))
		station.Parent = folder
	end
	return `Gas stations: {#SITES} built`
end

return GasStations
