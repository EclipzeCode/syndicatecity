--!strict
-- Ironhold's yard, on screen (server: YardService, the sums in Shared/YardRules):
--   with a ball    hold the button to run the power meter, let go in the green. The green narrows
--                  the further out you are. Everyone's ball is dribbled here too: the server only
--                  says who has it
--   working out    a marker sweeps across a bar; press as it crosses the green for a rep
-- Both use the same button: the mouse, the right trigger, or a big one on a touch screen.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local YardRules = require(ReplicatedStorage.Shared.YardRules)
local HudController = require(script.Parent.HudController)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local CFG = Config.Yard
local GREEN = Color3.fromRGB(94, 214, 120)

local YardController = {}

local yard = Remotes.event("Yard")

local gui: ScreenGui
local panel: Frame
local title: TextLabel
local count: TextLabel
local zone: Frame
local mark: Frame
local act: TextButton
local leave: TextButton
local popup: TextLabel
local popupHolder: Frame
local context: InputContext

type Work = { kind: string, reps: number, of: number }
local ball: BasePart? = nil
local work: Work? = nil
local workFrom = 0
-- when the shot being lined up started
local charging: number? = nil

local WIDTH = 330
local TRACK = WIDTH - 32

local function keyName(pointer: string, pad: string): string
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Gamepad then pad elseif input == Enum.PreferredInput.Touch then "" else pointer
end

local function hinted(text: string, pointer: string, pad: string): string
	local key = keyName(pointer, pad)
	return if key == "" then text else `{text} ({key})`
end

