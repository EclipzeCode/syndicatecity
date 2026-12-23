--!strict
-- What the police shift and breaking out of jail put in the world (PatrolService, JailbreakService):
-- the officer's cap, the stand outside the station, the hole being dug in the yard, and the
-- one blown in the wall. From ServerStorage.Assets.Environment (art/blender/law.py: PoliceCap,
-- PatrolStand, DigHole, WallBreach) once those are in; plain parts until then.

local ServerStorage = game:GetService("ServerStorage")

local LawProps = {}

local rgb = Color3.fromRGB
local NAVY, GOLD, WHITE, DARK = rgb(38, 54, 104), rgb(244, 190, 60), rgb(240, 242, 246), rgb(40, 40, 46)
local DIRT = rgb(128, 96, 70)

type Block = { string | Vector3 | CFrame | Color3 }

local function template(name: string): Instance?
	local assets = ServerStorage:FindFirstChild("Assets")
	local category = assets and assets:FindFirstChild("Environment")
	return category and category:FindFirstChild(name)
end

-- A model of `name`, everything anchored, standing at `at`; `plain` draws it if there's no template.
local function build(name: string, at: CFrame, plain: { { any } }, solid: boolean): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide, root.CanTouch, root.CanQuery = false, false, false
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	local source = template(name)
	if source then
		for _, p in source:GetChildren() do
			if p:IsA("BasePart") then
				local copy = p:Clone()
				copy.Anchored = true
				copy.CanCollide = solid
				copy.Parent = model
			end
		end
	else
		for _, b in plain do
			local p = Instance.new("Part")
			p.Name = b[1]
			p.Size = b[2]
			p.CFrame = b[3]
			p.Color = b[4]
			p.Shape = b[5] or Enum.PartType.Block
			p.Material = Enum.Material.SmoothPlastic
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.Anchored = true
			p.CanCollide = solid
			p.Parent = model
		end
	end
	model:PivotTo(at)
	return model
end

local UP = CFrame.Angles(0, 0, math.rad(90))

function LawProps.wearCap(character: Model, head: BasePart): Model
	-- (as wide as the head it's on)
	local wide = math.clamp(head.Size.X, 1, 1.8) / 1.2
	local model = build("PoliceCap", CFrame.new(), {
		{ "Band", Vector3.new(0.3, 1.36, 1.36), CFrame.new(0, 0.15, 0) * UP, NAVY, Enum.PartType.Cylinder },
		{ "Crown", Vector3.new(0.32, 1.7, 1.7), CFrame.new(0, 0.44, 0) * UP, NAVY, Enum.PartType.Cylinder },
		{ "Peak", Vector3.new(1.1, 0.1, 0.6), CFrame.new(0, 0.06, -0.78) * CFrame.Angles(-0.25, 0, 0), DARK },
		{ "Badge", Vector3.new(0.34, 0.34, 0.1), CFrame.new(0, 0.34, -0.84), GOLD },
	}, false)
	model:ScaleTo(wide)
	model:PivotTo(head.CFrame * CFrame.new(0, head.Size.Y * 0.36, 0))
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = head, p
			weld.Parent = p
			p.Anchored = false
			p.Massless = true
			p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		end
	end
	model.Parent = character
	return model
end

function LawProps.stand(at: CFrame): Model
	local model = build("PatrolStand", at, {
		{ "Desk", Vector3.new(4.4, 3.2, 2), CFrame.new(0, 1.6, 0), NAVY },
		{ "Top", Vector3.new(4.8, 0.3, 2.4), CFrame.new(0, 3.35, 0), WHITE },
		{ "Stripe", Vector3.new(4.5, 0.3, 2.1), CFrame.new(0, 2.6, 0), GOLD },
		{ "Post", Vector3.new(0.3, 4, 0.3), CFrame.new(-1.9, 5.5, 0.6), DARK },
		{ "Post", Vector3.new(0.3, 4, 0.3), CFrame.new(1.9, 5.5, 0.6), DARK },
		{ "Board", Vector3.new(4.6, 1.7, 0.3), CFrame.new(0, 7.3, 0.6), NAVY },
	}, true)
	local face = Instance.new("Part")
	face.Name = "Face"
	face.Anchored = true
	face.CanCollide, face.CanTouch, face.CanQuery, face.CastShadow = false, false, false, false
	face.Transparency = 1
	face.Size = Vector3.new(4.4, 1.5, 0.1)
	face.CFrame = at * CFrame.new(0, 7.3, 0.36)
	face.Parent = model
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.9
	gui.Parent = face
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.Text = "JOIN A PATROL"
	label.Parent = gui
	model.Parent = workspace
	return model
end

function LawProps.hole(at: CFrame): Model
	local model = build("DigHole", at, {
		{ "Hole", Vector3.new(0.12, 4, 4), CFrame.new(0, 0.1, 0) * UP, DARK, Enum.PartType.Cylinder },
		{ "Dirt", Vector3.new(2.6, 1.5, 2.6), CFrame.new(3.2, 0.2, 0.6), DIRT, Enum.PartType.Ball },
		{ "Dirt", Vector3.new(1.8, 1, 1.8), CFrame.new(2.4, 0.1, -1.6), DIRT, Enum.PartType.Ball },
	}, false)
	model.Parent = workspace
	return model
end

function LawProps.breach(at: CFrame): Model
	local parts: { { any } } = {
		{ "Hole", Vector3.new(7, 7.6, 0.7), CFrame.new(0, 3.8, 0), rgb(24, 22, 26) },
	}
	for i = 1, 7 do
		local x = (i - 4) * 1.5
		table.insert(parts, { "Rubble", Vector3.new(1.3, 0.9, 1.2), CFrame.new(x, 0.4, -1.4 - (i % 3) * 0.8) * CFrame.Angles(i, i * 2, 0), rgb(168, 166, 162) })
	end
	local model = build("WallBreach", at, parts, false)
	model.Parent = workspace
	return model
end

return LawProps
