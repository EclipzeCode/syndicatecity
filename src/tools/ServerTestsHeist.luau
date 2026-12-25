-- Tests for heists (HeistService, Jobs/Heists, Heists/DocksSite and AirfieldSite). ServerTests passes in its helpers.
-- ruleTests and liveTests (one player, with the crew rule eased) run with the rest, or alone with
-- Debug:Invoke("heist tests"); a crew of three's even split is in ServerTestsPartners' crew tests.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Heists = require(ServerScriptService.Server.Jobs.Heists)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Heist
	local DOCKS = CFG.Docks
	local FIELD = CFG.Airfield

	local function ruleTests()
		check("a heist pays per crate", Heists.total(6) == 6 * CFG.PayPerCrate and Heists.total(0) == 0 and Heists.total(-2) == 0)
		check("split evenly", Heists.share(6, 3) == 2 * CFG.PayPerCrate and Heists.share(6, 1) == 6 * CFG.PayPerCrate, Heists.share(6, 3))
		check("never by nobody", Heists.share(6, 0) == Heists.total(6))
		local topHauler = Config.Jobs.Tiers[#Config.Jobs.Tiers].Payout[2] * 1.7
		check("about seven top Hauler jobs, all of it", Heists.total(CFG.Crates) >= 6 * topHauler and Heists.total(CFG.Crates) <= 8 * topHauler, Heists.total(CFG.Crates))
		check("calls come every 20 to 30 minutes of play", Heists.nextCall(0) == 20 * 60 and Heists.nextCall(0.999) < 30 * 60 + 1)
		check("only for a Hauler and up", Heists.whyNot("runner", 2, false) == "rank" and Heists.whyNot("hauler", 2, false) == nil and Heists.whyNot("kingpin", 4, false) == nil, Heists.whyNot("runner", 2, false))
		check("with a crew", Heists.whyNot("hauler", 1, false) == "crew")
		check("and not in the middle of something", Heists.whyNot("hauler", 2, true) == "busy")
		-- the plan and the roles
		check("no alarm pays more", Heists.share(6, 1, true) == math.round(6 * CFG.PayPerCrate * (1 + CFG.QuietShare)) and Heists.share(6, 1, false) == Heists.share(6, 1), Heists.share(6, 1, true))
		check("a car takes fewer crates", Heists.capacity("van") == CFG.Crates and Heists.capacity("car") == CFG.Plan.CarCrates and CFG.Plan.CarCrates < CFG.Crates)
		check("so does a plane", Heists.capacity("plane") == CFG.Plan.PlaneCrates and CFG.Plan.PlaneCrates < CFG.Crates)
		-- the two heists, turn about
		check("the calls take turns", Heists.nextSite("Docks", 0.9) == "Airfield" and Heists.nextSite("Airfield", 0) == "Docks")
		check("the first is either", Heists.nextSite(nil, 0) == "Docks" and Heists.nextSite(nil, 0.99) == "Airfield")
		check("help adds up", Heists.helpPrice(false, false) == 0 and Heists.helpPrice(true, true) == CFG.Plan.CopPrice + CFG.Plan.LookoutPrice)
		check("and is worth less than two crates", Heists.helpPrice(true, true) < 2 * CFG.PayPerCrate)
		local roles: { [string]: any } = { muscle = "a", lookout = "b" }
		Heists.assign(roles, "a", "talker")
		check("a free role's taken", roles.talker == "a" and roles.muscle == nil and roles.lookout == "b")
		Heists.assign(roles, "a", "lookout")
		check("a taken one's swapped", roles.lookout == "a" and roles.talker == "b")
		Heists.assign(roles, "a", "lookout")
		check("asking for your own changes nothing", roles.lookout == "a" and roles.talker == "b")
		check("a way round is longer, not too long", Heists.detour(1000, 1300) ~= nil and Heists.detour(1000, 1020) == nil and Heists.detour(1000, 2000) == nil)
		check("the best is in the middle", (Heists.detour(1000, 1300) :: number) < (Heists.detour(1000, 1450) :: number))
		local eye = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1))
		check("a guard sees what's in front of him", Heists.guardSees(eye, Vector3.new(0, 0, -20), false))
		check("not behind him", not Heists.guardSees(eye, Vector3.new(0, 0, 20), false))
		check("nor too far off", not Heists.guardSees(eye, Vector3.new(0, 0, -CFG.GuardSight - 5), false))
		check("nor with cover", not Heists.guardSees(eye, Vector3.new(0, 0, -20), true))
		check("a camera sees cover or not", Heists.cameraSees(eye, Vector3.new(0, 0, -30), true))
		check("unless it's shot out", not Heists.cameraSees(eye, Vector3.new(0, 0, -30), false))
		check("an alarm makes the getaway hotter", Heists.heat(true) > Heists.heat(false) and Heists.heat(true) >= Config.Heat.WantedThreshold)
		local spots = { Near = Vector3.new(DOCKS.Goods.X + 100, 0, DOCKS.Goods.Z), Far = Vector3.new(0, 0, 0), Farther = Vector3.new(-3000, 0, 0) }
		local picks = {}
		for roll = 0, 0.99, 0.1 do
			picks[Heists.buyer(spots, DOCKS.Goods, roll) :: string] = true
		end
		check("the buyer's far from the docks", picks.Near == nil and picks.Far and picks.Farther)
		check("or as far as there is", Heists.buyer({ A = DOCKS.Goods + Vector3.new(50, 0, 0), B = DOCKS.Goods + Vector3.new(90, 0, 0) }, DOCKS.Goods, 0.5) == "B")

		-- the docks, as laid out: the container's doors are out of the cameras' sight, south of it isn't
		local function seenByCamera(point: Vector3, layout: any?): boolean
			for _, spec in (layout or DOCKS).Cameras do
				local eye = CFrame.lookAt(spec.At + Vector3.new(0, 12.7, 0), spec.Look)
				if Heists.cameraSees(eye, point, true) then
					return true
				end
			end
			return false
		end
		local doors = DOCKS.Goods + Vector3.new(-13, 2, 0)
		check("the cameras don't watch the container's doors", not seenByCamera(doors))
		check("nor north of it, where a van can wait", not seenByCamera(DOCKS.Goods + Vector3.new(-22, 2, -24)))
		check("they watch the lane toward the crane and the quay east", seenByCamera(Vector3.new(3410, 2, -810)) and seenByCamera(Vector3.new(3466, 2, -835)))
		-- and the airfield: the ramp and the plane's side are safe, the hangar lane and the lot's edge aren't
		check("the cameras don't watch the plane's ramp", not seenByCamera(FIELD.Goods + Vector3.new(0, 3, 24), FIELD) and not seenByCamera(FIELD.Goods + Vector3.new(0, 2, 36), FIELD))
		check("nor behind it, where a van can wait", not seenByCamera(FIELD.Goods + Vector3.new(0, 2, 52), FIELD))
		local hidden = true
		for z = 34, -30, -8 do
			hidden = hidden and not seenByCamera(FIELD.Goods + Vector3.new(-9.5, 3, z), FIELD)
		end
		check("nor close along its west side, to the runway", hidden)
		check("they watch the lane by the hangar and the edge of the lot", seenByCamera(Vector3.new(-3057, 3, 885), FIELD) and seenByCamera(Vector3.new(-3138, 3, 860), FIELD))
	end

	local function liveTests(services, player)
		local Heist, Jobs, Heat, Vehicles = services.HeistService, services.JobService, services.HeatService, services.VehicleService
		local Data, Economy = services.PlayerDataService, services.EconomyService
		local function reset()
			Heist.debugEnd()
			task.wait(1.2)
			Jobs.debugFail(player)
			Heat.clear(player)
			services.EvidenceService.debugClear(player)
			services.PoliceService.debugReset(player)
			local data = Data.get(player)
			table.clear(data.debts)
			data.lieutenant = ""
		end
		services.PartnerService.leave(player)
		services.ProgressionService.debugSet(player, 900, "kingpin")
		reset()
		Heist.debugMinCrew(nil)
		check("no heist without a crew", Heist.debugCall(player) == "crew")
		Heist.debugMinCrew(1)
		check("a call comes", Heist.debugCall(player) == nil and Heist.debugCalled(player))
		check("saying no costs nothing", Heist.answer(player, false) and Heist.debugActive() == nil and not Heist.debugCalled(player) and (Heist.debugDue(player) or 0) > os.clock() + 60)

		-- saying yes
		Heist.debugCall(player, "Docks")
		check("and yes starts it", Heist.answer(player, true) and Heist.debugActive() ~= nil and player:GetAttribute("Heist") == true)
		local heist = Heist.debugActive()
		check("the set's at the docks", workspace:FindFirstChild("HeistSite") ~= nil and #heist.site.guards == #DOCKS.Beats and #heist.site.cameras == #DOCKS.Cameras)
		check("only one at a time", Heist.debugCall(player) ~= nil)
		local ok, err = Heist.debugTake(player, true)
		check("nothing's taken before looking around", not ok and err == "Look around first", err)

		-- the plan, before anything's touched
		local PLAN = CFG.Plan
		check("it starts as a van, straight there, no help", heist.plan.vehicle == "van" and heist.plan.route == "straight" and not heist.plan.cop and not heist.plan.lookout and not heist.plan.locked)
		check("the buyer's settled from the start", heist.buyer ~= nil)
		check("the host drives", player:GetAttribute("HeistRole") == "driver" and select(2, Heist.plan(player, "role", "muscle")) == "You're driving")
		check("a pair can take a car", Heist.plan(player, "vehicle", "car") and heist.plan.vehicle == "car")
		heist.crewSize = 3
		Heist.plan(player, "vehicle", "van")
		check("three can't", select(2, Heist.plan(player, "vehicle", "car")) == "You won't all fit in a car" and heist.plan.vehicle == "van")
		heist.crewSize = 1
		check("nonsense is refused", not Heist.plan(player, "vehicle", "tank") and not Heist.plan(player, "help", 5) and not Heist.plan(player, nil, nil))
		local cash = Economy.balance(player, "dirty")
		Economy.spend(player, "dirty", cash, "test")
		check("help needs the cash", select(2, Heist.plan(player, "help", "cop")) == "You haven't got the dirty cash" and not heist.plan.cop)
		Economy.grant(player, "dirty", 10000, "test")
		check("with it, both", Heist.plan(player, "help", "cop") and Heist.plan(player, "help", "lookout") and heist.plan.cop and heist.plan.lookout)
		check("nothing's paid yet", Economy.balance(player, "dirty") == 10000)
		local via = heist.via
		heist.via = nil
		check("no back roads if there aren't any", not Heist.plan(player, "route", "back"))
		heist.via = via or Vector3.new(2000, 0, -400)
		check("else they can be the way out", Heist.plan(player, "route", "back") and heist.plan.route == "back")

		-- looking around
		teleport(player, DOCKS.Goods + Vector3.new(-30, 3, -30))
		check("being there marks the guards and cameras", waitFor(CFG.ScoutSeconds + 3, function()
			return heist.scouted and heist.stage == "take"
		end), heist.scoutSeconds)

		-- who sees what
		local guard = heist.site.guards[1]
		local inFront = guard.ground * CFrame.new(0, 3, -12)
		check("a guard sees a crate in front of him", Heist.debugSeen(inFront.Position) == "guard", Heist.debugSeen(inFront.Position))
		-- (with cover, so a guard walking by doesn't see it first: cameras don't care about cover)
		heist.cover = "talk"
		check("a camera sees the quay east of the container, cover or not", Heist.debugSeen(Vector3.new(3466, 3, -835)) == "camera", Heist.debugSeen(Vector3.new(3466, 3, -835)))
		heist.cover = nil

		-- cover: talking to the gate guard
		teleport(player, DOCKS.GatePost + Vector3.new(-6, 3, 0))
		ok, err = Heist.debugTalk(player)
		check("talking to the guard is cover", ok and heist.cover == "talk" and heist.clockEndsAt ~= nil, err)
		check("the plan's set, and the help paid for", heist.plan.locked and Economy.balance(player, "dirty") == 10000 - PLAN.CopPrice - PLAN.LookoutPrice, Economy.balance(player, "dirty"))
		check("the hired lookout shows them the police", player:GetAttribute("HeistSight") == true)
		check("and it can't be changed now", not Heist.plan(player, "vehicle", "car") and not Heist.plan(player, "help", "cop"))
		check("the guards don't see past it", Heist.debugSeen((guard.ground * CFrame.new(0, 3, -12)).Position) ~= "guard")
		teleport(player, DOCKS.Goods + Vector3.new(-14, 3, 0))
		check("until the talker walks off", waitFor(2, function()
			return heist.cover == nil
		end))

		-- the take: two crates into the van, waiting south of the container
		local van = Vehicles.debugGive(player, "Van", CFrame.new(DOCKS.Goods + Vector3.new(-22, 4, -24)) * CFrame.Angles(0, math.rad(90), 0))
		task.wait(0.6)
		heist.cover = "talk"
		heist.talker = nil
		-- (behind the van, by its load)
		local function byTheVan()
			local slot = van:FindFirstChild("CargoCrate")
			teleport(player, slot.Position - van:GetPivot().LookVector * 7 + Vector3.new(0, 1, 0))
		end
		local function carryOne(): boolean
			heist.cover = "distract"
			heist.distractUntil = os.clock() + 30
			teleport(player, heist.site.doorway.Position + Vector3.new(-3, 1, 0))
			local took = Heist.debugTake(player)
			byTheVan()
			return took and waitFor(2, function()
				return player:GetAttribute("CarryingCrate") == nil
			end)
		end
		check("a crate comes out of the container", (function()
			heist.cover = "distract"
			heist.distractUntil = os.clock() + 30
			teleport(player, heist.site.doorway.Position + Vector3.new(-3, 1, 0))
			local took = Heist.debugTake(player)
			return took and player:GetAttribute("CarryingCrate") == true and heist.taken == 1
		end)())
		ok, err = Heist.debugTake(player)
		check("one at a time", not ok and err == "Your hands are full", err)
		byTheVan()
		check("and goes in the van", waitFor(2, function()
			return heist.loaded == 1 and player:GetAttribute("CarryingCrate") == nil and van:GetAttribute("HeistCrates") == 1
		end), `{heist.loaded} {player:GetAttribute("CarryingCrate")}`)
		check("another", carryOne() and heist.loaded == 2, heist.loaded)

		-- seen
		heist.cover = nil
		heist.distractUntil = nil
		teleport(player, heist.site.doorway.Position + Vector3.new(-3, 1, 0))
		heist.cover = "distract"
		heist.distractUntil = os.clock() + 30
		Heist.debugTake(player)
		heist.cover, heist.distractUntil = nil, nil
		teleport(player, Vector3.new(3466, 3, -835))
		check("a camera that sees a crate sets off the alarm", waitFor(2, function()
			return heist.alarm and heist.closed
		end))
		check("the police are on their way", Heat.getHeat(player) >= CFG.Heat.Loud - 5 and player:GetAttribute("HeistHot") == true, Heat.getHeat(player))
		check("but the bent cop's looking away", heist.copUntil ~= nil and heist.copUntil > os.clock() + 40)
		services.PoliceService.debugReset(player)
		task.wait(2.5)
		local after = 0
		for _, cop in services.PoliceService.debugSnapshot() do
			after += if cop.target == player then 1 else 0
		end
		check("so no new police come", after == 0 and Heat.isWanted(player), after)
		ok, err = Heist.debugTake(player, true)
		check("and that's the end of taking", not ok and err == "It's too late for that", err)
		byTheVan()
		check("what's in hand still goes in", waitFor(2, function()
			return heist.loaded == 3
		end), heist.loaded)

		-- the getaway
		van.DriverSeat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
		waitFor(2, function()
			return Vehicles.getDriver(van) == player
		end)
		van:PivotTo(CFrame.new(DOCKS.Goods + Vector3.new(-120, 4, 160)))
		check("out of the docks, it's a delivery", waitFor(3, function()
			return heist.stage == "getaway" and Jobs.isOnJob(player)
		end), heist.stage)
		local contract = Jobs.progressOf(player) and Jobs.progressOf(player).contract
		check("of what came off, to a buyer far away", contract ~= nil and contract.heist == true and contract.units == 3 and contract.payout == Heists.share(3, 1) and (Jobs.dropoffAt(player) - DOCKS.Goods).Magnitude >= CFG.BuyerDistance * 0.9, contract and `{contract.units} {contract.payout} {contract.dropoffName}`)
		check("with the police keen", contract ~= nil and contract.risk == CFG.Risk and player:GetAttribute("HasCargo") == true)
		-- the back roads
		Heat.raiseTo(player, 85)
		van:PivotTo(CFrame.new(heist.via + Vector3.new(0, 6, 0)))
		check("past the back roads' point, the extra police are gone", waitFor(3, function()
			return heist.viaDone and player:GetAttribute("HeistHot") == nil
		end))
		check("and it's cooler", Heat.getHeat(player) <= 85 - CFG.Plan.BackHeat + 5, Heat.getHeat(player))
		-- spikes
		check("only the Muscle throws spikes", not Heist.plan(player, "spikes"))
		heist.plan.roles.muscle = player
		heist.copUntil = 0
		Heat.clear(player)
		services.PoliceService.debugReset(player)
		ok, err = Heist.plan(player, "spikes")
		check("not at nobody", not ok and err == "No one's close enough" and heist.spikes == CFG.Roles.Spikes, err)
		Heat.raiseTo(player, 85)
		local chaser: any = nil
		waitFor(5, function()
			for _, cop in services.PoliceService.debugSnapshot() do
				if cop.target == player and not cop.disabled then
					chaser = cop
				end
			end
			return chaser ~= nil
		end)
		if chaser then
			chaser.car:PivotTo(van:GetPivot() * CFrame.new(0, 1, 40))
		end
		ok, err = Heist.plan(player, "spikes")
		check("a police car close behind is stopped", ok and heist.spikes == CFG.Roles.Spikes - 1 and chaser ~= nil and chaser.car:GetAttribute("BrokenDown") == true, err)
		heist.plan.roles.muscle = nil
		Heat.clear(player)
		services.PoliceService.debugReset(player)
		local had = Economy.balance(player, "dirty")
		player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		Heat.clear(player)
		teleport(player, Jobs.dropoffAt(player) + Vector3.new(3, 3, 0))
		task.wait(0.3)
		Jobs.debugHandOver(player, 999)
		check("the buyer pays the share", waitFor(3, function()
			return Economy.balance(player, "dirty") - had >= Heists.share(3, 1)
		end), Economy.balance(player, "dirty") - had)
		check("and that's the heist done", waitFor(2, function()
			return Heist.debugActive() == nil
		end) and player:GetAttribute("Heist") == nil and player:GetAttribute("HeistHot") == nil)
		check("the set comes down after", waitFor(35, function()
			return workspace:FindFirstChild("HeistSite") == nil
		end))

		-- the job ending without a word (the host left, or a crewmate finished it) still ends the heist
		reset()
		Heist.debugCall(player, "Docks")
		Heist.answer(player, true)
		heist = Heist.debugActive()
		heist.stage = "getaway"
		check("a getaway with nobody on it ends", waitFor(2, function()
			return Heist.debugActive() == nil
		end) and player:GetAttribute("Heist") == nil)
		services.HeistService.debugTick(0)
		check("and its set and cameras go too", waitFor(3, function()
			return heist.site.model.Parent == nil and heist.site.cameras[1].Parent == nil
		end))

		-- caught with the goods
		reset()
		Heist.debugCall(player, "Docks")
		Heist.answer(player, true)
		heist = Heist.debugActive()
		Heist.debugScout()
		-- (in a car, this time)
		check("the car's the getaway", Heist.plan(player, "vehicle", "car"))
		van = Vehicles.debugGive(player, "Sedan", CFrame.new(DOCKS.Goods + Vector3.new(-22, 4, -24)) * CFrame.Angles(0, math.rad(90), 0))
		task.wait(0.6)
		check("a crate for the bust test", carryOne(), heist.loaded)
		van.DriverSeat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
		waitFor(2, function()
			return Vehicles.getDriver(van) == player
		end)
		van:PivotTo(CFrame.new(DOCKS.Goods + Vector3.new(-120, 4, 160)))
		waitFor(3, function()
			return heist.stage == "getaway"
		end)
		contract = Jobs.progressOf(player) and Jobs.progressOf(player).contract
		check("away in a car, with the extra for no alarm", contract ~= nil and contract.kind == "car" and contract.payout == Heists.share(1, 1, true), contract and `{contract.kind} {contract.payout}`)
		local evidence = services.EvidenceService.total(player)
		Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
		services.PoliceService.bust(player)
		check("arrested with it, the police have much more on you", services.EvidenceService.total(player) - evidence >= CFG.CaughtEvidence * 0.9, services.EvidenceService.total(player) - evidence)
		check("and the heist's over", waitFor(2, function()
			return Heist.debugActive() == nil
		end))
		services.InterrogationService.debugEnd(player)
		services.JailService.debugReset(player)
		reset()

		-- the airfield, flown out
		check("the airfield can call too", Heist.debugCall(player, "Airfield") == nil)
		Heist.answer(player, true)
		heist = Heist.debugActive()
		check("the plane's on the lot", heist ~= nil and heist.where == "Airfield" and workspace:FindFirstChild("HeistSite") ~= nil and workspace.HeistSite:FindFirstChild("CargoPlane") ~= nil)
		check("no car from there", not Heist.plan(player, "vehicle", "car"))
		heist.via = heist.via or Vector3.new(-2000, 0, 400)
		Heist.plan(player, "route", "back")
		check("a plane, though, and straight there", Heist.plan(player, "vehicle", "plane") and heist.plan.vehicle == "plane" and heist.plan.route == "straight")
		check("with no back roads", select(2, Heist.plan(player, "route", "back")) == "There are no back roads up there")
		heist.crewSize = 3
		Heist.plan(player, "vehicle", "van")
		check("three won't fit", select(2, Heist.plan(player, "vehicle", "plane")) == "You won't all fit in a plane")
		heist.crewSize = 1
		Heist.plan(player, "vehicle", "plane")
		check("nothing's left for them before they look around", heist.loaner == nil)
		teleport(player, FIELD.Goods + Vector3.new(0, 3, 56))
		check("then there's a plane on the runway", waitFor(CFG.ScoutSeconds + 3, function()
			return heist.scouted and heist.loaner ~= nil and Vehicles.getPlayerCraft(player) == heist.loaner
		end))
		check("the host's to fly, but not to keep", heist.loaner ~= nil and heist.loaner:GetAttribute("Loaner") == true and Data.get(player).cars.Plane == nil)
		local loaner = heist.loaner
		Heist.plan(player, "vehicle", "van")
		check("back to the van, it's gone", loaner.Parent == nil and heist.loaner == nil)
		Heist.plan(player, "vehicle", "plane")
		local plane = heist.loaner
		check("and there again", plane ~= nil and plane.Parent ~= nil)

		-- the plane hides whoever's behind it from the guards
		local walker = heist.site.guards[1]
		local kept = walker.ground
		walker.ground = CFrame.lookAt(FIELD.Goods + Vector3.new(26, 0, 6), FIELD.Goods + Vector3.new(0, 0, 6))
		check("the plane's in a guard's way", Heist.debugSeen(FIELD.Goods + Vector3.new(-9.5, 3, 6)) ~= "guard")
		check("not in front of it", Heist.debugSeen(FIELD.Goods + Vector3.new(12, 3, 6)) == "guard", Heist.debugSeen(FIELD.Goods + Vector3.new(12, 3, 6)))
		walker.ground = kept

		-- the pump
		teleport(player, FIELD.Switch + Vector3.new(3, 3, 3))
		local cool = Heat.getHeat(player)
		ok, err = Heist.debugCutSwitch(player)
		check("stopping the pump is cover, for some heat", ok and heist.cover == "distract" and Heat.getHeat(player) >= cool + CFG.DistractHeat - 3, err)
		local left = (heist.clockEndsAt or 0) - workspace:GetServerTimeNow()
		check("and keeps the plane there longer", left > FIELD.Clock + FIELD.SwitchSeconds - 3 and left <= FIELD.Clock + FIELD.SwitchSeconds + 1, left)
		heist.distractUntil = nil
		Heist.debugCutSwitch(player)
		check("only once", (heist.clockEndsAt or 0) - workspace:GetServerTimeNow() <= left)

		-- up the ramp, and round to the plane
		local function byPlane(): boolean
			heist.cover, heist.distractUntil = "distract", os.clock() + 30
			teleport(player, heist.site.doorway.Position + Vector3.new(0, 1.5, 3))
			local took = Heist.debugTake(player)
			teleport(player, (plane:FindFirstChild("CargoCrate") :: BasePart).Position + Vector3.new(0, 0, 7))
			return took and waitFor(2, function()
				return player:GetAttribute("CarryingCrate") == nil
			end)
		end
		check("crates go in the plane", byPlane() and byPlane() and heist.loaded == 2 and not heist.alarm, heist.loaded)
		heist.taken = CFG.Plan.PlaneCrates
		ok, err = Heist.debugTake(player, true)
		check("only so many", not ok and err == "That's all the plane takes", err)
		plane.DriverSeat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
		waitFor(2, function()
			return Vehicles.getDriver(plane) == player
		end)
		plane:PivotTo(CFrame.new(FIELD.Goods + Vector3.new(220, 60, -80)) * CFrame.Angles(0, math.rad(-90), 0))
		check("away, it's a drop", waitFor(3, function()
			return heist.stage == "getaway" and Jobs.isOnJob(player)
		end), heist.stage)
		contract = Jobs.progressOf(player) and Jobs.progressOf(player).contract
		local zone: BasePart? = nil
		for _, point in CollectionService:GetTagged(Config.Tags.Dropoff) do
			if contract and point.Name == contract.dropoffName then
				zone = point
			end
		end
		check("over a field far away", contract ~= nil and contract.kind == "plane" and contract.payout == Heists.share(2, 1, true) and zone ~= nil and zone:GetAttribute("Kind") == "plane" and (zone.Position - FIELD.Goods).Magnitude >= CFG.BuyerDistance * 0.9, contract and `{contract.kind} {contract.payout} {contract.dropoffName}`)
		had = Economy.balance(player, "dirty")
		check("dropped on it", zone ~= nil and Jobs.debugAirDrop(player, (zone :: BasePart).Position + Vector3.new(20, 150, 0)) == true)
		check("the buyer pays for it", waitFor(8, function()
			return Economy.balance(player, "dirty") - had >= Heists.share(2, 1, true)
		end), Economy.balance(player, "dirty") - had)
		check("and that's the airfield done", waitFor(3, function()
			return Heist.debugActive() == nil
		end))
		check("with the plane still theirs to land", plane.Parent ~= nil and Vehicles.getPlayerCraft(player) == plane)
		player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		Vehicles.takeBack(plane)
		check("and it can be taken back", plane.Parent == nil and Vehicles.getPlayerCraft(player) == nil)
		reset()
		Heist.debugMinCrew(nil)
		-- (well away from the runway for whatever's next)
		teleport(player, DOCKS.Goods + Vector3.new(-120, 4, 160))
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
