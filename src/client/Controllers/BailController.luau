--!strict
-- Bail, on screen (server: BailService): the window at Ironhold's gate opens a list of who's inside
-- and what it costs to get each of them out, and a card asks when one of your syndicate goes in
-- (their treasury's money, or your own). Walking away from the window closes the list.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local CFG = Config.Jail.Bail

local bail = Remotes.func("Bail")

local BailController = {}

type Row = { userId: number, name: string, seconds: number, price: number, yours: boolean }
type View = { inmates: { Row }, treasury: number? }

local panel: Frame
local list: ScrollingFrame
local empty: TextLabel
local desk: BasePart? = nil
local view: View? = nil
local busy = false
-- the cards up about someone going in
local asked: { [string]: boolean } = {}

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function pay(userId: number, from: "own" | "syndicate", most: number): boolean
	if busy then
		return false
	end
	busy = true
	local ok, done, err = pcall(function()
		return bail:InvokeServer("pay", userId, from, most)
	end)
	busy = false
	if not ok or not done then
		HudController.notify("danger", if ok and typeof(err) == "string" then err else "Didn't go through. Try again.")
		return false
	end
	return true
end

local render: () -> ()

local function refresh()
	local ok, now = pcall(function()
		return bail:InvokeServer("view")
	end)
	if ok and typeof(now) == "table" and panel.Visible then
		view = now
		render()
	end
end

local function payButton(parent: Instance, order: number, text: string, bright: boolean, onClick: () -> ())
	local button = Theme.button({
		Text = text,
		Font = F.Bold,
		TextSize = 13,
		LayoutOrder = order,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 32),
		BackgroundColor3 = if bright then C.Accent else C.Panel,
		TextColor3 = if bright then C.OnAccent else C.Text,
		Parent = parent,
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = button })
	button.Activated:Connect(onClick)
end

render = function()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local rows = if view then view.inmates else {}
	empty.Visible = #rows == 0
	list.Visible = #rows > 0
	for i, row in rows do
		local frame = Theme.new("Frame", {
			Name = "Inmate",
			BackgroundColor3 = C.PanelRaised,
			BorderSizePixel = 0,
			LayoutOrder = i,
			Size = UDim2.new(1, -4, 0, 54),
			Parent = list,
		}, { Theme.corner(10) })
		Theme.label({ Text = row.name, Font = F.Bold, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, if row.yours then -250 else -130, 0, 20), Position = UDim2.fromOffset(12, 8), Parent = frame })
		Theme.label({
			Text = `{clock(row.seconds)} left{if row.yours then " · your syndicate" else ""}`,
			TextSize = 12,
			TextColor3 = C.TextDim,
			Size = UDim2.new(1, if row.yours then -250 else -130, 0, 16),
			Position = UDim2.fromOffset(12, 29),
			Parent = frame,
		})
		local buttons = Theme.new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(240, 32),
			Parent = frame,
		})
		Theme.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
			Parent = buttons,
		})
		local function from(source: "own" | "syndicate")
			if pay(row.userId, source, row.price) then
				refresh()
			end
		end
		if row.yours and view and view.treasury and view.treasury >= row.price then
			payButton(buttons, 1, "Syndicate", false, function()
				from("syndicate")
			end)
		end
		payButton(buttons, 2, `Pay {Theme.money(row.price)}`, true, function()
			from("own")
		end)
	end
end

local function close()
	panel.Visible = false
	desk = nil
	view = nil
end

local function drop(id: string)
	asked[id] = nil
	AskCard.hide(id)
end

local function open(at: BasePart)
	-- (the list has them too)
	for id in table.clone(asked) do
		drop(id)
	end
	desk = at
	view = nil
	panel.Visible = true
	empty.Text = "One moment…"
	render()
	refresh()
	empty.Text = "Nobody's inside right now."
end

-- One of your own went in, or got out.
local function onAsk(ask: any)
	local id = `bail{ask.userId}`
	if ask.out then
		drop(id)
		return
	end
	local rich = ask.treasury >= ask.price
	local price = Theme.money(ask.price)
	asked[id] = true
	AskCard.show(id, {
		title = `{string.upper(ask.name)} GOT LOCKED UP`,
		color = C.Police,
		body = `Bail is {price}.{if rich then ` {ask.syndicate} has {Theme.money(ask.treasury)}.` else ` {ask.syndicate} can't cover it.`}`,
		accept = if rich then "Syndicate pays" else "I'll pay it",
		alt = if rich then "I'll pay it myself" else nil,
		decline = "Leave them",
		expiresAt = ask.expiresAt,
		seconds = ask.seconds,
		onAnswer = function(accept, alt)
			if busy then
				return
			end
			if not accept then
				drop(id)
			elseif pay(ask.userId, if rich and not alt then "syndicate" else "own", ask.price) then
				drop(id)
			end
		end,
	})
end

function BailController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "Bail",
		ResetOnSpawn = false,
		DisplayOrder = 4,
		Parent = player:WaitForChild("PlayerGui"),
	})
	panel = Theme.panel({
		Name = "Desk",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(430, 270),
		Parent = gui,
	})
	Theme.padding(14).Parent = panel
	Theme.label({ Text = "POST BAIL", Font = F.Display, TextSize = 22, Size = UDim2.new(1, -40, 0, 24), Parent = panel })
	Theme.label({ Text = "They walk free. It comes from your bank.", TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -40, 0, 16), Position = UDim2.fromOffset(0, 26), Parent = panel })
	local shut = Theme.closeButton({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Parent = panel })
	shut.Activated:Connect(close)
	list = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Size = UDim2.new(1, 0, 1, -54),
		Position = UDim2.fromOffset(0, 54),
		Parent = panel,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = list })
	empty = Theme.label({
		TextSize = 15,
		TextColor3 = C.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 1, -54),
		Position = UDim2.fromOffset(0, 54),
		Parent = panel,
	})

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local part = prompt.Parent
		if part and part:IsA("BasePart") and CollectionService:HasTag(part, Config.Tags.BailDesk) then
			open(part)
		end
	end)
	Remotes.event("BailAsk").OnClientEvent:Connect(onAsk)

	-- the time left (and so the price) goes down while it's open
	task.spawn(function()
		local since = 0
		while true do
			since += task.wait(0.5)
			local at = desk
			if panel.Visible and at then
				local character = player.Character
				if not character or (character:GetPivot().Position - at.Position).Magnitude > CFG.Reach then
					close()
				elseif since >= 5 and not busy then
					since = 0
					refresh()
				end
			end
		end
	end)
end

return BailController
