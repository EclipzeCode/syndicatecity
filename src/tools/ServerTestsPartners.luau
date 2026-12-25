-- Tests for jobs with a friend (Config.Partners). ServerTests passes in its helpers.
-- partnerRuleTests and soloTests run with the rest. pairTests needs two real players, so it runs on
-- its own in a two-client test, started from a plugin or the command bar's security level:
--   game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "partners")
-- (Main.server sees the argument, runs them and ends the test with the results).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Analytics = require(ServerScriptService.Server.Analytics)
local Handoff = require(ServerScriptService.Server.Jobs.Handoff)
local Partners = require(ServerScriptService.Server.Jobs.Partners)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Partners

	local function partnerRuleTests()
		check("a partner gets twice the job", Partners.pay(1000, "car", "kingpin") == 2000, Partners.pay(1000, "car", "kingpin"))
		check("and the host as much again on top", Partners.hostBonus(1000) == 1000)
		check("a job your rank can take pays in full", Partners.paidAs("car", "runner").Id == "car")
		check("one size above it too", Partners.paidAs("car", "courier").Id == "car" and Partners.paidAs("plane", "captain").Id == "plane")
		check("bigger ones pay like that size", Partners.paidAs("plane", "courier").Id == "car" and Partners.paidAs("boat", "runner").Id == "van")
		check("so a newcomer on a plane job makes less", Partners.pay(4800, "plane", "courier") == 1000, Partners.pay(4800, "plane", "courier"))
		check("smaller jobs aren't scaled up", Partners.pay(1000, "backpack", "kingpin") == 2000)
		check("half the Street Rep", Partners.streetRep("car", "High-value", "runner") == 4, Partners.streetRep("car", "High-value", "runner"))
		check("a good team makes more each job, up to a point", Partners.teamShare(1) == 0 and Partners.teamShare(2) == CFG.TeamStep and Partners.teamShare(50) == CFG.TeamMax)
		check("both of them", Partners.pay(1000, "car", "kingpin", 0.1) == 2200 and Partners.hostBonus(1000, 0.1) == 1100, Partners.pay(1000, "car", "kingpin", 0.1))
		check("finishing for someone takes the drive that's left and some", Partners.finishSeconds(100) == 195 and Partners.finishSeconds(0) == CFG.Finish.Min and Partners.finishSeconds(9999) == CFG.Finish.Max and Partners.finishSeconds(math.huge) == CFG.Finish.Max, Partners.finishSeconds(100))
		check("never none", Partners.streetRep("backpack", "Routine", "courier") >= 1)
		check("no pay for nothing", Partners.pay(0, "car", "runner") == 0 and Partners.hostBonus(0) == 0)
		check("paid for riding along", Partners.unpaid(true, 60, 100, 0) == nil)
		check("not for part of the way", Partners.unpaid(true, 59, 100, 0) == "ride")
		check("nor from far off", Partners.unpaid(false, 100, 100, 0) == "away")
		check("nor past the hour's limit", Partners.unpaid(true, 100, 100, CFG.MaxPerHour) == "limit")

		-- crews
		check("each of a crew of three makes less", Partners.pay(1000, "van", "kingpin", 0, 2) == 1700 and Partners.pay(1000, "van", "kingpin", 0, 3) == 1400, Partners.pay(1000, "van", "kingpin", 0, 3))
		check("but more come, so it adds up to more", 3 * Partners.pay(1000, "van", "kingpin", 0, 3) > 2 * Partners.pay(1000, "van", "kingpin", 0, 2))
		check("and each still makes more than alone", Partners.pay(1000, "van", "kingpin", 0, 3) > 1000)
		check("never more than the crew's biggest share", Partners.crewScale(9) == CFG.CrewScale[#CFG.CrewScale] and Partners.crewScale(0) == 1)
		check("the host makes a bit more for each one", Partners.hostBonus(1000, 0, 2) == 1050 and Partners.hostBonus(1000, 0, 3) == 1100, Partners.hostBonus(1000, 0, 3))
		check("and nothing for nobody", Partners.hostBonus(1000, 0, 0) == 0)
		check("a van seats a crew of four", Partners.seats("van") == 3 and Partners.seats("car") == 1, `{Partners.seats("van")} {Partners.seats("car")}`)
		check("on foot, anyone", Partners.seats("backpack") == CFG.CrewSize - 1)

		local SEAT = Config.Weapons.Pistol.Seat
		check("aim from a parked car is steady", SeatShooting.spread(0) == SEAT.Spread)
		check("worse at speed, up to a point", SeatShooting.spread(SEAT.FullSpeed / 2) > SEAT.Spread and SeatShooting.spread(1000) == SEAT.Spread + SEAT.MovingSpread)
		local rng, widest = Random.new(5), 0
		local ahead = Vector3.new(3, 1, -8) * 10
		for _ = 1, 400 do
			local off = SeatShooting.scatter(ahead, 3.5, rng)
			widest = math.max(widest, math.deg(off:Angle(ahead)))
			if math.abs(off.Magnitude - ahead.Magnitude) > 0.01 then
				widest = math.huge
			end
		end
		check("shots stay within the spread, and use it", widest <= 3.51 and widest > 2.5, widest)
	end

	-- What there is to check with one player.
	local function soloTests(services, player)
		local Jobs, Partner = services.JobService, services.PartnerService
		Jobs.debugFail(player)
		local ok, err = Partner.invite(player, player.UserId)
		check("no partner without a job", not ok and err == "Take a job first", err)
		Jobs.debugAccept(player)
		check("you can't ask yourself", not Partner.invite(player, player.UserId))
		check("nor nobody", not Partner.invite(player, 1) and not Partner.invite(player, "x") and not Partner.invite(player, nil) and not Partner.invite(player, 0 / 0))
		check("nothing to answer", not Partner.answer(player, true) and not Partner.answer(player, "yes"))
		check("nothing to leave", not Partner.leave(player))
		local progress = Jobs.progressOf(player)
		check("a job's progress, before the pickup", progress and progress.loadedAt == nil and progress.collector == nil)
		Jobs.debugLoad(player)
		progress = Jobs.progressOf(player)
		check("and after it", progress and progress.loadedAt ~= nil and progress.collector ~= nil)
		Jobs.debugFail(player)
		check("and none without a job", Jobs.progressOf(player) == nil)
		check("invites can be switched off", services.SettingsService.set(player, "partners", false) and not services.SettingsService.enabled(player, "partners"))
		services.SettingsService.set(player, "partners", true)
	end

	local function pairTests(services, host, partner)
		local Jobs, Partner, Economy = services.JobService, services.PartnerService, services.EconomyService
		local Data, Progression, Heat = services.PlayerDataService, services.ProgressionService, services.HeatService
		local points = {}
		for _, tag in { Config.Tags.Pickup, Config.Tags.Dropoff } do
			for _, part in CollectionService:GetTagged(tag) do
				points[part.Name] = part.Position
			end
		end
		for _, player in { host, partner } do
			services.GuideService.skip(player)
			Progression.debugSet(player, 900, "kingpin")
			table.clear(Data.get(player).debts)
		end
		local function both(position)
			teleport(host, position)
			teleport(partner, position + Vector3.new(6, 0, 0))
			task.wait(0.3)
		end
		local function start(terms)
			Jobs.debugFail(host)
			Partner.debugReset()
			local contract = Jobs.debugBoardWithTerms(terms or "disclosed")
			local ok, err = Jobs.debugAccept(host, contract.id)
			check("the host takes a job", ok, err)
			Jobs.debugSetTrait(host, nil)
			Jobs.debugSetScam(host, false)
			both(points[contract.pickupName])
			return contract
		end
		local function dirty(player)
			return Economy.balance(player, "dirty")
		end
		local function handOver(contract, withPartner)
			teleport(host, points[contract.dropoffName])
			if withPartner then
				teleport(partner, points[contract.dropoffName] + Vector3.new(6, 0, 0))
			end
			task.wait(0.3)
			local mine, theirs = dirty(host), dirty(partner)
			Jobs.debugHandOver(host, 999)
			waitFor(3, function()
				return dirty(host) ~= mine
			end)
			task.wait(0.3)
			return dirty(host) - mine, dirty(partner) - theirs
		end
		-- room for a car by the host, wherever there's ground: some pickups are on a pier, with boats
		-- moored at it
		local function besideHost()
			local at = host.Character:GetPivot().Position
			local feet = at.Y - 3
			for away = 14, 70, 7 do
				for _, offset in { Vector3.zAxis, -Vector3.zAxis, Vector3.xAxis, -Vector3.xAxis } do
					local spot = at + offset * away + Vector3.new(0, 4, 0)
					local clear = true
					-- (under each corner, not just the middle)
					for _, corner in { Vector3.zero, Vector3.new(4, 0, 8), Vector3.new(-4, 0, 8), Vector3.new(4, 0, -8), Vector3.new(-4, 0, -8) } do
						local ground = workspace:Raycast(spot + corner, Vector3.new(0, -14, 0))
						clear = clear and ground ~= nil and ground.Material ~= Enum.Material.Water and math.abs(ground.Position.Y - feet) < 1.5
					end
					if clear then
						return CFrame.new(spot)
					end
				end
			end
			return host.Character:GetPivot() * CFrame.new(0, 4, 14)
		end
		local function lastPaid()
			local events = Analytics.debugRecent("PartnerPaid")
			return events[#events]
		end

		-- inviting
		local contract = start()
		teleport(partner, points[contract.pickupName] + Vector3.new(CFG.InviteDistance + 30, 0, 0))
		task.wait(0.3)
		local ok, err = Partner.invite(host, partner.UserId)
		check("they have to be close", not ok and string.find(err, "too far") ~= nil, err)
		both(points[contract.pickupName])
		services.SettingsService.set(partner, "partners", false)
		ok, err = Partner.invite(host, partner.UserId)
		check("and taking invites", not ok and string.find(err, "taking invites") ~= nil, err)
		services.SettingsService.set(partner, "partners", true)
		Heat.raiseTo(partner, Config.Heat.WantedThreshold + 5)
		ok, err = Partner.invite(host, partner.UserId)
		check("and not wanted", not ok and string.find(err, "police") ~= nil, err)
		Heat.clear(partner)
		ok, err = Partner.invite(host, partner.UserId)
		check("then they're asked", ok and Partner.debugInvite(partner) ~= nil, `{err}: {host.Character:GetPivot().Position} {partner.Character:GetPivot().Position} {partner.Character:FindFirstChildOfClass("Humanoid").Health}, jailed {partner:GetAttribute("Jailed")}, {contract.pickupName} at {points[contract.pickupName]}`)
		check("only once at a time", not Partner.invite(host, partner.UserId))
		check("the host can't answer for them", not Partner.answer(host, true) and Partner.debugPair(host) == nil)
		check("they can say no", Partner.answer(partner, false) and Partner.debugPair(partner) == nil and Partner.debugInvite(partner) == nil)
		ok, err = Partner.invite(host, partner.UserId)
		check("no asking again straight away", not ok and string.find(err, "minute") ~= nil, err)
		Partner.debugReset()
		check("and yes", Partner.invite(host, partner.UserId) and Partner.answer(partner, true))
		local pair = Partner.debugPair(host)
		check("that pairs them up", pair ~= nil and pair == Partner.debugPair(partner) and pair.host == host and pair.partner == partner)
		check("each shows the other's name", host:GetAttribute("Partner") == partner.DisplayName and partner:GetAttribute("Partner") == host.DisplayName)
		ok, err = Jobs.debugAccept(partner)
		check("a partner can't take a job meanwhile", not ok and string.find(err, "Leave it first") ~= nil, err)
		check("the job isn't theirs", not Jobs.isOnJob(partner) and Jobs.isOnJob(host))

		-- getting paid
		Jobs.debugLoad(host)
		check("nor is the cargo", partner:GetAttribute("HasCargo") ~= true and Jobs.getCargoRisk(partner) == 0)
		task.wait(3.5)
		check("time together counts", pair.ridden > 0 and pair.ridden >= pair.trip * 0.9, `{pair.ridden} of {pair.trip}`)
		local rep = Progression.streetRep(partner)
		local hostPaid, partnerPaid = handOver(contract, true)
		check("the host is paid in full, and a little more", hostPaid == contract.payout + Partners.hostBonus(contract.payout), `{hostPaid} for {contract.payout}`)
		check("the partner gets their cut on top", partnerPaid == Partners.pay(contract.payout, contract.kind, "kingpin"), partnerPaid)
		check("and some Street Rep", Progression.streetRep(partner) - rep == Partners.streetRep(contract.kind, contract.tier, "kingpin"), Progression.streetRep(partner) - rep)
		check("still together after it", Partner.debugPair(host) == pair and pair.jobs == 1)

		-- not along for the ride
		contract = start()
		check("the next job needs no new invite", Partner.debugPair(host) == pair)
		Jobs.debugLoad(host)
		teleport(partner, points[contract.pickupName] + Vector3.new(400, 0, 0))
		task.wait(3.5)
		hostPaid, partnerPaid = handOver(contract, true)
		check("turning up at the end isn't enough", partnerPaid == 0 and lastPaid().fields[1] == "ride", `{partnerPaid} {lastPaid().fields[1]}`)
		check("and the host gets nothing extra", hostPaid == contract.payout, `{hostPaid} for {contract.payout}`)
		contract = start()
		Jobs.debugLoad(host)
		task.wait(2.5)
		hostPaid, partnerPaid = handOver(contract, false)
		check("nor is missing the handover", partnerPaid == 0 and lastPaid().fields[1] == "away", `{partnerPaid} {lastPaid().fields[1]}`)
		contract = start()
		Partner.debugPaid(partner, CFG.MaxPerHour)
		Jobs.debugLoad(host)
		task.wait(2.5)
		hostPaid, partnerPaid = handOver(contract, true)
		check("and there's a limit an hour", partnerPaid == 0 and lastPaid().fields[1] == "limit", `{partnerPaid} {lastPaid().fields[1]}`)

		-- paid upfront: the host has theirs already, the partner is paid at the end
		contract = start("upfront")
		Jobs.debugLoad(host)
		task.wait(2.5)
		hostPaid, partnerPaid = handOver(contract, true)
		check("an upfront job pays the partner at the end", partnerPaid == Partners.pay(contract.payout, contract.kind, "kingpin", CFG.TeamStep), `{partnerPaid} for {contract.payout}`)
		check("and the host their bonus", hostPaid == Partners.hostBonus(contract.payout, CFG.TeamStep), hostPaid)

		-- when it goes wrong
		contract = start()
		Jobs.debugLoad(host)
		local before, repBefore = dirty(partner), table.clone(Data.get(partner).reputation)
		Jobs.debugFail(host)
		local same = true
		for id, value in repBefore do
			same = same and Data.get(partner).reputation[id] == value
		end
		check("a failed job costs the partner nothing", dirty(partner) == before and same and next(Data.get(partner).debts) == nil)
		check("and they stay together", Partner.debugPair(partner) == pair)

		-- splitting up
		contract = start()
		Jobs.debugLoad(host)
		check("a partner can leave", Partner.leave(partner) and Partner.debugPair(host) == nil and Partner.debugPair(partner) == nil)
		check("the host carries on", Jobs.isOnJob(host) and host:GetAttribute("HasCargo") == true and host:GetAttribute("Partner") == nil)
		check("and they can team up again at once", Partner.invite(host, partner.UserId) and Partner.answer(partner, true) and Partner.leave(partner))
		hostPaid, partnerPaid = handOver(contract, true)
		check("for the usual pay", hostPaid == contract.payout and partnerPaid == 0, `{hostPaid} and {partnerPaid} for {contract.payout}`)
		contract = start()
		Jobs.debugLoad(host)
		-- the phone's Cancel, on either side of it
		check("a partner's Cancel takes them off the job", Partner.invite(host, partner.UserId) and Partner.answer(partner, true) and (Jobs.debugCancel(partner)) and Partner.debugPair(partner) == nil)
		check("and the host carries on with it", Jobs.isOnJob(host) and partner:GetAttribute("Partner") == nil)
		check("with nothing left to cancel for them", not (Jobs.debugCancel(partner)))
		check("the host can end it too", Partner.invite(host, partner.UserId) and Partner.answer(partner, true) and Partner.leave(host) and Partner.debugPair(partner) == nil)
		contract = start()
		Partner.invite(host, partner.UserId)
		Partner.answer(partner, true)
		Jobs.debugFail(host)
		check("between jobs, taking your own ends it", Jobs.debugAccept(partner) and Partner.debugPair(host) == nil and Jobs.isOnJob(partner))
		contract = start()
		Partner.debugReset()
		Jobs.debugFail(partner)
		local along = Partner.invite(host, partner.UserId) and Partner.answer(partner, true)
		check("the host's Cancel drops it with someone along", along and (Jobs.debugCancel(host)) and not Jobs.isOnJob(host) and Partner.hostOf(partner) == host)
		check("and they're free to go", (Jobs.debugCancel(partner)) and Partner.hostOf(partner) == nil)
		Jobs.debugAccept(partner)
		contract = start()
		ok, err = Partner.invite(host, partner.UserId)
		check("someone on a job can't be asked", not ok and string.find(err, "busy") ~= nil, err)
		Jobs.debugFail(partner)

		-- getting in the car
		both(points[contract.pickupName])
		local car = services.VehicleService.debugGive(host, "Sedan", besideHost())
		task.wait(0.5)
		local remote = ReplicatedStorage.Remotes.PartnerUpdate
		check("the client is told through a remote", remote:IsA("RemoteEvent"))
		local ride = car.PassengerSeat:FindFirstChild("RidePrompt") :: ProximityPrompt
		check("riding along isn't offered with nobody at the wheel", ride ~= nil and not ride.Enabled)
		car:FindFirstChild("DriverSeat"):Sit(host.Character:FindFirstChildOfClass("Humanoid"))
		check("once someone is, it is", waitFor(3, function()
			return ride.Enabled
		end))
		car:FindFirstChild("PassengerSeat"):Sit(partner.Character:FindFirstChildOfClass("Humanoid"))
		check("two fit in the car", waitFor(3, function()
			return car.DriverSeat.Occupant ~= nil and car.PassengerSeat.Occupant ~= nil
		end))
		check("and with the seat taken it isn't", waitFor(2, function()
			return not ride.Enabled
		end))
		check("someone getting in is asked about", waitFor(3, function()
			return Partner.debugAskedAbout(host, partner)
		end))
		check("and can be asked from the seat", Partner.invite(host, partner.UserId) and Partner.answer(partner, true))

		-- shooting from the seat
		local Combat, Retaliation, Surprise = services.CombatService, services.RetaliationService, services.SurpriseService
		local seat = car.PassengerSeat
		partner.Character:FindFirstChildOfClass("Humanoid"):EquipTool(partner.Backpack:FindFirstChild("Pistol"))
		host.Character:FindFirstChildOfClass("Humanoid"):EquipTool(host.Backpack:FindFirstChild("Pistol"))
		task.wait(0.4)
		local function ammo(player)
			local tool = player.Character:FindFirstChild("Pistol")
			return tool and tool:GetAttribute("Ammo")
		end
		local function shoot(player, target)
			local had = ammo(player)
			task.wait(0.35)
			local from = SeatShooting.origin(seat, car)
			Combat.debugFire(player, target or from + Vector3.new(0, 60, 0), from)
			return had and ammo(player) == had - 1
		end
		Heat.clear(host)
		Heat.clear(partner)
		check("a partner can shoot from the seat", shoot(partner), ammo(partner))
		check("the driver can't", not shoot(host))
		check("the heat is both of theirs", Heat.getHeat(partner) > 0 and math.abs(Heat.getHeat(host) - Heat.getHeat(partner)) < 1, `{Heat.getHeat(host)} and {Heat.getHeat(partner)}`)
		task.wait(0.35)
		local had = ammo(partner)
		for _, bad in { "x", 0 / 0, Vector3.new(0 / 0, 0, 0), Vector3.new(math.huge, 0, 0) } do
			Combat.debugFire(partner, Vector3.new(0, 50, 0), bad)
			task.wait(0.3)
		end
		Combat.debugFire(partner, Vector3.new(0, 50, 0))
		check("not without saying from where", ammo(partner) >= had - 2, `{ammo(partner)} of {had}`)
		local health = host.Character:FindFirstChildOfClass("Humanoid").Health
		task.wait(0.35)
		Combat.debugFire(partner, host.Character:GetPivot().Position, SeatShooting.origin(seat, car))
		check("it can't hit the driver", host.Character:FindFirstChildOfClass("Humanoid").Health == health)

		-- rivals
		check("surprises come more often with a partner", Surprise.debugChance(host) == CFG.SurpriseChance and Surprise.debugChance(partner) == Config.Runs.Surprises.Chance)
		Jobs.debugLoad(host)
		Heat.clear(host)
		Heat.clear(partner)
		local sent = false
		waitFor(20, function()
			sent = sent or Surprise.debugStart(host, "chase")
			return sent
		end)
		check("a rival comes for the two of them", sent)
		local rival = Retaliation.debugSquad(host)
		if rival then
			-- (out in front, held still)
			local root = rival.PrimaryPart
			for _, offset in { CFrame.new(0, 2, -30), CFrame.new(0, 2, 30), CFrame.new(30, 2, 0), CFrame.new(-30, 2, 0) } do
				-- (with nothing in the way of a shot)
				local from, at = SeatShooting.origin(seat, car), (car:GetPivot() * offset).Position
				local params = RaycastParams.new()
				params.FilterDescendantsInstances = { workspace.Vehicles, host.Character, partner.Character }
				if workspace:Raycast(from, at - from, params) then
					continue
				end
				root.Anchored = true
				rival:PivotTo(car:GetPivot() * offset)
				if waitFor(1.5, function()
					return host:GetAttribute("HuntedBy") ~= nil
				end) then
					break
				end
			end
			check("in sight", host:GetAttribute("HuntedBy") ~= nil)
			local shots = 0
			local stopped = false
			while shots < 40 and not stopped do
				car.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
				if partner:GetAttribute("Reloading") ~= true then
					-- (a patrol passing by would make the shots cost more: that's not what this is about)
					Heat.clear(host)
					Heat.clear(partner)
					shoot(partner, root.Position)
					shots += 1
				else
					task.wait(0.2)
				end
				stopped = Retaliation.debugSquad(host) == nil
			end
			local last = Analytics.debugRecent("Surprise")
			check("the partner can shoot their car out", stopped and last[#last].fields[2] == "disabled", `{shots} shots, {last[#last] and last[#last].fields[2]}`)
			check("it takes more hits than alone", shots >= CFG.RivalHealth, shots)
		end

		-- a wire from one to the other
		local Bank, Economy = services.BankService, services.EconomyService
		Bank.debugReset(host)
		Economy.grant(host, "clean", 3000, "debug")
		local sent, got = Economy.balance(host, "clean"), Economy.balance(partner, "clean")
		check("a wire goes through", Bank.wire(host, partner.UserId, 1200))
		check("out of one bank and into the other", Economy.balance(host, "clean") == sent - 1200 and Economy.balance(partner, "clean") == got + 1200)
		check("not another straight away", not (Bank.wire(host, partner.UserId, 1200)))
		Bank.debugReset(partner)
		Economy.take(partner, "clean", 1e12, "debug")
		Economy.grant(partner, "clean", 500, "debug")
		check("nor more than you have", select(2, Bank.wire(partner, host.UserId, 501)) == "You don't have that much in the bank" and Economy.balance(partner, "clean") == 500)
		check("all of it is fine", Bank.wire(partner, host.UserId, 500) and Economy.balance(partner, "clean") == 0 and Economy.balance(host, "clean") == sent - 700)
		Bank.debugReset(partner)
		partner:SetAttribute("Jailed", true)
		check("and not from a cell", select(2, Bank.wire(partner, host.UserId, 100)) == "Not from a jail cell")
		partner:SetAttribute("Jailed", nil)

		-- the daily caps: by rank, and lower for receiving
		local Progress = services.ProgressionService
		local hostData, partnerData = services.PlayerDataService.get(host), services.PlayerDataService.get(partner)
		local ranks = { { host, hostData.streetRep, hostData.rank }, { partner, partnerData.streetRep, partnerData.rank } }
		local function wire(from, to, amount)
			Bank.debugReset(from)
			return Bank.wire(from, to.UserId, amount)
		end
		Economy.grant(host, "clean", 100_000, "debug")
		Progress.setRank(host, "runner")
		Progress.setRank(partner, "courier")
		hostData.wires.day, partnerData.wires.day = 0, 0
		check("a new day starts the caps over", Bank.view(host).wires.sendLeft == 15000 and Bank.view(partner).wires.receiveLeft == 2500)
		local before = Economy.balance(host, "clean")
		check("no more than they can receive", select(2, wire(host, partner, 2501)) == "They can only get $2,500 more today", select(2, wire(host, partner, 2501)))
		check("up to it is fine", wire(host, partner, 2000) and wire(host, partner, 500))
		check("then they're full", select(2, wire(host, partner, 100)) == "They've hit today's receiving cap")
		check("only what went through is counted", Bank.view(host).wires.sendLeft == 12500 and Economy.balance(host, "clean") == before - 2500)
		check("receiving doesn't use up sending", Bank.view(partner).wires.sendLeft == 5000)
		Progress.setRank(partner, "kingpin")
		check("a promotion raises it the same day", Bank.view(partner).wires.receiveLeft == 122_500)
		check("no more than you can send", select(2, wire(host, partner, 12_501)) == "You can only send $12,500 more today")
		check("up to that is fine too", wire(host, partner, 12_500))
		check("then you're done for the day", select(2, wire(host, partner, 100)) == "You've hit today's sending cap")
		Progress.setRank(host, "courier")
		check("a demotion doesn't leave less than nothing", Bank.view(host).wires.sendLeft == 0)
		Bank.debugAdvance(24 * 60 * 60)
		check("tomorrow it starts over", Bank.view(host).wires.sendLeft == 5000 and wire(host, partner, 100))
		Bank.debugAdvance(-24 * 60 * 60)
		for _, r in ranks do
			Progress.debugSet(r[1], r[2], r[3])
		end
		check("a player who isn't the owner has no admin", services.AdminService.view(partner) == nil and not (services.AdminService.act(partner, "money", partner.UserId, 100, "clean")))

		-- the police, after both at once
		Heat.raiseTo(host, Config.Heat.WantedThreshold + 5)
		Heat.raiseTo(partner, Config.Heat.WantedThreshold + 5)
		task.wait(2.5)
		local chasing = 0
		for _, vehicle in workspace.Vehicles:GetChildren() do
			chasing += if vehicle:GetAttribute("Siren") == true then 1 else 0
		end
		check("one chase between them, not two", chasing > 0 and chasing <= Config.Police.PursuersPerPlayer, chasing)
		Heat.clear(host)
		Heat.clear(partner)

		Partner.leave(host)
		check("no shooting once they've split up", not shoot(partner))
		check("and no sharing", (function()
			Heat.clear(host)
			Heat.clear(partner)
			partner.Character:FindFirstChildOfClass("Humanoid").Sit = false
			task.wait(0.5)
			shoot(partner)
			return Heat.getHeat(partner) > 0 and Heat.getHeat(host) == 0
		end)(), `{Heat.getHeat(host)} and {Heat.getHeat(partner)}`)
		for _, player in { host, partner } do
			player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		end
		Jobs.debugFail(host)

		-- standing in for the host
		local Police, Evidence, Vehicles = services.PoliceService, services.EvidenceService, services.VehicleService
		local function talk(contract)
			teleport(partner, points[contract.pickupName] + Vector3.new(3, 0, 0))
			task.wait(0.3)
			Handoff.debugTalk(partner)
			return Handoff.debugSessionOpen(partner)
		end
		local function together()
			Heat.clear(host)
			Heat.clear(partner)
			local contract = start()
			if not Partner.debugPair(host) then
				-- (side by side: the car they were just in may have left them a way apart)
				teleport(partner, host.Character:GetPivot().Position + Vector3.new(4, 0, 0))
				task.wait(0.3)
				local asked, err = Partner.invite(host, partner.UserId)
				check("paired again", asked and Partner.answer(partner, true), err)
			end
			return contract
		end
		Jobs.debugPauseImpostors(true)
		contract = together()
		teleport(host, points[contract.pickupName] + Vector3.new(CFG.NearDistance + 60, 0, 0))
		check("the contact won't deal with a partner on their own", not talk(contract))
		teleport(host, points[contract.pickupName] + Vector3.new(25, 0, 0))
		check("but will with the host close by", talk(contract))
		check("without the host saying a word", not Handoff.debugSessionOpen(host))
		local _, options, correct = Handoff.debugPending(host)
		local reply = Handoff.debugAnswer(partner, correct % #options + 1)
		check("a wrong answer is still wrong", reply and not reply.ok)
		task.wait(Config.Jobs.Contact.AnswerCooldown + 0.1)
		reply = Handoff.debugAnswer(partner, correct)
		check("the right one loads the cargo", reply and reply.ok and host:GetAttribute("HasCargo") == true, reply and reply.line)
		check("and it's the host's", partner:GetAttribute("HasCargo") ~= true and Jobs.isOnJob(host) and not Jobs.isOnJob(partner))
		task.wait(2.5)
		-- (side by side: some dropoffs are on a narrow pier)
		teleport(partner, points[contract.dropoffName])
		teleport(host, points[contract.dropoffName] + Vector3.new(6, 0, 0))
		task.wait(0.3)
		local why = `{(host.Character:GetPivot().Position - partner.Character:GetPivot().Position).Magnitude} apart, {(partner.Character:GetPivot().Position - points[contract.dropoffName]).Magnitude} from {contract.dropoffName}`
		Jobs.debugTalkTo(partner, false)
		reply = Jobs.debugHandoverAction(partner, "ask")
		check("a partner can ask for the word", reply and reply.kind == "word", `{reply and reply.kind}: {why}`)
		local standing = table.clone(Data.get(host).reputation)
		for _ = 1, 6 do
			Jobs.debugHandoverAction(partner, "refuse")
			Jobs.debugTalkTo(partner, false)
		end
		local lost = (standing[contract.syndicateId] or 0) - (Data.get(host).reputation[contract.syndicateId] or 0)
		check("turning a real collector away only counts once against the host", lost <= -Config.CodeWords.RefuseRealRep + 0.01, lost)
		local mine, theirs = dirty(host), dirty(partner)
		local result = Jobs.debugHandOver(partner, 1)
		check("they can't keep any of it back", result and result.kept == 0)
		waitFor(3, function()
			return dirty(host) ~= mine
		end)
		task.wait(0.3)
		check("the host is paid for it", dirty(host) - mine == contract.payout + Partners.hostBonus(contract.payout), `{dirty(host) - mine} for {contract.payout}`)
		check("and so is the partner", dirty(partner) - theirs == Partners.pay(contract.payout, contract.kind, "kingpin"), dirty(partner) - theirs)
		check("the next one's worth more", host:GetAttribute("TeamShare") == CFG.TeamStep and partner:GetAttribute("TeamShare") == CFG.TeamStep)

		-- the host's arrested: the partner finishes it
		local function inCar(contract)
			both(points[contract.pickupName])
			local car = Vehicles.debugGive(host, "Sedan", besideHost())
			task.wait(0.5)
			Jobs.debugLoad(host)
			waitFor(6, function()
				return host:GetAttribute("CargoInBoot") == true
			end)
			car.DriverSeat:Sit(host.Character:FindFirstChildOfClass("Humanoid"))
			car.PassengerSeat:Sit(partner.Character:FindFirstChildOfClass("Humanoid"))
			waitFor(3, function()
				return car.DriverSeat.Occupant ~= nil and car.PassengerSeat.Occupant ~= nil
			end)
			task.wait(2.2)
			return car
		end
		local function state()
			local seat = host.Character:FindFirstChildOfClass("Humanoid").SeatPart
			local p = host.Character:GetPivot().Position
			return `{contract.kind} from {contract.pickupName}, job {Jobs.isOnJob(host)} cargo {host:GetAttribute("HasCargo")} apart {(p - partner.Character:GetPivot().Position).Magnitude} seat {seat} at {p} jailed {partner:GetAttribute("Jailed")} pair {Partner.debugPair(host) ~= nil} health {host.Character:FindFirstChildOfClass("Humanoid").Health} {partner.Character:FindFirstChildOfClass("Humanoid").Health}`
		end
		local function arrest(player)
			Evidence.debugClear(player)
			Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
			Police.bust(player)
		end
		contract = together()
		car = inCar(contract)
		standing = table.clone(Data.get(host).reputation)
		Heat.raiseTo(partner, Config.Heat.WantedThreshold + 5)
		local before = state()
		arrest(host)
		check("an arrested host's job goes to the partner", Jobs.isOnJob(partner) and not Jobs.isOnJob(host) and Jobs.finishingFor(partner) == host, before)
		check("with the cargo", partner:GetAttribute("HasCargo") == true and partner:GetAttribute("CargoInBoot") == true and host:GetAttribute("HasCargo") ~= true)
		check("and a moment's peace", not Heat.isWanted(partner) and Jobs.getCargoRisk(partner) == 0)
		local left = (partner:GetAttribute("FinishBy") or 0) - workspace:GetServerTimeNow()
		check("and a short time to do it", left > CFG.Finish.Min - 5 and left <= CFG.Finish.Max, left)
		check("it costs the host nothing yet", Data.get(host).reputation[contract.syndicateId] == standing[contract.syndicateId])
		check("the partner takes the wheel", car.Parent ~= nil and waitFor(6, function()
			return Vehicles.getDriver(car) == partner
		end))
		ok, err = Jobs.debugAccept(host)
		check("the host can't start another meanwhile", not ok and string.find(err, "finishing") ~= nil, err)
		task.wait(1.5)
		partner.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		mine, theirs = dirty(host), dirty(partner)
		local atWheel = `job {Jobs.isOnJob(partner)}, cargo {partner:GetAttribute("HasCargo")}, wanted {Heat.isWanted(partner)}, {state()}`
		teleport(partner, points[contract.dropoffName])
		task.wait(0.4)
		local atDoor = `job {Jobs.isOnJob(partner)}, cargo {partner:GetAttribute("HasCargo")}, wanted {Heat.isWanted(partner)}, {(partner.Character:GetPivot().Position - points[contract.dropoffName]).Magnitude} from {contract.dropoffName}, {state()}`
		local handed = Jobs.debugHandOver(partner, 1)
		waitFor(3, function()
			return dirty(host) ~= mine
		end)
		task.wait(0.3)
		check("delivering it pays the host", dirty(host) - mine >= contract.payout, `{dirty(host) - mine} for {contract.payout}, handed {handed ~= nil} {handed and handed.sting} {handed and handed.impostor}; before: {atWheel}; there: {atDoor}`)
		check("and the partner", dirty(partner) - theirs == Partners.pay(contract.payout, contract.kind, "kingpin", CFG.TeamStep), dirty(partner) - theirs)
		check("then it's over", not Jobs.isOnJob(partner) and partner:GetAttribute("FinishBy") == nil and partner:GetAttribute("HasCargo") ~= true)
		check("and the car's impounded after all", waitFor(16, function()
			return car.Parent == nil
		end))

		-- and when they don't make it
		contract = together()
		car = inCar(contract)
		standing = table.clone(Data.get(host).reputation)
		local partnerStanding = table.clone(Data.get(partner).reputation)
		before = state()
		arrest(host)
		check("again", Jobs.finishingFor(partner) == host, before)
		arrest(partner)
		check("both arrested: the job's lost", not Jobs.isOnJob(partner) and not Jobs.isOnJob(host))
		check("it counts against the host, as it would have", (Data.get(host).reputation[contract.syndicateId] or 0) < (standing[contract.syndicateId] or 0))
		check("and not the partner", Data.get(partner).reputation[contract.syndicateId] == partnerStanding[contract.syndicateId])
		check("the good run's over", host:GetAttribute("TeamShare") == nil)
		task.wait(5.5)
		contract = together()
		car = inCar(contract)
		before = state()
		arrest(host)
		check("splitting up gives the job up too", Jobs.finishingFor(partner) == host and Partner.leave(partner) and not Jobs.isOnJob(partner), before)

		-- the partner's arrested: the host finishes it
		task.wait(5.5)
		contract = together()
		car = inCar(contract)
		before = state()
		local ride = Partner.debugPair(host) and `ridden {Partner.debugPair(host).ridden} of {Partner.debugPair(host).trip}`
		arrest(partner)
		local pairNow = Partner.debugPair(host)
		check("with the partner arrested it's still the host's job", Jobs.isOnJob(host) and pairNow ~= nil and pairNow.finishBy ~= nil and host:GetAttribute("FinishBy") ~= nil, `{before} {ride}`)
		task.wait(3)
		host.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.3)
		hostPaid, partnerPaid = handOver(contract, false)
		check("delivered in time, the partner still gets their cut", partnerPaid == Partners.pay(contract.payout, contract.kind, "kingpin"), `{partnerPaid} {lastPaid().fields[1]}`)
		check("and the host theirs", hostPaid == contract.payout + Partners.hostBonus(contract.payout), hostPaid)
		check("and the clock's gone", host:GetAttribute("FinishBy") == nil)
		contract = together()
		car = inCar(contract)
		arrest(partner)
		pairNow = Partner.debugPair(host)
		pairNow.finishBy = workspace:GetServerTimeNow() - 1
		task.wait(2)
		host.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		hostPaid, partnerPaid = handOver(contract, false)
		check("too late, they don't", partnerPaid == 0 and hostPaid == contract.payout, `{partnerPaid} and {hostPaid} for {contract.payout}`)
		Partner.leave(host)
		Jobs.debugPauseImpostors(false)
	end

	-- Three players: a host and two riding along (ExecuteMultiplayerTestAsync(3, "crew")).
	local function crewTests(services, host, a, b)
		local Jobs, Partner, Economy, Heat = services.JobService, services.PartnerService, services.EconomyService, services.HeatService
		local points = {}
		for _, tag in { Config.Tags.Pickup, Config.Tags.Dropoff } do
			for _, part in CollectionService:GetTagged(tag) do
				points[part.Name] = part.Position
			end
		end
		local everyone = { host, a, b }
		local retries = {}
		for _, player in everyone do
			services.GuideService.skip(player)
			services.ProgressionService.debugSet(player, 900, "kingpin")
			table.clear(services.PlayerDataService.get(player).debts)
			Jobs.debugFail(player)
			Heat.clear(player)
		end
		Partner.leave(host)
		Partner.debugReset()
		-- (with three clients on one computer, a late one can pull its character back after a
		-- teleport: make sure they're all there before going on)
		local function all(position)
			for _ = 1, 5 do
				for i, player in everyone do
					teleport(player, position + Vector3.new(6 * (i - 1), 0, 0))
				end
				task.wait(0.3)
				local there = true
				for i, player in everyone do
					local at = player.Character and player.Character:GetPivot().Position
					local off = if at then (at - position - Vector3.new(6 * (i - 1), 0, 0)).Magnitude else math.huge
					if off > 12 then
						there = false
						table.insert(retries, `{player.Name} {math.round(off)}`)
					end
				end
				if there then
					return
				end
			end
		end
		local function take(kindId)
			Jobs.debugFail(host)
			local contract = Jobs.debugBoardKind(kindId)
			local ok, err = Jobs.debugAccept(host, contract and contract.id)
			check(`the host takes a {kindId} job`, ok, err)
			Jobs.debugSetTrait(host, nil)
			Jobs.debugSetScam(host, false)
			all(points[contract.pickupName])
			return contract
		end
		local function dirty(player)
			return Economy.balance(player, "dirty")
		end
		-- somewhere solid by the host for the van: a pickup can be at the water's edge, and cargo in a
		-- van that goes under is gone
		local function besideHost()
			local at = host.Character:GetPivot().Position
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { host.Character, a.Character, b.Character }
			for turn = 0, 330, 30 do
				local spot = CFrame.new(at) * CFrame.Angles(0, math.rad(turn), 0) * CFrame.new(0, 0, 18)
				local solid = true
				for _, corner in { Vector3.zero, Vector3.new(5, 0, 9), Vector3.new(-5, 0, 9), Vector3.new(5, 0, -9), Vector3.new(-5, 0, -9) } do
					local hit = workspace:Raycast(spot * corner + Vector3.new(0, 12, 0), Vector3.new(0, -30, 0), params)
					solid = solid and hit ~= nil and hit.Material ~= Enum.Material.Water and math.abs(hit.Position.Y - (at.Y - 3)) < 2
				end
				if solid then
					return spot * CFrame.new(0, 4, 0)
				end
			end
			return CFrame.new(at) * CFrame.new(0, 4, 18)
		end
		local function handOverAt(position, who)
			for _ = 1, 4 do
				if Jobs.debugHandOver(who or host, 999) then
					return true
				end
				table.insert(retries, `handover {math.round((host.Character:GetPivot().Position - position).Magnitude)}`)
				all(position)
			end
			return false
		end

		-- a car job: room for one
		take("car")
		check("one comes along", Partner.invite(host, a.UserId) and Partner.answer(a, true))
		local ok, err = Partner.invite(host, b.UserId)
		check("a car has no room for another", not ok and string.find(err or "", "only room for one") ~= nil, err)
		Partner.leave(host)

		-- a van job: room for three
		local contract = take("van")
		ok, err = Partner.invite(host, a.UserId)
		check("the first says yes", ok and Partner.answer(a, true), err)
		ok, err = Partner.invite(a, b.UserId)
		check("only the host brings people", not ok and string.find(err or "", "someone else's") ~= nil, err)
		ok, err = Partner.invite(host, b.UserId)
		check("then the second's asked", ok and Partner.debugInvite(b) ~= nil, err)
		check("and says yes", Partner.answer(b, true))
		local crew = Partner.debugCrew(host)
		check("that's a crew of three", crew ~= nil and #crew.members == 2 and Partner.debugCrew(a) == crew and Partner.debugCrew(b) == crew)
		check("the host's name is on both", a:GetAttribute("PartnerId") == host.UserId and b:GetAttribute("PartnerId") == host.UserId and b:GetAttribute("Partner") == host.DisplayName)
		check("and both their names on the host", host:GetAttribute("CrewSize") == 2 and string.find(host:GetAttribute("Partner") or "", a.DisplayName, 1, true) ~= nil and string.find(host:GetAttribute("Partner") or "", b.DisplayName, 1, true) ~= nil, host:GetAttribute("Partner"))
		check("none of them can take a job meanwhile", not Jobs.debugAccept(b))

		-- four in the van
		local car = services.VehicleService.debugGive(host, "Van", besideHost())
		task.wait(0.5)
		local rear = {}
		for _, seat in car:GetChildren() do
			if seat.Name == "RearSeat" then
				table.insert(rear, seat)
			end
		end
		check("a van has two seats in the back", #rear == 2, #rear)
		car.DriverSeat:Sit(host.Character:FindFirstChildOfClass("Humanoid"))
		car.PassengerSeat:Sit(a.Character:FindFirstChildOfClass("Humanoid"))
		if rear[1] then
			rear[1]:Sit(b.Character:FindFirstChildOfClass("Humanoid"))
		end
		check("they all fit", waitFor(3, function()
			return car.DriverSeat.Occupant ~= nil and car.PassengerSeat.Occupant ~= nil and rear[1] ~= nil and rear[1].Occupant ~= nil
		end))
		check("the back seat can shoot too", SeatShooting.seatOf(b) == rear[1])
		check("all of them count as along", #Partner.crewAlong(host, true) == 2)

		-- heat reaches all of them
		for _, player in everyone do
			Heat.clear(player)
		end
		b.Character:FindFirstChildOfClass("Humanoid"):EquipTool(b.Backpack:FindFirstChild("Pistol"))
		task.wait(0.6)
		services.CombatService.debugFire(b, rear[1].Position + Vector3.new(0, 60, 0), SeatShooting.origin(rear[1], car))
		check("one shot heats all three", Heat.getHeat(b) > 0 and Heat.getHeat(host) > 0 and Heat.getHeat(a) > 0, `{Heat.getHeat(host)} {Heat.getHeat(a)} {Heat.getHeat(b)}`)
		for _, player in everyone do
			Heat.clear(player)
			player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		end
		task.wait(0.4)

		-- paid (counting from before the pickup: some jobs pay up front, and some in goods)
		local had = { dirty(host), dirty(a), dirty(b) }
		local refused = Jobs.debugRefusal(host)
		Jobs.debugLoad(host)
		check("the cargo's aboard", host:GetAttribute("HasCargo") == true, refused)
		crew.trip = 100
		for _, member in crew.members do
			member.ridden = 100
		end
		all(points[contract.dropoffName])
		local handed = handOverAt(points[contract.dropoffName])
		check("the collector takes it", handed)
		waitFor(3, function()
			return dirty(host) ~= had[1]
		end)
		task.wait(0.3)
		-- (the board doesn't always say what a job pays: worked out from the riders' cut)
		local cut, hostGot = dirty(a) - had[2], dirty(host) - had[1]
		local jobPay = cut / (CFG.PayShare * Partners.crewScale(2))
		check("each rider gets the crew's cut", cut > 0 and dirty(b) - had[3] == cut, `{cut} {dirty(b) - had[3]}`)
		check("and the host a bigger bonus", math.abs(hostGot - jobPay * ((if contract.terms == "items" then 0 else 1) + CFG.HostBonus + CFG.HostExtra)) <= 20, `{hostGot} for about {jobPay}, {contract.terms}`)
		check("still together after", Partner.debugCrew(b) == crew and crew.jobs == 1)

		-- a heist, split evenly (HeistService)
		local Heist, DOCKS = services.HeistService, Config.Heist.Docks
		Jobs.debugFail(host)
		for _, player in everyone do
			Heat.clear(player)
		end
		check("a rider isn't called", Heist.debugCall(a) ~= nil)
		local why = Heist.debugCall(host, "Docks")
		check("the crew's host is called", why == nil and Heist.debugCalled(host), why)
		check("and they're in", Heist.answer(host, true) and Heist.debugActive() ~= nil and Heist.debugActive().crewSize == 3)
		local heist = Heist.debugActive()
		if heist then
			check("everyone has something to do", host:GetAttribute("HeistRole") == "driver" and a:GetAttribute("HeistRole") == "muscle" and b:GetAttribute("HeistRole") == "lookout")
			check("they can swap", Heist.plan(b, "role", "muscle") and b:GetAttribute("HeistRole") == "muscle" and a:GetAttribute("HeistRole") == "lookout")
			check("one can be the talker", Heist.plan(b, "role", "talker") and b:GetAttribute("HeistRole") == "talker")
			check("the rest is the host's to plan", select(2, Heist.plan(a, "route", "back")) == "That's up to the driver" and not Heist.plan(host, "vehicle", "car"))
			Heist.debugScout()
			heist.cover, heist.distractUntil = "distract", os.clock() + 60
			local van = services.VehicleService.debugGive(host, "Van", CFrame.new(DOCKS.Goods + Vector3.new(-22, 4, -24)) * CFrame.Angles(0, math.rad(90), 0))
			task.wait(0.6)
			for _, player in everyone do
				check("each can take a crate", Heist.debugTake(player, true))
				teleport(player, van.CargoCrate.Position - van:GetPivot().LookVector * 7 + Vector3.new(0, 1, 0))
			end
			check("all three go in", waitFor(4, function()
				return heist.loaded == 3
			end), heist.loaded)
			van.DriverSeat:Sit(host.Character:FindFirstChildOfClass("Humanoid"))
			waitFor(2, function()
				return services.VehicleService.getDriver(van) == host
			end)
			van:PivotTo(CFrame.new(DOCKS.Goods + Vector3.new(-120, 4, 160)))
			check("and they're away", waitFor(3, function()
				return heist.stage == "getaway" and Jobs.isOnJob(host)
			end), heist.stage)
			check("the crew's still together", Partner.debugCrew(a) == crew and Partner.debugCrew(b) == crew)
			host.Character:FindFirstChildOfClass("Humanoid").Sit = false
			task.wait(0.4)
			crew.trip = 100
			for _, member in crew.members do
				member.ridden = 100
			end
			for _, player in everyone do
				Heat.clear(player)
			end
			local buyerAt = Jobs.dropoffAt(host)
			all(buyerAt)
			had = { dirty(host), dirty(a), dirty(b) }
			check("the lookout sees the police, the others don't", a:GetAttribute("HeistSight") == true and b:GetAttribute("HeistSight") == nil)
			-- (the talker does it)
			check("the buyer takes it", handOverAt(buyerAt, b))
			waitFor(3, function()
				return dirty(host) ~= had[1]
			end)
			task.wait(0.3)
			-- a crate each, and more for no alarm and the talker
			local HEIST = Config.Heist
			local quiet = HEIST.PayPerCrate * (1 + HEIST.QuietShare)
			local each = math.round(quiet) + math.round(quiet * HEIST.Roles.TalkerShare / 10) * 10
			check("the pay's split evenly", dirty(host) - had[1] == each and dirty(a) - had[2] == each and dirty(b) - had[3] == each, `{dirty(host) - had[1]} {dirty(a) - had[2]} {dirty(b) - had[3]} for {each}`)
			check("and it's over for all of them", waitFor(3, function()
				return Heist.debugActive() == nil
			end) and host:GetAttribute("HeistHot") == nil and a:GetAttribute("HeistHot") == nil and b:GetAttribute("HeistHot") == nil and a:GetAttribute("HeistRole") == nil and a:GetAttribute("HeistSight") == nil)
		end
		Heist.debugEnd()

		-- the airfield, flown out by two of them (as if they were all the crew there is)
		local FIELD = Config.Heist.Airfield
		for _, player in everyone do
			Heat.clear(player)
		end
		why = Heist.debugCall(host, "Airfield")
		check("the airfield's next", why == nil and Heist.answer(host, true) and Heist.debugActive() ~= nil and Heist.debugActive().where == "Airfield", why)
		heist = Heist.debugActive()
		if heist then
			check("a crew of three can't fly", select(2, Heist.plan(host, "vehicle", "plane")) == "You won't all fit in a plane")
			heist.crewSize = 2
			all(FIELD.Goods + Vector3.new(0, 3, 56))
			Heist.debugScout()
			check("two can", Heist.plan(host, "vehicle", "plane") and heist.loaner ~= nil)
			local plane = heist.loaner
			heist.cover, heist.distractUntil = "distract", os.clock() + 60
			for _, player in { host, b } do
				check("each brings a crate", Heist.debugTake(player, true))
				teleport(player, plane.CargoCrate.Position + Vector3.new(0, 0, 7))
			end
			check("both go in the plane", waitFor(4, function()
				return heist.loaded == 2
			end), heist.loaded)
			plane.DriverSeat:Sit(host.Character:FindFirstChildOfClass("Humanoid"))
			plane.PassengerSeat:Sit(b.Character:FindFirstChildOfClass("Humanoid"))
			waitFor(3, function()
				return services.VehicleService.getDriver(plane) == host and plane.PassengerSeat.Occupant ~= nil
			end)
			plane:PivotTo(CFrame.new(FIELD.Goods + Vector3.new(230, 80, -80)) * CFrame.Angles(0, math.rad(-90), 0))
			check("and they're in the air", waitFor(3, function()
				return heist.stage == "getaway" and Jobs.isOnJob(host)
			end), heist.stage)
			crew.trip = 100
			for _, member in crew.members do
				member.ridden = 100
			end
			local zone = Jobs.dropoffAt(host)
			had = { dirty(host), dirty(a), dirty(b) }
			check("the drop's on target", Jobs.debugAirDrop(host, zone + Vector3.new(10, 150, 0)) == true)
			waitFor(8, function()
				return dirty(host) ~= had[1]
			end)
			task.wait(0.3)
			local got, theirs = dirty(host) - had[1], dirty(b) - had[3]
			check("the passenger's paid the same as the pilot", got >= math.round(Config.Heist.PayPerCrate * (1 + Config.Heist.QuietShare)) and theirs == got, `{got} {theirs}`)
			check("and it's over", waitFor(3, function()
				return Heist.debugActive() == nil
			end))
			for _, player in everyone do
				player.Character:FindFirstChildOfClass("Humanoid").Sit = false
			end
			task.wait(0.4)
			services.VehicleService.takeBack(plane)
			for _, player in everyone do
				Heat.clear(player)
			end
		end
		Heist.debugEnd()

		-- one leaves, the rest carry on
		take("van")
		check("one can leave", Partner.leave(a) and Partner.debugCrew(a) == nil and Partner.debugCrew(b) == crew)
		check("the names catch up", host:GetAttribute("Partner") == b.DisplayName and host:GetAttribute("CrewSize") == nil and a:GetAttribute("PartnerId") == nil)
		check("and there's room again", Partner.invite(host, a.UserId) and Partner.answer(a, true) and #crew.members == 2)

		-- the host's arrested: the nearest takes over
		services.VehicleService.debugGive(host, "Van", besideHost())
		task.wait(0.5)
		refused = Jobs.debugRefusal(host)
		Jobs.debugLoad(host)
		check("the cargo's aboard for the arrest", host:GetAttribute("HasCargo") == true, `{refused} job {Jobs.isOnJob(host)} at {host.Character:GetPivot().Position}`)
		crew.trip = 30
		for _, member in crew.members do
			member.ridden = 30
		end
		teleport(a, host.Character:GetPivot().Position + Vector3.new(20, 0, 0))
		teleport(b, host.Character:GetPivot().Position + Vector3.new(5, 0, 0))
		task.wait(0.3)
		check("still aboard, and both close by", host:GetAttribute("HasCargo") == true, `{a:DistanceFromCharacter(host.Character:GetPivot().Position)} {b:DistanceFromCharacter(host.Character:GetPivot().Position)} busy {Jobs.isOnJob(a)} {Jobs.isOnJob(b)} jailed {a:GetAttribute("Jailed")} {b:GetAttribute("Jailed")} finishing {crew.finishing}`)
		services.EvidenceService.debugClear(host)
		Heat.raiseTo(host, Config.Heat.WantedThreshold + 5)
		services.PoliceService.bust(host)
		check("the nearest one takes the cargo", waitFor(3, function()
			return Jobs.finishingFor(b) == host
		end) and Jobs.finishingFor(a) ~= host, `{Jobs.finishingFor(b)} {Jobs.finishingFor(a)}`)
		check("and nobody new joins meanwhile", crew.finishing == true)
		Jobs.stopFinishing(b)
		Partner.leave(host)
		for _, player in everyone do
			Jobs.debugFail(player)
			Heat.clear(player)
			if player:GetAttribute("Jailed") then
				services.JailService.release(player, "served")
			end
		end
		check(`everyone where they should be (tried again: {if #retries > 0 then table.concat(retries, ", ") .. " studs off" else "none"})`, true)
		check("the crew's gone at the end", Partner.debugCrew(a) == nil and Partner.debugCrew(b) == nil and host:GetAttribute("Partner") == nil)
	end

	return { partnerRuleTests = partnerRuleTests, soloTests = soloTests, pairTests = pairTests, crewTests = crewTests }
end
