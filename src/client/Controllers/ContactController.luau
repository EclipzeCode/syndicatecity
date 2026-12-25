--!strict
-- The pickup contact: shows a contact's Talk prompt only to the player whose contract uses that
-- pickup (and the dropoff collector's Deliver prompt only to the player whose cargo goes there),
-- and runs the short dialogue the server opens (a line from the contact and three
-- answers). The server decides everything; this only renders and forward the choice.
-- What the contact says shows in a speech bubble over their head (UI/SpeechBubble); the panel
-- at the bottom holds only their name and the answers, except in a filmed talk (SceneController.film),
-- where it's on the panel too, over the answers (showLine). So do their one-off lines ("NpcSay",
-- e.g. why they won't load the cargo yet).
-- Answer with a click, a tap or a gamepad; Leave (Escape, gamepad B) closes it.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local ActionController = require(script.Parent.ActionController)
local HudController = require(script.Parent.HudController)
local SpeechBubble = require(script.Parent.Parent.UI.SpeechBubble)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts

local answerContact = Remotes.func("AnswerContact")
local closeContact = Remotes.event("CloseContact")

local ContactController = {}

-- the pickup the player's contract is waiting on, and the dropoff their cargo is headed to
-- ("" when none)
local activePickup = ""
local activeDropoff = ""

local panel: Frame
local gui: ScreenGui
local lineLabel: TextLabel
local setPlate: (name: string, caption: string?, color: Color3?) -> ()
-- the contact being talked to, whose bubble shows their lines
local speaker: Model? = nil
local buttons: { TextButton } = {}
local isOpen = false
-- a filmed talk: their lines are on the panel, not in the bubble
local filmed = false
local busy = false
local version = 0
-- someone other than a contact (StoryController): what answering them does. Returns what they say next, or nil
export type Said = { npc: Model?, name: string, caption: string, color: Color3, line: string, options: { string } }
local answers: ((index: number) -> Said?)? = nil

---------------------------------------------------------------------------------------------------
-- Prompts
---------------------------------------------------------------------------------------------------

local function updatePrompt(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.Enabled = activePickup ~= "" and prompt:GetAttribute("PickupName") == activePickup
	end
end

local function updateCollectorPrompt(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		local forUser = prompt:GetAttribute("ForUserId")
		prompt.Enabled = activeDropoff ~= "" and prompt:GetAttribute("DropoffName") == activeDropoff
			and (forUser == nil or forUser == player.UserId or forUser == player:GetAttribute("PartnerId"))
	end
end

local function updatePrompts()
	for _, prompt in CollectionService:GetTagged("ContactPrompt") do
		updatePrompt(prompt)
	end
	for _, prompt in CollectionService:GetTagged("CollectorPrompt") do
		updateCollectorPrompt(prompt)
	end
end

---------------------------------------------------------------------------------------------------
-- Dialogue
---------------------------------------------------------------------------------------------------

local function setButtonsActive(active: boolean)
	for _, button in buttons do
		button.Active = active
		button.AutoButtonColor = active
		button.TextTransparency = if active then 0 else 0.35
	end
end

local function resetButtons()
	for _, button in buttons do
		button.BackgroundColor3 = C.PanelRaised
		local stroke = button:FindFirstChild("Ink") :: UIStroke?
		if stroke then
			stroke.Color = C.Ink
		end
	end
end

function ContactController.close(tellServer: boolean)
	if not isOpen then
		return
	end
	isOpen = false
	version += 1
	local custom = answers
	answers = nil
	if tellServer then
		if custom then
			task.spawn(custom, 0)
		else
			closeContact:FireServer()
		end
	end
	-- leave their last line up long enough to read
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

-- What they've said, on the panel over the answers (nil: not there).
function ContactController.showLine(line: string?)
	lineLabel.Visible = line ~= nil
	-- (down over the lower bar, out of the picture: the rest of the screen's put away)
	gui.DisplayOrder = if line then 31 else 5
	filmed = line ~= nil
	if filmed then
		SpeechBubble.clear(speaker)
	end
	TweenService:Create(panel, TweenInfo.new(0.3, Enum.EasingStyle.Quint), { Position = UDim2.new(0.5, 0, 1, if line then -14 else -Theme.panelRise()) }):Play()
	lineLabel.TextSize = if player:GetAttribute("BigSubtitles") == true then 26 else 19
	if line then
		Theme.typewrite(lineLabel, line)
	end
end

local function open(contact: string, line: string, options: { string }, syndicate: string?, color: Color3?, npc: Model?)
	version += 1
	isOpen = true
	busy = false
	answers = nil
	lineLabel.Visible = false
	gui.DisplayOrder = 5
	filmed = false
	setPlate(contact, syndicate or "Contact", color or C.Pickup)
	speaker = npc
	SpeechBubble.say(speaker, `"{line}"`, { hold = true })
	resetButtons()
	for i, button in buttons do
		local option = options[i]
		button.Visible = option ~= nil
		button.Text = option or ""
	end
	setButtonsActive(true)
	panel.Visible = true
	panel.Position = UDim2.new(0.5, 0, 1, 40)
	TweenService:Create(panel, TweenInfo.new(0.3, Enum.EasingStyle.Quint), { Position = UDim2.new(0.5, 0, 1, -Theme.panelRise()) }):Play()
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = buttons[1]
	end
end

-- Opens it for somebody else: `onAnswer` gets the answer picked (0: they walked off).
function ContactController.talk(said: Said, onAnswer: (index: number) -> Said?)
	if isOpen then
		ContactController.close(true)
	end
	open(said.name, said.line, said.options, said.caption, said.color, said.npc)
	answers = onAnswer
	-- (over once they've gone, or you have)
	local npc, mine = said.npc, version
	task.spawn(function()
		while isOpen and version == mine and npc do
			task.wait(0.5)
			local character = Players.LocalPlayer.Character
			if isOpen and version == mine and (not npc.Parent or not character or (npc:GetPivot().Position - character:GetPivot().Position).Magnitude > 32) then
				ContactController.close(true)
			end
		end
	end)
end

function ContactController.isTalking(): boolean
	return isOpen
end

local function choose(index: number)
	local button = buttons[index]
	if not isOpen or busy or not button or not button.Visible then
		return
	end
	busy = true
	local myVersion = version
	setButtonsActive(false)
	local stroke = button:FindFirstChild("Ink") :: UIStroke?
	if stroke then
		stroke.Color = C.Accent
	end

	local custom = answers
	if custom then
		local said = custom(index)
		if myVersion ~= version then
			return
		elseif not said then
			ContactController.close(false)
			return
		end
		busy = false
		if not filmed then
			SpeechBubble.say(speaker, `"{said.line}"`, { hold = true })
		end
		resetButtons()
		for i, other in buttons do
			other.Visible = said.options[i] ~= nil
			other.Text = said.options[i] or ""
		end
		setButtonsActive(true)
		return
	end

	local ok, reply = pcall(function()
		return answerContact:InvokeServer(index)
	end)
	if myVersion ~= version then
		-- closed while we were waiting
		return
	end
	local result = if ok and typeof(reply) == "table" then reply else nil
	if not result then
		-- too fast, or the server ignored it: let them try again
		task.wait(0.4)
		if myVersion == version then
			busy = false
			resetButtons()
			setButtonsActive(true)
		end
		return
	end

	if result.line ~= "" then
		SpeechBubble.say(speaker, `"{result.line}"`, { hold = true })
	end
	if result.ok then
		SpeechBubble.tint(speaker, C.Cash)
		button.BackgroundColor3 = C.Cash:Lerp(C.PanelRaised, 0.6)
		task.delay(1.6, function()
			if myVersion == version then
				ContactController.close(false)
			end
		end)
	elseif result.done then
		ContactController.close(false)
	else
		-- wrong answer: no penalty, just say so and let them pick again
		SpeechBubble.tint(speaker, C.Danger)
		button.BackgroundColor3 = C.Danger:Lerp(C.PanelRaised, 0.7)
		task.wait(0.5)
		if myVersion == version then
			busy = false
			resetButtons()
			setButtonsActive(true)
		end
	end
end

local function build()
	gui = Theme.new("ScreenGui", {
		Name = "ContactDialogue",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})
	panel = Theme.panel({
		Name = "Dialogue",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 40),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	-- leave the phone button (bottom right) clear on wide screens; fill the width on phones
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
		ContactController.close(true)
	end)

	-- (their line is in the bubble over their head, or here in a filmed talk)
	lineLabel = Theme.label({
		Name = "Line",
		Visible = false,
		TextSize = 19,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = panel,
	})
	Theme.caption("Your answer", { Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 3, Parent = panel })

	for i = 1, 3 do
		local button = Theme.button({
			Name = `Answer{i}`,
			LayoutOrder = 3 + i,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.new(1, 0, 0, 44),
			Selectable = true,
			Parent = panel,
		})
		-- a long answer wraps onto more lines rather than being cut off
		button.AutomaticSize = Enum.AutomaticSize.Y
		Theme.new("UIPadding", {
			PaddingLeft = UDim.new(0, 14),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 12),
			Parent = button,
		})
		button.Activated:Connect(function()
			task.spawn(choose, i)
		end)
		buttons[i] = button
	end
end

-- The contact or collector this player is on their way to meet, if it's streamed in.
local function npcAhead(): Model?
	if activePickup ~= "" then
		local folder = workspace:FindFirstChild("Contacts")
		return folder and folder:FindFirstChild(`Contact ({activePickup})`) :: Model?
	elseif activeDropoff ~= "" then
		local folder = workspace:FindFirstChild("Collectors")
		return folder and folder:FindFirstChild(`Collector ({activeDropoff})`) :: Model?
	end
	return nil
end

-- They turn and wave once as the player comes within this many studs.
local GREET_DISTANCE = 32
local greeted: { [Model]: boolean } = {}

local function watchForGreeting()
	while true do
		task.wait(0.3)
		local npc = npcAhead()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if npc and root and not greeted[npc] then
			local distance = (npc:GetPivot().Position - root.Position).Magnitude
			if distance <= GREET_DISTANCE then
				greeted[npc] = true
				npc.Destroying:Once(function()
					greeted[npc] = nil
				end)
				ActionController.greet(npc, root.Position)
			end
		end
	end
end

function ContactController.init()
	build()
	task.spawn(watchForGreeting)

	Remotes.event("ContactDialogue").OnClientEvent:Connect(function(action: string, payload: any)
		if action == "open" and typeof(payload) == "table" and typeof(payload.options) == "table" then
			open(
				tostring(payload.contact or "Contact"),
				tostring(payload.line or ""),
				payload.options,
				if typeof(payload.syndicate) == "string" then payload.syndicate else nil,
				if typeof(payload.color) == "Color3" then payload.color else nil,
				if typeof(payload.npc) == "Instance" and payload.npc:IsA("Model") then payload.npc else npcAhead()
			)
		elseif action == "close" then
			ContactController.close(false)
			if typeof(payload) == "string" and payload ~= "" then
				HudController.notify("info", payload)
			end
		end
	end)

	-- only the contact for this player's own pickup offers to talk
	Remotes.event("ContractUpdated").OnClientEvent:Connect(function(status: Types.JobStatus, contract: Types.Contract?, details: Types.ContractDetails?)
		-- a partner can do the talking for their host when the server gives them the word to say
		if details and details.host and not details.passcode and (status == "accepted" or status == "pickedUp" or status == "rerouted") then
			return
		end
		activePickup = if status == "accepted" and contract then contract.pickupName else ""
		activeDropoff = if (status == "pickedUp" or status == "rerouted") and contract then contract.dropoffName else ""
		-- a pickup is closed by the answer reply, after the contact's last line; anything else
		-- (failed, busted) ends the conversation at once
		if status ~= "accepted" and status ~= "pickedUp" and status ~= "rerouted" then
			ContactController.close(false)
		end
		updatePrompts()
	end)
	-- a one-off line from an NPC (the server's "NpcSay"): over their head, or on the phone if
	-- they aren't streamed in
	Remotes.event("NpcSay").OnClientEvent:Connect(function(npc: any, text: any, who: any)
		if typeof(text) ~= "string" then
			return
		end
		if typeof(npc) == "Instance" and npc:IsA("Model") and npc:IsDescendantOf(workspace) then
			SpeechBubble.say(npc, `"{text}"`)
		else
			HudController.notify("info", if typeof(who) == "string" then who else "Contact", `"{text}"`, 8)
		end
	end)
	-- a vendor who ran off with the player's money (MarketService): they slip away after their
	-- line, and stay out of sight on this player's screen for `seconds`
	Remotes.event("VendorGone").OnClientEvent:Connect(function(npc: any, spot: any, seconds: any)
		if typeof(npc) ~= "Instance" or not npc:IsA("Model") or typeof(seconds) ~= "number" then
			return
		end
		local parts = {}
		for _, d in npc:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				table.insert(parts, d)
			end
		end
		task.wait(2.5)
		for step = 1, 10 do
			for _, part in parts do
				part.LocalTransparencyModifier = step / 10
			end
			task.wait(0.08)
		end
		-- (the Collect prompt is on their spot, not the model)
		local prompts = {}
		for _, prompt in if typeof(spot) == "Instance" then spot:GetChildren() else {} do
			if prompt:IsA("ProximityPrompt") and not CollectionService:HasTag(prompt, "RefundPrompt") then
				prompt.Enabled = false
				table.insert(prompts, prompt)
			end
		end
		task.delay(seconds, function()
			for _, part in parts do
				part.LocalTransparencyModifier = 0
			end
			for _, prompt in prompts do
				prompt.Enabled = true
			end
		end)
	end)
	-- the "Demand your money" prompts only for vendors who owe the player (MarketService sets
	-- RefundAt to their names, "|"-separated)
	local function updateRefundPrompts()
		local owedBy = string.split((Players.LocalPlayer:GetAttribute("RefundAt") :: string?) or "", "|")
		for _, prompt in CollectionService:GetTagged("RefundPrompt") do
			if prompt:IsA("ProximityPrompt") then
				prompt.Enabled = table.find(owedBy, prompt.ObjectText) ~= nil
			end
		end
	end
	Players.LocalPlayer:GetAttributeChangedSignal("RefundAt"):Connect(updateRefundPrompts)
	CollectionService:GetInstanceAddedSignal("RefundPrompt"):Connect(updateRefundPrompts)
	updateRefundPrompts()
	CollectionService:GetInstanceAddedSignal("ContactPrompt"):Connect(updatePrompt)
	CollectionService:GetInstanceAddedSignal("CollectorPrompt"):Connect(updateCollectorPrompt)
	updatePrompts()

	UserInputService.InputBegan:Connect(function(input, _gameProcessed)
		if not isOpen then
			return
		end
		-- (no number-key shortcuts: 1-3 equip backpack tools)
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
			ContactController.close(true)
		end
	end)
end

return ContactController
