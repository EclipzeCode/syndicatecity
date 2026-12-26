--!strict
-- The burner phone. It opens on a home screen of app icons; tap one to open it, and the home bar
-- at the bottom goes back to the home screen (or puts the phone away from there). The apps:
-- Contracts (jobs from the server, accept one, the job in progress), Market (UI.MarketApp: the
-- black market and the fence), Bank (UI.BankApp: deposits), Inside (UI.InsiderApp: a bent cop on
-- your payroll), Ranks (UI.RanksApp: your rank, what to do next, and everyone here), GPS (UI.GpsApp: map, route and directions to the job's pickup or dropoff, speed
-- limit) and Settings (UI.SettingsApp: wallpaper, case color, ringtone). Open with the Phone
-- button or P; getting into a car opens the GPS, and the bank teller's prompt opens Bank. Every game
-- notification (contract updates, police, busts) pops up on the phone: at the top of its screen
-- while it's open, or with the phone peeking up from the bottom of the screen while it's away.
-- The phone is the main navigation; the one world marker is a plane drop's zone, drawn only
-- for its pilot while they're flying (UI.DropZoneMarker).
--
-- It's dressed like a modern smartphone: a case round a thin black bezel, an island at the top of
-- the screen, a status bar that turns dark over a light wallpaper, a home screen with a wallet
-- widget (cash and bank, rolling to each new amount) over one grid of named app icons (v0.6:
-- drawn from shapes, UI.PhoneIcons), and apps on their own black background with a Home button
-- where the clock was. Small animations: apps open with a quick zoom from their icon's size, the
-- home screen settles back when you return to it, icons dip when pressed.
-- v0.6: the Map icon (and M) opens the full-screen map (UI.FullMap), and a pin in the world
-- marks where the GPS is going (UI.WaypointPin, switchable in Settings).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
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
local CrewApp = require(script.Parent.Parent.UI.CrewApp)
local HideoutApp = require(script.Parent.Parent.UI.HideoutApp)
local OutfitApp = require(script.Parent.Parent.UI.OutfitApp)
local AdminApp = require(script.Parent.Parent.UI.AdminApp)
local RanksApp = require(script.Parent.Parent.UI.RanksApp)
local FeatsApp = require(script.Parent.Parent.UI.FeatsApp)
local TalesApp = require(script.Parent.Parent.UI.TalesApp)
local StreetApp = require(script.Parent.Parent.UI.StreetApp)
local HangoutApp = require(script.Parent.Parent.UI.HangoutApp)
local EmoteController = require(script.Parent.EmoteController)
local PhotoController = require(script.Parent.PhotoController)
local RivalsApp = require(script.Parent.Parent.UI.RivalsApp)
local DropZoneMarker = require(script.Parent.Parent.UI.DropZoneMarker)
local BoatRoute = require(script.Parent.Parent.UI.BoatRoute)
local SettingsApp = require(script.Parent.Parent.UI.SettingsApp)
local PhoneIcons = require(script.Parent.Parent.UI.PhoneIcons)
local PartnerRow = require(script.Parent.Parent.UI.PartnerRow)
local FullMap = require(script.Parent.Parent.UI.FullMap)
local WaypointPin = require(script.Parent.Parent.UI.WaypointPin)
local SpeedController = require(script.Parent.SpeedController)
local TipCard = require(script.Parent.Parent.UI.TipCard)
local PhoneStyles = require(ReplicatedStorage.Shared.PhoneStyles)
local Bests = require(ReplicatedStorage.Shared.Bests)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local getContracts = Remotes.func("GetContracts")
local getGrudges = Remotes.func("GetGrudges")
local settleBounty = Remotes.func("SettleBounty")
local acceptContract = Remotes.func("AcceptContract")
local cancelContract = Remotes.func("CancelContract")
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
-- v0.6 back to the home screen, in the status bar where the clock is while an app is open
local backButton: TextButton
local activeCard: Frame
local activeTitle: TextLabel
local activeBody: TextLabel
local cancelButton: TextButton
-- waiting for the second tap, and the job it's about (its id, stage and whose it is)
local cancelAsking = false
local cancelAbout: string? = nil
local isOpen = false
local fit: UIScale
local notices: Frame
local noticeOrder = 0
local liveNotices = 0
local peeking = false
-- covers the phone while it peeks up with a notification, so tapping it opens the phone
local peekTap: TextButton
-- opens the app the newest notification is about, if it names one (and clears the notification):
-- what tapping the peeking phone does
local followLink: (() -> ())? = nil
-- the controls the guided first job points at (PhoneController.controls)
local phoneButton: TextButton
local contractsIcon: TextButton
local acceptButton: TextButton? = nil

-- the job the player is on, if any, how far along it is, and the code the pickup contact wants
local activeContract: Types.Contract? = nil
local activeStage: string? = nil
local activePasscode: string? = nil
-- who to hand the cargo to at the dropoff (v0.4 code words)
local activeCollector: string? = nil
-- whose job it is, when the player is only riding along on it (PartnerService)
local activeHost: string? = nil
-- a boat or plane job whose vehicle the player still has to fetch: where from (the marina or
-- airstrip the GPS sends them to first)
local fetchVehicle: { vehicle: string, place: string, position: Vector3 }? = nil

-- tier label colors on contract cards
local TIER_COLORS: { [string]: Color3 } = {
	Routine = C.Cash,
	Standard = C.Dropoff,
	["High-value"] = C.Danger,
}

-- the case-file chip's color for each band (Config.Evidence.Bands)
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

-- v0.4 job sizes: how each kind reads on a contract card, and what the route time means
local KIND_TEXT: { [string]: { label: string, travel: string, color: Color3 } } = {
	backpack = { label = "BACKPACK", travel = "drive", color = C.Cash },
	car = { label = "CAR", travel = "drive", color = C.Text },
	van = { label = "VAN", travel = "drive", color = C.Dropoff },
	boat = { label = "BOAT", travel = "by boat", color = Color3.fromRGB(80, 190, 230) },
	plane = { label = "PLANE DROP", travel = "flight", color = C.Wanted },
}

-- the Fixer's cut of a brokered job (Config.Crew.Perks)
local BROKER_CUT = 0.15
for _, perk in Config.Crew.Perks do
	if perk.Id == "fixer" then
		BROKER_CUT = (perk :: any).Cut
	end
end
local brokerContract = Remotes.func("BrokerContract")

local function rankName(rankId: string?): string
	for _, rank in Config.Progression.Ranks do
		if rank.Id == rankId then
			return rank.Name
		end
	end
	return rankId or "?"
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

-- The vehicle a contract's cargo has to go in, when it comes from an office (boat and plane jobs).
local PAD_VEHICLES: { [string]: { vehicle: string, place: string } } = {
	boat = { vehicle = "Boat", place = "marina" },
	plane = { vehicle = "Plane", place = "airstrip" },
}

-- Whether the player is sitting in a vehicle of `vehicleType` (in `seat`, if given).
local function seatedIn(vehicleType: string, seat: Instance?): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	seat = seat or (humanoid and humanoid.SeatPart)
	local model = seat and seat:FindFirstAncestorWhichIsA("Model")
	while model do
		if model:GetAttribute("VehicleType") == vehicleType then
			return true
		end
		model = model.Parent and model.Parent:FindFirstAncestorWhichIsA("Model") or nil
	end
	return false
end

-- The GPS place of `kind` ("marina", "airstrip") nearest `position`.
local function nearestPlace(kind: string, position: Vector3?): (string?, Vector3?)
	local places = ReplicatedStorage:FindFirstChild("GpsPlaces")
	local bestName, bestAt, bestDistance = nil, nil, math.huge
	for _, place in if places then places:GetChildren() else {} do
		if place:IsA("Vector3Value") and place:GetAttribute("Kind") == kind then
			local distance = if position then (place.Value - position).Magnitude else 0
			if distance < bestDistance then
				bestName, bestAt, bestDistance = place.Name, place.Value, distance
			end
		end
	end
	return bestName, bestAt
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

-- distance labels on the contract cards, kept current as the player moves (see init)
local liveDistances: { { label: TextLabel, position: Vector3 } } = {}

local function clearList()
	table.clear(liveDistances)
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local reload: () -> ()

