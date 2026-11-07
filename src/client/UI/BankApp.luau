--!strict
-- The phone's Bank app: your clean balance at Island Savings Bank, how much attention the account
-- is drawing (Shared/BankRules), deposit buttons that work at the teller downtown, and the
-- dealership, which takes clean money. The server decides everything (BankService,
-- DealershipService); this shows what it says, and warns before a deposit that would be flagged.
-- PhoneController builds it into a page, calls shown() when the app opens and update() while it's
-- showing.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BankRules = require(ReplicatedStorage.Shared.BankRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.Parent.Controllers.HudController)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone
local BANK = Config.Bank

local getBank = Remotes.func("GetBank")
local deposit = Remotes.func("Deposit")
local getDealer = Remotes.func("GetDealer")
local buyCar = Remotes.func("BuyCar")
local buyPaint = Remotes.func("BuyPaint")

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
}
type DealerView = { cars: { { type: string, price: number, owned: boolean } }, paint: number, paintPrice: number, clean: number }

local page: Frame
local list: ScrollingFrame
local cleanLabel: TextLabel
local dirtyLabel: TextLabel
local statusLabel: TextLabel
local meterFill: Frame
local meterText: TextLabel
local depositHint: TextLabel
local depositButtons: { { button: TextButton, amount: number? } } = {}
local directions: TextButton
local carsFrame: Frame
local paintFrame: Frame
local bank: BankView? = nil
local dealer: DealerView? = nil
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

local function amountFor(entry: { button: TextButton, amount: number? }): number
	local view = bank
	if not view then
		return 0
	end
	return math.min(entry.amount or view.dirty, view.dirty)
end

local refresh: () -> ()

-- Buttons and labels from the last views.
local function paint()
	local view = bank
	if not view then
		return
	end
	cleanLabel.Text = Theme.money(view.clean)
	dirtyLabel.Text = `{Theme.money(view.dirty)} dirty cash on you`
	local s = math.clamp(view.suspicion, 0, 1)
	meterFill.Size = UDim2.fromScale(s, 1)
	meterFill.BackgroundColor3 = C.Cash:Lerp(C.HeatHigh, s)
	local clears = if view.clearsIn > 0 then ` · clears in {math.ceil(view.clearsIn / 60)}m` else ""
	meterText.Text = `{Theme.money(view.windowTotal)}/{Theme.money(BANK.Threshold)} · {view.windowCount}/{BANK.MaxDeposits} deposits{clears}`

	directions.Visible = not view.nearBank
	for _, entry in depositButtons do
		local amount = amountFor(entry)
		local ok = view.nearBank and not busy and amount >= BANK.MinDeposit
		local risky = ok and BankRules.assessWindow(view.windowTotal, view.windowCount, amount).flagged
		entry.button.Visible = view.nearBank
		entry.button.Text = if entry.amount then Theme.money(entry.amount) else "All"
		entry.button.BackgroundColor3 = if not ok then P.Hairline elseif risky then C.Danger else P.Accent
		entry.button.TextColor3 = if ok then P.Screen else C.TextDim
		entry.button.AutoButtonColor = ok
		entry.button.Active = ok
	end
	depositHint.Text = if view.nearBank
		then "Red means the bank will flag it: heat now, and a record the police can read later."
		else "Deposits are made in person at Island Savings Bank, downtown, across from the police."
end

