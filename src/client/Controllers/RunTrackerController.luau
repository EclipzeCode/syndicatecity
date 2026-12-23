--!strict
-- The run tracker: a small strip under the objective while the player carries cargo, showing only
-- what applies to this job. The clock counts down to the target time, SMOOTH and UNSEEN stay lit
-- until a crash or a tail, and cargo that loses value shows how much of the pay is left.
--
-- The hot streak's pot is on it too, for as long as there is one (the Streak and StreakPot
-- attributes, StreakService): while carrying cargo that's what's at stake.
--
-- The server sends the run's state when it changes ("RunUpdated"); the clock and the pay left are
-- worked out here from the same rules (shared/RunRules).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local Theme = require(script.Parent.Parent.UI.Theme)

local C = Theme.Colors
local TICK = 0.2

local RunTrackerController = {}

local strip: Frame
local chips: { [string]: TextLabel } = {}
local current: Types.RunView? = nil

local function chip(name: string, order: number)
	chips[name] = Theme.label({
		Name = name,
		Font = Theme.Fonts.Heavy,
		TextSize = 13,
		RichText = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		LayoutOrder = order,
		Parent = strip,
	})
end

-- nil text hides the chip; a bonus that's gone is struck through and dimmed
local function show(name: string, text: string?, color: Color3?, gone: boolean?)
	local label = chips[name]
	label.Visible = text ~= nil
	if text then
		label.Text = if gone then `<s>{text}</s>` else text
		label.TextColor3 = if gone then C.TextDim else color or C.Text
		label.TextTransparency = if gone then 0.35 else 0
	end
end

-- Returns whether there's a pot to show.
local function showStreak(): boolean
	local player = Players.LocalPlayer
	local pot = (player:GetAttribute("StreakPot") :: number?) or 0
	show("Streak", if pot > 0 then `STREAK ×{player:GetAttribute("Streak") or 0}  {Theme.money(pot)}` else nil, C.HeatLow)
	return pot > 0
end

local function refresh()
	local streak = showStreak()
	local run = current
	-- who the player is on a job with (PartnerService)
	local partner = Players.LocalPlayer:GetAttribute("Partner")
	-- (a host with a crew of several: how many, rather than every name)
	local crewSize = Players.LocalPlayer:GetAttribute("CrewSize") :: number?
	if partner and crewSize then
		partner = `{crewSize} OTHERS`
	elseif partner and utf8.len(partner) and (utf8.len(partner) :: number) > 12 then
		partner = string.sub(partner, 1, utf8.offset(partner, 12) :: number - 1) .. "…"
	end
	-- (and what being a good team adds to the next job)
	local team = (Players.LocalPlayer:GetAttribute("TeamShare") :: number?) or 0
	show("Partner", if partner then `WITH {string.upper(tostring(partner))}{if team > 0 then ` +{math.round(team * 100)}%` else ""}` else nil, C.Accent)
	-- one of the two was arrested: how long there is to finish for both
	local finishBy = Players.LocalPlayer:GetAttribute("FinishBy") :: number?
	local finish = if finishBy then finishBy - workspace:GetServerTimeNow() else 0
	show("Finish", if finish > 0 then `FINISH {RunRules.clock(finish)}` else nil, C.Danger)
	if not run then
		for _, name in { "Chased", "Cargo", "Clock", "Smooth", "Unseen" } do
			show(name, nil)
		end
		strip.Visible = streak or partner ~= nil or finish > 0
		return
	end
	local now = workspace:GetServerTimeNow()
	local elapsed = RunRules.elapsed(run, now)
	local left = run.target - elapsed
	local trait = RunRules.get(run.trait)
	local timed = trait ~= nil and trait.Id == "timed"

	if trait and trait.CutsPay then
		local worth = RunRules.condition(run.trait, run.crashes, elapsed, run.target, run.harm)
		local fuse = Players.LocalPlayer:GetAttribute("Fuse")
		show("Cargo", if trait.Id == "ticking" and typeof(fuse) == "number" then `TICKING {fuse}` else `{string.upper(trait.Name)} {math.round(worth * 100)}%`, if worth < 1 then C.Danger else trait.Color)
	else
		show("Cargo", nil)
	end
	-- the clock matters for the bonus, and for timed cargo after it
	if Config.Runs.Bonuses or timed then
		local late = left < 0
		show("Clock", if late then `LATE +{RunRules.clock(-left)}` else `FAST {RunRules.clock(left)}`, if left < 15 then C.HeatLow else C.Cash, late and not timed)
	else
		show("Clock", nil)
	end
	show("Smooth", if Config.Runs.Bonuses and RunRules.isDriven(run.kind) then "SMOOTH" else nil, C.Cash, run.crashes > 0)
	show("Unseen", if Config.Runs.Bonuses then "UNSEEN" else nil, C.Cash, run.spotted)
	-- someone's after the player, or whoever they're working with (RetaliationService)
	local mate = Players:GetPlayerByUserId((Players.LocalPlayer:GetAttribute("PartnerId") :: number?) or 0)
	show("Chased", if Players.LocalPlayer:GetAttribute("HuntedBy") or (mate and mate:GetAttribute("HuntedBy")) then "CHASED" else nil, C.Danger)
	local any = false
	for _, label in chips do
		any = any or label.Visible
	end
	strip.Visible = any
end

function RunTrackerController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "RunTracker",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	strip = Theme.panel({
		Name = "Strip",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		AnchorPoint = Vector2.new(0.5, 0),
		-- just under the objective pill (HudController)
		Position = UDim2.new(0.5, 0, 0, 64),
		Visible = false,
		Parent = gui,
	})
	Theme.padding(14, 0).Parent = strip
	Theme.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 14),
		Parent = strip,
	})
	chip("Finish", -1)
	chip("Chased", 0)
	chip("Cargo", 1)
	chip("Clock", 2)
	chip("Smooth", 3)
	chip("Unseen", 4)
	chip("Streak", 5)
	chip("Partner", 6)
	for _, name in { "Streak", "StreakPot", "HuntedBy", "Partner", "CrewSize", "TeamShare", "FinishBy" } do
		Players.LocalPlayer:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	Remotes.event("RunUpdated").OnClientEvent:Connect(function(run: Types.RunView?)
		current = run
		refresh()
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			if current or Players.LocalPlayer:GetAttribute("FinishBy") then
				refresh()
			end
		end
	end)
end

return RunTrackerController
