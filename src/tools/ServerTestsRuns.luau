-- Tests for what makes each run different (the loop rework), apart from Tools.ServerTests and
-- ServerTestsV04 because Studio caps a script's source at 200,000 characters. ServerTests passes
-- in its helpers and runs what this returns.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Analytics = require(ServerScriptService.Server.Analytics)

return function(helpers)
	local check, teleport = helpers.check, helpers.teleport

	-- What's logged about each run: how it ended, the gap to the next, and the session's total.
	local function runStatsTests(services, player)
		local Jobs, Stats = services.JobService, services.RunStatsService
		local function last(name)
			local events = Analytics.debugRecent(name)
			return events[#events]
		end
		-- (job updates reach the service through task.spawn, which runs at once)
		Jobs.debugFail(player)
		Stats.debugFinish(player)

		local before = last("NextJob")
		check("a job is taken", Jobs.debugAccept(player) == true)
		check("the session's first job has no gap before it", last("NextJob") == before)
		task.wait(1.2)
		Jobs.debugFail(player)
		local run = last("RunEnded")
		check("a failed run is logged", run and run.player == player and run.fields[1] == "failed" and run.fields[2] == "car", run and table.concat(run.fields, ","))
		check("with how long it took", run and run.value >= 1 and run.value <= 3, run and run.value)
		Jobs.debugFail(player)
		check("and only once", last("RunEnded") == run)

		task.wait(1.2)
		Jobs.debugAccept(player)
		local gap = last("NextJob")
		check("so is the gap to the next job", gap ~= before and gap.value >= 1 and gap.value <= 3 and gap.fields[1] == "failed", gap and gap.value)
		Jobs.debugLoad(player)
		Jobs.bust(player)
		run = last("RunEnded")
		check("an arrest is told apart", run.fields[1] == "busted", run.fields[1])

		Jobs.debugAccept(player)
		Jobs.debugLoad(player)
		local contract = Jobs.debugActive(player)
		for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(player, part.Position)
			end
		end
		task.wait(0.2)
		Jobs.debugDropoff(player)
		run = last("RunEnded")
		check("so is a delivery", run.fields[1] == "delivered", run.fields[1])
		Stats.debugFinish(player)
		local session = last("SessionJobs")
		check("leaving logs the deliveries this session", session and session.value == 1 and session.fields[2] == "between runs", session and session.value)

		Jobs.debugAccept(player)
		Stats.debugFinish(player)
		session = last("SessionJobs")
		check("leaving mid-run counts as a run that ended", last("RunEnded").fields[1] == "left" and session.value == 0 and session.fields[2] == "mid-run")
		Jobs.debugFail(player)
		check("a run from the last session isn't logged again", last("RunEnded").fields[1] == "left", last("RunEnded").fields[1])
	end

	return { runStatsTests = runStatsTests }
end
