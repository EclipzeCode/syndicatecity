--!strict
-- The tales' places on the map: where each stands, the track to it, its sign, its name on the map, and
-- what has to go from where it's built. They're put up when a server starts (nothing's saved in the map).

local CollectionService = game:GetService("CollectionService")

local Approach = require(script.Parent.Parent.Vehicles.Approach)
local Pieces = require(script.Parent.Pieces)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)

local TalePlaces = {}

local WATER = -8
local INK = Color3.fromRGB(62, 52, 58)

type Stand = { piece: string, at: Vector3, yaw: number, night: boolean? }
type Place = {
	name: string,
	-- what the map calls it (none: it's part of another, or not somewhere to be told of)
	map: string?,
	-- the first is the place itself: its spots are the place's
	stands: { Stand },
	-- a track from the road (its first point's on the road's edge, its first stretch square to it), what
	-- it's made of, how high the road is there (none: it doesn't start at one), and the words on the sign
	-- where it leaves
	track: { Vector3 }?,
	look: Approach.Look?,
	road: number?,
	round: boolean?,
	lift: number?,
	signAt: Vector3?,
	sign: string?,
	-- words on the place's own board, and their size and color
	board: { any }?,
	-- a ramp up onto it: its foot, the edge it meets, how wide
	ramp: { any }?,
}

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

TalePlaces.List = {
	light = {
		name = "the Harbor Light", map = "Harbor Light",
		stands = { { piece = "HarborLight", at = v(3750, 1.2, -1000), yaw = 90 } },
	},
	cottage = {
		name = "Halden Cottage", map = "Halden Cottage", sign = "Halden",
		stands = { { piece = "HaldenCottage", at = v(3400, 0, 420), yaw = 0 }, { piece = "HaldenDock", at = v(3488, 0, 370), yaw = -90, night = true } },
		track = { v(3300, 0, 270.3), v(3300, 0, 370), v(3476, 0, 370) }, road = 0.4,
	},
	boathouse = {
		name = "Voss's boathouse", map = "Voss's Boathouse",
		stands = { { piece = "VossBoathouse", at = v(3500, 0, -1290), yaw = 90 } },
		track = { v(3420, 0, -1250.5), v(3420, 0, -1290), v(3466, 0, -1290) }, road = 1.2,
		board = { "HARBOR MASTER", v(9, 1.5, 0.1), Color3.fromRGB(56, 78, 118) },
	},
	skerry = {
		name = "the Skerry", map = "The Skerry",
		stands = { { piece = "Skerry", at = v(4250, WATER, -1000), yaw = 90 }, { piece = "BellBuoy", at = v(4176, WATER, -1046), yaw = 0 } },
	},
	marlow = {
		name = "Marlow House", map = "Marlow House",
		stands = { { piece = "MarlowHouse", at = v(-1500, 0, 790), yaw = 0 }, { piece = "MarlowGrounds", at = v(-1500, 0, 790), yaw = 0, night = true } },
		track = { v(-1509.2, 0, 532.4), v(-1500, 0, 640), v(-1500, 0, 677) }, road = 0.48, look = "gravel",
	},
	visitors = {
		name = "the visitors' building", map = "Visitors",
		stands = { { piece = "VisitBuilding", at = v(-1770, 0, 365), yaw = 0 } },
		track = { v(-1708, 0, 331.4), v(-1734, 0, 330) }, road = 0.4, look = "asphalt",
		board = { "VISITORS", v(14, 1.7, 0.1), Color3.fromRGB(240, 232, 214) },
	},
	mill = {
		name = "Ada's Mill", map = "Ada's Mill", sign = "Tully's Mill",
		stands = { { piece = "MillBurned", at = v(-2470, 0, -1700), yaw = -90 } },
		track = { v(-2196, 0, -1500), v(-2262, 0, -1508), v(-2310, 0, -1590), v(-2360, 0, -1672), v(-2424, 0, -1697) }, road = 0.25, round = true,
	},
	lookout = {
		name = "the fire lookout", map = "Fire Lookout", sign = "Lookout",
		stands = { { piece = "FireLookout", at = v(-2640, 14, -1500), yaw = -90 } },
		track = { v(-2290, 0, -1555), v(-2370, 0, -1580), v(-2470, 0, -1562), v(-2600, 0, -1506) }, lift = -0.05, round = true, signAt = v(-2322, 0, -1552),
	},
	cabin = {
		name = "Boone's cabin", map = "Boone's Cabin", sign = "Tully",
		stands = { { piece = "BooneCabin", at = v(-3190, 0, -490), yaw = 180 } },
		track = { v(-3133.5, 0, -391.5), v(-3180, 0, -448), v(-3189, 0, -466) }, road = 0.4, round = true, lift = 0.05,
	},
	camp = {
		name = "the camp in the north woods",
		stands = { { piece = "CutterCamp", at = v(170, 0, -1880), yaw = 180, night = true } },
	},
	speedway = {
		name = "the old speedway", map = "Old Speedway", sign = "Speedway",
		stands = { { piece = "Speedway", at = v(-300, 0, 780), yaw = 180 } },
		track = { v(-160, 0, 448), v(-160, 0, 519), v(-182.5, 0, 621.7) }, road = 0.48,
		board = { "PRAIRIE SPEEDWAY", v(34, 2.6, 0.1), Color3.fromRGB(196, 84, 70) },
		ramp = { v(-182.5, 0.2, 621.7), v(-192.1, 5.85, 665.7), 16 },
	},
	hives = {
		name = "the hives", map = "The Hives",
		stands = { { piece = "Hives", at = v(-2220, 0, -50), yaw = 0 } },
		track = { v(-2266, 0, -148), v(-2247, 0, -91) }, road = 0.4, round = true,
		board = { "HONEY\nPLEASE KNOCK", v(4.6, 1.8, 0.1), Color3.fromRGB(150, 96, 40) },
	},
} :: { [string]: Place }

