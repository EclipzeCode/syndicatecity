--!strict
-- On-screen HUD: heat, police attention, wanted/bust state, objective and ammo. Reads Player
-- attributes set by the server (Heat, PoliceAttention, Wanted, BustProgress, Reloading) and the
-- equipped pistol's Ammo attribute. Money lives on the phone (the home screen's wallet widget and
-- the Bank app), driving info in CarHudController and navigation in the phone's GPS app; nothing
-- marks the world on screen.
--
-- Notifications (HudController.notify, and server "Notice" events) don't take over the screen:
-- they pop up on the burner phone. PhoneController registers itself with setNotifier.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts

local HudController = {}

local objective: Frame
local objectiveDot: Frame
local objectiveLabel: TextLabel

-- `kind` picks the accent and icon (Theme.Notices); `big` is for moments that matter (BUSTED,
-- WANTED, +$1,200) and shows the title large.
export type Notifier = (kind: string, title: string, body: string?, seconds: number?, big: boolean?) -> ()

local notifier: Notifier? = nil
-- notifications sent before the phone was ready
local pending: { { any } } = {}

-- Server notices (Remotes "Notice") that deserve a big headline.
local NOTICES: { [string]: { title: string, kind: string } } = {
	busted = { title = "BUSTED", kind = "police" },
	wanted = { title = "WANTED", kind = "danger" },
	warrant = { title = "RECOGNIZED", kind = "police" },
	ko = { title = "KNOCKED OUT", kind = "danger" },
	-- the jail (JailService): going in, and getting out through the drain
	jailed = { title = "JAILED", kind = "police" },
	escaped = { title = "ESCAPED", kind = "danger" },
	-- v0.4 retaliation: a hit squad or bounty hunters coming, and catching up (RetaliationService)
	squad = { title = "THEY'RE COMING", kind = "danger" },
	squadCaught = { title = "CAUGHT", kind = "danger" },
	-- a rival's car after the cargo (RetaliationService.chase, for SurpriseService)
	rivalChase = { title = "RIVALS", kind = "danger" },
	-- v0.4: a new smuggler rank (JobService)
	promoted = { title = "PROMOTED", kind = "cash" },
	-- v0.4 M5: a perk earned, and a crash pad raided (CrewService)
	perk = { title = "NEW PERK", kind = "cash" },
	raid = { title = "RAIDED", kind = "police" },
	-- the police on their way to a hideout (HideoutService)
	stingTip = { title = "YOUR INSIDER", kind = "police" },
	raidSoon = { title = "RAID COMING", kind = "danger" },
}

