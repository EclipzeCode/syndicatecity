--!strict
-- The phone's Bank app: your money (a card at the top with the dirty cash you carry and the clean
-- balance at Island Savings Bank, rolling to each new amount as it changes; the HUD doesn't show
-- money any more), how much attention the account is drawing (Shared/BankRules), deposit
-- buttons that work at the teller downtown, and the clean money's one use for now: the cars and
-- paint at Pinehaven Motors, out west, bought in person (DealerController). The server decides
-- everything (BankService); this shows what it says, and warns before a deposit that would be
-- flagged.
-- v0.6 withdrawals at the same teller: clean money back out as cash on you.
-- Wire transfers to other players have a card of their own (WireCard), and work anywhere.
-- The hot streak's pot has a card here while there is one, collected at the same teller or at the
-- player's crash pad (StreakController).
-- PhoneController builds it into a page, calls shown() when the app opens and update() while it's
-- showing.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BankRules = require(ReplicatedStorage.Shared.BankRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.Parent.Controllers.HudController)
local StreakController = require(script.Parent.Parent.Controllers.StreakController)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)
local WireCard = require(script.Parent.WireCard)

local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone
local BANK = Config.Bank

local getBank = Remotes.func("GetBank")
local deposit = Remotes.func("Deposit")
local withdraw = Remotes.func("Withdraw")

local BankApp = {}

local REFRESH_SECONDS = 2

type BankView = {
	dirty: number,
	clean: number,
	suspicion: number,
	windowTotal: number,
	windowCount: number,
	clearsIn: number,
	nearBank: boolean,
	flaggedOnRecord: number,
	-- what the bank puts up with, by rank
	limits: BankRules.Limits,
}

local player = Players.LocalPlayer

local page: Frame
local list: ScrollingFrame
local cleanLabel: TextLabel
local dirtyLabel: TextLabel
local statusLabel: TextLabel
local meterFill: Frame
local meterText: TextLabel
local depositHint: TextLabel
local depositButtons: { { button: TextButton, amount: number? } } = {}
local withdrawButtons: { { button: TextButton, amount: number? } } = {}
local withdrawHint: TextLabel
local directions: TextButton
local bank: BankView? = nil
local busy = false
local sinceRefresh = 0
local statusToken = 0

local function setStatus(text: string, color: Color3?)
	statusToken += 1
	local token = statusToken
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.TextDim
	if color then
		task.delay(3.5, function()
			if statusToken == token then
				statusLabel.Text = "Clean money is safe from the police"
				statusLabel.TextColor3 = C.TextDim
			end
		end)
	end
end

local function tellerPosition(): Vector3?
	for _, p in CollectionService:GetTagged(Config.Tags.Bank) do
		if p:IsA("BasePart") then
			return p.Position
		end
	end
	return nil
end

local function section(title: string, order: number): Frame
	local frame = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order, Parent = list })
	Theme.label({ Text = title, Font = F.Bold, TextSize = 18, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 4), Parent = frame })
	return frame
end

local function card(order: number, height: number): Frame
	return Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height),
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })
end

-- "$7.5K": what fits on a button.
local function short(amount: number): string
	return if amount >= 1000 then `${string.format("%g", amount / 1000)}K` else Theme.money(amount)
end

local function amountFor(entry: { button: TextButton, amount: number? }): number
	local view = bank
	if not view then
		return 0
	end
	return math.min(entry.amount or view.dirty, view.dirty)
end

-- How much a withdraw button takes out: its amount, or all of it, never more than the balance.
local function withdrawalFor(entry: { button: TextButton, amount: number? }): number
	local view = bank
	if not view then
		return 0
	end
	return math.min(entry.amount or view.clean, view.clean)
end

local refresh: () -> ()

