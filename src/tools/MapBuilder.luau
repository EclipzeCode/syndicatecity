--!strict
-- Edit-mode graybox builder for the v0.1 region. Run from Studio's command bar:
--   require(game.ServerStorage.Tools.MapBuilder).build()
-- Deletes and rebuilds Workspace.Map and the terrain, and applies the lighting baseline. Save the
-- place afterwards. The layout is deterministic (fixed seed), so rebuilding gives the same map.
--
-- Three districts, laid out so the drive between them is part of the job:
--   Downtown (center): a tight street grid, the police station and most of the patrols.
--   Industrial + docks (east, across the river): wide truck roads, big lots, the quay and piers.
--   Outskirts (everywhere else): woods, hills, farmland and long country and dirt roads.
--   v0.7 the city's outer blocks (Tools.CityBlocks), Joule Junction (Tools.JouleJunction: the rich
--   town south of the highway, behind the motel) and the docks' clutter (Tools.DocksDetail) are
--   built last, each with its own random seed; their roads are "late" like Pinehaven's.
--   Pinehaven (out west, in the pines inside the Old Mill Road loop): the second city, a small
--   grid turned 45 degrees round a town square, with its own police station and jail, Pinehaven
--   Motors and the back-lot garage, and a gas station. It's built after the woods (its roads
--   don't count for where trees and hills go, and the trees in its way are cleared), with its
--   own random seed, so the rest of the layout is the same as before it existed.
-- The whole thing is an island: beaches taper into the sea all round, except at the docks.
-- Downtown and the industrial district are linked three ways: the highway (fast, open), Harbor
-- Road (direct, two-lane) and the northern Ridge Road (long and quiet); the south farm roads and
-- the western loop make longer, calmer alternatives.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local LightingPresets = require(ReplicatedStorage.Shared.LightingPresets)
local WaterGrid = require(script.Parent.WaterGrid)
local RoadFit = require(script.Parent.RoadFit)
local RoadJoins = require(script.Parent.RoadJoins)
local HideoutLots = require(script.Parent.HideoutLots)
local MapRooms = require(script.Parent.MapRooms)
-- v0.7 the rest of the city, the rich town behind the motel and what fills up the docks
local CityBlocks = require(script.Parent.CityBlocks)
local JouleJunction = require(script.Parent.JouleJunction)
local Drylands = require(script.Parent.Drylands)
local Moorland = require(script.Parent.Moorland)
local Curbs = require(script.Parent.Curbs)
local Lanes = require(script.Parent.Lanes)
local ParkedCars = require(script.Parent.ParkedCars)
local CarKiosks = require(script.Parent.CarKiosks)
local Airfield = require(script.Parent.Airfield)
local TimberCove = require(script.Parent.TimberCove)
local Justice = require(script.Parent.Justice)
local Slackwater = require(script.Parent.Slackwater)
local PinehavenDetail = require(script.Parent.PinehavenDetail)
local Interiors = require(script.Parent.Interiors)
local Farmstead = require(script.Parent.Farmstead)
local Optimize = require(script.Parent.Optimize)
local DocksDetail = require(script.Parent.DocksDetail)
-- v0.8 part-built towers; the mountains, riverbanks and greenery
local Towers = require(script.Parent.Towers)
local Fountains = require(script.Parent.Fountains)
local Landscape = require(script.Parent.Landscape)
local GasStations = require(script.Parent.GasStations)
local Meshes = require(script.Parent.Meshes)
local JobSites = require(script.Parent.JobSites)

local MapBuilder = {}

local GROUND_Y = 0 -- top of the grass
local ROAD_TOP = 0.4
local SIDEWALK_TOP = 1.2

local STREET_WIDTH = 36
local HIGHWAY_WIDTH = 56
local DIRT_WIDTH = 28
local WIDE_WIDTH = 48 -- industrial truck roads

-- the flat grass rectangle everything is built on; the island's beaches and the sea lie around
-- it (see buildCoast), and the docks' quay is its east edge
local WORLD_X0 = -3800
local WORLD_Z0, WORLD_Z1 = -2500, 2200
local COAST_X = 3480
-- the river between downtown and the industrial district; roads cross it on bridges
local RIVER_X0, RIVER_X1 = 1100, 1260
-- water surfaces sit this far below the ground, like the old harbor
local WATER_TOP = -8
-- the sea's own color: deeper (it draws a lot brighter than this) than Palette.Water, which the map UI keeps
local WATER_SURFACE = Color3.fromRGB(24, 112, 150)
-- the terrain ground. Not Grass: Grass grows blades (Terrain.Decoration, which scripts can't turn
-- off) that poke up through roads and lots, and the style is flat
local GROUND_MATERIAL = Enum.Material.LeafyGrass
-- smooth terrain draws its surface this far above where a fill ends (a full 4-stud voxel under
-- an empty one shows its surface 2 studs into the empty one), so fills stop this much short
local TERRAIN_LIFT = 2
-- how deep the ground terrain under the grass rectangle goes (a multiple of 32, so the coarse
-- terrain the client draws far away lines up with it)
local TERRAIN_DEPTH = 32
-- Parts can't be longer than 2048 studs, so long pieces are split
local MAX_PART_LENGTH = 1800

local rng = Random.new(1017)
-- which windows light up at night: its own random numbers, so lighting them never moves the layout
local nightRng = Random.new(4417)

type Props = { [string]: any }

local function part(parent: Instance, props: Props): Part
	local p = Instance.new("Part")
	-- shape first, so a later Size isn't overridden by the shape change
	if props.Shape then
		p.Shape = props.Shape
	end
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = true
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

-- Flushes a built section into the map and yields so Studio stays responsive.
local function flush(section: Instance, map: Instance)
	section.Parent = map
	task.wait()
end

---------------------------------------------------------------------------------------------------
-- Road graph
---------------------------------------------------------------------------------------------------

