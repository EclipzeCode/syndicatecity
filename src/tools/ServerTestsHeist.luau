-- Tests for heists (HeistService, Jobs/Heists, Heists/DocksSite). ServerTests passes in its helpers.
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

	local function ruleTests()
		check("a heist pays per crate", Heists.total(6) == 6 * CFG.PayPerCrate and Heists.total(0) == 0 and Heists.total(-2) == 0)
		check("split evenly", Heists.share(6, 3) == 2 * CFG.PayPerCrate and Heists.share(6, 1) == 6 * CFG.PayPerCrate, Heists.share(6, 3))
		check("never by nobody", Heists.share(6, 0) == Heists.total(6))
		local topHauler = 1950 * 1.7
		check("about four or five top Hauler jobs, all of it", Heists.total(CFG.Crates) >= 4 * topHauler * 0.9 and Heists.total(CFG.Crates) <= 5 * topHauler * 1.1, Heists.total(CFG.Crates))
		check("calls come every 20 to 30 minutes of play", Heists.nextCall(0) == 20 * 60 and Heists.nextCall(0.999) < 30 * 60 + 1)
		check("only for a Hauler and up", Heists.whyNot("runner", 2, false) == "rank" and Heists.whyNot("hauler", 2, false) == nil and Heists.whyNot("kingpin", 4, false) == nil, Heists.whyNot("runner", 2, false))
		check("with a crew", Heists.whyNot("hauler", 1, false) == "crew")
		check("and not in the middle of something", Heists.whyNot("hauler", 2, true) == "busy")
		local eye = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1))
		check("a guard sees what's in front of him", Heists.guardSees(eye, Vector3.new(0, 0, -20), false))
		check("not behind him", not Heists.guardSees(eye, Vector3.new(0, 0, 20), false))
		check("nor too far off", not Heists.guardSees(eye, Vector3.new(0, 0, -CFG.GuardSight - 5), false))
		check("nor with cover", not Heists.guardSees(eye, Vector3.new(0, 0, -20), true))
		check("a camera sees cover or not", Heists.cameraSees(eye, Vector3.new(0, 0, -30), true))
		check("unless it's shot out", not Heists.cameraSees(eye, Vector3.new(0, 0, -30), false))
		check("an alarm makes the getaway hotter", Heists.heat(true) > Heists.heat(false) and Heists.heat(true) >= Config.Heat.WantedThreshold)
		local spots = { Near = Vector3.new(DOCKS.Container.X + 100, 0, DOCKS.Container.Z), Far = Vector3.new(0, 0, 0), Farther = Vector3.new(-3000, 0, 0) }
		local picks = {}
		for roll = 0, 0.99, 0.1 do
			picks[Heists.buyer(spots, DOCKS.Container, roll) :: string] = true
		end
		check("the buyer's far from the docks", picks.Near == nil and picks.Far and picks.Farther)
		check("or as far as there is", Heists.buyer({ A = DOCKS.Container + Vector3.new(50, 0, 0), B = DOCKS.Container + Vector3.new(90, 0, 0) }, DOCKS.Container, 0.5) == "B")

		-- the docks, as laid out: the container's doors are out of the cameras' sight, south of it isn't
		local function seenByCamera(point: Vector3): boolean
			for _, spec in DOCKS.Cameras do
				local eye = CFrame.lookAt(spec.At + Vector3.new(0, 12.7, 0), spec.Look)
				if Heists.cameraSees(eye, point, true) then
					return true
				end
			end
			return false
		end
		local doors = DOCKS.Container + Vector3.new(-13, 2, 0)
		check("the cameras don't watch the container's doors", not seenByCamera(doors))
		check("nor north of it, where a van can wait", not seenByCamera(DOCKS.Container + Vector3.new(-22, 2, -24)))
		check("they watch the lane toward the crane and the quay east", seenByCamera(Vector3.new(3410, 2, -810)) and seenByCamera(Vector3.new(3466, 2, -835)))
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
		Heist.debugCall(player)
		check("and yes starts it", Heist.answer(player, true) and Heist.debugActive() ~= nil and player:GetAttribute("Heist") == true)
		local heist = Heist.debugActive()
		check("the set's at the docks", workspace:FindFirstChild("HeistSite") ~= nil and #heist.site.guards == #DOCKS.Beats and #heist.site.cameras == #DOCKS.Cameras)
		check("only one at a time", Heist.debugCall(player) ~= nil)
		local ok, err = Heist.debugTake(player, true)
		check("nothing's taken before looking around", not ok and err == "Look around first", err)

		-- looking around
		teleport(player, DOCKS.Container + Vector3.new(-30, 3, -30))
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
		check("the guards don't see past it", Heist.debugSeen((guard.ground * CFrame.new(0, 3, -12)).Position) ~= "guard")
		teleport(player, DOCKS.Container + Vector3.new(-14, 3, 0))
		check("until the talker walks off", waitFor(2, function()
			return heist.cover == nil
		end))

		-- the take: two crates into the van, waiting south of the container
		local van = Vehicles.debugGive(player, "Van", CFrame.new(DOCKS.Container + Vector3.new(-22, 4, -24)) * CFrame.Angles(0, math.rad(90), 0))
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
		check("the police are on their way", Heat.getHeat(player) >= CFG.Heat.Loud - 1 and player:GetAttribute("HeistHot") == true, Heat.getHeat(player))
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
		van:PivotTo(CFrame.new(DOCKS.Container + Vector3.new(-120, 4, 160)))
		check("out of the docks, it's a delivery", waitFor(3, function()
			return heist.stage == "getaway" and Jobs.isOnJob(player)
		end), heist.stage)
		local contract = Jobs.progressOf(player) and Jobs.progressOf(player).contract
		check("of what came off, to a buyer far away", contract ~= nil and contract.heist == true and contract.units == 3 and contract.payout == Heists.share(3, 1) and (Jobs.dropoffAt(player) - DOCKS.Container).Magnitude >= CFG.BuyerDistance * 0.9, contract and `{contract.units} {contract.payout} {contract.dropoffName}`)
		check("with the police keen", contract ~= nil and contract.risk == CFG.Risk and player:GetAttribute("HasCargo") == true)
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
		Heist.debugCall(player)
		Heist.answer(player, true)
		heist = Heist.debugActive()
		heist.stage = "getaway"
		check("a getaway with nobody on it ends", waitFor(2, function()
			return Heist.debugActive() == nil
		end) and player:GetAttribute("Heist") == nil)
		services.HeistService.debugTick(0)
		heist.site.model:Destroy()

		-- caught with the goods
		reset()
		Heist.debugCall(player)
		Heist.answer(player, true)
		heist = Heist.debugActive()
		Heist.debugScout()
		van = Vehicles.debugGive(player, "Van", CFrame.new(DOCKS.Container + Vector3.new(-22, 4, -24)) * CFrame.Angles(0, math.rad(90), 0))
		task.wait(0.6)
		check("a crate for the bust test", carryOne(), heist.loaded)
		van.DriverSeat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
		waitFor(2, function()
			return Vehicles.getDriver(van) == player
		end)
		van:PivotTo(CFrame.new(DOCKS.Container + Vector3.new(-120, 4, 160)))
		waitFor(3, function()
			return heist.stage == "getaway"
		end)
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
		Heist.debugMinCrew(nil)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