-- Buttons and labels from the last views.
local function paint()
	local view = bank
	if not view then
		return
	end
	local s = math.clamp(view.suspicion, 0, 1)
	meterFill.Size = UDim2.fromScale(s, 1)
	meterFill.BackgroundColor3 = C.Cash:Lerp(C.HeatHigh, s)
	local clears = if view.clearsIn > 0 then ` · clears in {math.ceil(view.clearsIn / 60)}m` else ""
	meterText.Text = `{Theme.money(view.windowTotal)}/{Theme.money(view.limits.Threshold)} · {view.windowCount}/{view.limits.MaxDeposits} deposits{clears}`

	directions.Visible = not view.nearBank
	for i, entry in depositButtons do
		-- (the last is "All")
		entry.amount = view.limits.Amounts[i]
		local amount = amountFor(entry)
		local ok = view.nearBank and not busy and amount >= BANK.MinDeposit
		local risky = ok and BankRules.assessWindow(view.windowTotal, view.windowCount, amount, view.limits).flagged
		entry.button.Visible = view.nearBank
		entry.button.Text = if entry.amount then short(entry.amount) else "All"
		entry.button.BackgroundColor3 = if not ok then P.Hairline elseif risky then C.Danger else P.Accent
		entry.button.TextColor3 = if ok then P.OnAccent else C.TextDim
		entry.button.AutoButtonColor = ok
		entry.button.Active = ok
	end
	depositHint.Text = if view.nearBank
		then "Red means the bank will flag it: heat now, and a police record. A higher rank can bank more."
		else "Deposits are made in person at Island Savings Bank, downtown, across from the police."
	for _, entry in withdrawButtons do
		local amount = withdrawalFor(entry)
		local ok = view.nearBank and not busy and amount >= BANK.MinWithdrawal
		entry.button.Visible = view.nearBank
		entry.button.Text = if entry.amount then short(entry.amount) else "All"
		entry.button.BackgroundColor3 = if ok then P.Accent else P.Hairline
		entry.button.TextColor3 = if ok then P.OnAccent else C.TextDim
		entry.button.AutoButtonColor = ok
		entry.button.Active = ok
	end
	withdrawHint.Position = UDim2.fromOffset(0, if view.nearBank then 36 else 0)
	withdrawHint.Text = if view.nearBank
		then "Comes out as cash on you: the black market takes it, and so can a bust. Never flagged."
		else "Withdrawals are made at the same teller. The cash is yours to carry, and to lose."
end

