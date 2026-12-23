--!strict
-- The phone's GPS app: a heading-up map of the city drawn from Workspace.Map (blocks, parks,
-- lots, the quay and the RoadGraph roads), the player arrow, a route to the current destination
-- along the road graph, turn-by-turn directions, and a speed limit sign beside the current speed.
-- PhoneController builds it into a page and sets the destination from the active contract.
-- With a police scanner from the black market, the server also sends every patrol car's position
-- and state ("ScannerUpdate"), drawn as colored dots.
--
-- Places: the spots worth knowing (fuel, the bank, police, black-market vendors, the dealership,
-- the garage, the motel, the jail; the server publishes them as ReplicatedStorage.GpsPlaces) show
-- as pins, and the Places button lists them by distance: picking one routes there instead of the
-- job until the player arrives or clears it.
--
-- v0.6: in a boat the route follows the water (BoatRoute keeps it and hands it over with
-- setWaterRoute), and in a plane it's a straight line to the destination. The full-screen map
-- (UI.FullMap) draws the same map (drawBase), routes with routeBetween, and can set a waypoint
-- anywhere (chooseWaypoint).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MateBlips = require(script.Parent.MateBlips)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts

local GpsApp = {}

-- map pixels per stud before zoom; the UIScale zooms out with speed
local SCALE = 0.5
local ZOOM_ON_FOOT = 0.75
local ZOOM_DRIVING = 0.45
local LIMIT_MPH = math.floor(Config.Heat.SpeedingThreshold * Config.Vehicles.MphPerStud + 0.5)
local ROAD_WIDTH = { street = 36, wide = 48, highway = 56, dirt = 28 }
local MAP_COLORS = {
	water = Color3.fromRGB(36, 96, 148),
	land = Color3.fromRGB(50, 92, 72),
	block = Color3.fromRGB(66, 78, 110),
	park = Color3.fromRGB(62, 128, 84),
	field = Color3.fromRGB(96, 116, 66),
	lot = Color3.fromRGB(58, 68, 96),
	quay = Color3.fromRGB(78, 88, 116),
	pier = Color3.fromRGB(128, 96, 68),
	street = Color3.fromRGB(138, 148, 176),
	wide = Color3.fromRGB(152, 162, 188),
	highway = Color3.fromRGB(176, 186, 208),
	dirt = Color3.fromRGB(150, 118, 84),
}
-- map parts drawn under the roads, by name; only used when the map has no GpsAreas folder
-- (MapBuilder writes one so the GPS works while the place streams parts in and out)
local AREAS: { [string]: string } = {
	Grass = "land",
	Sidewalk = "block",
	Lawn = "park",
	Lot = "lot",
	MotelLot = "lot",
	GasLot = "lot",
	RestStopLot = "lot",
	Runway = "lot",
	Field = "field",
	Quay = "quay",
	Pier = "pier",
}

-- scanner dots by PoliceState; Pursuing also flashes
local PATROL_COLORS: { [string]: Color3 } = {
	Patrolling = C.Police,
	Observing = Color3.fromRGB(255, 214, 90),
	Investigating = C.HeatLow,
	Pursuing = C.Wanted,
	Returning = Color3.fromRGB(120, 150, 200),
}
-- the scanner goes quiet (dots cleared) when no update has come for this long
local SCANNER_STALE_SECONDS = 2
-- each kind of place: its pin's symbol, color and what the list calls it
local PLACE_STYLE: { [string]: { glyph: string, color: Color3, label: string } } = {
	gas = { glyph = "⛽", color = Color3.fromRGB(255, 176, 60), label = "Fuel" },
	bank = { glyph = "$", color = C.Cash, label = "Bank" },
	police = { glyph = "★", color = C.Police, label = "Police" },
	jail = { glyph = "▦", color = Color3.fromRGB(120, 130, 160), label = "Jail" },
	market = { glyph = "◆", color = Color3.fromRGB(176, 120, 255), label = "Black market" },
	dealer = { glyph = "⚑", color = Color3.fromRGB(80, 200, 220), label = "Dealership" },
	garage = { glyph = "⚙", color = Color3.fromRGB(200, 200, 210), label = "Garage" },
	motel = { glyph = "⌂", color = Color3.fromRGB(255, 120, 150), label = "Motel" },
	-- v0.4: where Captains take a boat out and Kingpins a plane
	marina = { glyph = "⚓", color = Color3.fromRGB(80, 190, 230), label = "Marina" },
	airstrip = { glyph = "✈", color = Color3.fromRGB(255, 92, 92), label = "Airstrip" },
	-- v0.4 M5: the places a player can rent as a crash pad
	pad = { glyph = "⌂", color = Color3.fromRGB(230, 120, 60), label = "Crash pad" },
	-- the player's own hideouts and stashes (only from the Hideouts app's directions)
	hideout = { glyph = "⌂", color = Color3.fromRGB(176, 146, 120), label = "Hideout" },
	hangout = { glyph = "♪", color = Color3.fromRGB(240, 104, 146), label = "Hangout" },
	-- v0.7: places to rob
	rob = { glyph = "♦", color = Color3.fromRGB(240, 204, 92), label = "Valuables" },
}
-- a chosen place counts as reached this close (studs)
local ARRIVE_DISTANCE = 40

type Area = { name: string, kind: string, position: Vector3, size: Vector2, yaw: number }
type GraphNode = { id: string, position: Vector3, links: { string }, kinds: { string } }

