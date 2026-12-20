--!strict
-- The dropoff handover (v0.4 skimming). The collector's Deliver prompt has the server open this
-- panel: the collector's line, the cargo's units, and a slider for how many to hand over. Units
-- kept back become goods for the fence (the panel shows roughly what they'd fetch, and whether
-- they're hot). After Hand over, the panel shows the collector's reaction line by line (a count,
-- a pause, a recount, a look) until the server closes it. The server decides everything; this
-- only renders and sends the number.
--
-- Code words (v0.4): "Ask for the word" has the collector say it (an impostor gets it wrong,
-- dodges, or stammers; asking an honest one every time annoys them), and "Not you" turns them
-- away (an impostor runs; the real one is insulted).
--
-- What the collector says shows in a speech bubble over their head (UI/SpeechBubble); the
-- panel holds the count, the slider and the buttons.
--
-- Mouse/touch: drag the bar or use - and +. Keyboard: Left/Right arrows. Gamepad: D-pad
-- left/right, A to hand over, B to leave.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local SpeechBubble = require(script.Parent.Parent.UI.SpeechBubble)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts

local handOver = Remotes.func("HandOverCargo")
local handoverAction = Remotes.func("HandoverAction")

local HandoverController = {}

local panel: Frame
local setPlate: (name: string, caption: string?, color: Color3?) -> ()
-- the collector being talked to, whose bubble shows their lines
local speaker: Model? = nil
local countLabel: TextLabel
local keepLabel: TextLabel
local warnLabel: TextLabel
local track: Frame
local fill: Frame
local controls: Frame
local submit: TextButton
local actions: Frame
local askButton: TextButton
local refuseButton: TextButton

local view: Types.HandoverView? = nil
local handed = 0
local isOpen = false
local sent = false
local dragging = false

local function paint()
	local v = view
	if not v then
		return
	end
	local kept = v.units - handed
	countLabel.Text = `Hand over <b>{handed}</b> of {v.units}`
	fill.Size = UDim2.fromScale(handed / v.units, 1)
	if kept > 0 then
		local hot = if v.hot then `  <font color="#{C.Danger:ToHex()}"><b>HOT</b></font>` else ""
		keepLabel.Text = `Keep {kept}× {v.cargo} · about {Theme.money(kept * v.unitOffer)} at the fence{hot}`
		keepLabel.TextColor3 = C.HeatLow
		submit.Text = `Hand over {handed}, keep {kept}`
	else
		keepLabel.Text = "Keep nothing back"
		keepLabel.TextColor3 = C.TextDim
		submit.Text = "Hand over all of it"
	end
end

local function setHanded(n: number)
	local v = view
	if not v or sent then
		return
	end
	handed = math.clamp(math.round(n), v.minHanded, v.units)
	paint()
end

local function close()
	if not isOpen then
		return
	end
	isOpen = false
	dragging = false
	SpeechBubble.clear(speaker, 3)
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
		GuiService.SelectedObject = nil
	end
	local fade = TweenService:Create(panel, TweenInfo.new(0.2), { Position = UDim2.new(0.5, 0, 1, 40) })
	fade:Play()
	fade.Completed:Connect(function()
		if not isOpen then
			panel.Visible = false
		end
	end)
end

local function open(v: Types.HandoverView)
	view = v
	isOpen = true
	sent = false
	handed = v.units
	setPlate(v.collector, `Collecting for {v.syndicate}`, v.color or C.Dropoff)
	speaker = if typeof(v.npc) == "Instance" and (v.npc :: Instance):IsA("Model") then v.npc else nil
	SpeechBubble.say(speaker, `"{v.line}"`, { hold = true })
	warnLabel.Visible = v.wary
	controls.Visible = v.owner == nil
	submit.Visible = true
	submit.Active = true
	actions.Visible = true
	askButton.Active = true
	askButton.TextTransparency = 0
	paint()
	panel.Visible = true
	panel.Position = UDim2.new(0.5, 0, 1, 40)
	TweenService:Create(panel, TweenInfo.new(0.3, Enum.EasingStyle.Quint), { Position = UDim2.new(0.5, 0, 1, -Theme.panelRise()) }):Play()
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = submit
	end
end

local function send()
	if not isOpen or sent or not view then
		return
	end
	sent = true
	submit.Active = false
	controls.Visible = false
	submit.Visible = false
	actions.Visible = false
	local ok, accepted = pcall(function()
		return handOver:InvokeServer(handed)
	end)
	if not (ok and accepted) then
		-- moved away, or the job ended meanwhile
		close()
	end
end

-- one line of the collector's reaction
local BEAT_COLORS: { [string]: Color3 } = {
	count = C.Text,
	pause = C.TextDim,
	recount = C.HeatLow,
	fine = C.Cash,
	letGo = C.Text,
	caught = C.Danger,
}

local function beat(kind: string, line: string)
	if not isOpen then
		return
	end
	SpeechBubble.say(speaker, `"{line}"`, { hold = true, color = BEAT_COLORS[kind] or C.Text })
end

-- how each answer to the code-word buttons reads
local ACTION_COLORS: { [string]: Color3 } = {
	word = C.Cash,
	annoyed = C.TextDim,
	suspicious = C.HeatLow,
	fled = C.Danger,
	refused = C.TextDim,
}

local function act(action: string)
	if not isOpen or sent then
		return
	end
	if action == "ask" then
		askButton.Active = false
		askButton.TextTransparency = 0.5
	end
	local ok, reply = pcall(function()
		return handoverAction:InvokeServer(action)
	end)
	if not (ok and typeof(reply) == "table") then
		return
	end
	SpeechBubble.say(speaker, `"{reply.line}"`, { hold = true, color = ACTION_COLORS[reply.kind] or C.Text })
	if reply.close then
		sent = true
		controls.Visible = false
		submit.Visible = false
		actions.Visible = false
		task.delay(1.6, close)
	end
end

local function setFromX(x: number)
	local v = view
	if not v then
		return
	end
	local share = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
	setHanded(share * v.units)
end

local function build()
	local gui = Theme.new("ScreenGui", {
		Name = "Handover",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})
	panel = Theme.panel({
		Name = "Handover",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 40),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Theme.new("UISizeConstraint", { MaxSize = Vector2.new(520, math.huge), Parent = panel })
	Theme.padding(16, 14).Parent = panel
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = panel })

	local head, set = Theme.namePlate(panel)
	setPlate = set
	head.LayoutOrder = 1
	local leave = Theme.new("TextButton", {
		Text = "Leave",
		Font = F.Bold,
		TextSize = 12,
		TextColor3 = C.TextDim,
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 70, 0, 20),
		Position = UDim2.new(1, -70, 0, 0),
		Parent = head,
	})
	leave.Activated:Connect(function()
		if not sent then
			close()
		end
	end)

	-- (their line is in the bubble over their head)
	-- a warning sign: this collector has said they count every unit
	warnLabel = Theme.caption("They're watching the count closely.", {
		TextColor3 = C.Danger,
		TextSize = 11,
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 3,
		Visible = false,
		Parent = panel,
	})

	controls = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 64), LayoutOrder = 4, Parent = panel })
	countLabel = Theme.label({ RichText = true, Font = F.Bold, TextSize = 15, Size = UDim2.new(1, 0, 0, 18), Parent = controls })
	local minus = Theme.button({ Text = "−", TextSize = 20, Size = UDim2.fromOffset(36, 28), Position = UDim2.fromOffset(0, 24), Parent = controls })
	local plus = Theme.button({ Text = "+", TextSize = 20, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(36, 28), Position = UDim2.new(1, 0, 0, 24), Parent = controls })
	track, fill = Theme.bar({ Size = UDim2.new(1, -88, 0, 12), Position = UDim2.new(0, 44, 0, 32), Active = true, Parent = controls }, C.Dropoff)
	keepLabel = Theme.caption("", { RichText = true, TextSize = 11, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 54), Parent = controls })
	minus.Activated:Connect(function()
		setHanded(handed - 1)
	end)
	plus.Activated:Connect(function()
		setHanded(handed + 1)
	end)
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	-- the code-word buttons: ask for the word, or turn them away
	actions = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 5, Parent = panel })
	askButton = Theme.button({ Name = "AskWord", Text = "Ask for the word", TextSize = 14, Size = UDim2.new(0.5, -4, 1, 0), Parent = actions })
	refuseButton = Theme.button({
		Name = "Refuse",
		Text = "Not you",
		TextSize = 14,
		TextColor3 = C.Danger,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.new(0.5, -4, 1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = actions,
	})
	askButton.Activated:Connect(function()
		task.spawn(act, "ask")
	end)
	refuseButton.Activated:Connect(function()
		task.spawn(act, "refuse")
	end)

	submit = Theme.button({
		Name = "HandOver",
		Text = "",
		TextSize = 18,
		BackgroundColor3 = C.Accent,
		TextColor3 = C.OnAccent,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = 6,
		Selectable = true,
		Parent = panel,
	})
	submit.Activated:Connect(function()
		task.spawn(send)
	end)
end

function HandoverController.isOpen(): boolean
	return isOpen
end

function HandoverController.init()
	build()
	Remotes.event("CollectorDialogue").OnClientEvent:Connect(function(action: string, payload: any)
		if action == "open" and typeof(payload) == "table" and typeof(payload.units) == "number" then
			open(payload :: Types.HandoverView)
		elseif action == "beat" and typeof(payload) == "table" then
			beat(tostring(payload.kind), tostring(payload.line or ""))
		elseif action == "close" then
			task.delay(0.6, close)
		end
	end)
	-- a job that ends some other way (busted, failed) closes it too
	Remotes.event("ContractUpdated").OnClientEvent:Connect(function(status: Types.JobStatus)
		if status ~= "pickedUp" and status ~= "delivered" and not sent then
			close()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not isOpen or sent then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB then
			close()
		elseif gameProcessed then
			return
		elseif key == Enum.KeyCode.Left or key == Enum.KeyCode.DPadLeft then
			setHanded(handed - 1)
		elseif key == Enum.KeyCode.Right or key == Enum.KeyCode.DPadRight then
			setHanded(handed + 1)
		end
	end)
end

return HandoverController
