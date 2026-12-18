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
		check("what's lost and what a bonus adds", R.lost(1000, 0.8) == 200 and R.bonusPay(1234) == 120 and R.bonusPay(0) == 0)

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

		local contract, run = start(nil)
		check("loading the cargo starts the run", run and run.crashes == 0 and run.target == contract.targetSeconds and not run.arrivedAt)
		local paid = finish(contract)
		local bonus = RunRules.bonusPay(contract.payout)
		check("a perfect run pays all three bonuses", paid == contract.payout + 3 * bonus, `{paid} for {contract.payout}`)

		contract, run = start("fragile")
		Jobs.debugCrash(player)
		Jobs.debugCrash(player)
		check("one crash counts once", run.crashes == 1, run.crashes)
		task.wait(Config.Runs.CrashGapSeconds + 0.1)
		Jobs.debugCrash(player)
		check("a later one counts again", run.crashes == 2, run.crashes)
		paid = finish(contract)
		check("a battered fragile load pays less, with no smooth bonus", paid == math.round(contract.payout * 0.8) + 2 * RunRules.bonusPay(contract.payout), `{paid} for {contract.payout}`)

		contract, run = start("timed")
		run.startedAt -= run.target + 20
		paid = finish(contract)
		check("a late timed load pays less, with no fast bonus", paid <= math.round(contract.payout * 0.8) + 2 * RunRules.bonusPay(contract.payout)
			and paid >= math.round(contract.payout * 0.75) + 2 * RunRules.bonusPay(contract.payout), `{paid} for {contract.payout}`)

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
		check("bonuses come on top of upfront pay", paid == 3 * RunRules.bonusPay(contract.payout), `{paid} for {contract.payout}`)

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

	return { runStatsTests = runStatsTests, runRuleTests = runRuleTests, runTests = runTests }
end
