--!strict
-- The Backlot (Config.Backlot): an open-sided hall with pool tables, dart boards, arcade machines and a
-- jukebox, and a paved lot in front of it for car meets. Put up when the server starts, so it needs
-- no place in the map. The models are ServerStorage.Assets.Environment's (art/blender/backlot.py:
-- BacklotHall, PoolTable, DartBoard, ArcadeCabinet, Jukebox, MeetSign); plain parts until they're in.
--
-- Everything's set out round `Config.Backlot.At`, the middle of the hall's floor, front toward -Z.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pool = require(ReplicatedStorage.Shared.Pool)

local CFG = Config.Backlot

local BacklotProps = {}

local rgb = Color3.fromRGB
local NAVY, CREAM, WOOD, DARK = rgb(78, 92, 146), rgb(244, 236, 220), rgb(206, 152, 104), rgb(42, 42, 50)
local TEAL, CORAL, GOLD, FELT = rgb(60, 180, 176), rgb(240, 104, 92), rgb(246, 190, 70), rgb(40, 128, 104)
local ASPHALT, WHITE = rgb(72, 74, 84), rgb(244, 244, 240)
-- the hall's floor above the ground, and the table's bed above the floor
BacklotProps.Floor = 0.5
BacklotProps.Bed = 3.1

local BALLS = { WHITE, GOLD, GOLD, GOLD, rgb(52, 92, 200), rgb(52, 92, 200), rgb(52, 92, 200), rgb(30, 28, 34) }
BacklotProps.BallColors = BALLS

local folder: Folder

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Shape = shape or Enum.PartType.Block
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored = true
	p.Parent = parent
	return p
end

