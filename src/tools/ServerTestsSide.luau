-- Tests for the freight train, the casino's vault, the smuggling routes and the roadside.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Casino = require(ReplicatedStorage.Shared.Casino)
local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Rail = require(ReplicatedStorage.Shared.Rail)
local Roadside = require(ReplicatedStorage.Shared.Roadside)
local Routes = require(ReplicatedStorage.Shared.Routes)
local RoadGraph = require(ServerScriptService.Server.Navigation.RoadGraph)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor

	local function ruleTests()
		-- the line
		local steep, last = 0, Rail.at(0)
		for along = 10, Rail.Length, 10 do
			local at = Rail.at(along)
			steep = math.max(steep, math.deg(math.acos(math.clamp(at.LookVector:Dot(last.LookVector), -1, 1))))
			last = at
		end
		check("the line bends gently", steep < 4, steep)
		check("the cars follow one another", Rail.along(2, 10, 0, 0) == Rail.along(1, 10, 0, 0) - Rail.CarLong - Rail.Gap)
		check("it's all through by the end", Rail.along(#Rail.Cars, Rail.Seconds, 0, 0) >= Rail.Length)
		local cut = 40
		local rolled = Rail.along(Rail.Cargo, 1000, 0, cut) - Rail.along(Rail.Cargo, cut, 0, cut)
		check("a loose car rolls to a stop", rolled > 80 and rolled < 200 and Rail.along(Rail.Cargo, 1000, 0, cut) == Rail.along(Rail.Cargo, 2000, 0, cut), rolled)
		check("and the others don't", Rail.along(2, 60, 0, cut) == Rail.along(2, 60, 0, 0))
		check("it can be let go once it's out", not Rail.canCut(2, 0, 0) and Rail.canCut(30, 0, 0) and not Rail.canCut(30, 0, 20))
		check("but not into the tunnel", not Rail.canCut(Rail.Length / Rail.Speed, 0, 0))
		check("trains come and go deep in the tunnels", Rail.Portal - Rail.Mouth / 2 - Rail.CarLong / 2 > 40)
		check("nobody gets on in one", not Rail.isClear(Rail.Portal) and Rail.isClear(400) and not Rail.isClear(Rail.Length - Rail.Portal))
		local crossing = Rail.Crossings[1]
		local over = (crossing.x - Rail.From) / Rail.Speed
		check("a crossing shuts in good time and opens after", not Rail.isClosed(crossing, over, 0, 0) and Rail.isClosed(crossing, 100 + over - 4, 100, 0) and Rail.isClosed(crossing, 100 + over + 2, 100, 0) and not Rail.isClosed(crossing, 100 + over + 14, 100, 0))
		local blocked = 0
		for t = 0, Rail.Seconds, 0.25 do
			if Rail.canCut(t, 0, 0) then
				local stop = Rail.From + Rail.along(Rail.Cargo, 1000, 0, t)
				for _, one in Rail.Crossings do
					blocked += if math.abs(stop - one.x) < Rail.CarLong / 2 + one.wide / 2 then 1 else 0
				end
			end
		end
		check("a loose car never stops across a road", blocked == 0, blocked)
		check("the load's car has no ladder", not Rail.Cars[Rail.Cargo].ladder and Rail.Cars[Rail.Cargo].kind == "cargo")

		-- the casino
		local s = Casino.new()
		check("nothing's ready at first", Casino.missing(s, "quiet") ~= nil and Casino.missing(s, "loud") ~= nil)
		s.prep.case, s.prep.drill = true, true
		check("loud needs the drill", Casino.missing(s, "loud") == nil and Casino.missing(s, "quiet") == "Uniforms", Casino.missing(s, "quiet"))
		s.prep.uniforms, s.prep.keycard = true, true
		check("quiet needs the uniforms and the card", Casino.missing(s, "quiet") == nil)
		s.doneAt = 1000
		check("then it's a while till the next", Casino.rest(s, 1000) == Casino.RestSeconds and Casino.rest(s, 1000 + Casino.RestSeconds) == 0)
		check("an even split", Casino.share(6, 2, true) == 3 * Casino.BagWorth and Casino.share(6, 3, true) == 2 * Casino.BagWorth)
		check("quiet pays better", Casino.share(6, 2, false) > Casino.share(6, 2, true))
		local eye = CFrame.lookAlong(Vector3.zero, Vector3.zAxis)
		check("a guard sees what's in front", Casino.sees(eye, Vector3.new(2, 0, 20)) and not Casino.sees(eye, Vector3.new(0, 0, -20)) and not Casino.sees(eye, Vector3.new(0, 0, 60)))
		local bad = {}
		for _, prep in Casino.Prep do
			local mission: any = Missions.get(prep.mission)
			if not mission or not mission.side or #mission.steps == 0 then
				table.insert(bad, prep.id)
				continue
			end
			for i, step in mission.steps do
				for _, field in { "at", "to" } do
					if step[field] and not Missions.Places[step[field]] then
						table.insert(bad, `{prep.id} {i} {field}`)
					end
				end
				for _, spot in step.spots or {} do
					if not Missions.Places[spot] then
						table.insert(bad, `{prep.id} {i} {spot}`)
					end
				end
				if step.to and (RoadGraph.nodes[RoadGraph.nearest(Missions.Places[step.to].at)].position - Missions.Places[step.to].at).Magnitude > 220 then
					table.insert(bad, `{prep.id} {i} ends off the road`)
				end
			end
		end
		check("the groundwork adds up", #bad == 0, table.concat(bad, "; "))
		check("and isn't counted in the story", #Missions.Main == 12 and #Missions.List == 15)

		-- the routes
		for _, route in Routes.List do
			check(`{route.name} goes somewhere`, #route.ends == 2 and (route.ends[1].at - route.ends[2].at).Magnitude > 250 and route.seconds > 3 and #route.lines > 0)
			check(`{route.name} is worth paying for`, route.price > 0 and route.trips > 0 and route.trips <= Routes.Most)
		end

		-- the roadside
		local seen = {}
		for i = 0, 200 do
			seen[Roadside.pick(Roadside.List, i / 200).id] = true
		end
		check("everything can turn up", seen.lift and seen.breakdown and seen.bet and seen.crate)
		check("a longer lift pays more", Roadside.fare(3000, 1) > Roadside.fare(1000, 1))
		check("the bet's fair", Roadside.betSeconds(2000) > 2000 / 80 and Roadside.betSeconds(2000) < 2000 / 45, Roadside.betSeconds(2000))
		local group = 0
		for _, feat in Feats.List do
			group += if feat.group == "Side Jobs" then 1 else 0
		end
		check("feats for all of it", group == 9, group)
	end

	local function money(player, services)
		return services.EconomyService.balance(player, "dirty")
	end

	local function trainTests(services, player)
		local Train = services.TrainService
		services.VehicleService.impound(player)
		services.ProgressionService.debugSet(player, 5, "courier")
		Train.debugGo(22)
		local start = Train.debugState()
		check("the train's off", Train.isRunning() and ReplicatedStorage.Train:GetAttribute("Start") == start)
		check("everyone gets a copy of each car", #ReplicatedStorage.Train:GetChildren() == #Rail.Cars)
		local function beside(index)
			local at = Rail.at(Rail.along(index, workspace:GetServerTimeNow(), start, 0))
			player.Character:PivotTo(at * CFrame.new(12, 4, 0))
		end
		teleport(player, Vector3.new(-300, 4, 420))
		check("no jumping on from across town", not Train.act(player, "jump", 2))
		beside(2)
		check("nor on to the engine or the load", not Train.act(player, "jump", 1) and not Train.act(player, "jump", 5))
		check("nor on to nothing", not Train.act(player, "jump", 77) and not Train.act(player, "jump", "x") and not Train.act(player, "dance"))
		beside(2)
		local ok, why = Train.act(player, "jump", 2)
		check("jump on from alongside", ok, why)
		beside(4)
		check("a courier can't let it go", not Train.act(player, "cut"))
		services.ProgressionService.debugSet(player, 200, "hauler")
		beside(1)
		task.wait()
		beside(4)
		ok, why = Train.act(player, "cut")
		check("a hauler can", ok, why)
		check("once", not Train.act(player, "cut"))
		check("which gets them wanted", services.HeatService.getHeat(player) >= Rail.Heat - 5, services.HeatService.getHeat(player))
		local _, cut, load = Train.debugState()
		check("everyone's told", ReplicatedStorage.Train:GetAttribute("Cut") == cut and cut > 0)
		waitFor(10, function()
			_, _, load = Train.debugState()
			return load ~= nil
		end)
		check("it rolls to a stop", load ~= nil and (load.at - Rail.at(Rail.along(Rail.Cargo, cut + 100, start, cut)).Position).Magnitude < 1)
		if not load then
			return
		end
		check("with its guards", #load.crew == Rail.Guards)
		teleport(player, load.at + Vector3.new(0, 4, 14))
		ok, why = Train.open(player)
		check("who have to be dealt with", not ok and string.find(why, "guards") ~= nil, why)
		for _, guard in load.crew do
			guard.humanoid.Health = 0
		end
		task.wait(0.3)
		ok, why = Train.open(player)
		check("then a car to put it in", not ok and string.find(why, "car") ~= nil, why)
		services.VehicleService.debugGive(player, "Van", CFrame.new(load.at + Vector3.new(0, 5, 26)))
		task.wait(1)
		ok, why = Train.open(player)
		check("then it's theirs", ok, why)
		check("and on its way to a buyer", services.JobService.hasJob(player))
		check("the car's cleared away", select(3, Train.debugState()) == nil)
		services.JobService.debugFail(player)
		services.HeatService.clear(player)
		Train.debugStop()
		check("till the next one", not Train.isRunning() and Train.view().inSeconds > 60)
		services.VehicleService.impound(player)
	end

	local function routeTests(services, player)
		local Route = services.RouteService
		local data = services.PlayerDataService.get(player)
		data.routes = {}
		services.HeatService.clear(player)
		services.ProgressionService.debugSet(player, 0, "courier")
		services.EconomyService.grant(player, "dirty", 20000, "test")
		for _, route in Routes.List do
			local outs = Route.debugOuts(route.id)
			for i, out in outs do
				local params = OverlapParams.new()
				local found = {}
				for _, p in workspace:GetPartBoundsInBox(out * CFrame.new(0, 6, 0), Vector3.new(11, 8, 20), params) do
					if p.CanCollide and p:IsA("BasePart") and p ~= workspace.Terrain and not p:FindFirstAncestorWhichIsA("Model"):FindFirstChildOfClass("Humanoid") then
						table.insert(found, p:GetFullName())
					end
				end
				check(`{route.name}, end {i}: room to come out`, #found == 0, table.concat(found, ", ", 1, math.min(3, #found)))
				check(`{route.name}, end {i}: by a road`, (RoadGraph.nodes[RoadGraph.nearest(out.Position)].position - out.Position).Magnitude < 420)
			end
		end
		check("a courier has no use for one", not Route.pay(player, "raft"))
		services.ProgressionService.debugSet(player, 500, "captain")
		local before = money(player, services)
		check("pay for the raft", Route.pay(player, "raft") and Route.trips(player, "raft") == 8 and money(player, services) == before - 1500)
		check("nonsense gets nowhere", not Route.pay(player, "moon") and not Route.pay(player, nil))
		data.routes.raft = 20
		check("that's plenty", not Route.pay(player, "raft"))
		data.routes.raft = 2
		local outs = Route.debugOuts("raft")
		teleport(player, Vector3.new(-300, 4, 420))
		check("only from one of its ends", not Route.go(player, "raft", 1))
		teleport(player, outs[1].Position + Vector3.new(0, 4, 0))
		local ok, why = Route.go(player, "raft", 1)
		check("on foot", ok and Route.trips(player, "raft") == 1, why)
		check("one at a time", not Route.go(player, "raft", 1))
		waitFor(12, function()
			return not Route.debugRiding(player)
		end)
		check("over the river", (player.Character:GetPivot().Position - outs[2].Position).Magnitude < 14, (player.Character:GetPivot().Position - outs[2].Position).Magnitude)
		-- in a car, with some heat
		local car = services.VehicleService.debugGive(player, "Sedan", outs[2] * CFrame.new(0, 4, 0)) or services.VehicleService.getPlayerCar(player)
		task.wait(1)
		car = services.VehicleService.getPlayerCar(player)
		car:FindFirstChildWhichIsA("VehicleSeat", true):Sit(player.Character:FindFirstChildOfClass("Humanoid"))
		waitFor(4, function()
			return services.VehicleService.getOccupiedCar(player) == car
		end)
		services.HeatService.raiseTo(player, 30)
		ok, why = Route.go(player, "raft", 2)
		check("and in a car", ok and Route.trips(player, "raft") == 0, why)
		waitFor(12, function()
			return not Route.debugRiding(player)
		end)
		task.wait(1)
		check("car and all", (car:GetPivot().Position - outs[1].Position).Magnitude < 18, (car:GetPivot().Position - outs[1].Position).Magnitude)
		check("still at the wheel, and free to go", services.VehicleService.getOccupiedCar(player) == car and not car.PrimaryPart.Anchored)
		check("the right way up", car:GetPivot().UpVector.Y > 0.9, car:GetPivot().UpVector.Y)
		check("some heat off", services.HeatService.getHeat(player) < 15, services.HeatService.getHeat(player))
		-- no trips left: it asks
		before = money(player, services)
		check("out of trips, it asks", Route.go(player, "raft", 1) and services.SideService.answer(player, "route", true))
		check("and paying takes you through", money(player, services) == before - 1500 and Route.trips(player, "raft") == 7)
		waitFor(12, function()
			return not Route.debugRiding(player)
		end)
		check("all of them in the app", #Route.view(player) == #Routes.List)
		services.VehicleService.impound(player)
	end

	local function casinoTests(services, player)
		local Service = services.CasinoService
		local Story = services.StoryService
		local data = services.PlayerDataService.get(player)
		services.HeatService.clear(player)
		services.VehicleService.impound(player)
		services.ProgressionService.debugSet(player, 0, "courier")
		check("couriers don't get near it", not Service.prep(player, "case") and Service.view(player).locked and Service.idea(player) == nil)
		services.ProgressionService.debugSet(player, 200, "hauler")
		check("nor haulers", Service.view(player).locked == true)
		services.ProgressionService.debugSet(player, 400, "captain")
		Service.debugReady(player, false)
		check("captains can plan it", Service.idea(player) == "plan" and not Service.view(player).locked)
		data.story.mission = ""
		local ok, why = Service.prep(player, "case")
		check("start by looking it over", ok and Story.isOn(player), why)
		check("one thing at a time", not Service.prep(player, "drill"))
		local mission = Missions.get("casinoCase")
		teleport(player, Missions.Places.casino.at + Vector3.new(60, 4, -20))
		local before = services.EconomyService.balance(player, "clean")
		local done = data.story.done
		waitFor(mission.steps[1].seconds + 15, function()
			return data.casino.prep.case == true
		end)
		check("watched it for long enough", data.casino.prep.case == true)
		check("paid for it, and the story's where it was", services.EconomyService.balance(player, "clean") == before + mission.pay and data.story.done == done)
		check("no doing it twice", not Service.prep(player, "case"))
		check("nor going in without the rest", not Service.start(player, "quiet") and not Service.start(player, "loud"))

		local function atLift()
			teleport(player, (Casino.Door * CFrame.new(0, 3, -5)).Position)
			task.wait(0.3)
		end
		local function goDown(way)
			services.HeatService.clear(player)
			-- (a file from earlier tests would turn an arrest into an interrogation)
			services.EvidenceService.debugClear(player)
			Service.debugReady(player, true)
			atLift()
			local went, reason = Service.start(player, way)
			waitFor(4, function()
				local run = Service.debugRun()
				return run ~= nil and (player.Character:GetPivot().Position - run.room.inside.Position).Magnitude < 12
			end)
			return Service.debugRun(), went, reason
		end
		Service.debugReady(player, true)
		atLift()
		Service.start(player, "quiet")
		check("not alone", Service.debugRun() == nil)
		Service.debugMinCrew(1)

		-- quietly
		local run, went, reason = goDown("quiet")
		check("down the lift", went and run ~= nil and player:GetAttribute("Heist") == true, reason)
		if not run then
			return
		end
		task.wait(0.5)
		check("on the floor down there", math.abs(player.Character:GetPivot().Position.Y - run.room.inside.Position.Y) < 3)
		check("guards on their rounds", #run.guards == 3 and not run.alarm)
		check("the vault's shut", not Service.take(player, 1) and not Service.drill(player))
		check("one lock does nothing", Service.swipe(player, 1) and not run.open)
		check("both do", Service.swipe(player, 2) and run.open and run.endsAt ~= nil)
		check("that's the groundwork used", not data.casino.prep.case and data.casino.doneAt > 0)
		for i = 1, 3 do
			check(`bag {i}`, Service.take(player, i))
		end
		check("three's the most", not Service.take(player, 4) and run.inside[player] == 3)
		check("nor the same one twice", not Service.take(player, 1))
		check("they slow you down", player.Character:FindFirstChildOfClass("Humanoid").WalkSpeed == Casino.CarrySpeed[3])
		local quiet = not run.alarm
		check("back up", Service.leave(player) and Service.debugRun() == nil and player:GetAttribute("Heist") == nil)
		task.wait(0.4)
		check("in the casino again", (player.Character:GetPivot().Position - Casino.Door.Position).Magnitude < 14)
		check("hands free", player.Character:FindFirstChildOfClass("Humanoid").WalkSpeed == Config.Movement.WalkSpeed and not player.Character:FindFirstChild("VaultBag"))
		local away = Service.debugAway(player)
		check("a share to drop off", away ~= nil and away.share == Casino.share(3, 1, not quiet), away and away.share)
		check("not again yet", not Service.start(player, "quiet"))
		services.HeatService.clear(player)
		before = money(player, services)
		teleport(player, Missions.Places.garage.at + Vector3.new(0, 4, 0))
		waitFor(4, function()
			return Service.debugAway(player) == nil
		end)
		check("and paid for it", away and money(player, services) == before + away.share, money(player, services) - before)

		-- loud
		run = goDown("loud")
		check("again, with the drill", run ~= nil and #run.guards == 0)
		if not run then
			return
		end
		check("the locks are no use", not Service.swipe(player, 1))
		check("up goes the drill, and the alarm", Service.drill(player) and run.alarm and run.drill ~= nil)
		check("no hurrying it", not Service.drill(player))
		run.drill = Casino.Jams[1] * Casino.DrillSeconds - 0.1
		task.wait(0.6)
		check("it jams", run.jammed and run.room.drillPrompt.Enabled)
		local held = run.drill
		task.wait(0.4)
		check("and waits for somebody", run.drill == held)
		check("free it", Service.drill(player) and not run.jammed)
		waitFor(6, function()
			return #run.fighters > 0
		end)
		check("more guards come", #run.fighters > 0)
		run.jams = #Casino.Jams
		run.drill = Casino.DrillSeconds - 0.1
		task.wait(0.4)
		check("through", run.open)
		Service.take(player, 1)
		player.Character:FindFirstChildOfClass("Humanoid").Health = 100
		check("out with one", Service.leave(player) and Service.debugAway(player) ~= nil and Service.debugAway(player).share == Casino.share(1, 1, true))
		check("very wanted", services.HeatService.getHeat(player) >= Casino.Heat.loud - 5)
		services.EvidenceService.debugClear(player)
		services.PoliceService.bust(player)
		check("an arrest loses the share", Service.debugAway(player) == nil)
		services.JailService.debugReset(player)
		task.wait(4)

		-- left too late
		run = goDown("quiet")
		if run then
			Service.debugAlarm()
			check("the alarm turns the guards on you", run.alarm and #run.guards == 0 and #run.fighters == 3)
			services.EvidenceService.debugClear(player)
			run.endsAt = workspace:GetServerTimeNow() - 1
			waitFor(3, function()
				return Service.debugRun() == nil
			end)
			check("too slow, and that's an arrest", Service.debugRun() == nil and Service.debugAway(player) == nil and player:GetAttribute("Heist") == nil)
			services.JailService.debugReset(player)
			task.wait(4)
			check("walked out, not dropped through the floor", player.Character:GetPivot().Position.Y > -20, player.Character:GetPivot().Position)
		end
		check("the room's gone after", (function()
			waitFor(4, function()
				return #workspace.CasinoVault:GetChildren() == 1
			end)
			return #workspace.CasinoVault:GetChildren() == 1
		end)())
		Service.debugMinCrew(nil)
		Service.debugReady(player, false)
		data.casino.doneAt = 0
		services.HeatService.clear(player)
	end

	local function roadsideTests(services, player)
		local Road = services.RoadsideService
		local Story = services.StoryService
		services.EconomyService.grant(player, "dirty", 2000, "test")
		services.VehicleService.impound(player)
		-- finds somewhere for one, on roads all over
		local rng, found, tried, seen = Random.new(5), 0, 0, {}
		services.VehicleService.debugGive(player, "Sedan", CFrame.new(-300, 6, 420))
		task.wait(1)
		local car = services.VehicleService.getPlayerCar(player)
		local chassis = car.PrimaryPart
		pcall(function()
			chassis:SetNetworkOwner(nil)
		end)
		for _ = 1, 24 do
			local node = RoadGraph.nodes[RoadGraph.ids[rng:NextInteger(1, #RoadGraph.ids)]]
			local other = RoadGraph.nodes[node.links[1]]
			local way = (other.position - node.position) * Vector3.new(1, 0, 1)
			if way.Magnitude > 100 then
				tried += 1
				chassis.Anchored = false
				car:PivotTo(CFrame.lookAlong(node.position + Vector3.new(0, 6, 0), way.Unit))
				chassis.AssemblyLinearVelocity = way.Unit * 50
				local spot = Road.debugVerge(car)
				if spot then
					found += 1
					seen[#seen + 1] = spot
				end
			end
		end
		check("room at the roadside, most places", found >= tried * 0.35, `{found} of {tried}`)
		local onRoad = 0
		for _, spot in seen do
			local hit = workspace:Raycast(spot.Position + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0))
			onRoad += if hit and hit.Instance:GetAttribute("Surface") == "asphalt" then 1 else 0
		end
		check("never in the road", onRoad == 0, onRoad)
		chassis.AssemblyLinearVelocity = Vector3.zero
		local place = CFrame.new(-300, 1.4, 470)
		local function out(id, index)
			Road.debugClear(player)
			car:PivotTo(CFrame.new(-300, 6, 440))
			chassis.AssemblyLinearVelocity = Vector3.zero
			local ground = workspace:Raycast(place.Position + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0))
			local ok = Road.start(player, id, CFrame.new(ground and ground.Position or place.Position))
			local scene = Road.debugScene(player)
			if not ok or not scene then
				return nil, nil
			end
			teleport(player, scene.at + Vector3.new(0, 4, 7))
			task.wait(0.2)
			Road.debugTalk(player)
			return scene, Story.answer(player, index)
		end
		local before = money(player, services)
		local scene, said = out("breakdown", 1)
		check("a proper person, not the stand-in", scene and scene.npc and scene.npc:FindFirstChild("UpperTorso") ~= nil)
		check("a hand with a broken-down car", scene and said and money(player, services) == before + Roadside.Breakdown.Fixed, said and said.line)
		services.HeatService.clear(player)
		before = money(player, services)
		out("breakdown", 2)
		check("or their tools", money(player, services) == before + Roadside.Breakdown.Tools and services.HeatService.getHeat(player) > 5)
		services.HeatService.clear(player)
		before = money(player, services)
		out("crate", 2)
		check("a crate, handed in", money(player, services) == before + Roadside.Crate.Reward, money(player, services) - before)
		before = money(player, services)
		out("crate", 1)
		check("or kept", money(player, services) == before + Roadside.Crate.Keep)
		out("lift", 2)
		check("no is fine", Road.debugGoing(player) == nil)
		scene = out("lift", 1)
		local trip = Road.debugGoing(player)
		check("a hitchhiker gets in", trip ~= nil and trip.npc ~= nil and trip.npc:IsDescendantOf(workspace) and trip.seat ~= nil and trip.seat.Disabled)
		if trip then
			local root = trip.npc:FindFirstChild("HumanoidRootPart")
			check("and sits by you", (root.Position - trip.seat.Position).Magnitude < 4, (root.Position - trip.seat.Position).Magnitude)
			trip.who = Roadside.Lift.Kinds[1]
			before = money(player, services)
			car:PivotTo(CFrame.new(trip.to.at + Vector3.new(0, 6, 0)))
			chassis.AssemblyLinearVelocity = Vector3.zero
			teleport(player, trip.to.at + Vector3.new(0, 6, 8))
			task.wait(0.6)
			-- (their client can shrug off getting in, just moved: try again)
			local wheel = car:FindFirstChildWhichIsA("VehicleSeat", true)
			for _ = 1, 3 do
				if not wheel.Occupant then
					wheel:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
				end
				if waitFor(3, function()
					return Road.debugGoing(player) == nil
				end) then
					break
				end
			end
			check("dropped off and paid", Road.debugGoing(player) == nil and money(player, services) > before and not trip.seat.Disabled, money(player, services) - before)
			player.Character:FindFirstChildOfClass("Humanoid").Sit = false
			task.wait(0.5)
		end
		services.HeatService.clear(player)
		before = money(player, services)
		out("bet", 1)
		trip = Road.debugGoing(player)
		check("a bet's on", trip ~= nil and trip.kind == "bet" and money(player, services) == before - Roadside.Bet.Stake)
		if trip then
			trip.endsAt = workspace:GetServerTimeNow() - 1
			waitFor(3, function()
				return Road.debugGoing(player) == nil
			end)
			check("and lost", Road.debugGoing(player) == nil and money(player, services) == before - Roadside.Bet.Stake)
		end
		scene = out("lift", 9)
		teleport(player, scene.at + Vector3.new(0, 4, 900))
		waitFor(3, function()
			return Road.debugScene(player) == nil
		end)
		check("drive on and they're gone", Road.debugScene(player) == nil)
		Road.debugClear(player)
		services.VehicleService.impound(player)
	end

	local function liveTests(services, player)
		services.GuideService.skip(player)
		services.PoliceService.leaveAlone(player, true)
		services.RoadsideService.debugPause(true)
		services.StoryService.pause(player, true)
		services.PlayerDataService.get(player).story.mission = ""
		for name, part in { train = trainTests, routes = routeTests, casino = casinoTests, roadside = roadsideTests } do
			local ok, err = pcall(part, services, player)
			check(`{name}: ran to the end`, ok, err)
		end
		services.CasinoService.debugMinCrew(nil)
		services.TrainService.debugStop()
		services.PoliceService.leaveAlone(player, false)
		services.HeatService.clear(player)
		services.VehicleService.impound(player)
		teleport(player, Vector3.new(-300, 4, 420))
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
