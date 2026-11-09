--!strict
-- The burner phone. It opens on a home screen of app icons; tap one to open it, and the home bar
-- at the bottom goes back to the home screen (or puts the phone away from there). The apps:
-- Contracts (jobs from the server, accept one, the job in progress), Market (UI.MarketApp: the
-- black market and the fence), Bank (UI.BankApp: deposits), Inside (UI.InsiderApp: a bent cop on
-- your payroll), GPS (UI.GpsApp: map, route and directions to the job's pickup or dropoff, speed
-- limit) and Settings (UI.SettingsApp: wallpaper, case colour, ringtone). Open with the Phone
-- button or P; getting into a car opens the GPS, and the bank teller's prompt opens Bank. Every game
-- notification (contract updates, police, busts) pops up on the phone: at the top of its screen
-- while it's open, or with the phone peeking up from the bottom of the screen while it's away.
-- The phone is the only navigation: nothing marks destinations in the world.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Types = require(ReplicatedStorage.Shared.Types)
local HudController = require(script.Parent.HudController)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local MarketApp = require(script.Parent.Parent.UI.MarketApp)
local BankApp = require(script.Parent.Parent.UI.BankApp)
local InsiderApp = require(script.Parent.Parent.UI.InsiderApp)
local SettingsApp = require(script.Parent.Parent.UI.SettingsApp)
local PhoneStyles = require(ReplicatedStorage.Shared.PhoneStyles)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local getContracts = Remotes.func("GetContracts")
local acceptContract = Remotes.func("AcceptContract")
local contractUpdated = Remotes.event("ContractUpdated")

local PhoneController = {}

local PHONE_SIZE = Vector2.new(262, 504)
local OPEN_POSITION = UDim2.new(1, -16, 1, -80)
local CLOSED_POSITION = UDim2.new(1, -16, 1, PHONE_SIZE.Y + 40)
-- when the phone peeks up with notifications: the space above the first card (bezel, status
-- bar) and below the last
local PEEK_TOP = 38
local PEEK_BOTTOM = 14

local phone: Frame
local list: ScrollingFrame
local statusLabel: TextLabel
local clockLabel: TextLabel
local activeCard: Frame
local activeTitle: TextLabel
local activeBody: TextLabel
local isOpen = false
local fit: UIScale
local notices: Frame
local noticeOrder = 0
local liveNotices = 0
local peeking = false

-- the job the player is on, if any, how far along it is, and the code the pickup contact wants
local activeContract: Types.Contract? = nil
local activeStage: string? = nil
local activePasscode: string? = nil

-- tier label colors on contract cards
local TIER_COLORS: { [string]: Color3 } = {
	Routine = C.Cash,
	Standard = C.Dropoff,
	["High-value"] = C.Danger,
}

-- the case-file chip's colour for each band (Config.Evidence.Bands)
local CASE_COLORS: { [string]: Color3 } = {
	Quiet = C.TextDim,
	Noticed = C.HeatLow,
	["Open case"] = C.Danger,
	Warrant = C.Wanted,
}

-- the player's reputation with a syndicate (the server mirrors it to Rep_<id> attributes)
local function reputationWith(syndicateId: string?): number
	return (player:GetAttribute(`Rep_{syndicateId or ""}`) :: number?) or 0
end

local function repText(change: number?, syndicate: string): string
	if not change or change == 0 then
		return ""
	end
	return if change > 0 then ` · +{change} rep` else ` · {change} rep with {syndicate}`
end

-- how a contract pays, for the card and the current-job panel
local TERMS_TEXT: { [string]: string } = {
	upfront = "Paid upfront at the pickup",
	disclosed = "Paid on delivery",
	undisclosed = "Undisclosed pay on delivery",
	items = "Paid in goods on delivery",
}

local function goodsText(contract: Types.Contract): string
	return `{contract.goodsCount or 1}× {contract.goodsName or "goods"}`
end

local function payText(contract: Types.Contract): string
	return if contract.terms == "undisclosed"
		then "???"
		elseif contract.terms == "items" then `~{Theme.money(contract.payout)}`
		else Theme.money(contract.payout)
end

local function pointPosition(name: string, tag: string): Vector3?
	for _, part in CollectionService:GetTagged(tag) do
		if part.Name == name and part:IsA("BasePart") then
			return part.Position
		end
	end
	return nil
end

local function distanceTo(position: Vector3?): string
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not position or not root then
		return ""
	end
	return Theme.distance((position - root.Position).Magnitude)
