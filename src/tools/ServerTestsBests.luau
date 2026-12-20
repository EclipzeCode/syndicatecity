-- Tests for personal bests (BestsService, Shared/Bests), apart from Tools.ServerTests because
-- Studio caps a script's source at 200,000 characters. ServerTests passes in its helpers and runs
-- what this returns.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bests = require(ReplicatedStorage.Shared.Bests)
local Config = require(ReplicatedStorage.Shared.Config)

return function(helpers)
	local check, teleport = helpers.check, helpers.teleport
	local CFG = Config.Bests

	local function ruleTests()
		local key = Bests.routeKey("car", "Pier 4", "Back Alley")
		local kind, pickup, dropoff = Bests.parse(key)
		check("a route is its kind and both ends", kind == "car" and pickup == "Pier 4" and dropoff == "Back Alley")
		check("by car and by van are different routes", Bests.routeKey("van", "Pier 4", "Back Alley") ~= key)
		local store = Bests.storeName(key, CFG.StorePrefix)
		check("each route has its own short store name", store == Bests.storeName(key, CFG.StorePrefix) and store ~= Bests.storeName(Bests.routeKey("van", "Pier 4", "Back Alley"), CFG.StorePrefix) and #store <= 50, store)
		check("times are kept in tenths", Bests.tenths(102.34) == 1023 and Bests.tenths(0) == 1)
		check("and read as minutes", Bests.format(1023) == "1:42.3" and Bests.format(480) == "48.0" and Bests.format(605) == "1:00.5", Bests.format(605))
		check("a faster time beats a slower one", Bests.beats(900, 1000, true) and not Bests.beats(1100, 1000, true) and not Bests.beats(1000, 1000, true))
		check("anything beats nothing", Bests.beats(5000, nil, true) and Bests.beats(5000, 0, true))
		check("a bigger payout beats a smaller one", Bests.beats(900, 800, false) and not Bests.beats(700, 800, false))
		local recent = Bests.remember({ "a", "b", "c" }, "b", 3)
		check("the last routes driven, newest first, no repeats", recent[1] == "b" and recent[2] == "a" and recent[3] == "c" and #recent == 3)
		check("and only so many", #Bests.remember({ "a", "b", "c" }, "d", 3) == 3)
	end

	local function liveTests(services, player)
		local B, Jobs, Economy = services.BestsService, services.JobService, services.EconomyService
		local data = services.PlayerDataService.get(player)
		local saved = data.bests
		data.bests = { routes = {}, recent = {}, payout = 0, streak = 0, escape = 0 }
		local friendId = 990000001
		B.debugFriends(player, { friendId })

		-- straight to the rules
		local run = { kind = "car", pickup = "Pier 4", dropoff = "Back Alley", seconds = 100, paid = 500, streak = 1 }
		local view = B.debugDelivered(player, run)
		local key = Bests.routeKey("car", "Pier 4", "Back Alley")
		check("a first time is a best", view and view.newBest and view.time == 1000 and view.was == nil and data.bests.routes[key] == 1000)
		check("and goes on the list of routes", data.bests.recent[1] == key)
		check("a first payout says nothing yet", view and view.payout == nil and data.bests.payout == 500)
		task.wait(0.1)
		check("friends can see it", (B.debugStored(player, Bests.storeName(key, CFG.StorePrefix)) or math.huge) <= 1000)
		run.seconds, run.paid = 110, 400
		view = B.debugDelivered(player, run)
		check("a slower one isn't", view and not view.newBest and view.time == 1100 and data.bests.routes[key] == 1000)
		run.seconds, run.paid = 90, 900
		view = B.debugDelivered(player, run)
		check("a faster one is, and says what it beat", view and view.newBest and view.was == 1000 and data.bests.routes[key] == 900)
		check("a bigger payout says so", view and view.payout == true and data.bests.payout == 900)
		run.seconds = nil
		view = B.debugDelivered(player, run)
		check("a run that doesn't count leaves the time alone", (view == nil or view.time == nil) and data.bests.routes[key] == 900)
		run.streak = 4
		view = B.debugDelivered(player, run)
		check("a longer streak says so", view and view.streak == 4 and data.bests.streak == 4)

		-- a friend who's been faster
		local route2 = Bests.routeKey("van", "Pier 4", "Back Alley")
		B.debugSeed(friendId, "Speedy", Bests.storeName(route2, CFG.StorePrefix), 700, true)
		B.debugFriends(player, { friendId })
		view = B.debugDelivered(player, { kind = "van", pickup = "Pier 4", dropoff = "Back Alley", seconds = 80, paid = 1, streak = 0 })
		check("a friend who's been faster is named", view and view.friend == "Speedy" and view.friendTime == 700, view and view.friend)
		view = B.debugDelivered(player, { kind = "van", pickup = "Pier 4", dropoff = "Back Alley", seconds = 60, paid = 1, streak = 0 })
		check("a friend who's slower isn't", view and view.friend == nil and view.newBest)
		B.debugFriends(player, {})
		view = B.debugDelivered(player, { kind = "van", pickup = "Pier 4", dropoff = "Back Alley", seconds = 50, paid = 1, streak = 0 })
		check("nor is anyone who isn't a friend", view and view.friend == nil)

		-- escapes
		B.escaped(player, 30)
		B.escaped(player, 45)
		check("the fastest escape is kept", data.bests.escape == 300)

		-- private stats aren't shared
		local route3 = Bests.routeKey("boat", "Pier 4", "Back Alley")
		local listed = (data.phone :: any).listed
		;(data.phone :: any).listed = false
		B.debugDelivered(player, { kind = "boat", pickup = "Pier 4", dropoff = "Back Alley", seconds = 50, paid = 1, streak = 0 })
		task.wait(0.1)
		check("someone keeping their stats private keeps bests to themselves", data.bests.routes[route3] == 500 and B.debugStored(player, Bests.storeName(route3, CFG.StorePrefix)) == nil)
		;(data.phone :: any).listed = listed

		-- the phone's card
		B.debugSeed(friendId, "Speedy", CFG.PayoutStore, 5000, false)
		B.debugFriends(player, { friendId })
		local card = services.BestsService.card(player)
		check("the card lists the last routes", card and #card.routes == 3 and card.routes[1].kind == "boat" and card.routes[1].time == 500)
		check("with a friend's best where there is one", card and card.routes[2].friend == "Speedy" and card.routes[2].friendTime == 700)
		check("and the other bests", card and card.payout == 900 and card.streak == 4 and card.escape == 300 and card.friendPayout and card.friendPayout.value == 5000)

		-- a real delivery: the time from loading to the collector comes with the "delivered" update
		data.bests = { routes = {}, recent = {}, payout = 0, streak = 0, escape = 0 }
		Jobs.debugPauseRuns(false)
		Jobs.debugFail(player)
		services.HeatService.clear(player)
		local contract = Jobs.debugBoardWithTerms("disclosed")
		Jobs.debugSetDebt(player, contract.syndicateId, 0)
		local got
		local stop = false
		Jobs.onStatus(function(who, status, _, details)
			if not stop and who == player and status == "delivered" then
				got = details
			end
		end)
		check("a job to time", Jobs.debugAccept(player, contract.id) == true)
		Jobs.debugSetScam(player, false)
		Jobs.debugLoad(player)
		local live = Jobs.debugRun(player)
		if live then
			live.startedAt -= 75
		end
		for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(player, part.Position)
			end
		end
		task.wait(0.2)
		Jobs.debugDropoff(player)
		task.wait(0.3)
		stop = true
		local best = got and got.best
		check("a delivery says how it measured up", best and best.newBest and best.time and best.time >= 750 and best.time < 800, best and best.time)
		check("and it's saved", next(data.bests.routes) ~= nil and data.bests.recent[1] ~= nil)
		Jobs.debugPauseRuns(true)
		Jobs.debugFail(player)

		B.debugFriends(player, nil)
		data.bests = saved
		check("bests come with every save", typeof(saved) == "table" and typeof(saved.routes) == "table")
		local _ = Economy
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
