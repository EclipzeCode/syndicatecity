--!strict
-- The phone's Ranks app. Me: your rank, how far it is to the next, what to do now, and what each
-- rank unlocks. Server: everyone here, best first, with their contracts and bounty; tap someone
-- for their profile. Everything shown is already public to every client (the Rank and StreetRep
-- attributes and leaderstats: ProgressionService, BountyService), so there's nothing to ask the
-- server for. Other players' evidence, cash and stashes are never shown. The rules are in
-- Shared/Goals. PhoneController builds it into a page and calls shown() / update().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local RANKS = Config.Progression.Ranks

local RanksApp = {}

type Hero = { frame: Frame, set: (Player) -> () }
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

local rows: { [Player]: Row } = {}
local profileHero: Hero
-- whose profile is open
local profileOf: Player? = nil
local profileText: TextLabel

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

local function headshotOf(of: Player): string
	-- (test players in Studio have negative ids and no picture)
	return if of.UserId > 0 then `rbxthumb://type=AvatarHeadShot&id={of.UserId}&w=150&h=150` else ""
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
	local values: { [string]: TextLabel } = {}
	for i, caption in { "Contracts", "Street Rep", "Bounty" } do
		local x = UDim2.fromScale((i - 1) / 3, 0)
		values[caption] = Theme.label({ Font = F.Bold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1 / 3, 0, 0, 18), Position = x, Parent = numbers })
		Theme.label({ Text = caption, TextSize = 11, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1 / 3, 0, 0, 13), Position = x + UDim2.fromOffset(0, 19), Parent = numbers })
	end
	values.Bounty.TextColor3 = C.Wanted
	local function set(of: Player)
		local s = standing(of)
		local at = Goals.index(s.rank)
		local rank, following = RANKS[at], RANKS[at + 1]
		picture.Image = headshotOf(of)
		name.Text = of.DisplayName
		handle.Text = `@{of.Name}`
		rankLabel.Text = if s.rank then rank.Name else "Just arriving…"
		rankLabel.TextColor3 = if s.rank then rank.Color else C.TextDim
		fill.BackgroundColor3 = if following then following.Color else rank.Color
		fill.Size = UDim2.fromScale(Goals.progress(s.rank, s.streetRep), 1)
		progress.Text = if following then `{s.streetRep} / {following.StreetRep} Street Rep to {following.Name}` else "Top rank"
		values.Contracts.Text = Goals.short(s.contracts)
		values["Street Rep"].Text = Goals.short(s.streetRep)
		values.Bounty.Text = `${Goals.short(stat(of, "Bounty"))}`
	end
	return { frame = frame, set = set }
end

---------------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------------

local show: (string) -> ()

local function paintMe()
	myHero.set(player)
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
		rung.need.Text = if i == at then "You" elseif reached then "Done" else `{RANKS[i].StreetRep} rep`
		rung.need.TextColor3 = if i == at then RANKS[i].Color else C.TextDim
	end
end

local function rowFor(of: Player): Row
	local frame = Theme.new("TextButton", {
		Name = of.Name,
		Text = "",
		BackgroundColor3 = if of == player then P.Raised else P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 50),
		Parent = views.server,
	}, { Theme.corner(12) })
	local place = Theme.label({ Font = F.Bold, TextSize = 13, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(0, 24, 1, 0), Parent = frame })
	headshot(frame, 34, UDim2.fromOffset(26, 8)).Image = headshotOf(of)
	Theme.label({ Text = of.DisplayName, Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -138, 0, 17), Position = UDim2.fromOffset(68, 8), Parent = frame })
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
		profileOf = of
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

local function paintProfile(of: Player)
	profileHero.set(of)
	local mine, theirs = Goals.index(player:GetAttribute("Rank")), Goals.index(of:GetAttribute("Rank"))
	local apart = math.abs(theirs - mine)
	local ranks = if apart == 1 then "1 rank" else `{apart} ranks`
	profileText.Text = if of == player
		then "This is what other players see."
		elseif theirs > mine then `They're {ranks} above you.`
		elseif theirs < mine then `You're {ranks} above them.`
		else "You hold the same rank."
end

local function paint()
	if showing == "me" then
		paintMe()
	elseif showing == "server" then
		paintServer()
	else
		local of = profileOf
		if not of or of.Parent ~= Players then
			-- they left while their profile was open
			show("server")
			return
		end
		paintProfile(of)
	end
	local count = #Players:GetPlayers()
	titleLabel.Text = if showing == "profile" then "Profile" else "Ranks"
	subtitle.Text = if showing == "me"
		then "Where you stand, and what's next"
		elseif count == 1 then "Only you here right now"
		else `{count} players here, best first`
end

show = function(name: string)
	showing = name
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
	for i, tab in { { id = "me", name = "Me" }, { id = "server", name = "Server" } } do
		local button = Theme.new("TextButton", {
			Name = tab.name,
			Text = tab.name,
			Font = F.Bold,
			TextSize = 14,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Size = UDim2.new(0.5, -4, 1, -4),
			Position = UDim2.new((i - 1) / 2, 2, 0, 2),
			Parent = tabBar,
		}, { Theme.corner(8) })
		button.Activated:Connect(function()
			show(tab.id)
		end)
		tabs[tab.id] = button
	end
	backButton = Theme.button({
		Name = "Back",
		Text = "Back to Server",
		TextSize = 13,
		BackgroundColor3 = P.Card,
		TextColor3 = P.Accent,
		Size = UDim2.new(1, -28, 0, 30),
		Position = UDim2.fromOffset(14, 50),
		Visible = false,
		Parent = page,
	})
	backButton.Activated:Connect(function()
		show("server")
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
	local steps = card(views.me, 3)
	Theme.caption("Ranks and what they unlock", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = steps })
	-- (each rank sits close to its own line, with the gap above it)
	;(steps:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Padding = UDim.new(0, 1)
	for i, rank in RANKS do
		local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = i * 2, Parent = steps })
		local dot = Theme.new("Frame", { BackgroundColor3 = rank.Color, BorderSizePixel = 0, Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(2, 12), Parent = head }, { Theme.corner(5) })
		Theme.new("UIStroke", { Color = rank.Color, Thickness = 1.5, Parent = dot })
		local name = Theme.label({ Text = rank.Name, Font = F.Bold, TextSize = 14, TextColor3 = rank.Color, Size = UDim2.new(1, -92, 0, 18), Position = UDim2.fromOffset(22, 8), Parent = head })
		local need = Theme.label({ TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(70, 18), Position = UDim2.new(1, -70, 0, 8), Parent = head })
		text(steps, i * 2 + 1, 12, C.TextDim).Text = Goals.unlocks(rank.Id)
		table.insert(ladder, { dot = dot, name = name, need = need })
	end

	-- Server, and the profile of whoever is tapped in it
	views.server = scroller(page, "ServerPage", 6)
	views.profile = scroller(page, "ProfilePage", 10)
	profileHero = hero(views.profile, 1)
	profileText = text(views.profile, 2, 13, C.TextDim)
	profileText.TextXAlignment = Enum.TextXAlignment.Center
	show("me")
end

-- Always opens on your own page.
function RanksApp.shown()
	show("me")
end

function RanksApp.update(_dt: number)
	paint()
end

return RanksApp
