--!strict
-- What street races and stunts put out in the world (RaceService, StuntService): start-line signs,
-- ramps on their strips of dirt, drift pits and speed traps. Made when the server starts, so they
-- don't need a place in the map. The models are ServerStorage.Assets.Environment's (StuntRamp,
-- RaceSign, SpeedTrap; art/blender/street.py); until those are in, plain parts stand in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local RAMP = Config.Stunts.Ramp

local StreetProps = {}

local DIRT = Color3.fromRGB(150, 116, 84)
local ORANGE = Color3.fromRGB(255, 140, 40)
local CREAM = Color3.fromRGB(244, 240, 228)
local DARK = Color3.fromRGB(52, 54, 62)

local folder: Folder? = nil
local function home(): Folder
	if not folder then
		local new = Instance.new("Folder")
		new.Name = "Street"
		new.Parent = workspace
		folder = new
	end
	return folder :: Folder
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, class: string?): BasePart
	local p = Instance.new(class or "Part") :: BasePart
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local groundParams = RaycastParams.new()
groundParams.RespectCanCollide = true

-- The ground under a point (not whoever's standing on it, or a car).
function StreetProps.ground(at: Vector3): Vector3
	local skip: { Instance } = { home() }
	for _ = 1, 6 do
		groundParams.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(Vector3.new(at.X, at.Y + 14, at.Z), Vector3.new(0, -70, 0), groundParams)
		if not hit then
			break
		end
		-- (what they're wearing's a model of its own)
		local model = hit.Instance.Parent
		while model and model ~= workspace and not (model:FindFirstChildWhichIsA("Humanoid") or model:GetAttribute("VehicleType") or model:GetAttribute("Npc")) do
			model = model.Parent
		end
		if not model or model == workspace then
			return hit.Position
		end
		table.insert(skip, model)
	end
	return at
end

-- Somewhere for a sign beside `line` (a place on the road, facing along it): level with the road and
-- with nothing in the way. `out`: how far from the middle, at least.
local clearParams = OverlapParams.new()
function StreetProps.beside(line: CFrame, out: number): Vector3
	clearParams.FilterDescendantsInstances = { home() }
	for _, along in { 4, -14, 22, -32, 40, -50, 58, -68 } do
		for _, far in { out, out + 5, out + 10 } do
			for _, side in { 1, -1 } do
				local at = (line * CFrame.new(side * far, 0, along)).Position
				local spot = StreetProps.ground(at)
				local free = math.abs(spot.Y - line.Y) < 3
				if free then
					local box = CFrame.lookAlong(spot + Vector3.new(0, 8.5, 0), line.LookVector)
					free = #workspace:GetPartBoundsInBox(box, Vector3.new(13, 13, 6), clearParams) == 0
				end
				if free then
					return spot
				end
			end
		end
	end
	return StreetProps.ground((line * CFrame.new(out, 0, 4)).Position)
end

-- A copy of a model with its foot at `cframe`, if there is one.
local function place(name: string, cframe: CFrame, parent: Instance): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local category = assets and assets:FindFirstChild("Environment")
	local template = category and category:FindFirstChild(name)
	if not template or not template:IsA("Model") then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = name
	for _, source in template:GetChildren() do
		if source:IsA("BasePart") then
			local p = source:Clone()
			p.Anchored = true
			p.CFrame = cframe * source.CFrame
			p.Parent = model
		end
	end
	model.Parent = parent
	return model
end

-- Words on the front of a board: a title and a few lines under it.
local function board(face: BasePart, title: string, color: Color3): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Words"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.LightInfluence = 1
	gui.MaxDistance = 260
	local function label(name: string, text: string, y: number, h: number, textColor: Color3, font: Enum.Font): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.05, y)
		l.Size = UDim2.fromScale(0.9, h)
		l.Font = font
		l.Text = text
		l.TextColor3 = textColor
		l.TextScaled = true
		l.TextWrapped = true
		l.Parent = gui
		return l
	end
	label("Title", title, 0.07, 0.36, color, Enum.Font.FredokaOne)
	local lines = label("Lines", "", 0.46, 0.46, CREAM, Enum.Font.GothamBold)
	gui.Parent = face
	return lines
end

-- A board on two posts, its foot at `cframe` and facing its look. Returns the label under the title.
function StreetProps.sign(cframe: CFrame, title: string, color: Color3): (Model, TextLabel)
	local model = place("RaceSign", cframe, home())
	if not model then
		local made = Instance.new("Model")
		made.Name = "RaceSign"
		for _, x in { -4.6, 4.6 } do
			part(made, "Post", Vector3.new(0.6, 11, 0.6), cframe * CFrame.new(x, 5.5, 0.4), DARK)
		end
		part(made, "Trim", Vector3.new(11, 6.4, 0.4), cframe * CFrame.new(0, 8.4, 0.05), color)
		for i = 0, 10 do
			part(made, "Check", Vector3.new(1, 0.9, 0.3), cframe * CFrame.new(-5 + i, 12.1, 0), if i % 2 == 0 then CREAM else DARK)
		end
		made.Parent = home()
		model = made
	end
	local face = part(model :: Model, "Face", Vector3.new(10.2, 5.6, 0.3), cframe * CFrame.new(0, 8.4, -0.2), DARK)
	face.CastShadow = false
	return model :: Model, board(face, title, color)