local nodes: { [string]: GraphNode } = {}
local edgeList: { { a: string, b: string, kind: string } } = {}
local mapBuilt = false
-- what the map is drawn from, kept so the full-screen map can draw it too
local areaList: { Area } = {}
local labelList: { { text: string, position: Vector3, small: boolean } } = {}
-- a waypoint the player set on the full map: its color
local WAYPOINT_COLOR = Color3.fromRGB(255, 255, 255)

local destination: Vector3? = nil
local destinationName = ""
local routeColor = C.Dropoff
-- the job's destination (PhoneController), and a place the player picked, which wins while set
type Target = { position: Vector3, name: string, color: Color3 }
local jobTarget: Target? = nil
local eventTarget: Target? = nil
local chosenTarget: Target? = nil
type Place = { name: string, kind: string, position: Vector3 }
local places: { Place } = {}
local placePins: { Frame } = {}
local arrivedUntil = 0
local route: { Vector3 } = {}
local routeTimer = math.huge
-- what the route follows: the roads, the water (in a boat) or a straight line (in a plane)
type RouteKind = "road" | "water" | "air"
local routeKind: RouteKind = "road"
-- the boat's route from BoatRoute: the boat, the corners still ahead, the destination
local waterRoute: { Vector3 }? = nil

-- UI
local mapView: CanvasGroup
local pivot: Frame
local zoom: UIScale
local world: Frame
local roadLayer: Frame
local routeLayer: Frame
local patrolLayer: Frame
local placeLayer: Frame
-- your syndicate and partners (MatesController)
local mates: MateBlips.Layer
local placesPanel: Frame
local placesList: ScrollingFrame
-- the Places list's distance labels, kept current while it's open (GpsApp.update)
local placeDistances: { { label: TextLabel, position: Vector3 } } = {}
local placesTick = 0
local placesButton: TextButton
local patrolDots: { Frame } = {}
local patrols: { { position: Vector3, state: string } } = {}
-- a heist's guards, cameras and the like (HeistController), and their dots
export type Mark = { position: Vector3, color: Color3, label: string, size: number? }
local marks: { Mark } = {}
-- the same by whose they are (a heist's, a server event's)
local markGroups: { [string]: { Mark } } = {}
local markDots: { Frame } = {}
-- a district the police are all over (EventController), and its rectangle
-- (`round`: a circle; `faint`: barely there)
export type Zone = { center: Vector3, size: Vector2, color: Color3, round: boolean?, faint: boolean? }
-- by whose they are (a server event's, turf, a hunt), and a new list each time they change
local zoneGroups: { [string]: { Zone } } = {}
local zones: { Zone } = {}
local zoneLayer: Frame
local lastScan = -math.huge
local scannerChip: TextLabel
local pin: Frame
local compass: TextLabel
-- how far from the map's middle the N badge rides
local compassRadius = 97
local turnChip: Frame
local turnArrow: TextLabel
local turnTitle: TextLabel
local turnSub: TextLabel
local speedValue: TextLabel
local limitSign: Frame
local limitStroke: UIStroke
local remainingLabel: TextLabel
local destLabel: TextLabel

-- The map is well over a thousand pieces (every road and block on the island), and Roblox lays out
-- each one again whenever the map turns, shown or not: milliseconds a frame while driving. So only
-- the pieces near the player are on it; the rest wait off it (no Parent) until they're close.
type Piece = { frame: GuiObject, x: number, z: number, reach: number, shown: boolean }
local pieces: { Piece } = {}
local piecesFrom: Vector3? = nil
-- sorted out again each time the player has come this far (studs)
local PIECES_STEP = 100
-- how far off the map shows, from the player to its farthest corner when zoomed right out (studs)
local viewReach = 1100
-- the map moves at most this often
local MAP_EVERY = 1 / 30
local mapTick = math.huge

---------------------------------------------------------------------------------------------------
-- Drawing helpers (world studs -> map pixels at SCALE)
---------------------------------------------------------------------------------------------------

local function toMap(p: Vector3): UDim2
	return UDim2.fromOffset(p.X * SCALE, p.Z * SCALE)
end

-- A straight stroke from a to b, `width` studs wide with rounded ends.
local function segment(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3): Frame
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local w = width * SCALE
	return Theme.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = toMap((a + b) / 2),
		Size = UDim2.fromOffset(flat.Magnitude * SCALE + w, w),
		Rotation = math.deg(math.atan2(flat.Z, flat.X)),
		Parent = parent,
	}, { Theme.corner(math.floor(w / 2)) })
end

local function dot(parent: Instance, p: Vector3, diameter: number, color: Color3): Frame
	local d = diameter * SCALE
	return Theme.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = toMap(p),
		Size = UDim2.fromOffset(d, d),
		Parent = parent,
	}, { Theme.corner(math.floor(d / 2)) })
end

local function loadGraph(): boolean
	local map = workspace:FindFirstChild("Map")
	local graph = map and map:FindFirstChild("RoadGraph")
	if not graph then
		return false
	end
	table.clear(nodes)
	table.clear(edgeList)
	for _, value in graph:GetChildren() do
		if value:IsA("Vector3Value") then
			local links = string.split((value:GetAttribute("Links") :: string?) or "", ",")
			local kinds = string.split((value:GetAttribute("LinkKinds") :: string?) or "", ",")
			nodes[value.Name] = { id = value.Name, position = value.Value, links = links, kinds = kinds }
		end
	end
	for id, n in nodes do
		for i, other in n.links do
			if nodes[other] and id < other then
				local kind = n.kinds[i]
				table.insert(edgeList, { a = id, b = other, kind = if kind and ROAD_WIDTH[kind] then kind else "street" })
			end
		end
	end
	return next(nodes) ~= nil
