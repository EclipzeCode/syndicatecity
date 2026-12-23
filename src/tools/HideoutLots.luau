--!strict
-- The hideouts' doors and the small stashes on the map (server: HideoutService). build() makes
-- (or rebuilds) Workspace.Map.Hideouts and touches nothing else:
--   doors, tagged HideoutDoor (attributes Kind, DisplayName), facing out: a steel side door on
--     each of six warehouses, a street door on six downtown offices, and eight cabins of their own
--     out in the woods
--   stash spots, tagged StashSpot: lockers, fresh earth by a fallen log, and old cars in lots
-- A door's name is what lots are sorted by; a spot's name is its key in saves, so don't rename one.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local HideoutLots = {}

local rgb = Color3.fromRGB
local STEEL = rgb(92, 104, 116)
local STEEL_DARK = rgb(52, 58, 68)
local OFFICE = rgb(44, 74, 84)
local CREAM = rgb(236, 226, 204)
local GOLD = rgb(255, 214, 92)
local EARTH = rgb(104, 74, 50)
local EARTH_DARK = rgb(82, 58, 40)

-- on the building's wall at `at` (at the foot of the door), facing `out`
type Door = { at: Vector3, out: Vector3, name: string }

local WAREHOUSES: { Door } = {
	{ at = Vector3.new(2641, 0.5, -607), out = Vector3.xAxis, name = "Warehouse 1, the Docks" },
	{ at = Vector3.new(2641, 0.5, -807), out = Vector3.xAxis, name = "Warehouse 2, the Docks" },
	{ at = Vector3.new(2641, 0.5, -1007), out = Vector3.xAxis, name = "Warehouse 3, the Docks" },
	{ at = Vector3.new(2107, 0.5, -504), out = Vector3.zAxis, name = "Warehouse 4, the Docks" },
	{ at = Vector3.new(2343, 0.5, -504), out = Vector3.zAxis, name = "Warehouse 5, the Docks" },
	{ at = Vector3.new(3067, 0.5, -9), out = Vector3.zAxis, name = "Warehouse 6, the Docks" },
}

-- in front of the buildings' own street doors
local OFFICES: { Door } = {
	{ at = Vector3.new(26.6, 1.2, -52), out = -Vector3.xAxis, name = "Harbor Consulting, Downtown" },
	{ at = Vector3.new(133.4, 1.2, -52), out = Vector3.xAxis, name = "Island Imports, Downtown" },
	{ at = Vector3.new(26.6, 1.2, -212), out = -Vector3.xAxis, name = "Tidewater Travel, Downtown" },
	{ at = Vector3.new(133.4, 1.2, -212), out = Vector3.xAxis, name = "Bright & Sons, Downtown" },
	{ at = Vector3.new(-133.4, 1.2, -372), out = -Vector3.xAxis, name = "Palm Realty, Downtown" },
	{ at = Vector3.new(-186.6, 1.2, -372), out = Vector3.xAxis, name = "Seaboard Printing, Downtown" },
}

-- cabins of their own: where, and which way they look (toward the nearest road)
local CABINS = {
	{ at = Vector3.new(-1237, 0, -1660), name = "Cabin 1, north woods" },
	{ at = Vector3.new(2584, 0, -1242), name = "Cabin 2, behind the Docks" },
	{ at = Vector3.new(3146, 0, -1343), name = "Cabin 3, behind the Docks" },
	{ at = Vector3.new(-2053, 0, -1744), name = "Cabin 4, by the sawmill" },
	{ at = Vector3.new(2298, 0, 1046), name = "Cabin 5, east woods" },
	{ at = Vector3.new(-1240, 0, 1784), name = "Cabin 6, south woods" },
	{ at = Vector3.new(-3560, 0, 330), name = "Cabin 7, west coast woods" },
	{ at = Vector3.new(673, 0, 1425), name = "Cabin 8, south woods" },
}