local function paintDealer()
	local view = dealer
	if not view then
		return
	end
	for _, child in carsFrame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for i, car in view.cars do
		local row = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, (i - 1) * 34), Parent = carsFrame })
		Theme.label({ Text = car.type, Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -90, 0, 18), Parent = row })
		Theme.label({
			Text = if car.price <= 0 then "Free" else Theme.money(car.price),
			TextSize = 12,
			TextColor3 = C.TextDim,
			Size = UDim2.new(1, -90, 0, 14),
			Position = UDim2.fromOffset(0, 16),
			Parent = row,
		})
		local canBuy = not car.owned and view.clean >= car.price and not busy
		local button = Theme.button({
			Text = if car.owned then "Owned" elseif view.clean < car.price then "Can't afford" else "Buy",
			TextSize = 12,
			Size = UDim2.fromOffset(84, 26),
			Position = UDim2.new(1, -84, 0, 2),
			BackgroundColor3 = if canBuy then P.Accent else P.Hairline,
			TextColor3 = if canBuy then P.Screen else C.TextDim,
			AutoButtonColor = canBuy,
			Active = canBuy,
			Parent = row,
		})
		button.Activated:Connect(function()
			if not canBuy or busy then
				return
			end
			busy = true
			local ok, result, err = pcall(function()
				return buyCar:InvokeServer(car.type)
			end)
			busy = false
			if ok and result then
				HudController.notify("cash", `Bought a {car.type}`, `-{Theme.money(car.price)} clean money. Pick it up at the motel.`, 5)
				setStatus("Done", C.Cash)
			else
				setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
			end
			refresh()
		end)
	end
	carsFrame.Size = UDim2.new(1, 0, 0, #view.cars * 34)
	carsFrame.Parent.Size = UDim2.new(1, 0, 0, #view.cars * 34 + 20)

	for _, child in paintFrame:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	for i, color in Palette.CarColors do
		local chosen = view.paint == i
		local swatch = Theme.new("TextButton", {
			Text = if chosen then "✓" else "",
			Font = F.Heavy,
			TextSize = 14,
			TextColor3 = if color.R + color.G + color.B > 2.2 then P.Screen else Color3.new(1, 1, 1),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AutoButtonColor = not chosen,
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.fromOffset((i - 1) * 34, 22),
			Parent = paintFrame,
		}, { Theme.corner(14), Theme.stroke(if chosen then 0 else 0.7) })
		swatch.Activated:Connect(function()
			if chosen or busy then
				return
			end
			if view.clean < view.paintPrice then
				setStatus(`Paint costs {Theme.money(view.paintPrice)} clean`, C.Danger)
				return
			end
			busy = true
			local ok, result, err = pcall(function()
				return buyPaint:InvokeServer(i)
			end)
			busy = false
			if ok and result then
				HudController.notify("cash", "New paint", `-{Theme.money(view.paintPrice)} clean money. Your next car comes in it.`, 5)
				setStatus("Done", C.Cash)
			else
				setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
			end
			refresh()
		end)
	end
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

local refreshing = false

refresh = function()
	if refreshing then
		return
	end
	refreshing = true
	sinceRefresh = 0
	local ok, b, d = pcall(function()
		return getBank:InvokeServer(), getDealer:InvokeServer()
	end)
	refreshing = false
	if not ok or typeof(b) ~= "table" or typeof(d) ~= "table" then
		setStatus("No signal. Try again.", C.Danger)
		return
	end
	bank = b :: any
	dealer = d :: any
	paint()
	paintDealer()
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

	-- the balance and the account's activity
	local balance = card(1, 112)
	Theme.caption("Island Savings · clean money", { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Parent = balance })
	cleanLabel = Theme.label({ Font = F.Heavy, TextSize = 26, TextColor3 = C.Cash, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 12), Parent = balance })
	dirtyLabel = Theme.label({ TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 42), Parent = balance })
	Theme.caption("Account activity", { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 62), Parent = balance })
	local _, fill = Theme.bar({ Size = UDim2.new(1, 0, 0, 6), Position = UDim2.fromOffset(0, 76), Parent = balance }, C.Cash)
	meterFill = fill
	meterText = Theme.label({ TextSize = 11, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 86), Parent = balance })

	-- deposits, at the teller
	section("Deposit", 2)
	local depositCard = card(3, 92)
	-- the fixed amounts, then "All" (no amount)
	local slots = #BANK.Amounts + 1
	for i = 1, slots do
		local button = Theme.button({
			TextSize = 13,
			Size = UDim2.new(1 / slots, -6, 0, 30),
			Position = UDim2.new((i - 1) / slots, 0, 0, 0),
			Parent = depositCard,
		})
		local entry = { button = button, amount = BANK.Amounts[i] }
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

	-- the dealership
	section("Dealership", 4)
	local carsCard = card(5, 88)
	carsFrame = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 68), Parent = carsCard })
	paintFrame = card(6, 70)
	Theme.caption(`Paint your cars · {Theme.money(Config.Dealership.PaintPrice)} clean`, { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Parent = paintFrame })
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
-- the shapes PhoneController recolours.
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
