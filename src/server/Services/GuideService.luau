--!strict
-- The guided first job. A player whose save says they've never done it (Data.guide == "") gets one
-- hand-picked contract (JobService's starter job: a fixed short route, no scam, no impostor, no
-- police interest), and the client walks them through it (GuideController, which reads the Guide
-- player attribute: "active", or "done"). Delivering any contract or pressing Skip ends it for good.
--
-- Each step is also logged to the onboarding funnel, so the dashboard shows where new players stop.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local GuideService = {}

-- the funnel's steps, in order. Don't renumber them: the dashboard compares them over time
local STEPS = { "Ready to play", "Opened Contracts", "Accepted first job", "Picked up cargo", "Delivered first job" }
local STEP_OF: { [string]: number } = { viewed = 2, accepted = 3, pickedUp = 4, delivered = 5 }

-- the furthest step each guided player has reached
local reached: { [Player]: number } = {}

local function reach(player: Player, step: number)
	local from = reached[player]
	if not from or step <= from then
		return
	end
	-- (a step that was passed without being seen still counts, or the funnel would show a gap)
	for i = from + 1, step do
		task.spawn(pcall, function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, i, STEPS[i])
		end)
	end
	reached[player] = step
end

function GuideService.isActive(player: Player): boolean
	return reached[player] ~= nil
end

local function finish(player: Player, how: "done" | "skipped")
	if not reached[player] then
		return
	end
	if how == "skipped" then
		Analytics.event(player, "GuideSkipped", reached[player])
	end
	reached[player] = nil
	JobService.setGuided(player, false)
	local data = PlayerDataService.get(player)
	if data then
		data.guide = how
	end
	player:SetAttribute("Guide", "done")
end

local function begin(player: Player)
	reached[player] = 0
	JobService.setGuided(player, true)
	player:SetAttribute("Guide", "active")
	-- they're only ready once the game has loaded on their device and any pre-roll ad has ended
	task.spawn(function()
		while player.Parent == Players and player.Presence ~= Enum.PlayerPresence.Connected do
			player:GetPropertyChangedSignal("Presence"):Wait()
		end
		reach(player, 1)
	end)
end

local function onJob(player: Player, status: string, _contract: Types.Contract?)
	local step = STEP_OF[status]
	if step then
		reach(player, step)
	end
	if status == "delivered" then
		finish(player, "done")
	end
end

-- Ends the guide for the player, as their Skip button does.
function GuideService.skip(player: Player)
	finish(player, "skipped")
end

-- Starts the guide over, as for a brand-new player. Tests only.
function GuideService.debugRestart(player: Player)
	local data = PlayerDataService.get(player)
	if data then
		data.guide = ""
		begin(player)
	end
end

-- How far through the funnel the player is (nil: not being guided). Tests only.
function GuideService.debugStep(player: Player): number?
	return reached[player]
end

function GuideService.init()
	JobService.onStatus(onJob)
	Remotes.event("SkipGuide").OnServerEvent:Connect(GuideService.skip)
	PlayerDataService.onLoaded(function(player, data)
		if data.guide == "" then
			begin(player)
		else
			player:SetAttribute("Guide", "done")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		reached[player] = nil
	end)
end

return GuideService