end

---------------------------------------------------------------------------------------------------
-- Contract list
---------------------------------------------------------------------------------------------------

local function clearList()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local reload: () -> ()

local function routeRow(parent: Instance, order: number, color: Color3, verb: string, name: string, distance: string)
	local row = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = order, Parent = parent })
	Theme.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.fromOffset(0, 5),
		Parent = row,
	}, { Theme.corner(4) })
	Theme.label({
		Text = `<font color="#969CAA">{verb}</font>  {name}`,
		RichText = true,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -70, 1, 0),
		Position = UDim2.fromOffset(16, 0),
		Parent = row,
	})
	Theme.label({
		Text = distance,
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 60, 1, 0),
		Position = UDim2.new(1, -60, 0, 0),
		Parent = row,
	})
end

local function contractCard(contract: Types.Contract, index: number)
	local pickup = pointPosition(contract.pickupName, Config.Tags.Pickup)
	local dropoff = pointPosition(contract.dropoffName, Config.Tags.Dropoff)
	local card = Theme.new("Frame", {
		LayoutOrder = index,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = card })

	local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1, Parent = card })
	-- who it's for, in their colour
	Theme.new("Frame", {
		BackgroundColor3 = contract.syndicateColor or C.TextDim,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.fromOffset(0, 8),
		Parent = head,
	}, { Theme.corner(4) })
	Theme.caption(contract.syndicate, {
		Size = UDim2.new(1, -106, 1, 0),
		Position = UDim2.fromOffset(14, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = head,
	})
	Theme.label({
		Text = payText(contract),
		Font = F.Bold,
		TextSize = 19,
		TextColor3 = C.Cash,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 90, 1, 0),
		Position = UDim2.new(1, -90, 0, 0),
		Parent = head,
	})
	if contract.tier then
		local tierColor = TIER_COLORS[contract.tier] or C.TextDim
		local drive = if contract.routeSeconds then ` · ~{contract.routeSeconds}s drive` else ""
		Theme.label({
			Text = `<font color="#{tierColor:ToHex()}">{string.upper(contract.tier)}</font>  {contract.cargo or "Cargo"}{drive}`,
			RichText = true,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, 0, 0, 14),
			LayoutOrder = 2,
			Parent = card,
		})
	end
	-- the terms, and the syndicate's note in its own words
	local note = if contract.note then `  <i>"{contract.note}"</i>` else ""
	local terms = if contract.terms == "items"
		then `Paid in goods: {goodsText(contract)} (street value)`
		else TERMS_TEXT[contract.terms or "disclosed"] or TERMS_TEXT.disclosed
	Theme.label({
		Text = `{terms}{note}`,
		RichText = true,
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 3,
		Parent = card,
	})
	routeRow(card, 4, C.Pickup, "Pick up", contract.pickupName, distanceTo(pickup))
	local route = if pickup and dropoff then Theme.distance((dropoff - pickup).Magnitude) else ""
	routeRow(card, 5, C.Dropoff, "Deliver", contract.dropoffName, route)

	local locked = contract.locked == true
	local busy = activeContract ~= nil or locked
	local accept = Theme.button({
		LayoutOrder = 6,
		Text = if locked
			then `Needs {contract.minReputation or 0} rep · you have {reputationWith(contract.syndicateId)}`
			elseif busy then "Finish your current job first"
			else "Accept",
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = if busy then P.Hairline else P.Accent,
		TextColor3 = if busy then C.TextDim else P.Screen,
		AutoButtonColor = not busy,
		Active = not busy,
		Parent = card,
	})
	accept.Activated:Connect(function()
		if activeContract or locked then
			return
		end
		accept.Text = "Accepting…"
		local ok, err = acceptContract:InvokeServer(contract.id)
		if ok then
			-- in a car, go straight to directions; on foot, put the phone away
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.SeatPart then
				PhoneController.showApp("gps")
			else
				PhoneController.close()
			end
		else
			-- usually the board moved on: show the fresh list, then say why
			reload()
			statusLabel.Text = err or "Couldn't accept that contract"
			statusLabel.TextColor3 = C.Danger
		end
	end)
end