-- A pickup or delivery line on a card. Long place names wrap onto a second line. Returns the
-- distance label.
local function routeRow(parent: Instance, order: number, color: Color3, verb: string, name: string, distance: string): TextLabel
	local row = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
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
		TextTruncate = Enum.TextTruncate.None,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -70, 0, 18),
		Position = UDim2.fromOffset(16, 0),
		Parent = row,
	})
	return Theme.label({
		Text = distance,
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 60, 0, 18),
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

	local head = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = card,
	})
	-- who it's for, in their color
	Theme.new("Frame", {
		BackgroundColor3 = contract.syndicateColor or C.TextDim,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.fromOffset(0, 8),
		Parent = head,
	}, { Theme.corner(4) })
	Theme.caption(contract.syndicate, {
		Size = UDim2.new(1, -106, 0, 24),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(14, 0),
		TextTruncate = Enum.TextTruncate.None,
		TextWrapped = true,
		Parent = head,
	})
	Theme.label({
		Text = payText(contract),
		Font = F.Bold,
		TextSize = 19,
		TextColor3 = C.Cash,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 90, 0, 24),
		Position = UDim2.new(1, -90, 0, 0),
		Parent = head,
	})
	if contract.tier then
		local tierColor = TIER_COLORS[contract.tier] or C.TextDim
		local kind = KIND_TEXT[contract.kind or "car"] or KIND_TEXT.car
		local drive = if contract.routeSeconds then ` · ~{contract.routeSeconds}s {kind.travel}` else ""
		local units = if contract.units then `{contract.units}× ` else ""
		Theme.label({
			Text = `<font color="#{kind.color:ToHex()}">{kind.label}</font> · <font color="#{tierColor:ToHex()}">{string.upper(contract.tier)}</font>  {units}{contract.cargo or "Cargo"}{drive}`,
			RichText = true,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextTruncate = Enum.TextTruncate.None,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 14),
			LayoutOrder = 2,
			Parent = card,
		})
	end
	if contract.outfit then
		Theme.label({
			Text = if contract.outfit == "member" then `<b>YOUR SYNDICATE'S LOAD</b>` elseif contract.rating then `Driver wanted · {contract.rating}` else "Driver wanted · nobody's said how they pay",
			RichText = true,
			TextSize = 12,
			TextColor3 = if contract.outfit == "member" then contract.syndicateColor or C.Text else C.TextDim,
			TextTruncate = Enum.TextTruncate.None,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 14),
			LayoutOrder = 2,
			Parent = card,
		})
	end
	if contract.crackdown then
		Theme.label({
			Text = `<font color="#{C.Police:ToHex()}"><b>CRACKDOWN</b></font>  <font color="#{C.Cash:ToHex()}">+{math.round(contract.crackdown * 100)}% pay</font>`,
			RichText = true,
			TextSize = 12,
			TextColor3 = C.TextDim,
			Size = UDim2.new(1, 0, 0, 14),
			LayoutOrder = 2,
			Parent = card,
		})
	end
	if contract.highRisk then
		Theme.label({
			Text = `<font color="#{C.Danger:ToHex()}"><b>HIGH RISK</b></font>  <font color="#{C.Cash:ToHex()}">+{math.round((Config.Pvp.HighRisk.PayScale - 1) * 100)}% pay</font> · other players can rob you`,
			RichText = true,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextTruncate = Enum.TextTruncate.None,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 14),
			LayoutOrder = 2,
			Parent = card,
		})
	end
	-- what the cargo's rule means, and the time to beat
	local trait = RunRules.get(contract.trait)
	local beat = if contract.targetSeconds and not contract.starter and Config.Runs.Bonuses
		then `Bonuses: under {RunRules.clock(contract.targetSeconds)}{if RunRules.isDriven(contract.kind) then ", no crashes" else ""}, never followed (+{math.round(Config.Runs.BonusShares.unseen * 100)}%)`
		else nil
	if trait or beat then
		local rule = if trait then `<font color="#{trait.Color:ToHex()}"><b>{string.upper(trait.Name)}</b></font>  {trait.Rule}` else nil
		Theme.label({
			Text = if rule and beat then `{rule}\n{beat}` else rule or beat or "",
			RichText = true,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextTruncate = Enum.TextTruncate.None,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 14),
			LayoutOrder = 3,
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
		LayoutOrder = 4,
		Parent = card,
	})
	local pickupDistance = routeRow(card, 5, C.Pickup, "Pick up", contract.pickupName, distanceTo(pickup))
	if pickup then
		table.insert(liveDistances, { label = pickupDistance, position = pickup })
	end
	local route = if pickup and dropoff then Theme.distance((dropoff - pickup).Magnitude) else ""
	routeRow(card, 6, C.Dropoff, "Deliver", contract.dropoffName, route)

	local locked = contract.locked == true
	local busy = activeContract ~= nil or locked
	local accept = Theme.button({
		LayoutOrder = 7,
		Text = if contract.blocked == "banned"
			then "They won't work with you any more"
			elseif contract.blocked == "bounty" then "Pay off their bounty first"
			elseif contract.needsRank then `Needs {rankName(contract.rank)} rank\nYou're a {rankName(player:GetAttribute("Rank") :: string?)}`
			elseif locked
			then `Needs {contract.minReputation or 0} rep with them\nYou have {reputationWith(contract.syndicateId)}`
			elseif busy then "Finish your current job first"
			else "Accept",
		-- locked reasons wrap onto two lines rather than running out of the button
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextSize = if busy then 13 else 14,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = if busy then P.Hairline else P.Accent,
		TextColor3 = if busy then C.TextDim else P.OnAccent,
		AutoButtonColor = not busy,
		Active = not busy,
		Parent = card,
	})
	Theme.new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = accept })
	if contract.starter then
		acceptButton = accept
	end
	-- v0.4 M5 Fixer: hand the job to a crew for a cut instead of running it
	local perks = string.split((player:GetAttribute("Perks") :: string?) or "", ",")
	if table.find(perks, "fixer") and not contract.blocked and not contract.outfit then
		local cut = math.floor(BROKER_CUT * 100 + 0.5)
		local brokerButton = Theme.button({
			LayoutOrder = 8,
			Text = `Broker it to a crew for {cut}%`,
			TextSize = 13,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundColor3 = P.Card,
			TextColor3 = P.Accent,
			Parent = card,
		})
		Theme.new("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), Parent = brokerButton })
		brokerButton.Activated:Connect(function()
			brokerButton.Text = "Making calls…"
			local ok, result, text = pcall(function()
				return brokerContract:InvokeServer(contract.id)
			end)
			reload()
			if ok and result then
				HudController.notify("cash", "Brokered", text or "A crew's on it.", 6)
			else
				statusLabel.Text = if ok then (text or "Couldn't broker that") else "No signal. Try again."
				statusLabel.TextColor3 = C.Danger
			end
		end)
	end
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

-- The card's button drops the job, or leaves it when it's someone else's (they carry on). It asks
-- once more before it does; with the cargo on board, dropping it costs reputation.
local function showCancel(asking: boolean)
	cancelAsking = asking
	if asking then
		cancelButton.Text = if activeHost then "Leave? Tap again" elseif activeStage == "pickedUp" then "Lose cargo? Tap again" else "Tap to confirm"
		cancelButton.Size = UDim2.fromOffset(if activeHost then 104 elseif activeStage == "pickedUp" then 124 else 90, 18)
	else
		cancelButton.Text = if activeHost then "Leave job" else "Cancel"
		cancelButton.Size = UDim2.fromOffset(if activeHost then 74 else 62, 18)
	end
	cancelButton.BackgroundTransparency = if asking then 0.6 else 0.85
end

local function refreshActiveCard()
	local contract = activeContract
	activeCard.Visible = contract ~= nil
	PartnerRow.setOwn(contract ~= nil and activeHost == nil, activeHost ~= nil)
	if not contract then
		return
	end
	-- (this runs every second while the phone's open: it mustn't take back the first tap)
	local about = `{contract.id} {activeStage} {activeHost}`
	if cancelAbout ~= about then
		cancelAbout = about
		showCancel(false)
	end
	if activeHost then
		local loaded = activeStage == "pickedUp"
		local place = if loaded then contract.dropoffName else contract.pickupName
		local say = if not activePasscode then "" elseif loaded then `{if activeCollector then `{activeCollector} · ` else ""}word "{activePasscode}" · ` else `Code: {activePasscode} · `
		activeTitle.Text = if loaded then `Deliver to {place}` else `Pick up at {place}`
		activeBody.Text = `{say}Riding with {activeHost} · {distanceTo(pointPosition(place, if loaded then Config.Tags.Dropoff else Config.Tags.Pickup))} away · stay close to be paid`
		activeTitle.TextColor3 = if loaded then C.Dropoff else C.Pickup
		return
	end
	local fetch = fetchVehicle
	if activeStage == "accepted" and fetch then
		activeTitle.Text = `Get a {string.lower(fetch.vehicle)} at {fetch.place}`
		activeBody.Text = `{distanceTo(fetch.position)} away · then meet the contact at {contract.pickupName}`
		activeTitle.TextColor3 = C.Pickup
	elseif activeStage == "pickedUp" then
		activeTitle.Text = `Deliver to {contract.dropoffName}`
		local who = if activeCollector then `Hand it to {activeCollector} · ` else ""
		local word = if activePasscode then `word "{activePasscode}" · ` else ""
		activeBody.Text = `{who}{word}{distanceTo(pointPosition(contract.dropoffName, Config.Tags.Dropoff))} away`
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

-- what each step of a syndicate's grudge looks like on the phone (v0.4)
local GRUDGE_TEXT: { [string]: string } = {
	warning = "Warned you. They counted.",
	fine = "Fined you. It comes out of your payouts.",
	squad = "Sending a crew after you.",
	bounty = "There's a bounty on you.",
	banned = "Done with you for good.",
}

-- A syndicate that holds something against the player, at the top of the list: how bad it is,
-- and a button to pay off a bounty.
local function grudgeCard(view: Types.GrudgeView, order: number)
	local card = Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = C.Danger:Lerp(P.Card, 0.82),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = card })
	local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = card })
	Theme.new("Frame", {
		BackgroundColor3 = view.color,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.fromOffset(0, 5),
		Parent = head,
	}, { Theme.corner(4) })
	Theme.caption(view.syndicate, { Size = UDim2.new(1, -14, 1, 0), Position = UDim2.fromOffset(14, 0), TextColor3 = C.Danger, Parent = head })
	local stage = if view.banned then "banned" elseif view.bounty > 0 then "bounty" else view.stage
	local text = GRUDGE_TEXT[stage] or ""
	if view.hunting then
		text ..= " Their car is out looking for you."
	end
	Theme.label({
		Text = text,
		TextSize = 12,
		TextColor3 = C.Text,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 2,
		Parent = card,
	})
	if view.bounty > 0 then
		local pay = Theme.button({
			LayoutOrder = 3,
			Text = `Pay off the {Theme.money(view.bounty)} bounty`,
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundColor3 = P.Accent,
			TextColor3 = P.OnAccent,
			Parent = card,
		})
		pay.Activated:Connect(function()
			pay.Text = "Paying…"
			local ok, err = settleBounty:InvokeServer(view.syndicateId)
			reload()
			if not ok then
				statusLabel.Text = err or "Couldn't pay it off"
				statusLabel.TextColor3 = C.Danger
			end
		end)
	end