-- small stashes, near these points (each is fitted to the closest clear ground), or just `at` one
-- (Pinehaven's old car stands in the first bay at Pine Diner)
local SPOTS = {
	{ id = "locker1", kind = "locker", near = Vector3.new(90, 0, -406), name = "Downtown lockers" },
	{ id = "locker2", kind = "locker", near = Vector3.new(-2662, 0, -42), name = "Pinehaven lockers" },
	{ id = "locker3", kind = "locker", near = Vector3.new(-3064, 0, 874), name = "Joule Junction lockers" },
	{ id = "locker4", kind = "locker", near = Vector3.new(-862, 0, -2352), name = "Timber Cove lockers" },
	{ id = "locker5", kind = "locker", near = Vector3.new(3121, 0, 4), name = "Dockside lockers" },
	{ id = "locker6", kind = "locker", near = Vector3.new(2183, 0, 1336), name = "Airstrip lockers" },
	{ id = "buried1", kind = "buried", near = Vector3.new(2753, 0, -1333), name = "Fallen log behind the Docks" },
	{ id = "buried2", kind = "buried", near = Vector3.new(-1793, 0, -2024), name = "Fallen log in the north woods" },
	{ id = "buried3", kind = "buried", near = Vector3.new(11, 0, -1342), name = "Fallen log north of Downtown" },
	{ id = "buried4", kind = "buried", near = Vector3.new(852, 0, 1162), name = "Fallen log in the south woods" },
	{ id = "buried5", kind = "buried", near = Vector3.new(-2511, 0, 571), name = "Fallen log south of Pinehaven" },
	{ id = "buried6", kind = "buried", near = Vector3.new(-1051, 0, 2005), name = "Fallen log in the far south woods" },
	{ id = "trunk1", kind = "trunk", near = Vector3.new(410, 0, -406), name = "Old car, Downtown" },
	{ id = "trunk2", kind = "trunk", near = Vector3.new(2239, 0, -950), name = "Old car, the Docks" },
	{ id = "trunk3", kind = "trunk", near = Vector3.new(2461, 0, -2), name = "Old car, south Docks" },
	{ id = "trunk4", kind = "trunk", at = Vector3.new(-2420.5, 0, 118), name = "Old car, Pinehaven" },
}

-- the room each kind needs (across, up, deep), its front facing -Z
local ROOM: { [string]: Vector3 } = {
	locker = Vector3.new(10, 8, 9),
	buried = Vector3.new(16, 6, 14),
	trunk = Vector3.new(10, 7, 22),
}

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function letter(on: BasePart, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(on.Size.X * 60, on.Size.Y * 60)
	gui.LightInfluence = 1
	gui.Parent = on
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.9, 0.8)
	label.Position = UDim2.fromScale(0.05, 0.1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

local function holder(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	-- (the prompts and the spawn need the door there whether or not anyone has streamed it in)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model.Parent = parent
	return model
end

local function tagDoor(door: BasePart, kind: string, name: string)
	door:SetAttribute("Kind", kind)
	door:SetAttribute("DisplayName", name)
	CollectionService:AddTag(door, Config.Tags.HideoutDoor)
end

-- A door in a frame, with a step-out mat and a small sign over it.
local function wallDoor(folder: Instance, id: string, kind: string, def: Door)
	local model = holder(folder, def.name)
	local base = def.at + Vector3.new(0, 4, 0)
	local cf = CFrame.lookAt(base, base + def.out)
	local steel = kind == "warehouse"
	local door = part(model, { Name = id, Size = Vector3.new(4.6, 8, 0.5), CFrame = cf * CFrame.new(0, 0, -0.2), Color = if steel then STEEL else OFFICE })
	tagDoor(door, kind, def.name)
	for _, side in { -1, 1 } do
		part(model, { Name = "Frame", Size = Vector3.new(0.5, 8.5, 0.8), CFrame = cf * CFrame.new(side * 2.55, 0.25, -0.2), Color = if steel then STEEL_DARK else CREAM })
	end
	part(model, { Name = "Header", Size = Vector3.new(4.6, 0.5, 0.8), CFrame = cf * CFrame.new(0, 4.25, -0.2), Color = if steel then STEEL_DARK else CREAM })
	part(model, { Name = "Handle", Size = Vector3.new(0.3, 1.2, 0.3), CFrame = cf * CFrame.new(1.7, -0.4, -0.6), Color = if steel then rgb(200, 206, 212) else GOLD, CanCollide = false })
	local comma = string.find(def.name, ",", 1, true)
	local short = string.upper(if comma then string.sub(def.name, 1, comma - 1) else def.name)
	if steel then
		local sign = part(model, { Name = "Sign", Size = Vector3.new(6, 1.3, 0.3), CFrame = cf * CFrame.new(0, 5.4, -0.5), Color = STEEL_DARK })
		letter(sign, short, GOLD)
		part(model, { Name = "Kick", Size = Vector3.new(4, 1.2, 0.08), CFrame = cf * CFrame.new(0, -3.1, -0.49), Color = GOLD, CanCollide = false })
	else
		-- (its name is on the glass: an awning hangs in front of anything higher)
		local glass = part(model, { Name = "Glass", Size = Vector3.new(3, 3.2, 0.08), CFrame = cf * CFrame.new(-0.35, 1.6, -0.49), Color = rgb(28, 48, 60), CanCollide = false })
		letter(glass, (string.gsub(short, " ", "\n", 1)), GOLD)
	end
end

local function asset(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local found = assets and assets:FindFirstChild(name, true)
	return if found and found:IsA("Model") then found else nil
end

-- The ground under a point.
local function ground(x: number, z: number): number
	local params = RaycastParams.new()
	params.IgnoreWater = true
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position.Y else 0
end

local function nearestRoad(at: Vector3): Vector3
	local map = workspace:FindFirstChild("Map")
	local graph = map and map:FindFirstChild("RoadGraph")
	local best, distance = at + Vector3.zAxis, math.huge
	for _, node in if graph then graph:GetDescendants() else {} do
		local position = if node:IsA("BasePart") then node.Position elseif node:IsA("Vector3Value") then node.Value else nil
		if position then
			local d = ((position - at) * Vector3.new(1, 0, 1)).Magnitude
			if d < distance then
				best, distance = position, d
			end
		end
	end
	return best
end

local function buildCabin(folder: Instance, id: string, def: { at: Vector3, name: string }): boolean
	local template = asset("CabinSmall")
	if not template then
		return false
	end
	local base = Vector3.new(def.at.X, ground(def.at.X, def.at.Z), def.at.Z)
	local road = nearestRoad(base)
	local cf = CFrame.lookAt(base, Vector3.new(road.X, base.Y, road.Z))
	local cabin = template:Clone()
	cabin.Name = "Cabin"
	cabin:PivotTo(cf)
	cabin.Parent = folder
	local model = holder(folder, def.name)
	-- (the cabin's own door, art/blender/timber.py small_cabin: this only marks it)
	local door = part(model, { Name = id, Size = Vector3.new(4.4, 7.6, 0.4), CFrame = cf * CFrame.new(-4.6, 5.6, -11.6), Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	tagDoor(door, "cabin", def.name)
	return true
end

-- Whether a box standing on `cf` is clear of anything solid, and its ground is level.
local function clear(cf: CFrame, size: Vector3): boolean
	local low, high = math.huge, -math.huge
	for _, corner in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 }, { 0, 0 } } do
		local at = cf * Vector3.new(corner[1] * size.X / 2, 0, corner[2] * size.Z / 2)
		local y = ground(at.X, at.Z)
		low, high = math.min(low, y), math.max(high, y)
	end
	if high - low > 0.35 then
		return false
	end
	for _, hit in workspace:GetPartBoundsInBox(cf * CFrame.new(0, size.Y / 2 + 0.6, 0), size) do
		if not (hit.Transparency >= 1 and not hit.CanCollide) and hit.Position.Y + hit.Size.Y / 2 > cf.Position.Y + 0.7 then
			return false
		end
	end
	return true
end

-- Car bays, kiosks (their prompts would overlap) and roads near the point stay free.
local function inTheWay(at: Vector3): boolean
	for _, kiosk in CollectionService:GetTagged(Config.Tags.CarKiosk) do
		if kiosk:IsA("BasePart") and ((kiosk.Position - at) * Vector3.new(1, 0, 1)).Magnitude < 16 then
			return true
		end
		for _, bay in if kiosk.Parent then kiosk:GetChildren() else {} do
			if bay:IsA("BasePart") and ((bay.Position - at) * Vector3.new(1, 0, 1)).Magnitude < 15 then
				return true
			end
		end
	end
	local map = workspace:FindFirstChild("Map")
	local roads = map and map:FindFirstChild("Roads")
	if roads then
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { roads }
		return #workspace:GetPartBoundsInBox(CFrame.new(at), Vector3.new(16, 8, 16), params) > 0
	end
	return false
end

-- The way the bays nearest the point run, for parking a car like the others there.
local function bayYaw(near: Vector3): number
	local best, distance = 0, math.huge
	for _, kiosk in CollectionService:GetTagged(Config.Tags.CarKiosk) do
		for _, bay in kiosk:GetChildren() do
			local d = if bay:IsA("BasePart") and bay.Name == "Bay" then (bay.Position - near).Magnitude else math.huge
			if d < distance then
				local look = (bay :: BasePart).CFrame.LookVector
				best, distance = math.atan2(-look.X, -look.Z), d
			end
		end
	end
	return best
end

-- The closest place to `near` with room for `kind`.
local function fit(near: Vector3, kind: string): CFrame?
	local size = ROOM[kind]
	local yaws = { 0, math.pi / 2, math.pi, -math.pi / 2 }
	if kind == "trunk" then
		local yaw = bayYaw(near)
		yaws = { yaw, yaw + math.pi }
	end
	for ring = 0, 14 do
		for turn = 0, if ring == 0 then 0 else 15 do
			local a = turn / 16 * math.pi * 2
			local x, z = near.X + math.cos(a) * ring * 7, near.Z + math.sin(a) * ring * 7
			for _, yaw in yaws do
				local cf = CFrame.new(x, ground(x, z), z) * CFrame.Angles(0, yaw, 0)
				if not inTheWay(cf.Position) and clear(cf, size) then
					return cf
				end
			end
		end
	end
	return nil
end

local BUILD: { [string]: (Model, CFrame) -> BasePart } = {
	-- a bank of six lockers on a plinth, their doors a hair proud of the case
	locker = function(model, cf)
		cf = cf * CFrame.new(0, 0, 2)
		part(model, { Name = "Plinth", Size = Vector3.new(7.2, 0.5, 2.8), CFrame = cf * CFrame.new(0, 0.25, 0), Color = STEEL_DARK })
		local case = part(model, { Name = "Case", Size = Vector3.new(6.8, 6.6, 2.4), CFrame = cf * CFrame.new(0, 3.8, 0), Color = rgb(58, 92, 110) })
		part(model, { Name = "Cap", Size = Vector3.new(7.2, 0.4, 2.8), CFrame = cf * CFrame.new(0, 7.3, 0), Color = STEEL_DARK })
		for column = -1, 1 do
			for row = 0, 1 do
				local at = cf * CFrame.new(column * 2.2, 2.3 + row * 3.1, -1.24)
				part(model, { Name = "Leaf", Size = Vector3.new(2, 2.9, 0.12), CFrame = at, Color = if (column + row) % 2 == 0 then rgb(236, 146, 72) else rgb(242, 176, 96), CanCollide = false })
				part(model, { Name = "Lock", Size = Vector3.new(0.25, 0.5, 0.12), CFrame = at * CFrame.new(0.7, 0, -0.1), Color = CREAM, CanCollide = false })
			end
		end
		return case
	end,
	-- turned earth beside a fallen log, with the spade left in it
	buried = function(model, cf)
		local log = asset("FallenLog")
		if log then
			local copy = log:Clone()
			copy:PivotTo(cf * CFrame.new(0, 0, 3.5))
			copy.Parent = model
		end
		local mound = part(model, { Name = "Mound", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 6, 6), CFrame = cf * CFrame.new(0, -1.7, -3), Color = EARTH })
		part(model, { Name = "Clod", Shape = Enum.PartType.Ball, Size = Vector3.new(2.6, 2.6, 2.6), CFrame = cf * CFrame.new(3.2, -0.2, -3.8), Color = EARTH_DARK, CanCollide = false })
		part(model, { Name = "Shaft", Size = Vector3.new(0.25, 3.8, 0.25), CFrame = cf * CFrame.new(-1.9, 2.4, -2.6) * CFrame.Angles(0.2, 0, 0.25), Color = rgb(176, 124, 74), CanCollide = false })
		part(model, { Name = "Grip", Size = Vector3.new(1.1, 0.25, 0.3), CFrame = cf * CFrame.new(-1.9, 2.4, -2.6) * CFrame.Angles(0.2, 0, 0.25) * CFrame.new(0, 1.95, 0), Color = STEEL_DARK, CanCollide = false })
		return mound
	end,
	-- a car nobody has driven in years; its trunk faces -Z
	trunk = function(model, cf)
		local template = asset("Sedan")
		if template then
			local car = template:Clone()
			car.Name = "OldCar"
			for _, piece in car:GetDescendants() do
				if piece:IsA("BasePart") then
					piece.Anchored = true
					if piece.Name == "Body" then
						piece.Color = rgb(150, 128, 104)
					elseif piece.Name == "Chrome" or string.find(piece.Name, "Hub") then
						piece.Color = rgb(140, 112, 92)
					elseif string.find(piece.Name, "light") then
						-- (its battery died long ago)
						piece.Material = Enum.Material.SmoothPlastic
						piece.Color = if string.find(piece.Name, "Tail") then rgb(110, 40, 38) else rgb(170, 164, 150)
					end
				end
			end
			car:PivotTo(cf * CFrame.new(0, 2.8, 0) * CFrame.Angles(0, math.pi, 0))
			car.Parent = model
		end
		return part(model, { Name = "Trunk", Size = Vector3.new(6, 2.4, 0.4), CFrame = cf * CFrame.new(0, 3.2, -8.6), Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	end,
}

-- Builds (or rebuilds) Workspace.Map.Hideouts on an existing map; no random numbers.
function HideoutLots.build(): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local old = map:FindFirstChild("Hideouts")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Hideouts"
	folder.Parent = map
	for i, def in WAREHOUSES do
		wallDoor(folder, `warehouse{i}`, "warehouse", def)
	end
	for i, def in OFFICES do
		wallDoor(folder, `office{i}`, "office", def)
	end
	local cabins = 0
	for i, def in CABINS do
		cabins += if buildCabin(folder, `cabin{i}`, def) then 1 else 0
	end
	local missing = {}
	for _, def in SPOTS do
		local cf = if def.at then CFrame.new(def.at.X, ground(def.at.X, def.at.Z), def.at.Z) else fit(def.near, def.kind)
		if not cf then
			table.insert(missing, def.id)
			continue
		end
		local model = holder(folder, def.name)
		local spot = BUILD[def.kind](model, cf)
		spot.Name = def.id
		spot:SetAttribute("Kind", def.kind)
		spot:SetAttribute("DisplayName", def.name)
		CollectionService:AddTag(spot, Config.Tags.StashSpot)
	end
	return `Hideouts built: {#WAREHOUSES} warehouses, {#OFFICES} offices, {cabins} cabins, {#SPOTS - #missing} stash spots{if #missing > 0 then " (no room for " .. table.concat(missing, ", ") .. ")" else ""}`
end

return HideoutLots