local folder: Folder
local built: { [string]: { Pieces.Piece } } = {}
local signs: { [string]: Model } = {}

local function rayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = true
	return params
end

local function groundAt(at: Vector3): Vector3
	local hit = workspace:Raycast(Vector3.new(at.X, 140, at.Z), Vector3.new(0, -260, 0), rayParams())
	return if hit then hit.Position else at
end

-- Trees, rocks and the like where something's to go: whole models, however little of them is in the way.
local KEEP: { [string]: boolean } = { RoadGraph = true, GpsAreas = true }
local function clear(box: CFrame, size: Vector3, tall: number): number
	local map = workspace:FindFirstChild("Map")
	if not map then
		return 0
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	local count = 0
	for _, p in workspace:GetPartBoundsInBox(box * CFrame.new(0, tall / 2, 0), Vector3.new(size.X, tall, size.Z), params) do
		if not p.Parent then
			continue
		end
		-- the ground, roads and quays stay
		if p.Size.X * p.Size.Z > 900 or string.find(p.Name, "Road") or string.find(p.Name, "Junction") then
			continue
		end
		local top: Instance = p
		local above = p.Parent
		while above and above ~= map and above:IsA("Model") and not KEEP[above.Name] do
			local _, extent = above:GetBoundingBox()
			if math.max(extent.X, extent.Z) > 60 then
				break
			end
			top = above
			above = above.Parent
		end
		top:Destroy()
		count += 1
	end
	return count
end

local function label(areas: Instance, text: string, at: Vector3)
	local value = Instance.new("Vector3Value")
	value.Name = "TalePlace"
	value.Value = at
	value:SetAttribute("Kind", "place")
	value:SetAttribute("Text", text)
	value.Parent = areas
end

local function trackOnMap(areas: Instance, a: Vector3, b: Vector3)
	local value = Instance.new("Vector3Value")
	value.Name = "TaleTrack"
	value.Value = (a + b) / 2
	value:SetAttribute("Kind", "dirt")
	value:SetAttribute("Size", Vector2.new(22, ((b - a) * Vector3.new(1, 0, 1)).Magnitude + 16))
	value:SetAttribute("Yaw", math.atan2(b.X - a.X, b.Z - a.Z))
	value.Parent = areas
