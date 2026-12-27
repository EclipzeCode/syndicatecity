--!strict
-- Aiming down a gun: Q (the right button turns the camera, and Shift runs or locks it), the left
-- trigger, or a button on a touch screen. Held, it lasts as long as it's held; tapped, until the next
-- tap. The view comes in over the shoulder and closes up, with a mark in the middle where shots go
-- (from a car seat it only closes up). Shots go off less (Config.Weapons.Aim, the server's doing).
--
-- A marksman rifle has a scope to look through instead: closer still, with the edges of the view dark.
-- Everyone else sees a glint from it for as long as it's up (the player attribute Scoped, set by
-- CombatService), wherever they are: that's the warning.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Fov = require(script.Parent.Fov)
local Stage = require(script.Parent.Parent.UI.Stage)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local SCOPE_FOV = Config.Weapons.Marksman.ScopeFov
local SCOPE_TURN = Config.Weapons.Marksman.ScopeTurn
local AIM_FOV = Config.Weapons.Aim.Fov
-- where the camera goes, from the head: over the right shoulder, and back
local SHOULDER = Vector3.new(2.1, 0.7, 6.5)
-- it's this quick about it
local SPEED = 14
-- a press shorter than this is a tap, and stays on
local TAP_SECONDS = 0.25
-- how far the mark in the middle reaches
local REACH = 700
-- how far off a glint can be made out
local GLINT_DISTANCE = 900

local ScopeController = {}

local scope = Remotes.event("Scope")
local wanted = false
local on = false
-- whether that's through a scope, and what's being aimed
local scoped = false
local aimedWith: Tool? = nil
local pressedAt = 0
-- how far over the shoulder the camera's gone, 0 to 1
local over = 0
local normal = 70
local mark: Frame
local listeners: { () -> () } = {}
local shade: Frame
local button: TextButton
local glints: { [Player]: BillboardGui } = {}

