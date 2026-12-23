--!strict
-- The jail, on screen: a chip at the top with the time left to serve (the JailSeconds
-- attribute), or, after an escape, how long until the search is called off (Escaped). When a
-- syndicate calls with a breakout offer (the "JailUpdate" event), an incoming-call card shows it:
-- pay the fee from the bank, owe them instead, or hang up. The server decides everything
-- (JailService).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local jail = Remotes.func("Jail")

local JailController = {}

type Offer = { syndicate: string, name: string, fee: number, debt: number }
type View = { offer: Offer? }

local chip: Frame
local chipLabel: TextLabel
local card: Frame
local caller: TextLabel
local pitch: TextLabel
local busy = false

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function refreshChip()
	local jailed = player:GetAttribute("JailSeconds")
	local escaped = player:GetAttribute("Escaped")
	if typeof(jailed) == "number" then
		chipLabel.Text = `IRONHOLD · {clock(jailed)} left`
		chip.BackgroundColor3 = C.Panel
		chip.Visible = true
	elseif typeof(escaped) == "number" then
		chipLabel.Text = `ON THE RUN · lie low {clock(escaped)}`
		chip.BackgroundColor3 = Color3.fromRGB(120, 30, 34)
		chip.Visible = true
	else
		chip.Visible = false
	end
end

local function render(view: View?)
	local offer = view and view.offer
	card.Visible = offer ~= nil
	if offer then
		caller.Text = `{string.upper(offer.name)} CALLING`
		pitch.Text = `"We can get you out tonight. {Theme.money(offer.fee)} from your bank, or you owe us {Theme.money(offer.debt)}."`
	end
end

local function answer(how: string)
	if busy then
		return
	end
	busy = true
	local ok, done, err = pcall(function()
		return jail:InvokeServer("breakout", how)
	end)
	busy = false
	if ok and not done and err then
		HudController.notify("danger", err)
	end
end

local function cardButton(order: number, text: string, how: string, color: Color3)
	local button = Theme.button({
		Text = text,
		Font = F.Bold,
		TextSize = 14,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = color,
		TextColor3 = C.Text,
		Parent = card,
	})
	button.Activated:Connect(function()
		answer(how)
	end)
end

function JailController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "Jail",
		ResetOnSpawn = false,
		DisplayOrder = 4,
		Parent = player:WaitForChild("PlayerGui"),
	})
	chip = Theme.panel({
		Name = "Chip",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(0, 32),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = gui,
	})
	Theme.padding(14, 0).Parent = chip
	chipLabel = Theme.label({
		Font = F.Bold,
		TextSize = 15,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = chip,
	})

	card = Theme.panel({
		Name = "Call",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 56),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Theme.padding(14).Parent = card
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = card })
	caller = Theme.label({ Font = F.Bold, TextSize = 13, TextColor3 = P.Accent, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1, Parent = card })
	pitch = Theme.label({ TextSize = 14, TextWrapped = true, Size = UDim2.new(1, 0, 0, 18), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = card })
	cardButton(3, "Pay the fee", "fee", Color3.fromRGB(46, 120, 76))
	cardButton(4, "Owe them", "debt", C.PanelRaised)
	cardButton(5, "Hang up", "decline", Color3.fromRGB(120, 36, 40))

	-- over the soft spot in the yard: whether the tower's looking that way (JailbreakService)
	local function markSpot(instance: Instance)
		local part = instance :: BasePart
		local sign = Theme.new("BillboardGui", { Name = "Watch", Size = UDim2.fromOffset(170, 30), StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0), MaxDistance = 70, Parent = part })
		local plate = Theme.panel({ Size = UDim2.fromScale(1, 1), Parent = sign })
		local label = Theme.label({ Font = F.Bold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = plate })
		local function refresh()
			local watched = part:GetAttribute("Watched")
			sign.Enabled = player:GetAttribute("Jailed") == true
			label.Text = if watched == nil then "The way out" elseif watched then "The tower's looking" else "Nobody's looking"
			label.TextColor3 = if watched then C.Danger else C.Cash
		end
		part:GetAttributeChangedSignal("Watched"):Connect(refresh)
		player:GetAttributeChangedSignal("Jailed"):Connect(refresh)
		refresh()
	end
	CollectionService:GetInstanceAddedSignal("DigSpot"):Connect(markSpot)
	for _, part in CollectionService:GetTagged("DigSpot") do
		markSpot(part)
	end

	player:GetAttributeChangedSignal("JailSeconds"):Connect(refreshChip)
	player:GetAttributeChangedSignal("Escaped"):Connect(refreshChip)
	refreshChip()
	Remotes.event("JailUpdate").OnClientEvent:Connect(function(view: View?)
		render(view)
	end)
	task.spawn(function()
		local ok, view = pcall(function()
			return jail:InvokeServer("view")
		end)
		if ok then
			render(view :: View?)
		end
	end)
end

return JailController
