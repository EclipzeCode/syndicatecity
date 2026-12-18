--!strict
-- Measures how the core loop holds up, for comparing one build of the game with the next: how each
-- run ended and how long it took, how soon the player took another, and how many they delivered
-- before leaving. (Roblox's own dashboard already has session length and retention.)
--
-- It only listens to job updates (JobService.onStatus) and logs custom events (see Analytics):
--   RunEnded, NextJob, SessionJobs

local Players = game:GetService("Players")

local Analytics = require(script.Parent.Parent.Analytics)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local RunStatsService = {}

type Session = {
	-- contracts delivered since they joined
	delivered: number,
	-- the run they're on: when they took it, and its fields
	startedAt: number?,
	kind: string,
	tier: string,
	-- when and how their last run ended, until they take another
	endedAt: number?,
	outcome: string,
}

-- the job updates that end a run
local ENDS: { [string]: boolean } = { delivered = true, failed = true, busted = true, canceled = true }

local sessions: { [Player]: Session } = {}

local function sessionOf(player: Player): Session
	local session = sessions[player]
	if not session then
		session = { delivered = 0, kind = "", tier = "", outcome = "" }
		sessions[player] = session
	end
	return session
end

local function seconds(since: number): number
	return math.round(os.clock() - since)
end

local function endRun(player: Player, session: Session, outcome: string)
	local startedAt = session.startedAt
	if not startedAt then
		return
	end
	Analytics.event(player, "RunEnded", seconds(startedAt), { outcome, session.kind, session.tier })
	session.startedAt = nil
	session.endedAt, session.outcome = os.clock(), outcome
	if outcome == "delivered" then
		session.delivered += 1
	end
end

local function onJob(player: Player, status: string, contract: Types.Contract?)
	if status == "accepted" and contract then
		local session = sessionOf(player)
		-- the guided first job is told apart: it's shorter than any other
		session.kind = if contract.starter then "first" else JobKinds.of(contract.kind).Id
		session.tier = contract.tier or ""
		if session.endedAt then
			Analytics.event(player, "NextJob", seconds(session.endedAt), { session.outcome, session.kind })
			session.endedAt = nil
		end
		session.startedAt = os.clock()
	elseif ENDS[status] and sessions[player] then
		-- (a delivery can settle as the player leaves, just before finish: it still counts)
		endRun(player, sessions[player], status)
	end
end

local function finish(player: Player)
	local session = sessionOf(player)
	local midRun = session.startedAt ~= nil
	endRun(player, session, "left")
	Analytics.event(player, "SessionJobs", session.delivered, {
		tostring(player:GetAttribute("Rank") or ""),
		if midRun then "mid-run" else "between runs",
	})
	sessions[player] = nil
end

-- Logs the player's session as if they had left, and starts another. Tests only.
function RunStatsService.debugFinish(player: Player)
	finish(player)
end

function RunStatsService.init()
	JobService.onStatus(onJob)
	-- (only players whose save loaded: nobody else could have taken a job)
	PlayerDataService.onLeaving(finish)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
end

return RunStatsService
