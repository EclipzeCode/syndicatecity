--!strict
-- The phone's Inside app: a bent cop on your payroll (server: InsiderService). Without one it
-- offers to hire one; with one it shows how bad your case is (the band), your strongest leads in
-- words, and a button to have each one buried, for a price. The server decides everything; this
-- only shows what it says. PhoneController builds it into a page, calls shown() when the app
-- opens and update() while it's showing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.Parent.Controllers.HudController)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local getInsider = Remotes.func("GetInsider")
local hireInsider = Remotes.func("HireInsider")
local killLead = Remotes.func("KillLead")

local InsiderApp = {}

local REFRESH_SECONDS = 4

type Lead = { id: string, text: string, weight: string, price: number }
type InsiderView = { hired: boolean, left: number, hirePrice: number, retainer: number, band: string?, leads: { Lead } }

-- the band's colour, as on the Contracts screen's chip
local BAND_COLORS: { [string]: Color3 } = {
	Quiet = C.TextDim,
	Noticed = C.HeatLow,
	["Open case"] = C.Danger,
	Warrant = C.Wanted,
}
local WEIGHT_COLORS: { [string]: Color3 } = { strong = C.Danger, solid = C.HeatLow, thin = C.TextDim }

local list: ScrollingFrame
local statusLabel: TextLabel
local view: InsiderView? = nil
-- os.clock() when the view arrived (the retainer counts down from it)
local viewAt = 0
local rows: { GuiObject } = {}
local timeLabel: TextLabel? = nil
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
				statusLabel.Text = "A cop on your payroll"
				statusLabel.TextColor3 = C.TextDim
			end
		end)
	end
end

local function cash(): number
	return (player:GetAttribute("DirtyCash") :: number?) or 0
end

local function card(order: number, height: number): Frame
	local frame = Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height),
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	table.insert(rows, frame)
	return frame
end

local function actionButton(parent: Instance, text: string, enabled: boolean, size: UDim2, position: UDim2): TextButton
	local button = Theme.button({
		Text = text,
		TextSize = 13,
		Size = size,
		Position = position,
		BackgroundColor3 = if enabled then P.Accent else P.Hairline,
		TextColor3 = if enabled then P.OnAccent else C.TextDim,
		AutoButtonColor = enabled,
		Parent = parent,
	})
	return button
end

local refresh: () -> ()

local function hire()
	if busy then
		return
	end
	busy = true
	setStatus("Making a call…")
	local ok, result, err = pcall(function()
		return hireInsider:InvokeServer()
	end)
	busy = false
	if ok and result then
		HudController.notify("police", "Someone inside", "A cop is on your payroll. They'll keep you posted.", 5)
		setStatus("Done", C.Cash)
	else
		setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
end

