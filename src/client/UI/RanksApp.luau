--!strict
-- The phone's Ranks app. Me: your rank, how far it is to the next, what to do now, and what each
-- rank unlocks. Server: everyone here, best first, with their contracts and bounty; tap someone
-- for their profile. Both are already public to every client (the Rank and StreetRep attributes
-- and leaderstats: ProgressionService, BountyService). Top 100: the most contracts delivered by
-- anyone, ever. Find: anyone who has played, by their exact username. Those two ask the server
-- (PublicStatsService). Me also has the player's bests, with their friends' best next to each
-- (BestsService, asked for when the app opens). Other players' evidence, cash and stashes are never shown. The rules are
-- in Shared/Goals. PhoneController builds it into a page and calls shown() / update().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Bests = require(ReplicatedStorage.Shared.Bests)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Types = require(ReplicatedStorage.Shared.Types)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local RANKS = Config.Progression.Ranks

local findPlayer = Remotes.func("FindPlayer")
local getTopPlayers = Remotes.func("GetTopPlayers")
local getBests = Remotes.func("GetBests")

local RanksApp = {}

-- what a card shows: `rank` is nil until their save loads, `bounty` nil where it isn't public
type Card = {
	userId: number,
	name: string,
	displayName: string,
	rank: string?,
	streetRep: number,
	contracts: number,
	bounty: number?,
}
type Hero = { frame: Frame, set: (Card) -> () }
type Row = { frame: TextButton, set: (number) -> () }

-- opens another of the phone's apps, and the stage of the job the player is on (PhoneController)
local openApp: (string) -> () = function() end
local jobStage: () -> string? = function()
	return nil
end

local titleLabel: TextLabel
local subtitle: TextLabel
local tabs: { [string]: TextButton } = {}
local tabBar: Frame
local views: { [string]: ScrollingFrame } = {}
local backButton: TextButton
local showing = "me"

local myHero: Hero
local nextTitle: TextLabel
local nextBody: TextLabel
local nextButton: TextButton
local nextApp = ""
local ladder: { { dot: Frame, name: TextLabel, need: TextLabel } } = {}

-- the bests card on Me: its rows, and when it was last asked for
local bestsCard: Frame
local bestsRows: { GuiObject } = {}
local bestsAsked = -math.huge
local KIND_WORDS: { [string]: string } = { backpack = "on foot", car = "by car", van = "by van", boat = "by boat", plane = "by plane" }

local rows: { [Player]: Row } = {}
local profileHero: Hero
-- whose profile is open: someone here, or someone from the top 100 (nil while it's looked up)
local profileOf: Player? = nil
local profileFrom = "server"
local profileText: TextLabel

-- the top 100: its rows, the line above them, and when it was last asked for
local boardText: TextLabel
local boardRows: { GuiObject } = {}
local boardShown = ""
local boardAsked = -math.huge

local searchBox: TextBox
local searchText: TextLabel
local searchHero: Hero
-- goes up with every lookup, so an answer that comes too late is dropped
local lookup = 0

local function stat(of: Player, name: string): number
	local stats = of:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild(name)
	return if value and value:IsA("IntValue") then value.Value else 0
end

local function standing(of: Player): Goals.Standing
	return {
		rank = of:GetAttribute("Rank"),
		streetRep = (of:GetAttribute("StreetRep") :: number?) or 0,
		contracts = stat(of, "Contracts"),
		name = of.DisplayName,
	}
end

-- A card in a page that grows to fit what's in it.
local function card(parent: Instance, order: number): Frame
	local frame = Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = parent,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = frame })
	return frame
end

local function text(parent: Instance, order: number, size: number, color: Color3): TextLabel
	return Theme.label({
		TextSize = size,
		TextColor3 = color,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, size + 2),
		LayoutOrder = order,
		Parent = parent,
	})
end