end

-- A start line across the road at `cframe` (facing the way it's raced).
function StreetProps.line(cframe: CFrame, width: number)
	local model = Instance.new("Model")
	model.Name = "StartLine"
	local square = width / 16
	for row = 0, 1 do
		for i = 0, 15 do
			local at = cframe * CFrame.new(-width / 2 + square * (i + 0.5), 0, (row - 0.5) * square)
			local p = part(model, "Square", Vector3.new(square, 0.08, square), at, if (i + row) % 2 == 0 then CREAM else DARK)
			p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
		end
	end
	model.Parent = home()
end

-- A strip of dirt with a ramp halfway along it. Returns the ramp's foot, facing the way it's taken.
function StreetProps.jump(at: Vector3, direction: Vector3): CFrame
	local foot = CFrame.lookAlong(StreetProps.ground(at), direction)
	local model = Instance.new("Model")
	model.Name = "Jump"
	-- (short lengths, so it follows the ground)
	local length = RAMP.Before + RAMP.After
	for i = 0, 7 do
		local z = RAMP.Before - (i + 0.5) * length / 8
		local spot = StreetProps.ground((foot * CFrame.new(0, 0, z)).Position)
		local strip = part(model, "Track", Vector3.new(RAMP.Track, 1, length / 8 + 0.4), CFrame.lookAlong(spot + Vector3.new(0, -0.32 - i % 2 * 0.02, 0), direction), DIRT)
		strip.Material = Enum.Material.Ground
		strip:SetAttribute("Surface", "dirt")
	end
	-- what the wheels ride is always this wedge; the model over it is only looks
	local wedge = part(model, "Launch", Vector3.new(RAMP.Width, RAMP.Height, RAMP.Length), foot * CFrame.new(0, RAMP.Height / 2 + 0.1, -RAMP.Length / 2) * CFrame.Angles(0, math.pi, 0), ORANGE, "WedgePart")
	wedge:SetAttribute("Launch", true)
	wedge:SetAttribute("Surface", "paved")
	local looks = place("StuntRamp", foot, model)
	if looks then
		wedge.Transparency = 1
		for _, p in looks:GetChildren() do
			if p:IsA("BasePart") then
				p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
			end
		end
	else
		local slope = math.atan2(RAMP.Height, RAMP.Length)
		local face = foot * CFrame.new(0, 0.1, 0) * CFrame.Angles(slope, 0, 0)
		for i = 0, 3 do
			local stripe = part(model, "Stripe", Vector3.new(RAMP.Width - 1, 0.1, 2.4), face * CFrame.new(0, 0.05, -5 - i * 6), CREAM)
			stripe.CanCollide, stripe.CanTouch, stripe.CanQuery, stripe.CastShadow = false, false, false, false
		end
	end
	model.Parent = home()
	return foot
end

-- A round of dirt to drift on, ringed with tires.
function StreetProps.pit(at: Vector3, radius: number)
	local model = Instance.new("Model")
	model.Name = "Pit"
	local floor = StreetProps.ground(at)
	local disc = part(model, "Track", Vector3.new(1, radius * 2, radius * 2), CFrame.new(floor + Vector3.new(0, -0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2), DIRT)
	;(disc :: Part).Shape = Enum.PartType.Cylinder
	disc.Material = Enum.Material.Ground
	disc:SetAttribute("Surface", "dirt")
	StreetProps.tires(model, floor, radius + 4, 14)
	model.Parent = home()
end

-- Stacks of tires in a ring.
function StreetProps.tires(parent: Instance, floor: Vector3, radius: number, count: number)
	for i = 1, count do
		local angle = i / count * math.pi * 2
		local spot = StreetProps.ground(floor + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius))
		local tire = part(parent, "Tires", Vector3.new(1.6, 3, 3), CFrame.new(spot + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, 0, math.pi / 2), if i % 2 == 0 then DARK else CREAM)
		;(tire :: Part).Shape = Enum.PartType.Cylinder
		tire.CanCollide = false
	end
end

-- A camera on a post beside the road, looking back at whoever's coming.
function StreetProps.trap(cframe: CFrame): Model
	local model = place("SpeedTrap", cframe, home())
	if model then
		return model
	end
	local made = Instance.new("Model")
	made.Name = "SpeedTrap"
	part(made, "Post", Vector3.new(0.6, 11, 0.6), cframe * CFrame.new(0, 5.5, 0), DARK)
	part(made, "Box", Vector3.new(2.2, 2.6, 2), cframe * CFrame.new(0, 11.6, 0), Color3.fromRGB(240, 180, 40))
	part(made, "Lens", Vector3.new(1, 1, 0.3), cframe * CFrame.new(0, 11.9, -1.1), DARK)
	made.Parent = home()
	return made
end

StreetProps.Orange = ORANGE

return StreetProps
