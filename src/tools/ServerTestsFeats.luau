-- Tests for the feats and titles (Shared/Feats, FeatService). ServerTests passes in its helpers;
-- Debug:Invoke("feat tests") runs these alone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Analytics = require(ServerScriptService.Server.Analytics)

return function(helpers)
	local check = helpers.check

	local function ruleTests()
		local ids, names, rewards, titles, looks = {}, {}, {}, 0, 0
		local sound = true
		for _, feat in Feats.List do
			sound = sound and not ids[feat.id] and not names[feat.name] and not rewards[feat.reward.name]
			ids[feat.id], names[feat.name], rewards[feat.reward.name] = true, true, true
			sound = sound and feat.goal >= 1 and table.find(Feats.Groups, feat.group) ~= nil and (feat.reward.title ~= nil) ~= (feat.reward.look ~= nil)
			titles += if feat.reward.title then 1 else 0
			looks += if feat.reward.look then 1 else 0
		end
		check("every feat has its own name and gives one thing nothing else does", sound)
		check("some of them give a look, the rest a title", looks >= 14 and titles == #Feats.List - looks, `{looks}, {titles}`)
		local state = Feats.new()
		check("nothing's done to begin with", not Feats.isDone(state, "smooth") and Feats.progress(state, "smooth") == 0)
		check("getting on with one", not Feats.reach(state, "smooth", 4, 100) and Feats.progress(state, "smooth") == 4)
		check("it never goes back", not Feats.reach(state, "smooth", 2, 100) and Feats.progress(state, "smooth") == 4)
		state.pinned = "smooth"
		check("finishing it", Feats.reach(state, "smooth", 12, 100) and Feats.isDone(state, "smooth") and Feats.progress(state, "smooth") == 10)
		check("only once", not Feats.reach(state, "smooth", 12, 200) and state.done.smooth == 100)
		check("a finished one comes unpinned", state.pinned == "")
		check("unknown ones do nothing", not Feats.reach(state, "nonsense", 5, 100) and Feats.get("nonsense") == nil and Feats.get(4) == nil)
		check("looks know the feat they come from", (Feats.forLook("finish.pearl") :: any).id == "supercars" and Feats.forLook("finish.matte") == nil)
	end

	local function liveTests(services, player)
		local FeatService, Jobs = services.FeatService, services.JobService
		local data = services.PlayerDataService.get(player)
		local saved = { feats = data.feats, contracts = data.contractsDone, cars = data.cars, owned = data.hideouts.owned, bests = data.bests, streak = data.streak }
		local rep, rank = services.ProgressionService.streetRep(player), services.ProgressionService.rank(player).Id
		services.GuideService.skip(player)
		services.HeatService.clear(player)
		services.PoliceService.debugReset(player)
		FeatService.debugReset(player)
		data.contractsDone, data.cars = 0, {}
		data.hideouts.owned = {}
		data.bests = { routes = {}, recent = {}, payout = 0, streak = 0, escape = 0 }
		data.streak = { count = 0, pot = 0 }
		services.ProgressionService.debugSet(player, 400, "captain")
		local function progress(id)
			return Feats.progress(data.feats, id)
		end

		-- from the save
		data.contractsDone = 7
		local view = FeatService.view(player)
		check("contracts from before there were feats count", view.progress.contracts == 7, view.progress.contracts)
		data.cars = { Kestrel = true, Seraph = true, Van = true }
		check("so do the supercars they own", FeatService.view(player).progress.supercars == 2)
		data.cars.Voltaic = true
		view = FeatService.view(player)
		check("and the third finishes it", view.done.supercars and FeatService.isDone(player, "supercars"))
		data.cars = {}
		check("selling up doesn't undo it", FeatService.view(player).done.supercars)

		-- a delivery
		local contract = Jobs.debugBoardWithTerms("disclosed")
		Jobs.debugAccept(player, contract.id)
		Jobs.debugSetScam(player, false)
		Jobs.debugSetTrait(player, nil)
		Jobs.debugLoad(player)
		Jobs.debugHighRisk(player)
		for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				helpers.teleport(player, part.Position)
			end
		end
		task.wait(0.3)
		services.HeatService.clear(player)
		Jobs.debugHandOver(player, 999)
		task.wait(0.5)
		check("a delivery counts", progress("contracts") == 8, progress("contracts"))
		check("and a high-risk one again", progress("risky") == 1)

		-- what the rest of the game logs
		Analytics.event(player, "YardBasket", 2)
		Analytics.event(player, "YardBasket", 3)
		Analytics.event(player, "JailEscape", 1, { "caught" })
		Analytics.event(player, "Surprise", 1, { "chase", "caught" })
		Analytics.event(player, "Surprise", 1, { "chase", "escaped" })
		Analytics.event(player, "Robbery", 100, { "register", "Somewhere", "alarm" })
		task.wait(0.2)
		check("only three-pointers count", progress("yard") == 1)
		check("getting caught in the drain doesn't", progress("drain") == 0)
		check("getting away from rivals does", progress("rivals") == 1)
		check("setting the alarm off doesn't", progress("quiet") == 0)
		Analytics.event(player, "Robbery", 100, { "register", "Somewhere", "quiet" })
		Analytics.event(player, "JailEscape", 1, { "out" })
		task.wait(0.2)
		check("a quiet one does", FeatService.isDone(player, "quiet"))
		check("so does making it out", FeatService.isDone(player, "drain"))

		-- the police
		services.HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
		task.wait(1)
		services.HeatService.clear(player)
		task.wait(1.4)
		check("a chase that's over at once doesn't count", progress("evade") == 0)

		-- titles
		local ok, why = FeatService.wear(player, "streak")
		check("a title has to be earned", not ok, why)
		check("and be one", not FeatService.wear(player, "supercars") and not FeatService.wear(player, 7))
		check("then it can be worn", FeatService.wear(player, "drain") and player:GetAttribute("Title") == "Slippery")
		check("and taken off", FeatService.wear(player, "") and player:GetAttribute("Title") == nil)
		check("one can be pinned", FeatService.pin(player, "yard") and player:GetAttribute("PinnedFeat") == "From Downtown · 1/10", player:GetAttribute("PinnedFeat"))
		FeatService.count(player, "yard")
		check("and it keeps up", player:GetAttribute("PinnedFeat") == "From Downtown · 2/10")
		FeatService.count(player, "yard", 8)
		check("until it's done", player:GetAttribute("PinnedFeat") == nil and FeatService.isDone(player, "yard"))
		check("a finished one can't be", not FeatService.pin(player, "yard") and not FeatService.pin(player, "nonsense"))
		check("nor unpinned things break it", FeatService.pin(player, ""))

		data.feats, data.contractsDone, data.cars, data.hideouts.owned, data.bests, data.streak = saved.feats, saved.contracts, saved.cars, saved.owned, saved.bests, saved.streak
		services.ProgressionService.debugSet(player, rep, rank)
		FeatService.wear(player, "")
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