local function refreshActiveCard()
	local contract = activeContract
	activeCard.Visible = contract ~= nil
	if not contract then
		return
	end
	if activeStage == "pickedUp" then
		activeTitle.Text = `Deliver to {contract.dropoffName}`
		activeBody.Text = `{distanceTo(pointPosition(contract.dropoffName, Config.Tags.Dropoff))} away · keep a low profile`
		activeTitle.TextColor3 = C.Dropoff
	else
		activeTitle.Text = `Meet the contact at {contract.pickupName}`
		local code = if activePasscode then `Code: {activePasscode} · ` else ""
		local pay = if contract.terms == "upfront"
			then `{Theme.money(contract.payout)} at the pickup`
			elseif contract.terms == "undisclosed" then "pay on delivery: undisclosed"
			elseif contract.terms == "items" then `paid in goods: {goodsText(contract)}`
			else `{Theme.money(contract.payout)} on delivery`
		activeBody.Text = `{code}{distanceTo(pointPosition(contract.pickupName, Config.Tags.Pickup))} away · {pay}`
		activeTitle.TextColor3 = C.Pickup
	end
end

local function render(contracts: { Types.Contract })
	clearList()
	refreshActiveCard()
	statusLabel.TextColor3 = C.TextDim
	-- the jobs you can take first, the ones you're still working towards after
	local open, lockedCount = {}, 0
	for _, contract in contracts do
		if contract.locked then
			lockedCount += 1
		else
			table.insert(open, contract)
		end
	end
	for _, contract in contracts do
		if contract.locked then
			table.insert(open, contract)
		end
	end
	contracts = open
	local lockedText = if lockedCount > 0 then ` · {lockedCount} need more rep` else ""
	statusLabel.Text = if #contracts == 0 then "No contracts right now. Check back soon." else `{#contracts - lockedCount} {if #contracts - lockedCount == 1 then "job" else "jobs"} on offer{lockedText}`
	for index, contract in contracts do
		contractCard(contract, index)
	end
end

local lastReload = 0

reload = function()
	lastReload = os.clock()
	statusLabel.Text = "Connecting…"
	statusLabel.TextColor3 = C.TextDim
	local ok, contracts = pcall(function()
		return getContracts:InvokeServer()
	end)
	if ok then
		render(contracts :: { Types.Contract })
	else
		statusLabel.Text = "No signal. Try again."
		statusLabel.TextColor3 = C.Danger
	end
end

---------------------------------------------------------------------------------------------------
-- Apps, open / close
---------------------------------------------------------------------------------------------------

local pages: { [string]: Frame } = {}
local currentApp = "home"
-- the parts the Settings app recolours, and whether the phone rings
local screenGradient: UIGradient
local deviceEdge: UIStroke
local sideKeys: { Frame } = {}
local ringtoneOn = true
-- set when getting into a car opened the GPS, so getting out can put the phone away again
local autoOpened = false

-- Shows an app ("home" for the home screen).
function PhoneController.showApp(name: string)
	currentApp = name
	for appName, page in pages do
		page.Visible = appName == name
	end
	if name == "contracts" and isOpen then
		task.spawn(reload)
	elseif name == "market" and isOpen then
		MarketApp.shown()
	elseif name == "bank" and isOpen then
		BankApp.shown()
	elseif name == "insider" and isOpen then
		InsiderApp.shown()
	end
end

-- Opens the phone, on `app` if given ("contracts", "gps", "home"...).
function PhoneController.open(app: string?)
	if app then
		PhoneController.showApp(app)
	end
	if isOpen then
		return
	end
	isOpen = true
	peeking = false
	phone.Visible = true
	TweenService:Create(phone, TweenInfo.new(0.35, Enum.EasingStyle.Quint), { Position = OPEN_POSITION }):Play()
	if currentApp == "contracts" then
		task.spawn(reload)
	elseif currentApp == "market" then
		MarketApp.shown()
	elseif currentApp == "bank" then
		BankApp.shown()
	elseif currentApp == "insider" then
		InsiderApp.shown()
	end
end

local function slideAway()
	local tween = TweenService:Create(phone, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In), { Position = CLOSED_POSITION })
	tween:Play()
	tween.Completed:Connect(function()
		if not isOpen and not peeking then
			phone.Visible = false
		end
	end)
end

function PhoneController.close()
	autoOpened = false
	if not isOpen then
		return
	end
	isOpen = false
	slideAway()
end

---------------------------------------------------------------------------------------------------
-- Notifications
---------------------------------------------------------------------------------------------------