-- The gun in hand, if it can be aimed right now.
local function aimable(): (Tool?, Weapons.Def?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local tool, weapon = Weapons.held(character)
	if not tool or not weapon or weapon.Kind ~= "gun" or not humanoid or humanoid.Health <= 0 or player:GetAttribute("Jailed") or Stage.active() then
		return nil, nil
	end
	if humanoid.SeatPart ~= nil and (weapon.Scoped or not weapon.FromSeat or not SeatShooting.seatOf(player)) then
		return nil, nil
	end
	return tool, weapon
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

-- Whether the player's aiming down their gun.
function ScopeController.aiming(): boolean
	return on
end

-- Calls `listener` whenever they start or stop.
function ScopeController.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

-- What's in the middle of the view, if they are (WeaponController shoots at that).
function ScopeController.aim(): Vector3?
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not on or not camera or not character or not root then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local seat, car = SeatShooting.seatOf(player)
	params.FilterDescendantsInstances = if seat and car then SeatShooting.ignored(character, car) else { character }
	-- (from level with the player: what's between them and the camera isn't in the way)
	local look = camera.CFrame.LookVector
	local from = camera.CFrame.Position
	from += look * math.max(0, (root.Position - from):Dot(look))
	local hit = workspace:Raycast(from, look * REACH, params)
	return if hit then hit.Position else from + look * REACH
end

local function set(tool: Tool?, weapon: Weapons.Def?)
	local camera = workspace.CurrentCamera
	local now = tool ~= nil
	if now == on or not camera then
		return
	end
	on, aimedWith = now, tool
	if now then
		normal = camera.FieldOfView - Fov.extra
		scoped = weapon ~= nil and weapon.Scoped
	end
	-- (the mouse turns less, to match what's on screen, and slower still through a scope)
	UserInputService.MouseDeltaSensitivity = if now then (if scoped then SCOPE_FOV * SCOPE_TURN else AIM_FOV) / normal else 1
	if not now then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		if scoped then
			setHidden(false)
		end
	end
	shade.Visible = now and scoped
	mark.Visible = now and not scoped
	scope:FireServer(now)
	for _, listener in listeners do
		listener()
	end
end

-- Moves the camera in over the shoulder, short of any wall.
local function overShoulder(camera: Camera, head: BasePart, amount: number)
	local turn = camera.CFrame.Rotation
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.RespectCanCollide = true
	local function clear(from: Vector3, offset: Vector3): Vector3
		local hit = workspace:Spherecast(from, 0.4, offset, params)
		return from + (if hit then offset.Unit * hit.Distance else offset)
	end
	local side = clear(head.Position, turn * Vector3.new(SHOULDER.X, SHOULDER.Y, 0))
	local back = clear(side, turn * Vector3.new(0, 0, SHOULDER.Z))
	camera.CFrame = CFrame.new(camera.CFrame.Position:Lerp(back, amount)) * turn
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

	-- without a scope: a dot, and four ticks round it
	mark = Theme.new("Frame", { Name = "Mark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 1, Visible = false, Parent = gui })
	local function line(x: number, y: number, w: number, h: number)
		Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = C.Text, BorderSizePixel = 0, Parent = mark }, {
			Theme.corner(2),
			Theme.new("UIStroke", { Color = C.Ink, Thickness = 1.5, Transparency = 0.25 }),
		})
	end
	line(0, 0, 4, 4)
	line(-15, 0, 10, 3)
	line(15, 0, 10, 3)
	line(0, -15, 3, 10)
	line(0, 15, 3, 10)

	button = Theme.new("TextButton", {
		Name = "ScopeButton",
		Text = "Aim",
		TextSize = 14,
		TextColor3 = C.Text,
		Font = Theme.Fonts.Bold,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 1),
		-- (clear of the bar, the heat panel and the jump button)
		Position = UDim2.new(1, -170, 1, -76),
		Size = UDim2.fromOffset(72, 72),
		Visible = false,
		Parent = gui,
	}, { Theme.corner(36), Theme.ink(2.5) })
	button.Activated:Connect(function()
		wanted = not wanted
	end)

	local context = Instance.new("InputContext")
	context.Name = "Scope"
	context.Sink = false
	local action = Instance.new("InputAction")
	action.Name = "Look"
	action.Type = Enum.InputActionType.Bool
	for _, key in { Enum.KeyCode.Q, Enum.KeyCode.ButtonL2 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Parent = context
	action.Pressed:Connect(function()
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if wanted then
			wanted = false
			pressedAt = 0
		elseif aimable() then
			wanted = true
			pressedAt = os.clock()
		end
	end)
	action.Released:Connect(function()
		if os.clock() - pressedAt > TAP_SECONDS then
			wanted = false
		end
	end)
	context.Parent = gui

	Players.PlayerRemoving:Connect(function(other)
		if glints[other] then
			glints[other]:Destroy()
			glints[other] = nil
		end
	end)
	-- (after CameraSolid, which would move it off the shoulder)
	RunService:BindToRenderStep("Scope", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local tool, weapon = aimable()
		button.Visible = tool ~= nil and UserInputService.PreferredInput == Enum.PreferredInput.Touch
		-- (another gun, or none, starts afresh)
		if not tool or (on and tool ~= aimedWith) then
			wanted = false
		end
		if wanted then
			set(tool, weapon)
		else
			set(nil, nil)
		end
		local camera = workspace.CurrentCamera
		if camera and camera.CameraType == Enum.CameraType.Custom then
			local want = if on then (if scoped then SCOPE_FOV else AIM_FOV) else normal + Fov.extra
			if math.abs(camera.FieldOfView - want) > 0.05 then
				camera.FieldOfView += (want - camera.FieldOfView) * math.min(1, dt * SPEED)
			elseif camera.FieldOfView ~= want then
				camera.FieldOfView = want
			end
			local character = player.Character
			local head = character and character:FindFirstChild("Head") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if on and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
				UserInputService.MouseIconEnabled = false
			end
			if on and scoped and head then
				over = 0
				camera.CFrame = CFrame.new(head.Position + Vector3.new(0, 0.3, 0)) * camera.CFrame.Rotation
				setHidden(true)
				return updateGlints()
			end
			-- (in first person, or out of a car's window, it only closes up)
			local near = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 1.5
			local move = on and not near and humanoid ~= nil and humanoid.SeatPart == nil
			over += ((if move then 1 else 0) - over) * math.min(1, dt * SPEED)
			if over > 0.01 and head and not near then
				overShoulder(camera, head, over)
			end
		end
		updateGlints()
	end)
end

return ScopeController
