--!strict
-- What's on screen during a cutscene: black bars, the words, a chapter's title card, fades, holding to
-- skip, and answers to pick from. Its title card is used over the game too.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Parent.UI.Theme)

local C = Theme.Colors
local F = Theme.Fonts

local Screen = {}

local BAR = 0.105
local gui: ScreenGui
local top: Frame
local bottom: Frame
local cover: Frame
local words: TextLabel
local speaker: TextLabel
local card: Frame
local cardNumber: TextLabel
local cardName: TextLabel
local cardLine: TextLabel
local cardRule: Frame
local skip: TextButton
local skipFill: Frame
local answers: Frame
local cardToken = 0

function Screen.gui(): ScreenGui
	return gui
end

-- The picture's edges. `on` slides them in.
function Screen.bars(on: boolean, quick: boolean?)
	local over = TweenInfo.new(if quick then 0 else 0.5, Enum.EasingStyle.Quint)
	TweenService:Create(top, over, { Position = UDim2.fromScale(0, if on then 0 else -BAR) }):Play()
	TweenService:Create(bottom, over, { Position = UDim2.fromScale(0, if on then 1 - BAR else 1) }):Play()
end

-- To black, or white, and back ("clear").
function Screen.fade(to: string, seconds: number)
	if to ~= "clear" then
		cover.BackgroundColor3 = if to == "white" then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
	end
	TweenService:Create(cover, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { BackgroundTransparency = if to == "clear" then 1 else 0 }):Play()
end

function Screen.say(name: string?, text: string?, color: Color3?)
	speaker.Visible = name ~= nil and name ~= "" and text ~= nil
	speaker.Text = name or ""
	speaker.TextColor3 = color or C.Accent
	words.Visible = text ~= nil
	-- (a thought, or a place: nobody said it)
	words.Text = if text and (name == nil or name == "") then `<i>{text}</i>` else text or ""
	local big = Players.LocalPlayer:GetAttribute("BigSubtitles") == true
	words.TextSize = if big then 32 else 23
	speaker.TextSize = if big then 24 else 17
end

-- Where the words go: this far over the lower bar.
function Screen.lift(pixels: number)
	words.Position = UDim2.new(0.5, 0, 1 - BAR, -14 - pixels)
end

-- A chapter's card, over whatever's going on. Yields nothing; goes by itself.
function Screen.title(number: string, name: string, line: string, color: Color3)
	cardToken += 1
	local mine = cardToken
	cardNumber.Text, cardName.Text, cardLine.Text = string.upper(number), name, line
	cardNumber.TextColor3 = color
	cardRule.BackgroundColor3 = color
	cardRule.Size = UDim2.fromOffset(0, 3)
	card.Visible = true
	local parts = { cardNumber, cardName, cardLine }
	for i, label in parts do
		label.TextTransparency, label.TextStrokeTransparency = 1, 1
		TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0, false, 0.15 * i), { TextTransparency = 0, TextStrokeTransparency = 0.6 }):Play()
	end
	cardRule.BackgroundTransparency = 0
	TweenService:Create(cardRule, TweenInfo.new(0.9, Enum.EasingStyle.Quint), { Size = UDim2.fromOffset(280, 3) }):Play()
	task.delay(4.2, function()
		if cardToken ~= mine then
			return
		end
		for _, label in parts do
			TweenService:Create(label, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		TweenService:Create(cardRule, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
		task.wait(0.9)
		if cardToken == mine then
			card.Visible = false
		end
	end)
end

function Screen.skipping(share: number, shown: boolean)
	skip.Visible = shown
	local input = UserInputService.PreferredInput
	skip.Text = if input == Enum.PreferredInput.Gamepad then "Hold A to skip" elseif input == Enum.PreferredInput.Touch then "Hold here to skip" else "Hold Space to skip"
	skipFill.Size = UDim2.new(math.clamp(share, 0, 1), 0, 0, 3)
end
function Screen.skipButton(): TextButton
	return skip
end

-- Buttons to pick from. Yields until one's picked.
function Screen.ask(options: { string }): number
	Screen.unask()
	local stack = Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = answers })
	local picked: number? = nil
	for i, option in options do
		local button = Theme.button({ Name = `Answer{i}`, Text = option, TextSize = 18, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, LayoutOrder = i, Selectable = true, Size = UDim2.new(1, 0, 0, 48), AutomaticSize = Enum.AutomaticSize.Y, Parent = answers })
		Theme.padding(14, 8).Parent = button
		button.Activated:Connect(function()
			picked = picked or i
		end)
		if i == 1 and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = button
		end
	end
	answers.Visible = true
	-- the question stays up, over the top answer however many there are (they start down on the lower bar)
	while not picked and answers.Visible do
		Screen.lift(math.max(0, stack.AbsoluteContentSize.Y + 18 - BAR * gui.AbsoluteSize.Y))
		task.wait()
	end
	Screen.lift(0)
	Screen.unask()
	return picked or 0