local function headshot(parent: Instance, size: number, at: UDim2): ImageLabel
	return Theme.new("ImageLabel", {
		BackgroundColor3 = P.Hairline,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size, size),
		Position = at,
		Parent = parent,
	}, { Theme.corner(size // 2) })
end

local function headshotOf(userId: number): string
	-- (test players in Studio have negative ids and no picture)
	return if userId > 0 then `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150` else ""
end

local function cardOf(of: Player): Card
	local s = standing(of)
	return {
		userId = of.UserId,
		name = of.Name,
		displayName = of.DisplayName,
		rank = s.rank :: string?,
		streetRep = s.streetRep,
		contracts = s.contracts,
		bounty = stat(of, "Bounty"),
	}
end

-- A player's card: their picture, name and rank, how far to the next, and their numbers.
local function hero(parent: Instance, order: number): Hero
	local frame = card(parent, order)
	local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 1, Parent = frame })
	local picture = headshot(head, 52, UDim2.new())
	local name = Theme.label({ Font = F.Bold, TextSize = 17, Size = UDim2.new(1, -62, 0, 20), Position = UDim2.fromOffset(62, 2), Parent = head })
	local handle = Theme.label({ TextSize = 11, TextColor3 = C.TextDim, Size = UDim2.new(1, -62, 0, 13), Position = UDim2.fromOffset(62, 21), Parent = head })
	local rankLabel = Theme.label({ Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -62, 0, 16), Position = UDim2.fromOffset(62, 35), Parent = head })
	local track = Theme.new("Frame", { BackgroundColor3 = P.Hairline, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 2, Parent = frame }, { Theme.corner(4) })
	local fill = Theme.new("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track }, { Theme.corner(4) })
	local progress = text(frame, 3, 12, C.TextDim)
	local numbers = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 4, Parent = frame })
	Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalFlex = Enum.UIFlexAlignment.Fill, SortOrder = Enum.SortOrder.LayoutOrder, Parent = numbers })
	local values: { [string]: TextLabel } = {}
	local bountyCell: Frame
	for i, caption in { "Contracts", "Street Rep", "Bounty" } do
		local cell = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 60, 1, 0), LayoutOrder = i, Parent = numbers })
		values[caption] = Theme.label({ Font = F.Bold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 18), Parent = cell })
		Theme.label({ Text = caption, TextSize = 11, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 13), Position = UDim2.fromOffset(0, 19), Parent = cell })
		bountyCell = cell
	end
	values.Bounty.TextColor3 = C.Wanted
	local function set(s: Card)
		local at = Goals.index(s.rank)
		local rank, following = RANKS[at], RANKS[at + 1]
		picture.Image = headshotOf(s.userId)
		name.Text = s.displayName
		handle.Text = `@{s.name}`
		rankLabel.Text = if s.rank then rank.Name else "Just arriving…"
		rankLabel.TextColor3 = if s.rank then rank.Color else C.TextDim
		fill.BackgroundColor3 = if following then following.Color else rank.Color
		fill.Size = UDim2.fromScale(Goals.progress(s.rank, s.streetRep), 1)
		progress.Text = if following then `{s.streetRep} / {following.StreetRep} Street Rep to {following.Name}` else "Top rank"
		values.Contracts.Text = Goals.short(s.contracts)
		values["Street Rep"].Text = Goals.short(s.streetRep)
		bountyCell.Visible = s.bounty ~= nil
		values.Bounty.Text = `${Goals.short(s.bounty or 0)}`
	end
	return { frame = frame, set = set }
end

---------------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------------

local show: (string) -> ()

local function paintMe()
	myHero.set(cardOf(player))
	local s = standing(player)
	local suggestion = Goals.suggest({
		rank = s.rank :: string?,
		streetRep = s.streetRep,
		contracts = s.contracts,
		dirtyCash = (player:GetAttribute("DirtyCash") :: number?) or 0,
		stage = jobStage(),
		guided = player:GetAttribute("Guide") == "active",
		jailed = player:GetAttribute("JailSeconds") ~= nil,
		escaped = player:GetAttribute("Escaped") ~= nil,
	})
	nextTitle.Text = suggestion.title
	nextBody.Text = suggestion.body
	nextButton.Text = suggestion.button
	nextButton.Visible = suggestion.app ~= ""
	nextApp = suggestion.app
	local at = Goals.index(s.rank)
	for i, rung in ladder do
		local reached = i <= at
		rung.dot.BackgroundTransparency = if reached then 0 else 1
		rung.name.TextTransparency = if reached then 0 else 0.35
		rung.need.Text = `{RANKS[i].StreetRep} rep`
		rung.need.TextColor3 = if reached then C.Cash else C.TextDim
	end
end