end

local function put(id: string, stand: Stand): Pieces.Piece
	local at = CFrame.new(stand.at) * CFrame.Angles(0, math.rad(stand.yaw), 0)
	return Pieces.make(stand.piece, at, folder, { nightGlow = stand.night })
end

-- Where Voss has his coffee: a cart on the quay, with an umbrella.
local function coffeeCart(parent: Instance)
	local cart = Instance.new("Model")
	cart.Name = "CoffeeCart"
	local at = CFrame.new(3367, 1.2, -1146) * CFrame.Angles(0, math.rad(-90), 0)
	local teal, cream, dark, brass = Color3.fromRGB(70, 150, 158), Color3.fromRGB(246, 236, 212), Color3.fromRGB(62, 52, 58), Color3.fromRGB(206, 164, 84)
	PropKit.part(cart, "Body", Vector3.new(6, 2.4, 3), at * CFrame.new(0, 2, 0), teal)
	PropKit.part(cart, "Counter", Vector3.new(6.6, 0.3, 3.6), at * CFrame.new(0, 3.35, 0), cream)
	PropKit.part(cart, "Panel", Vector3.new(5, 1.4, 0.16), at * CFrame.new(0, 2.05, -1.56), cream)
	for _, x in { -2, 2 } do
		PropKit.part(cart, "Wheel", Vector3.new(0.5, 1.9, 1.9), at * CFrame.new(x * 1.62, 0.95, 0.4), dark, Enum.PartType.Cylinder)
	end
	PropKit.part(cart, "Machine", Vector3.new(2, 1.4, 1.4), at * CFrame.new(1.5, 4.2, 0.6), brass)
	PropKit.rod(cart, "Urn", 1.5, 0.9, at * CFrame.new(-1.9, 3.5, 0.6), brass)
	for i = 0, 2 do
		PropKit.rod(cart, "Cup", 0.45, 0.38, at * CFrame.new(-0.7 + i * 0.6, 3.5, -0.6), cream)
	end
	PropKit.rod(cart, "Pole", 6.2, 0.22, at * CFrame.new(-0.2, 3.4, 1.3), dark)
	for i = 0, 7 do
		local turn = CFrame.Angles(0, math.rad(i * 45), 0)
		PropKit.part(cart, "Shade", Vector3.new(2.9, 0.16, 3.7), at * CFrame.new(-0.2, 9.1, 1.3) * turn * CFrame.new(0, 0, -1.75) * CFrame.Angles(math.rad(-18), 0, 0), if i % 2 == 0 then teal else cream)
	end
	PropKit.words(cart, Vector3.new(4.6, 1.1, 0.1), at * CFrame.new(0, 2.05, -1.66), "COFFEE", dark, "CartWords")
	cart.Parent = parent
end

