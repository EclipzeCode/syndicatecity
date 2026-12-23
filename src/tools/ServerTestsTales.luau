--!strict
-- Tests for the tales: their outline, when chapters open, the calls, the clues and what's on hold.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Tales = require(ReplicatedStorage.Shared.Tales)

return function(helpers)
	local check = helpers.check

	local function ruleTests()
		local bad = {}
		for _, tale in Tales.List do
			local clues = {}
			for i, chapter in tale.chapters do
				if chapter.name == "" or chapter.line == "" or chapter.recap == "" then
					table.insert(bad, `{tale.id} {i} words`)
				end
				if chapter.clue then
					clues[chapter.clue.id] = chapter.clue
				end
			end
			for id, clue in clues do
				for _, other in clue.links or {} do
					if not clues[other] then
						table.insert(bad, `{tale.id} {id} links to {other}`)
					end
				end
			end
			if tale.syndicate ~= "" and (#tale.chapters ~= #Tales.Needs or next(clues) == nil) then
				table.insert(bad, `{tale.id} length`)
			end
			if Tales.isReady(tale.id) then
				for i in tale.chapters do
					if not Tales.mission(tale.id, i) then
						table.insert(bad, `{tale.id} {i} isn't written`)
					end
				end
			end
		end
		check("every tale's outline adds up", #bad == 0, table.concat(bad, "; "))
		check("reputation opens chapters", Tales.opens(4) == 0 and Tales.opens(5) == 1 and Tales.opens(54) == 5 and Tales.opens(100) == 7)
		local state = Tales.new()
		local tale = Tales.List[1]
		local p = Tales.progress(state, tale.id)
		p.open = 1
		local n, open = Tales.following(tale, p)
		check("the first one's open", n == 1 and open)
		p.done = 1
		n, open = Tales.following(tale, p)
		check("the second waits", n == 2 and not open)
		p.done, p.open = 7, 7
		check("then there are none", Tales.following(tale, p) == nil)
		check("the last tale waits for the rest", not Tales.allDone(state, #Missions.Main))
		for _, other in Tales.List do
			Tales.progress(state, other.id).done = #other.chapters
		end
		check("and Mags", not Tales.allDone(state, 3) and Tales.allDone(state, #Missions.Main))
	end

	local function liveTests(services, player)
		local S, B, D = services.StoryService, services.TaleBook, services.PlayerDataService
		local data = D.get(player)
		local keptStory, keptTales, rep = data.story, data.tales, data.reputation.saltline
		services.GuideService.skip(player)
		S.pause(player, true)
		data.story, data.tales = Missions.new(), Tales.new()

		-- what's opened stays open
		services.ReputationService.add(player, "saltline", 12 - (rep or 0))
		check("twelve reputation opens two", B.progress(player, "saltline").open == 2)
		services.ReputationService.add(player, "saltline", -30)
		check("and they stay open", B.progress(player, "saltline").open == 2 and B.progress(player, "marlow") ~= nil)

		-- clues
		check("a clue's found once", B.find(player, "saltline", "table") and not B.find(player, "saltline", "table") and not B.find(player, "saltline", "nope") and not B.find(player, "nope", "table"))

		-- the calls: once each, and not at a bad moment. (The tales' own are marked as made.)
		for _, tale in Tales.List do
			B.progress(player, tale.id).called = 99
		end
		B.debugQuiet(player, 0)
		check("nobody rings when you're busy", B.ring(player, true) == nil)
		check("Mags rings about the first", B.ring(player, false) == "mags")
		check("but not straight away again", B.ring(player, false) == nil)
		B.debugQuiet(player, 0)
		check("or twice about the same", B.ring(player, false) == nil)
		B.debugQuiet(player, 3600)

		-- following one, and the app
		check("follow Mags", B.track(player, "mags") and data.tales.track == "mags" and not B.track(player, "nope") and not B.track(player, 4))
		local view = B.view(player, nil, nil)
		check("Mags comes first in the app", view.tales[1].id == "mags" and view.tales[1].state == "ready" and view.tales[1].next.whoId == "mags" and view.track == "mags")

		-- two on hold at once, each at its own step
		S.debugStart(player, "rooks", 2)
		S.pause(player, true)
		S.debugStart(player, "van", 1)
		S.pause(player, true)
		check("both are kept", data.story.holds.rooks == 2 and data.story.holds.van == 1)
		check("pick up the first", S.resume(player, "rooks") and S.debugRun(player).index == 2)
		check("not two at once", not S.resume(player, "van"))
		S.pause(player, true)
		check("or the last", S.resume(player) and S.debugRun(player).mission.id == "rooks")
		S.pause(player, true)
		check("nothing else is", not S.resume(player, "favor") and not S.resume(player, 4))

		data.story, data.tales = keptStory, keptTales
		services.ReputationService.add(player, "saltline", (rep or 0) - (data.reputation.saltline or 0))
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