-- One best on the card: what it is across the top, and under it a note (how, or a friend's
-- best) with the player's own on the right.
local function bestLine(order: number, title: string, value: string, note: string?)
	local row = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order, Parent = bestsCard })
	Theme.label({ Text = title, TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 17), Parent = row })
	Theme.label({ Text = note or "", TextSize = 11, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -70, 0, 15), Position = UDim2.fromOffset(0, 18), Parent = row })
	Theme.label({ Text = value, Font = F.Bold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(0, 68, 0, 17), Position = UDim2.new(1, -68, 0, 17), Parent = row })
	table.insert(bestsRows, row)
end

local function paintBests(view: Types.BestsCard?)
	for _, row in bestsRows do
		row:Destroy()
	end
	table.clear(bestsRows)
	if not view then
		return
	end
	local function friendText(line: { name: string, value: number }?, show: (number) -> string): string?
		return if line then `{line.name}: {show(line.value)}` else nil
	end
	local any = false
	for i, route in view.routes do
		any = true
		local how = KIND_WORDS[route.kind] or ""
		bestLine(i, route.label, Bests.format(route.time), if route.friend and route.friendTime then `{how} · {route.friend} {Bests.format(route.friendTime)}` else how)
	end
	if view.escape > 0 then
		any = true
		bestLine(20, "Fastest escape from a chase", Bests.format(view.escape), friendText(view.friendEscape, Bests.format))
	end
	if view.streak > 1 then
		any = true
		bestLine(21, "Longest streak", `{view.streak} in a row`, friendText(view.friendStreak, function(n)
			return `{n} in a row`
		end))
	end
	if view.payout > 0 then
		any = true
		bestLine(22, "Biggest payout", Theme.money(view.payout), friendText(view.friendPayout, Theme.money))
	end
	if not any then
		local empty = text(bestsCard, 1, 12, C.TextDim)
		empty.Text = "Deliver a job to set your first best."
		table.insert(bestsRows, empty)
	end
end

-- Asks for the bests again if it's been a while.
local function loadBests()
	if os.clock() - bestsAsked < 20 then
		return
	end
	bestsAsked = os.clock()
	task.spawn(function()
		local ok, view = pcall(function()
			return getBests:InvokeServer()
		end)
		if ok and typeof(view) == "table" then
			paintBests(view)
		end
	end)
end

-- The parts every list row has: a button with a place number, a picture and a name. `right` is
-- the room kept for numbers on the right.
local function rowFrame(parent: Instance, userId: number, name: string, displayName: string, right: number): (TextButton, TextLabel)
	local frame = Theme.new("TextButton", {
		Name = name,
		Text = "",
		BackgroundColor3 = if userId == player.UserId then P.Raised else P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 50),
		Parent = parent,
	}, { Theme.corner(12) })
	local place = Theme.label({ Font = F.Bold, TextSize = 13, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(0, 26, 1, 0), Parent = frame })
	headshot(frame, 34, UDim2.fromOffset(26, 8)).Image = headshotOf(userId)
	Theme.label({ Text = displayName, Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -68 - right, 0, 17), Position = UDim2.fromOffset(68, 8), Parent = frame })
	return frame, place
end

local function rowFor(of: Player): Row
	local frame, place = rowFrame(views.server, of.UserId, of.Name, of.DisplayName, 70)
	local rankLabel = Theme.label({ TextSize = 12, Size = UDim2.new(1, -138, 0, 14), Position = UDim2.fromOffset(68, 26), Parent = frame })
	local function rightLabel(y: number, size: number, color: Color3): TextLabel
		return Theme.label({
			TextSize = size,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.fromOffset(62, size + 3),
			Position = UDim2.new(1, -70, 0, y),
			Parent = frame,
		})
	end
	local contracts = rightLabel(8, 13, C.Text)
	local bounty = rightLabel(26, 12, C.Wanted)
	frame.Activated:Connect(function()
		profileOf, profileFrom = of, "server"
		show("profile")
	end)
	local function set(order: number)
		local s = standing(of)
		local rank = RANKS[Goals.index(s.rank)]
		frame.LayoutOrder = order
		place.Text = tostring(order)
		rankLabel.Text = if s.rank then rank.Name else "Just arriving…"
		rankLabel.TextColor3 = if s.rank then rank.Color else C.TextDim
		contracts.Text = `{Goals.short(s.contracts)} {if s.contracts == 1 then "job" else "jobs"}`
		bounty.Text = `${Goals.short(stat(of, "Bounty"))}`
	end
	return { frame = frame, set = set }
