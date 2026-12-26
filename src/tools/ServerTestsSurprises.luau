-- Tests for surprises on the way (Config.Runs.Surprises), apart from the others because Studio caps
-- a script's source at 200,000 characters. ServerTests passes in its helpers and runs what this
-- returns.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Analytics = require(ServerScriptService.Server.Analytics)
local Collectors = require(ServerScriptService.Server.Jobs.Collectors)
local Reputation = require(ServerScriptService.Server.Jobs.Reputation)
local Syndicates = require(ServerScriptService.Server.Jobs.Syndicates)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Runs.Surprises

	local function surpriseTests(services, player)
		local Jobs, Economy, Surprise, Heat = services.JobService, services.EconomyService, services.SurpriseService, services.HeatService
		local Retaliation, Streak = services.RetaliationService, services.StreakService
		local data = services.PlayerDataService.get(player)
		local saved = {
			lieutenant = data.lieutenant,
			reputation = table.clone(data.reputation),
			grudges = data.grudges,
			debts = table.clone(data.debts),
			contractsDone = data.contractsDone,
		}
		data.lieutenant = ""
		data.grudges = {}
		data.contractsDone = math.max(data.contractsDone, CFG.AfterJobs)
		Jobs.debugPauseRuns(false)

		local points = {}
		for _, tag in { Config.Tags.Pickup, Config.Tags.Dropoff } do
			for _, part in CollectionService:GetTagged(tag) do
				points[part.Name] = part.Position
			end
		end
		local function rivalsOf(id)
			return Syndicates.get(id).rivals
		end
		local function last()
			local events = Analytics.debugRecent("Surprise")
			local event = events[#events]
			return if event then `{event.fields[1]} {event.fields[2]}` else "none"
		end

		-- a car job with the cargo loaded, standing at the pickup
		local function start(terms, syndicateId)
			Jobs.debugFail(player)
			Heat.clear(player)
			table.clear(data.debts)
			for id in saved.reputation do
				data.reputation[id] = 20
			end
			local contract = Jobs.debugBoardWithTerms(terms or "disclosed", syndicateId)
			Jobs.debugAccept(player, contract.id)
			Jobs.debugSetTrait(player, nil)
			Jobs.debugSetScam(player, false)
			teleport(player, points[contract.pickupName])
			task.wait(0.2)
			Jobs.debugLoad(player)
			local run = Jobs.debugRun(player)
			if run then
				run.spotted = false
			end
			return (Jobs.debugActive(player)), run
		end
		local function finish(contract)
			teleport(player, points[contract.dropoffName])
			task.wait(0.2)
			local cash = Economy.balance(player, "dirty")
			Jobs.debugDropoff(player)
			return Economy.balance(player, "dirty") - cash
		end

		-- who may get one
		local contract = start()
		check("a car job may get a surprise", Surprise.debugEligible(player, contract))
		data.contractsDone = CFG.AfterJobs - 1
		check("not in a player's first jobs", not Surprise.debugEligible(player, contract))
		data.contractsDone = CFG.AfterJobs
		local other = table.clone(contract)
		other.kind = "boat"
		check("nor off the road", not Surprise.debugEligible(player, other))
		other = table.clone(contract)
		other.starter = true
		check("nor on the guided job", not Surprise.debugEligible(player, other))
		CFG.Enabled = false
		check("nor switched off", not Surprise.debugEligible(player, contract))
		CFG.Enabled = true

		-- when it may come
		Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
		Surprise.debugPlan(player)
		Surprise.debugCheck()
		check("it waits while the police are after you", Surprise.debugPlanned(player))
		Heat.clear(player)
		teleport(player, points[contract.dropoffName] + Vector3.new(30, 0, 0))
		task.wait(0.2)
		Surprise.debugCheck()
		check("and isn't worth it this close to the dropoff", not Surprise.debugPlanned(player))
		local count = #Analytics.debugRecent("Surprise")
		Jobs.debugFail(player)

		-- a changed dropoff
		local run
		contract, run = start()
		local from, target = contract.dropoffName, run.target
		local worth = contract.payout
		check("the dropoff moves", Surprise.debugStart(player, "reroute") and last() == "reroute sent" and #Analytics.debugRecent("Surprise") > count, last())
		contract = Jobs.debugActive(player)
		check("somewhere else there's a road to", contract.dropoffName ~= from and points[contract.dropoffName] ~= nil, contract.dropoffName)
		check("with someone waiting there, and not at the old place", Collectors.modelAt(contract.dropoffName) ~= nil)
		check("the time to beat never gets shorter", run.target >= target, `{target} to {run.target}`)
		local extra = math.round(worth * CFG.ReroutePay / 10) * 10
		local paid = finish(contract)
		check("and it pays extra on top of the bonuses", paid >= worth + extra and paid <= worth + extra + RunRules.bonusesPay(worth, { "fast", "smooth", "unseen" }) + math.round(worth * services.ProgressionService.payBonus(player) / 10) * 10, `{paid} for {worth}`)
		start()
		Jobs.debugForceImpostor(player, nil)
		teleport(player, points[(Jobs.debugActive(player)).dropoffName])
		task.wait(0.2)
		Jobs.debugOpenHandover(player)
		check("too late once you're at the dropoff", not Surprise.debugStart(player, "reroute") and not Surprise.debugStart(player, "offer"))

		-- a buyer's offer
		contract = start("disclosed", "marlow")
		from = contract.dropoffName
		check("a buyer makes an offer", Surprise.debugStart(player, "offer"))
		local offer = Surprise.debugOffer(player)
		check("a rival, for more than the job pays", offer and table.find(rivalsOf("marlow"), offer.buyerId) ~= nil and offer.price > contract.payout, offer and `{offer.price} over {contract.payout}`)
		check("bad answers are refused", not Surprise.answer(player, "yes") and not Surprise.answer(player, nil) and Surprise.debugOffer(player) ~= nil)
		local rep = data.reputation.marlow
		check("saying no costs nothing", Surprise.answer(player, false) == true and data.reputation.marlow == rep and Jobs.debugActive(player) == contract
			and contract.dropoffName == from and last() == "offer declined", last())
		check("and there's nothing left to answer", not Surprise.answer(player, true))

		Surprise.debugStart(player, "offer")
		Surprise.debugOffer(player).expires = os.clock() - 1
		Surprise.debugCheck()
		check("an offer runs out", Surprise.debugOffer(player) == nil and last() == "offer ignored", last())

		Surprise.debugStart(player, "offer")
		offer = Surprise.debugOffer(player)
		Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
		check("no deal with the police on you", not Surprise.answer(player, true) and Surprise.debugOffer(player) ~= nil)
		Heat.clear(player)
		check("selling takes the deal", Surprise.answer(player, true) == true and last() == "offer sold", last())
		contract = Jobs.debugActive(player)
		check("the job is the buyer's now", contract.syndicateId == offer.buyerId and contract.payout == offer.price and contract.dropoffName == offer.place and contract.terms == "disclosed")
		check("the old syndicate takes it badly", data.reputation.marlow - rep == Reputation.lossFor(Syndicates.get("marlow").vengefulness, "betrayed"), data.reputation.marlow - rep)
		local grudge = data.grudges.marlow
		check("and holds it against you", grudge and grudge.score > 0 and grudge.level >= 1, grudge and grudge.score)
		rep = data.reputation[offer.buyerId]
		paid = finish(contract)
		check("the buyer pays what they said", paid >= offer.price, `{paid} for {offer.price}`)
		check("and likes you for it", (data.reputation[offer.buyerId] or 0) > (rep or 0))

		data.grudges = {}
		contract = start("upfront", "marlow")
		worth = contract.payout
		Surprise.debugStart(player, "offer")
		Surprise.answer(player, true)
		check("selling a load paid upfront leaves that owed", data.debts.marlow ~= nil and data.debts.marlow >= worth, data.debts.marlow)
		Jobs.debugFail(player)
		local cost = data.debts.marlow
		check("once", cost == nil or cost <= worth + Config.Retaliation.FineMin, cost)

		data.grudges = {}
		contract = start("disclosed", "marlow")
		data.lieutenant = "marlow"
		check("nobody asks a syndicate's own lieutenant", not Surprise.debugStart(player, "offer"))
		data.lieutenant = ""
		Surprise.debugStart(player, "offer")
		Jobs.debugFail(player)
		check("the offer ends with the job", Surprise.debugOffer(player) == nil)

		-- a rival's car
		contract = start("disclosed", "marlow")
		check("no chase on foot", not Surprise.debugStart(player, "chase"))
		local car = services.VehicleService.debugGive(player, "Sedan", player.Character:GetPivot() * CFrame.new(0, 6, -20))
		local function drive()
			local seat = car:FindFirstChildWhichIsA("VehicleSeat", true)
			if services.VehicleService.getOccupiedCar(player) ~= car then
				seat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
				task.wait(0.5)
			end
		end
		task.wait(0.5)
		drive()
		Jobs.debugSetTrait(player, "fragile")
		check("nor after fragile cargo", not Surprise.debugStart(player, "chase"))
		Jobs.debugSetTrait(player, nil)

		-- (a road near enough may take a moment to be clear; the game tries again too)
		local function sendRival()
			local deadline = os.clock() + 15
			repeat
				if Surprise.debugStart(player, "chase") then
					return true
				end
				task.wait(0.5)
			until os.clock() > deadline
			return false
		end
		check("a rival's car comes for the cargo", sendRival())
		local rival = Retaliation.debugSquad(player)
		check("from a rival syndicate", rival and table.find(rivalsOf("marlow"), rival:GetAttribute("HitSquad")) ~= nil)
		check("unannounced until it's in sight", player:GetAttribute("HuntedBy") == nil)
		check("only one at a time", not Surprise.debugStart(player, "chase"))
		-- (put it right by the player, instead of waiting for it to drive there: on whichever side
		-- has no wall in between)
		local function showUp(model)
			for _, offset in { CFrame.new(0, 4, 40), CFrame.new(0, 4, -40), CFrame.new(25, 4, 0), CFrame.new(-25, 4, 0) } do
				model:PivotTo(player.Character:GetPivot() * offset)
				if waitFor(1, function()
					return player:GetAttribute("HuntedBy") ~= nil
				end) then
					return true
				end
			end
			return false
		end
		check("then you know", showUp(rival))
		check("nobody's grudge is in it", next(data.grudges) == nil)
		for _ = 1, Config.Retaliation.SquadHealth do
			services.CombatService.debugCarHit(rival, player)
		end
		check("shooting out the car ends it", waitFor(2, function()
			return Retaliation.debugSquad(player) == nil and last() == "chase disabled"
		end), last())
		paid = finish(contract)
		extra = math.round(contract.payout * CFG.ChasePay / 10) * 10
		check("and keeping the cargo pays extra", paid >= contract.payout + extra, `{paid} for {contract.payout}`)

		local function chased()
			contract = start("disclosed", "marlow")
			car:PivotTo(player.Character:GetPivot() * CFrame.new(0, 6, -20))
			task.wait(0.3)
			drive()
			return sendRival()
		end
		Streak.debugSet(player, 3, 300)
		check("another one", chased())
		rep = data.reputation.marlow
		Retaliation.debugCatch(player)
		check("being cornered loses the cargo", Jobs.debugActive(player) == nil and last() == "chase caught", last())
		check("the streak with it", data.streak.count == 0 and data.streak.pot == 0)
		check("and some reputation, as much as an arrest", data.reputation.marlow - rep == Reputation.lossFor(Syndicates.get("marlow").vengefulness, "busted"), data.reputation.marlow - rep)

		check("a third", chased())
		Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
		check("the police scare them off", waitFor(2, function()
			return last() == "chase police"
		end), last())
		Heat.clear(player)

		check("a fourth", chased())
		showUp(Retaliation.debugSquad(player))
		player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		teleport(player, points[contract.dropoffName])
		check("the dropoff is safe", waitFor(2, function()
			return last() == "chase safe"
		end), last())
		check("and nobody's after you any more", player:GetAttribute("HuntedBy") == nil)

		check("a fifth", chased())
		Jobs.debugFail(player)
		check("it's called off with the job", waitFor(2, function()
			return last() == "chase gone"
		end), last())

		player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.3)
		car:Destroy()
		Jobs.debugPauseRuns(true)
		Streak.debugSet(player, 0, 0)
		data.lieutenant = saved.lieutenant
		data.grudges = saved.grudges
		data.contractsDone = saved.contractsDone
		table.clear(data.debts)
		for id, amount in saved.debts do
			data.debts[id] = amount
		end
		for id, score in saved.reputation do
			data.reputation[id] = score
		end
	end

	return { surpriseTests = surpriseTests }
end