-- With the phone away, it peeks up far enough to show its notifications (re-run as cards come
-- and go, once the list has laid itself out).
local function peek()
	if isOpen then
		return
	end
	peeking = true
	phone.Visible = true
	local cards = 0
	for _, child in notices:GetChildren() do
		if child.Name == "Notice" and child:IsA("Frame") then
			cards += child.Size.Y.Offset + 6
		end
	end
	local shown = (PEEK_TOP + cards + PEEK_BOTTOM) * fit.Scale
	local y = PHONE_SIZE.Y * fit.Scale - shown
	TweenService:Create(phone, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Position = UDim2.new(1, -16, 1, y) }):Play()
end

local function unpeek()
	if not peeking then
		return
	end
	peeking = false
	if not isOpen then
		slideAway()
	end
end

-- the ringer, once per burst of notices
local RING_GAP = 0.6
local lastRing = 0

-- A notification card at the top of the phone screen; leaves after `seconds`. `big` shows the
-- title large, for the moments that matter (BUSTED, WANTED, +$1,200). The phone rings for it.
function PhoneController.notify(kind: string, title: string, body: string?, seconds: number?, big: boolean?)
	local now = os.clock()
	if now - lastRing > RING_GAP and ringtoneOn then
		lastRing = now
		Sounds.play("PhoneRing", SoundService, if big then 1.2 else 1)
	end
	local style = Theme.Notices[kind] or Theme.Notices.info
	noticeOrder += 1
	liveNotices += 1
	local hasBody = body ~= nil and body ~= ""
	local height = (if big then 50 else 44) + (if hasBody then 30 else 0)
	local card = Theme.new("Frame", {
		Name = "Notice",
		LayoutOrder = -noticeOrder,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height),
		Parent = notices,
	}, { Theme.corner(12), Theme.stroke(0.9) })
	local chip = Theme.new("Frame", {
		BackgroundColor3 = style.color,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(28, 28),
		Position = UDim2.fromOffset(10, 10),
		Parent = card,
	}, { Theme.corner(7) })
	Theme.label({
		Text = style.icon,
		Font = F.Bold,
		TextSize = 15,
		TextColor3 = style.color,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = chip,
	})
	Theme.label({
		Text = title,
		Font = F.Bold,
		TextSize = if big then 20 else 14,
		TextColor3 = C.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -56, 0, if big then 26 else 18),
		Position = UDim2.fromOffset(46, if big then 11 else 15),
		Parent = card,
	})
	if hasBody then
		Theme.label({
			Text = body,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -56, 0, 30),
			Position = UDim2.fromOffset(46, if big then 40 else 36),
			Parent = card,
		})
	end
	-- keep the stack short
	local cards = {}
	for _, child in notices:GetChildren() do
		if child.Name == "Notice" then
			table.insert(cards, child)
		end
	end
	table.sort(cards, function(a, b)
		return (a :: Frame).LayoutOrder < (b :: Frame).LayoutOrder
	end)
	for i = 3, #cards do
		cards[i]:Destroy()
	end

	local scale = Theme.new("UIScale", { Scale = 0.85, Parent = card })
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	peek()

	task.delay(seconds or 4, function()
		liveNotices = math.max(0, liveNotices - 1)
		if card.Parent then
			local fade = TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In), { Scale = 0 })
			fade:Play()
			fade.Completed:Wait()
			card:Destroy()
		end
		if liveNotices == 0 then
			unpeek()
		elseif peeking then
			peek()
		end
	end)
end

function PhoneController.toggle()
	if isOpen then
		PhoneController.close()
	else
		PhoneController.open()
	end
end

---------------------------------------------------------------------------------------------------
-- Contract updates
---------------------------------------------------------------------------------------------------

