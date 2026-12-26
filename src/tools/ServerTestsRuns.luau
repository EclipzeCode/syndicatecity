-- Tests for what makes each run different (the loop rework), apart from Tools.ServerTests and
-- ServerTestsV04 because Studio caps a script's source at 200,000 characters. ServerTests passes
-- in its helpers and runs what this returns.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)
local Analytics = require(ServerScriptService.Server.Analytics)

return function(helpers)
	local check, teleport = helpers.check, helpers.teleport

	-- What's logged about each run: how it ended, the gap to the next, and the session's total.
	local function runStatsTests(services, player)
		local Jobs, Stats = services.JobService, services.RunStatsService
		local function last(name)
			local events = Analytics.debugRecent(name)
			return events[#events]
		end
		-- (job updates reach the service through task.spawn, which runs at once)
		Jobs.debugFail(player)
		Stats.debugFinish(player)

		local before = last("NextJob")
		check("a job is taken", Jobs.debugAccept(player) == true)
		check("the session's first job has no gap before it", last("NextJob") == before)
		task.wait(1.2)
		Jobs.debugFail(player)
		local run = last("RunEnded")
		check("a failed run is logged", run and run.player == player and run.fields[1] == "failed" and run.fields[2] == "car", run and table.concat(run.fields, ","))
		check("with how long it took", run and run.value >= 1 and run.value <= 3, run and run.value)
		Jobs.debugFail(player)
		check("and only once", last("RunEnded") == run)

		task.wait(1.2)
		Jobs.debugAccept(player)
		local gap = last("NextJob")
		check("so is the gap to the next job", gap ~= before and gap.value >= 1 and gap.value <= 3 and gap.fields[1] == "failed", gap and gap.value)
		Jobs.debugLoad(player)
		Jobs.bust(player)
		run = last("RunEnded")
		check("an arrest is told apart", run.fields[1] == "busted", run.fields[1])
		-- (an upfront job lost to it leaves a debt, and then no more upfront work)
		table.clear(services.PlayerDataService.get(player).debts)

		Jobs.debugAccept(player)
		Jobs.debugLoad(player)
		local contract = Jobs.debugActive(player)
		for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(player, part.Position)
			end
		end
		task.wait(0.2)
		Jobs.debugDropoff(player)
		run = last("RunEnded")
		check("so is a delivery", run.fields[1] == "delivered", run.fields[1])
		Stats.debugFinish(player)
		local session = last("SessionJobs")
		table.clear(services.PlayerDataService.get(player).debts)
		check("leaving logs the deliveries this session", session and session.value == 1 and session.fields[2] == "between runs", session and session.value)

		Jobs.debugAccept(player)
		Stats.debugFinish(player)
		session = last("SessionJobs")
		check("leaving mid-run counts as a run that ended", last("RunEnded").fields[1] == "left" and session.value == 0 and session.fields[2] == "mid-run")
		Jobs.debugFail(player)
		check("a run from the last session isn't logged again", last("RunEnded").fields[1] == "left", last("RunEnded").fields[1])
	end

	-- The cargo rules, target times and bonuses (pure).
	local function runRuleTests()
		local R, CFG = RunRules, Config.Runs
		local known = {}
		for _, tier in Config.Jobs.Tiers do
			for _, cargo in tier.Cargo do
				known[cargo] = true
			end
		end
		local seen, sound = {}, true
		for _, trait in CFG.Traits do
			for _, cargo in trait.Cargo do
				sound = sound and known[cargo] == true and not seen[cargo]
				seen[cargo] = true
			end
			check(`{trait.Name} cargo pays more for its rule`, trait.PayScale > 1 and trait.Rule ~= "")
		end
		check("every rule's cargo exists and has only that rule", sound)
		check("some cargo has no rule", next(seen) ~= nil and not seen.Cigarettes and R.traitFor("Cigarettes", "car", "disclosed") == nil)
		local function id(cargo, kind, terms)
			local trait = R.traitFor(cargo, kind, terms)
			return trait and trait.Id
		end
		check("rules go with the cargo", id("Rare whiskey", "car", "disclosed") == "fragile" and id("Uncut gems", "plane", "upfront") == "hot"
			and id("Bootleg DVDs", "backpack", "undisclosed") == "timed" and id("Car parts", "van", "items") == "heavy")
		check("nothing that cuts the pay where there's no cash to cut", id("Rare whiskey", "car", "upfront") == nil and id("Prototype chips", "car", "items") == nil)
		check("no crash or handling rules off the road", id("Rare whiskey", "boat", "disclosed") == nil and id("Car parts", "plane", "disclosed") == nil)

		check("fragile cargo loses 10% a crash, down to half", math.abs(R.condition("fragile", 2, 0, 60) - 0.8) < 1e-6 and R.condition("fragile", 40, 0, 60) == 0.5)
		check("crashes don't hurt other cargo", R.condition(nil, 5, 999, 60) == 1 and R.condition("heavy", 5, 999, 60) == 1 and R.condition("timed", 5, 10, 60) == 1)
		check("timed cargo loses 1% a second once late, down to 60%", R.condition("timed", 0, 60, 60) == 1 and math.abs(R.condition("timed", 0, 70.5, 60) - 0.9) < 1e-6
			and R.condition("timed", 0, 900, 60) == 0.6)
		check("what's lost and what a bonus adds", R.lost(1000, 0.8) == 200 and R.bonusPay(1234, "fast") == 120 and R.bonusPay(0, "fast") == 0)
		check("never being followed is worth half the job again", R.bonusPay(1000, "unseen") == 500 and R.bonusesPay(1000, { "fast", "smooth", "unseen" }) == 700 and R.bonusesPay(1000, {}) == 0)

		local function run(changes)
			local view = { kind = "car", startedAt = 100, target = 60, crashes = 0, spotted = false }
			for key, value in changes do
				view[key] = value
			end
			return view
		end
		local function earned(changes, now)
			return table.concat(R.earned(run(changes), now or 150), "+")
		end
		check("a perfect run earns all three", earned({}) == "fast+smooth+unseen", earned({}))
		check("too slow, a crash and a tail each lose one", earned({}, 161) == "smooth+unseen" and earned({ crashes = 1 }) == "fast+unseen" and earned({ spotted = true }) == "fast+smooth")
		check("the clock stops at the dropoff", earned({ arrivedAt = 155 }, 900) == "fast+smooth+unseen" and R.elapsed(run({ arrivedAt = 155 }), 900) == 55)
		check("off the road there's no smooth bonus", earned({ kind = "boat" }) == "fast+unseen" and earned({ kind = "backpack" }) == "fast+unseen")
		check("targets allow more than the drive itself", R.targetSeconds("car", 80) > 80 and R.targetSeconds("car", 80) < 110 and R.targetSeconds("car", 80) % 5 == 0)
		check("clocks read as minutes", R.clock(95) == "1:35" and R.clock(5.9) == "0:05" and R.clock(-3) == "0:00")

		local stock = Config.Vehicles.Types.Sedan
		local heavy = R.get("heavy")
		local loaded = VehiclePhysics.withLoad(stock, heavy.Acceleration, heavy.Brake)
		check("a heavy load slows the car up, not down to a crawl", loaded.Acceleration < stock.Acceleration and loaded.Brake < stock.Brake and loaded.MaxSpeed == stock.MaxSpeed)
		check("and leaves the car's own numbers alone", stock.Acceleration == Config.Vehicles.Types.Sedan.Acceleration and loaded ~= stock)
	end

	-- The same rules on live jobs: loading starts the run, and the payout settles it.
	local function runTests(services, player)
		local Jobs, Economy = services.JobService, services.EconomyService
		Jobs.debugPauseRuns(false)
		local data = services.PlayerDataService.get(player)
		local sworn = data.lieutenant
		data.lieutenant = ""

		local function start(trait, terms)
			Jobs.debugFail(player)
			services.HeatService.clear(player)
			local contract = Jobs.debugBoardWithTerms(terms or "disclosed")
			Jobs.debugSetDebt(player, contract.syndicateId, 0)
			check("a job to run", Jobs.debugAccept(player, contract.id) == true)
			Jobs.debugSetTrait(player, trait)
			Jobs.debugSetScam(player, false)
			Jobs.debugLoad(player)
			-- (a patrol may be about: these runs start unseen)
			local run = Jobs.debugRun(player)
			if run then
				run.spotted = false
			end
			return contract, run
		end
		local function finish(contract)
			local cash = Economy.balance(player, "dirty")
			for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
				if part.Name == contract.dropoffName then
					teleport(player, part.Position)
				end
			end
			task.wait(0.2)
			Jobs.debugDropoff(player)
			return Economy.balance(player, "dirty") - cash
		end

		for _, contract in Jobs.debugBoard() do
			-- (the tests switch some contracts' terms, so one may be without its rule, never with another)
			local trait = RunRules.traitFor(contract.cargo, contract.kind, "disclosed")
			if (contract.trait and contract.trait ~= (trait and trait.Id)) or not contract.targetSeconds then
				check("board contracts carry their cargo's rule", false, contract.cargo)
			end
		end

		-- (what their rank adds to a contract's pay, on top of the bonuses)
		local function rankOn(contract): number
			return math.round(contract.payout * services.ProgressionService.payBonus(player) / 10) * 10
		end
		local contract, run = start(nil)
		check("loading the cargo starts the run", run and run.crashes == 0 and run.target == contract.targetSeconds and not run.arrivedAt)
		local paid = finish(contract)
		local bonus = RunRules.bonusesPay(contract.payout, { "fast", "smooth", "unseen" })
		check("a perfect run pays all three bonuses", paid == contract.payout + bonus + rankOn(contract), `{paid} for {contract.payout}`)

		contract, run = start("fragile")
		Jobs.debugCrash(player)
		Jobs.debugCrash(player)
		check("one crash counts once", run.crashes == 1, run.crashes)
		task.wait(Config.Runs.CrashGapSeconds + 0.1)
		Jobs.debugCrash(player)
		check("a later one counts again", run.crashes == 2, run.crashes)
		paid = finish(contract)
		check("a battered fragile load pays less, with no smooth bonus", paid == math.round(contract.payout * 0.8) + RunRules.bonusesPay(contract.payout, { "fast", "unseen" }) + rankOn(contract), `{paid} for {contract.payout}`)

		contract, run = start("timed")
		run.startedAt -= run.target + 20
		paid = finish(contract)
		check("a late timed load pays less, with no fast bonus", paid <= math.round(contract.payout * 0.8) + RunRules.bonusesPay(contract.payout, { "smooth", "unseen" }) + rankOn(contract)
			and paid >= math.round(contract.payout * 0.75) + RunRules.bonusesPay(contract.payout, { "smooth", "unseen" }) + rankOn(contract), `{paid} for {contract.payout}`)

		contract, run = start("heavy")
		check("a heavy load is felt by the car", player:GetAttribute("HeavyCargo") == true)
		services.HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
		check("being wanted costs the unseen bonus", run.spotted)
		services.HeatService.clear(player)
		check("for good", Jobs.debugRun(player).spotted)
		Jobs.debugFail(player)
		check("a lost job ends the run", Jobs.debugRun(player) == nil)

		contract = start(nil, "upfront")
		check("a plain load isn't heavy", not player:GetAttribute("HeavyCargo"))
		paid = finish(contract)
		check("bonuses come on top of upfront pay", paid == RunRules.bonusesPay(contract.payout, { "fast", "smooth", "unseen" }) + rankOn(contract), `{paid} for {contract.payout}`)

		contract = start(nil)
		Jobs.debugSetScam(player, true)
		paid = finish(contract)
		check("being stiffed pays no bonuses", paid < contract.payout, `{paid} for {contract.payout}`)

		-- a real knock: the player's car stops dead from speed, with them at the wheel
		contract, run = start("fragile")
		local car = services.VehicleService.debugGive(player, "Sedan", player.Character:GetPivot() * CFrame.new(0, 6, -20))
		task.wait(0.5)
		local seat = car:FindFirstChildWhichIsA("VehicleSeat", true)
		seat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
		task.wait(0.5)
		check("at the wheel", services.VehicleService.getOccupiedCar(player) == car)
		local chassis = car.PrimaryPart
		chassis:SetNetworkOwner(nil)
		chassis.AssemblyLinearVelocity = chassis.CFrame.LookVector * 90
		task.wait(0.15)
		chassis.AssemblyLinearVelocity = Vector3.zero
		task.wait(0.3)
		check("stopping dead from speed is a crash, once", run.crashes == 1, run.crashes)
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		humanoid.Sit = false
		task.wait(0.3)
		car:Destroy()

		Jobs.debugPauseRuns(true)
		contract, run = start("fragile")
		check("paused, a job has no run", run == nil)
		Jobs.debugFail(player)
		data.lieutenant = sworn
	end

	-- The hot streak's shares (pure).
	local function streakRuleTests()
		local R, S = RunRules, Config.Runs.Streak
		check("the first delivery adds nothing, the second 30%", R.streakShare(0) == 0 and R.streakShare(1) == 0 and math.abs(R.streakShare(2) - 0.3) < 1e-6)
		check("each one after adds more, up to 60%", math.abs(R.streakShare(3) - 0.4) < 1e-6 and math.abs(R.streakShare(5) - 0.6) < 1e-6 and R.streakShare(500) == S.MaxShare)
		check("in whole tens", R.streakPay(2, 1234) == 370 and R.streakPay(1, 1234) == 0 and R.streakPay(9, 0) == 0)
		S.Enabled = false
		check("switched off, nothing's added", R.streakShare(9) == 0)
		S.Enabled = true
	end

	-- The streak on live jobs: what builds it, what empties it, and where it's collected.
	local function streakTests(services, player)
		local Jobs, Economy, Streak = services.JobService, services.EconomyService, services.StreakService
		local data = services.PlayerDataService.get(player)
		local sworn = data.lieutenant
		data.lieutenant = ""
		-- (these deliveries shouldn't earn the tests after them any perks)
		local reputation = table.clone(data.reputation)
		Jobs.debugPauseRuns(false)
		Jobs.debugFail(player)
		services.HeatService.clear(player)
		Streak.debugSet(player, 0, 0)

		local function start(terms, scam)
			Jobs.debugFail(player)
			services.HeatService.clear(player)
			local contract = Jobs.debugBoardWithTerms(terms or "disclosed")
			Jobs.debugSetDebt(player, contract.syndicateId, 0)
			Jobs.debugAccept(player, contract.id)
			Jobs.debugSetTrait(player, nil)
			Jobs.debugSetScam(player, scam == true)
			Jobs.debugLoad(player)
			return contract
		end
		local function toDropoff(contract)
			for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
				if part.Name == contract.dropoffName then
					teleport(player, part.Position)
				end
			end
			task.wait(0.2)
		end
		local function finish(contract)
			toDropoff(contract)
			Jobs.debugDropoff(player)
		end
		local function is(count, pot)
			return data.streak.count == count and data.streak.pot == pot
		end
		local function state()
			return `{data.streak.count} in a row, {data.streak.pot}`
		end

		finish(start())
		check("one delivery is a streak of one, with no pot", is(1, 0), state())
		local contract = start()
		finish(contract)
		local pot = RunRules.streakPay(2, contract.payout)
		check("the second adds 10% of its pay", is(2, pot) and pot > 0, state())
		contract = start("upfront")
		finish(contract)
		pot += RunRules.streakPay(3, contract.payout)
		check("upfront pay counts too", is(3, pot), state())
		task.wait(0.1)
		check("the screens can see it", player:GetAttribute("Streak") == 3 and player:GetAttribute("StreakPot") == pot)

		contract = start("disclosed", true)
		local before = data.streak.pot
		finish(contract)
		check("being stiffed keeps the streak, for a share of what was paid", data.streak.count == 4 and data.streak.pot - before <= RunRules.streakPay(4, contract.payout), state())
		pot = data.streak.pot

		Jobs.debugAccept(player)
		Jobs.debugFail(player)
		check("dropping a job before the pickup costs nothing", is(4, pot), state())

		-- collecting: in the right place, with nothing to hide
		local cash = Economy.balance(player, "dirty")
		local teller = CollectionService:GetTagged(Config.Tags.Bank)[1]
		teleport(player, teller.Position + Vector3.new(0, 900, 0))
		task.wait(0.2)
		local ok, why = Streak.collect(player)
		check("not just anywhere", not ok and is(4, pot), why)
		start()
		teleport(player, teller.Position)
		task.wait(0.2)
		ok, why = Streak.collect(player)
		check("not with cargo", not ok and is(4, pot) and why == "Drop off your cargo first", why)
		Jobs.debugFail(player)
		check("and losing the cargo empties the pot", is(0, 0), state())

		Streak.debugSet(player, 4, 500)
		cash = Economy.balance(player, "dirty")
		services.HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
		ok, why = Streak.collect(player)
		check("not with the police after you", not ok and is(4, 500), why)
		services.HeatService.clear(player)
		local paid
		ok, paid = Streak.collect(player)
		check("the bank pays it out in cash", ok and paid == 500 and Economy.balance(player, "dirty") == cash + 500, paid)
		check("and the streak starts over", is(0, 0), state())
		ok, why = Streak.collect(player)
		check("only once", not ok and Economy.balance(player, "dirty") == cash + 500, why)

		local pad = data.crashPad
		local door
		for _, part in CollectionService:GetTagged(Config.Tags.CrashPad) do
			door = if part.Name == "motel" then part else door
		end
		teleport(player, door.Position + door.CFrame.LookVector * 5)
		task.wait(0.2)
		Streak.debugSet(player, 3, 300)
		data.crashPad = { place = "apartment", paidUntil = os.time() + 600, dirtyRent = 0, stash = pad.stash }
		check("not at someone else's door", not Streak.collect(player) and is(3, 300))
		data.crashPad = { place = "motel", paidUntil = os.time() - 5, dirtyRent = 0, stash = pad.stash }
		check("nor at your own with the rent run out", not Streak.collect(player) and is(3, 300))
		data.crashPad = { place = "motel", paidUntil = os.time() + 600, dirtyRent = 0, stash = pad.stash }
		check("your own crash pad will do", Streak.collect(player) == true and is(0, 0))
		data.crashPad = pad

		-- what empties it
		Streak.debugSet(player, 3, 300)
		Jobs.bust(player)
		check("an arrest empties it, even without cargo", is(0, 0), state())
		Streak.debugSet(player, 3, 300)
		contract = start()
		toDropoff(contract)
		-- (what's kept back goes again: hot goods would draw the police to the tests after these)
		local goods = table.clone(data.goods)
		local function putBack()
			for key, count in table.clone(data.goods) do
				services.GoodsService.take(player, key, count - (goods[key] or 0))
			end
		end
		Jobs.debugHandOver(player, contract.units - 1, false)
		putBack()
		check("a skim nobody noticed keeps it going", data.streak.count == 4 and data.streak.pot > 300, state())
		contract = start()
		toDropoff(contract)
		Jobs.debugHandOver(player, contract.units - 1, true)
		putBack()
		check("a caught one empties it", is(0, 0), state())
		-- (every count compared: which key comes first in a table isn't fixed)
		local left = {}
		for _, list in { data.goods, goods } do
			for key in list do
				if (data.goods[key] or 0) ~= (goods[key] or 0) then
					left[key] = `{key} {data.goods[key] or 0} for {goods[key] or 0}`
				end
			end
		end
		check("and nothing's left over", next(left) == nil, select(2, next(left)))
		data.grudges[contract.syndicateId] = nil

		-- leaving
		Streak.debugSet(player, 3, 300)
		Streak.debugLeave(player, false)
		check("leaving with nothing on you keeps it", is(3, 300), state())
		services.HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
		Streak.debugLeave(player, true)
		check("a shutdown never costs it, even mid-chase", is(3, 300), state())
		Streak.debugLeave(player, false)
		check("quitting on the police does", is(0, 0), state())
		services.HeatService.clear(player)
		start()
		Streak.debugSet(player, 3, 300)
		Streak.debugLeave(player, false)
		check("so does quitting with cargo", is(0, 0), state())
		Jobs.debugFail(player)
		local event = Analytics.debugRecent("StreakEnded")
		check("each ending is logged", #event > 0 and event[#event].fields[1] == "quit" and event[#event].value == 300)

		Jobs.debugPauseRuns(true)
		Streak.debugSet(player, 0, 0)
		data.reputation = reputation
		data.lieutenant = sworn
	end

	return { streakRuleTests = streakRuleTests, streakTests = streakTests, runStatsTests = runStatsTests, runRuleTests = runRuleTests, runTests = runTests }
end