end

-- The map itself into `layer` (map pixels at SCALE): the ground and areas, the roads and the
-- place names. Needs the map loaded (buildMap).
local function drawBase(layer: Instance)
	for _, area in areaList do
		Theme.new("Frame", {
			BackgroundColor3 = MAP_COLORS[area.kind],
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = toMap(area.position),
			Size = UDim2.fromOffset(area.size.X * SCALE, area.size.Y * SCALE),
			Rotation = -math.deg(area.yaw),
			Parent = layer,
		}, { Theme.corner(if area.name == "Grass" then 0 else 3) })
	end
	for _, edge in edgeList do
		segment(layer, nodes[edge.a].position, nodes[edge.b].position, ROAD_WIDTH[edge.kind], MAP_COLORS[edge.kind])
	end
	for _, label in labelList do
		Theme.label({
			Text = if label.small then label.text else string.upper(label.text),
			Font = if label.small then F.Bold else F.Heavy,
			TextSize = if label.small then 17 else 26,
			TextColor3 = C.Text,
			TextStrokeTransparency = 0.4,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = toMap(label.position),
			Size = UDim2.fromOffset(300, 30),
			ZIndex = 3,
			Parent = layer,
		})
	end
end

-- Puts the pieces of the map near `position` on it and takes the rest off.
local function showPieces(position: Vector3)
	local from = piecesFrom
	if from and Vector3.new(position.X - from.X, 0, position.Z - from.Z).Magnitude < PIECES_STEP then
		return
	end
	piecesFrom = position
	local reach = viewReach + PIECES_STEP
	for _, piece in pieces do
		local dx, dz = piece.x - position.X, piece.z - position.Z
		local far = reach + piece.reach
		local show = dx * dx + dz * dz < far * far
		if show ~= piece.shown then
			piece.shown = show
			piece.frame.Parent = if show then roadLayer else nil
		end
	end
end