-- How far the rim they'd shoot at is (the server picks it the same way).
local function rimDistance(): number?
	local character, camera = player.Character, workspace.CurrentCamera
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not camera then
		return nil
	end
	local look = (camera.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local best, bestScore = nil, -math.huge
	for _, rim in CollectionService:GetTagged(Config.Tags.YardRim) do
		local to = (rim.Position - root.Position) * Vector3.new(1, 0, 1)
		if to.Magnitude <= CFG.Range and to.Magnitude > 0.1 then
			local score = to.Unit:Dot(look) - to.Magnitude / CFG.Range * 0.3
			if score > bestScore then
				best, bestScore = to.Magnitude, score
			end
		end
	end
	return best
end

local function setZone(middle: number, wide: number)
	zone.Position = UDim2.fromScale(middle, 0)
	zone.Size = UDim2.fromScale(wide, 1)
end

local function refresh()
	local w = work
	local on = ball ~= nil or w ~= nil
	panel.Visible = on
	-- (down at the bottom on a phone, clear of the middle of the view)
	local rise = if Theme.shortScreen() then 14 else 76
	panel.Position = UDim2.new(0.5, 0, 1, -rise)
	popupHolder.Position = UDim2.new(0.5, 0, 1, -rise - 144)
	context.Enabled = on
	player:SetAttribute("YardBusy", if on then true else nil)
	if w then
		local plan = (CFG.Work :: any)[w.kind]
		title.Text = plan.Name
		count.Text = `{w.reps} / {w.of}`
		act.Text = hinted(plan.Button, "click", "RT")
		leave.Text = hinted("Stop", "Q", "B")
		setZone(0.5, plan.Zone)
	elseif ball then
		title.Text = "Basketball"
		count.Text = ""
		act.Text = hinted("Hold to shoot", "click", "RT")
		leave.Text = hinted("Drop", "Q", "B")
	end
end

local function press()
	local w = work
	if w then
		local plan = (CFG.Work :: any)[w.kind]
		local good = YardRules.onBeat(YardRules.marker(os.clock() - workFrom, w.reps, plan), plan)
		yard:FireServer("rep", good)
		mark.BackgroundColor3 = if good then GREEN else C.Danger
		task.delay(0.18, function()
			mark.BackgroundColor3 = Color3.new(1, 1, 1)
		end)
	elseif ball and not charging then
		charging = os.clock()
		yard:FireServer("aim", true)
	end
end

local function release()
	local from = charging
	charging = nil
	local camera = workspace.CurrentCamera
	if ball and from and camera then
		yard:FireServer("shoot", YardRules.power(os.clock() - from, CFG), camera.CFrame.LookVector)
	end
end

local function quit()
	charging = nil
	if work then
		yard:FireServer("stop")
	elseif ball then
		yard:FireServer("drop")
	end
end

-- A line that pops up over the panel and floats off.
local popped = 0
local function pop(text: string, color: Color3)
	popped += 1
	local this = popped
	popup.Text = text
	popup.TextColor3 = color
	task.spawn(function()
		local from = os.clock()
		while popped == this do
			local t = (os.clock() - from) / 1.7
			if t >= 1 then
				popup.Text = ""
				return
			end
			popup.Position = UDim2.new(0.5, 0, 0, -10 - 26 * math.sin(math.min(t * 3, 1) * math.pi / 2))
			popup.TextTransparency = math.max(0, t - 0.6) / 0.4
			popup.TextStrokeTransparency = popup.TextTransparency
			RunService.Heartbeat:Wait()
		end
	end)
end

-- Every ball being carried: bounced beside whoever has it as they go, held up when they aim.
local bounce = 0
local function dribble(dt: number)
	bounce += dt * 7.5
	for _, part in CollectionService:GetTagged(Config.Tags.YardBallPart) do
		local weld = part:FindFirstChild("Hold")
		if weld and weld:IsA("Weld") and weld.Part0 then
			if part:GetAttribute("Aim") then
				weld.C0 = weld.C0:Lerp(CFrame.new(0.7, 2.7, -1.1), math.min(1, dt * 14))
			else
				local v = weld.Part0.AssemblyLinearVelocity
				local moving = Vector3.new(v.X, 0, v.Z).Magnitude > 3
				local up = if moving then math.abs(math.sin(bounce)) else 0.72
				weld.C0 = weld.C0:Lerp(CFrame.new(1.5, -2.2 + 2.5 * up, -1.7) * CFrame.Angles(-bounce, 0, 0), math.min(1, dt * 26))
			end
		end
	end
end

local function step(dt: number)
	dribble(dt)
	if not panel.Visible then
		return
	end
	local w = work
	if w then
		mark.Visible = true
		mark.Position = UDim2.fromScale(YardRules.marker(os.clock() - workFrom, w.reps, (CFG.Work :: any)[w.kind]), 0.5)
	else
		local distance = rimDistance()
		setZone(CFG.Sweet, if distance then YardRules.tolerance(distance, CFG) * 2 else 0)
		count.Text = if distance then `{if distance >= CFG.ThreeFrom then "3 points" else "2 points"} · {math.floor(distance + 0.5)} ft` else "Get closer"
		mark.Visible = charging ~= nil
		if charging then
			mark.Position = UDim2.fromScale(YardRules.power(os.clock() - charging, CFG), 0.5)
		end
	end
end

local function action(name: string, keys: { Enum.KeyCode }, button: GuiButton): InputAction
	local a = Instance.new("InputAction")
	a.Name = name
	a.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = a
	end
	local touch = Instance.new("InputBinding")
	touch.UIButton = button
	touch.Parent = a
	a.Parent = context
	return a
end

function YardController.init()
	gui = Theme.new("ScreenGui", { Name = "Yard", ResetOnSpawn = false, DisplayOrder = 6, Parent = player:WaitForChild("PlayerGui") })
	panel = Theme.panel({
		Name = "Panel",
		Visible = false,
		Active = true,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -76),
		Size = UDim2.fromOffset(WIDTH, 132),
		Parent = gui,
	})
	Theme.padding(16, 12).Parent = panel
	title = Theme.label({ Font = F.Bold, TextSize = 17, Size = UDim2.new(0.55, 0, 0, 20), Parent = panel })
	count = Theme.label({ TextSize = 15, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.55, 0, 0, 20), Parent = panel })
	local track = Theme.new("Frame", { Name = "Track", BackgroundColor3 = C.Track, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 30), Size = UDim2.fromOffset(TRACK, 22), Parent = panel }, { Theme.corner(8), Theme.ink(2) })
	zone = Theme.new("Frame", { Name = "Zone", BackgroundColor3 = GREEN, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.2, 1), Parent = track }, { Theme.corner(6) })
	mark = Theme.new("Frame", { Name = "Mark", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(7, 32), ZIndex = 3, Parent = track }, { Theme.corner(4), Theme.ink(2) })
	act = Theme.button({ Name = "Act", TextSize = 17, BackgroundColor3 = C.Accent, TextColor3 = C.OnAccent, Position = UDim2.fromOffset(0, 66), Size = UDim2.fromOffset(TRACK - 104, 42), Parent = panel })
	leave = Theme.button({ Name = "Leave", TextSize = 15, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 66), Size = UDim2.fromOffset(94, 42), Parent = panel })
	popup = Theme.label({ Font = F.Display, TextSize = 30, TextTruncate = Enum.TextTruncate.None, TextStrokeColor3 = C.Ink, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -10), Size = UDim2.fromOffset(460, 34) })
	popupHolder = Theme.new("Frame", { Name = "Popup", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -220), Size = UDim2.fromOffset(460, 4), Parent = gui })
	popup.Parent = popupHolder

	context = Instance.new("InputContext")
	context.Name = "YardInput"
	context.Priority = 2000
	context.Sink = true
	context.Enabled = false
	local main = action("Act", { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 }, act)
	local back = action("Leave", { Enum.KeyCode.Q, Enum.KeyCode.ButtonB }, leave)
	context.Parent = ReplicatedStorage
	main.Pressed:Connect(press)
	main.Released:Connect(release)
	back.Pressed:Connect(quit)

	yard.OnClientEvent:Connect(function(what: string, info: any)
		if what == "ball" then
			ball = info
			charging = nil
		elseif what == "work" then
			if info and not work then
				workFrom = os.clock()
			end
			work = info
		elseif what == "reward" then
			pop(if info.off > 0 then `{info.text} · {info.off}s off` else info.text, C.Cash)
			if info.jailed and info.off == 0 and not player:GetAttribute("YardMaxed") then
				player:SetAttribute("YardMaxed", true)
				HudController.notify("info", "That's all the time off you'll get", "Stay for the game if you like. The rest has to be served.", 6)
			end
		end
		refresh()
	end)
	player:GetAttributeChangedSignal("Jailed"):Connect(function()
		player:SetAttribute("YardMaxed", nil)
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	RunService.RenderStepped:Connect(step)
end

return YardController