end

local function render(contracts: { Types.Contract }, grudges: { Types.GrudgeView }?)
	clearList()
	for i, view in grudges or {} do
		grudgeCard(view, -100 + i)
	end
	refreshActiveCard()
	statusLabel.TextColor3 = C.TextDim
	-- the jobs you can take first, the ones you're still working toward after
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
	local lockedText = if lockedCount > 0 then ` · {lockedCount} locked` else ""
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
	local _, grudges = pcall(function()
		return getGrudges:InvokeServer()
	end)
	if ok then
		render(contracts :: { Types.Contract }, if typeof(grudges) == "table" then grudges else nil)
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
-- the parts the Settings app recolors, and whether the phone rings
local screenGradient: UIGradient
local deviceEdge: UIStroke
local sideKeys: { Frame } = {}
local ringtoneOn = true
-- set when getting into a car opened the GPS, so getting out can put the phone away again
local autoOpened = false
-- the black behind every app (the wallpaper only shows on the home screen), and what's drawn in
-- the wallpaper's contrast color: the status bar, the home screen's labels, the home bar
local appBackground: Frame
local wallpaperLight = true
local chrome: { GuiObject } = {}
local chromeStrokes: { UIStroke } = {}
local homeLabels: { TextLabel } = {}
local homeBar: Frame
local widget: TextButton
local widgetTexts: { TextLabel } = {}

-- Text and icons on top of the screen: dark over a light wallpaper on the home screen, white
-- everywhere else.
local function paintChrome()
	local onWallpaper = currentApp == "home" and wallpaperLight
	local ink = if onWallpaper then Color3.fromRGB(16, 16, 18) else Color3.new(1, 1, 1)
	for _, item in chrome do
		if item:IsA("TextLabel") then
			item.TextColor3 = ink
		else
			item.BackgroundColor3 = ink
		end
	end
	for _, stroke in chromeStrokes do
		stroke.Color = ink
	end
	if homeBar then
		homeBar.BackgroundColor3 = ink
	end
	if backButton then
		backButton.Visible = currentApp ~= "home"
		clockLabel.Visible = currentApp == "home"
	end
	for _, label in homeLabels do
		label.TextColor3 = if wallpaperLight then Color3.fromRGB(28, 28, 30) else Color3.new(1, 1, 1)
	end
	-- the widget is frosted glass: light over a light wallpaper, dark over a dark one
	widget.BackgroundColor3 = if wallpaperLight then Color3.new(1, 1, 1) else Color3.fromRGB(40, 40, 44)
	widget.BackgroundTransparency = if wallpaperLight then 0.2 else 0.25
	for _, label in widgetTexts do
		label.TextColor3 = if wallpaperLight then Color3.fromRGB(28, 28, 30) else Color3.new(1, 1, 1)
	end
end

local APP_IN = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

-- Shows an app ("home" for the home screen): an app grows into place over the black background
-- as it opens; the home screen settles back from a little bigger when you return to it.
function PhoneController.showApp(name: string)
	local previous = currentApp
	currentApp = name
	for appName, page in pages do
		page.Visible = appName == name
	end
	appBackground.Visible = name ~= "home"
	paintChrome()
	local page = pages[name]
	local scale = page and page:FindFirstChildOfClass("UIScale")
	if scale and isOpen and previous ~= name then
		scale.Scale = if name == "home" then 1.06 else 0.9
		TweenService:Create(scale, APP_IN, { Scale = 1 }):Play()
		if name ~= "home" then
			appBackground.BackgroundTransparency = 0.6
			TweenService:Create(appBackground, APP_IN, { BackgroundTransparency = 0 }):Play()
		end
	elseif scale then
		scale.Scale = 1
		appBackground.BackgroundTransparency = 0
	end
	if name == "contracts" and isOpen then
		task.spawn(reload)
	elseif name == "market" and isOpen then
		MarketApp.shown()
	elseif name == "bank" and isOpen then
		BankApp.shown()
	elseif name == "insider" and isOpen then
		InsiderApp.shown()
	elseif name == "crew" and isOpen then
		CrewApp.shown()
	elseif name == "hideouts" and isOpen then
		HideoutApp.shown()
	elseif name == "outfit" and isOpen then
		OutfitApp.shown()
	elseif name == "ranks" and isOpen then
		RanksApp.shown()
	elseif name == "rivals" and isOpen then
		RivalsApp.shown()
	elseif name == "feats" and isOpen then
		FeatsApp.shown()
	elseif name == "tales" and isOpen then
		TalesApp.shown()
	elseif name == "hangout" and isOpen then
		HangoutApp.shown()
	elseif name == "street" and isOpen then
		StreetApp.shown()
	elseif name == "admin" and isOpen then
		AdminApp.shown()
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
	-- (how much of the screen it takes, for a touch screen's driving buttons: UI/Dash)
	player:SetAttribute("PhoneWidth", PHONE_SIZE.X * fit.Scale + 16)
	peeking = false
	peekTap.Visible = false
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
	elseif currentApp == "crew" then
		CrewApp.shown()
	elseif currentApp == "hideouts" then
		HideoutApp.shown()
	elseif currentApp == "outfit" then
		OutfitApp.shown()
	elseif currentApp == "ranks" then
		RanksApp.shown()
	elseif currentApp == "rivals" then
		RivalsApp.shown()
	elseif currentApp == "feats" then
		FeatsApp.shown()
	elseif currentApp == "tales" then
		TalesApp.shown()
	elseif currentApp == "hangout" then
		HangoutApp.shown()
	elseif currentApp == "street" then
		StreetApp.shown()
	elseif currentApp == "admin" then
		AdminApp.shown()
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
	player:SetAttribute("PhoneWidth", nil)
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
	peekTap.Visible = true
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
	peekTap.Visible = false
	if not isOpen then
		slideAway()
	end
end

-- the ringer, once per burst of notices
local RING_GAP = 0.6
local lastRing = 0

-- A notification card at the top of the phone screen; leaves after `seconds`. `big` shows the
-- title large, for the moments that matter (BUSTED, WANTED, +$1,200). The phone rings for it.
-- `link` is an app it can open when tapped.
function PhoneController.notify(kind: string, title: string, body: string?, seconds: number?, big: boolean?, link: { app: string, name: string }?)
	local now = os.clock()
	if now - lastRing > RING_GAP and ringtoneOn then
		lastRing = now
		Sounds.play("PhoneRing", SoundService, if big then 1.2 else 1)
	end
	local style = Theme.Notices[kind] or Theme.Notices.info
	noticeOrder += 1
	followLink = nil
	liveNotices += 1
	local hasBody = body ~= nil and body ~= ""
	-- the card is as tall as its text: nothing is cut off with "..."
	local laidOut = if fit and fit.Scale > 0 then notices.AbsoluteSize.X / fit.Scale else 0
	local textWidth = (if laidOut > 40 then laidOut else PHONE_SIZE.X - 32) - 56
	local titleSize = if big then 20 else 14
	local titleHeight = math.max(if big then 26 else 18, TextService:GetTextSize(title, titleSize, F.Bold, Vector2.new(textWidth, 10000)).Y)
	local bodyHeight = if hasBody then TextService:GetTextSize(body :: string, 12, F.Body, Vector2.new(textWidth, 10000)).Y + 2 else 0
	local titleTop = if big then 11 else 15
	local height = math.max(if big then 50 else 44, titleTop + titleHeight + (if hasBody then 3 + bodyHeight else 0) + (if link then 20 else 0) + 11)
	-- long messages stay up long enough to read
	local letters = utf8.len(title .. (body or "")) or 0
	seconds = math.max(seconds or 4, math.min(16, 2 + letters * 0.06))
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
		TextSize = titleSize,
		TextColor3 = C.Text,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -56, 0, titleHeight),
		Position = UDim2.fromOffset(46, titleTop),
		Parent = card,
	})
	if hasBody then
		Theme.label({
			Text = body,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -56, 0, bodyHeight),
			Position = UDim2.fromOffset(46, titleTop + titleHeight + 3),
			Parent = card,
		})
	end
	if link then
		Theme.label({
			Text = `Tap to open {link.name}`,
			Font = F.Bold,
			TextSize = 12,
			TextColor3 = P.Accent,
			Size = UDim2.new(1, -56, 0, 14),
			Position = UDim2.new(0, 46, 1, -25),
			Parent = card,
		})
		local function follow()
			followLink = nil
			card:Destroy()
			PhoneController.open(link.app)
		end
		followLink = follow
		-- (with the phone open; while it only peeks, peekTap covers the whole of it)
		Theme.new("TextButton", {
			Name = "Link",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 5,
			Parent = card,
		}).Activated:Connect(follow)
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

