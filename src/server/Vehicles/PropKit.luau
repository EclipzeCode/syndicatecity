--!strict
-- Bits for things put up while the game runs (FrontProps, HqRooms): plain parts, copies of the models in
-- ServerStorage.Assets.Environment, words on boards, prompts and lamps.

local ServerStorage = game:GetService("ServerStorage")

local PropKit = {}

local WHITE = Color3.fromRGB(244, 244, 240)

function PropKit.part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?, material: Enum.Material?): Part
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

local STAND = CFrame.Angles(0, 0, math.rad(90))

-- An upright cylinder, its foot at `cframe`.
function PropKit.rod(parent: Instance, name: string, high: number, wide: number, cframe: CFrame, color: Color3): Part
	return PropKit.part(parent, name, Vector3.new(high, wide, wide), cframe * CFrame.new(0, high / 2, 0) * STAND, color, Enum.PartType.Cylinder)
end

function PropKit.hidden(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local p = PropKit.part(parent, name, size, cframe, WHITE)
	p.Transparency = 1
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	return p
end

-- A copy of a model with its foot at `at`, or what `plain` draws when it isn't in yet. `colors`: what
-- its parts of each name are painted instead of their own color.
function PropKit.put(parent: Instance, name: string, at: CFrame, colors: { [string]: Color3 }?, plain: (Model) -> ()): Model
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
	for key, color in colors or {} do
		for _, child in model:GetChildren() do
			if child.Name == key and child:IsA("BasePart") then
				child.Color = color
			end
		end
	end
	model.Parent = parent
	return model
end

-- A copy of one of the buildings' models, its foot at `at`. False if it isn't in yet.
function PropKit.building(parent: Instance, name: string, at: CFrame): boolean
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Buildings")
	local source = folder and folder:FindFirstChild(name)
	for _, child in if source then source:GetChildren() else {} do
		if child:IsA("BasePart") then
			local copy = child:Clone()
			copy.Anchored = true
			copy.CFrame = at * child.CFrame
			copy.Parent = parent
		end
	end
	return source ~= nil
end

-- Words on a board, facing -Z of `cframe`: returns the label.
function PropKit.words(parent: Instance, size: Vector3, cframe: CFrame, text: string, color: Color3, name: string?): TextLabel
	local face = PropKit.hidden(parent, name or "Words", size, cframe)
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

function PropKit.prompt(parent: Instance, name: string, action: string, object: string, spec: { hold: number?, reach: number?, key: Enum.KeyCode?, pad: Enum.KeyCode?, down: number? }?): ProximityPrompt
	local s = spec or {}
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = s.hold or 0.3
	p.MaxActivationDistance = s.reach or 10
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = s.key or Enum.KeyCode.E
	p.GamepadKeyCode = s.pad or Enum.KeyCode.ButtonX
	p.UIOffset = Vector2.new(0, s.down or 0)
	p.Parent = parent
	return p
end

function PropKit.light(parent: Instance, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
end

return PropKit