local function onDeposit(entry: { button: TextButton, amount: number? })
	local view = bank
	if busy or not view or not view.nearBank then
		return
	end
	local amount = amountFor(entry)
	if amount < BANK.MinDeposit then
		return
	end
	busy = true
	paint()
	setStatus("Depositing…")
	local ok, result, info = pcall(function()
		return deposit:InvokeServer(amount)
	end)
	busy = false
	if ok and result and typeof(info) == "table" then
		if info.flagged then
			HudController.notify("police", "Deposit flagged", `{Theme.money(info.amount)} is clean now, but {string.lower(info.reason or "the bank noticed")}.`, 7, true)
		else
			HudController.notify("cash", `+{Theme.money(info.amount)} clean`, "Deposited at Island Savings Bank", 5, true)
		end
		setStatus("Done", C.Cash)
	else
		setStatus(if ok then (if typeof(info) == "string" then info else "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
end

local function onWithdraw(entry: { button: TextButton, amount: number? })
	local view = bank
	if busy or not view or not view.nearBank then
		return
	end
	local amount = withdrawalFor(entry)
	if amount < BANK.MinWithdrawal then
		return
	end
	busy = true
	paint()
	setStatus("Withdrawing…")
	local ok, result, err = pcall(function()
		return withdraw:InvokeServer(amount)
	end)
	busy = false
	if ok and result then
		HudController.notify("cash", `+{Theme.money(amount)} cash`, "Withdrawn at Island Savings Bank. Don't get caught with it.", 5, true)
		setStatus("Done", C.Cash)
	else
		setStatus(if ok then (if typeof(err) == "string" then err else "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
end

local refreshing = false

refresh = function()
	if refreshing then
		return
	end
	refreshing = true
	sinceRefresh = 0
	local ok, b = pcall(function()
		return getBank:InvokeServer()
	end)
	refreshing = false
	if not ok or typeof(b) ~= "table" then
		setStatus("No signal. Try again.", C.Danger)
		return
	end
	bank = b :: any
	paint()
	WireCard.update((b :: any).wires)
end

function BankApp.build(into: Frame)
	page = into
	local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
	Theme.label({ Text = "Bank", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, -100, 0, 28), Parent = header })
	statusLabel = Theme.label({ Text = "Clean money is safe from the police", TextSize = 13, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })

	list = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -20, 1, -62),
		Position = UDim2.fromOffset(14, 62),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.TextDim,
		Parent = page,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = list })
	Theme.new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = list })

	-- the money card: dark green, like a bank card, with both balances. They follow the
	-- DirtyCash and CleanCash attributes, so they're right the moment money moves.
	local wallet = Theme.new("Frame", {
		LayoutOrder = 1,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 120),
		Parent = list,
	}, {
		Theme.corner(16),
		Theme.padding(14, 12),
		Theme.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(34, 120, 82), Color3.fromRGB(12, 52, 40)), Rotation = 35 }),
	})
	Theme.label({ Text = "ISLAND SAVINGS", Font = F.Heavy, TextSize = 10, TextColor3 = Color3.fromRGB(190, 236, 210), Size = UDim2.new(1, 0, 0, 12), Parent = wallet })
	Theme.label({ Text = "Bank balance · clean", TextSize = 11, TextColor3 = Color3.fromRGB(190, 236, 210), Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 22), Parent = wallet })
	cleanLabel = Theme.label({ Font = F.Heavy, TextSize = 26, TextColor3 = Color3.new(1, 1, 1), TextScaled = true, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 36), Parent = wallet })
	Theme.new("UITextSizeConstraint", { MaxTextSize = 26, Parent = cleanLabel })
	Theme.label({ Text = "Cash on you · dirty", TextSize = 11, TextColor3 = Color3.fromRGB(190, 236, 210), Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 70), Parent = wallet })
	dirtyLabel = Theme.label({ Font = F.Bold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 84), Parent = wallet })
	local function showMoney()
		Theme.rollMoney(cleanLabel, (player:GetAttribute("CleanCash") :: number?) or 0)
		Theme.rollMoney(dirtyLabel, (player:GetAttribute("DirtyCash") :: number?) or 0)
	end
	player:GetAttributeChangedSignal("CleanCash"):Connect(showMoney)
	player:GetAttributeChangedSignal("DirtyCash"):Connect(showMoney)
	showMoney()

	-- the hot streak, while there's anything in its pot
	local streakCard = card(1, 94)
	Theme.caption("Hot streak", { TextSize = 10, Size = UDim2.new(0.5, 0, 0, 12), Parent = streakCard })
	local streakText = Theme.label({ TextSize = 12, TextColor3 = C.TextDim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 14), Parent = streakCard })
	local collect = Theme.button({ TextSize = 13, BackgroundColor3 = P.Accent, TextColor3 = P.OnAccent, Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 46), Parent = streakCard })
	collect.Activated:Connect(function()
		StreakController.collect()
	end)
	local function showStreak()
		local pot = (player:GetAttribute("StreakPot") :: number?) or 0
		local count = (player:GetAttribute("Streak") :: number?) or 0
		streakCard.Visible = pot > 0
		streakText.Text = `{count} in a row. The next job adds {math.round(RunRules.streakShare(count + 1) * 100)}%.\nCollect here or at your crash pad.`
		collect.Text = `Collect {Theme.money(pot)}`
	end
	player:GetAttributeChangedSignal("Streak"):Connect(showStreak)
	player:GetAttributeChangedSignal("StreakPot"):Connect(showStreak)
	showStreak()

	-- how much attention the account is drawing
	local activity = card(2, 56)
	Theme.caption("Account activity", { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Parent = activity })
	local _, fill = Theme.bar({ Size = UDim2.new(1, 0, 0, 6), Position = UDim2.fromOffset(0, 16), Parent = activity }, C.Cash)
	meterFill = fill
	meterText = Theme.label({ TextSize = 11, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 26), Parent = activity })

	-- deposits, at the teller
	section("Deposit", 3)
	local depositCard = card(4, 92)
	-- the fixed amounts, then "All" (no amount)
	local slots = #BANK.Limits.courier.Amounts + 1
	for i = 1, slots do
		local button = Theme.button({
			TextSize = 13,
			Size = UDim2.new(1 / slots, -6, 0, 30),
			Position = UDim2.new((i - 1) / slots, 0, 0, 0),
			Parent = depositCard,
		})
		local entry = { button = button, amount = BANK.Limits.courier.Amounts[i] }
		table.insert(depositButtons, entry)
		button.Activated:Connect(function()
			onDeposit(entry)
		end)
	end
	directions = Theme.button({
		Text = "Directions to the bank",
		TextSize = 13,
		Size = UDim2.new(1, 0, 0, 30),
		Parent = depositCard,
	})
	directions.Activated:Connect(function()
		local position = tellerPosition()
		if position then
			GpsApp.setDestination(position, "Island Savings Bank", C.Cash)
			setStatus("Route on your GPS", C.Cash)
		end
	end)
	depositHint = Theme.label({
		TextSize = 11,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 36),
		Parent = depositCard,
	})

	-- withdrawals, at the same teller
	section("Withdraw", 5)
	local withdrawCard = card(6, 92)
	local withdrawSlots = #BANK.WithdrawAmounts + 1
	for i = 1, withdrawSlots do
		local button = Theme.button({
			TextSize = 13,
			Size = UDim2.new(1 / withdrawSlots, -6, 0, 30),
			Position = UDim2.new((i - 1) / withdrawSlots, 0, 0, 0),
			Parent = withdrawCard,
		})
		local entry = { button = button, amount = BANK.WithdrawAmounts[i] }
		table.insert(withdrawButtons, entry)
		button.Activated:Connect(function()
			onWithdraw(entry)
		end)
	end
	withdrawHint = Theme.label({
		TextSize = 11,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 36),
		Parent = withdrawCard,
	})

	-- clean money to another player
	section("Wire transfer", 7)
	WireCard.build(list, 8, setStatus, function()
		refresh()
	end)

	-- what clean money buys, and where
	section("Spending it", 9)
	local spend = card(10, 74)
	Theme.label({
		Text = "Cars and paint at Pinehaven Motors, boats at the marinas and planes at the airstrip take clean money. In person.",
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromScale(1, 1),
		Parent = spend,
	})