local function onContractUpdated(status: Types.JobStatus, contract: Types.Contract?, details: Types.ContractDetails?)
	if not contract then
		return
	end
	if status == "accepted" then
		activeContract, activeStage = contract, "accepted"
		activePasscode = if details and typeof(details.passcode) == "string" then details.passcode else nil
		local code = if activePasscode then ` · code "{activePasscode}"` else ""
		HudController.setObjective(`Meet the contact at {contract.pickupName}{code}`, "pickup")
		GpsApp.setDestination(pointPosition(contract.pickupName, Config.Tags.Pickup), contract.pickupName, C.Pickup)
		HudController.notify("pickup", "Contract accepted", `Meet the contact at {contract.pickupName}{code}`, 8)
	elseif status == "pickedUp" then
		activeStage = "pickedUp"
		HudController.setObjective(`Deliver to {contract.dropoffName}. Keep a low profile.`, "dropoff")
		GpsApp.setDestination(pointPosition(contract.dropoffName, Config.Tags.Dropoff), contract.dropoffName, C.Dropoff)
		local paid = details and details.paid
		if paid and paid > 0 then
			HudController.notify("cash", `+{Theme.money(paid)} upfront`, `Cargo loaded · deliver to {contract.dropoffName}. Lose it and you owe them.`, 6, true)
		else
			HudController.notify("dropoff", "Cargo loaded", `Deliver to {contract.dropoffName} · route on your GPS`)
		end
	else
		activeContract, activeStage, activePasscode = nil, nil, nil
		HudController.setObjective("")
		GpsApp.setDestination(nil)
		if status == "delivered" then
			local change = details and details.reputation
			local paid = (details and details.paid) or 0
			local repaid = details and details.repaid
			local debtText = if repaid then ` · {Theme.money(repaid)} went to your debt` else ""
			if details and details.scammed then
				local promised = if contract.terms == "undisclosed" then "" else ` of the {Theme.money(contract.payout)} promised`
				HudController.notify("danger", `Stiffed: {Theme.money(paid)}`, `{contract.syndicate} paid {Theme.money(paid)}{promised}{debtText}`, 7, true)
			elseif contract.terms == "upfront" then
				HudController.notify("dropoff", "Delivered", `Already paid upfront{debtText}{repText(change, contract.syndicate)}`, 5)
			elseif contract.terms == "items" then
				local count = (details and details.goods) or 0
				local hot = (details and details.hot) or 0
				local hotText = if hot > 0 then ` · {hot} {if hot == 1 then "is" else "are"} hot, keep your head down` else ""
				HudController.notify("cash", `Paid in goods`, `{count}× {contract.goodsName or "goods"}{hotText}. Sell to the fence in Market.{repText(change, contract.syndicate)}`, 7, true)
			else
				HudController.notify("cash", `+{Theme.money(paid)}`, `Delivered · {contract.syndicate} paid up{debtText}{repText(change, contract.syndicate)}`, 5, true)
			end
		elseif status == "failed" or status == "busted" then
			local debt = details and details.debt
			local owes = if debt then ` You owe {contract.syndicate} {Theme.money(debt)}.` else ""
			if status == "failed" then
				HudController.notify("danger", "Job failed", `The cargo is gone.{owes}{repText(details and details.reputation, contract.syndicate)}`, 6)
			else
				HudController.notify("police", "Cargo confiscated", `The police took the shipment.{owes}{repText(details and details.reputation, contract.syndicate)}`, 6)
			end
		end
	end
	if isOpen and currentApp == "contracts" then
		task.spawn(reload)
	end
end

-- Getting into a car opens the GPS; getting out puts the phone away if the car opened it.
local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Seated:Connect(function(active, seat)
		if active then
			local car = seat and seat.Parent
			if car and CollectionService:HasTag(car, "Vehicle") then
				local wasShowingGps = isOpen and currentApp == "gps"
				PhoneController.open("gps")
				autoOpened = not wasShowingGps
			end
		elseif autoOpened then
			if isOpen and currentApp == "gps" then
				PhoneController.close()
			end
			autoOpened = false
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------------------------------

local function buildStatusBar(screen: Frame)
	local bar = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), Parent = screen })
	Theme.padding(14, 0).Parent = bar
	-- the time sits in from the screen's rounded corner, level with the notch
	clockLabel = Theme.label({ Font = F.Bold, TextSize = 15, Size = UDim2.new(0.4, -10, 1, 0), Position = UDim2.fromOffset(12, 0), Parent = bar })

	-- signal bars, then "5G", then the battery; small enough to stay clear of the notch
	local icons = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(52, 10),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Parent = bar,
	})
	for i = 1, 4 do
		local height = 2 + i * 2
		Theme.new("Frame", {
			BackgroundColor3 = if i < 4 then C.Text else C.TextDim,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(2, height),
			Position = UDim2.fromOffset((i - 1) * 3, 10 - height),
			Parent = icons,
		}, { Theme.corner(1) })
	end
	Theme.label({ Text = "5G", Font = F.Bold, TextSize = 9, Size = UDim2.fromOffset(13, 10), Position = UDim2.fromOffset(13, 0), Parent = icons })
	local battery = Theme.new("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(17, 9),
		Position = UDim2.fromOffset(31, 0.5),
		Parent = icons,
	}, { Theme.corner(3), Theme.stroke(0.45, C.Text) })
	Theme.new("Frame", {
		BackgroundColor3 = C.Text,
		BorderSizePixel = 0,
		Size = UDim2.new(0.87, -3, 1, -4),
		Position = UDim2.fromOffset(2, 2),
		Parent = battery,
	}, { Theme.corner(1) })
	Theme.new("Frame", {
		BackgroundColor3 = C.TextDim,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(2, 4),
		Position = UDim2.fromOffset(18, 2.5),
		Parent = battery,
	}, { Theme.corner(1) })

	-- the notch: a black pill just below the top of the screen
	Theme.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(10, 10, 12),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(78, 18),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 5),
		Parent = screen,
	}, { Theme.corner(9) })