function TalePlaces.build()
	folder = Instance.new("Folder")
	folder.Name = "TalePlaces"
	folder.Parent = workspace
	local map = workspace:FindFirstChild("Map")
	local areas = map and map:FindFirstChild("GpsAreas")
	local old = map and map:FindFirstChild("Lighthouse", true)
	if old then
		old:Destroy()
	end
	for id, place in TalePlaces.List do
		built[id] = {}
		for _, stand in place.stands do
			-- (measured from the list first, so what's in the way goes before it's there)
			local piece = put(id, stand)
			local box, size = piece.model:GetBoundingBox()
			local floor = CFrame.new(box.X, math.max(stand.at.Y, WATER) + 0.6, box.Z) * box.Rotation
			if id ~= "light" then
				clear(floor, size - Vector3.new(2, 0, 2), 40)
			end
			table.insert(built[id], piece)
			task.wait()
		end
		local track = place.track
		if track then
			for i = 1, #track - 1 do
				local a, b = track[i], track[i + 1]
				local middle = groundAt((a + b) / 2)
				clear(CFrame.lookAt(middle + Vector3.new(0, 1.2, 0), Vector3.new(b.X, middle.Y + 1.2, b.Z)), Vector3.new(15, 1, (b - a).Magnitude), 10)
				if areas then
					trackOnMap(areas, a, b)
				end
			end
			local wide = if place.ramp then place.ramp[3] else 14
			if place.road then
				Approach.openCurb(track[1], wide + 14)
			end
			Approach.lay(folder, track, {
				wide = wide, look = place.look, lift = place.lift, round = place.round,
				roadTop = place.road, flare = if place.road then 7 else nil, under = if place.road then 2.5 else nil,
				endTop = if place.ramp then place.ramp[1].Y else nil,
			})
			if place.sign then
				local a, b = track[1], track[2]
				local along = CFrame.lookAt(a, Vector3.new(b.X, a.Y, b.Z))
				local foot = groundAt(place.signAt or (along * CFrame.new(11, 0, -18)).Position)
				-- (its point's to its left as it's read, coming from the road)
				local sign = Pieces.make("TrailSign", CFrame.lookAt(foot, foot - along.LookVector), folder, { scale = 1.7 })
				PropKit.words(sign.model, Vector3.new(3.2, 1.1, 0.1), sign.spots.Words * CFrame.new(0, 0, -0.06), place.sign, INK, "SignWords")
				signs[id] = sign.model
			end
		end
		if place.ramp then
			Approach.ramp(folder, place.ramp[1], place.ramp[2], place.ramp[3], place.look)
		end
		if place.board then
			local at
			for _, piece in built[id] do
				at = at or piece.spots.Sign
			end
			if at then
				PropKit.words(folder, place.board[2], at, place.board[1], place.board[3], "BoardWords")
			end
		end
		if place.map and areas then
			label(areas, place.map, place.stands[1].at)
		end
	end
	-- the harbor light's lamp, for the beam (client: HarborController): there from anywhere on the bay
	local tower = built.light[1]
	local lamp = Instance.new("Model")
	lamp.Name = "HarborLamp"
	lamp.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local bulb = PropKit.hidden(lamp, "HarborLamp", Vector3.one * 0.4, tower.spots.Lamp)
	bulb:SetAttribute("Flowers", tower.spots.Door * CFrame.new(2.6, -0.9, 1.5))
	CollectionService:AddTag(bulb, "HarborLamp")
	lamp.Parent = folder
	coffeeCart(folder)
	-- Marlow House's gate post, by its own spot; its ledger room's dug out under it
	local grounds = built.marlow[2]
	PropKit.words(folder, Vector3.new(9, 2.2, 0.1), grounds.spots.Sign, "MARLOW HOUSE", Color3.fromRGB(150, 116, 56), "BoardWords")
	local home = CFrame.new(TalePlaces.List.marlow.stands[1].at)
	workspace.Terrain:FillBlock(home * CFrame.new(27.5, -6.4, 14.5), Vector3.new(44, 14, 34), Enum.Material.Air)
end

-- A place's named spot, wherever in it that is. Fails if there's none: a tale would be lost without it.
function TalePlaces.spot(id: string, name: string): CFrame
	local place = TalePlaces.List[id]
	assert(place, `no place called {id}`)
	for _, stand in place.stands do
		local spots = Pieces.spots(stand.piece, CFrame.new(stand.at) * CFrame.Angles(0, math.rad(stand.yaw), 0))
		if spots[name] then
			return spots[name]
		end
	end
	error(`{id} has no spot called {name}`)
end

function TalePlaces.piece(id: string, index: number?): Pieces.Piece?
	local list = built[id]
	return list and list[index or 1]
end

function TalePlaces.folder(): Folder
	return folder
end

-- (kept for what comes and goes with the tales: anything of theirs a client hides or shows)
TalePlaces.Tag = "TalePiece"
function TalePlaces.tag(instance: Instance, state: string)
	instance:SetAttribute("TaleState", state)
	CollectionService:AddTag(instance, TalePlaces.Tag)
end

return TalePlaces