-- Quieter server notices.
local QUIET_NOTICES: { [string]: { kind: string, title: string } } = {
	weather = { kind = "info", title = "Weather" },
	meet = { kind = "info", title = "Car meet" },
	mission = { kind = "cash", title = "Mission done" },
	train = { kind = "info", title = "The freight train" },
	trainCut = { kind = "cash", title = "Uncoupled" },
	trainLoad = { kind = "cash", title = "Loaded up" },
	route = { kind = "cash", title = "The way's open" },
	vault = { kind = "cash", title = "The Golden Volt" },
	vaultAlarm = { kind = "danger", title = "Alarm" },
	vaultPay = { kind = "cash", title = "The split" },
	roadside = { kind = "cash", title = "By the roadside" },
	hand = { kind = "info", title = "Your crew" },
	patrol = { kind = "police", title = "Dispatch" },
	patrolPay = { kind = "cash", title = "Arrest" },
	tunnel = { kind = "info", title = "You're through" },
	breach = { kind = "danger", title = "The back wall" },
	goat = { kind = "danger", title = "The goat's off" },
	boom = { kind = "danger", title = "Boom" },
	piano = { kind = "danger", title = "Careful" },
	helicopter = { kind = "police", title = "Helicopter" },
	helicopterLost = { kind = "info", title = "Helicopter" },
	hideout = { kind = "danger", title = "Your stash" },
	frontPay = { kind = "cash", title = "Your business" },
	frontLoot = { kind = "cash", title = "The till's open" },
	frontAudit = { kind = "danger", title = "Tax inspector" },
	-- money from another player (BankService), and what the owner does (AdminService)
	wire = { kind = "cash", title = "Wire received" },
	admin = { kind = "cash", title = "From the owner" },
	outfit = { kind = "info", title = "Syndicate" },
	outfitMoney = { kind = "cash", title = "An envelope" },
	taskForce = { kind = "police", title = "They were waiting" },
	tailed = { kind = "police", title = "You're being followed" },
	clear = { kind = "info", title = "Tail's gone" },
	carSank = { kind = "danger", title = "Your car sank" },
	-- the investigation file moved into another band (EvidenceService)
	caseBand = { kind = "police", title = "Your inside man" },
	insider = { kind = "police", title = "Your inside man" },
	-- a crate dropped when the player went down, and picked up again (JobService)
	cargoDropped = { kind = "danger", title = "Cargo dropped" },
	-- the hot streak's pot gone (StreakService)
	streakLost = { kind = "danger", title = "Streak over" },
	cargoBack = { kind = "dropoff", title = "Cargo recovered" },
	-- fuel (VehicleService) and black-market pickups (MarketService)
	fuelLow = { kind = "danger", title = "Low fuel" },
	fuel = { kind = "cash", title = "Filled up" },
	orderCollected = { kind = "cash", title = "Order collected" },
	vendorShort = { kind = "danger", title = "Came up short" },
	vendorScam = { kind = "danger", title = "Scammed" },
	refund = { kind = "cash", title = "Money back" },
	vendorRefused = { kind = "danger", title = "Refused" },
	vendorScene = { kind = "police", title = "They made a scene" },
	-- out of jail, or the search for an escapee called off (JailService)
	free = { kind = "info", title = "Free" },
	-- v0.4: a syndicate's grudge moving up the ladder, a rival's thanks, a squad shaken off
	-- (RetaliationService), and a bribe offered (PoliceService)
	grudge = { kind = "danger", title = "Word from the street" },
	rival = { kind = "cash", title = "A friend of a friend" },
	-- other players (PvpService, and a load they took or got back: JobService)
	pvpWin = { kind = "cash", title = "Knockout" },
	stalled = { kind = "danger", title = "Engine's out" },
	spiked = { kind = "danger", title = "Flat tires" },
	gadgetHit = { kind = "info", title = "Got them" },
	price = { kind = "danger", title = "A price on your head" },
	priceWon = { kind = "cash", title = "Paid" },
	priceOver = { kind = "info", title = "It's over" },
	turf = { kind = "info", title = "Turf" },
	-- the rivals' yards in Slackwater (RivalYardService)
	yard = { kind = "danger", title = "Rival yard" },
	yardLoot = { kind = "cash", title = "Cleaned them out" },
	nightMarket = { kind = "info", title = "Night market" },
	turfPay = { kind = "cash", title = "Your turf" },
	convoy = { kind = "info", title = "Convoy" },
	convoyPaid = { kind = "cash", title = "Convoy" },
	arena = { kind = "info", title = "Arena" },
	cargoTaken = { kind = "danger", title = "They took your load" },
	squadLost = { kind = "info", title = "Lost them" },
	rivalLost = { kind = "cash", title = "Nice driving" },
	-- v0.4 M5: a Fixer's brokered job paying out (JobService)
	broker = { kind = "cash", title = "Your cut" },
	bribe = { kind = "police", title = "Bribe" },
	-- v0.7: something robbed, and the alarm it set off (RobberyService)
	robbed = { kind = "cash", title = "Got it" },
	alarm = { kind = "danger", title = "Alarm" },
	-- a hot drop's crate sold, lost, or not wanted with the police about (Events/HotDrop)
	hotSold = { kind = "cash", title = "Sold" },
	hotLost = { kind = "danger", title = "Crate lost" },
	-- a police crackdown (Events/Crackdown)
	crackdown = { kind = "police", title = "Crackdown" },
	crackdownPay = { kind = "cash", title = "Crackdown pay" },
	checkWaved = { kind = "info", title = "Checkpoint" },
	checkCaught = { kind = "danger", title = "Checkpoint" },
	-- street races and stunts (RaceService, StuntService)
	race = { kind = "info", title = "Street race" },
	raceWon = { kind = "cash", title = "Street race" },
	raceHeat = { kind = "police", title = "Somebody called it in" },
	stunt = { kind = "info", title = "Stunt" },
	stuntPay = { kind = "cash", title = "Stunt" },
	hotWanted = { kind = "police", title = "Not with them around" },
}