end

-- An app's icon glyph, drawn from plain shapes inside `holder` (20 x 18): the apps that have
-- their own module draw theirs; Contracts is a list and GPS a map marker.
local function drawAppIcon(holder: Frame, app: string): { GuiObject }
	if app == "market" then
		return MarketApp.drawIcon(holder)
	elseif app == "bank" then
		return BankApp.drawIcon(holder)
	elseif app == "insider" then
		return InsiderApp.drawIcon(holder)
	elseif app == "settings" then
		return SettingsApp.drawIcon(holder)
	end
	local shapes: { GuiObject } = {}
	local function shape(size: UDim2, position: UDim2, radius: number): Frame
		local frame = Theme.new("Frame", {
			BorderSizePixel = 0,
			Size = size,
			Position = position,
			Parent = holder,
		}, { Theme.corner(radius) })
		table.insert(shapes, frame)
		return frame
	end
	if app == "contracts" then
		for row = 0, 2 do
			shape(UDim2.fromOffset(3, 3), UDim2.fromOffset(1, 2 + row * 6), 2)
			shape(UDim2.fromOffset(13, 3), UDim2.fromOffset(6, 2 + row * 6), 1)
		end
	else
		local ring = shape(UDim2.fromOffset(12, 12), UDim2.fromOffset(4, 1), 6)
		ring.BackgroundTransparency = 1
		Theme.new("UIStroke", { Thickness = 2, Parent = ring })
		shape(UDim2.fromOffset(4, 4), UDim2.fromOffset(8, 5), 2)
		local tip = shape(UDim2.fromOffset(5, 5), UDim2.fromOffset(7.5, 11), 1)
		tip.Rotation = 45
	end
	return shapes
end

-- The Contracts app: header, the job in progress, and the list of offers.
local function buildContracts(page: Frame)
	local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
	Theme.label({ Text = "Contracts", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, -80, 0, 28), Parent = header })
	statusLabel = Theme.label({ TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -80, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })
	local refresh = Theme.button({
		Text = "Refresh",
		TextSize = 13,
		TextColor3 = P.Accent,
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(68, 28),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Parent = header,
	})
	refresh.Activated:Connect(function()
		task.spawn(reload)
	end)

	-- the investigation file's band (EvidenceService's CaseBand attribute, set only while a bent
	-- cop is on the payroll: InsiderService): a small chip under Refresh. Only the band, never
	-- the evidence itself.
	local caseChip = Theme.label({
		Name = "CaseBand",
		Font = F.Bold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0.82,
		Size = UDim2.fromOffset(72, 16),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 30),
		Parent = header,
	})
	Theme.corner(8).Parent = caseChip
	local function showCase()
		local shown = player:GetAttribute("CaseBand") :: string?
		caseChip.Visible = shown ~= nil
		local band = shown or "Quiet"
		local color = CASE_COLORS[band] or C.TextDim
		caseChip.Text = string.upper(band)
		caseChip.TextColor3 = color
		caseChip.BackgroundColor3 = color
	end
	player:GetAttributeChangedSignal("CaseBand"):Connect(showCase)
	showCase()

	activeCard = Theme.new("Frame", {
		Name = "ActiveJob",
		Visible = false,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -28, 0, 62),
		Position = UDim2.fromOffset(14, 60),
		Parent = page,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.caption("Current job", { Size = UDim2.new(1, 0, 0, 12), Parent = activeCard })
	activeTitle = Theme.label({ Font = F.Bold, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 14), Parent = activeCard })
	activeBody = Theme.label({ TextSize = 12, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 32), Parent = activeCard })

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

	-- the list sits below the active-job card while there is one
	activeCard:GetPropertyChangedSignal("Visible"):Connect(function()
		local top = if activeCard.Visible then 132 else 62
		list.Position = UDim2.fromOffset(14, top)
		list.Size = UDim2.new(1, -20, 1, -top)
	end)