local function bury(lead: Lead)
	if busy then
		return
	end
	busy = true
	setStatus("Asking a favour…")
	local ok, result, outcome = pcall(function()
		return killLead:InvokeServer(lead.id)
	end)
	busy = false
	if ok and result and outcome == "gone" then
		HudController.notify("police", "Lead buried", `-{Theme.money(lead.price)} · it's off the file`, 5)
		setStatus("Done", C.Cash)
	elseif ok and result and outcome == "caught" then
		HudController.notify("danger", "Your cop got caught", "The lead stays, and the bribe's on file now.", 7, true)
		setStatus("Caught out", C.Danger)
	else
		setStatus(if ok then (if typeof(outcome) == "string" then outcome else "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
end

local function timeText(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d left", seconds // 60, seconds % 60)
end

local function paint()
	for _, row in rows do
		row:Destroy()
	end
	table.clear(rows)
	timeLabel = nil
	local v = view
	if not v then
		return
	end
	if not v.hired then
		local offer = card(1, 128)
		Theme.label({ Text = "Nobody inside", Font = F.Bold, TextSize = 16, Size = UDim2.new(1, 0, 0, 20), Parent = offer })
		Theme.label({
			Text = `You can't see what the police have on you. A bent cop can, for {math.floor(v.retainer / 60)} minutes: how bad your case is, the leads, and burying some of them.`,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, 0, 0, 56),
			Position = UDim2.fromOffset(0, 22),
			Parent = offer,
		})
		local affordable = cash() >= v.hirePrice and not busy
		local button = actionButton(offer, `Hire · {Theme.money(v.hirePrice)}`, affordable, UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 80))
		button.Activated:Connect(function()
			if affordable then
				hire()
			end
		end)
		return
	end

	local band = v.band or "Quiet"
	local header = card(1, 70)
	Theme.caption("Your case", { Size = UDim2.new(1, 0, 0, 12), Parent = header })
	Theme.label({
		Text = string.upper(band),
		Font = F.Heavy,
		TextSize = 22,
		TextColor3 = BAND_COLORS[band] or C.Text,
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.fromOffset(0, 14),
		Parent = header,
	})
	timeLabel = Theme.label({
		Text = timeText(v.left),
		TextSize = 12,
		TextColor3 = C.TextDim,
		Size = UDim2.new(1, 0, 0, 14),
		Position = UDim2.fromOffset(0, 40),
		Parent = header,
	})

	if #v.leads == 0 then
		local empty = card(2, 40)
		Theme.label({ Text = "Nothing on file worth mentioning.", TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.fromScale(1, 1), Parent = empty })
		return
	end
	for i, lead in v.leads do
		local row = card(1 + i, 92)
		Theme.label({
			Text = string.upper(lead.weight),
			Font = F.Heavy,
			TextSize = 10,
			TextColor3 = WEIGHT_COLORS[lead.weight] or C.TextDim,
			Size = UDim2.new(1, 0, 0, 12),
			Parent = row,
		})
		Theme.label({
			Text = lead.text,
			TextSize = 13,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, 0, 0, 34),
			Position = UDim2.fromOffset(0, 14),
			Parent = row,
		})
		local affordable = cash() >= lead.price and not busy
		local button = actionButton(row, `Bury it · {Theme.money(lead.price)}`, affordable, UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 50))
		button.Activated:Connect(function()
			if affordable then
				bury(lead)
			end
		end)
	end
end

local refreshing = false

refresh = function()
	if refreshing then
		return
	end
	refreshing = true
	sinceRefresh = 0
	local ok, result = pcall(function()
		return getInsider:InvokeServer()
	end)
	refreshing = false
	if ok and typeof(result) == "table" then
		view = result :: any
		viewAt = os.clock()
		paint()
	else
		setStatus("No signal. Try again.", C.Danger)
	end
end

function InsiderApp.build(page: Frame)
	local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
	Theme.label({ Text = "Inside", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, 0, 0, 28), Parent = header })
	statusLabel = Theme.label({ Text = "A cop on your payroll", TextSize = 13, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })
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
end

-- The app came on screen.
function InsiderApp.shown()
	task.spawn(refresh)
end

-- Every half second or so while the app is showing: the countdown, and a fresh view now and then.
function InsiderApp.update(dt: number)
	local v = view
	local label = timeLabel
	if v and label then
		label.Text = timeText(v.left - (os.clock() - viewAt))
	end
	sinceRefresh += dt
	if sinceRefresh >= REFRESH_SECONDS then
		task.spawn(refresh)
	end
end

-- The tab icon, drawn from plain shapes inside `holder` (20 x 18): a badge (a turned square with
-- a dot). Returns the shapes so the phone can recolour them.
function InsiderApp.drawIcon(holder: Frame): { GuiObject }
	local shapes: { GuiObject } = {}
	local badge = Theme.new("Frame", {
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(11, 11),
		Position = UDim2.fromOffset(4.5, 3),
		Rotation = 45,
		Parent = holder,
	}, { Theme.corner(2) })
	table.insert(shapes, badge)
	local dot = Theme.new("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = P.Screen,
		Size = UDim2.fromOffset(3, 3),
		Position = UDim2.fromOffset(8.5, 7),
		ZIndex = 2,
		Parent = holder,
	}, { Theme.corner(2) })
	-- the dot stays the screen colour (it's the hole in the badge), so it isn't returned
	local _ = dot
	return shapes
end

return InsiderApp
