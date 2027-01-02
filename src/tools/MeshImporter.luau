--!strict
-- Edit-mode importer for the Blender meshes (art/blender). Studio's FBX importer only runs from its
-- UI, so this rebuilds each part from the JSON written by art/blender/roblox_export.py, uploads it
-- as a Mesh asset on your account and saves templates under ServerStorage.Assets:
--   Assets.Vehicles.<Sedan|Police|Van>   (origin = Chassis center, front = -Z)
--   Assets.Buildings.<Name>               (origin = footprint center on the ground, street = -Z)
--   Assets.Nature.<Name>                  (trees, bush, rocks, grass tuft; origin on the ground)
--   Assets.Environment.<Name>             (road tiles, sand, water, clouds; see art/blender/environment.py)
-- Serve the JSON locally, then run from the command bar:
--   python -m http.server 8765 --bind 127.0.0.1 --directory art/export/roblox
--   require(game.ServerStorage.Tools.MeshImporter).importAll("http://127.0.0.1:8765")
-- Uploads are cached by content hash (Assets:GetAttribute("mesh_<hash>")), so re-running only
-- uploads parts whose geometry changed.
--
-- CreateAssetAsync only works in local plugins, and not on every account yet. Fallback: import
-- art/export/*.fbx, art/export/buildings/*.fbx, art/export/nature/*.fbx and art/export/environment/*.fbx with File > Import 3D (anywhere in Workspace),
-- then run MeshImporter.adoptAll("http://127.0.0.1:8765"). The JSON supplies each part's
-- placement, size, color and collision, so the import's scale and position don't matter.

local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local MeshImporter = {}

MeshImporter.Vehicles = { "Sedan", "Police", "Van", "Boat", "Plane", "Kestrel", "Seraph", "Voltaic", "Rims", "Wraps" }
MeshImporter.Buildings = {
	"Shop",
	"ShopTall",
	"Midrise",
	"Office",
	"OfficeTall",
	"Tower",
	"BrickBlock",
	"PoliceStation",
	"WarehouseLarge",
	"WarehouseSmall",
	"Motel",
	"GasStation",
	"Sawmill",
	"RestStop",
	"Cabin",
	"Barn",
	"Silo",
	"Lighthouse",
	"WaterTower",
	"Hangar",
	"MotelSign",
	"Billboard",
	"TownSign",
	"PinehavenJail",
	"Showroom",
	"AutoRepair",
	"MarinaOffice",
	"Bank",
	"Fountain",
	-- art/blender/towers.py
	"TowerDeco",
	"TowerDrum",
	"TowerTwist",
	"TowerTwin",
	"TowerSlant",
	"TowerCopper",
	"TowerTerrace",
	"TowerFins",
	"TowerDecoBig",
	"TowerDrumBig",
	"TowerTwistBig",
	"TowerTwinBig",
	"TowerSlantBig",
	"TowerCopperBig",
	"TowerTerraceBig",
	"TowerFinsBig",
}
-- Sets of models uploaded as one FBX each (art/blender/docks.py, joule.py, timber.py and farm.py write
-- art/export/bundles/<set>.fbx and .json); adopt them with adoptBundle. Templates land in Buildings.
-- The last three are remakes (finekit.py) of models already on the map: Tools.Refresh adopts them and
-- changes the copies over.
MeshImporter.Bundles = { "Docks", "JouleShells", "JouleProps", "JouleShells2", "JouleProps2", "TimberBuildings", "TimberProps", "FarmBuildings", "FarmProps", "FarmEdges", "PinehavenBuildings", "PinehavenProps", "Desert", "GasStations", "CityBlocks", "CityWorks", "Greenery", "Motel" }
MeshImporter.Nature = { "TreeRound", "TreePine", "TreeTall", "Bush", "RockA", "RockB", "RockC", "GrassTuft" }
MeshImporter.Environment = {
	"RoadStreet",
	"RoadHighway",
	"RoadDirt",
	"RoadIntersection",
	"RoadCurve",
	"SandDuneA",
	"SandDuneB",
	"SandPatch",
	"BeachSlope",
	"Starfish",
	"WaterTile",
	"WaterDeep",
	"WaveCrest",
	"ShoreFoam",
	"CloudA",
	"CloudB",
	"CloudC",
}

type PartData = {
	name: string,
	color: { number },
	kind: string,
	center: { number },
	positions: { number },
	triangles: { number },
	-- smooth-shaded parts: unique normals (x, y, z, ...) and one index into them per corner
	normals: { number }?,
	normalIndex: { number }?,
	-- spinning parts (propellers): the point they turn about, relative to the part's center
	pivot: { number }?,
	-- bundles: the part's size, in place of its positions and triangles
	size: { number }?,
}

-- How parts collide, by category. Nature, Vehicles and Environment: only what's listed. Buildings:
-- every part does (v0.9), by its own shape, except the soft ones below. What's
-- seen is what stops a player, a car and the camera, which only opaque colliding parts do.
local COLLISION: { [string]: { [string]: Enum.CollisionFidelity } } = {
	-- tree trunks and rocks stop cars; leaves and grass don't
	Nature = {
		Trunk = Enum.CollisionFidelity.Box,
		Rock = Enum.CollisionFidelity.Hull,
	},
	Vehicles = {},
	-- in someone's hands: never in the way of anything
	Gear = {},
	-- pure dressing: roads keep their flat Parts underneath for driving
	Environment = {},
}

-- water and flags: walked and looked through (a building's own planting is as solid as the rest)
local SOFT: { [string]: boolean } = {}
for _, name in { "Flag", "Water", "WaterTop", "Fall", "FallTop", "Flame", "FlameCore" } do
	SOFT[name] = true
end
-- and long grass and flowers, wherever they grow (art/blender/farm_edges.py)
for _, name in { "Grass", "GrassLight", "GrassDry", "Seeds", "Stems", "Moss", "Blossom", "FlowerWhite", "FlowerYellow", "FlowerBlue", "FlowerRed" } do
	SOFT[name] = true
end
-- the forest's plants (art/blender/timber.py): like Nature, only a trunk stops anything
local WILD: { [string]: boolean } = {}
for _, name in { "FirGiant", "FirTall", "FirYoung", "TreeBirch", "Fern", "FlowersWhite", "FlowersPurple" } do
	WILD[name] = true
end
-- and the farm's crops and orchard (farm_props.py)
for _, name in { "CropCorn", "CropWheat", "CropCabbage", "CropPumpkin", "CropSunflower", "AppleTree", "FieldVerge", "MeadowClump", "MeadowClumpB", "ShrubWhite", "ShrubPink" } do
	WILD[name] = true
end
-- and the dry country's (desert.py): cactus and tree trunks stop things, the rest doesn't
for _, name in { "CactusTall", "CactusYoung", "CactusPear", "CactusBarrel", "DesertAgave", "DesertAgaveTall", "DesertJoshua", "DesertJoshuaB", "DesertOcotillo", "DesertSnag", "DesertOak", "DesertOakB", "DesertSage", "DesertSageB", "DesertGrass", "DesertGrassTall", "DesertPoppies", "SandDrift" } do
	WILD[name] = true
end
-- ...but these are solid throughout: clipped hedges stand like a wall, and a dune is a hill
local FIRM: { [string]: boolean } = { HedgeRow = true, Hedgerow = true, JouleTopiary = true, SandDuneA = true, SandDuneB = true, SideTrack = true, SideMouth = true, RailTrack = true, RailPortal = true, RailTunnel = true, SideDoorway = true, SideRaft = true, SidePlane = true, SideCrate = true, SideCart = true, SideVaultDoor = true }

local function assetsFolder(): Folder
	local assets = ServerStorage:FindFirstChild("Assets") :: Folder?
	if not assets then
		local f = Instance.new("Folder")
		f.Name = "Assets"
		f.Parent = ServerStorage
		assets = f
	end
	return assets :: Folder
end

local function subfolder(name: string): Folder
	local assets = assetsFolder()
	local f = assets:FindFirstChild(name) :: Folder?
	if not f then
		local new = Instance.new("Folder")
		new.Name = name
		new.Parent = assets
		f = new
	end
	return f :: Folder
end

-- FNV-1a over the geometry, so identical parts (wheels, lights, sirens) share one asset
local function hashPart(part: PartData): string
	local h = 2166136261
	local function feed(n: number)
		local v = math.round(n * 1000) % 4294967296
		h = bit32.bxor(h, v)
		-- h * 16777619 mod 2^32, split (16777619 = 2^24 + 403) so it stays exact in a double
		h = ((h % 256) * 16777216 + h * 403) % 4294967296
	end
	for _, n in part.positions do
		feed(n)
	end
	for _, n in part.triangles do
		feed(n)
	end
	-- normals change the asset too (smooth vs flat), so they're part of its identity
	for _, n in part.normals or {} do
		feed(n)
	end
	for _, n in part.normalIndex or {} do
		feed(n)
	end
	return string.format("%08x%04x", h, #part.triangles % 65536)
end

local function buildEditableMesh(part: PartData): EditableMesh
	local mesh = AssetService:CreateEditableMesh()
	local verts = table.create(#part.positions // 3)
	local points = table.create(#part.positions // 3)
	local p = part.positions
	for i = 1, #p, 3 do
		local v = Vector3.new(p[i], p[i + 1], p[i + 2])
		table.insert(points, v)
		table.insert(verts, mesh:AddVertex(v))
	end
	-- smooth parts: their exported corner normals
	local normalIds: { number }? = nil
	if part.normals and part.normalIndex then
		normalIds = table.create(#part.normals // 3)
		local nv = part.normals
		for i = 1, #nv, 3 do
			table.insert(normalIds :: { number }, mesh:AddNormal(Vector3.new(nv[i], nv[i + 1], nv[i + 2])))
		end
	end
	local t = part.triangles
	for i = 1, #t, 3 do
		local a, b, c = t[i] + 1, t[i + 1] + 1, t[i + 2] + 1
		local face = mesh:AddTriangle(verts[a], verts[b], verts[c])
		if normalIds then
			local idx = part.normalIndex :: { number }
			mesh:SetFaceNormals(face, { normalIds[idx[i] + 1], normalIds[idx[i + 1] + 1], normalIds[idx[i + 2] + 1] })
		else
			-- flat shading: one normal per face
			local n = (points[b] - points[a]):Cross(points[c] - points[a])
			local normal = mesh:AddNormal(if n.Magnitude > 1e-9 then n.Unit else Vector3.yAxis)
			mesh:SetFaceNormals(face, { normal, normal, normal })
		end
	end
	return mesh
end

local function upload(part: PartData, assetName: string): number
	local assets = assetsFolder()
	local key = "mesh_" .. hashPart(part)
	local cached = assets:GetAttribute(key)
	if typeof(cached) == "number" then
		return cached
	end
	local mesh = buildEditableMesh(part)
	local result, assetId = AssetService:CreateAssetAsync(mesh, Enum.AssetType.Mesh, {
		Name = `{assetName}_{part.name}`,
		Description = "Syndicate City mesh from art/blender",
	})
	mesh:Destroy()
	if result ~= Enum.CreateAssetResult.Success then
		error(`upload of {assetName}.{part.name} failed: {result}`)
	end
	assets:SetAttribute(key, assetId)
	return assetId
end

local meshPartCache: { [string]: MeshPart } = {}

local function meshPart(assetId: number, fidelity: Enum.CollisionFidelity): MeshPart
	local cacheKey = `{assetId}_{fidelity.Name}`
	local base = meshPartCache[cacheKey]
	if not base then
		local lastErr
		-- a fresh upload can take a moment to become loadable
		for attempt = 1, 10 do
			local ok, result = pcall(function()
				return AssetService:CreateMeshPartAsync(Content.fromUri(`rbxassetid://{assetId}`), {
					CollisionFidelity = fidelity,
					RenderFidelity = Enum.RenderFidelity.Precise,
				})
			end)
			if ok then
				base = result
				break
			end
			lastErr = result
			task.wait(attempt)
		end
		assert(base, `could not load mesh {assetId}: {lastErr}`)
		meshPartCache[cacheKey] = base
	end
	return base:Clone()
end

local function fetch(baseUrl: string, name: string): { name: string, parts: { PartData } }
	return HttpService:JSONDecode(HttpService:GetAsync(`{baseUrl}/{name}.json`))
end

-- Only looked at: what's bumped into is plain blocks that come with it (Tools.MotelSolids).
local CLEAR = { CityMotel = true }

-- How a part collides, or nil if it doesn't.
local function fidelityOf(asset: string, partName: string, category: string): Enum.CollisionFidelity?
	if CLEAR[asset] then
		return nil
	end
	if FIRM[asset] then
		return if partName == "Grass" then nil else Enum.CollisionFidelity.PreciseConvexDecomposition
	elseif category ~= "Buildings" then
		return COLLISION[category][partName]
	end
	if WILD[asset] then
		return if partName == "Trunk" then Enum.CollisionFidelity.PreciseConvexDecomposition else nil
	end
	-- (palm fronds are like any tree's leaves)
	local frond = string.sub(asset, 1, 4) == "Palm" and string.sub(partName, 1, 6) == "Leaves"
	return if SOFT[partName] or frond then nil else Enum.CollisionFidelity.PreciseConvexDecomposition
end

-- Places, colors and sets collision on one template part from its JSON entry.
local function styleTemplatePart(mp: MeshPart, part: PartData, fidelity: Enum.CollisionFidelity?)
	mp.Name = part.name
	mp.Anchored = true
	mp.CFrame = CFrame.new(part.center[1], part.center[2], part.center[3])
	mp.Color = Color3.fromRGB(part.color[1], part.color[2], part.color[3])
	mp.Material = if part.kind == "neon" then Enum.Material.Neon else Enum.Material.SmoothPlastic
	mp.Reflectance = if part.kind == "glass" then 0.15 else 0
	-- glass is single panes: draw both sides so it reads from inside the car and never vanishes
	mp.DoubleSided = part.kind == "glass"
	mp.CastShadow = part.kind == "solid"
	mp.CanCollide = fidelity ~= nil
	mp.CanTouch = fidelity ~= nil
	mp.CanQuery = fidelity ~= nil
	if part.pivot then
		mp:SetAttribute("Pivot", Vector3.new(part.pivot[1], part.pivot[2], part.pivot[3]))
	end
	if fidelity then
		mp.CollisionFidelity = fidelity
	end
end

local function saveTemplate(model: Model, category: string)
	-- the 3D importer leaves rotated pivots on its parts; the template's pivot must be the
	-- unrotated origin or PivotTo turns the model around
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			p.PivotOffset = CFrame.new()
		end
	end
	local body = model:FindFirstChild("Body") :: BasePart?
	model.PrimaryPart = body
	if body then
		body.PivotOffset = body.CFrame:Inverse()
	end
	model.WorldPivot = CFrame.new()
	local folder = subfolder(category)
	local old = folder:FindFirstChild(model.Name)
	if old then
		old:Destroy()
	end
	model.Parent = folder
end

local function categoryOf(name: string): string?
	if table.find(MeshImporter.Vehicles, name) then
		return "Vehicles"
	elseif table.find(MeshImporter.Buildings, name) then
		return "Buildings"
	elseif table.find(MeshImporter.Nature, name) then
		return "Nature"
	elseif table.find(MeshImporter.Environment, name) then
		return "Environment"
	end
	return nil
end

-- Uploads (or reuses) every part of one asset and replaces its template.
function MeshImporter.importOne(baseUrl: string, name: string, category: string): Model
	return MeshImporter.importData(fetch(baseUrl, name), category)
end

-- importOne from JSON data already in hand (decoded): for when the uploader can't reach the
-- local server itself (Studio's assistant has no localhost HTTP; the command bar can fetch the
-- file into a StringValue for it).
function MeshImporter.importData(data: { name: string, parts: { PartData } }, category: string): Model
	local name = data.name
	local model = Instance.new("Model")
	model.Name = name
	for _, part in data.parts do
		local assetId = upload(part, name)
		local fidelity = fidelityOf(name, part.name, category)
		local mp = meshPart(assetId, fidelity or Enum.CollisionFidelity.Box)
		styleTemplatePart(mp, part, fidelity)
		mp:SetAttribute("MeshAssetId", assetId)
		mp.Parent = model
	end
	saveTemplate(model, category)
	return model
end

-- Turns one model made by File > Import 3D from <name>.fbx into the template for <name>.
-- Returns warnings for parts that didn't match the JSON or arrived rotated.
function MeshImporter.adoptOne(baseUrl: string, imported: Instance, name: string): { string }
	return MeshImporter.adoptData(fetch(baseUrl, name), imported)
end

-- adoptOne from JSON data already in hand (decoded), like importData.
function MeshImporter.adoptData(data: { name: string, parts: { PartData } }, imported: Instance, bundled: string?): { string }
	local name = data.name
	local category = if bundled then bundled else assert(categoryOf(name), `{name} is not a known asset`)
	local byName: { [string]: PartData } = {}
	for _, part in data.parts do
		byName[part.name] = part
	end
	local warnings = {}
	local model = Instance.new("Model")
	model.Name = name
	for _, mp in imported:GetDescendants() do
		if not mp:IsA("MeshPart") then
			continue
		end
		local partName = string.gsub(string.gsub(mp.Name, "^" .. name .. "_", ""), "%.%d+$", "")
		local part = byName[partName]
		if not part then
			table.insert(warnings, `{name}: no JSON part for {mp.Name}`)
			continue
		end
		byName[partName] = nil
		-- the mesh's own extents, from the JSON (positions are centered on the bounding box)
		local expected
		if part.size then -- a bundle's JSON carries the size instead
			expected = Vector3.new(part.size[1], part.size[2], part.size[3])
		else
			local hi = Vector3.zero
			for i = 1, #part.positions, 3 do
				hi = hi:Max(Vector3.new(part.positions[i], part.positions[i + 1], part.positions[i + 2]))
			end
			expected = hi * 2
		end
		local native = mp.MeshSize
		local ratio = native / Vector3.new(math.max(expected.X, 1e-3), math.max(expected.Y, 1e-3), math.max(expected.Z, 1e-3))
		local spread = math.max(ratio.X, ratio.Y, ratio.Z) / math.max(math.min(ratio.X, ratio.Y, ratio.Z), 1e-6)
		if spread > 1.05 and math.min(expected.X, expected.Y, expected.Z) > 0.2 then
			table.insert(warnings, `{name}.{partName}: imported {native} vs expected {expected} (rotated?)`)
		end
		for _, child in mp:GetChildren() do
			if child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		mp.Size = expected:Max(Vector3.one * 0.05)
		-- File > Import 3D leaves meshes on Automatic, which coarsens them with distance
		mp.RenderFidelity = Enum.RenderFidelity.Precise
		styleTemplatePart(mp, part, fidelityOf(name, part.name, category))
		mp.Parent = model
	end
	for partName in byName do
		table.insert(warnings, `{name}: {partName} missing from the import`)
	end
	saveTemplate(model, category)
	imported:Destroy()
	return warnings
end

-- Adopts a bundle: `list` is its JSON (decoded) and `imported` the one model Studio made of its FBX,
-- whose parts are called <asset>_<part>. Returns warnings like adoptData.
function MeshImporter.adoptBundle(list: { { name: string, parts: { PartData } } }, imported: Instance): { string }
	local meshes = {}
	for _, mp in imported:GetDescendants() do
		if mp:IsA("MeshPart") then
			meshes[mp.Name] = mp
		end
	end
	local warnings = {}
	for _, data in list do
		local holder = Instance.new("Folder")
		for _, part in data.parts do
			local mp = meshes[`{data.name}_{part.name}`]
			if mp then
				mp.Parent = holder
			end
		end
		for _, w in MeshImporter.adoptData(data, holder, "Buildings") do
			table.insert(warnings, w)
		end
		task.wait()
	end
	imported:Destroy()
	-- a mesh that's only just loaded drops the collision shape it's given, so they're all set again
	task.wait(1)
	MeshImporter.solidify()
	task.wait(2)
	MeshImporter.solidify()
	return warnings
end

-- The same for a set of plants, vehicles or gear. `category`: where they go, if their names don't say.
function MeshImporter.adoptNamed(list: { { name: string, parts: { PartData } } }, imported: Instance, category: string?): { string }
	local meshes = {}
	for _, mp in imported:GetDescendants() do
		if mp:IsA("MeshPart") then
			meshes[(string.gsub(mp.Name, "%.%d+$", ""))] = mp
		end
	end
	local warnings = {}
	for _, data in list do
		local holder = Instance.new("Folder")
		for _, part in data.parts do
			local mp = meshes[`{data.name}_{part.name}`]
			if mp then
				mp.Parent = holder
			end
		end
		for _, w in MeshImporter.adoptData(data, holder, category) do
			table.insert(warnings, w)
		end
	end
	imported:Destroy()
	return warnings
end

-- v0.10 Adopts the supercars' bundle (art/blender/supercar.py): `list` is its manifest (Tools.MeshData
-- .Supercars, decoded) and `imported` the one model File > Import 3D made of Supercars.fbx, whose
-- parts are called <Car>_<Part>. Each becomes its Assets.Vehicles template. Returns warnings.
function MeshImporter.adoptVehicles(list: { { name: string, parts: { PartData } } }, imported: Instance): { string }
	return MeshImporter.adoptNamed(list, imported)
end

-- v0.13 Street racing's (art/blender/street.py): the motorcycle goes with the vehicles, and the ramp,
-- the race sign and the speed trap with the scenery, for Vehicles/StreetProps.
function MeshImporter.adoptStreet(list: { { name: string, parts: { PartData } } }, imported: Instance): { string }
	local warnings = {}
	local meshes = {}
	for _, mp in imported:GetDescendants() do
		if mp:IsA("MeshPart") then
			table.insert(meshes, mp)
		end
	end
	for _, data in list do
		local holder = Instance.new("Folder")
		for _, mp in meshes do
			if string.find(mp.Name, `^{data.name}_`) then
				mp.Parent = holder
			end
		end
		for _, w in MeshImporter.adoptNamed({ data }, holder, if data.name == "Motorcycle" then "Vehicles" else "Environment") do
			table.insert(warnings, w)
		end
	end
	imported:Destroy()
	return warnings
end

-- v0.12 The weapons (art/blender/gear.py), the same way: Gear.json and what Import 3D made of
-- Gear.fbx. Each becomes its Assets.Gear template, which GearTools dresses the tool in.
function MeshImporter.adoptGear(list: { { name: string, parts: { PartData } } }, imported: Instance): { string }
	return MeshImporter.adoptNamed(list, imported, "Gear")
end

-- Sets every saved template's collision again by the rules above (after changing them).
function MeshImporter.solidify(): number
	local count = 0
	for _, category in { "Buildings", "Environment" } do
		for _, model in subfolder(category):GetChildren() do
			for _, mp in model:GetChildren() do
				if mp:IsA("MeshPart") then
					local fidelity = fidelityOf(model.Name, mp.Name, category)
					mp.CanCollide, mp.CanTouch, mp.CanQuery = fidelity ~= nil, fidelity ~= nil, fidelity ~= nil
					if fidelity and mp.CollisionFidelity ~= fidelity then
						mp.CollisionFidelity = fidelity
						count += 1
					end
				end
			end
			task.wait()
		end
	end
	return count
end

-- Gives the meshes standing in the map their exact shapes, where they were placed before their
-- template had settled into it: Roblox's rough "Default" shape fills in the gaps between a model's
-- separate pieces, and cars hit things nobody can see. Returns how many it set.
function MeshImporter.solidifyMap(map: Instance): number
	local count = 0
	for _, mp in map:GetDescendants() do
		if mp:IsA("MeshPart") and mp.CanCollide and mp.CollisionFidelity == Enum.CollisionFidelity.Default then
			mp.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
			count += 1
			if count % 100 == 0 then
				task.wait()
			end
		end
	end
	return count
end

return MeshImporter