end

local function paintServer()
	for of, row in rows do
		if of.Parent ~= Players then
			row.frame:Destroy()
			rows[of] = nil
		end
	end
	local here = Players:GetPlayers()
	local standings: { [Player]: Goals.Standing } = {}
	for _, of in here do
		standings[of] = standing(of)
	end
	table.sort(here, function(a, b)
		return Goals.above(standings[a], standings[b])
	end)
	for i, of in here do
		local row = rows[of] or rowFor(of)
		rows[of] = row
		row.set(i)
	end
end

-- How someone's rank compares with yours, in a line.
local function compare(userId: number, rankId: string?): string
	local mine, theirs = Goals.index(player:GetAttribute("Rank")), Goals.index(rankId)
	local apart = math.abs(theirs - mine)
	local ranks = if apart == 1 then "1 rank" else `{apart} ranks`
	return if userId == player.UserId
		then "This is what other players see."
		elseif theirs > mine then `They're {ranks} above you.`
		elseif theirs < mine then `You're {ranks} above them.`
		else "You hold the same rank."
end

local function showLookup(into: Hero, message: TextLabel, result: Types.PlayerLookup)
	local profile = result.profile
	into.frame.Visible = profile ~= nil
	if profile then
		into.set({
			userId = profile.userId,
			name = profile.name,
			displayName = profile.displayName,
			rank = profile.rank,
			streetRep = profile.streetRep,
			contracts = profile.contracts,
		})
		message.Text = if profile.hidden then "Only you can see this. Your stats are private." else compare(profile.userId, profile.rank)
	else
		message.Text = result.message or "No signal. Try again in a moment."
	end
end

-- Asks the server for someone's public stats, and shows them in `into` (or why not in `message`).
local function find(query: string | number, into: Hero, message: TextLabel)
	lookup += 1
	local mine = lookup
	into.frame.Visible = false
	message.Text = "Looking them up…"
	task.spawn(function()
		local ok, result = pcall(function()
			return findPlayer:InvokeServer(query)
		end)
		if lookup == mine then
			showLookup(into, message, if ok and typeof(result) == "table" then result else { ok = false })
		end
	end)
end

local PLACE_COLORS = { Color3.fromRGB(255, 204, 51), Color3.fromRGB(208, 214, 226), Color3.fromRGB(222, 148, 92) }

local function paintBoard(view: Types.BoardView)
	local entries = view.entries
	local place = nil
	local signature = ""
	for i, entry in entries do
		if entry.userId == player.UserId then
			place = i
		end
		signature ..= `{entry.userId}:{entry.contracts},`
	end
	boardText.Text = if not view.ok
		then "No signal. Trying again soon."
		elseif view.hidden then "You're keeping your stats private. Change that in Settings."
		elseif place then `You're number {place}!`
		elseif #entries == 0 then "Nobody's on the board yet. Deliver a contract to be the first."
		else "You're not on the board yet. Every contract you deliver counts." :: string
	if signature == boardShown then
		return
	end
	boardShown = signature
	for _, row in boardRows do
		row:Destroy()
	end
	table.clear(boardRows)
	for i, entry in entries do
		local frame, number = rowFrame(views.top, entry.userId, entry.name, entry.displayName, 48)
		frame.LayoutOrder = i + 1
		number.Text = tostring(i)
		number.TextColor3 = PLACE_COLORS[i] or C.TextDim
		Theme.label({ Text = `@{entry.name}`, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, -116, 0, 14), Position = UDim2.fromOffset(68, 26), Parent = frame })
		Theme.label({
			Text = Goals.short(entry.contracts),
			Font = F.Bold,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 40, 1, 0),
			Position = UDim2.new(1, -50, 0, 0),
			Parent = frame,
		})
		frame.Activated:Connect(function()
			profileOf, profileFrom = nil, "top"
			show("profile")
			find(entry.userId, profileHero, profileText)
		end)
		table.insert(boardRows, frame)
	end
end