end
function Screen.unask()
	answers.Visible = false
	for _, old in answers:GetChildren() do
		-- (not the limit on how wide it gets)
		if not old:IsA("UISizeConstraint") then
			old:Destroy()
		end
	end
end

function Screen.clear()
	Screen.say(nil, nil)
	Screen.skipping(0, false)
	Screen.unask()
	Screen.lift(0)
	cover.BackgroundTransparency = 1
end

function Screen.init()
	gui = Theme.new("ScreenGui", {
		Name = "Cinema",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 30,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local function bar(name: string, y: number): Frame
		return Theme.new("Frame", { Name = name, BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Position = UDim2.fromScale(0, y), Size = UDim2.new(1, 0, BAR, 1), ZIndex = 3, Parent = gui })
	end
	top, bottom = bar("Top", -BAR - 0.01), bar("Bottom", 1.01)
	cover = Theme.new("Frame", { Name = "Cover", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = gui })
	words = Theme.label({
		Name = "Words", RichText = true, Visible = false, TextSize = 23, TextWrapped = true, TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Bottom, TextStrokeTransparency = 0.25,
		TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1 - BAR, -14),
		Size = UDim2.new(0.86, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 5, Parent = gui,
	}, {}) :: any
	Theme.new("UISizeConstraint", { MaxSize = Vector2.new(820, math.huge), Parent = words })
	speaker = Theme.label({
		Name = "Speaker", Visible = false, Font = F.Bold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.25,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -2), Size = UDim2.new(1, 0, 0, 24), ZIndex = 5, Parent = words,
	})
	card = Theme.new("Frame", { Name = "Title", Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.07, 0, 0.78, 0), Size = UDim2.new(0.8, 0, 0, 120), ZIndex = 6, Parent = gui })
	cardNumber = Theme.label({ Font = F.Bold, TextSize = 17, Size = UDim2.new(1, 0, 0, 22), ZIndex = 6, Parent = card })
	cardName = Theme.label({ Font = F.Display, TextSize = 46, TextColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 0, 52), Position = UDim2.fromOffset(0, 22), ZIndex = 6, Parent = card })
	cardRule = Theme.new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(0, 78), Size = UDim2.fromOffset(280, 3), ZIndex = 6, Parent = card })
	cardLine = Theme.label({ TextSize = 20, TextColor3 = Color3.fromRGB(236, 232, 224), Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 86), ZIndex = 6, Parent = card })
	skip = Theme.new("TextButton", {
		Name = "Skip", Visible = false, AutoButtonColor = false, Text = "", Font = F.Bold, TextSize = 14, TextColor3 = Color3.fromRGB(214, 210, 206),
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.98, 1 - BAR / 2), Size = UDim2.fromOffset(150, 44), ZIndex = 7, Parent = gui,
	})
	skipFill = Theme.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -8), Size = UDim2.new(0, 0, 0, 3), ZIndex = 7, Parent = skip })
	answers = Theme.new("Frame", { Name = "Answers", Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(0.7, 0, 0, 260), ZIndex = 8, Parent = gui })
	Theme.new("UISizeConstraint", { MaxSize = Vector2.new(520, 260), Parent = answers })
end

return Screen