local function buildMap()
	local map = workspace:FindFirstChild("Map")
	if not map or not loadGraph() then
		return
	end
	mapBuilt = true
	-- areas, biggest first so blocks and lots land on top of the ground; place names (the two
	-- cities) go on top of everything
	table.clear(areaList)
	table.clear(labelList)
	local published = map:FindFirstChild("GpsAreas")
	if published then
		for _, value in published:GetChildren() do
			local kind = value:GetAttribute("Kind")
			local text = value:GetAttribute("Text")
			if value:IsA("Vector3Value") and (kind == "label" or kind == "place") and typeof(text) == "string" then
				table.insert(labelList, { text = text, position = value.Value, small = kind == "place" })
				continue
			end
			local size = value:GetAttribute("Size")
			if value:IsA("Vector3Value") and typeof(kind) == "string" and MAP_COLORS[kind] and typeof(size) == "Vector2" then
				local yaw = value:GetAttribute("Yaw")
				table.insert(areaList, { name = value.Name, kind = kind, position = value.Value, size = size, yaw = if typeof(yaw) == "number" then yaw else 0 })
			end
		end
	else
		for _, part in map:GetDescendants() do
			if part:IsA("BasePart") and AREAS[part.Name] then
				local _, yaw, _ = part.CFrame:ToOrientation()
				table.insert(areaList, { name = part.Name, kind = AREAS[part.Name], position = part.Position, size = Vector2.new(part.Size.X, part.Size.Z), yaw = yaw })
			end
		end
	end
	table.sort(areaList, function(a, b)
		return a.size.X * a.size.Y > b.size.X * b.size.Y
	end)
	-- roads: wide ones first so highways sit on top of the streets that meet them
	table.sort(edgeList, function(a, b)
		return ROAD_WIDTH[a.kind] < ROAD_WIDTH[b.kind]
	end)
	drawBase(roadLayer)
	table.clear(pieces)
	piecesFrom = nil
	for i, frame in roadLayer:GetChildren() do
		if frame:IsA("GuiObject") then
			-- (the order they're drawn in, which would otherwise change as they come and go)
			frame.ZIndex = i
			local position, size = frame.Position, frame.Size
			table.insert(pieces, {
				frame = frame,
				x = position.X.Offset / SCALE,
				z = position.Y.Offset / SCALE,
				reach = Vector2.new(size.X.Offset, size.Y.Offset).Magnitude / 2 / SCALE,
				shown = true,
			})
		end
	end
	-- the places worth knowing, as pins (they turn to stay upright: see update)
	local published = ReplicatedStorage:FindFirstChild("GpsPlaces")
	table.clear(places)
	if published then
		for _, value in published:GetChildren() do
			local kind = value:GetAttribute("Kind")
			if value:IsA("Vector3Value") and typeof(kind) == "string" and PLACE_STYLE[kind] then
				table.insert(places, { name = value.Name, kind = kind, position = value.Value })
			end
		end
	end
	for _, place in places do
		local style = PLACE_STYLE[place.kind]
		local pinFrame = Theme.new("Frame", {
			Name = place.name,
			BackgroundColor3 = style.color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = toMap(place.position),
			Size = UDim2.fromOffset(34, 34),
			ZIndex = 2,
			Parent = placeLayer,
		}, { Theme.corner(17), Theme.new("UIStroke", { Color = Color3.fromRGB(20, 22, 30), Thickness = 3 }) })
		Theme.label({
			Text = style.glyph,
			Font = F.Heavy,
			TextSize = 20,
			TextColor3 = Color3.fromRGB(20, 22, 30),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Parent = pinFrame,
		})
		table.insert(placePins, pinFrame)
	end
end

---------------------------------------------------------------------------------------------------
-- Routing
---------------------------------------------------------------------------------------------------

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- The closest point on any road to p, and the edge it lies on.
local function nearestOnRoad(p: Vector3): (Vector3?, string?, string?)
	local best, bestA, bestB, bestD = nil, nil, nil, math.huge
	for _, edge in edgeList do
		local a, b = nodes[edge.a].position, nodes[edge.b].position
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local t = math.clamp(Vector3.new(p.X - a.X, 0, p.Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
		local q = a + ab * t
		local d = flatDistance(p, q)
		if d < bestD then
			best, bestA, bestB, bestD = q, edge.a, edge.b, d
		end
	end
	return best, bestA, bestB
end

-- Shortest road route from `from` to `to` as a polyline: from, onto the road, along the road
-- graph, off the road, to.
local function findRoute(from: Vector3, to: Vector3): { Vector3 }
	local s, sa, sb = nearestOnRoad(from)
	local d, da, db = nearestOnRoad(to)
	if not s or not d or not sa or not sb or not da or not db then
		return { from, to }
	end
	if (sa == da and sb == db) or (sa == db and sb == da) then
		return { from, s, d, to }
	end
	-- Dijkstra from the start point's two edge ends (the graph is small)
	local dist: { [string]: number } = {}
	local prev: { [string]: string } = {}
	local done: { [string]: boolean } = {}
	dist[sa] = flatDistance(s, nodes[sa].position)
	dist[sb] = flatDistance(s, nodes[sb].position)
	while true do
		local current, best = nil, math.huge
		for id, value in dist do
			if not done[id] and value < best then
				current, best = id, value
			end
		end
		if not current then
			break
		end
		done[current] = true
		for _, other in nodes[current].links do
			if nodes[other] then
				local alt = best + flatDistance(nodes[current].position, nodes[other].position)
				if alt < (dist[other] or math.huge) then
					dist[other] = alt
					prev[other] = current
				end
			end
		end
	end
	-- leave the road from whichever end of the destination's edge is cheaper overall
	local viaA = (dist[da] or math.huge) + flatDistance(nodes[da].position, d)
	local viaB = (dist[db] or math.huge) + flatDistance(nodes[db].position, d)
	local last = if viaA <= viaB then da else db
	if (dist[last] or math.huge) == math.huge then
		return { from, to }
	end
	local chain = {}
	local id: string? = last
	while id do
		table.insert(chain, 1, nodes[id].position)
		id = prev[id]
	end
	local path = { from, s }
	for _, p in chain do
		table.insert(path, p)
	end
	table.insert(path, d)
	table.insert(path, to)
	return path
end

-- The next turn along the route: (title, subtitle, arrow rotation, remaining distance).
local function directions(path: { Vector3 }): (string, string, number, number)
	local total = 0
	for i = 1, #path - 1 do
		total += flatDistance(path[i], path[i + 1])
	end
	if total < 30 then
		return "Arriving", destinationName, 0, total
	end
	-- road nodes are path[3 .. #path - 2]; a water route's corners are path[2 .. #path - 2] (the
	-- last one is where it leaves the water for the dock)
	local first = if routeKind == "water" then 2 else 3
	local traveled = if first == 3 then flatDistance(path[1], path[2]) else 0
	for i = first, #path - 2 do
		traveled += flatDistance(path[i - 1], path[i])
		-- judge the first junction from where the player actually is, not from the point where the
		-- route joins the road: that short stub would turn "straight on" into a left or right
		local from = if i == first then path[1] else path[i - 1]
		local into = Vector3.new(path[i].X - from.X, 0, path[i].Z - from.Z)
		local out = Vector3.new(path[i + 1].X - path[i].X, 0, path[i + 1].Z - path[i].Z)
		if into.Magnitude > 1 and out.Magnitude > 1 then
			local cos = into.Unit:Dot(out.Unit)
			if cos < math.cos(math.rad(35)) then
				local right = into:Cross(out).Y < 0
				if cos < math.cos(math.rad(150)) then
					return "Make a U-turn", `in {Theme.distance(traveled)}`, 180, total
				end
				return if right then "Turn right" else "Turn left", `in {Theme.distance(traveled)}`, if right then 90 else -90, total
			end
		end
	end
	return "Continue", `{Theme.distance(total)} to {destinationName}`, 0, total
end

local function drawRoute()
	routeLayer:ClearAllChildren()
	if routeKind ~= "road" then
		-- by water or air the whole way is the route
		for i = 1, #route - 1 do
			segment(routeLayer, route[i], route[i + 1], 12, routeColor)
		end
		return
	end
	for i = 2, #route - 1 do
		segment(routeLayer, route[i], route[i + 1], 12, routeColor)
	end
	-- dashed-looking walk legs on and off the road, thinner
	if #route >= 2 then
		segment(routeLayer, route[1], route[2], 6, routeColor).BackgroundTransparency = 0.4
		segment(routeLayer, route[#route - 1], route[#route], 6, routeColor).BackgroundTransparency = 0.4
	end
end

---------------------------------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------------------------------

-- Routes to whichever target counts now: a place the player picked, else the job's.
local function applyTarget()
	local target = chosenTarget or eventTarget or jobTarget
	local position = if target then target.position else nil
	destination = position
	destinationName = if target then target.name else ""
	routeColor = if target then target.color else C.Dropoff
	routeTimer = math.huge
	route = {}
	if routeLayer then
		routeLayer:ClearAllChildren()
	end
	if pin then
		pin.Visible = position ~= nil
		pin.BackgroundColor3 = routeColor
		if position then
			pin.Position = toMap(position)
		end
	end
	if turnChip then
		turnChip.BackgroundColor3 = routeColor
	end
	if placesButton then
		placesButton.Text = if chosenTarget then "Clear" else "Places"
	end
end

-- The job's destination (nil clears it). `color` matches the job stage: pickup amber, dropoff
-- cyan. A place the player picked still comes first until they get there or clear it.
function GpsApp.setDestination(position: Vector3?, name: string?, color: Color3?)
	jobTarget = if position then { position = position, name = name or "", color = color or C.Dropoff } else nil
	applyTarget()
end

-- Where a server event is taking the player, ahead of the job (nil: nowhere). A place they picked
-- still comes first. `group`: whose it is (another's stays until that lets go of it).
local eventGroup = ""
function GpsApp.setEventTarget(position: Vector3?, name: string?, color: Color3?, group: string?)
	local from = group or "event"
	if from ~= eventGroup then
		if not position then
			return
		end
		eventGroup = from
	end
	local before = eventTarget
	if not before and not position then
		return
	end
	eventTarget = if position then { position = position, name = name or "", color = color or C.Dropoff } else nil
	-- (a crate on the move is sent every second; the route only needs redoing once it's gone some way)
	if before and position and not chosenTarget and before.name == name and (before.position - position).Magnitude < 40 then
		eventTarget = before
		return
	end
	applyTarget()
end

-- Routes to a place (from the Places list), or back to the job with nil.
function GpsApp.choosePlace(place: Place?)
	if place then
		local style = PLACE_STYLE[place.kind]
		chosenTarget = { position = place.position, name = place.name, color = if style then style.color else C.Dropoff }
	else
		chosenTarget = nil
	end
	applyTarget()
end

-- Where the GPS is taking the player now (a place they picked, else the job's), its name and
-- color; nil when nowhere (v0.6: the flight display points at it).
function GpsApp.destination(): (Vector3?, string, Color3)
	return destination, destinationName, routeColor
end

-- The boat's route by water (BoatRoute), or nil when there's none: the GPS follows it while
-- the player is in a boat.
function GpsApp.setWaterRoute(path: { Vector3 }?)
	waterRoute = path
	routeTimer = math.huge
end

-- The places the GPS knows about (tests and the Places list).
function GpsApp.places(): { Place }
	return places
end

-- (v0.6) Routes to a spot the player picked on the full map, or clears it with nil.
function GpsApp.chooseWaypoint(position: Vector3?)
	chosenTarget = if position then { position = position, name = "Waypoint", color = WAYPOINT_COLOR } else nil
	applyTarget()
end

-- Whether the player picked somewhere (a place or a waypoint) the GPS goes to before the job.
function GpsApp.hasChoice(): boolean
	return chosenTarget ~= nil
end

-- Loads the map if it isn't yet; whether it's there (the full map waits on it).
function GpsApp.ensureMap(): boolean
	if not mapBuilt and roadLayer then
		buildMap()
	end
	return mapBuilt
end

-- Draws the map into `layer`, at GpsApp.SCALE map pixels per stud (the full map).
function GpsApp.drawBase(layer: Instance)
	drawBase(layer)
end

GpsApp.SCALE = SCALE
GpsApp.PLACE_STYLE = PLACE_STYLE

-- The road route between two points (the full map draws it).
function GpsApp.routeBetween(from: Vector3, to: Vector3): { Vector3 }
	return findRoute(from, to)
end

-- Clears a picked place or waypoint once the player has reached it (every frame, phone open or
-- not, so the pin in the world goes when they get there).
function GpsApp.checkArrival(position: Vector3)
	if chosenTarget and flatDistance(position, chosenTarget.position) <= ARRIVE_DISTANCE then
		chosenTarget = nil
		arrivedUntil = os.clock() + 3
		applyTarget()
	end
end

local function closePlaces()
	if placesPanel then
		placesPanel.Visible = false
	end
end

-- The Places list: every place, nearest first, with how far it is; picking one routes there.
local function openPlaces()
	if not placesPanel then
		return
	end
	for _, child in placesList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(placeDistances)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local here = if root then root.Position else Vector3.zero
	local sorted = table.clone(places)
	table.sort(sorted, function(a, b)
		return (a.position - here).Magnitude < (b.position - here).Magnitude
	end)
	if #sorted == 0 then
		Theme.label({ Text = "No places on the map yet.", TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 30), Parent = placesList })
	end
	for i, place in sorted do
		local style = PLACE_STYLE[place.kind]
		local row = Theme.button({
			Name = place.name,
			Text = "",
			LayoutOrder = i,
			BackgroundColor3 = Theme.Phone.Card,
			Size = UDim2.new(1, 0, 0, 48),
			Parent = placesList,
		})
		local badge = Theme.new("Frame", {
			BackgroundColor3 = style.color,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(32, 32),
			Position = UDim2.fromOffset(8, 8),
			Parent = row,
		}, { Theme.corner(16) })
		Theme.label({ Text = style.glyph, Font = F.Heavy, TextSize = 17, TextColor3 = Color3.fromRGB(20, 22, 30), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = badge })
		-- (a long name shrinks to fit rather than trailing off)
		local nameLabel = Theme.label({ Text = place.name, Font = F.Bold, TextScaled = true, TextTruncate = Enum.TextTruncate.None, Size = UDim2.new(1, -110, 0, 18), Position = UDim2.fromOffset(48, 7), Parent = row })
		Theme.new("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 8, Parent = nameLabel })
		Theme.label({ Text = style.label, TextSize = 11, TextColor3 = C.TextDim, Size = UDim2.new(1, -110, 0, 14), Position = UDim2.fromOffset(48, 26), Parent = row })
		local distanceLabel = Theme.label({ Text = Theme.distance((place.position - here).Magnitude), Font = F.Bold, TextSize = 12, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(56, 48), Position = UDim2.new(1, -64, 0, 0), Parent = row })
		table.insert(placeDistances, { label = distanceLabel, position = place.position })
		row.Activated:Connect(function()
			GpsApp.choosePlace(place)
			closePlaces()
		end)
	end
	placesPanel.Visible = true
end

-- Patrol cars from the police scanner (server: MarketService); an empty list clears them.
function GpsApp.setPatrols(list: { { position: Vector3, state: string } })
	patrols = list
	lastScan = os.clock()
	if not patrolLayer then
		return
	end
	for i, patrol in list do
		local d = patrolDots[i]
		if not d then
			d = dot(patrolLayer, patrol.position, 30, C.Police)
			d.ZIndex = 4
			Theme.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = d })
			patrolDots[i] = d
		end
		d.Visible = true
		d.Position = toMap(patrol.position)
		d.BackgroundColor3 = PATROL_COLORS[patrol.state] or C.Police
	end
	for i = #list + 1, #patrolDots do
		patrolDots[i].Visible = false
	end
end

-- Marks on the map (a heist's guards and cameras, or with `group` something else's); an empty list
-- clears that group's.
function GpsApp.setMarks(own: { Mark }, group: string?)
	markGroups[group or "heist"] = own
	local list: { Mark } = {}
	for _, members in markGroups do
		table.move(members, 1, #members, #list + 1, list)
	end
	marks = list
	if not patrolLayer then
		return
	end
	for i, mark in list do
		local d = markDots[i]
		if not d then
			d = dot(patrolLayer, mark.position, 12, mark.color)
			d.ZIndex = 4
			Theme.new("UIStroke", { Color = Color3.fromRGB(20, 14, 36), Thickness = 2, Parent = d })
			markDots[i] = d
		end
		d.Visible = true
		d.Position = toMap(mark.position)
		d.Size = UDim2.fromOffset(mark.size or 12, mark.size or 12)
		d.BackgroundColor3 = mark.color
	end
	for i = #list + 1, #markDots do
		markDots[i].Visible = false
	end
end

-- A tinted rectangle (or circle) over `size` studs of the map around `center`, on `layer`.
function GpsApp.drawZone(layer: Instance, area: Zone): Frame
	return Theme.new("Frame", {
		Name = "Zone",
		BackgroundColor3 = area.color,
		BackgroundTransparency = if area.faint then 0.86 else 0.72,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = toMap(area.center),
		Size = UDim2.fromOffset(area.size.X * SCALE, area.size.Y * SCALE),
		Parent = layer,
	}, {
		if area.round then Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) else Theme.corner(20),
		Theme.new("UIStroke", { Color = area.color, Thickness = if area.faint then 3 else 5, Transparency = if area.faint then 0.4 else 0 }),
	})
end

local function drawZones()
	if not zoneLayer then
		return
	end
	zoneLayer:ClearAllChildren()
	for _, area in zones do
		GpsApp.drawZone(zoneLayer, area)
	end
end

-- Marks whole areas of the map, in place of that group's last ones.
function GpsApp.setZones(areas: { Zone }, group: string)
	zoneGroups[group] = areas
	zones = {}
	for _, members in zoneGroups do
		table.move(members, 1, #members, #zones + 1, zones)
	end
	drawZones()
end

function GpsApp.zones(): { Zone }
	return zones
end

function GpsApp.marks(): { Mark }
	return marks
end

function GpsApp.build(page: Frame, openFullMap: (() -> ())?)
	-- next-turn card
	local card = Theme.new("Frame", {
		BackgroundColor3 = Theme.Phone.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 64),
		Parent = page,
	}, { Theme.corner(14) })
	turnChip = Theme.new("Frame", {
		BackgroundColor3 = routeColor,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.fromOffset(10, 10),
		Parent = card,
	}, { Theme.corner(14) })
	turnArrow = Theme.label({
		Text = "▲",
		Font = F.Heavy,
		TextSize = 22,
		TextColor3 = Color3.fromRGB(16, 16, 20),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = turnChip,
	})
	turnTitle = Theme.label({ Font = F.Bold, TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -74, 0, 22), Position = UDim2.fromOffset(64, 12), Parent = card })
	turnSub = Theme.label({ TextSize = 13, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -74, 0, 16), Position = UDim2.fromOffset(64, 36), Parent = card })

	-- the map
	mapView = Theme.new("CanvasGroup", {
		BackgroundColor3 = MAP_COLORS.water,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -148),
		Position = UDim2.fromOffset(0, 72),
		Parent = page,
	}, { Theme.corner(14) })
	-- the player sits low on the map so more of the road ahead shows
	pivot = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		Position = UDim2.fromScale(0.5, 0.68),
		Parent = mapView,
	})
	zoom = Theme.new("UIScale", { Scale = ZOOM_ON_FOOT, Parent = pivot })
	world = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = pivot })
	roadLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	zoneLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	drawZones()
	routeLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	placeLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	patrolLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	mates = MateBlips.layer(patrolLayer, SCALE)
	pin = Theme.new("Frame", {
		Visible = false,
		BackgroundColor3 = routeColor,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(26, 26),
		ZIndex = 3,
		Parent = world,
	}, { Theme.corner(13), Theme.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3 }) })
	-- the player arrow stays put; the map turns under it
	Theme.label({
		Text = "▲",
		Font = F.Heavy,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = Color3.fromRGB(30, 90, 200),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.fromScale(0.5, 0.68),
		ZIndex = 5,
		Parent = mapView,
	})
	compass = Theme.label({
		Text = "N",
		Font = F.Heavy,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.2,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		ZIndex = 5,
		Parent = mapView,
	})
	Theme.corner(11).Parent = compass
	-- shows while the scanner is feeding the map
	scannerChip = Theme.label({
		Visible = false,
		Font = F.Bold,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(124, 20),
		-- bottom left, clear of the N badge that rides the edge
		Position = UDim2.new(0, 8, 1, -28),
		ZIndex = 5,
		Parent = mapView,
	})
	Theme.corner(10).Parent = scannerChip
	-- Places, in the map's top right: pick somewhere to go (or clear the place picked, back to
	-- the job)
	placesButton = Theme.button({
		Name = "PlacesButton",
		Text = "Places",
		TextSize = 13,
		BackgroundColor3 = C.Accent,
		TextColor3 = C.OnAccent,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(66, 28),
		Position = UDim2.new(1, -8, 0, 8),
		ZIndex = 6,
		Parent = mapView,
	})
	-- (v0.6) the whole map, full screen, top left
	local fullButton = Theme.button({
		Name = "FullMapButton",
		Text = "Full map",
		TextSize = 13,
		AnchorPoint = Vector2.new(0, 0),
		Size = UDim2.fromOffset(78, 28),
		Position = UDim2.fromOffset(8, 8),
		ZIndex = 6,
		Parent = mapView,
	})
	fullButton.Activated:Connect(function()
		if openFullMap then
			openFullMap()
		end
	end)
	placesButton.Activated:Connect(function()
		if chosenTarget then
			GpsApp.choosePlace(nil)
		elseif placesPanel.Visible then
			closePlaces()
		else
			openPlaces()
		end
	end)
	Remotes.event("ScannerUpdate").OnClientEvent:Connect(function(list: unknown)
		if typeof(list) == "table" then
			GpsApp.setPatrols(list :: any)
		end
	end)

	-- speed and trip info
	local info = Theme.new("Frame", {
		BackgroundColor3 = Theme.Phone.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 68),
		Position = UDim2.new(0, 0, 1, -68),
		Parent = page,
	}, { Theme.corner(14) })
	limitSign = Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(40, 52),
		Position = UDim2.fromOffset(8, 8),
		Parent = info,
	}, { Theme.corner(5) })
	limitStroke = Theme.new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2, Parent = limitSign })
	for i, word in { "SPEED", "LIMIT" } do
		Theme.label({
			Text = word,
			Font = F.Heavy,
			TextSize = 8,
			TextColor3 = Color3.new(0, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 9),
			Position = UDim2.fromOffset(0, 3 + (i - 1) * 9),
			Parent = limitSign,
		})
	end
	Theme.label({
		Text = tostring(LIMIT_MPH),
		Font = F.Heavy,
		TextSize = 24,
		TextColor3 = Color3.new(0, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.fromOffset(0, 22),
		Parent = limitSign,
	})
	speedValue = Theme.label({ Font = F.Bold, TextSize = 28, Size = UDim2.fromOffset(56, 30), Position = UDim2.fromOffset(56, 10), Parent = info })
	Theme.caption("mph", { Size = UDim2.fromOffset(56, 12), Position = UDim2.fromOffset(57, 42), Parent = info })
	remainingLabel = Theme.label({ Font = F.Bold, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, -124, 0, 20), Position = UDim2.fromOffset(112, 12), Parent = info })
	destLabel = Theme.label({ TextSize = 12, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -124, 0, 16), Position = UDim2.fromOffset(112, 36), Parent = info })

	-- (measured when it changes: reading a size every frame makes Roblox lay everything out again)
	local function measure()
		local size = mapView.AbsoluteSize
		compassRadius = math.min(size.X, size.Y) / 2 - 16
		-- the phone is scaled to the screen; the map's own pixels aren't
		local phoneScale = limitSign.AbsoluteSize.X / 40
		if phoneScale > 0.05 then
			local corner = Vector2.new(size.X * 0.5, size.Y * 0.68).Magnitude / phoneScale
			local reach = corner / (SCALE * ZOOM_DRIVING)
			if math.abs(reach - viewReach) > 1 then
				viewReach = reach
				piecesFrom = nil
			end
		end
	end
	mapView:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	task.defer(measure)

	-- the Places list, over the map
	placesPanel = Theme.new("Frame", {
		Name = "PlacesPanel",
		Visible = false,
		BackgroundColor3 = Theme.Phone.Screen,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -72),
		Position = UDim2.fromOffset(0, 72),
		ZIndex = 10,
		Parent = page,
	}, { Theme.corner(14) })
	Theme.label({ Text = "Places", Font = F.Bold, TextSize = 18, ZIndex = 10, Size = UDim2.new(1, -80, 0, 30), Position = UDim2.fromOffset(4, 0), Parent = placesPanel })
	-- back to the map (the list covers the Places button)
	local back = Theme.button({
		Name = "PlacesBack",
		Text = "Back",
		TextSize = 13,
		BackgroundColor3 = C.Accent,
		TextColor3 = C.OnAccent,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(66, 26),
		Position = UDim2.new(1, -4, 0, 2),
		ZIndex = 11,
		Parent = placesPanel,
	})
	back.Activated:Connect(closePlaces)
	placesList = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Size = UDim2.new(1, 0, 1, -36),
		Position = UDim2.fromOffset(0, 34),
		ZIndex = 10,
		Parent = placesPanel,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = placesList })