end

-- The home screen: a grid of app icons, each a coloured tile with its glyph and its name.
local HOME_APPS = {
	{ id = "contracts", name = "Contracts", color = Color3.fromRGB(220, 150, 40) },
	{ id = "market", name = "Market", color = Color3.fromRGB(120, 86, 200) },
	{ id = "bank", name = "Bank", color = Color3.fromRGB(46, 150, 96) },
	{ id = "insider", name = "Inside", color = Color3.fromRGB(70, 110, 210) },
	{ id = "gps", name = "GPS", color = Color3.fromRGB(214, 70, 70) },
	{ id = "settings", name = "Settings", color = Color3.fromRGB(110, 116, 130) },
}

local function buildHome(page: Frame)
	local grid = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -36, 1, -24),
		Position = UDim2.fromOffset(18, 18),
		Parent = page,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(62, 80),
		CellPadding = UDim2.fromOffset(8, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = grid,
	})
	for i, app in HOME_APPS do
		local cell = Theme.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			LayoutOrder = i,
			Parent = grid,
		})
		local tile = Theme.new("Frame", {
			BackgroundColor3 = app.color,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(52, 52),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 2),
			Parent = cell,
		}, { Theme.corner(14) })
		local holder = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(20, 18),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = tile,
		}, { Theme.new("UIScale", { Scale = 1.5 }) })
		for _, shape in drawAppIcon(holder, app.id) do
			shape.BackgroundColor3 = Color3.new(1, 1, 1)
			local ring = shape:FindFirstChildOfClass("UIStroke")
			if ring then
				ring.Color = Color3.new(1, 1, 1)
			end
		end
		Theme.label({
			Text = app.name,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 14),
			Position = UDim2.fromOffset(0, 58),
			Parent = cell,
		})
		cell.Activated:Connect(function()
			PhoneController.showApp(app.id)
		end)
	end
end

-- Shows the player's settings: the wallpaper on the screen, the case on the body, the ringer.
local function applySettings(settings: PhoneStyles.Settings)
	local wallpaper = PhoneStyles.Wallpapers[settings.wallpaper] or PhoneStyles.Wallpapers[1]
	local case = PhoneStyles.Cases[settings.case] or PhoneStyles.Cases[1]
	screenGradient.Color = ColorSequence.new(wallpaper.top, wallpaper.bottom)
	phone.BackgroundColor3 = case.body
	deviceEdge.Color = case.edge
	for _, key in sideKeys do
		key.BackgroundColor3 = case.edge
	end
	ringtoneOn = settings.ringtone
end