type Node = { id: string, position: Vector3, links: { string }, district: string }
-- `late`: a road added after the original layout (Pinehaven's); trees and hills don't avoid it
-- (they're cleared off it instead), so the original random layout stays the same
type Edge = { a: string, b: string, kind: string, late: boolean? }

local nodes: { [string]: Node } = {}
local edges: { Edge } = {}

-- `district` is stored on the RoadGraph node; police patrol beats stay in their district
local function node(id: string, x: number, z: number, district: string)
	nodes[id] = { id = id, position = Vector3.new(x, ROAD_TOP, z), links = {}, district = district }
end

-- Roads that were there when the trees and hills were laid out but have since been rerouted: the
-- woods still keep off them, so the original random layout stays the same.
local pastRoads: { { a: Vector3, b: Vector3, width: number } } = {}

local function link(a: string, b: string, kind: string, late: boolean?)
	assert(nodes[a] and nodes[b], `missing road node {a} or {b}`)
	table.insert(nodes[a].links, b)
	table.insert(nodes[b].links, a)
	table.insert(edges, { a = a, b = b, kind = kind, late = late })
end

-- Pinehaven: a grid in its own frame (PH_X across, PH_Z down), centered on PINEHAVEN_CENTER and
-- turned PINEHAVEN_YAW. Block (1, 1) and (1, 2) are one (the police station and the jail).
-- (v0.9 Square to the map and roomier: its lots were smaller than the buildings, which had to be
-- shrunk to fit. It fills the country between Old Mill Road and the highway.)
local PINEHAVEN_CENTER = Vector3.new(-2740, 0, -40)
local PINEHAVEN_YAW = 0
local PH_X = { -360, -180, 0, 180, 360 }
local PH_Z = { -285, -95, 95, 285 }
local PINEHAVEN_FRAME = CFrame.new(PINEHAVEN_CENTER) * CFrame.Angles(0, PINEHAVEN_YAW, 0)

local function phNode(xi: number, zi: number): string
	return `P{xi}_{zi}`
end

-- A point in Pinehaven's frame, in the world.
local function phWorld(x: number, z: number): Vector3
	return PINEHAVEN_FRAME:PointToWorldSpace(Vector3.new(x, 0, z))
end

-- Takes the road between two nodes back out.
local function unlink(a: string, b: string): string
	for i, edge in edges do
		if (edge.a == a and edge.b == b) or (edge.a == b and edge.b == a) then
			table.remove(edges, i)
			table.remove(nodes[a].links, table.find(nodes[a].links, b) :: number)
			table.remove(nodes[b].links, table.find(nodes[b].links, a) :: number)
			if not edge.late then
				local width = ({ highway = HIGHWAY_WIDTH, dirt = DIRT_WIDTH, wide = WIDE_WIDTH } :: any)[edge.kind] or STREET_WIDTH
				table.insert(pastRoads, { a = nodes[a].position, b = nodes[b].position, width = width })
			end
			return edge.kind
		end
	end
	error(`no road {a} - {b}`)
end

-- Puts a new node on the road between two others, at its point nearest (x, z), so a side road
-- can join there.
local function split(a: string, b: string, id: string, x: number, z: number, district: string)
	local pa, pb = nodes[a].position, nodes[b].position
	local ab = pb - pa
	local at = pa + ab * math.clamp((Vector3.new(x, pa.Y, z) - pa):Dot(ab) / ab:Dot(ab), 0, 1)
	local kind = unlink(a, b)
	node(id, at.X, at.Z, district)
	link(a, id, kind, true)
	link(id, b, kind, true)
end

local function definePinehaven()
	for xi, x in PH_X do
		for zi, z in PH_Z do
			local p = phWorld(x, z)
			node(phNode(xi, zi), p.X, p.Z, "Pinehaven")
		end
	end
	for zi = 1, #PH_Z do
		for xi = 1, #PH_X - 1 do
			-- no street between the police station and the jail behind it
			if not (xi == 1 and zi == 2) then
				link(phNode(xi, zi), phNode(xi + 1, zi), "street", true)
			end
		end
	end
	for xi = 1, #PH_X do
		for zi = 1, #PH_Z - 1 do
			link(phNode(xi, zi), phNode(xi, zi + 1), "street", true)
		end
	end
	-- out of town: north and east onto Old Mill Road, west to the coast road, and south onto the
	-- highway, each leaving well clear of the streets beside it
	node("PE", -2262, -165, "Pinehaven")
	link(phNode(2, 1), "W4", "street", true)
	link(phNode(5, 2), "PE", "street", true)
	link("PE", "W3", "street", true)
	link(phNode(1, 2), "W5", "street", true)
	link(phNode(1, 4), "HWP", "street", true)
end

-- Downtown street grid
local GRID_X = { -480, -320, -160, 0, 160, 320, 480 }
local GRID_Z = { -480, -320, -160, 0, 160 }
-- Industrial truck-road grid; the last column is the dock road along the quay
local IND_X = { 2000, 2450, 2900, 3300 }
local IND_Z = { -1150, -700, -250, 250 }

local function gridId(xi: number, zi: number): string
	return `G{xi}_{zi}`
end

local function indId(xi: number, zi: number): string
	return `I{xi}_{zi}`
end

local function chain(kind: string, ids: { string })
	for i = 1, #ids - 1 do
		link(ids[i], ids[i + 1], kind)
	end
end

local function defineRoads()
	table.clear(nodes)
	table.clear(edges)
	table.clear(pastRoads)

	-- Downtown: a full grid, so there's always another street to turn down
	for xi, x in GRID_X do
		for zi, z in GRID_Z do
			node(gridId(xi, zi), x, z, "Downtown")
		end
	end
	for zi = 1, #GRID_Z do
		for xi = 1, #GRID_X - 1 do
			link(gridId(xi, zi), gridId(xi + 1, zi), "street")
		end
	end
	for xi = 1, #GRID_X do
		for zi = 1, #GRID_Z - 1 do
			link(gridId(xi, zi), gridId(xi, zi + 1), "street")
		end
	end

	-- Industrial: wide roads and few intersections. Two missing links merge cells into the big
	-- Warehouse 9 lot (column 2, rows 1-2) and the Rail Yard (columns 1-2, row 3).
	for xi, x in IND_X do
		for zi, z in IND_Z do
			node(indId(xi, zi), x, z, "Industrial")
		end
	end
	for zi = 1, #IND_Z do
		for xi = 1, #IND_X - 1 do
			if not (xi == 2 and zi == 2) then
				link(indId(xi, zi), indId(xi + 1, zi), "wide")
			end
		end
	end
	for xi = 1, #IND_X do
		for zi = 1, #IND_Z - 1 do
			if not (xi == 2 and zi == 3) then
				link(indId(xi, zi), indId(xi, zi + 1), "wide")
			end
		end
	end

	-- the highway: west outskirts, past downtown's south edge, over the river into the industrial district
	-- (HWP is where Pinehaven's road joins: a point on the straight between HW1 and HW2, so the
	-- highway runs exactly where it always did)
	local highway = {
		{ "HW1", -3300, 300 },
		{ "HWP", -2998, 300 + 170 * (302 / 800) },
		{ "HW2", -2500, 470 },
		{ "HW3", -1700, 520 },
		{ "HW4", -1000, 460 },
		{ "H2", -480, 420 },
		{ "H3", -160, 420 },
		{ "H4", 160, 420 },
		{ "H5", 480, 420 },
		{ "HE1", 1000, 440 },
		{ "HE2", 1600, 380 },
	}
	local highwayIds = {}
	for _, h in highway do
		node(h[1], h[2], h[3], "Highway")
		table.insert(highwayIds, h[1])
	end
	chain("highway", highwayIds)
	link("HE2", indId(1, 4), "highway")
	-- on-ramps from the downtown grid
	link(gridId(1, 5), "H2", "street")
	link(gridId(3, 5), "H3", "street")
	link(gridId(5, 5), "H4", "street")
	link(gridId(7, 5), "H5", "street")

	-- Harbor Road: the direct two-lane route east
	node("HR1", 850, -160, "Outskirts")
	node("HR2", 1500, -300, "Outskirts")
	chain("street", { gridId(7, 3), "HR1", "HR2", indId(1, 3) })

	-- Ridge Road: north out of downtown, over the river, into the back of the industrial district
	node("N1", 0, -950, "Outskirts")
	node("N2", 500, -1450, "Outskirts")
	node("N3", 1350, -1650, "Outskirts")
	chain("street", { gridId(4, 1), "N1", "N2", "N3", indId(1, 1) })

	-- Old Mill Road: west through the woods to the cabins, looping back to the highway
	node("W1", -1050, -220, "Outskirts")
	node("W2", -1650, -420, "Outskirts")
	node("W3", -2300, -360, "Outskirts")
	node("W4", -2900, -560, "Outskirts")
	node("W5", -3400, -150, "Outskirts")
	chain("street", { gridId(1, 3), "W1", "W2", "W3", "W4", "W5", "HW1" })

	-- dirt roads: the loop across the north, past the sawmill, joining Ridge Road
	node("WD", -1000, -900, "Outskirts")
	node("D1", -1800, -1000, "Outskirts")
	node("D2", -2200, -1500, "Outskirts")
	node("D3", -1500, -1950, "Outskirts")
	node("D4", -800, -2100, "Outskirts")
	node("D5", -300, -1600, "Outskirts")
	chain("dirt", { gridId(1, 1), "WD", "D1" })
	chain("dirt", { "W2", "D1", "D2", "D3", "D4", "D5", "N1" })

	-- farm roads across the south, from the west highway round to the airstrip and the industrial district
	node("S1", -1600, 1250, "Outskirts")
	node("S2", -800, 1700, "Outskirts")
	node("S3", 200, 1750, "Outskirts")
	node("S4", 1000, 1500, "Outskirts")
	node("S5", 160, 1000, "Outskirts")
	node("S6", 1700, 1300, "Outskirts")
	chain("street", { "HW3", "S1", "S2", "S3", "S4", "HE1" })
	chain("dirt", { "H4", "S5", "S3" })
	chain("street", { "S4", "S6", "HE2" })
	-- the road into the Old Airstrip: off the farm road's corner, straight east to its lot (a dead
	-- end, which traffic keeps out of; "late", so the original random layout stays the same)
	node("AP", 2066, 1300, "Outskirts")
	link("S6", "AP", "street", true)

	definePinehaven()
	-- v0.7
	local plan = { node = node, link = link, unlink = unlink, split = split, nodes = nodes }
	CityBlocks.roads(plan)
	JouleJunction.roads(plan)
	Airfield.roads(plan)
	TimberCove.roads(plan)
	Justice.roads(plan)
	Slackwater.roads(plan)
end

-- Where roads of different kinds meet, their ends overlap (each piece runs a little past its
-- node so curves join without gaps). Each kind sits at its own height so the bigger road always
-- draws on top instead of the two surfaces fighting: dirt under streets under the highway.
local KIND_LIFT: { [string]: number } = { dirt = -0.15, street = 0, wide = 0, highway = 0.08 }

local function edgeWidth(kind: string): number
	return if kind == "highway"
		then HIGHWAY_WIDTH
		elseif kind == "dirt" then DIRT_WIDTH
		elseif kind == "wide" then WIDE_WIDTH
		else STREET_WIDTH
end

local function distanceToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
	return (ap - ab * t).Magnitude
end

local function nearRoad(p: Vector3, margin: number): boolean
	for _, edge in edges do
		if edge.late then
			continue
		end
		local a, b = nodes[edge.a].position, nodes[edge.b].position
		if distanceToSegment(p, a, b) < edgeWidth(edge.kind) / 2 + margin then
			return true
		end
	end
	for _, road in pastRoads do
		if distanceToSegment(p, road.a, road.b) < road.width / 2 + margin then
			return true
		end
	end
	return false
end

-- Railings, a deck and two piers where a road crosses the river.
local function bridge(parent: Instance, a: Vector3, b: Vector3, width: number)
	if math.min(a.X, b.X) > RIVER_X1 or math.max(a.X, b.X) < RIVER_X0 then
		return
	end
	-- the stretch of the edge over the water, with enough extra to reach past the ragged banks
	local function at(x: number): Vector3
		local t = math.clamp((x - a.X) / (b.X - a.X), 0, 1)
		return a:Lerp(b, t)
	end
	local p0, p1 = at(RIVER_X0 - 30), at(RIVER_X1 + 30)
	local length = (p1 - p0).Magnitude
	local mid = (p0 + p1) / 2
	local cf = CFrame.lookAt(Vector3.new(mid.X, ROAD_TOP, mid.Z), Vector3.new(p1.X, ROAD_TOP, p1.Z))
	-- the deck's top sits a hair under the road (whose tiles cover it), and the rails stand right
	-- on it at its edges, so there's no gap anywhere to see the river through
	local deckTop = -0.1
	local deckWidth = width + 4
	part(parent, {
		Name = "BridgeDeck",
		Size = Vector3.new(deckWidth, 0.8, length),
		CFrame = cf * CFrame.new(0, deckTop - 0.4, 0),
		Color = Palette.Curb,
	})
	-- the solid deck is thin so boats (and whoever's standing in one) fit under; the beams down
	-- its sides that make it look thicker don't collide
	local railHeight = 3.6
	for _, side in { -1, 1 } do
		part(parent, {
			Name = "BridgeBeam",
			Size = Vector3.new(2, 1.7, length),
			CFrame = cf * CFrame.new(side * (deckWidth / 2 - 1), deckTop - 1.6, 0),
			Color = Palette.Curb,
			CanCollide = false,
		})
		part(parent, {
			Name = "BridgeRail",
			Size = Vector3.new(1.2, railHeight, length),
			CFrame = cf * CFrame.new(side * (deckWidth / 2 - 0.6), deckTop + railHeight / 2, 0),
			Color = Palette.Sidewalk,
		})
	end
	for _, z in { -length / 4, length / 4 } do
		part(parent, {
			Name = "BridgePier",
			Size = Vector3.new(width * 0.6, 22, 6),
			CFrame = cf * CFrame.new(0, -14, z),
			Color = Palette.Curb,
		})
	end
end

-- Low-poly road, sand and water pieces imported by Tools.MeshImporter
-- (ServerStorage.Assets.Environment, built by art/blender/environment.py). Until they're imported,
-- roads are drawn with flat Parts and painted strips, and the beaches stay bare.
local function envTemplate(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local env = assets and assets:FindFirstChild("Environment")
	return if env then env:FindFirstChild(name) :: Model? else nil
end

-- road and foam tiles repeat every TILE studs; a road tile's top is TILE_TOP above its origin
local TILE = 48
local TILE_TOP = 1
-- tiles sit this hair above the (invisible) road Parts cars drive on, so they never z-fight the
-- plain asphalt left showing round the junctions
local TILE_LIFT = 0.02
-- the patch filling a junction (RoadJoins) sits this far under the road surface, and so under
-- the tiles, so the two don't flicker into each other at a distance
local JOINT_DROP = 0.08
local PAINT_LIFT = 0.06
-- how far each road tile part is lifted (wheel-path wear stays under the paint)
local PAINT_LIFTS: { [string]: number } = {
	LineWhite = PAINT_LIFT,
	LineYellow = PAINT_LIFT,
	Ruts = PAINT_LIFT,
	Manhole = PAINT_LIFT,
	Markers = PAINT_LIFT,
	Rumble = PAINT_LIFT,
	Grate = PAINT_LIFT,
	Gutter = 0.04,
}
-- RoadCurve's centerline radius, round its origin
local CURVE_RADIUS = 36

-- A clone of an environment template at `cf`, stretched by `sx` and `sz` along its own X and Z.
-- Template parts are unrotated and placed relative to an origin pivot, so stretching is just
-- scaling each part's size and offset. Dressing: only the dunes collide.
local function placeTile(parent: Instance, template: Model, cf: CFrame, sx: number, sz: number): Model
	local model = template:Clone()
	local stretch = Vector3.new(sx, 1, sz)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local c = p.Position
			p.Size *= stretch
			p.CFrame = cf * CFrame.new(c * stretch) * p.CFrame.Rotation
			p.CanTouch = false
			p.CastShadow = false
			-- painted lines, ruts and the road details poke only a few hundredths above the
			-- asphalt in the mesh, which flickers into it at a distance; lift them clear
			local lift = PAINT_LIFTS[p.Name]
			if lift then
				p.CFrame += Vector3.new(0, lift, 0)
			end
		end
	end
	model.WorldPivot = cf
	-- road tiles are always loaded, however far away, so roads never pop in or vanish at a
	-- distance (they're a few thousand cheap parts; the rest of the map streams)
	if parent.Name == "Roads" then
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end
	model.Parent = parent
	return model
end

local TILE_FOR_KIND: { [string]: string } = { street = "RoadStreet", wide = "RoadStreet", highway = "RoadHighway", dirt = "RoadDirt" }
-- the tiles' own widths; wide truck roads are streets stretched sideways
local TILE_WIDTH: { [string]: number } = { street = 36, wide = 36, highway = 56, dirt = 28 }

-- How a node's joint is drawn with tiles: a crossroads tile where four streets meet square on, a
-- curve tile where a street turns a right angle, a flat patch fitted round the tile ends
-- everywhere else ("patch", see RoadJoins), or nothing at a dead end ("end") or where a road runs
-- straight on ("straight").
-- `trim` is how far from the node the edges' straight tiles stop; a patch joint has its own for
-- each edge (`trims`), just far enough back that no tile runs into another road.
-- A patch joint is rounded, curbed and painted by RoadJoins where it can be (`plan`).
type Joint = { style: string, trim: number, dirs: { Vector3 }, trims: { [Edge]: number }?, mouths: { RoadJoins.Mouth }?, plan: RoadJoins.Plan? }

-- How far back from a node a road of width `w` must stop so its square end stays clear of a road
-- of width `wOther` leaving the node `angle` radians away: where their inner edges cross.
local function clearance(w: number, wOther: number, angle: number): number
	local sin = math.sin(angle)
	if sin < 0.05 then
		-- (nearly) straight on or doubling back: no corner to clear
		return 0
	end
	return (wOther / 2 + (w / 2) * math.cos(angle)) / sin
end

local function jointOf(n: Node): Joint
	local width, dirs, allStreet = 0, {}, true
	local touching: { Edge } = {}
	for _, edge in edges do
		if edge.a == n.id or edge.b == n.id then
			local other = nodes[if edge.a == n.id then edge.b else edge.a].position
			local d = other - n.position
			table.insert(dirs, Vector3.new(d.X, 0, d.Z).Unit)
			table.insert(touching, edge)
			width = math.max(width, edgeWidth(edge.kind))
			allStreet = allStreet and edge.kind == "street"
		end
	end
	if allStreet and #dirs == 4 and envTemplate("RoadIntersection") then
		local square = true
		for _, d in dirs do
			square = square and math.max(math.abs(d.X), math.abs(d.Z)) > 0.999
		end
		if square then
			return { style = "cross", trim = STREET_WIDTH / 2, dirs = dirs }
		end
	elseif allStreet and #dirs == 2 and math.abs(dirs[1]:Dot(dirs[2])) < 1e-3 and envTemplate("RoadCurve") then
		return { style = "curve", trim = CURVE_RADIUS, dirs = dirs }
	end
	if #dirs < 2 then
		return { style = "end", trim = 0, dirs = dirs }
	end
	-- a road of one kind running straight on through the node (where a side road used to join):
	-- the tiles meet at the node with nothing between them, so the lines run on unbroken
	if #dirs == 2 and dirs[1]:Dot(dirs[2]) < -0.9999 and touching[1].kind == touching[2].kind then
		return { style = "straight", trim = 0, dirs = dirs }
	end
	local trims: { [Edge]: number } = {}
	for i, edge in touching do
		local w = edgeWidth(edge.kind)
		local trim = 0
		for j, other in touching do
			if j ~= i then
				local angle = math.acos(math.clamp(dirs[i]:Dot(dirs[j]), -1, 1))
				trim = math.max(trim, clearance(w, edgeWidth(other.kind), angle))
			end
		end
		-- a sliver of patch at least, and never more than a few widths on a very sharp fork
		trims[edge] = math.clamp(trim, 2, w * 3)
	end
	local mouths = {}
	for i, edge in touching do
		table.insert(mouths, { key = edge, dir = dirs[i], width = edgeWidth(edge.kind), kind = edge.kind, trim = trims[edge] })
	end
	local plan = RoadJoins.plan(n.position, mouths)
	return { style = "patch", trim = width / 2, dirs = dirs, trims = if plan then plan.trims else trims, mouths = mouths, plan = plan }
end

local function trimAt(joint: Joint, edge: Edge): number
	return if joint.trims and joint.trims[edge] then joint.trims[edge] else joint.trim
end

-- Lays one edge's straight tiles between its two joints, stretched a little so a whole number of
-- them fits.
local function tileEdge(parent: Instance, edge: Edge, joints: { [string]: Joint }, template: Model)
	local a, b = nodes[edge.a].position, nodes[edge.b].position
	local width = edgeWidth(edge.kind)
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local total = flat.Magnitude
	local dir = flat / total
	local trimA, trimB = trimAt(joints[edge.a], edge), trimAt(joints[edge.b], edge)
	-- two sharp forks on one short edge: share it out rather than overlap
	if trimA + trimB > total then
		local scale = total / (trimA + trimB)
		trimA, trimB = trimA * scale, trimB * scale
	end
	local length = total - trimA - trimB
	local top = ROAD_TOP + KIND_LIFT[edge.kind]
	local y = top - TILE_TOP + TILE_LIFT
	if length > 4 then
		local count = math.max(1, math.round(length / TILE))
		local step = length / count
		for i = 0, count - 1 do
			local mid = a + dir * (trimA + step * (i + 0.5))
			local at = Vector3.new(mid.X, y, mid.Z)
			placeTile(parent, template, CFrame.lookAt(at, at + dir), width / TILE_WIDTH[edge.kind], step / TILE)
		end
	end
end

-- The crossroads or curve tile drawn over a node in place of its round Junction part.
local function tileJoint(parent: Instance, n: Node, joint: Joint)
	local y = ROAD_TOP + KIND_LIFT.street - TILE_TOP + TILE_LIFT
	if joint.style == "cross" then
		placeTile(parent, envTemplate("RoadIntersection") :: Model, CFrame.new(n.position.X, y, n.position.Z), 1, 1)
	elseif joint.style == "curve" then
		-- the curve's ends face its local -Z and +X from its corner at (-R, 0, R); turn it so
		-- they face the two roads
		local u, v = joint.dirs[1], joint.dirs[2]
		if Vector3.yAxis:Cross(v):Dot(u) < 0 then
			u, v = v, u
		end
		local center = n.position + (u + v) * CURVE_RADIUS
		placeTile(parent, envTemplate("RoadCurve") :: Model, CFrame.fromMatrix(Vector3.new(center.X, y, center.Z), v, Vector3.yAxis), 1, 1)
	end
end

local function buildRoads(map: Instance)
	local roads = Instance.new("Folder")
	roads.Name = "Roads"
	-- with the road tiles imported, the road Parts below stay for driving (and their Surface
	-- attribute) but turn invisible, and the tiles draw the road and its markings instead
	local tiled = envTemplate("RoadStreet") ~= nil and envTemplate("RoadHighway") ~= nil and envTemplate("RoadDirt") ~= nil
	local joints: { [string]: Joint } = {}
	if tiled then
		for id, n in nodes do
			joints[id] = jointOf(n)
		end
		-- a rounded joint pushes its tiles further back: where an edge is too short for both ends,
		-- the joint pushing furthest rounds its corners tighter, and at last goes back to a plain
		-- patch
		local caps: { [Joint]: number } = {}
		local changed = true
		while changed do
			changed = false
			for _, edge in edges do
				local ja, jb = joints[edge.a], joints[edge.b]
				local total = (nodes[edge.b].position - nodes[edge.a].position).Magnitude
				if trimAt(ja, edge) + trimAt(jb, edge) > total - 4 and (ja.plan or jb.plan) then
					local j = if ja.plan and (not jb.plan or trimAt(ja, edge) >= trimAt(jb, edge)) then ja else jb
					caps[j] = (caps[j] or 40) / 2
					j.plan = if caps[j] >= 2 then RoadJoins.plan(nodes[if j == ja then edge.a else edge.b].position, j.mouths :: any, caps[j]) else nil
					j.trims = {}
					for _, m in j.mouths :: { RoadJoins.Mouth } do
						(j.trims :: any)[m.key] = if j.plan then j.plan.trims[m.key] else m.trim
					end
					changed = true
				end
			end
		end
	end

	for _, edge in edges do
		local a, b = nodes[edge.a].position, nodes[edge.b].position
		local width = edgeWidth(edge.kind)
		local total = (b - a).Magnitude
		local color = if edge.kind == "dirt" then Palette.Dirt else Palette.Asphalt
		-- long edges are laid in pieces (a part can't be longer than 2048 studs)
		local pieces = math.ceil(total / MAX_PART_LENGTH)
		for piece = 1, pieces do
			local pa, pb = a:Lerp(b, (piece - 1) / pieces), a:Lerp(b, piece / pieces)
			local length = (pb - pa).Magnitude
			local mid = (pa + pb) / 2
			local y = ROAD_TOP - 0.5 + KIND_LIFT[edge.kind]
			local cf = CFrame.lookAt(Vector3.new(mid.X, y, mid.Z), Vector3.new(pb.X, y, pb.Z))
			local road = part(roads, {
				Name = "Road",
				Size = Vector3.new(width, 1, length + width * 0.5),
				CFrame = cf,
				Color = color,
				CastShadow = false,
				Transparency = if tiled then 1 else 0,
			})
			road:SetAttribute("Surface", if edge.kind == "dirt" then "dirt" else "asphalt")

			-- markings stop short of the junctions at the edge's two ends
			local trimStart = if piece == 1 then width / 2 + 2 else 0
			local trimEnd = if piece == pieces then width / 2 + 2 else 0
			local lineLength = length - trimStart - trimEnd
			local lineCf = cf * CFrame.new(0, 0.55, (trimEnd - trimStart) / 2)
			-- a painted strip along the road, `x` from its center line, `z` along it
			local function stripe(name: string, stripeWidth: number, stripeLength: number, x: number, color: Color3, z: number?)
				part(roads, {
					Name = name,
					Size = Vector3.new(stripeWidth, 0.1, stripeLength),
					CFrame = lineCf * CFrame.new(x, 0, z or 0),
					Color = color,
					CanCollide = false,
					CanQuery = false,
					CastShadow = false,
				})
			end
			if lineLength > 0 and not tiled then
				if edge.kind == "dirt" then
					-- two worn wheel ruts, a shade darker than the road
					for _, side in { -1, 1 } do
						stripe("Rut", 3, lineLength, side * width * 0.2, Palette.Dirt:Lerp(Palette.Trunk, 0.3))
					end
				else
					-- a crisp light edge on both sides, like an outline
					for _, side in { -1, 1 } do
						stripe("EdgeLine", 0.9, lineLength, side * (width / 2 - 1.6), Palette.LineWhite)
					end
					if edge.kind == "highway" then
						for _, x in { -0.6, 0.6 } do
							stripe("CenterLine", 0.5, lineLength, x, Palette.LineYellow)
						end
						-- sparse lane dashes: the highway is long and every dash is a part
						for _, side in { -1, 1 } do
							for i = 0, math.floor(lineLength / 48) - 1 do
								stripe("LaneDash", 0.6, 12, side * width / 4, Palette.LineWhite, -lineLength / 2 + 24 + i * 48)
							end
						end
					else
						-- a dashed yellow center line
						local dashes = math.floor(lineLength / 22)
						for i = 0, dashes - 1 do
							stripe("CenterDash", 0.7, 10, 0, Palette.LineYellow, -lineLength / 2 + 11 + i * 22 + (lineLength - dashes * 22) / 2)
						end
					end
				end
			end
		end
		if tiled then
			tileEdge(roads, edge, joints, envTemplate(TILE_FOR_KIND[edge.kind]) :: Model)
		end
		bridge(roads, a, b, width)
	end

	-- round the joints so curves and intersections don't show gaps
	for _, n in nodes do
		local width = 0
		local kind = "street"
		for _, edge in edges do
			if edge.a == n.id or edge.b == n.id then
				if edgeWidth(edge.kind) > width then
					width = edgeWidth(edge.kind)
					kind = edge.kind
				end
			end
		end
		local junction = part(roads, {
			Name = "Junction",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, width, width),
			-- a hair above its own kind's road, so the joint covers the road ends meeting in it
			CFrame = CFrame.new(n.position.X, ROAD_TOP - 0.49 + KIND_LIFT[kind], n.position.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = if kind == "dirt" then Palette.Dirt else Palette.Asphalt,
			CastShadow = false,
		})
		junction:SetAttribute("Surface", if kind == "dirt" then "dirt" else "asphalt")
		local joint = joints[n.id]
		if joint then
			-- the driving disc stays, invisible; the tiles (and a patch) draw the joint
			junction.Transparency = 1
			if joint.style == "patch" then
				-- a little under the tiles, so the two are never coplanar and don't flicker
				local top = ROAD_TOP + KIND_LIFT[kind] - JOINT_DROP
				if joint.plan then
					joint.plan.draw(roads, top, junction.Color)
				else
					RoadJoins.patch(roads, n.position, joint.mouths :: { RoadJoins.Mouth }, joint.trims :: any, top, junction.Color)
				end
			elseif joint.style ~= "end" then
				tileJoint(roads, n, joint)
			end
		end
	end
	flush(roads, map)

	-- the graph police AI drives on and the phone GPS routes on; LinkKinds lists each link's road
	-- kind ("street", "wide", "highway", "dirt") in the same order as Links, and District names the
	-- node's district ("Downtown", "Industrial", "Highway", "Outskirts") for police patrol beats
	local kindOf: { [string]: string } = {}
	for _, edge in edges do
		kindOf[`{edge.a}|{edge.b}`] = edge.kind
		kindOf[`{edge.b}|{edge.a}`] = edge.kind
	end
	local graph = Instance.new("Folder")
	graph.Name = "RoadGraph"
	for _, n in nodes do
		local value = Instance.new("Vector3Value")
		value.Name = n.id
		value.Value = n.position
		value:SetAttribute("Links", table.concat(n.links, ","))
		local kinds = {}
		for _, other in n.links do
			table.insert(kinds, kindOf[`{n.id}|{other}`] or "street")
		end
		value:SetAttribute("LinkKinds", table.concat(kinds, ","))
		value:SetAttribute("District", n.district)
		value.Parent = graph
	end
	graph.Parent = map
end

---------------------------------------------------------------------------------------------------
-- Props
---------------------------------------------------------------------------------------------------

-- Blender props imported by Tools.MeshImporter (ServerStorage.Assets.Nature). Until they're
-- imported, trees and rocks fall back to graybox balls and cylinders, and bushes and grass tufts
-- are skipped.
local function natureTemplate(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local nature = assets and assets:FindFirstChild("Nature")
	return if nature then nature:FindFirstChild(name) :: Model? else nil
end

-- Two-tone foliage: the darker LeavesShade clumps follow whatever color Leaves was tinted.
local function shadeLeaves(model: Model)
	local leaves = model:FindFirstChild("Leaves") :: BasePart?
	local shade = model:FindFirstChild("LeavesShade") :: BasePart?
	if leaves and shade then
		shade.Color = leaves.Color:Lerp(Color3.fromRGB(20, 52, 34), 0.32)
	end
end

-- A clone of a nature template standing at `position`, turned a random way and scaled.
local function placeProp(parent: Instance, template: Model, position: Vector3, scale: number): Model
	local model = template:Clone()
	if math.abs(scale - 1) > 1e-3 then
		model:ScaleTo(scale)
	end
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0))
	model.Parent = parent
	return model
end

local function tree(parent: Instance, position: Vector3, scale: number)
	-- conifers up north and out west, leafy trees elsewhere
	local north = position.Z < -900 or position.X < -2400
	local roll = rng:NextNumber()
	local variant = if roll < (if north then 0.65 else 0.15)
		then "TreePine"
		elseif roll < (if north then 0.8 else 0.4) then "TreeTall"
		else "TreeRound"
	local template = natureTemplate(variant)
	if template then
		local model = placeProp(parent, template, position, scale)
		local leaves = model:FindFirstChild("Leaves") :: BasePart?
		if leaves and variant ~= "TreePine" then
			leaves.Color = pick(Palette.Leaves)
		elseif leaves then
			leaves.Color = leaves.Color:Lerp(pick(Palette.Leaves), 0.25)
		end
		shadeLeaves(model)
		return
	end
	local trunkHeight = 10 * scale
	part(parent, {
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(trunkHeight, 2.2 * scale, 2.2 * scale),
		CFrame = CFrame.new(position + Vector3.new(0, trunkHeight / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Palette.Trunk,
	})
	local leaves = pick(Palette.Leaves)
	local canopy = 12 * scale
	part(parent, {
		Name = "Canopy",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(canopy, canopy, canopy),
		Position = position + Vector3.new(0, trunkHeight + canopy * 0.3, 0),
		Color = leaves,
	})
	if rng:NextNumber() < 0.5 then
		local small = canopy * 0.7
		part(parent, {
			Name = "Canopy",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(small, small, small),
			Position = position + Vector3.new(canopy * 0.35, trunkHeight + canopy * 0.65, canopy * 0.1),
			Color = leaves,
		})
	end
end

local function rock(parent: Instance, position: Vector3, scale: number)
	local template = natureTemplate(pick({ "RockA", "RockB", "RockC" }))
	if template then
		placeProp(parent, template, position, scale)
		return
	end
	part(parent, {
		Name = "Rock",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(6 * scale, 6 * scale, 6 * scale),
		CFrame = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber() * 6, 0),
		Color = Palette.Rock,
		Material = Enum.Material.Slate,
	})
end

-- Bushes and grass tufts only exist as meshes; returns false when there's no template.
local function smallProp(parent: Instance, name: string, position: Vector3, scale: number): boolean
	local template = natureTemplate(name)
	if not template then
		return false
	end
	local model = placeProp(parent, template, position, scale)
	if name == "Bush" then
		local leaves = model:FindFirstChild("Leaves") :: BasePart?
		if leaves then
			leaves.Color = pick(Palette.Leaves)
		end
		shadeLeaves(model)
	end
	return true
end

local function crateStack(parent: Instance, position: Vector3, count: number)
	for i = 1, count do
		local offset = Vector3.new((i % 2) * 4.4 - 2.2, 2 + math.floor((i - 1) / 2) * 4, 0)
		Meshes.place(parent, "CrateOne", CFrame.new(position + offset - Vector3.new(0, 2, 0)) * CFrame.Angles(0, math.rad(rng:NextInteger(-8, 8)), 0), { name = "Crate" })
	end
end

local function container(parent: Instance, cf: CFrame)
	Meshes.place(parent, "Container", cf, { tints = { Body = pick(Palette.Containers) } })
end

local function streetLight(parent: Instance, position: Vector3, facing: Vector3)
	local base = position + Vector3.new(0, SIDEWALK_TOP, 0)
	part(parent, {
		Name = "Pole",
		Size = Vector3.new(0.8, 18, 0.8),
		Position = base + Vector3.new(0, 9, 0),
		Color = Palette.Roof,
	})
	local armEnd = base + Vector3.new(0, 18, 0) + facing * 5
	part(parent, {
		Name = "Arm",
		Size = Vector3.new(0.6, 0.6, 5.5),
		CFrame = CFrame.lookAt(base + Vector3.new(0, 18, 0) + facing * 2.5, armEnd),
		Color = Palette.Roof,
	})
	local lamp = part(parent, {
		Name = "Lamp",
		Size = Vector3.new(2, 0.6, 3),
		CFrame = CFrame.lookAt(armEnd - Vector3.new(0, 0.4, 0), armEnd - Vector3.new(0, 0.4, 0) + facing),
		Color = Color3.fromRGB(235, 213, 169),
		Material = Enum.Material.Neon,
		CastShadow = false,
	})
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 120
	light.Range = 48
	light.Brightness = 2.4
	light.Color = Color3.fromRGB(255, 226, 188)
	light.Enabled = false
	light.Parent = lamp
	CollectionService:AddTag(lamp, "StreetLight")
end

-- The night light under a gas station canopy (`cf`: the canopy's underside, `size` its plan):
-- an unseen panel shining down on the forecourt, and if `panels`, glowing light panels in rows
-- under the roof (the canopy meshes have their own). Tagged StreetLight, so it comes on at dusk.
local function canopyGlow(parent: Instance, cf: CFrame, size: Vector2, panels: boolean?)
	local emitter = part(parent, {
		Name = "CanopyLight",
		Size = Vector3.new(size.X - 4, 0.2, size.Y - 4),
		CFrame = cf * CFrame.new(0, -0.2, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 100
	light.Range = 24
	-- (any brighter and the pumps under it bloom as if they were lit themselves)
	light.Brightness = 0.75
	light.Color = Color3.fromRGB(255, 244, 226)
	light.Enabled = false
	light.Parent = emitter
	CollectionService:AddTag(emitter, "StreetLight")
	if not panels then
		return
	end
	local cols = math.max(1, math.floor(size.X / 14))
	for i = 1, cols do
		for _, dz in { -size.Y / 4, size.Y / 4 } do
			local panel = part(parent, {
				Name = "CanopyPanel",
				Size = Vector3.new(6, 0.15, 2.6),
				CFrame = cf * CFrame.new(-size.X / 2 + (i - 0.5) * size.X / cols, -0.08, dz),
				Color = Color3.fromRGB(212, 208, 195),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			})
			CollectionService:AddTag(panel, "StreetLight")
		end
	end
end

-- A gas station's shop stays unlit at night: only the canopy's lights glow. (Run after its
-- nightWindows, which still makes its random draws, so nothing after it changes.)
local function darkShop(model: Instance)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and CollectionService:HasTag(p, "NightWindow") then
			CollectionService:RemoveTag(p, "NightWindow")
			local day = p:GetAttribute("DayColor")
			p.Color = if typeof(day) == "Color3" then day else p.Color
			p.Material, p.Transparency = Enum.Material.SmoothPlastic, 0
		elseif p:IsA("BasePart") and p.Name == "Lamp" and p.Material == Enum.Material.Neon then
			p.Material = Enum.Material.SmoothPlastic
		end
	end
end

-- A warm light over a shop door that's open all night (the gas stations).
local function doorLight(parent: Instance, position: Vector3)
	local holder = part(parent, {
		Name = "DoorLight",
		Size = Vector3.new(0.4, 0.4, 0.4),
		Position = position,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	local light = Instance.new("PointLight")
	light.Range = 20
	light.Brightness = 1.1
	light.Color = Color3.fromRGB(255, 214, 160)
	light.Enabled = false
	light.Parent = holder
	CollectionService:AddTag(holder, "StreetLight")
end

---------------------------------------------------------------------------------------------------
-- Buildings
---------------------------------------------------------------------------------------------------

-- Letters one face of a sign part with a scaled TextLabel.
local function letterSign(board: BasePart, face: Enum.NormalId, canvas: Vector2, text: string, font: Enum.Font, color: Color3, lightInfluence: number?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.CanvasSize = canvas
	gui.LightInfluence = lightInfluence or 1
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = font
	label.TextScaled = true
	label.TextColor3 = color
	-- a sign mesh's Face: Roblox draws the SurfaceGui on the mesh's own front plane, where the mesh
	-- hides it, so the mesh goes invisible and the label carries the Face's color instead
	if board:IsA("MeshPart") then
		board.Transparency = 1
		label.BackgroundColor3 = board.Color
		label.BackgroundTransparency = 0
	end
	label.Parent = gui
	return label
end

-- Blender building meshes imported by Tools.MeshImporter. Until they're imported, every
-- building falls back to its graybox parts.
local function buildingTemplate(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local buildings = assets and assets:FindFirstChild("Buildings")
	return if buildings then buildings:FindFirstChild(name) :: Model? else nil
end

-- Night windows. A building mesh's glass comes in groups (art/blender/building.py LIT_GROUPS):
-- Windows stays dark, and each copy of the building lights a random few of the others at night,
-- each in its own color and from its own time, so no two copies of a building look the same and
-- the city comes on window by window. WorldService switches them (tag NightWindow).
local NIGHT_GROUPS = {
	{ name = "WindowsLitA", chance = 0.62 },
	{ name = "WindowsLitB", chance = 0.55 },
	{ name = "WindowsLitC", chance = 0.5 },
	{ name = "WindowsShop", chance = 0.75 },
}
-- lamp-lit rooms, mostly warm, some cool white offices and the odd TV blue; kept below full
-- brightness so the glass glows without blowing out in the bloom
local NIGHT_COLORS = {
	Color3.fromRGB(190, 126, 68),
	Color3.fromRGB(196, 148, 86),
	Color3.fromRGB(188, 160, 116),
	Color3.fromRGB(164, 160, 146),
	Color3.fromRGB(118, 138, 172),
	Color3.fromRGB(84, 104, 164),
}
local NIGHT_COLOR_WEIGHTS = { 3, 3, 2, 1.5, 1.2, 0.4 }

local function nightColor(): Color3
	local total = 0
	for _, w in NIGHT_COLOR_WEIGHTS do
		total += w
	end
	local roll = nightRng:NextNumber() * total
	for i, w in NIGHT_COLOR_WEIGHTS do
		roll -= w
		if roll <= 0 then
			return NIGHT_COLORS[i]
		end
	end
	return NIGHT_COLORS[1]
end

-- A tall building always has some of its upper floors lit: if the draw leaves them all dark, the
-- group that came nearest comes on anyway, and some of those with a single group get a second.
local TALL = 45
local SECOND_GROUP = 0.4

-- `always`: light every group, from dusk till dawn (gas stations, which stay open all night).
local function nightWindows(model: Model, always: boolean?)
	local tall = not always and model:GetExtentsSize().Y > TALL
	local drawn = {}
	for _, group in NIGHT_GROUPS do
		local glass = model:FindFirstChild(group.name)
		-- same draws whether or not the group's there, so one building can't shift the rest
		local roll, colorAt = nightRng:NextNumber(), nightColor()
		local onAt, late, offAt = 17.9 + nightRng:NextNumber() * 1.8, nightRng:NextNumber(), nightRng:NextNumber()
		if not (glass and glass:IsA("BasePart")) then
			continue
		end
		table.insert(drawn, {
			group = group,
			glass = glass,
			roll = roll,
			colorAt = colorAt,
			onAt = onAt,
			late = late,
			offAt = offAt,
			lit = always or roll <= group.chance,
		})
	end
	if tall then
		-- (the draws above decide this too, so it uses no more random numbers)
		local dark, lit = {}, {}
		for _, d in drawn do
			if d.group.name ~= "WindowsShop" then
				table.insert(if d.lit then lit else dark, d)
			end
		end
		table.sort(dark, function(a, b)
			return a.roll - a.group.chance < b.roll - b.group.chance
		end)
		if #lit == 0 and dark[1] then
			dark[1].lit = true
			table.insert(lit, table.remove(dark, 1))
		end
		if #lit == 1 and dark[1] and lit[1].offAt < SECOND_GROUP then
			dark[1].lit = true
		end
		-- and one group stays on till dawn
		if lit[1] then
			lit[1].late = 1
		end
	end
	for _, d in drawn do
		if not d.lit then
			continue
		end
		local group, glass, roll, colorAt, onAt, late, offAt = d.group, d.glass, d.roll, d.colorAt, d.onAt, d.late, d.offAt
		local shop = group.name == "WindowsShop"
		if shop and not always then
			-- shop glass is lamp-lit, never office white or TV blue
			colorAt = NIGHT_COLORS[1 + math.floor(roll / group.chance * 3) % 3]
		end
		glass:SetAttribute("DayColor", glass:GetAttribute("DayColor") or glass.Color)
		glass:SetAttribute("NightColor", if always then Color3.fromRGB(168, 156, 130) else colorAt)
		-- big shop panes glow through a little glass, so the room behind reads instead of a
		-- solid block of light
		glass:SetAttribute("NightTransparency", if shop then 0.45 else 0)
		glass:SetAttribute("OnAt", if always then 18 else onAt)
		-- some go dark after midnight (people turning in), the rest at dawn
		glass:SetAttribute("OffAt", if always then 6.2 elseif late < 0.3 then 0.5 + offAt * 3 else 5.3 + offAt * 1.2)
		CollectionService:AddTag(glass, "NightWindow")
	end
end

-- Clones a template with its base at `base` and its street face (template -Z) toward `facing`.
-- `color` tints the Body (wall) part.
local function placeTemplate(
	parent: Instance,
	template: Model,
	base: Vector3,
	facing: Vector3,
	color: Color3?,
	name: string?
): Model
	local model = template:Clone()
	model.Name = name or template.Name
	model:PivotTo(CFrame.lookAt(base, base + facing))
	nightWindows(model)
	-- (v0.8) the offices' wall mesh starts above their glass lobby, which doesn't collide: fill it
	local body, shop = model:FindFirstChild("Body") :: BasePart?, model:FindFirstChild("WindowsShop") :: BasePart?
	local gap = if body and shop then body.Position.Y - body.Size.Y / 2 - base.Y else 0
	if gap > 2 and shop then
		Meshes.unseen(part(model, {
			Name = "LobbyCore",
			Size = Vector3.new(shop.Size.X - 1, gap + 1, shop.Size.Z - 1),
			CFrame = model:GetPivot().Rotation + Vector3.new(shop.Position.X, base.Y + (gap + 1) / 2, shop.Position.Z),
		}))
	end
	-- Body is the wall; Body* parts (a warehouse's ribs) take the same tint
	if color then
		for _, child in model:GetChildren() do
			if child:IsA("BasePart") and string.sub(child.Name, 1, 4) == "Body" then
				child.Color = color
			end
		end
	end
	model.Parent = parent
	return model
end

-- A template laid over gameplay Parts. (v0.9) It collides by its own shape too: the Parts under it
-- are unseen, and the camera only stops at what's seen.
local function lookOnly(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanTouch = false
		end
	end
end

-- Picks the mesh variant whose fixed size best fits a lot MapBuilder sized for a graybox.
local function buildingVariant(size: Vector3): string
	local long, short = math.max(size.X, size.Z), math.min(size.X, size.Z)
	if long >= 90 then
		return if size.Y > 60 then "Tower" else "BrickBlock"
	elseif short >= 40 then
		return if size.Y < 60 then "Midrise" elseif size.Y < 95 then "Office" else "OfficeTall"
	elseif size.Y <= 16 then
		return "RestStop"
	end
	return if size.Y < 26 then "Shop" else "ShopTall"
end

-- Shrinks a placed template, about its base, until its footprint fits `fit` (width across its
-- street face, depth back from it). The meshes have fixed sizes, and some lots are smaller.
local function fitFootprint(model: Model, fit: Vector2)
	local extents = model:GetExtentsSize()
	local scale = math.min(1, fit.X / extents.X, fit.Y / extents.Z)
	if scale < 0.999 then
		model:ScaleTo(model:GetScale() * scale)
	end
end

-- A stylized building: the matching mesh variant, or as a graybox a solid box with dark glass
-- bands (one part per floor covers all four faces), a roof cap and an awning on the street side.
-- `fit`: the most room the mesh may take (width, depth); it's shrunk to fit if it's bigger.
local function building(parent: Instance, center: Vector3, size: Vector3, color: Color3, streetDir: Vector3?, fit: Vector2?): Model
	local template = buildingTemplate(buildingVariant(size))
	if template then
		-- same random draws as the graybox below, so the rest of the layout doesn't shift
		if size.Y > 50 then
			rng:NextNumber()
		end
		if streetDir then
			pick(Palette.Containers)
		end
		local placed = placeTemplate(parent, template, center, streetDir or Vector3.new(0, 0, -1), color, "Building")
		if fit then
			fitFootprint(placed, fit)
		end
		return placed
	end
	local model = Instance.new("Model")
	model.Name = "Building"
	local base = center.Y
	part(model, {
		Name = "Body",
		Size = size,
		Position = Vector3.new(center.X, base + size.Y / 2, center.Z),
		Color = color,
	})
	local floorHeight = 12
	local floors = math.floor((size.Y - 6) / floorHeight)
	for i = 1, floors do
		part(model, {
			Name = "Windows",
			Size = Vector3.new(size.X + 0.3, 4.5, size.Z + 0.3),
			Position = Vector3.new(center.X, base + i * floorHeight - 1, center.Z),
			Color = Palette.Glass,
			Reflectance = 0.05,
			CastShadow = false,
		})
	end
	part(model, {
		Name = "RoofCap",
		Size = Vector3.new(size.X + 1.6, 1.4, size.Z + 1.6),
		Position = Vector3.new(center.X, base + size.Y + 0.2, center.Z),
		Color = color:Lerp(Color3.new(0, 0, 0), 0.3),
	})
	if size.Y > 50 and rng:NextNumber() < 0.6 then
		part(model, {
			Name = "RoofUnit",
			Size = Vector3.new(size.X * 0.3, 5, size.Z * 0.3),
			Position = Vector3.new(center.X + size.X * 0.15, base + size.Y + 3, center.Z - size.Z * 0.1),
			Color = Palette.Curb,
		})
	end
	if streetDir then
		local awningColor = pick(Palette.Containers)
		local along = Vector3.new(streetDir.Z, 0, -streetDir.X)
		local faceWidth = math.abs(along:Dot(size))
		local faceDepth = math.abs(streetDir:Dot(size))
		local awningCenter = Vector3.new(center.X, base + 7, center.Z) + streetDir * (faceDepth / 2 + 2)
		part(model, {
			Name = "Awning",
			Size = Vector3.new(faceWidth * 0.8, 0.6, 4),
			CFrame = CFrame.lookAt(awningCenter, awningCenter + streetDir) * CFrame.Angles(math.rad(-12), 0, 0),
			Color = awningColor,
		})
		part(model, {
			Name = "Storefront",
			Size = Vector3.new(faceWidth * 0.75, 5.5, 0.3),
			CFrame = CFrame.lookAt(
				Vector3.new(center.X, base + 3.2, center.Z) + streetDir * (faceDepth / 2 + 0.2),
				Vector3.new(center.X, base + 3.2, center.Z) + streetDir * (faceDepth / 2 + 1)
			),
			Color = Palette.Glass,
			Reflectance = 0.2,
		})
	end
	model.Parent = parent
	return model
end

local function blockBase(parent: Instance, x0: number, z0: number, x1: number, z1: number, color: Color3?)
	local inset = STREET_WIDTH / 2
	local sx, sz = (x1 - x0) - inset * 2, (z1 - z0) - inset * 2
	part(parent, {
		Name = "Sidewalk",
		Size = Vector3.new(sx, SIDEWALK_TOP + 1, sz),
		Position = Vector3.new((x0 + x1) / 2, (SIDEWALK_TOP - 1) / 2, (z0 + z1) / 2),
		Color = color or Palette.Sidewalk,
		CastShadow = false,
	})
	return sx, sz
end

-- (v0.8) some downtown lots get one of Towers' designs instead, with its own random numbers
local downtownTowers = Towers.dealer({ buildingTemplate = buildingTemplate, placeTemplate = placeTemplate, building = building }, 6061)

local DOWNTOWN_CENTER = Vector3.new(-160, 0, -240)

local function downtownBlock(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local margin = 6
	local usable = Vector2.new(sx - margin * 2, sz - margin * 2)
	local dist = (Vector3.new(cx, 0, cz) - DOWNTOWN_CENTER).Magnitude
	local maxHeight = math.clamp(150 - dist * 0.3, 36, 150)

	-- either one tower or a 2x2 grid of smaller buildings
	if rng:NextNumber() < 0.3 then
		local h = maxHeight * rng:NextNumber(0.8, 1.1)
		if h > 60 then
			local color = pick(Palette.Buildings)
			rng:NextNumber() -- (the draw building() would make)
			downtownTowers.build(parent, Vector3.new(cx, SIDEWALK_TOP, cz), 96, math.max(h * 1.3, 130), color, Vector3.new(0, 0, -1))
			return
		end
		building(parent, Vector3.new(cx, SIDEWALK_TOP, cz), Vector3.new(usable.X, h, usable.Y), pick(Palette.Buildings), nil)
		return
	end
	local lotW, lotD = usable.X / 2, usable.Y / 2
	for ix = 0, 1 do
		for iz = 0, 1 do
			local lx = cx - usable.X / 2 + lotW * (ix + 0.5)
			local lz = cz - usable.Y / 2 + lotD * (iz + 0.5)
			local w = lotW - rng:NextNumber(2, 8)
			local d = lotD - rng:NextNumber(2, 8)
			local h = rng:NextNumber(0.45, 1) * maxHeight
			-- face the awning toward the nearer street on the x axis
			local streetDir = Vector3.new(if ix == 0 then -1 else 1, 0, 0)
			local color = pick(Palette.Buildings)
			local at, size = Vector3.new(lx, SIDEWALK_TOP, lz), Vector3.new(w, h, d)
			if h > 60 and downtownTowers.rng:NextNumber() < 0.55 then
				-- (the draws building() would make)
				rng:NextNumber()
				pick(Palette.Containers)
				downtownTowers.build(parent, at, 48, h * 1.15, color, streetDir)
			else
				building(parent, at, size, color, streetDir)
			end
		end
	end
end

local function lowBlock(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local count = 3
	local w = (sx - 12) / count
	for i = 0, count - 1 do
		local lx = cx - (sx - 12) / 2 + w * (i + 0.5)
		local depth = sz * 0.45
		local h = rng:NextNumber(18, 32)
		building(
			parent,
			Vector3.new(lx, SIDEWALK_TOP, cz - sz / 2 + depth / 2 + 6),
			Vector3.new(w - 4, h, depth),
			pick(Palette.Buildings),
			Vector3.new(0, 0, -1)
		)
	end
	-- back half is a small yard with a tree
	tree(parent, Vector3.new(cx + rng:NextNumber(-30, 30), SIDEWALK_TOP, cz + sz * 0.25), 0.8)
end

local function parkBlock(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local lawn = part(parent, {
		Name = "Lawn",
		Size = Vector3.new(sx - 10, 0.4, sz - 10),
		Position = Vector3.new(cx, SIDEWALK_TOP + 0.2, cz),
		Color = Palette.Grass,
		CastShadow = false,
	})
	lawn:SetAttribute("Surface", "grass")
	Fountains.build({ part = part, buildingTemplate = buildingTemplate }, parent, Vector3.new(cx, SIDEWALK_TOP + 0.4, cz))
	-- trees round the fountain, none in another's crown: each is still grown (so the random
	-- numbers drawn, and everything built after, stay the same), then dropped if it stands too
	-- close to one already planted
	local planted: { Vector3 } = {}
	for _ = 1, 8 do
		local angle = rng:NextNumber() * math.pi * 2
		local r = rng:NextNumber(26, math.min(sx, sz) / 2 - 12)
		local at = Vector3.new(cx + math.cos(angle) * r, SIDEWALK_TOP, cz + math.sin(angle) * r)
		local holder = Instance.new("Folder")
		tree(holder, at, rng:NextNumber(0.7, 1))
		local crowded = false
		for _, other in planted do
			crowded = crowded or (other - at).Magnitude < 18
		end
		if not crowded then
			table.insert(planted, at)
			for _, child in holder:GetChildren() do
				child.Parent = parent
			end
		end
		holder:Destroy()
	end
end

local function parkingBlock(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	part(parent, {
		Name = "Lot",
		Size = Vector3.new(sx - 6, 0.2, sz - 6),
		Position = Vector3.new(cx, SIDEWALK_TOP + 0.1, cz),
		Color = Palette.AsphaltLight,
		CastShadow = false,
	})
	for row = -1, 1, 2 do
		for i = -4, 4 do
			part(parent, {
				Name = "Stripe",
				Size = Vector3.new(0.4, 0.1, 16),
				Position = Vector3.new(cx + i * 11, SIDEWALK_TOP + 0.25, cz + row * 28),
				Color = Palette.LineWhite,
				CastShadow = false,
			})
		end
	end
end

local function policeStationBlock(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local center = Vector3.new(cx, SIDEWALK_TOP, cz - 14)
	local template = buildingTemplate("PoliceStation")
	local model: Model
	local sign: BasePart
	local signFace: Enum.NormalId
	if template then
		-- the station's street side is +Z
		model = placeTemplate(parent, template, center, Vector3.new(0, 0, 1), nil, "PoliceStation")
		sign = model:FindFirstChild("Sign") :: BasePart
		signFace = Enum.NormalId.Front
	else
		model = Instance.new("Model")
		model.Name = "PoliceStation"
		part(model, {
			Name = "Body",
			Size = Vector3.new(sx - 24, 30, sz * 0.5),
			Position = center + Vector3.new(0, 15, 0),
			Color = Palette.PoliceWhite,
		})
		part(model, {
			Name = "Stripe",
			Size = Vector3.new(sx - 23.6, 4, sz * 0.5 + 0.4),
			Position = center + Vector3.new(0, 20, 0),
			Color = Palette.PoliceNavy,
		})
		part(model, {
			Name = "Windows",
			Size = Vector3.new(sx - 23.6, 4, sz * 0.5 + 0.4),
			Position = center + Vector3.new(0, 10, 0),
			Color = Palette.Glass,
			Reflectance = 0.15,
		})
		sign = part(model, {
			Name = "Sign",
			Size = Vector3.new(30, 5, 0.6),
			Position = center + Vector3.new(0, 26, sz * 0.25 + 0.4),
			Color = Palette.PoliceNavy,
		})
		signFace = Enum.NormalId.Back
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = signFace
	gui.CanvasSize = Vector2.new(600, 100)
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "POLICE"
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	model.Parent = parent
	-- (v0.10 busted players are let out at the Central Precinct now: Tools/Justice)
end

-- The bank: a stone building with columns facing the police station across the street (-X), and
-- the teller out front, a part tagged Config.Tags.Bank (server: BankService). The ordinary block
-- it replaced is built into a scrap folder first, so the random draws (and the layout of
-- everything after it) stay what they were before the bank was added.
local function bankBlock(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local scrap = Instance.new("Folder")
	downtownBlock(scrap, x0, z0, x1, z1)
	scrap:Destroy()
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local stone = Color3.fromRGB(226, 220, 204)
	local trim = Color3.fromRGB(190, 182, 164)
	local model = Instance.new("Model")
	model.Name = "Bank"
	local depth, width, height = 56, 76, 30
	local front = x0 + STREET_WIDTH / 2 + 34
	local bx = front + depth / 2
	-- v0.6 the bank mesh (art/blender/buildings.py bank) draws the hall, the portico, the doors
	-- and lanterns; invisible parts under it do the colliding
	local bankTemplate = buildingTemplate("Bank")
	local meshed = bankTemplate ~= nil
	if bankTemplate then
		local look = placeTemplate(model, bankTemplate, Vector3.new(bx, SIDEWALK_TOP, cz), Vector3.new(-1, 0, 0), nil, "BankBuilding")
		lookOnly(look)
		local face = look:FindFirstChild("Face") :: BasePart?
		if face then
			letterSign(face, Enum.NormalId.Front, Vector2.new(850, 50), "ISLAND SAVINGS BANK", Enum.Font.GothamBlack, Color3.fromRGB(240, 214, 140))
		end
	end
	part(model, {
		Name = "Body",
		Size = Vector3.new(depth, height, width),
		Position = Vector3.new(bx, SIDEWALK_TOP + height / 2, cz),
		Color = stone,
		Transparency = if meshed then 1 else 0,
	})
	part(model, {
		Name = "Roof",
		Size = Vector3.new(depth + 4, 3, width + 4),
		Position = Vector3.new(bx, SIDEWALK_TOP + height + 1.5, cz),
		Color = trim,
		Transparency = if meshed then 1 else 0,
	})
	if meshed then
		-- the portico's stepped base (9 deep, 3 up) and three steps down to the sidewalk, and its
		-- six columns, as in the mesh
		local hidden = { Color = trim, Transparency = 1 }
		local function solid(props: { [string]: any })
			for k, v in hidden do
				props[k] = v
			end
			part(model, props)
		end
		solid({ Name = "Portico", Size = Vector3.new(9, 3, 48), Position = Vector3.new(front - 4.5, SIDEWALK_TOP + 1.5, cz) })
		for k = 0, 2 do
			local top = 3 - k
			solid({ Name = "Step", Size = Vector3.new(1.4, top, 50 + k * 2), Position = Vector3.new(front - 9.7 - k * 1.4, SIDEWALK_TOP + top / 2, cz) })
		end
		for i = 0, 5 do
			solid({
				Name = "Column",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(21, 2.6, 2.6),
				CFrame = CFrame.new(front - 7, SIDEWALK_TOP + 13.5, cz - 17.5 + i * 7) * CFrame.Angles(0, 0, math.rad(90)),
			})
		end
	else
		-- a porch of columns under a pediment, up three steps
		for i = 0, 2 do
			part(model, {
				Name = "Step",
				Size = Vector3.new(14 - i * 4, 1, width * 0.6),
				Position = Vector3.new(front - 7 + i * 2, SIDEWALK_TOP + 0.5 + i, cz),
				Color = trim,
			})
		end
		for i = 0, 4 do
			local z = cz - width * 0.24 + i * width * 0.12
			part(model, {
				Name = "Column",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(height - 4, 3, 3),
				CFrame = CFrame.new(front - 4, SIDEWALK_TOP + 3 + (height - 4) / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
				Color = stone,
			})
		end
		part(model, {
			Name = "Porch",
			Size = Vector3.new(8, 2, width * 0.62),
			Position = Vector3.new(front - 4, SIDEWALK_TOP + height - 0.2, cz),
			Color = trim,
		})
		part(model, {
			Name = "Door",
			Size = Vector3.new(0.4, 10, 10),
			Position = Vector3.new(front - 0.1, SIDEWALK_TOP + 8, cz),
			Color = Palette.Glass,
			Reflectance = 0.1,
		})
		local sign = part(model, {
			Name = "Sign",
			Size = Vector3.new(0.6, 5, 30),
			Position = Vector3.new(front - 8.4, SIDEWALK_TOP + height - 3.5, cz),
			Color = Palette.PoliceNavy:Lerp(Color3.fromRGB(30, 80, 60), 0.6),
		})
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Left
		gui.CanvasSize = Vector2.new(600, 100)
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "ISLAND SAVINGS BANK"
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(240, 226, 180)
		label.Parent = gui
	end
	model.Parent = parent

	-- the teller: persistent, so the phone can always find it, with a prompt that opens the
	-- phone's Bank app
	local holder = Instance.new("Model")
	holder.Name = "Bank teller"
	holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local teller = part(holder, {
		Name = "Island Savings Bank",
		Size = Vector3.new(10, 0.3, 14),
		Position = Vector3.new(if meshed then front - 19 else front - 13, SIDEWALK_TOP + 0.15, cz),
		Color = Color3.fromRGB(120, 210, 150),
		Material = Enum.Material.Neon,
		Transparency = 0.6,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	CollectionService:AddTag(teller, Config.Tags.Bank)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Bank"
	prompt.ObjectText = "Island Savings Bank"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = teller
	holder.Parent = parent

	-- the back half of the block: a small plaza with planters
	for i = 0, 2 do
		local pz = cz - sz * 0.3 + i * sz * 0.3
		local px = bx + depth / 2 + 14
		if px < cx + sx / 2 - 6 then
			part(parent, {
				Name = "Planter",
				Size = Vector3.new(8, 2.5, 8),
				Position = Vector3.new(px, SIDEWALK_TOP + 1.25, pz),
				Color = trim,
			})
			part(parent, {
				Name = "Shrub",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(7, 7, 7),
				Position = Vector3.new(px, SIDEWALK_TOP + 5, pz),
				Color = Palette.Leaves[1],
			})
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Districts
---------------------------------------------------------------------------------------------------

-- Rolling hills in the outskirts: smooth mounds (a cosine profile) gentle enough to drive over,
-- kept clear of roads and points of interest. Trees on a hill sit on its surface.
type Hill = { center: Vector3, radius: number, height: number }
local hills: { Hill } = {}

-- spots kept free of trees and hills: rest stop, sawmill, cabins, Timber Cove's east side, farm, airstrip, motel strip
local CLEARINGS = {
	{ -2040, 540, -1860, 680 },
	{ -2420, -1760, -2140, -1520 },
	{ -3080, -820, -2740, -600 },
	{ -980, -2460, -520, -2120 },
	{ -1150, 1740, -620, 2080 },
	{ 1420, 1380, 2420, 1700 },
	{ -460, 180, 260, 360 },
}

local function inClearing(p: Vector3, margin: number?): boolean
	local m = margin or 0
	for _, r in CLEARINGS do
		if p.X > r[1] - m and p.X < r[3] + m and p.Z > r[2] - m and p.Z < r[4] + m then
			return true
		end
	end
	return false
end

local function inRiver(p: Vector3, margin: number): boolean
	return p.X > RIVER_X0 - margin and p.X < RIVER_X1 + margin
end

-- Which district a point belongs to, for scattering trees and hills.
local function inTown(p: Vector3, margin: number): boolean
	local downtown = p.X > GRID_X[1] - margin and p.X < GRID_X[#GRID_X] + margin and p.Z > GRID_Z[1] - margin and p.Z < 440 + margin
	local industrial = p.X > IND_X[1] - margin and p.Z > IND_Z[1] - margin and p.Z < IND_Z[#IND_Z] + margin
	return downtown or industrial
end

local function groundHeight(x: number, z: number): number
	local y = GROUND_Y
	for _, hill in hills do
		local dx, dz = x - hill.center.X, z - hill.center.Z
		local d = math.sqrt(dx * dx + dz * dz)
		if d < hill.radius then
			y = math.max(y, GROUND_Y + hill.height * (1 + math.cos(math.pi * d / hill.radius)) / 2)
		end
	end
	return y
end

-- Writes the terrain over one hill's square, using every hill's height there (so overlapping
-- hills merge instead of the later one flattening the earlier).
local function writeHill(terrain: Terrain, hill: Hill)
	local x0 = math.floor((hill.center.X - hill.radius) / 4) * 4
	local z0 = math.floor((hill.center.Z - hill.radius) / 4) * 4
	local x1 = math.ceil((hill.center.X + hill.radius) / 4) * 4
	local z1 = math.ceil((hill.center.Z + hill.radius) / 4) * 4
	local Y0 = -8
	local Y1 = math.ceil((GROUND_Y + hill.height + 8) / 4) * 4
	local layers = (Y1 - Y0) // 4
	local materials, occupancies = {}, {}
	for i = 1, (x1 - x0) // 4 do
		materials[i], occupancies[i] = {}, {}
		for j = 1, layers do
			materials[i][j], occupancies[i][j] = {}, {}
		end
		for k = 1, (z1 - z0) // 4 do
			local h = groundHeight(x0 + (i - 0.5) * 4, z0 + (k - 0.5) * 4)
			for j = 1, layers do
				local fill = math.clamp((h - TERRAIN_LIFT - (Y0 + (j - 1) * 4)) / 4, 0, 1)
				materials[i][j][k] = if fill > 0 then GROUND_MATERIAL else Enum.Material.Air
				occupancies[i][j][k] = fill
			end
		end
	end
	terrain:WriteVoxels(Region3.new(Vector3.new(x0, Y0, z0), Vector3.new(x1, Y1, z1)), 4, materials, occupancies)
end

-- The island's coast. The flat grass tiles cover the playable rectangle; around it, a band of
-- terrain carries on as grass for a while, then slopes down through a sand beach into the sea.
-- How far out the beach is wanders with the direction from the island's center, so the outline
-- isn't a rectangle. The docks' quay is the one hard edge.
local ISLAND_CENTER = Vector2.new((WORLD_X0 + COAST_X) / 2, (WORLD_Z0 + WORLD_Z1) / 2)
local BEACH_WIDTH = 180
local COAST_MIN, COAST_MAX = 160, 620
-- the sea floor shelves down past the shoreline to this depth
local SEA_FLOOR = -26
-- open sea around the island before the (invisible) edge of the world
local OCEAN_MARGIN = 1200
local DOCKS_Z0, DOCKS_Z1 = -1320, 420

-- How far past the grass rectangle the shoreline is, in the direction of (x, z).
local function coastDistance(x: number, z: number): number
	local angle = math.atan2(z - ISLAND_CENTER.Y, x - ISLAND_CENTER.X)
	local cx, cz = math.cos(angle), math.sin(angle)
	local wobble = math.noise(cx * 2.2, cz * 2.2, 0.37) * 340 + math.noise(cx * 7.1, cz * 7.1, 4.2) * 120
	return math.clamp(380 + wobble, COAST_MIN, COAST_MAX)
end

-- Ground height outside the grass rectangle (0 is the grass level).
local function coastHeight(x: number, z: number): number
	-- the river runs on out to sea
	if x > RIVER_X0 and x < RIVER_X1 then
		return SEA_FLOOR
	end
	-- the quay drops straight into deep water
	if x > COAST_X and z > DOCKS_Z0 and z < DOCKS_Z1 then
		return SEA_FLOOR
	end
	local dx = math.max(WORLD_X0 - x, 0, x - COAST_X)
	local dz = math.max(WORLD_Z0 - z, 0, z - WORLD_Z1)
	local d = math.sqrt(dx * dx + dz * dz)
	local coast = coastDistance(x, z)
	if d <= coast - BEACH_WIDTH then
		return GROUND_Y
	elseif d <= coast then
		-- the beach: from the grass down to the waterline
		return GROUND_Y + (WATER_TOP - 1 - GROUND_Y) * (d - (coast - BEACH_WIDTH)) / BEACH_WIDTH
	end
	return math.max(SEA_FLOOR, WATER_TOP - 1 - (d - coast) * 0.12)
end

-- Writes the coastal band as terrain, a 256-stud chunk at a time.
local function buildCoast(terrain: Terrain)
	local CHUNK = 256
	local Y0, Y1 = -28, 4
	local layers = (Y1 - Y0) // 4
	local reach = COAST_MAX + 220
	local x0 = math.floor((WORLD_X0 - reach) / CHUNK) * CHUNK
	local x1 = math.ceil((COAST_X + reach) / CHUNK) * CHUNK
	local z0 = math.floor((WORLD_Z0 - reach) / CHUNK) * CHUNK
	local z1 = math.ceil((WORLD_Z1 + reach) / CHUNK) * CHUNK
	local columns = CHUNK // 4
	for cx = x0, x1 - CHUNK, CHUNK do
		for cz = z0, z1 - CHUNK, CHUNK do
			-- skip chunks entirely under the grass tiles, or entirely open sea
			local inside = cx >= WORLD_X0 and cx + CHUNK <= COAST_X and cz >= WORLD_Z0 and cz + CHUNK <= WORLD_Z1
			local nx = math.max(WORLD_X0 - (cx + CHUNK), 0, cx - COAST_X)
			local nz = math.max(WORLD_Z0 - (cz + CHUNK), 0, cz - WORLD_Z1)
			if inside or math.sqrt(nx * nx + nz * nz) > reach then
				continue
			end
			local materials, occupancies = {}, {}
			for i = 1, columns do
				materials[i], occupancies[i] = {}, {}
				for j = 1, layers do
					materials[i][j], occupancies[i][j] = {}, {}
				end
				for k = 1, columns do
					local x, z = cx + (i - 0.5) * 4, cz + (k - 0.5) * 4
					local underTiles = x > WORLD_X0 and x < COAST_X and z > WORLD_Z0 and z < WORLD_Z1
						and not (x > RIVER_X0 and x < RIVER_X1)
					local h = if underTiles then GROUND_Y else coastHeight(x, z)
					local surface = if h > GROUND_Y - 1.5 then GROUND_MATERIAL else Enum.Material.Sand
					for j = 1, layers do
						local bottom = Y0 + (j - 1) * 4
						local fill = math.clamp((h - TERRAIN_LIFT - bottom) / 4, 0, 1)
						-- below the waterline a voxel is all ground or all water (a part-filled
						-- voxel would leave an air pocket in the sea)
						if bottom + 4 <= WATER_TOP then
							fill = if fill >= 0.5 then 1 else 0
						end
						if fill > 0 then
							-- one material all the way down: far away the client merges voxels and
							-- draws whichever material is most common, so sand under the grass
							-- shows as sand
							materials[i][j][k] = surface
							occupancies[i][j][k] = fill
						elseif bottom + 4 <= WATER_TOP and not underTiles then
							materials[i][j][k] = Enum.Material.Water
							occupancies[i][j][k] = 1
						else
							materials[i][j][k] = Enum.Material.Air
							occupancies[i][j][k] = 0
						end
					end
				end
			end
			local region = Region3.new(Vector3.new(cx, Y0, cz), Vector3.new(cx + CHUNK, Y1, cz + CHUNK))
			terrain:WriteVoxels(region, 4, materials, occupancies)
			task.wait()
		end
	end
end

local function buildGround(map: Instance)
	local ground = Instance.new("Folder")
	ground.Name = "Ground"

	local terrain = workspace.Terrain
	terrain:Clear()

	-- The ground is terrain grass, so the beaches and hills blend into it. Invisible "Grass"
	-- tiles mark it out for the phone GPS (parts max out at 2048 studs, hence tiles); they leave
	-- a gap for the river and end at the quay.
	local spans = {
		{ WORLD_X0, RIVER_X0, 3 },
		{ RIVER_X1, COAST_X, 2 },
	}
	local zTiles = 3
	for _, span in spans do
		local x0, x1, count = span[1], span[2], span[3]
		local w = (x1 - x0) / count
		local d = (WORLD_Z1 - WORLD_Z0) / zTiles
		for i = 0, count - 1 do
			for j = 0, zTiles - 1 do
				local tile = part(ground, {
					Name = "Grass",
					Size = Vector3.new(w, 8, d),
					Position = Vector3.new(x0 + w * (i + 0.5), GROUND_Y - 4, WORLD_Z0 + d * (j + 0.5)),
					Transparency = 1,
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					CastShadow = false,
				})
				-- a terrain surface sits 2 studs above where its fill ends (see TERRAIN_LIFT). The
				-- fill goes deep: the client gets far-off terrain at coarser detail (averaged over
				-- 8, 16, 32-stud blocks), and a thin slab averages out to a lumpy surface that
				-- pokes up through the roads, or to nothing at all
				local top, bottom = GROUND_Y - TERRAIN_LIFT, GROUND_Y - TERRAIN_DEPTH
				terrain:FillBlock(
					CFrame.new(tile.Position.X, (top + bottom) / 2, tile.Position.Z),
					Vector3.new(tile.Size.X, top - bottom, tile.Size.Z),
					GROUND_MATERIAL
				)
			end
		end
	end

	-- cartoon water: a deep turquoise, a little see-through so the shallows lighten over the
	-- sand, with a little sky reflection and small rolling waves (WaterController draws white
	-- wave crests on top). A part plane can't do this: Roblox draws parts that sit inside solid
	-- terrain through the ground.
	terrain.WaterColor = WATER_SURFACE
	terrain.WaterTransparency = 0.22
	terrain.WaterReflectance = 0.1
	terrain.WaterWaveSize = 0.25
	terrain.WaterWaveSpeed = 11
	terrain:SetMaterialColor(GROUND_MATERIAL, Palette.TerrainGrass)
	terrain:SetMaterialColor(Enum.Material.Sand, Palette.Sand)
	-- cartoon ground: grass and sand are overridden by untextured variants, so terrain draws in
	-- flat color like the rest of the map
	local MaterialService = game:GetService("MaterialService")
	for _, material in { GROUND_MATERIAL, Enum.Material.Sand } do
		local name = "Flat" .. material.Name
		local variant = MaterialService:FindFirstChild(name) :: MaterialVariant?
		if not variant then
			local new = Instance.new("MaterialVariant")
			new.Name = name
			new.Parent = MaterialService
			variant = new
		end
		;(variant :: MaterialVariant).BaseMaterial = material
		MaterialService:SetBaseMaterialOverride(material, name)
	end

	-- the sea around the island, and the river through it, in slices so each fill stays a
	-- manageable size; players can swim back to shore
	local reach = COAST_MAX + OCEAN_MARGIN
	local seaX0, seaX1 = WORLD_X0 - reach, COAST_X + reach
	local seaZ0, seaZ1 = WORLD_Z0 - reach, WORLD_Z1 + reach
	local depth = WATER_TOP - SEA_FLOOR
	local slice = 1000
	for x = seaX0, seaX1 - 1, slice do
		local w = math.min(slice, seaX1 - x)
		for z = seaZ0, seaZ1 - 1, slice do
			local d = math.min(slice, seaZ1 - z)
			-- the playable rectangle's sea bed is never seen, except along the river
			local inside = x >= WORLD_X0 and x + w <= COAST_X and z >= WORLD_Z0 and z + d <= WORLD_Z1
			if not inside then
				local center = Vector3.new(x + w / 2, 0, z + d / 2)
				terrain:FillBlock(CFrame.new(center.X, WATER_TOP - depth / 2, center.Z), Vector3.new(w, depth, d), Enum.Material.Water)
				terrain:FillBlock(CFrame.new(center.X, SEA_FLOOR - 2, center.Z), Vector3.new(w, 4, d), Enum.Material.Sand)
			end
		end
		task.wait()
	end
	local riverZ0, riverZ1 = WORLD_Z0 - reach, WORLD_Z1 + reach
	for z = riverZ0, riverZ1 - 1, slice do
		local d = math.min(slice, riverZ1 - z)
		local x = (RIVER_X0 + RIVER_X1) / 2
		terrain:FillBlock(CFrame.new(x, WATER_TOP - depth / 2, z + d / 2), Vector3.new(RIVER_X1 - RIVER_X0, depth, d), Enum.Material.Water)
		terrain:FillBlock(CFrame.new(x, SEA_FLOOR - 2, z + d / 2), Vector3.new(RIVER_X1 - RIVER_X0 + 40, 4, d), Enum.Material.Sand)
	end
	buildCoast(terrain)


	-- hills: about a tenth as tall as they are wide in radius, so the steepest part is ~9 degrees
	-- and a car can drive over them (slowly: it's off-road)
	table.clear(hills)
	local attempts = 0
	while #hills < 26 and attempts < 600 do
		attempts += 1
		local radius = rng:NextNumber(220, 420)
		local p = Vector3.new(rng:NextNumber(WORLD_X0 + 150, COAST_X - 300), 0, rng:NextNumber(WORLD_Z0 + 150, WORLD_Z1 - 150))
		if
			not nearRoad(p, radius + 10)
			and not inClearing(p, radius)
			and not inRiver(p, radius + 20)
			and not inTown(p, radius + 40)
		then
			table.insert(hills, { center = p, radius = radius, height = radius * rng:NextNumber(0.08, 0.11) })
		end
	end
	for _, hill in hills do
		writeHill(terrain, hill)
		task.wait()
	end

	-- the edge of the world, far out at sea: invisible walls in pieces short enough to be parts
	local function wall(from: Vector3, to: Vector3)
		local length = (to - from).Magnitude
		local pieces = math.ceil(length / MAX_PART_LENGTH)
		for i = 1, pieces do
			local a, b = from:Lerp(to, (i - 1) / pieces), from:Lerp(to, i / pieces)
			part(ground, {
				Name = "Boundary",
				Size = Vector3.new(10, 300, (b - a).Magnitude),
				CFrame = CFrame.lookAt((a + b) / 2, b),
				Transparency = 1,
				CanQuery = false,
				CastShadow = false,
			})
		end
	end
	local y = 100
	wall(Vector3.new(seaX0, y, seaZ0), Vector3.new(seaX1, y, seaZ0))
	wall(Vector3.new(seaX0, y, seaZ1), Vector3.new(seaX1, y, seaZ1))
	wall(Vector3.new(seaX0, y, seaZ0), Vector3.new(seaX0, y, seaZ1))
	wall(Vector3.new(seaX1, y, seaZ0), Vector3.new(seaX1, y, seaZ1))
	flush(ground, map)
end

-- Beach dressing from the environment kit: foam along the waterline, sand patches breaking up
-- the grass edge, dunes on the upper beach and the odd starfish near the water. Walks the
-- shoreline round the grass rectangle (straight along its sides, in arcs round its corners).
-- Skipped until the meshes are imported. Its own seed, so the rest of the map doesn't shift.
local function buildBeaches(map: Instance)
	local foam = envTemplate("ShoreFoam")
	local patch = envTemplate("SandPatch")
	local dunes = { envTemplate("SandDuneA"), envTemplate("SandDuneB") }
	local star = envTemplate("Starfish")
	if not (foam or patch or dunes[1] or dunes[2] or star) then
		return
	end
	local beach = Instance.new("Folder")
	beach.Name = "Beach"
	local brng = Random.new(2203)

	-- points on the grass rectangle's edge with their outward normals, about `step` apart along
	-- the shoreline, in order round the island
	local STEP = 44
	local samples: { { base: Vector3, n: Vector3 } } = {}
	local function side(from: Vector3, to: Vector3, n: Vector3)
		local count = math.max(1, math.floor((to - from).Magnitude / STEP))
		for i = 0, count - 1 do
			table.insert(samples, { base = from:Lerp(to, i / count), n = n })
		end
	end
	local function corner(at: Vector3, a0: number)
		local count = math.ceil(380 * math.pi / 2 / STEP)
		for i = 0, count - 1 do
			local a = a0 + i / count * math.pi / 2
			table.insert(samples, { base = at, n = Vector3.new(math.cos(a), 0, math.sin(a)) })
		end
	end
	local nw, ne = Vector3.new(WORLD_X0, 0, WORLD_Z0), Vector3.new(COAST_X, 0, WORLD_Z0)
	local se, sw = Vector3.new(COAST_X, 0, WORLD_Z1), Vector3.new(WORLD_X0, 0, WORLD_Z1)
	side(nw, ne, Vector3.new(0, 0, -1))
	corner(ne, -math.pi / 2)
	side(ne, se, Vector3.new(1, 0, 0))
	corner(se, 0)
	side(se, sw, Vector3.new(0, 0, 1))
	corner(sw, math.pi / 2)
	side(sw, nw, Vector3.new(-1, 0, 0))
	corner(nw, math.pi)

	-- the shoreline's distance out along a sample's normal (coastDistance depends on the point)
	local function coastAt(sample): number
		local c = 380
		for _ = 1, 3 do
			local q = sample.base + sample.n * c
			c = coastDistance(q.X, q.Z)
		end
		return c
	end
	-- no beach at the docks, the river mouth or across a road
	local function clear(q: Vector3): boolean
		if q.X > RIVER_X0 - 60 and q.X < RIVER_X1 + 60 then
			return false
		end
		if q.X > COAST_X - 40 and q.Z > DOCKS_Z0 - 80 and q.Z < DOCKS_Z1 + 80 then
			return false
		end
		return not nearRoad(q, 12)
	end
	-- smooth terrain doesn't draw exactly at the heights it was written with, so props are put on
	-- the surface it actually shows
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	local function surface(q: Vector3, withWater: boolean): RaycastResult?
		terrainOnly.IgnoreWater = not withWater
		return workspace:Raycast(Vector3.new(q.X, 40, q.Z), Vector3.new(0, -120, 0), terrainOnly)
	end
	local function ground(q: Vector3): number
		local hit = surface(q, false)
		return if hit then hit.Position.Y else coastHeight(q.X, q.Z)
	end
	-- where the water starts along a sample's normal (at the water's surface), searching round
	-- the shoreline `c` out
	local function waterline(sample, c: number): Vector3?
		for d = math.max(c - 90, 2), c + 40, 2 do
			local q = sample.base + sample.n * d
			local hit = surface(q, true)
			if hit and hit.Material == Enum.Material.Water then
				local at = sample.base + sample.n * d
				return Vector3.new(at.X, hit.Position.Y, at.Z)
			end
		end
		return nil
	end
	local function scatter(template: Model, q: Vector3, scale: number, sink: number)
		local model = template:Clone()
		if math.abs(scale - 1) > 1e-3 then
			model:ScaleTo(scale)
		end
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.CastShadow = false
			end
		end
		model:PivotTo(CFrame.new(q.X, ground(q) - sink, q.Z) * CFrame.Angles(0, brng:NextNumber() * math.pi * 2, 0))
		model.Parent = beach
	end

	local line: { Vector3? } = {}
	for i, sample in samples do
		local c = coastAt(sample)
		local q = waterline(sample, c)
		line[i] = if q and clear(q) then q else nil
		local wet = if q then Vector3.new(q.X - sample.base.X, 0, q.Z - sample.base.Z):Dot(sample.n) else c - 20

		local function along(d: number): Vector3
			return sample.base + sample.n * math.max(d, 2)
		end
		if patch and brng:NextNumber() < 0.6 then
			local at = along(c - BEACH_WIDTH + brng:NextNumber(-20, 12))
			if clear(at) then
				scatter(patch, at, brng:NextNumber(0.9, 1.9), 0.15)
			end
		end
		if brng:NextNumber() < 0.4 then
			local template = dunes[brng:NextInteger(1, 2)]
			local at = along(c - BEACH_WIDTH + brng:NextNumber(30, 90))
			if template and clear(at) then
				scatter(template, at, brng:NextNumber(0.8, 1.5), 0.6)
			end
		end
		if star and brng:NextNumber() < 0.3 then
			local at = along(wet - brng:NextNumber(4, 26))
			if clear(at) then
				scatter(star, at, brng:NextNumber(1, 1.5), 0.1)
			end
		end
	end
	-- foam strips from each waterline point to the next, scallops out to sea. The shoreline
	-- wanders between the samples, so the foam gets FOAM_SPLIT points per sample (in between, the
	-- base and normal are blended) and short strips that follow it closely.
	if foam then
		local FOAM_SPLIT = 3
		local fine: { { base: Vector3, n: Vector3 } } = {}
		local fineLine: { Vector3? } = {}
		for i, sample in samples do
			local nextSample = samples[i % #samples + 1]
			for k = 0, FOAM_SPLIT - 1 do
				local t = k / FOAM_SPLIT
				local sub = if k == 0
					then sample
					else { base = sample.base:Lerp(nextSample.base, t), n = sample.n:Lerp(nextSample.n, t).Unit }
				local q = if k == 0 then line[i] else waterline(sub, coastAt(sub))
				table.insert(fine, sub)
				-- by index: table.insert would skip a nil and shift the rest
				fineLine[#fine] = if q and clear(q) then q else nil
			end
		end
		samples, line = fine, fineLine
		for i = 1, #samples do
			local p0, p1 = line[i], line[i % #samples + 1]
			if not (p0 and p1) then
				continue
			end
			local span = Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z)
			if span.Magnitude < 4 then
				continue
			end
			local tangent = span.Unit
			-- ShoreFoam's scallops face its local -Z, which is up x tangent
			if Vector3.yAxis:Cross(tangent):Dot(samples[i].n) < 0 then
				tangent = -tangent
			end
			local mid = (p0 + p1) / 2
			local cf = CFrame.fromMatrix(mid + Vector3.new(0, 0.05, 0), tangent, Vector3.yAxis)
			placeTile(beach, foam, cf, (span.Magnitude + 2) / TILE, 1)
		end
	end
	flush(beach, map)
end

-- Downtown blocks by grid cell ("xi_zi"); anything not listed is a regular downtown block.
-- Parks, plazas and lots break up the skyline so the grid reads as streets, not a maze.
local DOWNTOWN_SPECIAL: { [string]: string } = {
	["1_3"] = "police",
	-- the bank, across the street from the police station: depositing is never quite relaxed
	["2_3"] = "bank",
	["2_2"] = "park",
	["4_1"] = "parking", -- Parking Lot B
	["3_4"] = "parking",
	["5_2"] = "park",
	["6_1"] = "parking",
	["6_3"] = "park",
}

local function buildDowntown(map: Instance)
	local downtown = Instance.new("Folder")
	downtown.Name = "Downtown"
	for xi = 1, #GRID_X - 1 do
		for zi = 1, #GRID_Z - 1 do
			local x0, x1 = GRID_X[xi], GRID_X[xi + 1]
			local z0, z1 = GRID_Z[zi], GRID_Z[zi + 1]
			local special = DOWNTOWN_SPECIAL[`{xi}_{zi}`]
			if special == "park" then
				parkBlock(downtown, x0, z0, x1, z1)
			elseif special == "parking" then
				parkingBlock(downtown, x0, z0, x1, z1)
			elseif special == "police" then
				policeStationBlock(downtown, x0, z0, x1, z1)
			elseif special == "bank" then
				bankBlock(downtown, x0, z0, x1, z1)
			elseif zi == 4 or xi == 6 then
				lowBlock(downtown, x0, z0, x1, z1)
			elseif xi == 5 then
				-- the east column: older brick buildings
				local sx, sz = blockBase(downtown, x0, z0, x1, z1)
				building(
					downtown,
					Vector3.new((x0 + x1) / 2, SIDEWALK_TOP, (z0 + z1) / 2),
					Vector3.new(sx - 14, rng:NextNumber(24, 44), sz - 14),
					pick(Palette.Industrial),
					nil
				)
			else
				downtownBlock(downtown, x0, z0, x1, z1)
			end
		end
		task.wait()
	end
	for xi = 1, #GRID_X - 1 do
		for zi = 1, #GRID_Z do
			local x, z = GRID_X[xi], GRID_Z[zi]
			-- the south row has no block below it, so its lamps stand on the grass, not a sidewalk
			local base = if zi == #GRID_Z then GROUND_Y - SIDEWALK_TOP else 0
			local corner = Vector3.new(x + STREET_WIDTH / 2 + 2, base, z + STREET_WIDTH / 2 + 2)
			streetLight(downtown, corner, Vector3.new(-1, 0, 0))
		end
	end
	-- and halfway along each block, on the sidewalk's street edge, so the streets between the
	-- corners aren't left dark
	for xi = 1, #GRID_X - 1 do
		for zi = 1, #GRID_Z - 1 do
			local x0, x1 = GRID_X[xi], GRID_X[xi + 1]
			local z0, z1 = GRID_Z[zi], GRID_Z[zi + 1]
			streetLight(downtown, Vector3.new((x0 + x1) / 2, 0, z0 + STREET_WIDTH / 2 + 2), Vector3.new(0, 0, -1))
			streetLight(downtown, Vector3.new(x0 + STREET_WIDTH / 2 + 2, 0, (z0 + z1) / 2 + 12), Vector3.new(-1, 0, 0))
		end
	end
	flush(downtown, map)
end

local function warehouse(parent: Instance, center: Vector3, size: Vector3, color: Color3, doorDir: Vector3)
	local template = buildingTemplate(if size.Y >= 31 then "WarehouseLarge" else "WarehouseSmall")
	if template then
		placeTemplate(parent, template, center, doorDir, color, "Warehouse")
		return
	end
	local model = Instance.new("Model")
	model.Name = "Warehouse"
	part(model, {
		Name = "Body",
		Size = size,
		Position = center + Vector3.new(0, size.Y / 2, 0),
		Color = color,
	})
	part(model, {
		Name = "Roof",
		Size = Vector3.new(size.X + 2, 2, size.Z + 2),
		Position = center + Vector3.new(0, size.Y + 1, 0),
		Color = Palette.Roof,
	})
	local along = Vector3.new(doorDir.Z, 0, -doorDir.X)
	local faceWidth = math.abs(along:Dot(size))
	local faceDepth = math.abs(doorDir:Dot(size))
	local doors = math.max(2, math.floor(faceWidth / 30))
	for i = 1, doors do
		local offset = along * ((i - 0.5) / doors - 0.5) * faceWidth
		local doorCenter = center + Vector3.new(0, 9, 0) + doorDir * (faceDepth / 2 + 0.2) + offset
		part(model, {
			Name = "RollDoor",
			Size = Vector3.new(16, 18, 0.4),
			CFrame = CFrame.lookAt(doorCenter, doorCenter + doorDir),
			Color = Palette.Industrial[2]:Lerp(Color3.new(0, 0, 0), 0.2),
		})
	end
	model.Parent = parent
end

local function crane(parent: Instance, position: Vector3)
	Meshes.place(parent, "QuayCrane", CFrame.new(position), { name = "Crane", light = { 60, 2, Color3.fromRGB(255, 232, 196) } })
end

-- A flush concrete pad over the grass between four road center lines, so trucks can drive straight in.
local function lotPad(parent: Instance, x0: number, z0: number, x1: number, z1: number, color: Color3?): (number, number)
	local inset = WIDE_WIDTH / 2 + 2
	local sx, sz = (x1 - x0) - inset * 2, (z1 - z0) - inset * 2
	part(parent, {
		Name = "Lot",
		Size = Vector3.new(sx, 0.4, sz),
		Position = Vector3.new((x0 + x1) / 2, ROAD_TOP - 0.1, (z0 + z1) / 2),
		Color = color or Palette.Curb,
		CastShadow = false,
	})
	return sx, sz
end

local LOT_TOP = ROAD_TOP + 0.1

-- A parked semi trailer.
local function trailer(parent: Instance, cf: CFrame, color: Color3)
	Meshes.place(parent, "ParkedTrailer", cf, { tints = { Body = color } })
end

local function waterTower(parent: Instance, position: Vector3)
	local template = buildingTemplate("WaterTower")
	if template then
		placeTemplate(parent, template, position, Vector3.new(0, 0, -1), nil, "WaterTower")
		return
	end
	local model = Instance.new("Model")
	model.Name = "WaterTower"
	for _, offset in { Vector3.new(-8, 0, -8), Vector3.new(8, 0, -8), Vector3.new(-8, 0, 8), Vector3.new(8, 0, 8) } do
		part(model, {
			Name = "Leg",
			Size = Vector3.new(2, 60, 2),
			Position = position + offset + Vector3.new(0, 30, 0),
			Color = Palette.Roof,
		})
	end
	part(model, {
		Name = "Tank",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(26, 30, 30),
		CFrame = CFrame.new(position + Vector3.new(0, 72, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Palette.Industrial[1],
	})
	part(model, {
		Name = "Cap",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(30, 12, 30),
		Position = position + Vector3.new(0, 85, 0),
		Color = Palette.Industrial[2],
	})
	model.Parent = parent
end

local function buildIndustrial(map: Instance)
	local industrial = Instance.new("Folder")
	industrial.Name = "Industrial"
	local X, Z = IND_X, IND_Z

	-- A: truck depot, rows of parked trailers
	do
		lotPad(industrial, X[1], Z[1], X[2], Z[2])
		local cx, cz = (X[1] + X[2]) / 2, (Z[1] + Z[2]) / 2
		for i = -3, 3 do
			trailer(industrial, CFrame.new(cx + i * 22, LOT_TOP, cz - 90), pick(Palette.Containers))
			if i % 2 == 0 then
				trailer(industrial, CFrame.new(cx + i * 22, LOT_TOP, cz + 90), pick(Palette.Containers))
			end
		end
	end

	-- B: two warehouses facing a shared loading apron
	do
		lotPad(industrial, X[1], Z[2], X[2], Z[3])
		local cx, cz = (X[1] + X[2]) / 2, (Z[2] + Z[3]) / 2
		warehouse(industrial, Vector3.new(cx - 85, LOT_TOP, cz - 90), Vector3.new(120, 34, 110), Palette.Industrial[1], Vector3.new(0, 0, 1))
		warehouse(industrial, Vector3.new(cx + 85, LOT_TOP, cz - 90), Vector3.new(120, 28, 110), Palette.Industrial[3], Vector3.new(0, 0, 1))
	end

	-- C: the big Warehouse 9 lot, three warehouses on the west side opening onto an east yard
	do
		lotPad(industrial, X[2], Z[1], X[3], Z[3])
		local cx = (X[2] + X[3]) / 2
		for i, z in { -1040, -840, -640 } do
			warehouse(industrial, Vector3.new(cx - 95, LOT_TOP, z), Vector3.new(120, 34, 110), Palette.Industrial[(i % 4) + 1], Vector3.new(1, 0, 0))
		end
		for i = 0, 3 do
			trailer(industrial, CFrame.new(cx + 150, LOT_TOP, -460 + i * 20) * CFrame.Angles(0, math.rad(90), 0), pick(Palette.Containers))
		end
	end

	-- D: Cold Storage, one big white building with reefer trailers out front
	do
		lotPad(industrial, X[3], Z[1], X[4], Z[2])
		local cx, cz = (X[3] + X[4]) / 2, (Z[1] + Z[2]) / 2
		warehouse(industrial, Vector3.new(cx, LOT_TOP, cz - 80), Vector3.new(130, 34, 120), Palette.PoliceWhite, Vector3.new(0, 0, 1))
		for i = -1, 1 do
			trailer(industrial, CFrame.new(cx + 110 + i * 14, LOT_TOP, cz + 110), Palette.PoliceWhite)
		end
	end

	-- E: container stacks
	do
		lotPad(industrial, X[3], Z[2], X[4], Z[3])
		local cx, cz = (X[3] + X[4]) / 2, (Z[2] + Z[3]) / 2
		for row = -2, 2 do
			for col = -1, 1 do
				for stack = 1, rng:NextInteger(1, 3) do
					container(industrial, CFrame.new(cx + col * 60 + row * 10, LOT_TOP + 4.3 + (stack - 1) * 8.6, cz + row * 34) * CFrame.Angles(0, math.rad(90), 0))
				end
			end
		end
	end

	-- F: the Rail Yard, three tracks of boxcars and the water tower
	do
		lotPad(industrial, X[1], Z[3], X[3], Z[4], Palette.AsphaltLight)
		local cx = (X[1] + X[3]) / 2
		for t, z in { -150, -90, -30 } do
			part(industrial, {
				Name = "TrackBed",
				Size = Vector3.new(800, 0.4, 12),
				Position = Vector3.new(cx, LOT_TOP + 0.1, z),
				Color = Palette.Dirt,
				CastShadow = false,
			})
			for _, offset in { -2.6, 2.6 } do
				part(industrial, {
					Name = "Rail",
					Size = Vector3.new(800, 0.5, 0.5),
					Position = Vector3.new(cx, LOT_TOP + 0.5, z + offset),
					Color = Palette.Roof,
					CastShadow = false,
				})
			end
			for car = 0, 2 + t do
				container(industrial, CFrame.new(cx - 300 + car * 32 + t * 60, LOT_TOP + 5.3, z) * CFrame.Angles(0, math.rad(90), 0))
			end
		end
		building(industrial, Vector3.new(X[1] + 90, LOT_TOP, 120), Vector3.new(50, 18, 40), Palette.Industrial[2], Vector3.new(0, 0, -1))
		waterTower(industrial, Vector3.new(X[3] - 80, LOT_TOP, 150))
	end

	-- G: dockside warehouse
	do
		lotPad(industrial, X[3], Z[3], X[4], Z[4])
		local cx, cz = (X[3] + X[4]) / 2, (Z[3] + Z[4]) / 2
		warehouse(industrial, Vector3.new(cx, LOT_TOP, cz - 70), Vector3.new(130, 28, 120), Palette.Industrial[4], Vector3.new(0, 0, 1))
	end

	-- the quay between the dock road and the sea
	local quayX0 = X[4] + WIDE_WIDTH / 2 + 2
	local quayWidth = COAST_X - quayX0
	local quayX = quayX0 + quayWidth / 2
	part(industrial, {
		Name = "Quay",
		Size = Vector3.new(quayWidth, 2, 1600),
		Position = Vector3.new(quayX, SIDEWALK_TOP - 1, -450),
		Color = Palette.Curb,
		CastShadow = false,
	})
	-- piers start exactly at the quay's edge: overlapping it with the same top height made the
	-- two surfaces z-fight
	local pierStart, pierEnd = COAST_X, COAST_X + 280
	for _, z in { -1000, -550, -100 } do
		part(industrial, {
			Name = "Pier",
			Size = Vector3.new(pierEnd - pierStart, 1.5, 24),
			Position = Vector3.new((pierStart + pierEnd) / 2, SIDEWALK_TOP - 0.75, z),
			Color = Palette.Wood,
		})
		for px = pierStart + 20, pierEnd - 10, 30 do
			for _, pz in { z - 11, z + 11 } do
				part(industrial, {
					Name = "Piling",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(16, 2, 2),
					CFrame = CFrame.new(px, SIDEWALK_TOP - 6, pz) * CFrame.Angles(0, 0, math.rad(90)),
					Color = Palette.Trunk,
				})
			end
		end
	end
	crane(industrial, Vector3.new(quayX, SIDEWALK_TOP, -780))
	crane(industrial, Vector3.new(quayX, SIDEWALK_TOP, -330))
	-- the container yard at the south end of the quay
	for i = 0, 5 do
		for stack = 1, 1 + (i % 2) do
			container(industrial, CFrame.new(quayX + 30, SIDEWALK_TOP + 4.3 + (stack - 1) * 8.6, 40 + i * 28) * CFrame.Angles(0, math.rad(90), 0))
		end
	end

	-- lighthouse at the end of the north pier: the landmark you see from the highway bridge
	local base = Vector3.new(pierEnd - 10, SIDEWALK_TOP, -1000)
	local lighthouseTemplate = buildingTemplate("Lighthouse")
	if lighthouseTemplate then
		local model = placeTemplate(industrial, lighthouseTemplate, base, Vector3.new(-1, 0, 0), nil, "Lighthouse")
		local lamp = model:FindFirstChild("Lamp") :: BasePart?
		if lamp then
			local light = Instance.new("PointLight")
			light.Range = 60
			light.Brightness = 1.6
			light.Color = Color3.fromRGB(255, 220, 170)
			light.Enabled = false
			light.Parent = lamp
			CollectionService:AddTag(lamp, "StreetLight")
		end
		flush(industrial, map)
		return
	end
	local lighthouse = Instance.new("Model")
	lighthouse.Name = "Lighthouse"
	part(lighthouse, {
		Name = "Tower",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(50, 12, 12),
		CFrame = CFrame.new(base + Vector3.new(0, 25, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Palette.PoliceWhite,
	})
	part(lighthouse, {
		Name = "Band",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(8, 12.4, 12.4),
		CFrame = CFrame.new(base + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Palette.Containers[1],
	})
	local lamp = part(lighthouse, {
		Name = "Lamp",
		Size = Vector3.new(7, 6, 7),
		Position = base + Vector3.new(0, 53, 0),
		Color = Color3.fromRGB(255, 236, 190),
		Material = Enum.Material.Neon,
		CastShadow = false,
	})
	local light = Instance.new("PointLight")
	light.Range = 60
	light.Brightness = 1.6
	light.Color = Color3.fromRGB(255, 220, 170)
	light.Enabled = false
	light.Parent = lamp
	CollectionService:AddTag(lamp, "StreetLight")
	lighthouse.Parent = industrial
	flush(industrial, map)
end

-- The canopy over the rest stop's pumps (FUEL_PUMPS at x -1972 and -1928, z 585): a roof on two
-- pillars between them, high enough for a van.
local function restStopCanopy(parent: Instance)
	local center = Vector3.new(-1950, ROAD_TOP, 585)
	part(parent, {
		Name = "Canopy",
		Size = Vector3.new(70, 2, 30),
		Position = center + Vector3.new(0, 17.6, 0),
		Color = Palette.PoliceWhite,
	})
	part(parent, {
		Name = "CanopyTrim",
		Size = Vector3.new(70.4, 1.2, 30.4),
		Position = center + Vector3.new(0, 16.4, 0),
		Color = Palette.Containers[1],
	})
	canopyGlow(parent, CFrame.new(center + Vector3.new(0, 15.8, 0)), Vector2.new(70, 30), true)
	for _, dz in { -9, 9 } do
		part(parent, {
			Name = "Pillar",
			Size = Vector3.new(2, 16, 2),
			Position = center + Vector3.new(0, 8, dz),
			Color = Palette.Sidewalk,
		})
	end
end

-- The rest stop's way in and way out, from its lot to the highway's edge.
local function restStopWays(south: Instance, lot: CFrame)
	for _, x in { -40, 40 } do
		local way = part(south, {
			Name = "RestStopWay",
			Size = Vector3.new(30, 0.6, 19.4),
			CFrame = lot * CFrame.new(x, -0.11, -48 - 9.7),
			Color = Palette.AsphaltLight,
			CastShadow = false,
		})
		way:SetAttribute("Curb", true)
	end
end

-- The motel's three parking bays, painted lines and a wheel stop each. The car kiosk beside them
-- (Tools.CarKiosks) sets players' cars down in them, facing -Z, out toward the road.
local function motelBays(south: Instance)
	for i = 1, 3 do
		local x, z = -10 + (i - 1) * 22, 232
		local paint = { Color = Palette.LineWhite, CanCollide = false, CanQuery = false, CastShadow = false }
		for _, side in { -1, 1 } do
			local line = table.clone(paint)
			line.Name = "BayLine"
			line.Size = Vector3.new(0.5, 0.06, 21)
			line.Position = Vector3.new(x + side * 7, ROAD_TOP + 0.03, z + 0.5)
			part(south, line)
		end
		local back = table.clone(paint)
		back.Name = "BayLine"
		back.Size = Vector3.new(14.5, 0.06, 0.5)
		back.Position = Vector3.new(x, ROAD_TOP + 0.03, z + 11)
		part(south, back)
		-- a concrete wheel stop just inside the head of the bay
		part(south, {
			Name = "WheelStop",
			Size = Vector3.new(7, 0.5, 0.9),
			Position = Vector3.new(x, ROAD_TOP + 0.25, z + 12.4),
			Color = Palette.Curb,
			CanCollide = false,
		})
	end
end

-- What's walked on and bumped into at the motel: plain blocks, with a smooth ramp for each flight of
-- stairs. Its meshes don't collide.
local function motelSolids(south: Instance, origin: CFrame)
	local folder = Instance.new("Folder")
	folder.Name = "MotelSolids"
	for _, s in require(script.Parent.MotelSolids) :: { any } do
		local kind, size = s[1], Vector3.new(s[5], s[6], s[7])
		local at = origin * CFrame.new(s[2], s[3], s[4]) * CFrame.Angles(math.rad(s[8] or 0), 0, 0)
		local block = part(folder, {
			Name = if kind == "rail" then "MotelRail" else "MotelSolid",
			Size = size,
			CFrame = at,
			Material = Enum.Material.Concrete,
			CastShadow = false,
		})
		block.CanTouch = false
		if kind == "round" then
			block.Shape = Enum.PartType.Cylinder
			block.Size = Vector3.new(size.Y, size.X, size.Z)
			block.CFrame = at * CFrame.Angles(0, 0, math.pi / 2)
		end
		if kind == "rail" then
			-- (seen and shot through)
			block.Transparency = 1
			block.CanQuery = false
		else
			Meshes.unseen(block)
		end
	end
	folder.Parent = south
end

local function buildMotel(south: Instance): Model
	-- Sunset Motel (solo players' crash pad)
	-- (CityMotel is art/blender/motel.py's; Motel is the one it replaced)
	local cityMotel = buildingTemplate("CityMotel")
	local motelTemplate = cityMotel or buildingTemplate("Motel")
	local motel: Model
	if motelTemplate then
		-- on the lot (its top is ROAD_TOP), so the stone base and doors sit on the asphalt
		motel = placeTemplate(south, motelTemplate, Vector3.new(40, ROAD_TOP, 300), Vector3.new(0, 0, -1), nil, "SunsetMotel")
		if cityMotel then
			motelSolids(south, motel:GetPivot())
		end
	else
		motel = Instance.new("Model")
		motel.Name = "SunsetMotel"
		part(motel, {
			Name = "Body",
			Size = Vector3.new(110, 22, 26),
			Position = Vector3.new(40, 11, 300),
			Color = Palette.Buildings[6],
		})
		part(motel, {
			Name = "Walkway",
			Size = Vector3.new(110, 1, 8),
			Position = Vector3.new(40, 11, 283),
			Color = Palette.Buildings[1],
		})
		part(motel, {
			Name = "Roof",
			Size = Vector3.new(114, 1.4, 34),
			Position = Vector3.new(40, 22.7, 296),
			Color = Palette.Buildings[2],
		})
		for i = 0, 7 do
			for _, y in { 4.5, 15.5 } do
				part(motel, {
					Name = "Door",
					Size = Vector3.new(5, 8, 0.4),
					Position = Vector3.new(-6 + i * 13, y, 286.8),
					Color = Palette.Containers[2],
				})
			end
		end
	end
	-- the roadside pylon sign: the mesh (marquee board, arrow, VACANCY panel) when it's imported
	local signTemplate = buildingTemplate("MotelSign")
	if signTemplate then
		local signModel = placeTemplate(motel, signTemplate, Vector3.new(-30, 0, 251.3), Vector3.new(0, 0, -1), nil, "MotelSign")
		local face = signModel:FindFirstChild("Face") :: BasePart?
		if face then
			letterSign(face, Enum.NormalId.Front, Vector2.new(460, 120), "SUNSET MOTEL", Enum.Font.FredokaOne, Color3.fromRGB(255, 244, 220), 0)
		end
		local vacancy = signModel:FindFirstChild("VacancyFace") :: BasePart?
		if vacancy then
			letterSign(vacancy, Enum.NormalId.Front, Vector2.new(240, 60), "VACANCY", Enum.Font.FredokaOne, Color3.fromRGB(255, 120, 170), 0)
		end
	end
	-- the post stands behind the board (the lettered face looks -Z), not through it
	if not signTemplate then
		part(motel, {
			Name = "SignPost",
			Size = Vector3.new(1.4, 30, 1.4),
			Position = Vector3.new(-30, 15, 251.3),
			Color = Palette.Roof,
		})
		local sign = part(motel, {
			Name = "Sign",
			Size = Vector3.new(26, 9, 1),
			Position = Vector3.new(-30, 29, 250),
			Color = Palette.Containers[5],
		})
		letterSign(sign, Enum.NormalId.Front, Vector2.new(520, 180), "SUNSET MOTEL", Enum.Font.FredokaOne, Color3.fromRGB(255, 244, 220), 0)
	end
	motel.Parent = south
	return motel
end

local function buildSouthStrip(map: Instance)
	local south = Instance.new("Folder")
	south.Name = "SouthStrip"

	buildMotel(south)

	-- the lot is the whole block, street to street (Landscape.forecourts dresses it)
	local motelLot = part(south, {
		Name = "MotelLot",
		Size = Vector3.new(284, 0.4, 214),
		Position = Vector3.new(0, ROAD_TOP - 0.2, 285),
		Color = Palette.AsphaltLight,
		CastShadow = false,
	})
	motelLot:SetAttribute("NeedsDriveway", true)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "MotelSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(10, 0.4, 10)
	spawn.Position = Vector3.new(40, ROAD_TOP + 0.2, 276)
	spawn.Color = Palette.Buildings[1]
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Transparency = 1
	spawn.CanCollide = false
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
	spawn.Parent = south

	motelBays(south)

	-- gas station: canopy over the pumps, shop 50 studs behind it
	local gasTemplate = buildingTemplate("GasStation")
	local gas = if gasTemplate
		then placeTemplate(south, gasTemplate, Vector3.new(-330, GROUND_Y, 240), Vector3.new(0, 0, -1))
		else Instance.new("Model")
	gas.Name = "GasStation"
	if not gasTemplate then
		part(gas, {
			Name = "Canopy",
			Size = Vector3.new(60, 2, 36),
			Position = Vector3.new(-330, 18, 240),
			Color = Palette.PoliceWhite,
		})
		part(gas, {
			Name = "CanopyTrim",
			Size = Vector3.new(60.4, 1.2, 36.4),
			Position = Vector3.new(-330, 16.8, 240),
			Color = Palette.Containers[1],
		})
		for _, x in { -350, -310 } do
			part(gas, {
				Name = "Pillar",
				Size = Vector3.new(2, 17, 2),
				Position = Vector3.new(x, 8.5, 240),
				Color = Palette.Sidewalk,
			})
			part(gas, {
				Name = "Pump",
				Size = Vector3.new(3, 6, 2),
				Position = Vector3.new(x, 3, 246),
				Color = Palette.Containers[1],
			})
		end
		part(gas, {
			Name = "Shop",
			Size = Vector3.new(40, 16, 24),
			Position = Vector3.new(-330, 8, 290),
			Color = Palette.Buildings[3],
		})
		part(gas, {
			Name = "ShopWindow",
			Size = Vector3.new(30, 7, 0.4),
			Position = Vector3.new(-330, 5, 277.8),
			Color = Palette.Glass,
			Reflectance = 0.2,
		})
	end
	if gasTemplate then
		-- open all night: the canopy's light panels come on at dusk
		local lights = gas:FindFirstChild("Lights")
		if lights then
			(lights :: BasePart).Color = Color3.fromRGB(212, 208, 195)
			CollectionService:AddTag(lights, "StreetLight")
		end
		-- gray cabinets: white ones blow out right under the canopy's light
		local pumps = gas:FindFirstChild("Pumps")
		if pumps then
			(pumps :: BasePart).Color = Color3.fromRGB(160, 163, 170)
		end
		nightWindows(gas, true)
		darkShop(gas)
		canopyGlow(gas, gas:GetPivot() * CFrame.new(0, 16.4, 0), Vector2.new(56, 32))
		doorLight(gas, gas:GetPivot():PointToWorldSpace(Vector3.new(0, 8.6, 35)))
	else
		canopyGlow(gas, CFrame.new(-330, 16.2, 240), Vector2.new(60, 36), true)
		doorLight(gas, Vector3.new(-330, 8.6, 275))
	end
	gas.Parent = south
	local gasLot = part(south, {
		Name = "GasLot",
		Size = Vector3.new(284, 0.4, 214),
		Position = Vector3.new(-320, ROAD_TOP - 0.2, 285),
		Color = Palette.AsphaltLight,
		CastShadow = false,
	})
	gasLot:SetAttribute("NeedsDriveway", true)

	-- highway rest stop, out west where the woods start: a lot big enough for the building and
	-- the pumps, turned to run alongside the highway so its driveway comes straight in
	local highwayYaw = -math.atan2(520 - 470, -1700 - -2500)
	local restLot = part(south, {
		Name = "RestStopLot",
		Size = Vector3.new(130, 0.4, 96),
		CFrame = CFrame.new(-1950, ROAD_TOP - 0.2, 598) * CFrame.Angles(0, highwayYaw, 0),
		Color = Palette.AsphaltLight,
		CastShadow = false,
	})
	restStopWays(south, restLot.CFrame)
	local restStop = building(south, Vector3.new(-1950, ROAD_TOP, 630), Vector3.new(40, 14, 20), Palette.Buildings[5], Vector3.new(0, 0, -1))
	nightWindows(restStop, true)
	darkShop(restStop)
	doorLight(south, Vector3.new(-1950, ROAD_TOP + 8.6, 617))
	-- a canopy over the two pumps (Services), like the gas station's
	restStopCanopy(south)
	flush(south, map)
end

-- How likely a random point is to get a tree: dense woods to the west, thinner to the north,
-- scattered tree lines across the southern farmland.
local function treeDensity(p: Vector3): number
	if p.X < -900 and p.Z < 800 then
		return 1
	elseif p.Z < -800 and p.X < RIVER_X0 then
		return 0.6
	elseif p.X > RIVER_X1 and p.Z < IND_Z[1] - 150 then
		return 0.5
	elseif p.Z > 800 then
		return 0.12
	elseif p.X > GRID_X[#GRID_X] and p.X < IND_X[1] then
		return 0.25
	end
	return 0
end

local function cabin(parent: Instance, position: Vector3, facing: Vector3)
	local template = buildingTemplate("Cabin")
	if template then
		local placed = placeTemplate(parent, template, position, facing, nil, "Cabin")
		placed:SetAttribute("NeedsDriveway", true)
		return
	end
	local model = Instance.new("Model")
	model.Name = "Cabin"
	local cf = CFrame.lookAt(position, position + facing)
	part(model, { Name = "Body", Size = Vector3.new(18, 11, 14), CFrame = cf * CFrame.new(0, 5.5, 0), Color = Palette.Wood })
	part(model, { Name = "Roof", Size = Vector3.new(21, 1.6, 17), CFrame = cf * CFrame.new(0, 11.8, 0), Color = Palette.Roof })
	part(model, { Name = "Door", Size = Vector3.new(4, 7, 0.4), CFrame = cf * CFrame.new(0, 3.5, -7.1), Color = Palette.Trunk })
	part(model, { Name = "Chimney", Size = Vector3.new(2.5, 6, 2.5), CFrame = cf * CFrame.new(6, 14, 3), Color = Palette.Rock })
	model:SetAttribute("NeedsDriveway", true)
	model.Parent = parent
end

local function radioTower(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "RadioTower"
	part(model, { Name = "Mast", Size = Vector3.new(4, 220, 4), Position = position + Vector3.new(0, 110, 0), Color = Palette.Containers[1] })
	for i = 1, 4 do
		part(model, { Name = "Band", Size = Vector3.new(4.4, 10, 4.4), Position = position + Vector3.new(0, i * 44, 0), Color = Palette.PoliceWhite })
	end
	part(model, {
		Name = "Beacon",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4, 4, 4),
		Position = position + Vector3.new(0, 222, 0),
		Color = Color3.fromRGB(255, 60, 50),
		Material = Enum.Material.Neon,
		CastShadow = false,
	})
	part(model, { Name = "Shed", Size = Vector3.new(14, 9, 12), Position = position + Vector3.new(12, 4.5, 0), Color = Palette.Sidewalk })
	model.Parent = parent
end

local function billboard(parent: Instance, position: Vector3, facing: Vector3, text: string)
	-- the polished-stylized mesh (framed board, catwalk, lamps) when it's imported
	local template = buildingTemplate("Billboard")
	if template then
		local model = placeTemplate(parent, template, position, facing, nil, "Billboard")
		local face = model:FindFirstChild("Face") :: BasePart?
		if face then
			letterSign(face, Enum.NormalId.Front, Vector2.new(420, 140), text, Enum.Font.GothamBlack, Color3.fromRGB(255, 248, 230), 0.4)
		end
		return
	end
	local cf = CFrame.lookAt(position, position + facing)
	for _, x in { -14, 14 } do
		part(parent, { Name = "BillboardPost", Size = Vector3.new(1.6, 30, 1.6), CFrame = cf * CFrame.new(x, 15, 0.8), Color = Palette.Roof })
	end
	local board = part(parent, { Name = "Billboard", Size = Vector3.new(44, 16, 1), CFrame = cf * CFrame.new(0, 34, 0), Color = Palette.Containers[3] })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(440, 160)
	gui.LightInfluence = 0.4
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 248, 230)
	label.Parent = gui
end

-- A lamp on a post that comes on at night (the "StreetLight" tag, like the street lamps).
local function lampPost(parent: Instance, position: Vector3, height: number, color: Color3)
	part(parent, { Name = "LampPost", Size = Vector3.new(0.8, height, 0.8), Position = position + Vector3.new(0, height / 2, 0), Color = Palette.Roof })
	local head = part(parent, {
		Name = "LampHead",
		Size = Vector3.new(2.4, 0.8, 2.4),
		Position = position + Vector3.new(0, height + 0.4, 0),
		Color = color,
		Material = Enum.Material.Neon,
	})
	local light = Instance.new("PointLight")
	light.Range = 32
	light.Brightness = 1.5
	light.Color = Color3.fromRGB(255, 230, 196)
	light.Enabled = false
	light.Parent = head
	CollectionService:AddTag(head, "StreetLight")
end

local function buildOutskirts(map: Instance)
	local outskirts = Instance.new("Folder")
	outskirts.Name = "Outskirts"

	local attempts = 0
	-- trees and rocks, in groves: clumps read as woods from the road for far fewer parts than an
	-- even scatter
	local placed = 0
	attempts = 0
	while placed < 1100 and attempts < 4000 do
		attempts += 1
		local center = Vector3.new(rng:NextNumber(WORLD_X0 + 40, COAST_X - 60), GROUND_Y, rng:NextNumber(WORLD_Z0 + 40, WORLD_Z1 - 40))
		if rng:NextNumber() < treeDensity(center) then
			local radius = rng:NextNumber(40, 110)
			for _ = 1, rng:NextInteger(6, 16) do
				local angle = rng:NextNumber() * math.pi * 2
				local r = math.sqrt(rng:NextNumber()) * radius
				local p = center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
				if not nearRoad(p, 10) and not inClearing(p) and not inRiver(p, 10) and not inTown(p, 30) and p.X < COAST_X - 30 then
					p = Vector3.new(p.X, groundHeight(p.X, p.Z) - 0.5, p.Z)
					local roll = rng:NextNumber()
					if roll < 0.08 then
						rock(outskirts, p, rng:NextNumber(0.6, 1.6))
					elseif roll < 0.2 and smallProp(outskirts, "Bush", p, rng:NextNumber(0.8, 1.4)) then
						-- a bush instead
					else
						tree(outskirts, p, rng:NextNumber(0.8, 1.5))
					end
					placed += 1
				end
			end
			-- tufts of grass around the edge of the grove
			for _ = 1, rng:NextInteger(5, 10) do
				local angle = rng:NextNumber() * math.pi * 2
				local r = radius * rng:NextNumber(0.6, 1.3)
				local p = center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
				if not nearRoad(p, 3) and not inRiver(p, 6) and not inTown(p, 10) and p.X < COAST_X - 30 then
					smallProp(outskirts, "GrassTuft", Vector3.new(p.X, groundHeight(p.X, p.Z), p.Z), rng:NextNumber(0.9, 1.6))
				end
			end
			task.wait()
		end
	end

	-- the Old Sawmill clearing; the shed opens east, toward the log pile
	local millCenter = Vector3.new(-2300, GROUND_Y, -1650)
	local millTemplate = buildingTemplate("Sawmill")
	local mill = if millTemplate
		then placeTemplate(outskirts, millTemplate, millCenter, Vector3.new(1, 0, 0))
		else Instance.new("Model")
	mill.Name = "OldSawmill"
	if not millTemplate then
		part(mill, { Name = "Shed", Size = Vector3.new(44, 18, 28), Position = millCenter + Vector3.new(0, 9, 0), Color = Palette.Wood })
		part(mill, { Name = "Roof", Size = Vector3.new(48, 2, 32), Position = millCenter + Vector3.new(0, 19, 0), Color = Palette.Industrial[3] })
	end
	for i = 0, 4 do
		part(mill, {
			Name = "Log",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(20, 3, 3),
			Position = millCenter + Vector3.new(35, 1.5 + (i % 2) * 2.6, 25 + i * 3.2),
			Color = Palette.Trunk,
		})
	end
	mill:SetAttribute("NeedsDriveway", true)
	mill.Parent = outskirts

	-- Pine Ridge Cabins, off Old Mill Road
	cabin(outskirts, Vector3.new(-2980, GROUND_Y, -740), Vector3.new(0.4, 0, 1))
	cabin(outskirts, Vector3.new(-2900, GROUND_Y, -770), Vector3.new(0, 0, 1))
	cabin(outskirts, Vector3.new(-2810, GROUND_Y, -735), Vector3.new(-0.4, 0, 1))

	-- the farm's yard, on the south farm road (Farmstead.luau builds the rest, and paints the dirt
	-- into the terrain, its drive from the road too): this only marks where it is
	local farmYard = part(outskirts, {
		Name = "Lot",
		Size = Vector3.new(200, 0.4, 140),
		Position = Vector3.new(-880, GROUND_Y - 0.15, 1850),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	farmYard:SetAttribute("Surface", "dirt")

	Airfield.build(outskirts, { part = part, buildingTemplate = buildingTemplate, placeTemplate = placeTemplate, warehouse = warehouse, letterSign = letterSign, crateStack = crateStack, lampPost = lampPost })

	-- landmarks to steer by
	radioTower(outskirts, Vector3.new(740, GROUND_Y, -1610))
	billboard(outskirts, Vector3.new(700, GROUND_Y, 372), Vector3.new(0, 0, 1), "PORT EAST · NEXT EXIT")
	billboard(outskirts, Vector3.new(-1300, GROUND_Y, 400), Vector3.new(0, 0, 1), "PINE RIDGE CABINS")
	flush(outskirts, map)
end

---------------------------------------------------------------------------------------------------
-- Job points
---------------------------------------------------------------------------------------------------

-- The places are in Tools.JobSites. `district` is copied to the part's District attribute
-- (JobService and the phone read it).
local JOB_POINTS = table.clone(JobSites.Road)
table.move(JouleJunction.JOB_POINTS, 1, #JouleJunction.JOB_POINTS, #JOB_POINTS + 1, JOB_POINTS)

local function buildJobPoints(map: Instance)
	local points = Instance.new("Folder")
	points.Name = "JobPoints"
	for _, def in JOB_POINTS do
		local isPickup = def.tag == "Pickup"
		local at = def.position
		if def.layby then
			-- (NATURE_NAMES is further down: kit's test for trees and rocks does as well)
			at = Vector3.new(at.X, groundHeight(at.X, at.Z) + 0.3, at.Z)
			for _, d in map:GetDescendants() do
				if (d:IsA("Model") or d:IsA("BasePart")) and natureTemplate(d.Name) and (d:IsA("Model") or not d:FindFirstAncestorOfClass("Model")) then
					local p = if d:IsA("Model") then d:GetPivot().Position else (d :: BasePart).Position
					if math.abs(p.X - at.X) < 24 and math.abs(p.Z - at.Z) < 24 then
						d:Destroy()
					end
				end
			end
			part(points, {
				Name = "Layby",
				Size = Vector3.new(34, 2, 34),
				Position = at - Vector3.new(0, 1, 0),
				Color = Palette.Dirt,
				CastShadow = false,
			}):SetAttribute("Surface", "dirt")
			lampPost(points, at + Vector3.new(-14, 0, -14), 13, Color3.fromRGB(255, 236, 200))
			if not isPickup then
				crateStack(points, at + Vector3.new(12, 0, 10), 2)
			end
		end
		-- Persistent, so the phone and GPS can always find the point however far away it is
		-- (the place streams the rest of the map in and out)
		local holder = Instance.new("Model")
		holder.Name = def.name
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		-- an invisible marker: the contact (pickups) or collector (dropoffs) stands here
		local pad = part(holder, {
			Name = def.name,
			Size = Vector3.new(16, 0.3, 16),
			Position = at + Vector3.new(0, 0.15, 0),
			Color = if isPickup then Palette.Pickup else Palette.Dropoff,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		pad:SetAttribute("District", def.district)
		CollectionService:AddTag(pad, if isPickup then Config.Tags.Pickup else Config.Tags.Dropoff)
		holder.Parent = points
		if isPickup then
			crateStack(points, at + Vector3.new(11, 0, 0), 3)
		end
	end
	flush(points, map)
end

-- Driveways: a short road from each lot or out-of-the-way building marked NeedsDriveway to the
-- nearest road, straight in at right angles, following the ground. Asphalt from paved lots,
-- dirt from yards and buildings in the woods. Trees and rocks in the way are cleared.
local DRIVEWAY_WIDTH = { asphalt = 16, dirt = 12 }

local NATURE_NAMES: { [string]: boolean } = {
	TreeRound = true,
	TreePine = true,
	TreeTall = true,
	Bush = true,
	RockA = true,
	RockB = true,
	RockC = true,
	GrassTuft = true,
	Trunk = true,
	Canopy = true,
	Rock = true,
}

local function buildDriveways(map: Instance)
	local roads: { BasePart } = {}
	for _, p in (map:FindFirstChild("Roads") :: Folder):GetChildren() do
		if p:IsA("BasePart") and p.Name == "Road" then
			table.insert(roads, p)
		end
	end
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	local function groundAt(x: number, z: number): number
		local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), terrainOnly)
		return if hit then hit.Position.Y else GROUND_Y
	end
	local folder = Instance.new("Folder")
	folder.Name = "Driveways"

	for _, target in map:GetDescendants() do
		if target:GetAttribute("NeedsDriveway") ~= true then
			continue
		end
		local cf: CFrame, size: Vector3, top: number, dirt: boolean
		if target:IsA("BasePart") then
			cf, size = target.CFrame, target.Size
			top = target.Position.Y + target.Size.Y / 2
			dirt = target:GetAttribute("Surface") == "dirt"
		elseif target:IsA("Model") then
			cf, size = target:GetBoundingBox()
			top = groundAt(cf.Position.X, cf.Position.Z) + 0.3
			dirt = true
		else
			continue
		end
		cf = CFrame.new(cf.Position) * CFrame.fromEulerAnglesYXZ(0, select(2, cf:ToEulerAnglesYXZ()), 0)
		local function nearestOnRect(point: Vector3): Vector3
			local l = cf:PointToObjectSpace(point)
			return cf:PointToWorldSpace(Vector3.new(math.clamp(l.X, -size.X / 2, size.X / 2), 0, math.clamp(l.Z, -size.Z / 2, size.Z / 2)))
		end
		-- the nearest road (a little in favor of points level with the middle of the lot)
		local best, bestRoad, bestFoot = math.huge, nil :: BasePart?, Vector3.zero
		local nearest = math.huge
		for _, road in roads do
			-- (a road part runs a quarter of its width past each junction; only go for the part
			-- that shows)
			local half = road.Size.Z / 2 - road.Size.X / 4
			for t = -half, half, 6 do
				local p = road.CFrame:PointToWorldSpace(Vector3.new(0, 0, t))
				local q = nearestOnRect(p)
				local gap = Vector3.new(p.X - q.X, 0, p.Z - q.Z).Magnitude - road.Size.X / 2
				local score = gap + 0.05 * Vector3.new(p.X - cf.Position.X, 0, p.Z - cf.Position.Z).Magnitude
				nearest = math.min(nearest, gap)
				if score < best and gap > -1 then
					best, bestRoad, bestFoot = score, road, p
				end
			end
		end
		-- already on a road
		if not bestRoad or nearest < 2 then
			continue
		end
		local road = bestRoad :: BasePart
		-- straight in: from the lot's nearest point to the foot of the perpendicular on the road
		local q = nearestOnRect(bestFoot)
		local local_ = road.CFrame:PointToObjectSpace(q)
		local shown = road.Size.Z / 2 - road.Size.X / 4
		local foot = road.CFrame:PointToWorldSpace(Vector3.new(0, 0, math.clamp(local_.Z, -shown, shown)))
		q = nearestOnRect(foot)
		local flat = Vector3.new(foot.X - q.X, 0, foot.Z - q.Z)
		local reach = flat.Magnitude - road.Size.X / 2
		if reach < 2 then
			continue
		end
		local dir = flat.Unit
		local kind = if dirt or road:GetAttribute("Surface") == "dirt" then "dirt" else "asphalt"
		local width = DRIVEWAY_WIDTH[kind]
		local roadTop = road.Position.Y + road.Size.Y / 2
		-- from just inside the lot to just under the road's edge, a little under both so their
		-- surfaces show where they overlap. One that meets the road at a junction (the foot was
		-- held back to the end of the road part) runs on under it to the middle of the road: the
		-- junction's asphalt doesn't fill the corners of its square, so stopping at the road's
		-- edge left a gap of grass
		local atJunction = math.abs(local_.Z) > shown
		local startDist, endDist = -1.5, reach + (if atJunction then road.Size.X / 2 else 3)
		local points: { Vector3 } = {}
		local steps = math.max(1, math.ceil((endDist - startDist) / 10))
		for i = 0, steps do
			local d = startDist + (endDist - startDist) * i / steps
			local at = q + dir * d
			local y
			if i == 0 then
				y = top - 0.04
			elseif i == steps then
				y = roadTop - 0.06
			else
				y = math.max(groundAt(at.X, at.Z) + 0.25, math.min(top, roadTop) - 0.06)
			end
			table.insert(points, Vector3.new(at.X, y, at.Z))
		end
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local length = (b - a).Magnitude
			local piece = part(folder, {
				Name = "Driveway",
				Size = Vector3.new(width, 1, length + 0.4),
				CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.5, 0),
				Color = if kind == "dirt" then Palette.Dirt else Palette.Asphalt,
				CastShadow = false,
			})
			piece:SetAttribute("Surface", kind)
		end
		-- clear trees, bushes and rocks off it
		local corridor = CFrame.lookAt(q + dir * (endDist / 2), q + dir * endDist)
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Include
		overlap.FilterDescendantsInstances = { map }
		for _, hit in workspace:GetPartBoundsInBox(corridor + Vector3.new(0, 10, 0), Vector3.new(width + 4, 24, endDist + 2), overlap) do
			local model = hit:FindFirstAncestorOfClass("Model")
			if model and NATURE_NAMES[model.Name] then
				model:Destroy()
			elseif NATURE_NAMES[hit.Name] and hit.Parent then
				hit:Destroy()
			end
		end
	end
	folder.Parent = map
end

-- The GPS draws the map from these: the place streams parts in and out, but plain values always
-- replicate. One Vector3Value per area part (Value = position) with Kind, Size and Yaw attributes.
local GPS_AREAS: { [string]: string } = {
	Grass = "land",
	Sidewalk = "block",
	Lawn = "park",
	Lot = "lot",
	MotelLot = "lot",
	Driveway = "lot",
	GasLot = "lot",
	RestStopLot = "lot",
	Runway = "lot",
	Quay = "quay",
	Pier = "pier",
}

local function buildGpsAreas(map: Instance)
	local areas = Instance.new("Folder")
	areas.Name = "GpsAreas"
	for _, d in map:GetDescendants() do
		local kind = d:IsA("BasePart") and GPS_AREAS[d.Name]
		if kind then
			local p = d :: BasePart
			local _, yaw, _ = p.CFrame:ToOrientation()
			local value = Instance.new("Vector3Value")
			value.Name = p.Name
			value.Value = p.Position
			value:SetAttribute("Kind", kind)
			value:SetAttribute("Size", Vector2.new(p.Size.X, p.Size.Z))
			value:SetAttribute("Yaw", yaw)
			value.Parent = areas
		end
	end
	-- the towns' names, for the map
	for _, city in { { "Syndicate City", Vector3.new(0, 0, -240) }, { "Pinehaven", PINEHAVEN_CENTER }, { "Joule Junction", JouleJunction.CENTER }, { "Timber Cove", TimberCove.CENTER }, { "Slackwater", Slackwater.CENTER } } do
		local label = Instance.new("Vector3Value")
		label.Name = city[1]
		label.Value = city[2]
		label:SetAttribute("Kind", "label")
		label:SetAttribute("Text", city[1])
		label.Parent = areas
	end
	areas.Parent = map
end

---------------------------------------------------------------------------------------------------
-- Security: cameras, the docks gate and shop and bank staff (v0.3)
---------------------------------------------------------------------------------------------------

-- Camera mounts: a gray pole with a bracket on top that looks at `target`. The bracket is tagged
-- Config.Tags.CameraMount; CameraService puts a camera on every Fixed one and moves a few roaming
-- cameras between the rest. `place` is how the police file names the spot. `base` is the pole's
-- foot; `height` defaults to 14.
type MountDef = { place: string, base: Vector3, target: Vector3, fixed: boolean, height: number? }

local function corner(x: number, z: number, offset: number, top: number): Vector3
	return Vector3.new(x - offset, top, z - offset)
end

local CAMERA_MOUNTS: { MountDef } = {
	-- fixed: the bank's porch, the gas station forecourt, three downtown junctions, the docks gate
	{ place = "Island Savings Bank", base = Vector3.new(-292, SIDEWALK_TOP, -114), target = Vector3.new(-281, 1, -80), fixed = true },
	{ place = "Gas Station", base = Vector3.new(-286, ROAD_TOP, 204), target = Vector3.new(-330, 1, 236), fixed = true },
	{ place = "Bank junction", base = corner(GRID_X[3], GRID_Z[3], 22, SIDEWALK_TOP), target = Vector3.new(GRID_X[3], 1, GRID_Z[3]), fixed = true },
	{ place = "Parking Lot B junction", base = corner(GRID_X[4], GRID_Z[2], 22, SIDEWALK_TOP), target = Vector3.new(GRID_X[4], 1, GRID_Z[2]), fixed = true },
	{ place = "East downtown junction", base = corner(GRID_X[6], GRID_Z[4], 22, SIDEWALK_TOP), target = Vector3.new(GRID_X[6], 1, GRID_Z[4]), fixed = true },
	{ place = "Docks gate", base = Vector3.new(3334, SIDEWALK_TOP + 9, -6), target = Vector3.new(IND_X[4], 1, -30), fixed = true, height = 2 },
	-- roaming cameras move between these
	{ place = "Park junction", base = corner(GRID_X[2], GRID_Z[2], 22, SIDEWALK_TOP), target = Vector3.new(GRID_X[2], 1, GRID_Z[2]), fixed = false },
	{ place = "North downtown junction", base = corner(GRID_X[5], GRID_Z[2], 22, SIDEWALK_TOP), target = Vector3.new(GRID_X[5], 1, GRID_Z[2]), fixed = false },
	{ place = "Police station junction", base = corner(GRID_X[3], GRID_Z[4], 22, SIDEWALK_TOP), target = Vector3.new(GRID_X[3], 1, GRID_Z[4]), fixed = false },
	{ place = "Motel junction", base = corner(GRID_X[5], GRID_Z[5], 22, SIDEWALK_TOP), target = Vector3.new(GRID_X[5], 1, GRID_Z[5]), fixed = false },
	{ place = "Highway by downtown", base = Vector3.new(-120, GROUND_Y, 452), target = Vector3.new(-160, 1, 420), fixed = false },
	{ place = "Harbor Road", base = Vector3.new(1040, GROUND_Y, -217), target = Vector3.new(1040, 1, -181), fixed = false },
	{ place = "Ridge Road", base = corner(0, -960, 22, SIDEWALK_TOP), target = Vector3.new(0, 1, -960), fixed = false },
	{ place = "Industrial crossroads", base = corner(IND_X[2], IND_Z[3], 30, GROUND_Y), target = Vector3.new(IND_X[2], 1, IND_Z[3]), fixed = false },
	{ place = "Warehouse road", base = corner(IND_X[3], IND_Z[4], 30, GROUND_Y), target = Vector3.new(IND_X[3], 1, IND_Z[4]), fixed = false },
}

-- People who watch the street from where they work (WitnessService puts an avatar on each).
local STAFF_SPOTS = {
	{ role = "Bank clerk", position = Vector3.new(-283, SIDEWALK_TOP, -96), facing = Vector3.new(-1, 0, 0) },
	{ role = "Gas station clerk", position = Vector3.new(-346, ROAD_TOP, 262), facing = Vector3.new(0, 0, -1) },
	{ role = "Newsstand vendor", position = Vector3.new(-24, SIDEWALK_TOP, -136), facing = Vector3.new(1, 0, -1) },
}

local function cameraMount(parent: Instance, def: MountDef)
	local height = def.height or 14
	local top = def.base + Vector3.new(0, height, 0)
	local gray = Color3.fromRGB(120, 124, 130)
	part(parent, {
		Name = "CameraPole",
		Size = Vector3.new(0.7, height, 0.7),
		Position = def.base + Vector3.new(0, height / 2, 0),
		Color = gray,
		CastShadow = false,
	})
	local look = Vector3.new(def.target.X, top.Y - 4, def.target.Z)
	local mount = part(parent, {
		Name = "CameraMount",
		Size = Vector3.new(1.2, 0.4, 1.2),
		CFrame = CFrame.lookAt(top, look),
		Color = gray,
		CanCollide = false,
		CastShadow = false,
	})
	mount:SetAttribute("Place", def.place)
	mount:SetAttribute("Fixed", def.fixed)
	CollectionService:AddTag(mount, Config.Tags.CameraMount)
end

-- The docks gate: a gatehouse on the quay beside the dock road with its barrier arm raised and a
-- sign, so trucks (and smugglers) pass a camera on the way to the piers.
local function docksGate(parent: Instance)
	local x, z = IND_X[4] + WIDE_WIDTH / 2 + 8, -6
	part(parent, {
		Name = "Gatehouse",
		Size = Vector3.new(8, 9, 10),
		Position = Vector3.new(x + 2, SIDEWALK_TOP + 4.5, z),
		Color = Palette.PoliceWhite,
	})
	part(parent, {
		Name = "GatehouseWindow",
		Size = Vector3.new(0.3, 3, 7),
		Position = Vector3.new(x - 2.1, SIDEWALK_TOP + 5.5, z),
		Color = Palette.Glass,
		Reflectance = 0.15,
	})
	part(parent, {
		Name = "GatehouseRoof",
		Size = Vector3.new(9, 0.8, 11),
		Position = Vector3.new(x + 2, SIDEWALK_TOP + 9.4, z),
		Color = Palette.Containers[1],
	})
	-- the barrier arm, raised (standing up, out of the way of traffic)
	part(parent, {
		Name = "BarrierPost",
		Size = Vector3.new(1.4, 3.5, 1.4),
		Position = Vector3.new(x - 3.5, SIDEWALK_TOP + 1.75, z + 7),
		Color = Palette.Sidewalk,
	})
	for i = 0, 5 do
		part(parent, {
			Name = "BarrierArm",
			Size = Vector3.new(0.5, 2, 0.5),
			Position = Vector3.new(x - 3.5, SIDEWALK_TOP + 4.5 + i * 2, z + 7),
			Color = if i % 2 == 0 then Color3.fromRGB(220, 40, 40) else Color3.fromRGB(240, 240, 240),
			CanCollide = false,
		})
	end
	local sign = part(parent, {
		Name = "GateSign",
		Size = Vector3.new(0.4, 3, 10),
		Position = Vector3.new(x - 2.3, SIDEWALK_TOP + 11.5, z),
		Color = Palette.PoliceNavy,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Left
	gui.CanvasSize = Vector2.new(400, 120)
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "PORT OF ENTRY · CCTV IN OPERATION"
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
end

-- Builds (or rebuilds) Workspace.Map.Security on its own, so it can be added to a map built
-- before v0.3 without rebuilding everything. It uses no random numbers, so the rest of the
-- layout is unaffected.
function MapBuilder.buildSecurity(): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local old = map:FindFirstChild("Security")
	if old then
		old:Destroy()
	end
	local security = Instance.new("Folder")
	security.Name = "Security"
	docksGate(security)
	for _, def in CAMERA_MOUNTS do
		cameraMount(security, def)
	end
	-- a newsstand for its vendor
	part(security, {
		Name = "Newsstand",
		Size = Vector3.new(5, 6, 4),
		Position = Vector3.new(-28.5, SIDEWALK_TOP + 3, -140.5),
		Color = Palette.Containers[2],
	})
	for _, spot in STAFF_SPOTS do
		local feet = spot.position + Vector3.new(0, 0.1, 0)
		local pad = part(security, {
			Name = spot.role,
			Size = Vector3.new(2, 0.2, 2),
			CFrame = CFrame.lookAt(feet, feet + spot.facing),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		pad:SetAttribute("Role", spot.role)
		CollectionService:AddTag(pad, Config.Tags.Staff)
	end
	security.Parent = map
	return `Security built: {#CAMERA_MOUNTS} camera mounts, {#STAFF_SPOTS} staff`
end

---------------------------------------------------------------------------------------------------
-- Services: fuel pumps and black-market vendors
---------------------------------------------------------------------------------------------------

-- Fuel pumps (tagged Config.Tags.FuelPump; VehicleService puts a Refuel prompt on each): under
-- the gas station canopy and at the highway rest stop. `facing` is the side the hose hangs. The
-- gas station already has pumps (its model, or the plain ones buildSouthStrip makes), so there
-- the tagged part is only an invisible marker on top of one (`hidden`).
local FUEL_PUMPS = {
	{ position = Vector3.new(-350, ROAD_TOP, 246), facing = Vector3.new(0, 0, -1), hidden = true },
	{ position = Vector3.new(-310, ROAD_TOP, 246), facing = Vector3.new(0, 0, -1), hidden = true },
	{ position = Vector3.new(-1972, ROAD_TOP, 585), facing = Vector3.new(0, 0, -1) },
	{ position = Vector3.new(-1928, ROAD_TOP, 585), facing = Vector3.new(0, 0, -1) },
}

-- Where black-market vendors wait to hand over what players order (tagged Config.Tags.Vendor,
-- named for the place). Their height is found by dropping a ray onto whatever is below.
local VENDOR_SPOTS = {
	{ name = "Alley off Sixth", position = Vector3.new(GRID_X[6] + 21, 0, -244), facing = Vector3.new(-1, 0, 0) },
	{ name = "Fish market", position = Vector3.new(IND_X[4] + WIDE_WIDTH / 2 + 12, 0, -150), facing = Vector3.new(-1, 0, 0) },
	{ name = "Scrapyard gate", position = Vector3.new(IND_X[1] + WIDE_WIDTH / 2 + 8, 0, -470), facing = Vector3.new(-1, 0, 0) },
	{ name = "Old Mill turnout", position = Vector3.new(-1573, 0, -364), facing = Vector3.new(0.316, 0, -0.949) },
}

local function fuelPump(parent: Instance, position: Vector3, facing: Vector3, hidden: boolean?)
	local base = CFrame.lookAt(position, position + facing)
	if hidden then
		local marker = part(parent, {
			Name = "FuelPump",
			Size = Vector3.new(3, 6, 2),
			CFrame = base * CFrame.new(0, 3, 0),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		CollectionService:AddTag(marker, Config.Tags.FuelPump)
		return
	end
	part(parent, {
		Name = "PumpIsland",
		Size = Vector3.new(6, 0.6, 3.4),
		CFrame = base * CFrame.new(0, 0.3, 0),
		Color = Palette.Sidewalk,
	})
	local pump = part(parent, {
		Name = "FuelPump",
		Size = Vector3.new(2.6, 5.6, 1.6),
		CFrame = base * CFrame.new(0, 3.4, 0),
		Color = Color3.fromRGB(205, 52, 48),
	})
	part(parent, {
		Name = "PumpScreen",
		Size = Vector3.new(1.8, 1.2, 0.1),
		CFrame = base * CFrame.new(0, 4.6, -0.82),
		Color = Color3.fromRGB(30, 34, 40),
		CastShadow = false,
	})
	part(parent, {
		Name = "PumpHose",
		Size = Vector3.new(0.3, 2.4, 0.3),
		CFrame = base * CFrame.new(1.1, 2.6, -0.95),
		Color = Color3.fromRGB(30, 30, 30),
		CanCollide = false,
	})
	CollectionService:AddTag(pump, Config.Tags.FuelPump)
end

-- Builds (or rebuilds) Workspace.Map.Services: the fuel pumps and the vendors' spots. Like
-- buildSecurity, it can run on its own on an existing map and uses no random numbers.
function MapBuilder.buildServices(): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local old = map:FindFirstChild("Services")
	if old then
		old:Destroy()
	end
	local services = Instance.new("Folder")
	services.Name = "Services"
	for _, def in FUEL_PUMPS do
		fuelPump(services, def.position, def.facing, def.hidden)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map, workspace.Terrain }
	for _, def in VENDOR_SPOTS do
		local hit = workspace:Raycast(Vector3.new(def.position.X, 300, def.position.Z), Vector3.new(0, -400, 0), params)
		local feet = Vector3.new(def.position.X, (if hit then hit.Position.Y else GROUND_Y) + 0.1, def.position.Z)
		-- persistent, so the phone can always find it
		local holder = Instance.new("Model")
		holder.Name = def.name
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		local spot = part(holder, {
			Name = def.name,
			Size = Vector3.new(2, 0.2, 2),
			CFrame = CFrame.lookAt(feet, feet + def.facing),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		CollectionService:AddTag(spot, Config.Tags.Vendor)
		holder.Parent = services
	end
	services.Parent = map
	if GasStations.ready({ buildingTemplate = buildingTemplate }) then
		-- (the stations bring their own pumps)
		for _, d in services:GetChildren() do
			if string.sub(d.Name, 1, 4) == "Pump" or d.Name == "FuelPump" then
				d:Destroy()
			end
		end
	end
	return `Services built: {#FUEL_PUMPS} pumps, {#VENDOR_SPOTS} vendors`
end

-- The interview rooms and the crash pads' doors: Tools.MapRooms.
function MapBuilder.buildInterview(): string
	return MapRooms.buildInterview(part)
end

function MapBuilder.buildCrashPads(): string
	return MapRooms.buildCrashPads(part)
end

-- The hideouts' doors, the cabins in the woods and the small stashes: Tools.HideoutLots.
function MapBuilder.buildHideouts(): string
	return HideoutLots.build()
end

---------------------------------------------------------------------------------------------------
-- Pinehaven, the second city
---------------------------------------------------------------------------------------------------

-- Everything below is built in Pinehaven's own frame (x across, z down its grid, the origin at
-- its center), inside one model that's then turned and moved into place. Its blocks are lower
-- and smaller than downtown's.

-- A sign: a panel with white text on both faces.
local function signBoard(parent: Instance, name: string, cf: CFrame, size: Vector3, color: Color3, text: string)
	local board = part(parent, { Name = name, Size = size, CFrame = cf, Color = color })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.CanvasSize = Vector2.new(size.X * 20, size.Y * 20)
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = text
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = gui
	end
	return board
end

-- A prompt players use to open something (the dealership's panel, the garage's).
local function counter(parent: Instance, name: string, tag: string, position: Vector3, action: string, color: Color3): BasePart
	local pad = part(parent, {
		Name = name,
		Size = Vector3.new(8, 0.3, 8),
		Position = position + Vector3.new(0, 0.15, 0),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.6,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	CollectionService:AddTag(pad, tag)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	return pad
end

-- A town block: two rows of two low shops and houses round a sidewalk, each on a lot with room to
-- spare, and a strip of trees down the middle. (v0.9 The sizes passed to `building` only pick the
-- mesh: they stand at full size, so the awnings and doors are the right height for people.)
local TOWN_LOTS = { Vector3.new(30, 22, 30), Vector3.new(44, 30, 44), Vector3.new(30, 34, 30), Vector3.new(30, 22, 30), Vector3.new(30, 14, 30) }

-- Grass with trees down its length (along Z).
local function treeStrip(parent: Instance, at: Vector3, sx: number, sz: number, every: number)
	part(parent, { Name = "Lawn", Size = Vector3.new(sx, 0.4, sz), Position = at + Vector3.new(0, 0.2, 0), Color = Palette.Grass, CastShadow = false }):SetAttribute("Surface", "grass")
	local count = math.max(1, math.floor(sz / every))
	for i = 1, count do
		tree(parent, at + Vector3.new(0, 0.3, (i - (count + 1) / 2) * sz / count), rng:NextNumber(0.55, 0.75))
	end
end

local function townBlock(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local lotW, lotD = (sx - 12) / 2, (sz - 12) / 2
	local first = rng:NextInteger(1, #TOWN_LOTS)
	for i = 0, 3 do
		local ix, iz = i % 2, math.floor(i / 2)
		-- (never the same kind next door)
		local size = TOWN_LOTS[(first + i * 2) % #TOWN_LOTS + 1]
		local at = Vector3.new(cx + (ix - 0.5) * (lotW + 6), SIDEWALK_TOP, cz + (iz - 0.5) * lotD)
		building(parent, at, size, pick(Palette.Buildings), Vector3.new(0, 0, if iz == 0 then -1 else 1), Vector2.new(lotW, lotD))
	end
	treeStrip(parent, Vector3.new(cx, SIDEWALK_TOP, cz), 9, sz - 44, 36)
end

-- The police station on the north half of the double block, its sign to the street, and the
-- jail behind it: a walled yard with a cell block and a watchtower.
local function pinehavenPolice(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx = (x0 + x1) / 2
	local front = z0 + STREET_WIDTH / 2
	local template = buildingTemplate("PoliceStation")
	local station: Model
	local sign: BasePart?
	if template then
		station = placeTemplate(parent, template, Vector3.new(cx, SIDEWALK_TOP, front + 44), Vector3.new(0, 0, -1), nil, "PinehavenPolice")
		-- on its half of the block, clear of the streets and the jail behind
		fitFootprint(station, Vector2.new(sx - 8, 80))
		sign = station:FindFirstChild("Sign") :: BasePart?
	else
		station = Instance.new("Model")
		station.Name = "PinehavenPolice"
		part(station, {
			Name = "Body",
			Size = Vector3.new(sx - 24, 26, 46),
			Position = Vector3.new(cx, SIDEWALK_TOP + 13, front + 34),
			Color = Palette.PoliceWhite,
		})
		part(station, {
			Name = "Stripe",
			Size = Vector3.new(sx - 23.6, 4, 46.4),
			Position = Vector3.new(cx, SIDEWALK_TOP + 18, front + 34),
			Color = Palette.PoliceNavy,
		})
		sign = part(station, {
			Name = "Sign",
			Size = Vector3.new(30, 5, 0.6),
			Position = Vector3.new(cx, SIDEWALK_TOP + 23, front + 10.6),
			Color = Palette.PoliceNavy,
		})
		station.Parent = parent
	end
	if sign then
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.CanvasSize = Vector2.new(600, 100)
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "PINEHAVEN SHERIFF"
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = gui
	end

	-- (v0.10 the jail that stood behind is Ironhold's now: Tools/Justice) its grounds stay
	local jz0, jz1 = front + 122, front + 270
	-- the grounds: trees down both sides, a lawn behind, and an open forecourt between the two
	for _, side in { -1, 1 } do
		treeStrip(parent, Vector3.new(cx + side * (sx / 2 - 11), SIDEWALK_TOP, (jz0 + jz1) / 2), 14, jz1 - jz0, 40)
	end
	local back = (jz1 + 16 + z1 - STREET_WIDTH / 2 - 6) / 2
	treeStrip(parent, Vector3.new(cx, SIDEWALK_TOP, back), sx - 24, z1 - STREET_WIDTH / 2 - jz1 - 22, 60)
	for _, side in { -1, 1 } do
		lampPost(parent, Vector3.new(cx + side * 48, SIDEWALK_TOP, jz0 - 10), 14, Color3.fromRGB(255, 244, 214))
	end
end

-- A parked car for show (not drivable), its front to the frame's -Z, its wheels on the frame's
-- floor: the real car mesh (Assets.Vehicles) when it's imported, with an invisible box so it
-- still blocks; otherwise a body, a glass cabin and four wheels.
local function displayCar(parent: Instance, cf: CFrame, color: Color3, vehicleType: string?)
	local kind = vehicleType or "Sedan"
	local assets = ServerStorage:FindFirstChild("Assets")
	if assets and assets:FindFirstChild("Vehicles") and assets.Vehicles:FindFirstChild(kind) then
		local car = ParkedCars.make(kind, cf, color)
		local tuning = Config.Vehicles.Types[kind]
		if tuning then
			part(car, {
				Name = "Blocker",
				Size = tuning.Size + Vector3.new(0, tuning.CabinHeight or 0, 0),
				CFrame = car:GetPivot() * CFrame.new(0, (tuning.CabinHeight or 0) / 2, 0),
				Transparency = 1,
				CastShadow = false,
			})
		end
		car.Parent = parent
		return
	end
	local car = Instance.new("Model")
	car.Name = "DisplayCar"
	part(car, { Name = "Body", Size = Vector3.new(6.6, 2.4, 13), CFrame = cf * CFrame.new(0, 2.3, 0), Color = color })
	part(car, { Name = "Cabin", Size = Vector3.new(6, 2.2, 6.6), CFrame = cf * CFrame.new(0, 4.6, 0.6), Color = Palette.Glass, Reflectance = 0.2 })
	part(car, { Name = "Roof", Size = Vector3.new(6.2, 0.4, 5.6), CFrame = cf * CFrame.new(0, 5.9, 0.8), Color = color })
	for _, x in { -3.3, 3.3 } do
		for _, z in { -4.2, 4.2 } do
			part(car, {
				Name = "Wheel",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.2, 2.6, 2.6),
				CFrame = cf * CFrame.new(x, 1.3, z),
				Color = Color3.fromRGB(28, 28, 30),
			})
		end
	end
	for _, x in { -2.4, 2.4 } do
		part(car, { Name = "Headlight", Size = Vector3.new(1.4, 0.6, 0.2), CFrame = cf * CFrame.new(x, 2.8, -6.55), Color = Color3.fromRGB(255, 248, 220), Material = Enum.Material.Neon })
		part(car, { Name = "Taillight", Size = Vector3.new(1.4, 0.6, 0.2), CFrame = cf * CFrame.new(x, 2.8, 6.55), Color = Color3.fromRGB(200, 30, 30), Material = Enum.Material.Neon })
	end
	car.Parent = parent
end

-- Pinehaven Motors: a glass showroom on the street with two cars on turntables inside, its counter
-- at the door, and a lot behind with two bays where bought cars can be taken out, flags on poles
-- along its sides, a car for sale at each side and lamps for the evening.
local function dealership(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local front = z0 + STREET_WIDTH / 2
	local showroom = Instance.new("Model")
	showroom.Name = "PinehavenMotors"
	local half = 37 -- (the mesh is one size)
	-- the showroom mesh (art/blender/buildings.py): glass box, red fascia, canopy, turntables
	local showroomTemplate = buildingTemplate("Showroom")
	if showroomTemplate then
		-- (v0.6 4 studs further back than the graybox: its corner reached the curve)
		local look = placeTemplate(showroom, showroomTemplate, Vector3.new(cx, SIDEWALK_TOP, front + 28), Vector3.new(0, 0, -1), nil, "ShowroomBuilding")
		lookOnly(look)
		local glass = look:FindFirstChild("Windows") :: BasePart?
		if glass then
			glass.Transparency = 0.55
			-- (the camera goes through see-through glass: unseen panes just inside stop it)
			local mid = Vector3.new(cx, SIDEWALK_TOP + 7, front + 28)
			for _, pane in { { 0, -15.4, 73, 0.2 }, { -36.5, 0, 0.2, 31 }, { 36.5, 0, 0.2, 31 } } do
				Meshes.unseen(part(showroom, { Name = "CameraPane", Size = Vector3.new(pane[3], 13, pane[4]), Position = mid + Vector3.new(pane[1], 0, pane[2]) }))
			end
		end
		local face = look:FindFirstChild("Face") :: BasePart?
		if face then
			letterSign(face, Enum.NormalId.Front, Vector2.new(600, 30), "PINEHAVEN MOTORS", Enum.Font.GothamBlack, Color3.new(1, 1, 1))
		end
		-- the floor you walk on, under the mesh's
		part(showroom, {
			Name = "ShowroomFloor",
			Size = Vector3.new(74, 0.4, 32),
			Position = Vector3.new(cx, SIDEWALK_TOP + 0.2, front + 28),
			Transparency = 1,
		})
		Interiors.showroom(showroom, CFrame.new(cx, SIDEWALK_TOP, front + 28), {
			name = "PINEHAVEN MOTORS",
			color = Color3.fromRGB(176, 40, 46),
			accent = Color3.fromRGB(240, 236, 228),
			letter = function(board: BasePart, words: string, color: Color3)
				letterSign(board, Enum.NormalId.Front, Vector2.new(480, 52), words, Enum.Font.GothamBlack, color, 0.3)
			end,
		})
		-- the turntables' tops are 0.75 up
		for i, x in { -half / 2, half / 2 } do
			local at = Vector3.new(cx + x, SIDEWALK_TOP + 0.75, front + 29)
			displayCar(showroom, CFrame.new(at) * CFrame.Angles(0, math.rad(if i == 1 then 30 else -30), 0), Palette.CarColors[i * 3], if i == 1 then "Sedan" else "Van")
		end
	end
	if not showroomTemplate then
	part(showroom, {
		Name = "ShowroomFloor",
		Size = Vector3.new(sx - 20, 0.4, 32),
		Position = Vector3.new(cx, SIDEWALK_TOP + 0.2, front + 24),
		Color = Color3.fromRGB(210, 214, 220),
	})
	part(showroom, {
		Name = "ShowroomGlass",
		Size = Vector3.new(sx - 20, 14, 32),
		Position = Vector3.new(cx, SIDEWALK_TOP + 7.4, front + 24),
		Color = Palette.Glass,
		Transparency = 0.55,
		Reflectance = 0.15,
		CanCollide = false,
	})
	part(showroom, {
		Name = "ShowroomRoof",
		Size = Vector3.new(sx - 16, 1.2, 36),
		Position = Vector3.new(cx, SIDEWALK_TOP + 15, front + 24),
		Color = Color3.fromRGB(40, 44, 54),
	})
	signBoard(showroom, "MotorsSign", CFrame.new(cx, SIDEWALK_TOP + 19, front + 8), Vector3.new(40, 5, 0.6), Color3.fromRGB(176, 40, 46), "PINEHAVEN MOTORS")
	-- a red band under the roof, and the glass framed: corner posts and mullions along the front
	local red = Color3.fromRGB(176, 40, 46)
	part(showroom, {
		Name = "Fascia",
		Size = Vector3.new(sx - 19, 1.4, 33),
		Position = Vector3.new(cx, SIDEWALK_TOP + 13.9, front + 24),
		Color = red,
	})
	for _, x in { -half, -half / 2, 0, half / 2, half } do
		for _, z in { front + 8, front + 40 } do
			part(showroom, {
				Name = "Mullion",
				Size = Vector3.new(0.6, 14, 0.6),
				Position = Vector3.new(cx + x, SIDEWALK_TOP + 7.4, z),
				Color = Color3.fromRGB(40, 44, 54),
			})
		end
	end
	-- two cars on turntables behind the glass, angled to the street
	for i, x in { -half / 2, half / 2 } do
		local at = Vector3.new(cx + x, SIDEWALK_TOP + 0.4, front + 25)
		part(showroom, {
			Name = "Turntable",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 17, 17),
			CFrame = CFrame.new(at + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(180, 184, 192),
			Material = Enum.Material.Metal,
		})
		displayCar(showroom, CFrame.new(at + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, math.rad(if i == 1 then 30 else -30), 0), Palette.CarColors[i * 3])
	end
	end
	showroom.Parent = parent
	counter(parent, "Pinehaven Motors", Config.Tags.Dealer, Vector3.new(cx, SIDEWALK_TOP, front + if showroomTemplate then 8 else 4), "Showroom", Color3.fromRGB(110, 220, 130))
	-- the lot out back, with a bay for each kind of car
	local lot = part(parent, {
		Name = "Lot",
		Size = Vector3.new(sx - 10, 0.2, sz - 54),
		Position = Vector3.new(cx, SIDEWALK_TOP + 0.1, cz + 22),
		Color = Palette.AsphaltLight,
		CastShadow = false,
	})
	lot:SetAttribute("Surface", "paved")
	for i, vehicleType in { "Sedan", "Van" } do
		local x = cx + (i - 1.5) * 30
		local pad = part(parent, {
			Name = `{vehicleType}Spawn`,
			Size = Vector3.new(12, 0.2, 20),
			Position = Vector3.new(x, SIDEWALK_TOP + 0.25, cz + 24),
			Color = Palette.CarSpawn,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		pad:SetAttribute("VehicleType", vehicleType)
		pad:SetAttribute("Lot", "Pinehaven Motors")
		CollectionService:AddTag(pad, Config.Tags.CarSpawn)
		for _, side in { -1, 1 } do
			part(parent, {
				Name = "BayLine",
				Size = Vector3.new(0.5, 0.06, 21),
				Position = Vector3.new(x + side * 7, SIDEWALK_TOP + 0.23, cz + 24.5),
				Color = Palette.LineWhite,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			})
		end
	end
	-- the lot's dressing: a car for sale either side of the bays (clear of them), flag poles down
	-- both sides in the showroom's red and white, and a lamp at each back corner
	local lotHalf = (sx - 10) / 2
	for i, side in { -1, 1 } do
		local frame = CFrame.new(cx + side * (lotHalf - 9), SIDEWALK_TOP + 0.2, cz + 24) * CFrame.Angles(0, math.rad(side * 12), 0)
		displayCar(parent, frame, Palette.CarColors[i * 2 + 2], if i == 1 then "Sedan" else "Van")
		-- a price card propped on the dashboard
		part(parent, {
			Name = "PriceBoard",
			Size = Vector3.new(3, 1.6, 0.2),
			CFrame = frame * CFrame.new(0, 4.2, -3.1) * CFrame.Angles(math.rad(-20), 0, 0),
			Color = Color3.fromRGB(255, 214, 64),
		})
	end
	for _, side in { -1, 1 } do
		for k = 0, 3 do
			local base = Vector3.new(cx + side * (lotHalf - 1.5), SIDEWALK_TOP, cz + 4 + k * 11)
			part(parent, { Name = "FlagPole", Size = Vector3.new(0.4, 12, 0.4), Position = base + Vector3.new(0, 6, 0), Color = Palette.LineWhite })
			part(parent, {
				Name = "Flag",
				Size = Vector3.new(0.1, 2.4, 3.6),
				Position = base + Vector3.new(0, 10.6, 1.9),
				Color = if k % 2 == 0 then red else Palette.LineWhite,
				CanCollide = false,
				CastShadow = false,
			})
		end
	end
	for _, side in { -1, 1 } do
		lampPost(parent, Vector3.new(cx + side * (lotHalf - 2), SIDEWALK_TOP, cz + 22 + (sz - 54) / 2 - 1), 14, Color3.fromRGB(255, 244, 214))
	end
end

-- The back-lot garage: a scruffy workshop with its door to the edge of town, where the illegal
-- mods are fitted. No sign that says so.
local function chopShop(parent: Instance, x0: number, z0: number, x1: number, z1: number, name: string?)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	treeStrip(parent, Vector3.new(cx - sx / 2 + 12, SIDEWALK_TOP, cz), 14, sz - 20, 40)
	sz = 94 -- (the garage mesh is one size; its yard keeps to it)
	local garage = Instance.new("Model")
	garage.Name = "BackLotGarage"
	local depth = 40
	local bx = cx - 4
	-- the garage mesh (art/blender/buildings.py) draws the shed, lean-to, sign, lift and yard
	-- clutter; the Body box stays as its collision
	local garageTemplate = buildingTemplate("AutoRepair")
	local meshed = garageTemplate ~= nil
	if garageTemplate then
		local look = placeTemplate(garage, garageTemplate, Vector3.new(bx, SIDEWALK_TOP, cz), Vector3.new(1, 0, 0), nil, "GarageBuilding")
		lookOnly(look)
		local face = look:FindFirstChild("Face") :: BasePart?
		if face then
			letterSign(face, Enum.NormalId.Front, Vector2.new(440, 64), "AUTO REPAIR", Enum.Font.GothamBlack, Color3.fromRGB(255, 214, 92))
		end
	end
	part(garage, {
		Name = "Body",
		Size = Vector3.new(depth, 16, sz - 30),
		Position = Vector3.new(bx, SIDEWALK_TOP + 8, cz),
		Color = Color3.fromRGB(122, 108, 92),
		Material = Enum.Material.CorrodedMetal,
		Transparency = if meshed then 1 else 0,
	})
	if not meshed then
	part(garage, {
		Name = "RollDoor",
		Size = Vector3.new(0.4, 11, 22),
		Position = Vector3.new(bx + depth / 2 + 0.2, SIDEWALK_TOP + 5.5, cz),
		Color = Color3.fromRGB(150, 150, 140),
		Material = Enum.Material.DiamondPlate,
	})
	-- hung from the front edge of the lean-to (below), where the street can see it
	signBoard(
		garage,
		"GarageSign",
		CFrame.new(bx + depth / 2 + 13.8, SIDEWALK_TOP + 11.1, cz) * CFrame.Angles(0, math.rad(90), math.rad(-3)),
		Vector3.new(22, 3.5, 0.4),
		Color3.fromRGB(46, 46, 50),
		"AUTO REPAIR"
	)
	end
	garage.Parent = parent
	counter(parent, name or "Back-lot garage", Config.Tags.ChopShop, Vector3.new(bx + depth / 2 + 7, SIDEWALK_TOP, cz), "Garage", Color3.fromRGB(255, 120, 70))
	-- oil stains out front
	for i = -1, 1 do
		part(parent, {
			Name = "OilStain",
			Size = Vector3.new(6, 0.05, 4),
			CFrame = CFrame.new(bx + depth / 2 + 10 + i * 3, SIDEWALK_TOP + 0.03, cz + i * 9) * CFrame.Angles(0, i * 0.7, 0),
			Color = Color3.fromRGB(30, 30, 34),
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end

	-- the yard in front of the doors: a patched concrete apron under a corrugated lean-to, a car
	-- up on a two-post lift, stacks of old tires and oil drums by the wall, a workbench, and lamps
	-- over the doors for working late
	local wall = bx + depth / 2
	local apron = part(parent, {
		Name = "Apron",
		Size = Vector3.new(30, 0.2, sz - 26),
		Position = Vector3.new(wall + 15, SIDEWALK_TOP + 0.1, cz),
		Color = Color3.fromRGB(150, 148, 142),
		CastShadow = false,
	})
	apron:SetAttribute("Surface", "paved")
	if not meshed then
	part(garage, {
		Name = "LeanTo",
		Size = Vector3.new(14, 0.4, sz - 34),
		CFrame = CFrame.new(wall + 6.6, SIDEWALK_TOP + 14.3, cz) * CFrame.Angles(0, 0, math.rad(-12)),
		Color = Color3.fromRGB(96, 104, 98),
		Material = Enum.Material.CorrodedMetal,
	})
	for _, z in { cz - (sz - 36) / 2, cz + (sz - 36) / 2 } do
		part(garage, { Name = "LeanToPost", Size = Vector3.new(0.6, 12.8, 0.6), Position = Vector3.new(wall + 13, SIDEWALK_TOP + 6.4, z), Color = Palette.Roof })
	end
	-- a second, smaller bay door, and a vent box and pipe on the roof
	part(garage, {
		Name = "SideDoor",
		Size = Vector3.new(0.4, 8, 5),
		Position = Vector3.new(wall + 0.2, SIDEWALK_TOP + 4, cz + 20),
		Color = Color3.fromRGB(70, 80, 90),
	})
	part(garage, { Name = "RoofVent", Size = Vector3.new(6, 3, 6), Position = Vector3.new(bx - 6, SIDEWALK_TOP + 17.5, cz - 12), Color = Color3.fromRGB(150, 152, 156), Material = Enum.Material.Metal })
	part(garage, {
		Name = "Chimney",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(8, 1.6, 1.6),
		CFrame = CFrame.new(bx - 12, SIDEWALK_TOP + 20, cz + 14) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(70, 66, 62),
		Material = Enum.Material.CorrodedMetal,
	})
	-- the lift: two yellow posts, arms under a raised car
	local liftZ = cz - 20
	for _, z in { liftZ - 7.5, liftZ + 7.5 } do
		part(parent, { Name = "LiftPost", Size = Vector3.new(1.2, 11, 1.2), Position = Vector3.new(wall + 15, SIDEWALK_TOP + 5.5, z), Color = Color3.fromRGB(240, 196, 40) })
	end
	part(parent, { Name = "LiftArm", Size = Vector3.new(8, 0.5, 15), Position = Vector3.new(wall + 15, SIDEWALK_TOP + 5.25, liftZ), Color = Color3.fromRGB(70, 70, 76), Material = Enum.Material.DiamondPlate })
	displayCar(parent, CFrame.new(wall + 15, SIDEWALK_TOP + 5.5, liftZ) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(110, 120, 128))
	-- tires in stacks of four, and oil drums
	for s, at in { Vector2.new(wall + 4, cz + 26), Vector2.new(wall + 8.5, cz + 27), Vector2.new(wall + 4, cz + 30.5) } do
		for k = 0, (if s == 3 then 1 else 3) do
			part(parent, {
				Name = "Tire",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.4, 4, 4),
				CFrame = CFrame.new(at.X, SIDEWALK_TOP + 0.7 + k * 1.4, at.Y) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(26, 26, 28),
			})
		end
	end
	for k, color in { Color3.fromRGB(176, 52, 44), Color3.fromRGB(44, 82, 150), Color3.fromRGB(176, 52, 44) } do
		part(parent, {
			Name = "OilDrum",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3.6, 2.4, 2.4),
			CFrame = CFrame.new(wall + 2, SIDEWALK_TOP + 1.8, cz - 30 + k * 2.6) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = Enum.Material.Metal,
		})
	end
	part(parent, { Name = "Workbench", Size = Vector3.new(2.6, 3.2, 8), Position = Vector3.new(wall + 1.8, SIDEWALK_TOP + 1.6, cz - 16), Color = Color3.fromRGB(120, 86, 56), Material = Enum.Material.Wood })
	part(parent, { Name = "Toolbox", Size = Vector3.new(2, 1.2, 3), Position = Vector3.new(wall + 1.8, SIDEWALK_TOP + 3.8, cz - 18), Color = Color3.fromRGB(190, 40, 40) })
	end
	if meshed then
		-- a real car up on the mesh's lift (its arms are 5.5 up)
		displayCar(parent, CFrame.new(wall + 15, SIDEWALK_TOP + 5.5, cz - 20) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(110, 120, 128), "Sedan")
	end
	-- work lamps over the big door
	for _, z in { cz - 13, cz + 13 } do
		local lamp = part(garage, {
			Name = "WorkLamp",
			Size = Vector3.new(1.6, 1, 2.2),
			Position = Vector3.new(wall + 1, SIDEWALK_TOP + 12.2, z),
			Color = Color3.fromRGB(255, 236, 190),
			Material = Enum.Material.Neon,
		})
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Range = 28
		light.Angle = 80
		light.Brightness = 3
		light.Color = Color3.fromRGB(255, 226, 180)
		light.Enabled = false
		light.Parent = lamp
		CollectionService:AddTag(lamp, "StreetLight")
	end
	local _ = sx
end

-- The gas station's corner of town: the grocery and (PinehavenDetail) the diner stand side by side
-- along the north edge, fronts to the south; the pumps are in front of the grocery and the diner's
-- parking in front of it, with a planted edge along the south street and a way in on three sides.
-- GasStations swaps the pumps and canopy for its own.
local function pinehavenGas(parent: Instance, x0: number, z0: number, x1: number, z1: number)
	local sx, sz = blockBase(parent, x0, z0, x1, z1)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local top = SIDEWALK_TOP + 0.2
	local lot = part(parent, {
		Name = "GasLot",
		Size = Vector3.new(sx - 6, 0.2, sz - 6),
		Position = Vector3.new(cx, SIDEWALK_TOP + 0.1, cz),
		Color = Palette.AsphaltLight,
		CastShadow = false,
	})
	lot:SetAttribute("Surface", "paved")
	local px, pz = cx - 27, cz + 16
	for _, dx in { -18, 18 } do
		fuelPump(parent, Vector3.new(px + dx, top, pz), Vector3.new(0, 0, 1))
	end
	part(parent, {
		Name = "Canopy",
		Size = Vector3.new(56, 1.6, 26),
		Position = Vector3.new(px, SIDEWALK_TOP + 16, pz),
		Color = Palette.PoliceWhite,
	})
	for _, dx in { -24, 24 } do
		part(parent, {
			Name = "Pillar",
			Size = Vector3.new(1.6, 15, 1.6),
			Position = Vector3.new(px + dx, SIDEWALK_TOP + 7.5, pz),
			Color = Palette.Sidewalk,
		})
	end
	canopyGlow(parent, CFrame.new(px, SIDEWALK_TOP + 15.2, pz), Vector2.new(56, 26), true)
	local shop = building(parent, Vector3.new(cx - 36, SIDEWALK_TOP, cz - 53), Vector3.new(34, 12, 20), Palette.Buildings[2], Vector3.new(0, 0, 1), Vector2.new(sx - 12, 34))
	nightWindows(shop, true)
	darkShop(shop)
	doorLight(parent, Vector3.new(cx - 36, SIDEWALK_TOP + 8.6, cz - 36))
	-- the ways in: the asphalt runs out over the sidewalk, with a ramp down to the street
	local STONE = Palette.AsphaltLight
	for _, way in { { cx - 8, z1 - STREET_WIDTH / 2, 0, 28 }, { x0 + STREET_WIDTH / 2, cz - 16, -90, 24 }, { x1 - STREET_WIDTH / 2, cz + 6, 90, 28 } } do
		local frame = CFrame.new(way[1], 0, way[2]) * CFrame.Angles(0, math.rad(way[3]), 0) -- +Z is out
		part(parent, { Name = "Apron", Size = Vector3.new(way[4], 0.24, 3.4), CFrame = frame * CFrame.new(0, top - 0.12, -1.7), Color = STONE, CastShadow = false })
		local ramp = Instance.new("WedgePart")
		ramp.Name = "Apron"
		ramp.Anchored = true
		ramp.Material = Enum.Material.SmoothPlastic
		ramp.Size = Vector3.new(way[4], top - ROAD_TOP, 4)
		-- (a wedge rises toward its own +Z)
		ramp.CFrame = frame * CFrame.new(0, (top + ROAD_TOP) / 2, 2) * CFrame.Angles(0, math.pi, 0)
		ramp.Color = STONE
		ramp.CastShadow = false
		ramp.Parent = parent
	end
	-- the planted edge
	for _, bed in { { cx - 61, cx - 26 }, { cx + 10, cx + 58 } } do
		local x, long = (bed[1] + bed[2]) / 2, bed[2] - bed[1]
		part(parent, { Name = "PlanterCurb", Size = Vector3.new(long, 0.9, 6), Position = Vector3.new(x, top + 0.45, cz + 69), Color = Palette.Curb })
		part(parent, { Name = "PlanterSoil", Size = Vector3.new(long - 1.4, 0.2, 4.6), Position = Vector3.new(x, top + 0.95, cz + 69), Color = Palette.Trunk, CastShadow = false })
		local count = math.floor(long / 8)
		for i = 1, count do
			smallProp(parent, "Bush", Vector3.new(bed[1] + (i - 0.5) / count * long, top + 1, cz + 69), 0.6)
		end
	end
end

-- Builds Pinehaven into the map. Runs after the woods and before the driveways; uses its own
-- random numbers (and puts the map's back), so nothing else in the layout moves.
local function buildPinehaven(map: Instance)
	-- the woods it's built in: every tree, bush, rock and grass tuft in the town or on its roads
	-- out goes. Found by where they stand rather than by a spatial query: grass tufts can't be
	-- queried.
	local lateEdges = {}
	for _, edge in edges do
		if edge.late then
			table.insert(lateEdges, edge)
		end
	end
	local function inTheWay(p: Vector3, margin: number?): boolean
		local m = margin or 0
		local l = PINEHAVEN_FRAME:PointToObjectSpace(Vector3.new(p.X, 0, p.Z))
		if math.abs(l.X) <= PH_X[#PH_X] + 60 + m and math.abs(l.Z) <= PH_Z[#PH_Z] + 60 + m then
			return true
		end
		-- (v0.7) the same goes for the city's new blocks and Joule Junction
		for _, r in { CityBlocks.GROUND, CityBlocks.NORTH, JouleJunction.GROUND, JouleJunction.HEIGHTS, Airfield.GROUND, TimberCove.GROUND, Farmstead.GROUND, Justice.GROUND, PinehavenDetail.GROUND } do
			if p.X > r[1] - m and p.X < r[3] + m and p.Z > r[2] - m and p.Z < r[4] + m then
				return true
			end
		end
		for _, edge in lateEdges do
			if distanceToSegment(p, nodes[edge.a].position, nodes[edge.b].position) < STREET_WIDTH / 2 + 12 + m then
				return true
			end
		end
		return false
	end
	-- (v0.6) hills that rise into the town or onto its roads go first, and what stood on them
	-- comes down with them: out to where a hill is 0.3 high
	RoadFit.dropHills(hills, function(h)
		return h.height > 0.3 and inTheWay(h.center, h.radius / math.pi * math.acos(0.6 / h.height - 1))
	end, groundHeight, function(h)
		writeHill(workspace.Terrain, h)
	end, { map }, NATURE_NAMES)
	for _, d in map:GetDescendants() do
		if not NATURE_NAMES[d.Name] or not d:IsDescendantOf(map) then
			continue
		end
		if d:IsA("Model") and inTheWay(d:GetPivot().Position) then
			d:Destroy()
		elseif d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Model") and inTheWay(d.Position) then
			d:Destroy()
		end
	end

	local outerRng = rng
	rng = Random.new(5150)
	local town = Instance.new("Model")
	town.Name = "Pinehaven"
	local function block(xi: number, zi: number): (number, number, number, number)
		return PH_X[xi], PH_Z[zi], PH_X[xi + 1], PH_Z[zi + 1]
	end
	pinehavenPolice(town, PH_X[1], PH_Z[1], PH_X[2], PH_Z[3])
	dealership(town, block(4, 1))
	chopShop(town, block(4, 2))
	pinehavenGas(town, block(4, 3))
	parkBlock(town, block(2, 2))
	parkingBlock(town, block(3, 2))
	for _, b in { { 1, 3 }, { 2, 1 }, { 2, 3 }, { 3, 1 }, { 3, 3 } } do
		townBlock(town, block(b[1], b[2]))
	end
	-- lamps on the block corners
	for xi = 1, #PH_X - 1 do
		for zi = 1, #PH_Z - 1 do
			-- (further in at the corner the road curves round)
			local inset = STREET_WIDTH / 2 + (if xi == 1 and zi == 1 then 10 else 2)
			streetLight(town, Vector3.new(PH_X[xi] + inset, 0, PH_Z[zi] + inset), Vector3.new(-1, 0, 0))
		end
	end
	-- and halfway along the town's own blocks (not the station, lots and forecourts, which have
	-- driveways and their own lamps), front and back
	for _, b in { { 1, 3 }, { 2, 1 }, { 2, 2 }, { 2, 3 }, { 3, 1 }, { 3, 2 }, { 3, 3 } } do
		local x0, z0, x1, z1 = block(b[1], b[2])
		local mx = (x0 + x1) / 2
		streetLight(town, Vector3.new(mx, 0, z0 + STREET_WIDTH / 2 + 2), Vector3.new(0, 0, -1))
		streetLight(town, Vector3.new(mx, 0, z1 - STREET_WIDTH / 2 - 2), Vector3.new(0, 0, 1))
	end
	-- a black-market vendor in the backstreet by the station
	local vendorHolder = Instance.new("Model")
	vendorHolder.Name = "Pinehaven backstreet"
	vendorHolder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local feet = Vector3.new(PH_X[2] - STREET_WIDTH / 2 - 2.5, SIDEWALK_TOP + 0.1, PH_Z[4] - STREET_WIDTH / 2 - 5)
	local vendor = part(vendorHolder, {
		Name = "Pinehaven backstreet",
		Size = Vector3.new(2, 0.2, 2),
		CFrame = CFrame.lookAt(feet, feet + Vector3.new(1, 0, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	CollectionService:AddTag(vendor, Config.Tags.Vendor)
	vendorHolder.Parent = town
	-- cameras: on the station and the dealership, and mounts for the roaming ones
	for _, def in {
		{ place = "Pinehaven Police", base = Vector3.new(PH_X[2] - 26, SIDEWALK_TOP, PH_Z[1] + 22), target = Vector3.new(PH_X[1] + 60, 1, PH_Z[1]), fixed = true },
		{ place = "Pinehaven Motors", base = Vector3.new(PH_X[4] + 22, SIDEWALK_TOP, PH_Z[1] + 22), target = Vector3.new(PH_X[4] + 70, 1, PH_Z[1]), fixed = true },
		{ place = "Pinehaven square", base = Vector3.new(PH_X[2] + 22, SIDEWALK_TOP, PH_Z[2] + 22), target = Vector3.new(PH_X[2], 1, PH_Z[2]), fixed = false },
		{ place = "Pinehaven high street", base = Vector3.new(PH_X[3] + 22, SIDEWALK_TOP, PH_Z[4] - 22), target = Vector3.new(PH_X[3], 1, PH_Z[4]), fixed = false },
	} do
		cameraMount(town, def)
	end
	-- the town sign beside the road in from the highway, across it so drivers coming in read it
	local signAt, signFacing = Vector3.new(-283, 9, 322), Vector3.new(0.65, 0, 0.76)
	local across = CFrame.lookAt(signAt, signAt + signFacing)
	local townTemplate = buildingTemplate("TownSign")
	if townTemplate then
		-- the mesh's origin is on the ground under the board, which is 9 up
		local model = placeTemplate(town, townTemplate, signAt - Vector3.new(0, 9, 0), signFacing, nil, "TownSign")
		local face = model:FindFirstChild("Face") :: BasePart?
		if face then
			for _, side in { Enum.NormalId.Front, Enum.NormalId.Back } do
				letterSign(face, side, Vector2.new(520, 120), "PINEHAVEN", Enum.Font.GothamBlack, Color3.fromRGB(246, 236, 206))
			end
		end
	else
		signBoard(town, "TownSign", across, Vector3.new(26, 6, 0.6), Color3.fromRGB(40, 92, 70), "PINEHAVEN")
		for _, side in { -9, 9 } do
			part(town, { Name = "SignPost", Size = Vector3.new(0.8, 9, 0.8), CFrame = across * CFrame.new(side, -4.5, 0), Color = Palette.Roof })
		end
	end
	rng = outerRng

	-- into place, then out of its model so it sits in the map like the other districts
	town.WorldPivot = CFrame.new()
	town:PivotTo(PINEHAVEN_FRAME)
	local folder = Instance.new("Folder")
	folder.Name = "Pinehaven"
	for _, child in town:GetChildren() do
		child.Parent = folder
	end
	town:Destroy()
	flush(folder, map)
end

---------------------------------------------------------------------------------------------------
-- Lighting
---------------------------------------------------------------------------------------------------

local function ensure(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = Lighting
	return instance
end

function MapBuilder.applyLighting()
	-- Future lighting, polished-stylized: warm sun on the lit side (ColorShift_Top), soft neutral
	-- shadows, a light sky fill and glints on glass. The place keeps the day look; each client's
	-- LightingController blends through golden hour, twilight, night and dawn as the clock moves.
	pcall(function()
		(Lighting :: any).Technology = Enum.Technology.Future
	end)
	Lighting.ClockTime = 14.5
	Lighting.ColorShift_Bottom = Color3.new(0, 0, 0)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.7
	Lighting.ShadowSoftness = 0.12
	Lighting.GlobalShadows = true
	Lighting.GeographicLatitude = 35

	local atmosphere = ensure("Atmosphere", "Atmosphere") :: Atmosphere
	atmosphere.Offset = 0.15

	local color = ensure("ColorCorrectionEffect", "ColorCorrection") :: ColorCorrectionEffect
	color.Brightness = 0.01

	local bloom = ensure("BloomEffect", "Bloom") :: BloomEffect
	bloom.Size = 30

	local rays = ensure("SunRaysEffect", "SunRays") :: SunRaysEffect
	rays.Spread = 0.5

	LightingPresets.apply(Lighting, LightingPresets.Day)

	-- (v1.1) a deeper, less lime green for the plain's grass, and a breeze: it sways the long
	-- terrain grass and carries the AmbientController's pollen and the smoke
	workspace.Terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(98, 162, 72))
	workspace.GlobalWind = Vector3.new(5, 0, 3)

	-- the client draws a cartoon sun, moon and clouds (SkyController); keep the stars
	local sky = ensure("Sky", "Sky") :: Sky
	sky.CelestialBodiesShown = false
	sky.StarCount = 3000
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		clouds:Destroy()
	end

	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof then
		dof.Enabled = false
	end
end

-- How the map streams, and everything else that keeps it cheap to run: Tools.Optimize.
function MapBuilder.applyStreaming()
	local map = workspace:FindFirstChild("Map")
	if map then
		print(Optimize.run(map))
	end
end

---------------------------------------------------------------------------------------------------
-- v0.4 waterways and the air: boat docks, marinas, the airstrip apron and drop zones
---------------------------------------------------------------------------------------------------

-- Boat job points sit on low docks just above the water (the boat pulls up alongside); plane
-- points are the airstrip apron (pickup) and drop zones in open fields (the pilot sees a beacon
-- over theirs while flying). Their pads are pickups and dropoffs like the road
-- ones, with a Kind attribute so only boat and plane jobs use them (JobService).
local DOCK_TOP = WATER_TOP + 2
-- (The places are in Tools.JobSites.)
local WATER_POINTS = JobSites.Water
local AIR_POINTS = JobSites.Air
-- where Captains keep their boats: the slip over the water, a jetty out to it from the bank, and
-- (v0.6) the office on the bank that sells boats and takes them out: its footprint's center on
-- the ground and the way its front (and counter) faces
local MARINAS = {
	{
		lot = "Riverside Marina",
		pad = Vector3.new(1180, -2, 700),
		jettyFrom = Vector3.new(1094, 0, 700),
		jettyTo = Vector3.new(1172, 0, 700),
		yaw = 0,
		office = Vector3.new(1066, GROUND_Y, 682),
		officeFacing = Vector3.new(1, 0, 0),
	},
	{
		lot = "Harbor Moorings",
		pad = Vector3.new(3495, -2, -330),
		jettyFrom = Vector3.new(3478, 0, -330),
		jettyTo = Vector3.new(3486, 0, -330),
		yaw = 0,
		office = Vector3.new(3452, SIDEWALK_TOP, -352),
		officeFacing = Vector3.new(1, 0, 0),
	},
	{
		lot = "Slackwater Moorings",
		pad = Vector3.new(3925, -2, 1150),
		jettyFrom = Vector3.new(3736, 0, 1150),
		jettyTo = Vector3.new(3917, 0, 1150),
		yaw = 0,
		office = Vector3.new(3694, SIDEWALK_TOP, 1184),
		officeFacing = Vector3.new(1, 0, 0),
	},
}
local OFFICE_COLOR = { Boat = Color3.fromRGB(80, 200, 255), Plane = Color3.fromRGB(255, 190, 70) }

-- A boat or plane office's counter (v0.6): tagged CraftDealer, with the type it deals in and the
-- Lot whose pad it takes them out onto (VehicleService.takeOutCraft).
local function craftCounter(parent: Instance, lot: string, vehicleType: string, position: Vector3): BasePart
	local pad = counter(parent, `{lot} office`, Config.Tags.CraftDealer, position, if vehicleType == "Boat" then "Boats" else "Planes", OFFICE_COLOR[vehicleType])
	pad:SetAttribute("VehicleType", vehicleType)
	pad:SetAttribute("Lot", lot)
	return pad
end

-- The marina office: the MarinaOffice mesh (art/blender/buildings.py) when it's imported, else a
-- small Part-built shed. Its counter stands in front of the door.
local function marinaOffice(parent: Instance, def: any)
	local holder = Instance.new("Model")
	holder.Name = "MarinaOffice"
	local base: Vector3 = def.office
	local facing: Vector3 = def.officeFacing
	local template = buildingTemplate("MarinaOffice")
	if template then
		placeTemplate(holder, template, base, facing, nil, "MarinaOfficeBuilding")
		-- the name on a board standing on the porch roof's front edge
		local frame = CFrame.lookAt(base, base + facing)
		signBoard(holder, "OfficeSign", frame * CFrame.new(0, 9.5, -14.0), Vector3.new(14, 2.2, 0.3), Color3.fromRGB(46, 78, 120), string.upper(def.lot))
	else
		local frame = CFrame.lookAt(base, base + facing)
		part(holder, { Name = "Walls", Size = Vector3.new(16, 10, 12), CFrame = frame * CFrame.new(0, 5, 0), Color = Color3.fromRGB(236, 232, 220) })
		part(holder, { Name = "Roof", Size = Vector3.new(18, 1, 14), CFrame = frame * CFrame.new(0, 10.5, 0), Color = Color3.fromRGB(60, 110, 150) })
		part(holder, { Name = "Door", Size = Vector3.new(4, 7, 0.4), CFrame = frame * CFrame.new(-3, 3.5, -6.1), Color = Color3.fromRGB(60, 110, 150) })
		signBoard(holder, "OfficeSign", frame * CFrame.new(0, 12.6, -6.4), Vector3.new(15, 2.6, 0.4), Color3.fromRGB(40, 70, 110), string.upper(def.lot))
	end
	holder.Parent = parent
	-- in front of the porch steps
	local front = base + facing.Unit * 17
	craftCounter(parent, def.lot, "Boat", Vector3.new(front.X, base.Y, front.Z))
end

-- A boat slip round the marina's pad: a finger dock down each long side on pilings, and a
-- mooring post at each corner.
local function boatSlip(parent: Instance, pad: Vector3, yaw: number)
	-- level with the jetty that leads out to it
	local frame = CFrame.new(pad.X, SIDEWALK_TOP, pad.Z) * CFrame.Angles(0, yaw, 0)
	for _, side in { -1, 1 } do
		part(parent, {
			Name = "SlipFinger",
			Size = Vector3.new(3, 1, 26),
			CFrame = frame * CFrame.new(side * 8, -0.5, 0),
			Color = Palette.Wood,
		})
		for _, along in { -1, 1 } do
			local post = frame * CFrame.new(side * 8, 0, along * 12.5)
			part(parent, {
				Name = "MooringPost",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(12, 1.2, 1.2),
				CFrame = post * CFrame.new(0, -3.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Palette.Trunk,
			})
			part(parent, {
				Name = "PostCap",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.4, 1.4, 1.4),
				CFrame = post * CFrame.new(0, 2.5, 0),
				Color = Color3.fromRGB(236, 232, 220),
			})
		end
	end
end

local function jobPad(holder: Instance, name: string, tag: string, district: string, kind: string, position: Vector3)
	local isPickup = tag == "Pickup"
	local pad = part(holder, {
		Name = name,
		Size = Vector3.new(16, 0.3, 16),
		Position = position + Vector3.new(0, 0.15, 0),
		Color = if isPickup then Palette.Pickup else Palette.Dropoff,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	pad:SetAttribute("District", district)
	pad:SetAttribute("Kind", kind)
	CollectionService:AddTag(pad, if isPickup then Config.Tags.Pickup else Config.Tags.Dropoff)
end

-- A low wooden dock on pilings, its top DOCK_TOP.
local function dock(parent: Instance, center: Vector3, size: Vector2)
	part(parent, {
		Name = "Dock",
		Size = Vector3.new(size.X, 1, size.Y),
		Position = Vector3.new(center.X, DOCK_TOP - 0.5, center.Z),
		Color = Palette.Wood,
	})
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(parent, {
				Name = "Piling",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(10, 1.6, 1.6),
				CFrame = CFrame.new(center.X + sx * (size.X / 2 - 1), DOCK_TOP - 3, center.Z + sz * (size.Y / 2 - 1)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Palette.Trunk,
			})
		end
	end
end

-- Builds (or rebuilds) Workspace.Map.Waterways on an existing map; no random numbers. Also
-- clears trees and rocks off the drop zones.
function MapBuilder.buildWaterways(): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local old = map:FindFirstChild("Waterways")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Waterways"
	for _, def in WATER_POINTS do
		local holder = Instance.new("Model")
		holder.Name = def.name
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		dock(holder, def.dock, def.size)
		jobPad(holder, def.name, def.tag, def.district, "boat", Vector3.new(def.stand.X, DOCK_TOP, def.stand.Z))
		-- a lamp post so the dock can be found from the water
		part(holder, {
			Name = "DockLamp",
			Size = Vector3.new(0.6, 8, 0.6),
			Position = Vector3.new(def.dock.X, DOCK_TOP + 4, def.dock.Z),
			Color = Palette.Trunk,
		})
		part(holder, {
			Name = "DockLight",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.6, 1.6, 1.6),
			Position = Vector3.new(def.dock.X, DOCK_TOP + 8.6, def.dock.Z),
			Color = if def.tag == "Pickup" then Palette.Pickup else Palette.Dropoff,
			Material = Enum.Material.Neon,
		})
		holder.Parent = folder
	end
	for _, def in MARINAS do
		local holder = Instance.new("Model")
		holder.Name = def.lot
		local length = (def.jettyTo - def.jettyFrom).Magnitude
		local middle = (def.jettyFrom + def.jettyTo) / 2
		part(holder, {
			Name = "Jetty",
			Size = Vector3.new(length, 1, 8),
			CFrame = CFrame.lookAt(Vector3.new(middle.X, SIDEWALK_TOP - 0.46, middle.Z), Vector3.new(def.jettyTo.X, SIDEWALK_TOP - 0.46, def.jettyTo.Z)) * CFrame.Angles(0, math.rad(90), 0),
			Color = Palette.Wood,
		})
		local pad = part(holder, {
			Name = "BoatSpawn",
			Size = Vector3.new(10, 0.2, 22),
			CFrame = CFrame.new(def.pad) * CFrame.Angles(0, def.yaw, 0),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		pad:SetAttribute("VehicleType", "Boat")
		pad:SetAttribute("Lot", def.lot)
		CollectionService:AddTag(pad, Config.Tags.CarSpawn)
		boatSlip(holder, def.pad, def.yaw)
		marinaOffice(holder, def)
		holder.Parent = folder
	end
	local nature: { BasePart } = {}
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and NATURE_NAMES[d.Name] then
			table.insert(nature, d)
		end
	end
	for _, def in AIR_POINTS do
		local holder = Instance.new("Model")
		holder.Name = def.name
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		jobPad(holder, def.name, def.tag, def.district, "plane", def.position)
		if def.tag == "Pickup" then
			part(holder, {
				Name = "Apron",
				Size = Vector3.new(60, 0.4, 40),
				Position = def.position + Vector3.new(0, -0.3, 0),
				Color = Palette.AsphaltLight,
				CastShadow = false,
			}):SetAttribute("Surface", "asphalt")
			crateStack(holder, def.position + Vector3.new(14, 0, -8), 3)
		else
			-- the drop zone: open ground. Its ring and beam are drawn only for the pilot flying a
			-- drop there (client UI.DropZoneMarker)
			for _, p in nature do
				if p.Parent and (Vector3.new(p.Position.X, 0, p.Position.Z) - Vector3.new(def.position.X, 0, def.position.Z)).Magnitude < 50 then
					p:Destroy()
				end
			end
		end
		holder.Parent = folder
	end
	-- the planes' pads and offices
	Airfield.offices(folder, { part = part, craftCounter = craftCounter, signBoard = signBoard })
	folder.Parent = map
	return `Waterways built: {#WATER_POINTS} docks, {#MARINAS} marinas, {#AIR_POINTS} air points`
end

---------------------------------------------------------------------------------------------------
-- v0.6 water grid (boat routes)
---------------------------------------------------------------------------------------------------

-- Samples the water into Workspace.Map.WaterGrid for boat routes (Tools.WaterGrid, which lives
-- apart to keep this script under Studio's size limit). Run after buildWaterways.
function MapBuilder.buildWaterGrid(): string
	return WaterGrid.build({
		x0 = WORLD_X0,
		z0 = WORLD_Z0,
		z1 = WORLD_Z1,
		coastX = COAST_X,
		reach = COAST_MAX + OCEAN_MARGIN,
		riverX0 = RIVER_X0,
		riverX1 = RIVER_X1,
		waterTop = WATER_TOP,
	})
end

---------------------------------------------------------------------------------------------------

-- Rebuilds Workspace.Map.Roads, the RoadGraph and the GpsAreas on an existing map, for a road
-- added to defineRoads after the map was built. Returns the old Roads folder (unparented) so it
-- can be compared or put back.
function MapBuilder.rebuildRoads(): (string, Folder?)
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local old = map:FindFirstChild("Roads") :: Folder?
	if old then
		old.Parent = nil
	end
	for _, name in { "RoadGraph", "GpsAreas" } do
		local folder = map:FindFirstChild(name)
		if folder then
			folder:Destroy()
		end
	end
	defineRoads()
	buildRoads(map)
	buildGpsAreas(map)
	local count = #(map:FindFirstChild("Roads") :: Folder):GetChildren()
	return `Roads rebuilt: {count} parts (was {if old then #old:GetChildren() else 0})`, old
end

-- MapBuilder's helpers, for the districts built in modules of their own. withRng runs `fn` with
-- its own random numbers behind the helpers and puts the map's back after.
local function builderKit()
	return {
		part = part,
		building = building,
		blockBase = blockBase,
		parkBlock = parkBlock,
		parkingBlock = parkingBlock,
		lowBlock = lowBlock,
		streetLight = streetLight,
		lampPost = lampPost,
		letterSign = letterSign,
		canopyGlow = canopyGlow,
		doorLight = doorLight,
		signBoard = signBoard,
		buildingTemplate = buildingTemplate,
		placeTemplate = placeTemplate,
		nightWindows = nightWindows,
		displayCar = displayCar,
		counter = counter,
		chopShop = chopShop,
		cameraMount = cameraMount,
		container = container,
		crateStack = crateStack,
		trailer = trailer,
		warehouse = warehouse,
		tree = tree,
		smallProp = smallProp,
		rock = rock,
		flush = flush,
		roadTop = ROAD_TOP,
		riverX0 = RIVER_X0,
		riverX1 = RIVER_X1,
		worldZ0 = WORLD_Z0,
		worldZ1 = WORLD_Z1,
		groundHeight = groundHeight,
		-- the default terrain slots of the ground and the beaches
		groundMaterial = GROUND_MATERIAL,
		grassSlot = Landscape.slotOf(GROUND_MATERIAL),
		sandSlot = Landscape.slotOf(Enum.Material.Sand),
		-- how high the land is at a point, on the island or on its coast
		landHeight = function(x: number, z: number): number
			return if z > WORLD_Z0 and z < WORLD_Z1 then groundHeight(x, z) else coastHeight(x, z)
		end,
		isNature = function(name: string): boolean
			return NATURE_NAMES[name] == true
		end,
		natureTemplate = natureTemplate,
		offRoads = function(p: Vector3, room: number): boolean
			for _, edge in edges do
				if distanceToSegment(p, nodes[edge.a].position, nodes[edge.b].position) < edgeWidth(edge.kind) / 2 + room then
					return false
				end
			end
			return true
		end,
		-- every road, as { a, b, half its width }
		roadLines = function()
			local lines = {}
			for _, edge in edges do
				table.insert(lines, { a = nodes[edge.a].position, b = nodes[edge.b].position, half = edgeWidth(edge.kind) / 2 })
			end
			return lines
		end,
		-- off the clearings and the river
		isClear = function(p: Vector3, room: number): boolean
			return not inClearing(p, room) and not inRiver(p, 28)
		end,
		withRng = function(seed: number, fn: () -> ())
			local outer = rng
			rng = Random.new(seed)
			fn()
			rng = outer
		end,
	}
end

-- v0.10 Rebuilds just Joule Heights (Tools.JouleJunction) in the finished map; its roads come with
-- rebuildRoads.
function MapBuilder.kit()
	return builderKit()
end

function MapBuilder.rebuildHeights()
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local old = map:FindFirstChild("JouleHeights")
	if old then
		old:Destroy()
	end
	JouleJunction.build(map, builderKit(), true)
end

-- Rebuilds Joule Junction itself (not the Heights) in the finished map.
function MapBuilder.rebuildJunction()
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local old = map:FindFirstChild("JouleJunction")
	if old then
		old:Destroy()
	end
	defineRoads()
	JouleJunction.build(map, builderKit(), false, true)
end

-- v0.10 Rebuilds just Pinehaven's detail (Tools.PinehavenDetail) in the finished map.
function MapBuilder.rebuildPinehavenDetail(): Instance
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local old = map:FindFirstChild("PinehavenDetail")
	if old then
		old:Destroy()
	end
	defineRoads()
	return PinehavenDetail.build(map, builderKit())
end

-- Rebuilds just the gas station's block in Pinehaven, in the finished map (rebuildPinehavenDetail and
-- rebuildGasStations, in that order, finish it).
function MapBuilder.rebuildPinehavenGas(): number
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local town = map:FindFirstChild("Pinehaven") :: Instance
	local x0, x1, z0, z1 = PINEHAVEN_CENTER.X + PH_X[4], PINEHAVEN_CENTER.X + PH_X[5], PINEHAVEN_CENTER.Z + PH_Z[3], PINEHAVEN_CENTER.Z + PH_Z[4]
	local inset = STREET_WIDTH / 2
	local gone = 0
	for _, d in town:GetChildren() do
		local p = if d:IsA("PVInstance") then d:GetPivot().Position else nil
		if p and p.X > x0 + inset - 5 and p.X < x1 - inset + 5 and p.Z > z0 + inset - 5 and p.Z < z1 - inset + 5 and d.Name ~= "Pole" and d.Name ~= "Arm" and d.Name ~= "Lamp" then
			d:Destroy()
			gone += 1
		end
	end
	builderKit().withRng(5151, function()
		pinehavenGas(town, x0, z0, x1, z1)
	end)
	return gone
end

-- The rest stop's ways in, in the finished map, in place of its one narrow driveway.
function MapBuilder.rebuildRestStopWays(): number
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local south = map:FindFirstChild("SouthStrip") :: Instance
	local lot = south:FindFirstChild("RestStopLot") :: BasePart
	lot:SetAttribute("NeedsDriveway", nil)
	local gone = 0
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "RestStopWay" or (d.Name == "Driveway" and (d.Position - lot.Position).Magnitude < 80)) then
			d:Destroy()
			gone += 1
		end
	end
	restStopWays(south, lot.CFrame)
	return gone
end

-- Puts the motel up again on a map that's built (once Tools.MeshImporter has adopted its meshes).
function MapBuilder.rebuildMotel(): string
	local south = workspace.Map.SouthStrip
	for _, d in south:GetDescendants() do
		if d.Name == "SunsetMotel" or d.Name == "MotelSolids" then
			d:Destroy()
		end
	end
	local motel = buildMotel(south)
	local count = 0
	for _, d in motel:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanTouch = false
			Optimize.trim(d)
			count += 1
		end
	end
	return `Motel: {count} parts, {if south:FindFirstChild("MotelSolids") then #south.MotelSolids:GetChildren() else 0} solids`
end

-- The motel's bays in the finished map, in place of the old ones and their signs.
function MapBuilder.rebuildMotelBays(): number
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local south = map:FindFirstChild("SouthStrip") :: Instance
	local gone = 0
	for _, d in south:GetChildren() do
		if d:IsA("BasePart") and math.abs(d.Position.X - 12) < 34 and math.abs(d.Position.Z - 236) < 14 then
			if ({ SedanSpawn = true, VanSpawn = true, BayLine = true, WheelStop = true, BaySignPost = true, BaySign = true } :: any)[d.Name] then
				d:Destroy()
				gone += 1
			end
		end
	end
	motelBays(south)
	return gone
end

-- v0.10 Builds (or rebuilds) just Ironhold (Tools.Justice) in the finished map; its road comes
-- with rebuildRoads.
function MapBuilder.rebuildIronhold(): Instance
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local old = map:FindFirstChild("Ironhold")
	if old then
		old:Destroy()
	end
	return Justice.build(map, builderKit())
end

-- Builds (or rebuilds) just Slackwater in the finished map; its roads come with rebuildRoads, and its
-- moorings with buildWaterways.
function MapBuilder.rebuildSlackwater()
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local old = map:FindFirstChild("Slackwater")
	if old then
		old:Destroy()
	end
	defineRoads()
	-- (rounded on its own, so the rest of the map's corners aren't gone over again)
	local town, holder = Slackwater.build(map, builderKit()), Instance.new("Folder")
	town.Parent = holder
	MapBuilder.roundCorners(holder)
	town.Parent = map
end

-- v0.11 Rebuilds just the gas stations (Tools.GasStations) in the finished map, once their models
-- are imported.
function MapBuilder.rebuildGasStations(): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	return GasStations.build(map, builderKit())
end

-- The same for the fen and cinders round Slackwater and the docks (Tools.Moorland).
function MapBuilder.rebuildMoorland(): string
	defineRoads()
	return Moorland.build(workspace.Map, builderKit())
end

-- Rebuilds just the dry country round Joule Junction (Tools.Drylands) in the finished map.
function MapBuilder.rebuildDrylands(): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local old = map:FindFirstChild("Drylands")
	if old then
		old:Destroy()
	end
	defineRoads()
	return Drylands.build(map, builderKit())
end

-- Rebuilds just Meadow Farm (Tools.Farmstead) in the finished map, and paints its ground again.
function MapBuilder.rebuildFarm(): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local old = map:FindFirstChild("Farmstead")
	if old then
		old:Destroy()
	end
	local kit = builderKit()
	Farmstead.build(map, kit)
	return `painted {Farmstead.paint(kit.grassSlot)} voxels`
end

-- Rebuilds one airfield (Airfield.FIELDS) on an existing map: its runway, lot, hangar and
-- dressing, and its plane pad and office. (Its apron and job point come from JobSites, with the
-- waterways and job points.)
-- stylua: ignore
local FIELD_PARTS = {
	Runway = true, RunwayDash = true, EdgeLine = true, Lot = true, Hangar = true, ControlTower = true, EdgeLight = true, EdgeLightBase = true,
	Windsock = true, WindsockPole = true, FuelTank = true, TankBand = true, TankFoot = true, Crate = true, LampPost = true, LampHead = true, BayLine = true,
}
function MapBuilder.rebuildAirfield(name: string): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	local field
	for _, f in Airfield.FIELDS do
		if f.name == name then
			field = f
		end
	end
	assert(field, `no airfield {name}`)
	local outskirts, waterways = map:FindFirstChild("Outskirts"), map:FindFirstChild("Waterways")
	local gone = 0
	local c, size = field.runway, field.size
	for _, d in outskirts:GetChildren() do
		local p = if d:IsA("Model") then d:GetPivot().Position elseif d:IsA("BasePart") then d.Position else nil
		local inside = p and math.abs(p.X - c.X) < size.X / 2 + 20 and math.abs(p.Z - c.Z) < 240
		if d.Name == name or (inside and FIELD_PARTS[d.Name]) then
			d:Destroy()
			gone += 1
		end
	end
	for _, d in waterways:GetChildren() do
		if d.Name == `{name} office` or (d.Name == "PlaneSpawn" and d:GetAttribute("Lot") == name) then
			d:Destroy()
			gone += 1
		end
	end
	local kit = builderKit()
	Airfield.buildField(outskirts, kit, field)
	Airfield.office(waterways, { part = part, craftCounter = craftCounter, signBoard = signBoard }, field)
	return `rebuilt {name} ({gone} old pieces removed)`
end

-- Takes away whatever is growing on a road. (The woods are planted round the first roads only, so
-- that adding one doesn't move every tree on the map: the later ones are cleared here.) Rocks in the
-- riverbeds, under the bridges, stay.
function MapBuilder.clearRoads(): number
	local map = workspace:FindFirstChild("Map")
	assert(map, "build the map first")
	defineRoads()
	local kit = builderKit()
	local count = 0
	for _, name in { "Greenery", "Outskirts" } do
		local folder = map:FindFirstChild(name)
		for _, d in (if folder then folder:GetDescendants() else {}) do
			if d:IsA("Model") and NATURE_NAMES[d.Name] then
				local tree = string.sub(d.Name, 1, 4) == "Tree"
				if not kit.offRoads(d:GetPivot().Position, if tree then 5 else 2) then
					d:Destroy()
					count += 1
				end
			end
		end
	end
	return count
end

-- (v0.6) Rounds the block corners the curves cut across, and lists what else is on one. (v0.11) So
-- too the small corners of every join of streets at right angles, whose curb is round (RoadJoins).
function MapBuilder.roundCorners(map: Instance)
	local JOIN = 10 -- RoadJoins' corner radius for streets
	local curves = {}
	for _, n in nodes do
		local joint = jointOf(n)
		if joint.style == "curve" then
			table.insert(curves, { center = n.position + (joint.dirs[1] + joint.dirs[2]) * CURVE_RADIUS, u = joint.dirs[1], v = joint.dirs[2] })
		elseif joint.style == "patch" and joint.plan then
			for i, a in joint.mouths :: { RoadJoins.Mouth } do
				for j, b in joint.mouths :: { RoadJoins.Mouth } do
					if j > i and a.kind == "street" and b.kind == "street" and math.abs(a.dir:Dot(b.dir)) < 1e-3 then
						local center = n.position + (a.dir + b.dir) * (STREET_WIDTH / 2 + JOIN)
						table.insert(curves, { center = center, u = a.dir, v = b.dir, inner = JOIN, outer = JOIN * 1.4 })
					end
				end
			end
		end
	end
	local roots = {}
	for _, c in map:GetChildren() do
		if c.Name ~= "Roads" and c.Name ~= "Ground" then
			table.insert(roots, c)
		end
	end
	for _, line in RoadFit.roundCorners(roots, curves, CURVE_RADIUS - STREET_WIDTH / 2, CURVE_RADIUS + STREET_WIDTH / 2) do
		print(`RoadFit: {line}`)
	end
	print(`RoadFit: {RoadFit.tuckLamps(roots, curves, CURVE_RADIUS - STREET_WIDTH / 2)} lamps brought in off the corners`)
end

function MapBuilder.build()
	local old = workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end
	for _, name in { "Baseplate", "SpawnLocation" } do
		local default = workspace:FindFirstChild(name)
		if default then
			default:Destroy()
		end
	end

	local map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = workspace

	defineRoads()
	buildGround(map)
	buildRoads(map)
	buildBeaches(map)
	buildDowntown(map)
	buildIndustrial(map)
	buildSouthStrip(map)
	buildOutskirts(map)
	buildPinehaven(map)
	local kit = builderKit()
	CityBlocks.build(map, kit)
	JouleJunction.build(map, kit)
	TimberCove.build(map, kit)
	Justice.build(map, kit)
	PinehavenDetail.build(map, kit)
	Farmstead.build(map, kit)
	DocksDetail.build(map, kit)
	Landscape.materials()
	Landscape.build(map, kit)
	Farmstead.paint(kit.grassSlot)
	Slackwater.build(map, kit)
	buildDriveways(map)
	Lanes.fix(map)
	MapBuilder.roundCorners(map)
	buildJobPoints(map)
	Curbs.build(map)
	buildGpsAreas(map)
	CarKiosks.build(map)
	MapBuilder.buildSecurity()
	MapBuilder.buildServices()
	print(GasStations.build(map, kit))
	MapBuilder.buildInterview()
	MapBuilder.buildWaterways()
	MapBuilder.buildWaterGrid()
	MapBuilder.buildCrashPads()
	MapBuilder.buildHideouts()
	MapBuilder.applyLighting()
	MapBuilder.clearRoads()
	print(Moorland.build(map, builderKit()))
	print(Drylands.build(map, builderKit())) -- (late: it grows round whatever's there)
	Meshes.stopCamera(map)
	MapBuilder.applyStreaming()

	local count = 0
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	return `Map built: {count} parts`
end

return MapBuilder