end

-- Called every frame while the GPS page is showing.
function GpsApp.update(dt: number)
	-- the Places list's distances follow the player
	placesTick += dt
	if placesTick >= 0.5 and placesPanel and placesPanel.Visible then
		placesTick = 0
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			for _, live in placeDistances do
				live.label.Text = Theme.distance((live.position - root.Position).Magnitude)
			end
		end
	end
	if not mapBuilt then
		buildMap()
		if not mapBuilt then
			turnTitle.Text = "No signal"
			turnSub.Text = "Waiting for the map…"
			return
		end
		if destination then
			GpsApp.setDestination(destination, destinationName, routeColor)
		end
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end
	local seat = humanoid.SeatPart
	local position = root.Position
	local velocity = if seat then seat.AssemblyLinearVelocity else root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude

	-- heading-up: in a car follow the car, on foot follow the camera
	local look = if seat then seat.CFrame.LookVector else (workspace.CurrentCamera :: Camera).CFrame.LookVector
	local heading = math.deg(math.atan2(look.X, -look.Z))
	-- got to the place the player picked: back to the job
	GpsApp.checkArrival(position)
	mapTick += dt
	if mapTick >= MAP_EVERY then
		local step = math.min(mapTick, 0.5)
		mapTick = 0
		showPieces(position)
		pivot.Rotation = -heading
		world.Position = UDim2.fromOffset(-position.X * SCALE, -position.Z * SCALE)
		local targetZoom = if seat then ZOOM_DRIVING + (ZOOM_ON_FOOT - ZOOM_DRIVING) * (1 - math.clamp(speed / 80, 0, 1)) else ZOOM_ON_FOOT
		if math.abs(targetZoom - zoom.Scale) > 0.002 then
			zoom.Scale += (targetZoom - zoom.Scale) * math.min(1, step * 2)
		end
		-- place pins stay upright and the same size whatever the zoom
		local pinSize = UDim2.fromOffset(18 / zoom.Scale, 18 / zoom.Scale)
		for _, pinFrame in placePins do
			pinFrame.Rotation = heading
			pinFrame.Size = pinSize
		end
		mates.update(zoom.Scale, heading)
		-- the N badge rides the map edge on the north side: screen up turned by the map's rotation
		local north = math.rad(-heading)
		compass.Position = UDim2.new(0.5, compassRadius * math.sin(north), 0.5, -compassRadius * math.cos(north))
	end

	-- the scanner: chase cars flash, everything clears if the feed stops
	local scanning = os.clock() - lastScan < SCANNER_STALE_SECONDS
	if not scanning and #patrols > 0 then
		patrols = {}
		for _, d in patrolDots do
			d.Visible = false
		end
	end
	scannerChip.Visible = scanning
	if scanning then
		local chasing = 0
		local flash = os.clock() % 0.6 < 0.3
		for i, patrol in patrols do
			if patrol.state == "Pursuing" then
				chasing += 1
				patrolDots[i].BackgroundColor3 = if flash then C.Wanted else C.Police
			end
		end
		scannerChip.Text = if chasing > 0 then `SCANNER · {chasing} chasing` else `SCANNER · {#patrols} patrols`
		scannerChip.TextColor3 = if chasing > 0 then C.Wanted else C.Police
	end

	-- speed against the limit (v0.6 a road limit: no sign in a boat or plane, where there's none)
	local mph = math.floor(speed * Config.Vehicles.MphPerStud + 0.5)
	local craftType = seat and seat.Parent and seat.Parent:GetAttribute("VehicleType")
	local craft = craftType == "Boat" or craftType == "Plane"
	local over = seat ~= nil and not craft and speed > Config.Heat.SpeedingThreshold
	limitSign.Visible = not craft
	speedValue.Text = tostring(mph)
	speedValue.TextColor3 = if over then C.Wanted else C.Text
	limitStroke.Color = if over then C.Wanted else Color3.new(0, 0, 0)
	limitStroke.Thickness = if over then 4 else 2

	-- route and directions
	local target = destination
	if not target then
		local arrived = os.clock() < arrivedUntil
		turnTitle.Text = if arrived then "You've arrived" else "No destination"
		turnSub.Text = if arrived then "Pick another place, or take a contract" else "Tap Places, or take a contract"
		turnArrow.Rotation = 0
		turnChip.BackgroundColor3 = C.TextDim
		remainingLabel.Text = ""
		destLabel.Text = ""
		return
	end
	routeTimer += dt
	if routeTimer > 0.5 then
		routeTimer = 0
		local vehicle = seat and seat.Parent
		local kind = vehicle and vehicle:GetAttribute("VehicleType")
		if kind == "Boat" and waterRoute and #waterRoute >= 2 then
			routeKind = "water"
			route = table.clone(waterRoute)
		elseif kind == "Plane" then
			routeKind = "air"
			route = { position, target }
		else
			routeKind = "road"
			route = findRoute(position, target)
		end
		drawRoute()
	end
	if #route >= 2 then
		route[1] = position
		local title, sub, arrow, remaining = directions(route)
		turnTitle.Text = title
		turnSub.Text = sub
		turnArrow.Rotation = arrow
		turnChip.BackgroundColor3 = routeColor
		-- ETA at the current speed, or a typical one when crawling
		local pace = math.max(speed, if seat then 40 else 14)
		local minutes = math.max(1, math.ceil(remaining / pace / 60))
		remainingLabel.Text = `{Theme.distance(remaining)} · {minutes} min`
		destLabel.Text = destinationName
	end
end

return GpsApp