function PhoneController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "Phone",
		ResetOnSpawn = false,
		-- Sibling keeps the GPS map's layers inside its CanvasGroup (Global lets them escape it)
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- the phone button, bottom right
	local button = Theme.new("TextButton", {
		Name = "PhoneButton",
		Text = "",
		AutoButtonColor = true,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = Theme.PanelTransparency,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(140, 48),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Parent = gui,
	}, { Theme.corner(), Theme.stroke() })
	Theme.label({ Text = "Phone", Font = F.Bold, Size = UDim2.new(1, -56, 1, 0), Position = UDim2.fromOffset(16, 0), Parent = button })
	local key = Theme.new("Frame", {
		BackgroundColor3 = C.PanelRaised,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(28, 28),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Parent = button,
	}, { Theme.corner(6), Theme.stroke(0.8) })
	Theme.label({ Text = "P", Font = F.Mono, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = key })
	button.Activated:Connect(PhoneController.toggle)

	-- the device: a yellow body with a slim bezel around the screen
	phone = Theme.new("Frame", {
		Name = "Device",
		Visible = false,
		BackgroundColor3 = P.Body,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(PHONE_SIZE.X, PHONE_SIZE.Y),
		AnchorPoint = Vector2.new(1, 1),
		Position = CLOSED_POSITION,
		Parent = gui,
	}, { Theme.corner(32), Theme.padding(6) })
	deviceEdge = Theme.new("UIStroke", { Color = P.Edge, Thickness = 2, Parent = phone })
	-- volume rocker and power key on the frame's edges
	for _, key in { { -10, 98, 40 }, { -10, 146, 40 }, { PHONE_SIZE.X - 4, 116, 56 } } do
		table.insert(sideKeys, Theme.new("Frame", {
			BackgroundColor3 = P.Edge,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(2, key[3]),
			Position = UDim2.fromOffset(key[1], key[2]),
			Parent = phone,
		}, { Theme.corner(1) }))
	end
	-- shrink to fit short screens (the phone button and a margin stay visible)
	fit = Theme.new("UIScale", { Parent = phone })
	local function rescale()
		local camera = workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else 800
		fit.Scale = math.clamp((height - 110) / PHONE_SIZE.Y, 0.6, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
	local screen = Theme.new("Frame", {
		Name = "Screen",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Parent = phone,
	})
	Theme.corner(27).Parent = screen
	screenGradient = Theme.new("UIGradient", { Color = ColorSequence.new(P.ScreenTop, P.Screen), Rotation = 90, Parent = screen })
	buildStatusBar(screen)

	-- app pages fill the space between the status bar and the home bar
	local function page(name: string): Frame
		return Theme.new("Frame", {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -50),
			Position = UDim2.fromOffset(0, 30),
			Visible = false,
			Parent = screen,
		})
	end
	pages.home = page("Home")
	pages.contracts = page("Contracts")
	pages.market = page("Market")
	pages.bank = page("Bank")
	pages.insider = page("Insider")
	pages.settings = page("Settings")
	pages.gps = Theme.new("Frame", {
		Name = "Gps",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 1, -56),
		Position = UDim2.fromOffset(10, 32),
		Visible = false,
		Parent = screen,
	})
	buildHome(pages.home)
	buildContracts(pages.contracts)
	MarketApp.build(pages.market)
	BankApp.build(pages.bank)
	InsiderApp.build(pages.insider)
	SettingsApp.build(pages.settings, applySettings)
	GpsApp.build(pages.gps)
	-- the player's saved look, once the server has it
	task.spawn(function()
		local ok, settings = pcall(function()
			return Remotes.func("GetPhoneSettings"):InvokeServer()
		end)
		if ok and typeof(settings) == "table" then
			SettingsApp.set(settings :: any)
			applySettings(settings :: any)
		end
	end)

	PhoneController.showApp("home")

	-- the home bar: back to the home screen from an app, and away from the home screen. Its hit
	-- area is taller than the bar itself so it's easy to tap.
	local homeHit = Theme.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(140, 18),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		ZIndex = 5,
		Parent = screen,
	})
	Theme.new("Frame", {
		BackgroundColor3 = C.Text,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(104, 4),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Parent = homeHit,
	}, { Theme.corner(2) })
	homeHit.Activated:Connect(function()
		if currentApp == "home" then
			PhoneController.close()
		else
			PhoneController.showApp("home")
		end
	end)

	-- notifications drop in over whatever app is showing, below the status bar
	notices = Theme.new("Frame", {
		Name = "Notices",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(8, 30),
		ZIndex = 10,
		Parent = screen,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = notices })
	HudController.setNotifier(PhoneController.notify)

	-- the GPS redraws every frame while it's showing
	RunService.RenderStepped:Connect(function(dt)
		if isOpen and currentApp == "gps" then
			GpsApp.update(dt)
		end
	end)

	-- the clock follows the in-game time of day; the contracts page stays current
	local tick = 0
	RunService.Heartbeat:Connect(function(dt)
		tick += dt
		if tick < 0.5 or not isOpen then
			return
		end
		tick = 0
		local minutes = math.floor(Lighting.ClockTime * 60) % (24 * 60)
		clockLabel.Text = string.format("%02d:%02d", minutes // 60, minutes % 60)
		if currentApp == "contracts" then
			refreshActiveCard()
			-- the board turns over every Config.Jobs.RefreshSeconds; don't let an open phone go stale
			if os.clock() - lastReload > 20 then
				task.spawn(reload)
			end
		elseif currentApp == "market" then
			MarketApp.update(0.5)
		elseif currentApp == "bank" then
			BankApp.update(0.5)
		elseif currentApp == "insider" then
			InsiderApp.update(0.5)
		end
	end)

	-- the teller's prompt at the bank opens the Bank app
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
		local parent = prompt.Parent
		if parent and CollectionService:HasTag(parent, Config.Tags.Bank) then
			PhoneController.open("bank")
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.P then
			PhoneController.toggle()
		elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
			PhoneController.close()
		end
	end)

	contractUpdated.OnClientEvent:Connect(onContractUpdated)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return PhoneController
