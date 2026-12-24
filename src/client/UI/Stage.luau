--!strict
-- Takes over the screen for something with its own view: photo mode, a game of pool, a dart board, an
-- arcade machine. Hides the rest of the game's screen, holds the character still (on this client
-- only) and puts the camera where it's told. One at a time.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer

local Stage = {}

export type Options = {
	-- the screen it uses, which stays up
	gui: ScreenGui,
	-- where the camera is, every frame, and how wide it sees
	camera: (dt: number) -> (CFrame, number),
	-- the character still turns up in the picture (photo mode); otherwise they're out of the way
	keepCharacter: boolean?,
	-- other screens that stay up with it
	also: { ScreenGui }?,
	-- leave the character free to be posed but not moved
	onStop: (() -> ())?,
}

local undo: (() -> ())? = nil

function Stage.active(): boolean
	return undo ~= nil
end

function Stage.stop()
	local run = undo
	undo = nil
	if run then
		run()
	end
end

function Stage.start(options: Options): boolean
	if undo then
		return false
	end
	local hidden: { ScreenGui } = {}
	for _, other in player:WaitForChild("PlayerGui"):GetChildren() do
		if other:IsA("ScreenGui") and other ~= options.gui and other.Enabled and not (options.also and table.find(options.also, other)) then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	local core: { Enum.CoreGuiType } = {}
	for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat, Enum.CoreGuiType.Backpack } do
		if StarterGui:GetCoreGuiEnabled(kind) then
			table.insert(core, kind)
			StarterGui:SetCoreGuiEnabled(kind, false)
		end
	end
	local prompts = ProximityPromptService.Enabled
	ProximityPromptService.Enabled = false
	local touch = GuiService.TouchControlsEnabled
	GuiService.TouchControlsEnabled = false
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and (root.Anchored or (character :: Model):FindFirstChildOfClass("Humanoid") and ((character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid).SeatPart) then
		root = nil
	end
	if root then
		root.Anchored = true
	end
	local camera = workspace.CurrentCamera
	local before, fov = camera.CameraType, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	local faded: { BasePart } = {}
	if character and not options.keepCharacter then
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(faded, part)
			end
		end
	end
	RunService:BindToRenderStep("Stage", Enum.RenderPriority.Last.Value, function(dt)
		local cframe, wide = options.camera(dt)
		workspace.CurrentCamera.CFrame = cframe
		workspace.CurrentCamera.FieldOfView = wide
		for _, part in faded do
			part.LocalTransparencyModifier = 1
		end
	end)
	-- (a knockout, an arrest or a new character ends it)
	local gone = character and character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(workspace) then
			Stage.stop()
		end
	end)
	local jailed = player:GetAttributeChangedSignal("Jailed"):Connect(Stage.stop)
	local held = player:GetAttributeChangedSignal("BustProgress"):Connect(function()
		if ((player:GetAttribute("BustProgress") :: number?) or 0) > 0 then
			Stage.stop()
		end
	end)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local health = if humanoid then humanoid.Health else 0
	local hurt = humanoid and humanoid.HealthChanged:Connect(function(now)
		if now < health then
			Stage.stop()
		end
		health = now
	end)
	undo = function()
		RunService:UnbindFromRenderStep("Stage")
		jailed:Disconnect()
		held:Disconnect()
		if gone then
			gone:Disconnect()
		end
		if hurt then
			hurt:Disconnect()
		end
		for _, part in faded do
			part.LocalTransparencyModifier = 0
		end
		for _, other in hidden do
			other.Enabled = true
		end
		for _, kind in core do
			StarterGui:SetCoreGuiEnabled(kind, true)
		end
		ProximityPromptService.Enabled = prompts
		GuiService.TouchControlsEnabled = touch
		if root then
			root.Anchored = false
		end
		camera.CameraType = before
		camera.FieldOfView = fov
		if options.onStop then
			options.onStop()
		end
	end
	return true
end

-- An input for a game that has the stage: keys and a button, in `context`.
function Stage.action(context: InputContext, name: string, keys: { Enum.KeyCode }, button: GuiButton?): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	if button then
		local touch = Instance.new("InputBinding")
		touch.UIButton = button
		touch.Parent = action
	end
	action.Parent = context
	return action
end

function Stage.context(name: string): InputContext
	local context = Instance.new("InputContext")
	context.Name = name
	context.Priority = 2000
	context.Sink = true
	context.Enabled = false
	context.Parent = game:GetService("ReplicatedStorage")
	return context
end

return Stage
