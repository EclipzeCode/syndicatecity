-- Tests for the story, the hired hands and the lucky ducks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Ducks = require(ReplicatedStorage.Shared.Ducks)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Ideas = require(ReplicatedStorage.Shared.Ideas)
local Looks = require(ReplicatedStorage.Shared.Looks)
local Missions = require(ReplicatedStorage.Shared.Missions)
local RoadGraph = require(ServerScriptService.Server.Navigation.RoadGraph)
local StreetNames = require(ServerScriptService.Server.Jobs.StreetNames)
local Syndicates = require(ServerScriptService.Server.Jobs.Syndicates)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor

	local function ruleTests()
		check("twelve missions, and one each for the hands", #Missions.Main == 12 and #Missions.List == 15)
		-- nobody's got anybody else's name (the first word of it)
		local named, twice = {}, {}
		local function name(full, from)
			local first = string.match(full, "^Mr%. (%a+)") or string.match(full, "^Old (%a+)") or string.match(full, "^%a+")
			if named[first] and named[first] ~= from then
				table.insert(twice, `{first} ({named[first]}, {from})`)
			end
			named[first] = from
		end
		for who, info in Missions.People do
			if string.match(info.name, "^%u") and not string.match(info.name, "^A") and not string.match(info.name, "^The ") and who ~= "marinaYoung" and who ~= "nadiaYoung" then
				name(info.name, who)
			end
		end
		for _, syndicate in Syndicates.List do
			for _, one in syndicate.contactNames do
				name(one, syndicate.id)
			end
			check(`{syndicate.name} can have somebody at every pickup`, #syndicate.contactNames >= #syndicate.pickups)
		end
		for i, one in StreetNames.List do
			name(one, `street {i}`)
		end
		for i, one in Config.Races.Racers.Names do
			name(one, `racer {i}`)
		end
		check("one of everybody, and one Mags", #twice == 0, table.concat(twice, "; "))
		local NEEDS = { talk = { "who", "lines" }, go = { "at" }, fetch = { "item", "spots" }, fight = { "at", "count" }, drive = { "at", "to", "car" }, tail = { "at", "to", "car" }, stop = { "at", "to", "car" }, watch = { "at", "seconds", "near", "far" }, lose = { "heat" }, scene = { "scene" } }
		local bad = {}
		local before = 0
		for _, mission in Missions.List do
			local function expect(ok, what)
				if not ok then
					table.insert(bad, `{mission.id}: {what}`)
				end
			end
			expect(Missions.People[mission.who] and Missions.People[mission.who].place, "who gives it")
			expect(#mission.intro > 1 and mission.pay > 0 and mission.outro ~= "", "its words")
			if not mission.hand then
				expect(Goals.index(mission.rank) >= before, "its rank")
				before = Goals.index(mission.rank)
			end
			for i, step in mission.steps do
				for _, field in NEEDS[step.kind] do
					expect(step[field] ~= nil, `step {i} {field}`)
				end
				for _, field in { "at", "to" } do
					expect(step[field] == nil or step[field] == "car" or Missions.Places[step[field]], `step {i} {field}`)
				end
				for _, spot in step.spots or {} do
					expect(Missions.Places[spot], `step {i} {spot}`)
				end
				expect(not step.car or Config.Vehicles.Types[step.car], `step {i} car`)
				expect(not step.who or Missions.People[step.who], `step {i} who`)
				expect(not step.call or Missions.People[step.call[1]], `step {i} call`)
				if step.at == "car" then
					expect(mission.steps[i - 1].kind == "stop", `step {i} has no car`)
				end
				if step.at and step.to then
					local a, b = Missions.Places[step.at].at, Missions.Places[step.to].at
					local long = RoadGraph.routeLength(a, b)
					expect(long > 1200 and long < 12000, `step {i} is {long} long`)
					if step.car then
						expect((RoadGraph.nodes[RoadGraph.nearest(b)].position - b).Magnitude < 220, `step {i} ends off the road`)
					end
					if step.seconds then
						expect(step.seconds > long / 62 and step.seconds < long / 25, `step {i}: {step.seconds}s for {long}`)
					end
				end
			end
		end
		check("every mission adds up", #bad == 0, table.concat(bad, "; "))
		local s = Missions.new()
		local index = Goals.index
		check("a new courier can start the first", #Missions.open(s, 1, index) == 1 and Missions.open(s, 1, index)[1].id == "favor")
		s.done = 3
		check("some wait for a rank", #Missions.open(s, 1, index) == 0 and Missions.open(s, 2, index)[1].id == "leak")
		s.done = 12
		check("then there are none left", #Missions.open(s, 5, index) == 0)
		s.hands.june = { jobs = Missions.Levels[3] - 1, usedAt = 0 }
		check("the hands keep their own for later", #Missions.open(s, 1, index) == 0)
		s.hands.june.jobs += 1
		check("till you know them", Missions.open(s, 1, index)[1].id == "june2")
		s.extra.june2 = true
		check("and only once", #Missions.open(s, 1, index) == 0)
		check("levels", Missions.level(0) == 1 and Missions.level(4) == 2 and Missions.level(1000) == 5)
		local sus, lost = 0, 0
		for _ = 1, 20 do
			sus, lost = Missions.tail(sus, lost, 10, 0.25)
		end
		check("too close and they see you", sus >= 1 and lost == 0)
		sus, lost = Missions.tail(0, 0, 100, 5)
		check("hang back and they don't", sus == 0 and lost == 0)
		for _ = 1, 50 do
			sus, lost = Missions.tail(sus, lost, 400, 0.25)
		end
		check("too far and they're gone", lost >= 1 and sus == 0)
		local boss
		for _, step in Missions.get("rooks").steps do
			boss = boss or (step.easier and step)
		end
		check("letting Lou go thins them out", Missions.count(boss, "go") == boss.count - 2 and Missions.count(boss, "hand") == boss.count)
		local kinds = true
		for who, job in Missions.Jobs do
			kinds = kinds and #job.rest == #Missions.Levels and #Missions.Chats[who] == #Missions.Levels - 1
		end
		check("every level's worth something", kinds)

		check("fifty ducks", #Ducks.List == 50)
		local apart = true
		for i, a in Ducks.List do
			for j = i + 1, #Ducks.List do
				apart = apart and (a.at - Ducks.List[j].at).Magnitude > 150
			end
		end
		check("no two together", apart)
		local nearest = Ducks.nearest({}, Ducks.List[7].at)
		check("a hint's for one you haven't got", nearest == 7 and Ducks.nearest({ ["7"] = true }, Ducks.List[7].at) ~= 7 and Ducks.count({ ["1"] = true, ["99"] = true }) == 1)
		local ok = true
		for _, id in { "horn.duck", "horn.fanfare", "glow.ember", "glow.gold", "finish.chrome" } do
			ok = ok and Looks.get(id) ~= nil and Feats.forLook(id) ~= nil and not Looks.isFree(Looks.get(id))
		end
		check("their looks come from feats", ok)
		local idea = Ideas.list({ rank = "courier", streetRep = 0, contracts = 0, dirtyCash = 0, cleanCash = 0, others = 0, pot = 0, outfit = false, convoy = false, hunts = {}, story = { name = "X", who = "Mags", held = false } })
		check("the story's something to do next", (function()
			for _, one in idea do
				if one.id == "story" then
					return one.title == "See Mags"
				end
			end
			return false
		end)())
	end

	local function liveTests(services, player)
		local S, H, D = services.StoryService, services.HandService, services.DuckService
		local Data, Heat, Police, Economy, Vehicle = services.PlayerDataService, services.HeatService, services.PoliceService, services.EconomyService, services.VehicleService
		local data = Data.get(player)
		local kept, hadClean, hadDirty, hadRep, hadRank = data.story, Economy.balance(player, "clean"), Economy.balance(player, "dirty"), data.streetRep, data.rank
		local hadCars, home = table.clone(data.cars), player.Character:GetPivot().Position
		services.GuideService.skip(player)
		data.story = Missions.new()
		Police.leaveAlone(player, true)
		Heat.clear(player)
		local function at(who)
			local npc = S.debugPerson(who)
			teleport(player, npc:GetPivot().Position + npc:GetPivot().LookVector * 5)
			task.wait(0.3)
			return npc
		end
		-- answers the first thing till they've finished
		local function hearOut(last)
			for _ = 1, 12 do
				local talk = S.debugTalk(player)
				if not talk then
					return
				end
				S.answer(player, if not talk.over and talk.at == #talk.lines then last or 1 else 1)
			end
		end
		local function stage()
			local run = S.debugRun(player)
			return run and run.index
		end
		local function drop(run)
			for _, spot in run.spots do
				for _, fighter in spot.crew do
					fighter.humanoid.Health = 0
				end
			end
		end

		check("everyone's where they should be", waitFor(15, function()
			for who, info in Missions.People do
				if info.place and not S.debugPerson(who) then
					return false
				end
			end
			return true
		end))
		local lost = {}
		for who, info in Missions.People do
			local npc = S.debugPerson(who)
			local at = info.place and Missions.Places[info.place].at
			-- (one that's indoors is given from under the floor: Slackwater's, at street height)
			local floor = if not at then 0 elseif at.Y < -1 then 1.4 else at.Y
			if npc and math.abs(npc:GetPivot().Position.Y - floor - 3) > 2 then
				table.insert(lost, `{who} {npc:GetPivot().Position}`)
			end
		end
		check("on their feet", #lost == 0, table.concat(lost, "; "))
		check("nothing to call on yet", not H.call(player) and not S.resume(player) and #H.view(player) == 0)
		check("no skipping ahead", not S.start(player, "rooks") and not S.start(player, "june2") and not S.start(player, "nope") and not S.start(player, nil))
		check("the idea's Mags", S.idea(player) and S.idea(player).who == "Mags")

		-- the first mission, start to finish
		at("mags")
		S.talkTo(player, "june")
		check("nobody talks across the map", S.debugTalk(player) == nil)
		S.talkTo(player, "mags")
		check("Mags has work", S.debugTalk(player) ~= nil)
		hearOut(2)
		check("not now's fine", stage() == nil and data.story.mission == "")
		S.talkTo(player, "mags")
		check("bad answers get nowhere", S.answer(player, 9) == false and S.answer(player, "x") == false and S.debugTalk(player) ~= nil)
		hearOut(1)
		check("I'm in starts it", stage() == 1 and data.story.mission == "favor")
		check("one at a time", not S.start(player, "favor"))
		local spot = S.debugRun(player).spots[1]
		teleport(player, spot.at + Vector3.new(3, 3, 0))
		check("the box is there to pick up", waitFor(4, function()
			return spot.item ~= nil
		end))
		S.pause(player)
		check("put down, it's kept", stage() == nil and data.story.mission == "favor" and S.view(player).held.name == "A Favor for Mags" and spot.item.Parent == nil)
		check("and picked up again", S.resume(player) and stage() == 1)
		spot = S.debugRun(player).spots[1]
		waitFor(4, function()
			return spot.item ~= nil
		end)
		S.debugPick(player)
		check("got it: back to Mags", stage() == 2)
		at("mags")
		local bank = Economy.balance(player, "clean")
		S.talkTo(player, "mags")
		hearOut()
		check("that's one done, and paid", data.story.done == 1 and data.story.mission == "" and Economy.balance(player, "clean") == bank + 7500 and stage() == nil)
		check("the next one's open", S.view(player).following.id == "van" and S.view(player).following.rank == nil)

		-- a fight, then a lent van
		S.debugStart(player, "van")
		teleport(player, Missions.Places.truckstop.at + Vector3.new(0, 3, 0))
		check("The Rooks are waiting", waitFor(4, function()
			return #S.debugRun(player).spots[1].crew == 3
		end))
		drop(S.debugRun(player))
		check("with them down, there's the van", waitFor(8, function()
			return stage() == 2 and S.debugRun(player).loan ~= nil
		end))
		local van = S.debugRun(player).loan
		check("a lent one", van and van:GetAttribute("Loaner") == true)
		if van then
			task.wait(1)
			van:FindFirstChildWhichIsA("VehicleSeat", true):Sit(player.Character:FindFirstChildOfClass("Humanoid"))
			check("aboard", waitFor(4, function()
				return S.debugRun(player).going
			end))
			van:PivotTo(CFrame.new(Missions.Places.layby.at + Vector3.new(0, 4, 0)))
			check("it gets there", waitFor(6, function()
				return stage() == 3
			end), S.debugRun(player) and S.debugRun(player).hint)
			player.Character:FindFirstChildOfClass("Humanoid").Sit = false
			task.wait(0.5)
		end
		at("mags")
		S.talkTo(player, "mags")
		hearOut()
		check("two done", data.story.done == 2)

		-- watching, and losing the police
		S.debugStart(player, "eyes")
		local store = Missions.Places.coldstore.at
		teleport(player, store + Vector3.new(0, 4, 20))
		check("too close shows", waitFor(4, function()
			local run = S.debugRun(player)
			return run.hint ~= nil and run.meter == 0
		end))
		teleport(player, store + Vector3.new(0, 4, 80))
		task.wait(2)
		check("from further off, it counts", S.debugRun(player).meter > 0.02, S.debugRun(player).meter)
		S.debugRun(player).meter = 0.999
		check("seen enough, and the police are on their way", waitFor(4, function()
			return stage() == 2
		end) and Heat.isWanted(player))
		task.wait(4.5)
		check("not while they're after you", stage() == 2)
		Heat.clear(player)
		check("gone, it moves on", waitFor(3, function()
			return stage() == 3
		end))
		at("june")
		S.talkTo(player, "june")
		hearOut()
		check("June joins, and comes along", data.story.hands.june ~= nil and data.story.along == "june" and player:GetAttribute("Hand") == "june")

		-- following somebody
		S.debugStart(player, "tail")
		teleport(player, Missions.Places.truckstop.at + Vector3.new(0, 3, 0))
		check("there's a car to follow", waitFor(12, function()
			return S.debugRun(player).car ~= nil
		end))
		local run = S.debugRun(player)
		if run.car then
			teleport(player, run.chassis.Position + Vector3.new(0, 4, 45))
			check("it sets off", waitFor(8, function()
				return run.going and run.chassis.AssemblyLinearVelocity.Magnitude > 8
			end), run.hint)
			local before = run.car
			run.meter = 1.2
			teleport(player, run.chassis.Position + Vector3.new(0, 5, 14))
			check("seen, it starts over", waitFor(4, function()
				return stage() == 1 and run.car ~= before and run.meter < 0.9
			end))
		end

		-- stopping one, and the choice
		S.debugStart(player, "face")
		teleport(player, Missions.Places.layby.at + Vector3.new(0, 3, 0))
		run = S.debugRun(player)
		check("Lou's on the road", waitFor(12, function()
			return run.car ~= nil
		end))
		if run.car then
			teleport(player, run.chassis.Position + Vector3.new(0, 4, 40))
			waitFor(5, function()
				return run.going
			end)
			for _ = 1, 9 do
				services.CombatService.debugCarHit(run.car, player)
			end
			check("shot at, he pulls over", waitFor(6, function()
				return run.index == 2
			end))
			teleport(player, run.npc:GetPivot().Position + Vector3.new(4, 1, 0))
			task.wait(0.3)
			S.talkTo(player, "lou")
			local dirty = Economy.balance(player, "dirty")
			hearOut(2)
			check("handed over, with his cash", data.story.choice == "hand" and Economy.balance(player, "dirty") == dirty + 25000)
			S.talkTo(player, "lou")
			hearOut(2)
			check("only once", Economy.balance(player, "dirty") == dirty + 25000)
			check("and that's that", waitFor(9, function()
				return stage() == nil
			end) and data.story.done == 4, data.story.done)
		end

		-- the last fight
		S.debugStart(player, "rooks", 3)
		teleport(player, Missions.Places.airstrip.at + Vector3.new(0, 3, 0))
		run = S.debugRun(player)
		check("Corvina's there", waitFor(5, function()
			for _, fighter in run.spots[1] and run.spots[1].crew or {} do
				if fighter.model.Name == "Corvina" and fighter.humanoid.MaxHealth > 300 then
					return true
				end
			end
			return false
		end))
		services.JobService.debugAccept(player)
		check("a job puts the story down", waitFor(3, function()
			return stage() == nil
		end) and data.story.mission == "rooks" and data.story.step == 3)
		check("and it waits till that's done", not S.resume(player))
		services.JobService.debugFail(player)
		data.story.mission = ""

		-- the hands
		Heat.clear(player)
		check("June's no use when nobody's looking", not H.call(player))
		Heat.raiseTo(player, 60)
		check("wanted, she is", H.call(player) and Heat.getDecayMultiplier(player) == Missions.Jobs.june.times[1])
		check("then she needs a rest", not H.call(player) and H.view(player)[1].left > 100)
		Heat.boostDecay(player, 1, 0)
		Heat.clear(player)
		data.story.hands.june.jobs = 3
		H.worked(player)
		check("she gets better at it", H.view(player)[1].level == 2 and H.view(player)[1].chat ~= nil)
		H.hire(player, "benny")
		H.hire(player, "tino")
		check("one along at a time", #H.view(player) == 3 and data.story.along == "june" and H.pick(player, "benny") and data.story.along == "benny" and not H.pick(player, "mags") and not H.pick(player, 5))
		teleport(player, Missions.Places.pumps.at + Vector3.new(0, 3, 0))
		task.wait(0.5)
		local car = Vehicle.debugGive(player, "Sedan", player.Character:GetPivot() * CFrame.new(0, 2, -14))
		task.wait(1)
		Vehicle.debugSetFuel(car, 30)
		services.GadgetService.flatten(car)
		check("Benny sorts the car", H.call(player) and car:GetAttribute("Flat") == nil and math.abs(Vehicle.getFuel(car) - 55) < 2, Vehicle.getFuel(car))
		H.pick(player, "tino")
		teleport(player, Missions.Places.motel.at + Vector3.new(0, 3, 0))
		task.wait(0.5)
		local ok, why = H.call(player)
		local mine = Vehicle.getPlayerCar(player)
		check("Tino brings one round", ok and mine ~= nil and H.debugDelivery(player) ~= nil, why)
		check("and leaves it nearby", waitFor(50, function()
			return H.debugDelivery(player) == nil
		end) and mine.Parent ~= nil and (mine:GetPivot().Position - player.Character:GetPivot().Position).Magnitude < 160, mine and (mine:GetPivot().Position - player.Character:GetPivot().Position).Magnitude)

		-- ducks
		-- (another one each time in a session: their screen remembers the ones it's seen taken)
		local which = 37 - (player:GetAttribute("DuckTests") or 0) % 30
		player:SetAttribute("DuckTests", (player:GetAttribute("DuckTests") or 0) + 1)
		teleport(player, Ducks.List[which].at + Vector3.new(-60, 4, 0))
		check("not from over there", D.take(player, which) == nil and D.take(player, 0) == nil and D.take(player, "1") == nil and D.take(player, 0 / 0) == nil)
		data.story.ducks = {}
		teleport(player, Ducks.List[which].at + Vector3.new(0, 3, 0))
		check("walk up to a duck and it's yours", waitFor(6, function()
			return data.story.ducks[tostring(which)] == true
		end))
		check("once", D.take(player, which) == nil and D.view(player).found == 1 and D.view(player).near ~= nil)
		local inside = {}
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { player.Character }
		for i, duck in Ducks.List do
			local hit = workspace:Raycast(duck.at + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), params)
			if not hit or math.abs(hit.Position.Y - duck.at.Y) > 1 then
				table.insert(inside, `{i} {duck.near} {hit and hit.Position.Y or "nothing"}`)
			end
		end
		check("ducks sit on the ground", #inside == 0, table.concat(inside, "; "))

		-- put it all back
		S.pause(player, true)
		local own = Vehicle.getPlayerCar(player)
		if own then
			own:Destroy()
		end
		data.story, data.cars, data.streetRep, data.rank = kept, hadCars, hadRep, hadRank
		H.pick(player, kept.along)
		for currency, had in { clean = hadClean, dirty = hadDirty } do
			Economy.take(player, currency, 1e12, "test")
			Economy.grant(player, currency, had, "test")
		end
		Heat.clear(player)
		Police.leaveAlone(player, false)
		teleport(player, home)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