-- An optional radio chirp when a patrol starts tailing you (Config.Police.Detection.RadioSoundId).
local function playRadio()
	local id = Config.Police.Detection.RadioSoundId
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 0.5
	SoundService:PlayLocalSound(sound)
	task.delay(5, function()
		sound:Destroy()
	end)
end

---------------------------------------------------------------------------------------------------
-- Notifications
---------------------------------------------------------------------------------------------------

-- Pops a notification up on the phone; it goes away on its own after `seconds`.
function HudController.notify(kind: string, title: string, body: string?, seconds: number?, big: boolean?)
	if notifier then
		notifier(kind, title, body, seconds, big)
	else
		table.insert(pending, { kind, title, body, seconds, big })
	end
end

function HudController.setNotifier(fn: Notifier)
	notifier = fn
	for _, args in pending do
		fn(table.unpack(args))
	end
	table.clear(pending)
end

---------------------------------------------------------------------------------------------------
-- Objective
---------------------------------------------------------------------------------------------------

-- `kind` colors the dot: "pickup", "dropoff", or nothing for neutral.
-- the job's current step; "" between jobs
local jobText = ""
local jobKind: string? = nil
-- the pinned feat, in a little pill of its own under it, while there's no job on (PinnedFeat: FeatService)
local pinnedPill: Frame?
local pinnedLabel: TextLabel?
-- a server event's line, while the player's in on one: it goes over the job's
local eventText: string? = nil

-- Between jobs the pill shows what the player is working toward: the next rank and the Street Rep
-- still to earn (the Rank and StreetRep attributes). Nothing at the top rank, while the guided
-- first job has its own card (Guide), where the jail's chip sits, or in a plane (it has enough on screen).
local function showPinned(away: boolean?)
	local pill, label = pinnedPill, pinnedLabel
	if pill and label then
		local feat = player:GetAttribute("PinnedFeat") :: string?
		pill.Visible = feat ~= nil and not away
		label.Text = feat or ""
	end
end

-- "What now?", at the end of the goal's pill
local whatNow: TextButton?
local onWhatNow: () -> () = function() end
function HudController.onWhatNow(callback: () -> ())
	onWhatNow = callback
end