end

function BankApp.shown()
	task.spawn(refresh)
end

function BankApp.update(dt: number)
	sinceRefresh += dt
	if sinceRefresh >= REFRESH_SECONDS then
		task.spawn(refresh)
	end
end

-- The tab icon, drawn from plain shapes inside `holder` (20 x 18): a bank with columns. Returns
-- the shapes PhoneController recolors.
function BankApp.drawIcon(holder: Frame): { GuiObject }
	local shapes: { GuiObject } = {}
	local function shape(size: UDim2, position: UDim2): Frame
		local frame = Theme.new("Frame", { BorderSizePixel = 0, Size = size, Position = position, Parent = holder })
		table.insert(shapes, frame)
		return frame
	end
	local roof = shape(UDim2.fromOffset(12, 12), UDim2.fromOffset(4, -1))
	roof.Rotation = 45
	roof.Size = UDim2.fromOffset(9, 9)
	roof.Position = UDim2.fromOffset(5.5, 1)
	shape(UDim2.fromOffset(18, 2), UDim2.fromOffset(1, 6))
	for i = 0, 2 do
		shape(UDim2.fromOffset(3, 7), UDim2.fromOffset(3 + i * 6, 9))
	end
	shape(UDim2.fromOffset(18, 2), UDim2.fromOffset(1, 16))
	return shapes
end

return BankApp