-- What the guided first job needs to point at (GuideController): whether the phone is open, on
-- which app, and the control that gets to each place.
function PhoneController.controls(): {
	open: boolean,
	app: string,
	device: GuiObject,
	phone: GuiObject,
	contracts: GuiObject,
	home: GuiObject,
	accept: GuiObject?,
}
	local accept = acceptButton
	return {
		open = isOpen,
		app = currentApp,
		device = phone,
		phone = if peeking then phone else phoneButton,
		contracts = contractsIcon,
		home = backButton,
		accept = if accept and accept.Parent then accept else nil,
	}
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

local UNPAID_TEXT = {
	away = "You weren't there for the handover, so there's no pay.",
	ride = "You weren't along for enough of the trip to be paid.",
	limit = "You've had all the partner pay you can get this hour.",
}

-- News about a job the player is riding along on (PartnerService): the same objective and GPS as
-- the host's. They can do the talking at either end too, when the details have the word to say.
local function onPartnerJob(status: Types.JobStatus, contract: Types.Contract, details: Types.ContractDetails)
	local host = details.host or "them"
	activePasscode, activeCollector = details.passcode, details.collector
	local code = if activePasscode then ` · code "{activePasscode}"` else ""
	local who = if activePasscode and activeCollector then ` · hand it to {activeCollector} only` else ""
	if status == "accepted" then
		activeContract, activeStage, activeHost = contract, "accepted", host
		HudController.setObjective(`Ride with {host} to {contract.pickupName}{code}`, "pickup")
		GpsApp.setDestination(pointPosition(contract.pickupName, Config.Tags.Pickup), contract.pickupName, C.Pickup)
		HudController.notify("pickup", `On a job with {host}`, if activePasscode
			then `Either of you can talk to the contact{code}. Stay together to {contract.dropoffName} and you're paid on delivery.`
			else `Stay with them to {contract.dropoffName} and you're paid on delivery.`, 8)
	elseif status == "pickedUp" or status == "rerouted" then
		activeContract, activeStage, activeHost = contract, "pickedUp", host
		HudController.setObjective(`Ride with {host} to {contract.dropoffName}{who}`, "dropoff")
		GpsApp.setDestination(pointPosition(contract.dropoffName, Config.Tags.Dropoff), contract.dropoffName, C.Dropoff)
		if status == "pickedUp" then
			HudController.notify("dropoff", "Cargo loaded", `Stay with {host} to {contract.dropoffName}.`, 5)
		elseif details.buyer then
			HudController.notify("dropoff", `Sold to {details.buyer}`, `{host} is taking the load to {contract.dropoffName} instead.`, 7, true)
		else
			HudController.notify("dropoff", "Change of plan", `The drop moved to {contract.dropoffName}.`, 7, true)
		end
	else
		activeContract, activeStage, activeHost, activePasscode, activeCollector = nil, nil, nil, nil, nil
		HudController.setObjective("")
		GpsApp.setDestination(nil)
		if status == "delivered" then
			local paid = details.paid or 0
			if details.unpaid then
				HudController.notify("info", "Delivered, no pay", (UNPAID_TEXT :: any)[details.unpaid] or "", 7, true)
			else
				local street = if details.streetRep then ` · +{details.streetRep} Street Rep` else ""
				local team = if details.teamShare then ` · {math.round(details.teamShare * 100)}% more for a good team` else ""
				local what = if details.finishedBy then `You got paid after all, with {host}` else `Your cut for riding with {host}`
				HudController.notify("cash", `+{Theme.money(paid)}`, `{what}{team}{street}`, 6, true)
			end
		elseif status == "failed" then
			HudController.notify("danger", "Job failed", if details.robbedBy then `{details.robbedBy} took the cargo. It costs you nothing.` else "The cargo is gone. It costs you nothing.", 6)
		elseif status == "busted" then
			HudController.notify("police", "Cargo confiscated", `The police got {host}. It costs you nothing.`, 6)
		end
		-- ("canceled" comes with a note of its own, or the host just dropped the job)
	end
end