-- Asks for the top 100 again if it's been a while (the server remembers it too).
local function loadBoard()
	if os.clock() - boardAsked < 30 then
		return
	end
	boardAsked = os.clock()
	if boardShown == "" then
		boardText.Text = "Loading…"
	end
	task.spawn(function()
		local ok, view = pcall(function()
			return getTopPlayers:InvokeServer()
		end)
		if ok and typeof(view) == "table" then
			paintBoard(view)
		elseif boardShown == "" then
			boardText.Text = "No signal. Trying again soon."
		end
	end)
end

local function search()
	local name = string.match(searchBox.Text, "^%s*(.-)%s*$") or ""
	if name ~= "" then
		find(name, searchHero, searchText)
	end
end

local SUBTITLES: { [string]: string } = {
	me = "Where you stand, and what's next",
	top = "Most contracts delivered, ever",
	search = "Look up anyone who's played",
}

local function paint()
	if showing == "me" then
		paintMe()
	elseif showing == "server" then
		paintServer()
	elseif showing == "top" then
		loadBoard()
	elseif showing == "profile" and profileOf then
		local of = profileOf
		if of.Parent ~= Players then
			-- they left while their profile was open
			show("server")
			return
		end
		profileHero.frame.Visible = true
		profileHero.set(cardOf(of))
		profileText.Text = compare(of.UserId, of:GetAttribute("Rank") :: string?)
	end
	local count = #Players:GetPlayers()
	titleLabel.Text = if showing == "profile" then "Profile" else "Ranks"
	subtitle.Text = SUBTITLES[showing] or (if count == 1 then "Only you here right now" else `{count} players here, best first`)
end

show = function(name: string)
	showing = name
	-- (an answer still on its way belongs to the page that asked)
	lookup += 1
	for id, view in views do
		view.Visible = id == name
	end
	for id, tab in tabs do
		local on = id == name
		tab.BackgroundColor3 = if on then P.Hairline else P.Card
		tab.TextColor3 = if on then C.Text else C.TextDim
	end
	local profile = name == "profile"
	tabBar.Visible = not profile
	subtitle.Visible = not profile
	backButton.Visible = profile
	paint()
end

---------------------------------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------------------------------

local function scroller(page: Frame, name: string, gap: number): ScrollingFrame
	local view = Theme.new("ScrollingFrame", {
		Name = name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -20, 1, -96),
		Position = UDim2.fromOffset(14, 96),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.TextDim,
		Visible = false,
		Parent = page,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, gap), Parent = view })
	Theme.new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = view })
	return view
end