local function showGoal()
	if whatNow then
		whatNow.Visible = jobText == "" and eventText == nil
	end
	if jobText ~= "" or eventText then
		showPinned(true)
		return
	end
	local ranks = Config.Progression.Ranks
	local nextRank = nil
	for i, rank in ranks do
		if rank.Id == player:GetAttribute("Rank") then
			nextRank = ranks[i + 1]
		end
	end
	local flying = false
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Parent then
		flying = seat.Parent:GetAttribute("VehicleType") == "Plane"
	end
	local hidden = flying
		or player:GetAttribute("Guide") ~= "done"
		or player:GetAttribute("JailSeconds") ~= nil
		or player:GetAttribute("Escaped") ~= nil
	objective.Visible = not hidden
	showPinned(flying or player:GetAttribute("Guide") ~= "done" or player:GetAttribute("JailSeconds") ~= nil or player:GetAttribute("Escaped") ~= nil)
	if pinnedPill then
		pinnedPill.Position = UDim2.new(0.5, 0, 0, if hidden then 16 else 62)
	end
	if nextRank and not hidden then
		local have = math.min((player:GetAttribute("StreetRep") :: number?) or 0, nextRank.StreetRep)
		objectiveLabel.Text = `Next: {nextRank.Name} · {have}/{nextRank.StreetRep} Street Rep`
		objectiveDot.BackgroundColor3 = nextRank.Color
	elseif not hidden then
		objectiveLabel.Text = ranks[#ranks].Name
		objectiveDot.BackgroundColor3 = ranks[#ranks].Color
	end
end

function HudController.setObjective(text: string, kind: string?)
	jobText, jobKind = text, kind
	if eventText then
		return
	end
	if whatNow then
		whatNow.Visible = text == ""
	end
	if text == "" then
		objective.Visible = false
		showGoal()
		return
	end
	showPinned(true)
	objectiveLabel.Text = text
	objective.Visible = true
	objectiveDot.BackgroundColor3 = if kind == "pickup" then C.Pickup elseif kind == "dropoff" then C.Dropoff else C.TextDim
end

-- A server event's line in the same pill, until it's nil. `group`: whose it is; a fight or a hunt
-- comes before the server's own event.
local EVENT_ORDER = { "patrol", "race", "story", "till", "casino", "train", "road", "turf", "hunt", "stunt", "event" }
local eventLines: { [string]: string } = {}
function HudController.setEventLine(own: string?, group: string?)
	eventLines[group or "event"] = own :: any
	local text: string? = nil
	for _, name in EVENT_ORDER do
		text = text or eventLines[name]
	end
	if text == eventText then
		return
	end
	eventText = text
	if text then
		if whatNow then
			whatNow.Visible = false
		end
		showPinned(true)
		objectiveLabel.Text = text
		objective.Visible = true
		objectiveDot.BackgroundColor3 = C.Accent
	else
		HudController.setObjective(jobText, jobKind)
	end
end

local function onNotice(kind: string, text: string)
	local notice = NOTICES[kind]
	local quiet = QUIET_NOTICES[kind]
	if quiet then
		HudController.notify(quiet.kind, quiet.title, text, 5)
		if kind == "tailed" then
			playRadio()
		end
	elseif notice then
		-- server texts lead with the headline ("BUSTED! Fined $200…"); the title has it already
		local lead, rest = string.match(text, "^([^!]+)!%s*(.+)$")
		local body = if lead and #lead <= 14 then rest else text
		HudController.notify(notice.kind, notice.title, body, 6, true)
	else
		HudController.notify("info", text)
	end
end

---------------------------------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------------------------------

function HudController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "Hud",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = false,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- status panel, bottom center just above the backpack hotbar: heat, and the tail and wanted
	-- strips while police are on you (it grows upward)
	local status = Theme.panel({
		Name = "Status",
		Size = UDim2.fromOffset(280, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -80),
		Parent = gui,
	})
	local statusStroke = status:FindFirstChild("Ink") :: UIStroke
	Theme.padding(14, 10).Parent = status
	Theme.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 8),
		Parent = status,
	})

	local heatRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 5, Parent = status })
	-- hot goods hold heat up; the caption says why it won't go down
	local heatCaption = Theme.label({ Text = "HEAT", Font = F.Display, TextSize = 16, TextColor3 = C.HeatLow, Size = UDim2.new(0.75, 0, 0, 16), Parent = heatRow })
	local heatValue = Theme.label({ Font = F.Display, TextSize = 16, Size = UDim2.new(0.5, 0, 0, 16), Position = UDim2.fromScale(0.5, 0), TextXAlignment = Enum.TextXAlignment.Right, Parent = heatRow })
	local _, heatFill = Theme.bar({ Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 19), Parent = heatRow }, C.HeatLow)

	-- a police car is tailing you: a quiet blue chip, no numbers
	local tailRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 3, Visible = false, Parent = status })
	local tailChip = Theme.new("Frame", {
		BackgroundColor3 = C.Police,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(92, 20),
		Parent = tailRow,
	}, { Theme.corner(10) })
	Theme.label({ Text = "◉ TAILED", Font = F.Heavy, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = tailChip })
	Theme.caption("Drive clean", { Size = UDim2.new(1, -100, 0, 20), Position = UDim2.fromOffset(100, 0), Parent = tailRow })

	local wantedRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 4, Visible = false, Parent = status })
	local wantedChip = Theme.new("Frame", {
		BackgroundColor3 = C.Wanted,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(92, 20),
		Parent = wantedRow,
	}, { Theme.corner(10) })
	Theme.label({ Text = "★ WANTED", Font = F.Heavy, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = wantedChip })
	Theme.caption("Lose them", { Size = UDim2.new(1, -100, 0, 20), Position = UDim2.fromOffset(100, 0), Parent = wantedRow })
	Theme.caption("Bust", { Size = UDim2.new(0, 40, 0, 14), Position = UDim2.fromOffset(0, 28), Parent = wantedRow })
	local _, bustFill = Theme.bar({ Size = UDim2.new(1, -44, 0, 8), Position = UDim2.fromOffset(44, 31), Parent = wantedRow }, C.Police)

	-- other players: a load to get back, that they can come after you, and how much of a vest is left
	-- (PvpService). Only there when there's something to say
	local pvpRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 2, Visible = false, Parent = status })
	local pvpChip = Theme.new("Frame", { BorderSizePixel = 0, Size = UDim2.fromOffset(92, 20), Parent = pvpRow }, { Theme.corner(10) })
	local pvpText = Theme.label({ Font = F.Heavy, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = pvpChip })
	local pvpNote = Theme.caption("", { Size = UDim2.new(1, -100, 0, 20), Position = UDim2.fromOffset(100, 0), Parent = pvpRow })
	local function showPvp()
		local fair, vest = player:GetAttribute("PvpFair"), player:GetAttribute("Vest") :: number?
		local back = player:GetAttribute("TakeBackBy") :: number?
		local left = if back then math.max(0, math.ceil(back - workspace:GetServerTimeNow())) else 0
		-- (none of it counts in the arena)
		pvpRow.Visible = (fair ~= nil or vest ~= nil or left > 0) and not player:GetAttribute("Arena")
		if left > 0 then
			pvpText.Text, pvpChip.BackgroundColor3 = "ROBBED", C.Danger
			pvpNote.Text = string.format("Get it back · %d:%02d", left // 60, left % 60)
		elseif fair then
			local safe = player:GetAttribute("PvpSafe") == true
			local price, lasts = player:GetAttribute("Price") :: number?, (player:GetAttribute("PriceLeft") :: number?) or 0
			pvpText.Text, pvpChip.BackgroundColor3 = if safe then "SAFE HERE" elseif price then "HUNTED" else "EXPOSED", if safe then C.HeatLow else C.Danger
			local armor = if vest then ` · vest {vest}` else ""
			pvpNote.Text = (if price then string.format("%s · %d:%02d%s", Theme.money(price), lasts // 60, lasts % 60, if safe then " paused" else "") elseif safe then "No fighting" else "Players can attack") .. armor
		elseif vest then
			pvpText.Text, pvpChip.BackgroundColor3 = "VEST", C.Police
			pvpNote.Text = `{vest} left`
		end
	end
	for _, name in { "PvpFair", "PvpSafe", "Vest", "TakeBackBy", "Price", "PriceLeft", "Arena" } do
		player:GetAttributeChangedSignal(name):Connect(showPvp)
	end
	showPvp()
	task.spawn(function()
		while true do
			task.wait(1)
			if player:GetAttribute("TakeBackBy") then
				showPvp()
			end
		end
	end)

	-- objective pill, top center (clear of the car's dashboard, which sits there only while driving)
	objective = Theme.panel({
		Name = "Objective",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Visible = false,
		Parent = gui,
	})
	Theme.padding(16, 0).Parent = objective
	Theme.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 10),
		Parent = objective,
	})
	objectiveDot = Theme.new("Frame", { BorderSizePixel = 0, Size = UDim2.fromOffset(10, 10), LayoutOrder = 1, Parent = objective }, { Theme.corner(5) })
	objectiveLabel = Theme.label({ Font = F.Bold, TextSize = 16, TextTruncate = Enum.TextTruncate.None, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 40), LayoutOrder = 2, Parent = objective })
	local ask = Theme.button({
		Name = "WhatNow",
		Text = "What now?",
		Font = F.Bold,
		TextSize = 14,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		BackgroundColor3 = C.Accent,
		TextColor3 = C.OnAccent,
		LayoutOrder = 3,
		Parent = objective,
	})
	Theme.padding(10, 0).Parent = ask
	ask.Activated:Connect(function()
		onWhatNow()
	end)
	whatNow = ask
	pinnedPill = Theme.panel({
		Name = "PinnedFeat",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 26),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Visible = false,
		Parent = gui,
	})
	Theme.padding(12, 0).Parent = pinnedPill
	pinnedLabel = Theme.label({ Font = F.Bold, TextSize = 13, TextColor3 = Color3.fromRGB(255, 200, 80), TextTruncate = Enum.TextTruncate.None, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), Parent = pinnedPill })
	for _, name in { "Rank", "StreetRep", "Guide", "JailSeconds", "Escaped", "PinnedFeat" } do
		player:GetAttributeChangedSignal(name):Connect(showGoal)
	end
	local function watchSeat(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid then
			humanoid:GetPropertyChangedSignal("SeatPart"):Connect(showGoal)
		end
		showGoal()
	end
	player.CharacterAdded:Connect(watchSeat)
	if player.Character then
		task.spawn(watchSeat, player.Character)
	end

	-- ammo, bottom right above the phone button
	local ammo = Theme.panel({
		Name = "Ammo",
		Size = UDim2.fromOffset(140, 52),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -84),
		Visible = false,
		Parent = gui,
	})
	local ammoName = Theme.caption("Pistol", { Size = UDim2.new(1, -24, 0, 14), Position = UDim2.fromOffset(12, 8), Parent = ammo })
	local ammoValue = Theme.label({ Font = F.Mono, TextSize = 18, Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, 22), Parent = ammo })
	-- the key that aims (ScopeController)
	local aimKey = Theme.label({
		Name = "AimKey",
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 25),
		Size = UDim2.fromOffset(60, 18),
		Parent = ammo,
	})

	local function refresh()
		local heat = (player:GetAttribute("Heat") :: number?) or 0
		local bust = (player:GetAttribute("BustProgress") :: number?) or 0
		local wanted = player:GetAttribute("Wanted") == true
		local attention = (player:GetAttribute("PoliceAttention") :: string?) or ""
		local heatFraction = math.clamp(heat / Config.Heat.Max, 0, 1)
		local hotGoods = (player:GetAttribute("HotGoods") :: number?) or 0
		heatCaption.Text = if hotGoods > 0 then `HEAT · {hotGoods} HOT` else "HEAT"
		heatValue.Text = `{math.floor(heatFraction * 100)}%`
		TweenService:Create(heatFill, TweenInfo.new(0.3), {
			Size = UDim2.fromScale(heatFraction, 1),
			BackgroundColor3 = C.HeatLow:Lerp(C.HeatHigh, heatFraction),
		}):Play()
		wantedRow.Visible = wanted
		tailRow.Visible = attention == "tailed" and not wanted
		bustFill.Size = UDim2.fromScale(math.clamp(bust, 0, 1), 1)
		-- the panel's outline is the tell: blue while a patrol has an eye on you, red when wanted
		statusStroke.Color = if wanted then C.Wanted elseif attention ~= "" then C.Police else C.Ink
		statusStroke.Thickness = if wanted or attention == "tailed" then 4 else Theme.InkThickness
		heatCaption.TextColor3 = C.HeatLow:Lerp(C.HeatHigh, heatFraction)
	end
	-- (the yard's own panel takes its place: YardController)
	player:GetAttributeChangedSignal("YardBusy"):Connect(function()
		status.Visible = not player:GetAttribute("YardBusy")
	end)
	for _, attribute in { "HotGoods", "Heat", "Wanted", "BustProgress", "PoliceAttention" } do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	refresh()

	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local tool, weapon = Weapons.held(character)
		if tool and weapon and weapon.Kind ~= "melee" then
			ammo.Visible = true
			ammoName.Text = string.upper(weapon.Name)
			local input = UserInputService.PreferredInput
			aimKey.Visible = weapon.Kind == "gun" and input ~= Enum.PreferredInput.Touch and player:GetAttribute("Reloading") ~= true
			aimKey.Text = if input == Enum.PreferredInput.Gamepad then "LT · aim" else "Q · aim"
			-- riding, the phone's open over its usual place: above the dashboard instead
			local riding = SeatShooting.seatOf(player) ~= nil
			ammo.AnchorPoint = Vector2.new(if riding then 0 else 1, 1)
			ammo.Position = if riding then UDim2.new(0, 16, 1, -236) else UDim2.new(1, -16, 1, -84)
			ammoValue.Text = if weapon.Kind == "throw"
				then `{tool:GetAttribute("Left") or 0} left`
				elseif player:GetAttribute("Reloading") == true
				then "reloading…"
				else `{tool:GetAttribute("Ammo") or 0} / {tool:GetAttribute("MagazineSize") or 0}`
		else
			ammo.Visible = false
		end
	end)

	Remotes.event("Notice").OnClientEvent:Connect(onNotice)
end

return HudController