local function onContractUpdated(status: Types.JobStatus, contract: Types.Contract?, details: Types.ContractDetails?)
	if not contract then
		return
	end
	if details and details.host then
		onPartnerJob(status, contract, details)
		refreshActiveCard()
		if isOpen and currentApp == "contracts" then
			task.spawn(reload)
		end
		return
	end
	activeHost = nil
	if status == "accepted" then
		activeContract, activeStage = contract, "accepted"
		activePasscode = if details and typeof(details.passcode) == "string" then details.passcode else nil
		local code = if activePasscode then ` · code "{activePasscode}"` else ""
		fetchVehicle = nil
		local needs = PAD_VEHICLES[contract.kind or ""]
		local pickupAt = pointPosition(contract.pickupName, Config.Tags.Pickup)
		local place, placeAt = nil, nil
		if needs and not seatedIn(needs.vehicle) then
			place, placeAt = nearestPlace(needs.place, pickupAt)
		end
		if needs and place and placeAt then
			-- boats and planes come from their office: send them there first
			fetchVehicle = { vehicle = needs.vehicle, place = place, position = placeAt }
			local what = string.lower(needs.vehicle)
			HudController.setObjective(`Get a {what} at {place}, then meet the contact at {contract.pickupName}{code}`, "pickup")
			GpsApp.setDestination(placeAt, place, C.Pickup)
			HudController.notify("pickup", "Contract accepted", `First get a {what}: the GPS is taking you to the {place} office. Buy one or take yours out there, then meet the contact at {contract.pickupName}{code}.`, 10)
		else
			HudController.setObjective(`Meet the contact at {contract.pickupName}{code}`, "pickup")
			GpsApp.setDestination(pickupAt, contract.pickupName, C.Pickup)
			HudController.notify("pickup", "Contract accepted", `Meet the contact at {contract.pickupName}{code}`, 8)
		end
	elseif status == "pickedUp" then
		activeContract, activeStage = contract, "pickedUp"
		fetchVehicle = nil
		if details and (details.finishing or details.robbedFrom) then
			activePasscode = details.passcode
		end
		activeCollector = if details and typeof(details.collector) == "string" then details.collector else nil
		local who = if activeCollector then ` · hand it to {activeCollector} only` else ""
		HudController.setObjective(`Deliver to {contract.dropoffName}{who}`, "dropoff")
		GpsApp.setDestination(pointPosition(contract.dropoffName, Config.Tags.Dropoff), contract.dropoffName, C.Dropoff)
		DropZoneMarker.set(if contract.kind == "plane" then pointPosition(contract.dropoffName, Config.Tags.Dropoff) else nil)
		local paid = details and details.paid
		if details and details.finishing then
			-- (taken over from a host who was arrested: PartnerService has said what's going on)
			HudController.setObjective(`Finish {details.finishing}'s job: {contract.dropoffName}{who}`, "dropoff")
		elseif details and details.robbedFrom then
			HudController.notify("cash", "It's yours now", `{contract.syndicate} will pay {Theme.money(contract.payout or 0)} for {details.robbedFrom}'s load at {contract.dropoffName}{who}. They'll want it back.`, 8, true)
		elseif paid and paid > 0 then
			HudController.notify("cash", `+{Theme.money(paid)} upfront`, `Cargo loaded · deliver to {contract.dropoffName}. Lose it and you owe them.`, 6, true)
		elseif contract.kind == "plane" then
			HudController.notify("dropoff", "Cargo loaded", `Fly over {contract.dropoffName} and press G to drop it. Low and close, or it's lost.`, 8)
		elseif contract.kind == "backpack" then
			HudController.notify("dropoff", "In your backpack", `Deliver to {contract.dropoffName}{who}. Anyone else is not with us.`, 7)
		else
			HudController.notify("dropoff", "Cargo loaded", `Deliver to {contract.dropoffName}{who}. Anyone else is not with us.`, 7)
		end
		if details and details.crackdown then
			HudController.notify("cash", "Crackdown pay", `The police are all over the way there. They're adding {Theme.money(details.crackdown)}.`, 7)
		end
	elseif status == "rerouted" then
		-- a surprise on the way: the dropoff moved, or the load's been sold to a rival
		activeContract = contract
		activeCollector = if details and typeof(details.collector) == "string" then details.collector else nil
		local who = if activeCollector then ` · hand it to {activeCollector} only` else ""
		HudController.setObjective(`Deliver to {contract.dropoffName}{who}`, "dropoff")
		GpsApp.setDestination(pointPosition(contract.dropoffName, Config.Tags.Dropoff), contract.dropoffName, C.Dropoff)
		if details and details.buyer and details.betrayed then
			local owes = if details.debt then ` · you owe {details.betrayed} {Theme.money(details.debt)}` else ""
			HudController.notify("dropoff", `Sold to {details.buyer}`, `Take it to {contract.dropoffName}{who}{owes}{repText(details.reputation, details.betrayed)}`, 8, true)
		else
			local extra = details and details.extra
			local more = if extra and extra > 0 then ` They're adding {Theme.money(extra)}.` else ""
			HudController.notify("dropoff", "Change of plan", `{contract.syndicate} moved the drop to {contract.dropoffName}{who}.{more}`, 8, true)
		end
		refreshActiveCard()
	else
		activeContract, activeStage, activePasscode, activeCollector = nil, nil, nil, nil
		fetchVehicle = nil
		HudController.setObjective("")
		GpsApp.setDestination(nil)
		DropZoneMarker.set(nil)
		if status == "canceled" then
			local change = details and details.reputation
			local debt = details and details.debt
			local owes = if debt then ` You owe {contract.syndicate} {Theme.money(debt)}.` else ""
			if details and details.sting == "walked" then
				HudController.notify("cash", "You smelled a rat", `That was a police sting. {contract.syndicate} sent {Theme.money(details.paid or 0)} for not falling for it.{repText(change, contract.syndicate)}`, 8, true)
			elseif details and details.sting == "dodged" then
				HudController.notify("info", "Contract canceled", `Good call. Word is the police wrote that one, not {contract.syndicate}.`, 7)
			else
				HudController.notify("info", "Contract canceled", `You dropped the job for {contract.syndicate}.{owes}{repText(change, contract.syndicate)}`, 6)
			end
		elseif status == "delivered" then
			local change = details and details.reputation
			local paid = (details and details.paid) or 0
			local repaid = details and details.repaid
			local debtText = if repaid then ` · {Theme.money(repaid)} went to your debt` else ""
			-- v0.4 skimming: units kept back at the handover
			local skimmed = details and details.skimmed
			local skimText = if skimmed then ` · kept {skimmed}× {contract.cargo or "cargo"} for the fence` else ""
			-- v0.4 Street Rep earned (a promotion gets its own notice)
			local street = details and details.streetRep
			if street then
				skimText ..= ` · +{street} Street Rep`
			end
			-- the cargo's rule and the bonuses, already in what was paid
			local cargoLost = details and details.cargoLost
			if cargoLost then
				local trait = RunRules.get(contract.trait)
				skimText ..= ` · −{Theme.money(cargoLost)} {if trait and trait.Id == "timed" then "for being late" else "for damage"}`
			end
			local bonuses, bonusPaid = details and details.bonuses, details and details.bonusPaid
			if bonuses and bonusPaid then
				skimText ..= ` · +{Theme.money(bonusPaid)} bonus ({table.concat(bonuses, ", ")})`
			end
			local rankPaid = details and details.rankPaid
			if rankPaid then
				skimText ..= ` · +{Theme.money(rankPaid)} {rankName(player:GetAttribute("Rank") :: string?)} bonus`
			end
			local surprisePaid = details and details.surprisePaid
			if surprisePaid then
				skimText ..= ` · +{Theme.money(surprisePaid)} for the trouble`
			end
			local talkPaid = details and details.talkPaid
			if talkPaid then
				skimText ..= ` · +{Theme.money(talkPaid)} talked out of the buyer`
			end
			local partnerBonus = details and details.partnerBonus
			if partnerBonus then
				skimText ..= ` · +{Theme.money(partnerBonus)} for bringing {player:GetAttribute("Partner") or "a partner"}`
			end
			if details and details.finishedBy then
				skimText ..= ` · {details.finishedBy} finished it for you`
			end
			local streakAdded = details and details.streakAdded
			if streakAdded then
				skimText ..= ` · +{Theme.money(streakAdded)} to your streak pot`
			end
			-- personal bests (BestsService): one short line at most
			local best = details and details.best
			if best then
				if best.newBest and best.time then
					skimText ..= `\nNew best: {Bests.format(best.time)}{if best.was then ` (was {Bests.format(best.was)})` else ""}`
				end
				if best.friend and best.friendTime then
					skimText ..= `{if best.newBest then " · " else "\n"}{best.friend}'s best: {Bests.format(best.friendTime)}`
				end
				if best.streak then
					skimText ..= ` · longest streak yet ({best.streak})`
				elseif best.payout then
					skimText ..= " · biggest payout yet"
				end
			end
			if details and details.caught then
				HudController.notify("danger", "Caught skimming", `{contract.syndicate} paid {Theme.money(paid)}, only for what you handed over{debtText}. They'll remember this.{repText(change, contract.syndicate)}`, 8, true)
			elseif details and details.scammed then
				local promised = if contract.terms == "undisclosed" then "" else ` of the {Theme.money(contract.payout)} promised`
				HudController.notify("danger", `Stiffed: {Theme.money(paid)}`, `{contract.syndicate} paid {Theme.money(paid)}{promised}{debtText}`, 7, true)
			elseif contract.terms == "upfront" then
				HudController.notify("dropoff", "Delivered", `Already paid upfront{debtText}{skimText}{repText(change, contract.syndicate)}`, 5)
			elseif contract.terms == "items" then
				local count = (details and details.goods) or 0
				local hot = (details and details.hot) or 0
				local hotText = if hot > 0 then ` · {hot} {if hot == 1 then "is" else "are"} hot, keep your head down` else ""
				HudController.notify("cash", `Paid in goods`, `{count}× {contract.goodsName or "goods"}{hotText}. Sell to the fence in Market.{skimText}{repText(change, contract.syndicate)}`, 7, true)
			else
				HudController.notify("cash", `+{Theme.money(paid)}`, `Delivered · {contract.syndicate} paid up{debtText}{skimText}{repText(change, contract.syndicate)}`, 5, true)
			end
		elseif status == "failed" or status == "busted" then
			local debt = details and details.debt
			local owes = if debt then ` You owe {contract.syndicate} {Theme.money(debt)}.` else ""
			if status == "busted" and details and details.finishedBy then
				-- (a partner has the cargo: not over yet, and PartnerService has said so)
				activeHost = nil
			elseif status == "failed" and details and details.finishedBy then
				HudController.notify("danger", "Job failed", `{details.finishedBy} couldn't finish it. The cargo is gone.{owes}{repText(details.reputation, contract.syndicate)}`, 8, true)
			elseif status == "failed" and details and details.missed then
				HudController.notify("danger", "Missed the drop", `The crate came down nowhere near {contract.dropoffName}. It's gone.{owes}{repText(details.reputation, contract.syndicate)}`, 8, true)
			elseif status == "failed" and details and details.impostor then
				HudController.notify("danger", "Wrong collector", `That wasn't {contract.syndicate}'s collector. The cargo's gone.{owes}{repText(details.reputation, contract.syndicate)}`, 8, true)
			elseif status == "failed" and details and details.sting then
				HudController.notify("danger", "IT WAS A STING", "That was a cop. The cargo's gone and more are coming. Run!", 8, true)
			elseif status == "failed" and details and details.robbedBy then
				HudController.notify("danger", "Robbed", `{details.robbedBy} took the cargo off you.{owes}{repText(details.reputation, contract.syndicate)}`, 8, true)
			elseif status == "failed" then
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
			local fetch = fetchVehicle
			local contract = activeContract
			if fetch and contract and activeStage == "accepted" and seatedIn(fetch.vehicle, seat) then
				-- got the boat or plane: now on to the contact
				fetchVehicle = nil
				local code = if activePasscode then ` · code "{activePasscode}"` else ""
				HudController.setObjective(`Meet the contact at {contract.pickupName}{code}`, "pickup")
				GpsApp.setDestination(pointPosition(contract.pickupName, Config.Tags.Pickup), contract.pickupName, C.Pickup)
				refreshActiveCard()
			end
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
	local bar = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), ZIndex = 6, Parent = screen })
	-- the time sits in from the screen's rounded corner, level with the island
	clockLabel = Theme.label({
		Font = F.Bold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(56, 30),
		Position = UDim2.fromOffset(16, 0),
		ZIndex = 6,
		Parent = bar,
	})
	table.insert(chrome, clockLabel)
	-- (v0.6) in an app, a Home button takes the clock's place: a chevron and the word
	backButton = Theme.new("TextButton", {
		Name = "Back",
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(78, 30),
		Position = UDim2.fromOffset(10, 0),
		ZIndex = 6,
		Parent = bar,
	})
	for _, angle in { -45, 45 } do
		table.insert(chrome, Theme.new("Frame", {
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(12, if angle < 0 then 12 else 18),
			Size = UDim2.fromOffset(9, 2.5),
			Rotation = angle,
			ZIndex = 6,
			Parent = backButton,
		}, { Theme.corner(1) }))
	end
	table.insert(chrome, Theme.label({ Text = "Home", Font = F.Bold, TextSize = 14, Size = UDim2.fromOffset(50, 30), Position = UDim2.fromOffset(20, 0), ZIndex = 6, Parent = backButton }))
	backButton.Activated:Connect(function()
		PhoneController.showApp("home")
	end)

	-- signal bars, then "5G", then the battery; small enough to stay clear of the island
	local icons = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(52, 10),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		ZIndex = 6,
		Parent = bar,
	})
	for i = 1, 4 do
		local height = 2 + i * 2
		table.insert(chrome, Theme.new("Frame", {
			BorderSizePixel = 0,
			-- the last bar is out of reach: faint
			BackgroundTransparency = if i < 4 then 0 else 0.6,
			Size = UDim2.fromOffset(2, height),
			Position = UDim2.fromOffset((i - 1) * 3, 10 - height),
			ZIndex = 6,
			Parent = icons,
		}, { Theme.corner(1) }))
	end
	table.insert(chrome, Theme.label({ Text = "5G", Font = F.Bold, TextSize = 9, Size = UDim2.fromOffset(13, 10), Position = UDim2.fromOffset(13, 0), ZIndex = 6, Parent = icons }))
	local battery = Theme.new("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(18, 9),
		Position = UDim2.fromOffset(31, 0.5),
		ZIndex = 6,
		Parent = icons,
	}, { Theme.corner(3) })
	table.insert(chromeStrokes, Theme.stroke(0.55, C.Text))
	chromeStrokes[#chromeStrokes].Parent = battery
	table.insert(chrome, Theme.new("Frame", {
		BorderSizePixel = 0,
		Size = UDim2.new(0.87, -3, 1, -4),
		Position = UDim2.fromOffset(2, 2),
		ZIndex = 6,
		Parent = battery,
	}, { Theme.corner(1) }))
	table.insert(chrome, Theme.new("Frame", {
		BorderSizePixel = 0,
		BackgroundTransparency = 0.5,
		Size = UDim2.fromOffset(1.5, 4),
		Position = UDim2.fromOffset(19, 2.5),
		ZIndex = 6,
		Parent = battery,
	}, { Theme.corner(1) }))

	-- the island: a black pill just below the top of the screen
	Theme.new("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(76, 22),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 5),
		ZIndex = 7,
		Parent = screen,
	}, { Theme.corner(11) })