-- `open` shows another app; `stage` says how far along the player's job is (nil: no job).
function RanksApp.build(page: Frame, open: (string) -> (), stage: () -> string?)
	openApp, jobStage = open, stage
	local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
	titleLabel = Theme.label({ Text = "Ranks", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, 0, 0, 28), Parent = header })
	subtitle = Theme.label({ TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })

	tabBar = Theme.new("Frame", { Name = "Tabs", BackgroundColor3 = P.Card, BorderSizePixel = 0, Size = UDim2.new(1, -28, 0, 30), Position = UDim2.fromOffset(14, 58), Parent = page }, { Theme.corner(10) })
	-- (as wide as their names need)
	local at = 2
	for _, tab in { { id = "me", name = "Me", width = 40 }, { id = "server", name = "Server", width = 60 }, { id = "top", name = "Top 100", width = 66 }, { id = "search", name = "Find", width = 48 } } do
		local button = Theme.new("TextButton", {
			Name = tab.name,
			Text = tab.name,
			Font = F.Bold,
			TextSize = 13,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Size = UDim2.new(0, tab.width, 1, -4),
			Position = UDim2.fromOffset(at, 2),
			Parent = tabBar,
		}, { Theme.corner(8) })
		button.Activated:Connect(function()
			show(tab.id)
		end)
		tabs[tab.id] = button
		at += tab.width
	end
	backButton = Theme.button({
		Name = "Back",
		Text = "Back",
		TextSize = 13,
		BackgroundColor3 = P.Card,
		TextColor3 = P.Accent,
		Size = UDim2.new(1, -28, 0, 30),
		Position = UDim2.fromOffset(14, 50),
		Visible = false,
		Parent = page,
	})
	backButton.Activated:Connect(function()
		show(profileFrom)
	end)

	-- Me
	views.me = scroller(page, "MePage", 10)
	myHero = hero(views.me, 1)
	local now = card(views.me, 2)
	Theme.caption("What to do next", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = now })
	nextTitle = text(now, 2, 16, C.Text)
	nextBody = text(now, 3, 12, C.TextDim)
	nextButton = Theme.button({ Name = "Next", TextSize = 13, Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = P.Accent, TextColor3 = P.OnAccent, LayoutOrder = 4, Parent = now })
	nextButton.Activated:Connect(function()
		if nextApp ~= "" then
			openApp(nextApp)
		end
	end)
	-- (the Feats app opens from here)
	local feats = card(views.me, 3)
	Theme.caption("Feats", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = feats })
	text(feats, 2, 12, C.TextDim).Text = "Titles and looks you earn by doing things worth doing."
	local toFeats = Theme.button({ Name = "Feats", Text = "Open Feats", TextSize = 13, Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = P.Accent, TextColor3 = P.OnAccent, LayoutOrder = 3, Parent = feats })
	toFeats.Activated:Connect(function()
		openApp("feats")
	end)
	bestsCard = card(views.me, 4)
	Theme.caption("Your bests", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 0, Parent = bestsCard })
	local steps = card(views.me, 5)
	Theme.caption("Ranks and what they unlock", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = steps })
	-- (each rank sits close to its own line, with the gap above it)
	;(steps:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Padding = UDim.new(0, 1)
	for i, rank in RANKS do
		local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = i * 2, Parent = steps })
		local dot = Theme.new("Frame", { BackgroundColor3 = rank.Color, BorderSizePixel = 0, Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(2, 12), Parent = head }, { Theme.corner(5) })
		Theme.new("UIStroke", { Color = rank.Color, Thickness = 1.5, Parent = dot })
		local name = Theme.label({ Text = rank.Name, Font = F.Bold, TextSize = 14, TextColor3 = rank.Color, Size = UDim2.new(1, -92, 0, 18), Position = UDim2.fromOffset(22, 8), Parent = head })
		local need = Theme.label({ TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(70, 18), Position = UDim2.new(1, -70, 0, 8), Parent = head })
		local lines = {}
		for _, line in Unlocks.list(rank.Id) do
			table.insert(lines, `<font color="#{C.Text:ToHex()}">{line.title}</font>  {line.text}`)
		end
		local all = text(steps, i * 2 + 1, 12, C.TextDim)
		all.RichText = true
		all.LineHeight = 1.25
		all.Text = table.concat(lines, "\n")
		Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 22), PaddingBottom = UDim.new(0, 6), Parent = all })
		table.insert(ladder, { dot = dot, name = name, need = need })
	end

	-- Server, and the profile of whoever is tapped in it
	views.server = scroller(page, "ServerPage", 6)
	views.profile = scroller(page, "ProfilePage", 10)
	profileHero = hero(views.profile, 1)
	profileText = text(views.profile, 2, 13, C.TextDim)
	profileText.TextXAlignment = Enum.TextXAlignment.Center

	views.top = scroller(page, "TopPage", 6)
	boardText = text(views.top, 1, 13, C.TextDim)

	-- Find
	views.search = scroller(page, "FindPage", 10)
	local bar = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 1, Parent = views.search })
	searchBox = Theme.new("TextBox", {
		Name = "Username",
		Text = "",
		PlaceholderText = "Exact username",
		PlaceholderColor3 = C.TextDim,
		Font = F.Body,
		TextSize = 14,
		TextColor3 = C.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		BackgroundColor3 = P.Raised,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -64, 1, 0),
		Parent = bar,
	}, { Theme.corner(10), Theme.padding(10, 0) })
	local go = Theme.button({ Name = "Go", Text = "Find", TextSize = 13, Size = UDim2.new(0, 54, 1, 0), Position = UDim2.new(1, -56, 0, 0), BackgroundColor3 = P.Accent, TextColor3 = P.OnAccent, Parent = bar })
	go.Activated:Connect(search)
	searchBox.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			search()
		end
	end)
	searchHero = hero(views.search, 2)
	searchHero.frame.Visible = false
	searchText = text(views.search, 3, 13, C.TextDim)
	searchText.TextXAlignment = Enum.TextXAlignment.Center
	searchText.Text = "Type someone's Roblox username, the one after the @."
	show("me")
end

-- Always opens on your own page.
function RanksApp.shown()
	show("me")
	loadBests()
end

function RanksApp.update(_dt: number)
	paint()
end

return RanksApp