local function hidden(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local p = part(parent, name, size, cframe, WHITE)
	p.Transparency = 1
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	return p
end

-- A copy of a model at `at`, or what `plain` draws when it isn't in yet.
local function put(name: string, at: CFrame, plain: (Model) -> ()): Model
	local model = Instance.new("Model")
	model.Name = name
	local assets = ServerStorage:FindFirstChild("Assets")
	local category = assets and assets:FindFirstChild("Environment")
	local source = category and category:FindFirstChild(name)
	if source then
		for _, child in source:GetChildren() do
			if child:IsA("BasePart") then
				local copy = child:Clone()
				copy.Anchored = true
				copy.CFrame = at * child.CFrame
				copy.Parent = model
			end
		end
	else
		plain(model)
	end
	model.Parent = folder
	return model
end

-- Words on a board: returns the label.
local function words(parent: Instance, size: Vector3, cframe: CFrame, text: string, color: Color3, name: string?): TextLabel
	local face = hidden(parent, name or "Words", size, cframe)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0.8
	gui.MaxDistance = 220
	gui.Parent = face
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	return label
end
BacklotProps.words = words

local function prompt(parent: BasePart, name: string, action: string, object: string, reach: number?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0.25
	p.MaxActivationDistance = reach or 9
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local UP = CFrame.Angles(0, 0, math.rad(90))

local function hall(base: CFrame)
	local W, D = CFG.HallWide, CFG.HallDeep
	put("BacklotHall", base, function(m)
		part(m, "Floor", Vector3.new(W, 0.5, D), base * CFrame.new(0, 0.25, 0), WOOD, nil, Enum.Material.WoodPlanks)
		part(m, "Step", Vector3.new(W - 10, 0.25, 1.6), base * CFrame.new(0, 0.125, -D / 2 - 0.8), CREAM)
		for _, x in { -W / 2 + 1, -W / 6, W / 6, W / 2 - 1 } do
			-- (the wall holds the back up, clear of the machines and the boards)
			part(m, "Post", Vector3.new(1, 12.5, 1), base * CFrame.new(x, 6.75, -D / 2 + 1), NAVY)
		end
		part(m, "Wall", Vector3.new(W, 12, 0.8), base * CFrame.new(0, 6.5, D / 2 - 0.4), NAVY)
		for _, s in { -1, 1 } do
			part(m, "Side", Vector3.new(0.8, 4, D - 3), base * CFrame.new(s * (W / 2 - 0.4), 2.5, 0.7), NAVY)
		end
		part(m, "Roof", Vector3.new(W + 4, 0.8, D + 5), base * CFrame.new(0, 13.4, -0.5) * CFrame.Angles(math.rad(-3), 0, 0), CREAM)
		part(m, "Trim", Vector3.new(W + 4.2, 1.1, 0.5), base * CFrame.new(0, 12.1, -D / 2 - 3), CORAL)
		part(m, "Board", Vector3.new(26, 5, 0.6), base * CFrame.new(0, 16, -D / 2 - 2.6), NAVY)
		part(m, "BoardTrim", Vector3.new(26.8, 0.5, 0.8), base * CFrame.new(0, 13.4, -D / 2 - 2.6), GOLD)
	end)
	words(folder, Vector3.new(24, 4, 0.1), base * CFrame.new(0, 16, -D / 2 - 3.02), "THE BACKLOT", GOLD, "Sign")
	-- warm lamps over the tables and boards. Lit all day, as it's dim under the roof
	for _, spot in { { -19, -2 }, { -3, -2 }, { 18, 8 }, { -15, 13 }, { 26, -6 } } do
		local lamp = part(folder, "Lamp", Vector3.new(1.4, 0.4, 1.4), base * CFrame.new(spot[1], 11.4, spot[2]), rgb(255, 232, 196), nil, Enum.Material.Neon)
		lamp.CanCollide = false
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 214, 150)
		light.Range = 30
		light.Brightness = 0.45
		light.Shadows = false
		light.Parent = lamp
	end
end

local function lot(base: CFrame)
	local at = base * CFrame.new(CFG.LotAt)
	local size = CFG.LotSize
	local top = part(folder, "Lot", Vector3.new(size.X, 0.3, size.Z), at, ASPHALT, nil, Enum.Material.Asphalt)
	top:SetAttribute("Surface", "paved")
	-- the way in from the road
	local drive = part(folder, "Drive", Vector3.new(CFG.DriveLong, 0.28, 22), at * CFrame.new(size.X / 2 + CFG.DriveLong / 2, 0, size.Z / 2 - 12), ASPHALT, nil, Enum.Material.Asphalt)
	drive:SetAttribute("Surface", "paved")
	-- bays down both sides
	for _, s in { -1, 1 } do
		for i = 0, 5 do
			local line = part(folder, "Line", Vector3.new(16, 0.04, 0.5), at * CFrame.new(s * (size.X / 2 - 10), 0.17, -size.Z / 2 + 10 + i * 13), WHITE)
			line.CanCollide = false
			line.CastShadow = false
		end
	end
	return at
end

export type Table = { base: CFrame, cloth: CFrame, prompt: ProximityPrompt, balls: { Part }, board: TextLabel, home: BasePart }

local function poolTable(at: CFrame, index: number): Table
	local bed = BacklotProps.Bed
	local x, z = Pool.HalfX * 2, Pool.HalfZ * 2
	put("PoolTable", at, function(m)
		part(m, "Cloth", Vector3.new(x + 0.5, 0.3, z + 0.5), at * CFrame.new(0, bed - 0.15, 0), FELT)
		part(m, "Body", Vector3.new(x + 0.9, 0.9, z + 0.9), at * CFrame.new(0, bed - 0.76, 0), WOOD)
		for _, s in { -1, 1 } do
			part(m, "Rail", Vector3.new(x + 1.3, 0.42, 0.55), at * CFrame.new(0, bed + 0.06, s * (z / 2 + 0.375)), WOOD)
			part(m, "Rail", Vector3.new(0.55, 0.42, z + 0.2), at * CFrame.new(s * (x / 2 + 0.375), bed + 0.06, 0), WOOD)
			for _, t in { -1, 1 } do
				part(m, "Leg", Vector3.new(0.7, bed - 1.2, 0.7), at * CFrame.new(s * (x / 2 - 0.2), (bed - 1.2) / 2, t * (z / 2 - 0.2)), DARK)
			end
		end
		for _, p in Pool.Pockets do
			local hole = part(m, "Pocket", Vector3.new(0.06, 0.62, 0.62), at * CFrame.new(p[1], bed + 0.005, p[2]) * UP, DARK, Enum.PartType.Cylinder)
			hole.CanCollide = false
		end
	end)
	local cloth = at * CFrame.new(0, bed, 0)
	local holder = Instance.new("Folder")
	holder.Name = `Pool{index}`
	holder.Parent = folder
	local balls = {}
	for i, color in BALLS do
		local d = Pool.Radius * 2
		local ball = part(holder, tostring(i), Vector3.one * d, cloth, color, Enum.PartType.Ball)
		ball.CanCollide, ball.CanTouch, ball.CanQuery = false, false, false
		balls[i] = ball
	end
	local home = hidden(folder, "PoolSpot", Vector3.one, at * CFrame.new(0, 3, -z / 2 - 1))
	home:SetAttribute("Table", index)
	-- who's playing, over it
	local gui = Instance.new("BillboardGui")
	gui.Name = "PoolBoard"
	gui.Size = UDim2.fromScale(9, 1.1)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.Adornee = home
	gui.Parent = home
	local board = Instance.new("TextLabel")
	board.BackgroundTransparency = 1
	board.Size = UDim2.fromScale(1, 1)
	board.Font = Enum.Font.FredokaOne
	board.TextScaled = true
	board.TextColor3 = CREAM
	board.TextStrokeTransparency = 0.4
	board.Text = ""
	board.Parent = gui
	return { base = at, cloth = cloth, prompt = prompt(home, "Pool", "Play pool", `Table {index}`, 10), balls = balls, board = board, home = home }
end

export type Oche = { board: CFrame, stand: CFrame, prompt: ProximityPrompt, label: TextLabel, spot: BasePart }

local function dartBoard(at: CFrame, index: number): Oche
	-- (`at`: the board's middle, facing the player down -Z)
	put("DartBoard", at, function(m)
		part(m, "Case", Vector3.new(4.4, 4.4, 0.3), at * CFrame.new(0, 0, 0.32), WOOD)
		local function disc(d: number, z: number, color: Color3)
			part(m, "Ring", Vector3.new(0.1, d, d), at * CFrame.new(0, 0, z) * CFrame.Angles(0, math.rad(90), 0), color, Enum.PartType.Cylinder)
		end
		disc(CFG.DartRadius * 2.35, 0.12, DARK)
		disc(CFG.DartRadius * 2, 0.09, CORAL)
		disc(CFG.DartRadius * 1.84, 0.06, CREAM)
		disc(CFG.DartRadius * 1.3, 0.03, TEAL)
		disc(CFG.DartRadius * 1.14, 0, CREAM)
		disc(CFG.DartRadius * 0.21, -0.03, TEAL)
		disc(CFG.DartRadius * 0.1, -0.06, CORAL)
	end)
	-- the numbers round it
	local numbers = hidden(folder, "DartNumbers", Vector3.new(4.2, 4.2, 0.1), at * CFrame.new(0, 0, -0.1))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.8
	gui.MaxDistance = 60
	gui.Parent = numbers
	local sectors = require(ReplicatedStorage.Shared.Arcade).Sectors
	for i, value in sectors do
		local turn = (i - 1) / 20 * math.pi * 2
		local reach = CFG.DartRadius * 1.1 / 4.2
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Size = UDim2.fromOffset(20, 18)
		label.Position = UDim2.fromScale(0.5 + math.sin(turn) * reach, 0.5 - math.cos(turn) * reach)
		label.Font = Enum.Font.FredokaOne
		label.TextSize = 15
		label.TextColor3 = WHITE
		label.Text = tostring(value)
		label.Parent = gui
		local wire = Instance.new("Frame")
		wire.BackgroundColor3 = rgb(120, 120, 128)
		wire.BorderSizePixel = 0
		wire.AnchorPoint = Vector2.new(0.5, 0.5)
		local mid = (0.105 + 1) / 2 * CFG.DartRadius / 4.2
		local edge = turn + math.pi / 20
		wire.Position = UDim2.fromScale(0.5 + math.sin(edge) * mid, 0.5 - math.cos(edge) * mid)
		wire.Size = UDim2.fromOffset(1, 60 * CFG.DartRadius * 0.895)
		wire.Rotation = math.deg(edge)
		wire.Parent = gui
	end
	local stand = at * CFrame.new(0, 0, -CFG.DartReach)
	local spot = hidden(folder, "DartSpot", Vector3.one, stand)
	spot:SetAttribute("Board", index)
	local label = words(folder, Vector3.new(4.6, 1.3, 0.1), at * CFrame.new(0, 3.1, 0.1), "DARTS", CREAM, "DartBoardLabel")
	return { board = at, stand = stand, prompt = prompt(spot, "Darts", "Throw darts", "Nine darts", 9), label = label, spot = spot }
end

export type Machine = { game: string, prompt: ProximityPrompt, label: TextLabel, spot: BasePart }

local function cabinet(at: CFrame, game: string, title: string, color: Color3): Machine
	put("ArcadeCabinet", at, function(m)
		part(m, "Body", Vector3.new(2.8, 3, 2.6), at * CFrame.new(0, 1.5, 0), DARK)
		part(m, "Back", Vector3.new(2.8, 4.2, 1.2), at * CFrame.new(0, 5, 0.7), DARK)
		part(m, "Panel", Vector3.new(2.8, 0.3, 1.5), at * CFrame.new(0, 3.2, -0.6) * CFrame.Angles(math.rad(-10), 0, 0), color)
		part(m, "Top", Vector3.new(2.8, 1.1, 1.9), at * CFrame.new(0, 7.2, 0.35), color)
		part(m, "Stick", Vector3.new(0.16, 0.7, 0.16), at * CFrame.new(-0.6, 3.6, -0.7), WHITE)
		part(m, "Knob", Vector3.one * 0.36, at * CFrame.new(-0.6, 4, -0.7), CORAL, Enum.PartType.Ball)
		part(m, "Button", Vector3.new(0.16, 0.36, 0.36), at * CFrame.new(0.4, 3.44, -0.7) * UP, GOLD, Enum.PartType.Cylinder)
	end)
	local screen = part(folder, "Screen", Vector3.new(2.3, 2.1, 0.1), at * CFrame.new(0, 5, 0.03), rgb(20, 22, 40))
	screen.CanCollide = false
	local label = words(folder, Vector3.new(2.2, 1.9, 0.1), at * CFrame.new(0, 5, -0.08), title, color, "ScreenWords")
	words(folder, Vector3.new(2.5, 0.8, 0.1), at * CFrame.new(0, 7.2, -0.66), string.upper(title), WHITE, "Marquee")
	local spot = hidden(folder, "ArcadeSpot", Vector3.one, at * CFrame.new(0, 3, -2.4))
	spot:SetAttribute("Game", game)
	return { game = game, prompt = prompt(spot, "Arcade", "Play", title, 7), label = label, spot = spot }
end

local function jukebox(at: CFrame): (BasePart, ProximityPrompt)
	put("Jukebox", at, function(m)
		part(m, "Body", Vector3.new(3, 4, 1.8), at * CFrame.new(0, 2, 0), WOOD)
		part(m, "Arch", Vector3.new(1.8, 3, 3), at * CFrame.new(0, 4, 0) * CFrame.Angles(0, math.rad(90), 0), CORAL, Enum.PartType.Cylinder)
		part(m, "Glass", Vector3.new(2, 1.4, 0.2), at * CFrame.new(0, 3.9, -0.95), rgb(255, 224, 160))
		part(m, "Grille", Vector3.new(2.2, 1.6, 0.2), at * CFrame.new(0, 1.5, -0.95), GOLD)
	end)
	local speaker = hidden(folder, "Jukebox", Vector3.one, at * CFrame.new(0, 3, -1.4))
	CollectionService:AddTag(speaker, "RadioSpeaker")
	return speaker, prompt(speaker, "Jukebox", "Next station", "Jukebox", 9)
end

local function meetSign(at: CFrame): (ProximityPrompt, TextLabel)
	put("MeetSign", at, function(m)
		for _, s in { -1, 1 } do
			part(m, "Post", Vector3.new(0.5, 9, 0.5), at * CFrame.new(s * 4, 4.5, 0), DARK)
		end
		part(m, "Board", Vector3.new(9.4, 5, 0.5), at * CFrame.new(0, 7.2, 0), NAVY)
		part(m, "Trim", Vector3.new(9.8, 0.4, 0.7), at * CFrame.new(0, 4.6, 0), GOLD)
	end)
	words(folder, Vector3.new(8.6, 1.5, 0.1), at * CFrame.new(0, 8.7, -0.32), "CAR MEET", GOLD, "MeetTitle")
	local label = words(folder, Vector3.new(8.6, 2.6, 0.1), at * CFrame.new(0, 6.4, -0.32), "", CREAM, "MeetWords")
	local spot = hidden(folder, "MeetSpot", Vector3.one, at * CFrame.new(0, 3, -1.5))
	return prompt(spot, "Meet", "Show your car", "Car meet", 14), label
end

export type Built = {
	base: CFrame,
	lot: CFrame,
	tables: { Table },
	boards: { Oche },
	machines: { Machine },
	jukebox: BasePart,
	jukePrompt: ProximityPrompt,
	meetPrompt: ProximityPrompt,
	meetLabel: TextLabel,
	folder: Folder,
}
local built: Built? = nil

-- Puts it all up, once.
function BacklotProps.build(): Built
	if built then
		return built
	end
	folder = Instance.new("Folder")
	folder.Name = "Backlot"
	folder.Parent = workspace
	local at = CFG.At
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(at.Position + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0), params)
	local base = at.Rotation + Vector3.new(at.X, if hit then hit.Position.Y else at.Y, at.Z)
	hall(base)
	local lotAt = lot(base)
	local floor = base * CFrame.new(0, BacklotProps.Floor, 0)
	local deep = CFG.HallDeep / 2
	local turned = CFrame.Angles(0, math.rad(90), 0)
	local tables = {
		poolTable(floor * CFrame.new(-19, 0, -2) * turned, 1),
		poolTable(floor * CFrame.new(-3, 0, -2) * turned, 2),
	}
	local boards = {
		dartBoard(floor * CFrame.new(13, 5.2, deep - 1.3), 1),
		dartBoard(floor * CFrame.new(23, 5.2, deep - 1.3), 2),
	}
	local machines = {}
	for i, game in { "getaway", "stack", "getaway", "stack" } do
		local title = if game == "getaway" then "Getaway" else "Stacked"
		-- along the back wall, left of the darts
		table.insert(machines, cabinet(floor * CFrame.new(-27 + (i - 1) * 8, 0, deep - 2.4), game, title, if game == "getaway" then CORAL else TEAL))
	end
	local speaker, jukePrompt = jukebox(floor * CFrame.new(CFG.HallWide / 2 - 2.4, 0, -4) * CFrame.Angles(0, math.rad(90), 0))
	local meetPrompt, meetLabel = meetSign(lotAt * CFrame.new(0, 0, -CFG.LotSize.Z / 2 + 3) * CFrame.Angles(0, math.pi, 0))
	built = {
		base = floor,
		lot = lotAt,
		tables = tables,
		boards = boards,
		machines = machines,
		jukebox = speaker,
		jukePrompt = jukePrompt,
		meetPrompt = meetPrompt,
		meetLabel = meetLabel,
		folder = folder,
	}
	return built :: Built
end

return BacklotProps