end

-- The Contracts app: header, the job in progress, and the list of offers.
local function buildContracts(page: Frame)
	local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
	Theme.label({ Text = "Contracts", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, -80, 0, 28), Parent = header })
	-- (truncated, so a long line never runs under the case-band chip beside it)
	statusLabel = Theme.label({ TextSize = 13, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -80, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })
	local refresh = Theme.button({
		Text = "Refresh",
		TextSize = 13,
		TextColor3 = P.OnAccent,
		BackgroundColor3 = P.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(76, 26),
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
		Size = UDim2.fromOffset(76, 16),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 30),
		Parent = header,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 10, Parent = caseChip })
	caseChip.TextScaled = true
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

	-- v0.4: the player's rank and how far it is to the next (StreetRep and Rank attributes)
	local rankRow = Theme.new("Frame", { Name = "Rank", BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 26), Position = UDim2.fromOffset(14, 54), Parent = page })
	-- (shrinks to fit rather than trailing off)
	local rankLabel = Theme.label({ Font = F.Bold, TextScaled = true, TextTruncate = Enum.TextTruncate.None, Size = UDim2.new(1, 0, 0, 14), Parent = rankRow })
	Theme.new("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 8, Parent = rankLabel })
	local rankTrack = Theme.new("Frame", {
		BackgroundColor3 = C.Track,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 6),
		Position = UDim2.fromOffset(0, 18),
		Parent = rankRow,
	}, { Theme.corner(3) })
	local rankFill = Theme.new("Frame", { BackgroundColor3 = P.Accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = rankTrack }, { Theme.corner(3) })
	local function showRank()
		local rep = (player:GetAttribute("StreetRep") :: number?) or 0
		local held = player:GetAttribute("Rank") :: string?
		local ranks = Config.Progression.Ranks
		local index = 1
		for i, rank in ranks do
			if rank.Id == held then
				index = i
			end
		end
		local nextRank = ranks[index + 1]
		local share = (Config.Progression.PayBonus :: any)[ranks[index].Id] or 0
		local perk = if share > 0 then ` · +{math.floor(share * 100 + 0.5)}% pay` else ""
		if nextRank then
			local from = ranks[index].StreetRep
			rankLabel.Text = `{string.upper(ranks[index].Name)}{perk} · {rep} / {nextRank.StreetRep} Street Rep to {nextRank.Name}`
			rankFill.Size = UDim2.fromScale(math.clamp((rep - from) / math.max(1, nextRank.StreetRep - from), 0, 1), 1)
		else
			rankLabel.Text = `{string.upper(ranks[index].Name)}{perk} · {rep} Street Rep · top rank`
			rankFill.Size = UDim2.fromScale(1, 1)
		end
	end
	player:GetAttributeChangedSignal("StreetRep"):Connect(showRank)
	player:GetAttributeChangedSignal("Rank"):Connect(showRank)
	showRank()

	-- the active-job card over the list: the two stack in a column, the card as tall as its
	-- text (nothing on it is cut short) and the list filling what's left below
	local column = Theme.new("Frame", {
		Name = "Column",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 1, -86),
		Position = UDim2.fromOffset(14, 86),
		Parent = page,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = column })
	activeCard = Theme.new("Frame", {
		Name = "ActiveJob",
		Visible = false,
		LayoutOrder = 1,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = column,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2), Parent = activeCard })
	local cardHead = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1, Parent = activeCard })
	Theme.caption("Current job", { Size = UDim2.new(1, -70, 0, 12), Parent = cardHead })
	-- drop the job: free before the pickup; after it, the syndicate takes it like a lost load
	-- (riding along on someone's, leave it: showCancel)
	cancelButton = Theme.new("TextButton", {
		Name = "Cancel",
		Text = "Cancel",
		Font = F.Bold,
		TextSize = 12,
		TextColor3 = C.Danger,
		BackgroundColor3 = C.Danger,
		BackgroundTransparency = 0.85,
		AutoButtonColor = true,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(62, 18),
		Position = UDim2.new(1, 0, 0, -2),
		Parent = cardHead,
	}, { Theme.corner(9) })
	local asked = 0
	cancelButton.Activated:Connect(function()
		local contract = activeContract
		if not contract then
			return
		end
		if not cancelAsking then
			showCancel(true)
			asked += 1
			local mine = asked
			task.delay(4, function()
				if cancelAsking and asked == mine then
					showCancel(false)
				end
			end)
			return
		end
		showCancel(false)
		local ok, result, err = pcall(function()
			return cancelContract:InvokeServer()
		end)
		if not (ok and result) then
			statusLabel.Text = (ok and err) or "Couldn't cancel that job"
			statusLabel.TextColor3 = C.Danger
		end
	end)
	activeTitle = Theme.label({
		Font = F.Bold,
		TextSize = 15,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 2,
		Parent = activeCard,
	})
	activeBody = Theme.label({
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 3,
		Parent = activeCard,
	})
	-- on a shift with the police (PatrolService): no jobs, and this is how to sign off from anywhere
	local duty = Theme.new("Frame", {
		Name = "Patrol",
		Visible = false,
		LayoutOrder = 0,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = column,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = duty })
	Theme.label({ Text = "You're on patrol", Font = F.Bold, TextSize = 15, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = duty })
	Theme.label({ Text = "No jobs till your shift's over.", TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 2, Parent = duty })
	local signOff = Theme.button({ Text = "End my shift", Font = F.Bold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = P.Accent, TextColor3 = P.OnAccent, LayoutOrder = 3, Parent = duty })
	signOff.Activated:Connect(function()
		pcall(function()
			Remotes.func("Patrol"):InvokeServer("end")
		end)
	end)
	local function showDuty()
		duty.Visible = player:GetAttribute("OnDuty") ~= nil
	end
	player:GetAttributeChangedSignal("OnDuty"):Connect(showDuty)
	showDuty()
	PartnerRow.build(column, 2)

	list = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.TextDim,
		Parent = column,
	})
	Theme.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill, Parent = list })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = list })
	Theme.new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = list })
end

-- The home screen's apps, in one grid with their names (v0.6: the dock's icons had none). Each
-- icon is a rounded tile in its color, lit a little from the top, with its drawing in white.
-- Map isn't a page: it opens the full-screen map.
type App = { id: string, name: string, color: Color3 }
local HOME_APPS: { App } = {
	{ id = "contracts", name = "Contracts", color = Color3.fromRGB(255, 159, 10) },
	{ id = "gps", name = "GPS", color = Color3.fromRGB(255, 69, 58) },
	{ id = "map", name = "Map", color = Color3.fromRGB(52, 160, 120) },
	{ id = "market", name = "Market", color = Color3.fromRGB(150, 96, 230) },
	{ id = "bank", name = "Bank", color = Color3.fromRGB(48, 190, 96) },
	{ id = "crew", name = "Crew", color = Color3.fromRGB(230, 120, 60) },
	{ id = "hideouts", name = "Hideouts", color = Color3.fromRGB(120, 100, 84) },
	{ id = "outfit", name = "Syndicate", color = Color3.fromRGB(190, 52, 62) },
	{ id = "rivals", name = "Rivals", color = Color3.fromRGB(214, 86, 40) },
	{ id = "insider", name = "Inside", color = Color3.fromRGB(70, 110, 210) },
	{ id = "ranks", name = "Ranks", color = Color3.fromRGB(226, 72, 140) },
	{ id = "tales", name = "Tales", color = Color3.fromRGB(222, 160, 36) },
	{ id = "street", name = "Street", color = Color3.fromRGB(56, 62, 78) },
	{ id = "hangout", name = "Hangout", color = Color3.fromRGB(236, 92, 140) },
	{ id = "settings", name = "Settings", color = Color3.fromRGB(142, 142, 160) },
}

