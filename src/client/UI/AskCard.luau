--!strict
-- A small yes-or-no card under the run tracker, with the time left to answer: a rival buyer's offer
-- (SurpriseController), an invite along on a job (PartnerController), or bail for one of your own
-- (BailController, with a second way to say yes: `alt`, on U or D-pad down). Out of the way, since the
-- player is usually driving, and ignoring it is fine. Answered with the buttons, or Y and N (D-pad
-- right and left on a gamepad).
--
-- Only one is up at a time, so a key never answers two: the others wait, for as long as they last.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

export type Ask = {
	title: string,
	color: Color3,
	body: string,
	accept: string,
	decline: string,
	-- another way to say yes, on a button of its own
	alt: string?,
	-- workspace:GetServerTimeNow() when it goes away, and how long it had altogether
	expiresAt: number,
	seconds: number,
	onAnswer: (accept: boolean, alt: boolean?) -> (),
}

local AskCard = {}

local card: Frame
local title: TextLabel
local body: TextLabel
local timer: Frame
local acceptButton: TextButton
local declineButton: TextButton
local altButton: TextButton
local context: InputContext
-- by who's asking; the one on screen, and the rest in the order they came
local asks: { [string]: Ask } = {}
local order: { string } = {}
local shown: Ask? = nil

-- The buttons name the key that does the same, if there is one.
local function refreshButtons()
	local ask = shown
	if not ask then
		return
	end
	local input = UserInputService.PreferredInput
	local yes, no, other = "", "", ""
	if input == Enum.PreferredInput.KeyboardAndMouse then
		yes, no, other = "  [Y]", "  [N]", "  [U]"
	elseif input == Enum.PreferredInput.Gamepad then
		yes, no, other = "  (D-pad →)", "  (D-pad ←)", "  (D-pad ↓)"
	end
	acceptButton.Text = ask.accept .. yes
	declineButton.Text = ask.decline .. no
	altButton.Text = (ask.alt or "") .. other
	altButton.Visible = ask.alt ~= nil
end

local function refresh()
	local ask = if order[1] then asks[order[1]] else nil
	card.Visible = ask ~= nil
	-- (the keys are only taken while there's something to answer)
	context.Enabled = ask ~= nil
	if ask and ask ~= shown then
		title.Text = ask.title
		title.TextColor3 = ask.color
		body.Text = ask.body
		Sounds.play("PhoneRing", SoundService, 1)
	end
	shown = ask
	refreshButtons()
end

local function answer(accept: boolean, alt: boolean?)
	local ask = shown
	if ask and not (alt and not ask.alt) then
		ask.onAnswer(accept, alt)
	end
end

-- Asks `ask`, in place of anything else from `id`.
function AskCard.show(id: string, ask: Ask)
	if not asks[id] then
		table.insert(order, id)
	end
	asks[id] = ask
	refresh()
end

function AskCard.hide(id: string)
	if asks[id] then
		asks[id] = nil
		table.remove(order, table.find(order, id) :: number)
		refresh()
	end
end

local function button(layoutOrder: number, name: string, color: Color3, textColor: Color3, parent: Instance): TextButton
	return Theme.button({
		Name = name,
		Text = "",
		Font = F.Bold,
		TextSize = 14,
		LayoutOrder = layoutOrder,
		Size = UDim2.new(0.5, -4, 1, 0),
		BackgroundColor3 = color,
		TextColor3 = textColor,
		Parent = parent,
	})
end

local function action(name: string, keys: { Enum.KeyCode }, accept: boolean, alt: boolean?)
	local inputAction = Instance.new("InputAction")
	inputAction.Name = name
	inputAction.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = inputAction
	end
	inputAction.Pressed:Connect(function()
		-- not while typing in the chat or a search box
		if not UserInputService:GetFocusedTextBox() then
			answer(accept, alt)
		end
	end)
	inputAction.Parent = context
end

function AskCard.init()
	local gui = Theme.new("ScreenGui", {
		Name = "AskCard",
		ResetOnSpawn = false,
		DisplayOrder = 3,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	card = Theme.panel({
		Name = "Card",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0),
		-- under the run tracker (RunTrackerController)
		Position = UDim2.new(0.5, 0, 0, 100),
		Size = UDim2.fromOffset(320, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Theme.padding(12, 10).Parent = card
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = card })
	title = Theme.label({ Name = "Title", Font = F.Bold, TextSize = 16, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = card })
	body = Theme.label({
		Name = "Body",
		TextSize = 14,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Size = UDim2.new(1, 0, 0, 18),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = card,
	})
	local track = Theme.new("Frame", {
		Name = "Track",
		BackgroundColor3 = C.PanelRaised,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 3),
		LayoutOrder = 3,
		Parent = card,
	})
	timer = Theme.new("Frame", { Name = "Left", BackgroundColor3 = C.Accent, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = track })
	local row = Theme.new("Frame", { Name = "Buttons", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 4, Parent = card })
	Theme.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
		Parent = row,
	})
	acceptButton = button(1, "Accept", C.Accent, C.OnAccent, row)
	declineButton = button(2, "Decline", C.PanelRaised, C.Text, row)
	-- (under them, the width of both)
	altButton = button(1, "Alt", C.PanelRaised, C.Text, card)
	altButton.Size = UDim2.new(1, 0, 0, 34)
	altButton.LayoutOrder = 5
	altButton.Visible = false
	altButton.Activated:Connect(function()
		answer(true, true)
	end)
	acceptButton.Activated:Connect(function()
		answer(true)
	end)
	declineButton.Activated:Connect(function()
		answer(false)
	end)

	context = Instance.new("InputContext")
	context.Name = "AskCard"
	context.Enabled = false
	action("Accept", { Enum.KeyCode.Y, Enum.KeyCode.DPadRight }, true)
	action("Alt", { Enum.KeyCode.U, Enum.KeyCode.DPadDown }, true, true)
	action("Decline", { Enum.KeyCode.N, Enum.KeyCode.DPadLeft }, false)
	context.Parent = gui
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshButtons)

	task.spawn(function()
		while true do
			task.wait(0.1)
			local now = workspace:GetServerTimeNow()
			for _, id in table.clone(order) do
				-- (a moment's grace: the server has the last word on what's still on the table)
				if now > asks[id].expiresAt + 1 then
					AskCard.hide(id)
				end
			end
			local ask = shown
			if ask then
				timer.Size = UDim2.fromScale(math.clamp((ask.expiresAt - now) / ask.seconds, 0, 1), 1)
			end
		end
	end)
end

return AskCard
