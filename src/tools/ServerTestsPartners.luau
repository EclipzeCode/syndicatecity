-- Tests for jobs with a friend (Config.Partners). ServerTests passes in its helpers.
-- partnerRuleTests and soloTests run with the rest. pairTests needs two real players, so it runs on
-- its own in a two-client test, started from a plugin or the command bar's security level:
--   game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "partners")
-- (Main.server sees the argument, runs them and ends the test with the results).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Analytics = require(ServerScriptService.Server.Analytics)
local Partners = require(ServerScriptService.Server.Jobs.Partners)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Partners

	local function partnerRuleTests()
		check("a partner gets 60% of the job", Partners.pay(1000, "car", "kingpin") == 600, Partners.pay(1000, "car", "kingpin"))
		check("and the host 10% on top", Partners.hostBonus(1000) == 100)
		check("a job your rank can take pays in full", Partners.paidAs("car", "runner").Id == "car")
		check("one size above it too", Partners.paidAs("car", "courier").Id == "car" and Partners.paidAs("plane", "captain").Id == "plane")
		check("bigger ones pay like that size", Partners.paidAs("plane", "courier").Id == "car" and Partners.paidAs("boat", "runner").Id == "van")
		check("so a newcomer on a plane job makes less", Partners.pay(4800, "plane", "courier") == 600, Partners.pay(4800, "plane", "courier"))
		check("smaller jobs aren't scaled up", Partners.pay(1000, "backpack", "kingpin") == 600)
		check("half the Street Rep", Partners.streetRep("car", "High-value", "runner") == 4, Partners.streetRep("car", "High-value", "runner"))
		check("never none", Partners.streetRep("backpack", "Routine", "courier") >= 1)
		check("no pay for nothing", Partners.pay(0, "car", "runner") == 0 and Partners.hostBonus(0) == 0)
		check("paid for riding along", Partners.unpaid(true, 60, 100, 0) == nil)
		check("not for part of the way", Partners.unpaid(true, 59, 100, 0) == "ride")
		check("nor from far off", Partners.unpaid(false, 100, 100, 0) == "away")
		check("nor past the hour's limit", Partners.unpaid(true, 100, 100, CFG.MaxPerHour) == "limit")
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
		check("then they're asked", ok and Partner.debugInvite(partner) ~= nil, err)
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
		check("an upfront job pays the partner at the end", partnerPaid == Partners.pay(contract.payout, contract.kind, "kingpin"), `{partnerPaid} for {contract.payout}`)
		check("and the host their bonus", hostPaid == Partners.hostBonus(contract.payout), hostPaid)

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
		check("the host can end it too", Partner.invite(host, partner.UserId) and Partner.answer(partner, true) and Partner.leave(host) and Partner.debugPair(partner) == nil)
		contract = start()
		Partner.invite(host, partner.UserId)
		Partner.answer(partner, true)
		Jobs.debugFail(host)
		check("between jobs, taking your own ends it", Jobs.debugAccept(partner) and Partner.debugPair(host) == nil and Jobs.isOnJob(partner))
		contract = start()
		ok, err = Partner.invite(host, partner.UserId)
		check("someone on a job can't be asked", not ok and string.find(err, "busy") ~= nil, err)
		Jobs.debugFail(partner)

		-- getting in the car
		both(points[contract.pickupName])
		local car = services.VehicleService.debugGive(host, "Sedan", host.Character:GetPivot() * CFrame.new(0, 4, 14))
		task.wait(0.5)
		local remote = ReplicatedStorage.Remotes.PartnerUpdate
		check("the client is told through a remote", remote:IsA("RemoteEvent"))
		car:FindFirstChild("DriverSeat"):Sit(host.Character:FindFirstChildOfClass("Humanoid"))
		car:FindFirstChild("PassengerSeat"):Sit(partner.Character:FindFirstChildOfClass("Humanoid"))
		check("two fit in the car", waitFor(3, function()
			return car.DriverSeat.Occupant ~= nil and car.PassengerSeat.Occupant ~= nil
		end))
		check("someone getting in is asked about", waitFor(3, function()
			return Partner.debugAskedAbout(host, partner)
		end))
		check("and can be asked from the seat", Partner.invite(host, partner.UserId) and Partner.answer(partner, true))
		Partner.leave(host)
		for _, player in { host, partner } do
			player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		end
		Jobs.debugFail(host)
	end

	return { partnerRuleTests = partnerRuleTests, soloTests = soloTests, pairTests = pairTests }
end