-- (four across, so a dozen apps fit without scrolling)
local ICON_SIZE = 46
local PRESS = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- An app icon in `parent` (a grid cell): a glossy squircle tile in the app's color with an ink
-- outline, its drawing and its name underneath. Pressing it dips the tile a little; letting go
-- opens the app.
local function appIcon(parent: Instance, app: App, order: number)
	local cell = Theme.new("TextButton", {
		Name = app.name,
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	})
	local tile = Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(ICON_SIZE, ICON_SIZE),
		Position = UDim2.fromScale(0.5, 0),
		Parent = cell,
	}, {
		Theme.corner(14),
		Theme.ink(2.5),
		Theme.new("UIGradient", { Color = ColorSequence.new(app.color:Lerp(Color3.new(1, 1, 1), 0.28), app.color:Lerp(Color3.new(0, 0, 0), 0.12)), Rotation = 90 }),
	})
	local press = Theme.new("UIScale", { Parent = tile })
	if app.id == "contracts" then
		contractsIcon = cell
	end
	-- the gloss: a soft white band across the top half
	Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.78,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 0.42, 0),
		Position = UDim2.fromOffset(4, 3),
		Parent = tile,
	}, { Theme.corner(11) })
	PhoneIcons.draw(app.id, tile, Color3.new(1, 1, 1), app.color, 27)
	table.insert(homeLabels, Theme.label({
		Text = app.name,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 8, 0, 14),
		Position = UDim2.fromOffset(-4, ICON_SIZE + 4),
		Parent = cell,
	}))
	cell.MouseButton1Down:Connect(function()
		TweenService:Create(press, PRESS, { Scale = 0.9 }):Play()
	end)
	cell.MouseLeave:Connect(function()
		TweenService:Create(press, PRESS, { Scale = 1 }):Play()
	end)
	cell.Activated:Connect(function()
		TweenService:Create(press, PRESS, { Scale = 1 }):Play()
		if app.id == "map" then
			FullMap.open()
		else
			PhoneController.showApp(app.id)
		end
	end)
end

