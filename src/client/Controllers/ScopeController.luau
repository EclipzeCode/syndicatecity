--!strict
-- Looking through a marksman rifle's scope: the right mouse button, the left trigger, or a button on
-- a touch screen, held (tapped, on touch). It zooms in, with the edges of the view dark. Everyone
-- else sees a glint from the scope for as long as it's up (the player attribute Scoped, set by
-- CombatService), wherever they are: that's the warning.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Fov = require(script.Parent.Fov)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local FOV = Config.Weapons.Marksman.ScopeFov
-- how far off a glint can be made out
local GLINT_DISTANCE = 900

local ScopeController = {}

local scope = Remotes.event("Scope")
local wanted = false
local on = false
local normal = 70
local shade: Frame
local button: TextButton
local glints: { [Player]: BillboardGui } = {}

local function canLook(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local _, weapon = Weapons.held(character)
	return weapon ~= nil and weapon.Scoped and humanoid ~= nil and humanoid.Health > 0 and humanoid.SeatPart == nil and not player:GetAttribute("Jailed")
end

-- The player's own character, out of the way of the scope.
local function setHidden(hidden: boolean)
	local character = player.Character
	for _, part in if character then character:GetDescendants() else {} do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

-- What's in the middle of the scope, if it's up (WeaponController shoots at that).
function ScopeController.aim(): Vector3?
	local camera = workspace.CurrentCamera
	local character = player.Character
	if not on or not camera or not character then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local reach = camera.CFrame.LookVector * Config.Weapons.Marksman.Range
	local hit = workspace:Raycast(camera.CFrame.Position, reach, params)
	return if hit then hit.Position else camera.CFrame.Position + reach
end

local function set(now: boolean)
	local camera = workspace.CurrentCamera
	if now == on or not camera then
		return
	end
	on = now
	if now then
		normal = camera.FieldOfView - Fov.extra
	end
	-- (the mouse turns less, to match what's on screen)
	UserInputService.MouseDeltaSensitivity = if now then FOV / normal else 1
	if not now then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		setHidden(false)
	end
	shade.Visible = now
	scope:FireServer(now)
end

local function newGlint(other: Player): BillboardGui
	local glint = Theme.new("BillboardGui", {
		Name = "Glint",
		Size = UDim2.fromOffset(74, 74),
		MaxDistance = GLINT_DISTANCE,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Parent = shade.Parent,
	})
	for _, turn in { 0, 90, 45, 135 } do
		local long = turn % 90 == 0
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = if long then UDim2.new(1, 0, 0, 5) else UDim2.new(0.45, 0, 0, 4),
			Rotation = turn,
			BackgroundColor3 = Color3.fromRGB(255, 250, 226),
			BorderSizePixel = 0,
			Parent = glint,
		}, { Theme.new("UIGradient", {
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }),
		}) })
	end
	glints[other] = glint
	return glint
end

local function updateGlints()
	for _, other in Players:GetPlayers() do
		if other == player then
			continue
		end
		local tool = if other:GetAttribute("Scoped") then Weapons.held(other.Character) else nil
		local handle = tool and tool:FindFirstChild("Handle")
		local at = handle and handle:FindFirstChild("Glint")
		local glint = glints[other]
		if at then
			glint = glint or newGlint(other)
			glint.Adornee = at
			glint.Enabled = true
			local size = 62 + math.sin(os.clock() * 9) * 14
			glint.Size = UDim2.fromOffset(size, size)
		elseif glint then
			glint.Enabled = false
		end
	end
end

function ScopeController.init()
	local gui = Theme.new("ScreenGui", { Name = "Scope", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = -1, Parent = player:WaitForChild("PlayerGui") })
	shade = Theme.new("Frame", { Name = "Shade", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui })
	-- a round view as tall as the screen, dark either side
	local eye = Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.96, 0.96), SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundTransparency = 1, Parent = shade }, {
		Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
	})
	Theme.new("UIStroke", { Color = Color3.fromRGB(10, 10, 14), Thickness = 1400, Transparency = 0.1, Parent = eye })
	for _, turn in { 0, 90 } do
		Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), Rotation = turn, BackgroundColor3 = Color3.fromRGB(10, 10, 14), BackgroundTransparency = 0.35, BorderSizePixel = 0, Parent = eye })
	end
	Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = C.Danger, BorderSizePixel = 0, Parent = eye }, { Theme.corner(3) })

	button = Theme.new("TextButton", {
		Name = "ScopeButton",
		Text = "Scope",

		TextSize = 14,
		TextColor3 = C.Text,
		Font = Theme.Fonts.Bold,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -110, 1, -30),
		Size = UDim2.fromOffset(72, 72),
		Visible = false,
		Parent = gui,
	}, { Theme.corner(36), Theme.ink(2.5) })
	button.Activated:Connect(function()
		wanted = not wanted
	end)

	local context = Instance.new("InputContext")
	context.Name = "Scope"
	-- (the right button still turns the camera)
	context.Sink = false
	local action = Instance.new("InputAction")
	action.Name = "Look"
	action.Type = Enum.InputActionType.Bool
	for _, key in { Enum.KeyCode.MouseRightButton, Enum.KeyCode.ButtonL2 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Parent = context
	action.Pressed:Connect(function()
		wanted = true
	end)
	action.Released:Connect(function()
		wanted = false
	end)
	context.Parent = gui

	Players.PlayerRemoving:Connect(function(other)
		if glints[other] then
			glints[other]:Destroy()
			glints[other] = nil
		end
	end)
	RunService:BindToRenderStep("Scope", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local able = canLook()
		button.Visible = able and UserInputService.PreferredInput == Enum.PreferredInput.Touch
		if not able and UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			wanted = false
		end
		set(wanted and able)
		local camera = workspace.CurrentCamera
		if camera and camera.CameraType == Enum.CameraType.Custom then
			local want = if on then FOV else normal + Fov.extra
			if math.abs(camera.FieldOfView - want) > 0.05 then
				camera.FieldOfView += (want - camera.FieldOfView) * math.min(1, dt * 14)
			elseif camera.FieldOfView ~= want then
				camera.FieldOfView = want
			end
			local head = player.Character and player.Character:FindFirstChild("Head") :: BasePart?
			if on and head then
				camera.CFrame = CFrame.new(head.Position + Vector3.new(0, 0.3, 0)) * camera.CFrame.Rotation
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
				setHidden(true)
			end
		end
		updateGlints()
	end)
end

return ScopeController
