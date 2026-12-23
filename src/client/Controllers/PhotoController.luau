--!strict
-- Photo mode, from the phone's Hangout app: the game's screen goes away and the camera's yours. Drag to
-- look round, scroll or pinch to come closer, move the picture with W A S D (or two fingers' worth of
-- buttons), pick a pose, a filter and a frame, and take it. The picture goes to Roblox's own
-- captures, if they say yes. You stand where you are, and trouble ends it (UI/Stage).

local CaptureService = game:GetService("CaptureService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Emotes = require(ReplicatedStorage.Shared.Emotes)
local EmoteController = require(script.Parent.EmoteController)
local Stage = require(script.Parent.Parent.UI.Stage)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts

local PhotoController = {}

local NEAREST, FURTHEST, ROAM = 3, 42, 24

type Filter = { name: string, tint: Color3, saturation: number, contrast: number, brightness: number }
local rgb = Color3.fromRGB
local FILTERS: { Filter } = {
	{ name = "Plain", tint = rgb(255, 255, 255), saturation = 0, contrast = 0, brightness = 0 },
	{ name = "Golden", tint = rgb(255, 226, 186), saturation = 0.18, contrast = 0.08, brightness = 0.02 },
	{ name = "Noir", tint = rgb(255, 255, 255), saturation = -1, contrast = 0.32, brightness = -0.03 },
	{ name = "Vice", tint = rgb(255, 196, 238), saturation = 0.35, contrast = 0.12, brightness = 0 },
	{ name = "Cold case", tint = rgb(190, 214, 255), saturation = -0.3, contrast = 0.16, brightness = -0.02 },
	{ name = "Faded", tint = rgb(250, 238, 220), saturation = -0.4, contrast = -0.14, brightness = 0.06 },
	{ name = "Comic", tint = rgb(255, 255, 255), saturation = 0.75, contrast = 0.38, brightness = 0.03 },
}
local FRAMES = { "None", "Movie", "Polaroid", "Wanted" }

local gui: ScreenGui
local bar: Frame
local frames: { [string]: Frame } = {}
local poseButton: TextButton
local filterButton: TextButton
local frameButton: TextButton
local focusButton: TextButton
local blink: Frame
local context: InputContext
local color: ColorCorrectionEffect
local depth: DepthOfFieldEffect

local on = false
local yaw, pitch, reach, pan, wide = 0, 0.1, 12, Vector3.zero, 60
local poseAt, filterAt, frameAt = 0, 1, 1
local focus = false
local dragging: InputObject? = nil

local function middle(): Vector3
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position + Vector3.new(0, 1.2, 0) else workspace.CurrentCamera.CFrame.Position
end

local function show()
	local pose = Emotes.List[poseAt]
	poseButton.Text = `Pose: {if pose then pose.name else "Natural"}`
	local filter = FILTERS[filterAt]
	filterButton.Text = `Filter: {filter.name}`
	frameButton.Text = `Frame: {FRAMES[frameAt]}`
	focusButton.Text = if focus then "Blur: on" else "Blur: off"
	color.TintColor, color.Saturation, color.Contrast, color.Brightness = filter.tint, filter.saturation, filter.contrast, filter.brightness
	depth.Enabled = focus and on
	for name, frame in frames do
		frame.Visible = name == FRAMES[frameAt]
	end
end

local function view(dt: number): (CFrame, number)
	-- (a signal ends by itself; for a picture it's held)
	local pose, posed = Emotes.List[poseAt], player.Character
	if pose and posed and posed:GetAttribute("Emote") == nil then
		EmoteController.play(pose.id)
	end
	local turn = CFrame.fromEulerAnglesYXZ(-pitch, yaw, 0)
	if not UserInputService:GetFocusedTextBox() then
		local x, y, z = 0, 0, 0
		local function held(key: Enum.KeyCode): number
			return if UserInputService:IsKeyDown(key) then 1 else 0
		end
		x = held(Enum.KeyCode.D) - held(Enum.KeyCode.A)
		z = held(Enum.KeyCode.S) - held(Enum.KeyCode.W)
		y = held(Enum.KeyCode.E) - held(Enum.KeyCode.Q)
		for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			local at = input.Position
			if input.KeyCode == Enum.KeyCode.Thumbstick1 and Vector2.new(at.X, at.Y).Magnitude > 0.15 then
				x += at.X
				z -= at.Y
			elseif input.KeyCode == Enum.KeyCode.Thumbstick2 and Vector2.new(at.X, at.Y).Magnitude > 0.15 then
				yaw -= at.X * dt * 2
				pitch = math.clamp(pitch - at.Y * dt * 1.6, -1.2, 1.35)
			end
		end
		pan += turn:VectorToWorldSpace(Vector3.new(x, 0, z)) * dt * 11 + Vector3.new(0, y * dt * 8, 0)
		if pan.Magnitude > ROAM then
			pan = pan.Unit * ROAM
		end
	end
	local from = middle() + pan
	local at = from + turn:VectorToWorldSpace(Vector3.new(0, 0, reach))
	-- (not through the floor or a wall)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(from, at - from, params)
	if hit then
		at = hit.Position + (from - at).Unit * 0.6
	end
	depth.FocusDistance = (at - middle()).Magnitude
	return CFrame.lookAt(at, at + turn.LookVector), wide
end

local function take()
	bar.Visible = false
	task.wait()
	local ok = pcall(function()
		CaptureService:CaptureScreenshot(function(id)
			bar.Visible = on
			blink.BackgroundTransparency = 0
			for i = 1, 8 do
				task.wait(0.03)
				blink.BackgroundTransparency = i / 8
			end
			if id then
				pcall(function()
					CaptureService:PromptSaveCapturesToGallery({ id }, function() end)
				end)
			end
		end)
	end)
	if not ok then
		bar.Visible = on
	end
	-- (a device that never answers still gets its buttons back)
	task.delay(4, function()
		bar.Visible = on
	end)
end

function PhotoController.close()
	if on then
		Stage.stop()
	end
end

function PhotoController.open(): boolean
	local character = player.Character
	if on or not character or player:GetAttribute("Arena") or player:GetAttribute("Playing") then
		return false
	end
	local look = workspace.CurrentCamera.CFrame.LookVector
	-- from in front of them, whichever way the camera was
	yaw, pitch, reach, pan, wide = math.atan2(look.X, look.Z), 0.1, 12, Vector3.zero, 60
	local root = character.PrimaryPart
	if root then
		local ahead = root.CFrame.LookVector
		yaw = math.atan2(ahead.X, ahead.Z) + 0.45
	end
	poseAt, filterAt, frameAt, focus = 0, 1, 1, false
	on = Stage.start({
		gui = gui,
		camera = view,
		keepCharacter = true,
		onStop = function()
			on = false
			gui.Enabled = false
			context.Enabled = false
			color.Enabled, depth.Enabled = false, false
			dragging = nil
			if poseAt > 0 then
				EmoteController.play(nil)
			end
		end,
	})
	if on then
		gui.Enabled = true
		bar.Visible = true
		context.Enabled = true
		color.Enabled = true
		show()
	end
	return on
end

function PhotoController.init()
	gui = Theme.new("ScreenGui", { Name = "Photo", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false, IgnoreGuiInset = true, DisplayOrder = 20, Parent = player:WaitForChild("PlayerGui") })
	color = Theme.new("ColorCorrectionEffect", { Name = "PhotoFilter", Enabled = false, Parent = Lighting })
	depth = Theme.new("DepthOfFieldEffect", { Name = "PhotoFocus", Enabled = false, FarIntensity = 0.9, NearIntensity = 0.3, InFocusRadius = 7, Parent = Lighting })

	-- the frames
	local function sheet(name: string): Frame
		local f = Theme.new("Frame", { Name = name, BackgroundTransparency = 1, Visible = false, Size = UDim2.fromScale(1, 1), Parent = gui })
		frames[name] = f
		return f
	end
	local function strip(parent: Frame, at: UDim2, size: UDim2, tint: Color3)
		Theme.new("Frame", { BackgroundColor3 = tint, BorderSizePixel = 0, Position = at, Size = size, Parent = parent })
	end
	local movie = sheet("Movie")
	strip(movie, UDim2.new(), UDim2.fromScale(1, 0.12), Color3.new())
	strip(movie, UDim2.fromScale(0, 0.88), UDim2.fromScale(1, 0.12), Color3.new())
	local function border(parent: Frame, tint: Color3, side: number, top: number, bottom: number)
		strip(parent, UDim2.new(), UDim2.new(0, side, 1, 0), tint)
		strip(parent, UDim2.new(1, -side, 0, 0), UDim2.new(0, side, 1, 0), tint)
		strip(parent, UDim2.new(), UDim2.new(1, 0, 0, top), tint)
		strip(parent, UDim2.new(0, 0, 1, -bottom), UDim2.new(1, 0, 0, bottom), tint)
	end
	local snap = sheet("Polaroid")
	border(snap, rgb(250, 248, 242), 36, 36, 120)
	Theme.label({ Text = "Syndicate City", Font = F.Display, TextSize = 34, TextColor3 = rgb(70, 66, 80), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -104), Size = UDim2.new(1, 0, 0, 60), Parent = snap })
	local wanted = sheet("Wanted")
	border(wanted, rgb(226, 200, 150), 40, 104, 104)
	Theme.label({ Text = "WANTED", Font = F.Display, TextSize = 74, TextColor3 = rgb(84, 52, 36), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 82), Parent = wanted })
	Theme.label({ Text = player.DisplayName, Font = F.Display, TextSize = 46, TextColor3 = rgb(84, 52, 36), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -90), Size = UDim2.new(1, 0, 0, 72), Parent = wanted })
	blink = Theme.new("Frame", { Name = "Blink", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = gui })

	bar = Theme.panel({ Name = "Bar", Active = true, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(780, 58), ZIndex = 10, Parent = gui })
	Theme.padding(10, 9).Parent = bar
	local scale = Theme.new("UIScale", { Parent = bar })
	local function fit()
		scale.Scale = math.clamp((workspace.CurrentCamera.ViewportSize.X - 24) / 780, 0.45, 1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()
	Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 10), Parent = bar })
	local function button(order: number, text: string, accent: boolean?): TextButton
		return Theme.button({ Text = text, TextSize = 14, LayoutOrder = order, Size = UDim2.new(0, 100, 1, 0), BackgroundColor3 = if accent then C.Accent else C.PanelRaised, TextColor3 = if accent then C.Ink else C.Text, Parent = bar })
	end
	poseButton = button(1, "")
	filterButton = button(2, "")
	frameButton = button(3, "")
	focusButton = button(4, "")
	local shoot = button(5, "Take it", true)
	local done = button(6, "Done")
	poseButton.Activated:Connect(function()
		poseAt = (poseAt + 1) % (#Emotes.List + 1)
		local pose = Emotes.List[poseAt]
		EmoteController.play(if pose then pose.id else nil)
		show()
	end)
	filterButton.Activated:Connect(function()
		filterAt = filterAt % #FILTERS + 1
		show()
	end)
	frameButton.Activated:Connect(function()
		frameAt = frameAt % #FRAMES + 1
		show()
	end)
	focusButton.Activated:Connect(function()
		focus = not focus
		show()
	end)
	context = Stage.context("PhotoInput")
	context.Sink = false
	Stage.action(context, "Take", { Enum.KeyCode.Return, Enum.KeyCode.ButtonR2 }, shoot).Pressed:Connect(take)
	Stage.action(context, "Done", { Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB }, done).Pressed:Connect(PhotoController.close)
	Stage.action(context, "Pose", { Enum.KeyCode.ButtonX }).Pressed:Connect(function()
		poseAt = (poseAt + 1) % (#Emotes.List + 1)
		local pose = Emotes.List[poseAt]
		EmoteController.play(if pose then pose.id else nil)
		show()
	end)
	Stage.action(context, "Filter", { Enum.KeyCode.ButtonY }).Pressed:Connect(function()
		filterAt = filterAt % #FILTERS + 1
		show()
	end)

	UserInputService.InputBegan:Connect(function(input, taken)
		if on and not taken and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = input
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == dragging then
			dragging = nil
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not on then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			reach = math.clamp(reach * (1 - input.Position.Z * 0.12), NEAREST, FURTHEST)
		elseif dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseMovement) then
			local delta = input.Delta
			if delta.Magnitude == 0 and input.UserInputType == Enum.UserInputType.MouseMovement then
				delta = Vector3.new(UserInputService:GetMouseDelta().X, UserInputService:GetMouseDelta().Y, 0)
			end
			yaw -= delta.X * 0.006
			pitch = math.clamp(pitch + delta.Y * 0.005, -1.2, 1.35)
		end
	end)
	UserInputService.TouchPinch:Connect(function(_, by, _, state)
		if on and state == Enum.UserInputState.Change then
			reach = math.clamp(reach / math.max(0.9, math.min(1.1, by)), NEAREST, FURTHEST)
		end
	end)
end

return PhotoController