local function buildHome(page: Frame)
	-- the wallet widget: what you carry and what's in the bank. Tap it for the Bank app.
	widget = Theme.new("TextButton", {
		Name = "Wallet",
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -28, 0, 100),
		Position = UDim2.fromOffset(14, 10),
		Parent = page,
	}, { Theme.corner(20), Theme.padding(14, 12) })
	local function widgetText(props: { [string]: any }): TextLabel
		props.Parent = widget
		local label = Theme.label(props)
		table.insert(widgetTexts, label)
		return label
	end
	local caption = widgetText({ Text = "WALLET", Font = F.Heavy, TextSize = 10, Size = UDim2.new(1, 0, 0, 12) })
	caption.TextTransparency = 0.45
	widgetText({ Text = "Cash on you", TextSize = 11, Size = UDim2.new(0.5, 0, 0, 14), Position = UDim2.fromOffset(0, 22) }).TextTransparency = 0.35
	local cash = widgetText({ Font = F.Heavy, TextSize = 18, TextScaled = true, Size = UDim2.new(0.5, -6, 0, 22), Position = UDim2.fromOffset(0, 38) })
	widgetText({ Text = "Bank", TextSize = 11, Size = UDim2.new(0.5, 0, 0, 14), Position = UDim2.fromScale(0.5, 0) + UDim2.fromOffset(6, 22) }).TextTransparency = 0.35
	local bank = widgetText({ Font = F.Heavy, TextSize = 18, TextScaled = true, Size = UDim2.new(0.5, -6, 0, 22), Position = UDim2.fromScale(0.5, 0) + UDim2.fromOffset(6, 38) })
	for _, label in { cash, bank } do
		Theme.new("UITextSizeConstraint", { MaxTextSize = 18, Parent = label })
	end
	-- the two kinds of money keep their colors: dirty green, clean blue
	local cashDot = Theme.new("Frame", { BackgroundColor3 = C.Cash, BorderSizePixel = 0, Size = UDim2.fromOffset(6, 6), Position = UDim2.fromOffset(0, 70), Parent = widget }, { Theme.corner(3) })
	local _ = cashDot
	widgetText({ Text = "dirty", TextSize = 10, Size = UDim2.new(0.5, -12, 0, 12), Position = UDim2.fromOffset(10, 67) }).TextTransparency = 0.45
	Theme.new("Frame", { BackgroundColor3 = P.Accent, BorderSizePixel = 0, Size = UDim2.fromOffset(6, 6), Position = UDim2.fromScale(0.5, 0) + UDim2.fromOffset(6, 70), Parent = widget }, { Theme.corner(3) })
	widgetText({ Text = "clean", TextSize = 10, Size = UDim2.new(0.5, -12, 0, 12), Position = UDim2.fromScale(0.5, 0) + UDim2.fromOffset(16, 67) }).TextTransparency = 0.45
	local function showMoney()
		Theme.rollMoney(cash, (player:GetAttribute("DirtyCash") :: number?) or 0)
		Theme.rollMoney(bank, (player:GetAttribute("CleanCash") :: number?) or 0)
	end
	player:GetAttributeChangedSignal("DirtyCash"):Connect(showMoney)
	player:GetAttributeChangedSignal("CleanCash"):Connect(showMoney)
	showMoney()
	local widgetPress = Theme.new("UIScale", { Parent = widget })
	widget.MouseButton1Down:Connect(function()
		TweenService:Create(widgetPress, PRESS, { Scale = 0.96 }):Play()
	end)
	widget.MouseLeave:Connect(function()
		TweenService:Create(widgetPress, PRESS, { Scale = 1 }):Play()
	end)
	widget.Activated:Connect(function()
		TweenService:Create(widgetPress, PRESS, { Scale = 1 }):Play()
		PhoneController.showApp("bank")
	end)

	-- every app, in a grid under it
	local grid = Theme.new("Frame", {
		Name = "Apps",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -28, 1, -136),
		Position = UDim2.fromOffset(14, 128),
		Parent = page,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(1 / 4, -4, 0, ICON_SIZE + 22),
		CellPadding = UDim2.fromOffset(5, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	for i, app in HOME_APPS do
		appIcon(grid, app, i)
	end
	-- the owner has one more (the server says who that is)
	task.spawn(function()
		if AdminApp.allowed() then
			appIcon(grid, { id = "admin", name = "Admin", color = Color3.fromRGB(214, 168, 40) }, #HOME_APPS + 1)
			paintChrome()
		end
	end)
end

-- Shows the player's settings: the wallpaper on the screen, the case on the body, the ringer.
local function applySettings(settings: PhoneStyles.Settings)
	local wallpaper = PhoneStyles.Wallpapers[settings.wallpaper] or PhoneStyles.Wallpapers[1]
	local case = PhoneStyles.Cases[settings.case] or PhoneStyles.Cases[1]
	screenGradient.Color = ColorSequence.new(wallpaper.top, wallpaper.bottom)
	wallpaperLight = PhoneStyles.isLight(wallpaper)
	phone.BackgroundColor3 = case.body
	deviceEdge.Color = case.edge
	for _, key in sideKeys do
		key.BackgroundColor3 = case.edge
	end
	ringtoneOn = settings.ringtone
	SpeedController.setMode(settings.speedFx)
	Players.LocalPlayer:SetAttribute("BigSubtitles", settings.subtitles == true)
	WaypointPin.setEnabled((settings :: any).waypoint ~= false)
	paintChrome()
end

function PhoneController.init()
	DropZoneMarker.init()
	BoatRoute.init()
	FullMap.init()
	WaypointPin.init()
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
	}, { Theme.corner(), Theme.ink() })
	local buttonText = Theme.label({ Text = "Phone", Font = F.Bold, Size = UDim2.new(1, -56, 1, 0), Position = UDim2.fromOffset(16, 0), Parent = button })
	local key = Theme.new("Frame", {
		BackgroundColor3 = C.PanelRaised,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(28, 28),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Parent = button,
	}, { Theme.corner(8), Theme.ink(2) })
	Theme.label({ Text = "P", Font = F.Mono, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = key })
	button.Activated:Connect(PhoneController.toggle)
	phoneButton = button
	-- on a touch screen the corner's the jump button's, and there's no key to name
	local function placeButton()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		button.Position = UDim2.new(1, if touch then -128 else -16, 1, -16)
		button.Size = UDim2.fromOffset(if touch then 92 else 140, 48)
		key.Visible = not touch
		buttonText.Size = UDim2.new(1, if touch then -28 else -56, 1, 0)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(placeButton)
	placeButton()

	-- the device: the case (its color from Settings), a thin black bezel, then the screen
	phone = Theme.new("Frame", {
		Name = "Device",
		Visible = false,
		BackgroundColor3 = P.Body,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(PHONE_SIZE.X, PHONE_SIZE.Y),
		AnchorPoint = Vector2.new(1, 1),
		Position = CLOSED_POSITION,
		Parent = gui,
	}, { Theme.corner(38), Theme.padding(4) })
	deviceEdge = Theme.new("UIStroke", { Color = P.Edge, Thickness = 1.5, Parent = phone })
	-- the cartoon outline around the whole handset
	Theme.new("Frame", {
		Name = "InkOutline",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 8, 1, 8),
		Position = UDim2.fromOffset(-4, -4),
		ZIndex = 0,
		Parent = phone,
	}, { Theme.corner(40), Theme.ink(3) })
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
	peekTap = Theme.new("TextButton", {
		Name = "PeekTap",
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = phone,
	})
	peekTap.Activated:Connect(function()
		if followLink then
			followLink()
		else
			PhoneController.open()
		end
	end)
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
	local bezel = Theme.new("Frame", {
		Name = "Bezel",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = phone,
	}, { Theme.corner(34), Theme.padding(4) })
	local screen = Theme.new("Frame", {
		Name = "Screen",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Parent = bezel,
	})
	Theme.corner(30).Parent = screen
	local first = PhoneStyles.Wallpapers[1]
	screenGradient = Theme.new("UIGradient", { Color = ColorSequence.new(first.top, first.bottom), Rotation = 90, Parent = screen })
	-- apps draw on black; the wallpaper shows through only on the home screen
	appBackground = Theme.new("Frame", {
		Name = "AppBackground",
		BackgroundColor3 = P.Screen,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = screen,
	}, { Theme.corner(30) })
	buildStatusBar(screen)

	-- app pages fill the space between the status bar and the home bar
	-- (each with a UIScale for the zoom it opens with)
	local function page(name: string): Frame
		return Theme.new("Frame", {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -50),
			Position = UDim2.fromOffset(0, 30),
			Visible = false,
			Parent = screen,
		}, { Theme.new("UIScale", {}) })
	end
	pages.home = page("Home")
	pages.contracts = page("Contracts")
	pages.market = page("Market")
	pages.bank = page("Bank")
	pages.insider = page("Insider")
	pages.crew = page("Crew")
	pages.hideouts = page("Hideouts")
	pages.outfit = page("Outfit")
	pages.ranks = page("Ranks")
	pages.rivals = page("Rivals")
	pages.feats = page("Feats")
	pages.tales = page("Tales")
	pages.street = page("Street")
	pages.hangout = page("Hangout")
	pages.admin = page("Admin")
	pages.settings = page("Settings")
	pages.gps = Theme.new("Frame", {
		Name = "Gps",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 1, -56),
		Position = UDim2.fromOffset(10, 32),
		Visible = false,
		Parent = screen,
	}, { Theme.new("UIScale", {}) })
	buildHome(pages.home)
	buildContracts(pages.contracts)
	MarketApp.build(pages.market)
	BankApp.build(pages.bank)
	InsiderApp.build(pages.insider)
	CrewApp.build(pages.crew)
	HideoutApp.build(pages.hideouts)
	OutfitApp.build(pages.outfit)
	AdminApp.build(pages.admin)
	RanksApp.build(pages.ranks, PhoneController.showApp, function()
		return if activeContract then activeStage or "accepted" else nil
	end)
	RivalsApp.build(pages.rivals)
	FeatsApp.build(pages.feats)
	TalesApp.build(pages.tales)
	StreetApp.build(pages.street)
	StreetApp.onGo(function()
		PhoneController.open("gps")
	end)
	HangoutApp.build(pages.hangout)
	HangoutApp.onOpen({
		emotes = function()
			PhoneController.close()
			EmoteController.open()
		end,
		photo = function()
			PhoneController.close()
			-- (once the phone's down)
			task.delay(0.35, PhotoController.open)
		end,
		map = function()
			PhoneController.open("gps")
		end,
	})
	SettingsApp.build(pages.settings, applySettings)
	GpsApp.build(pages.gps, FullMap.open)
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
	homeBar = Theme.new("Frame", {
		BackgroundColor3 = C.Text,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(96, 4),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Parent = homeHit,
	}, { Theme.corner(2) })
	paintChrome()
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

	-- Any text on the phone cut short with "..." shows in full when it's tapped or hovered: a
	-- card just under it with the whole thing, wrapped.
	local fullCard = Theme.new("Frame", {
		Name = "FullText",
		Visible = false,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -16, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 20,
		Parent = screen,
	}, { Theme.corner(10), Theme.stroke(0.7), Theme.padding(10, 8) })
	local fullLabel = Theme.label({
		TextSize = 13,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		RichText = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 14),
		ZIndex = 21,
		Parent = fullCard,
	})
	local shownFor: TextLabel? = nil
	local function hideFull(label: TextLabel?)
		if label == nil or shownFor == label then
			shownFor = nil
			fullCard.Visible = false
		end
	end
	local function showFull(label: TextLabel)
		if label:IsDescendantOf(fullCard) or label.TextFits or label.TextTruncate == Enum.TextTruncate.None or label.Text == "" then
			return
		end
		shownFor = label
		fullLabel.RichText = label.RichText
		fullLabel.Text = label.Text
		fullLabel.TextColor3 = label.TextColor3
		local scale = if fit.Scale > 0 then fit.Scale else 1
		local top = (label.AbsolutePosition.Y - screen.AbsolutePosition.Y + label.AbsoluteSize.Y) / scale + 4
		-- below the label, or above it near the bottom of the screen
		if top > PHONE_SIZE.Y - 120 then
			top = math.max(30, (label.AbsolutePosition.Y - screen.AbsolutePosition.Y) / scale - 70)
		end
		fullCard.Position = UDim2.fromOffset(8, top)
		fullCard.Visible = true
		-- (on a touch screen there's no mouse leaving it: it goes by itself)
		task.delay(6, function()
			hideFull(label)
		end)
	end
	local function watchLabel(label: Instance)
		if not label:IsA("TextLabel") then
			return
		end
		label.MouseEnter:Connect(function()
			showFull(label)
		end)
		label.MouseLeave:Connect(function()
			hideFull(label)
		end)
		label.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				if shownFor == label then
					hideFull(label)
				else
					showFull(label)
				end
			end
		end)
	end
	for _, d in screen:GetDescendants() do
		watchLabel(d)
	end
	screen.DescendantAdded:Connect(watchLabel)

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
			for _, live in liveDistances do
				live.label.Text = distanceTo(live.position)
			end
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
		elseif currentApp == "crew" then
			CrewApp.update(0.5)
		elseif currentApp == "hideouts" then
			HideoutApp.update(0.5)
		elseif currentApp == "outfit" then
			OutfitApp.update(0.5)
		elseif currentApp == "ranks" then
			RanksApp.update(0.5)
		elseif currentApp == "rivals" then
			RivalsApp.update(0.5)
		elseif currentApp == "feats" then
			FeatsApp.update(0.5)
		elseif currentApp == "tales" then
			TalesApp.update(0.5)
		elseif currentApp == "hangout" then
			HangoutApp.update(0.5)
		elseif currentApp == "street" then
			StreetApp.update(0.5)
		elseif currentApp == "admin" then
			AdminApp.update(0.5)
		end
	end)

	-- the teller's prompt at the bank opens the Bank app
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
		local parent = prompt.Parent
		-- (not the one that collects the hot streak: StreakController)
		if parent and CollectionService:HasTag(parent, Config.Tags.Bank) and prompt.Name ~= "CollectStreak" then
			PhoneController.open("bank")
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.P then
			PhoneController.toggle()
		elseif input.KeyCode == Enum.KeyCode.M then
			FullMap.toggle()
		elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
			PhoneController.close()
		end
	end)

	contractUpdated.OnClientEvent:Connect(onContractUpdated)
	-- the first-time tips (server: TipService); up long enough to read while driving
	Remotes.event("Tip").OnClientEvent:Connect(function(tip: { title: string, body: string, app: string?, appName: string? })
		local link = if tip.app and tip.appName then { app = tip.app, name = tip.appName } else nil
		if Theme.shortScreen() then
			TipCard.show(tip.title, tip.body, 14, ringtoneOn, tip.appName, if link then function()
				PhoneController.open(link.app)
			end else nil)
		else
			PhoneController.notify("tip", tip.title, tip.body, 14, false, link)
		end
	end)
	-- a syndicate's grudge changed (v0.4 retaliation): the cards at the top of Contracts are stale
	Remotes.event("Notice").OnClientEvent:Connect(function(kind: string)
		if (kind == "grudge" or kind == "squad" or kind == "squadCaught" or kind == "squadLost") and isOpen and currentApp == "contracts" then
			task.spawn(reload)
		end
	end)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return PhoneController
