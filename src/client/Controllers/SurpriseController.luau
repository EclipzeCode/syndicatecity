--!strict
-- A rival buyer's offer for the load (server: SurpriseService), as a card under the run tracker:
-- who's asking, the price, where to take it, what it costs with the syndicate, and the time left to
-- answer. Small and out of the way, since the player is usually driving; ignoring it is fine.
-- Answered with the buttons, or Y and N (D-pad right and left on a gamepad).
--
-- (The other surprises need no screen of their own: a moved dropoff arrives as a job update, and a
-- rival's car as a notice.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Types = require(ReplicatedStorage.Shared.Types)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local C = Theme.Colors
local F = Theme.Fonts

local SurpriseController = {}

local answerOffer = Remotes.func("AnswerOffer")

local card: Frame
local title: TextLabel
local body: TextLabel
local timer: Frame
local acceptButton: TextButton
local declineButton: TextButton
local context: InputContext
local current: Types.BuyerOffer? = nil
local busy = false

local function setOffer(offer: Types.BuyerOffer?)
	current = offer
	card.Visible = offer ~= nil
	-- (the keys are only taken while there's something to answer)
	context.Enabled = offer ~= nil
	if not offer then
		return
	end
	title.Text = `{offer.buyer} will buy the load`
	title.TextColor3 = offer.color:Lerp(Color3.new(1, 1, 1), 0.25)
	local owed = if offer.owed > 0 then ` You'd owe them the {Theme.money(offer.owed)} they paid.` else ""
	body.Text = `{Theme.money(offer.price)} in cash at {offer.place}. {offer.syndicate} won't forgive it.{owed}`
	Sounds.play("PhoneRing", SoundService, 1)
end

local function answer(accept: boolean)
	if busy or not current then
		return
	end
	busy = true
	local ok, done, err = pcall(function()
		return answerOffer:InvokeServer(accept)
	end)
	busy = false
	if not ok then
		HudController.notify("info", "No signal", "Try again.", 4)
	elseif not done and typeof(err) == "string" then
		HudController.notify("info", "No deal", err, 5)
	end
end

local function button(order: number, name: string, color: Color3, textColor: Color3, parent: Instance): TextButton
	return Theme.button({
		Name = name,
		Text = "",
		Font = F.Bold,
		TextSize = 14,
		LayoutOrder = order,
		Size = UDim2.new(0.5, -4, 1, 0),
		BackgroundColor3 = color,
		TextColor3 = textColor,
		Parent = parent,
	})
end

-- The buttons name the key that does the same, if there is one.
local function refreshKeys()
	local input = UserInputService.PreferredInput
	local yes, no = "", ""
	if input == Enum.PreferredInput.KeyboardAndMouse then
		yes, no = "  [Y]", "  [N]"
	elseif input == Enum.PreferredInput.Gamepad then
		yes, no = "  (D-pad →)", "  (D-pad ←)"
	end
	acceptButton.Text = `Sell it{yes}`
	declineButton.Text = `No deal{no}`
end

local function action(name: string, keys: { Enum.KeyCode }, accept: boolean)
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
			answer(accept)
		end
	end)
	inputAction.Parent = context
end

function SurpriseController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "BuyerOffer",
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
	acceptButton.Activated:Connect(function()
		answer(true)
	end)
	declineButton.Activated:Connect(function()
		answer(false)
	end)

	context = Instance.new("InputContext")
	context.Name = "BuyerOffer"
	context.Enabled = false
	action("Accept", { Enum.KeyCode.Y, Enum.KeyCode.DPadRight }, true)
	action("Decline", { Enum.KeyCode.N, Enum.KeyCode.DPadLeft }, false)
	context.Parent = gui
	refreshKeys()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshKeys)

	Remotes.event("BuyerOffer").OnClientEvent:Connect(setOffer)
	task.spawn(function()
		while true do
			task.wait(0.1)
			local offer = current
			if offer then
				local left = offer.expiresAt - workspace:GetServerTimeNow()
				timer.Size = UDim2.fromScale(math.clamp(left / Config.Runs.Surprises.OfferSeconds, 0, 1), 1)
			end
		end
	end)
end

return SurpriseController
