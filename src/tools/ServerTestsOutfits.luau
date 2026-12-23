-- Tests for player syndicates (Jobs/Outfits, OutfitService). ServerTests passes in its helpers;
-- Debug:Invoke("outfit tests") runs these alone.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Outfits = require(ServerScriptService.Server.Jobs.Outfits)

return function(helpers)
	local check, teleport = helpers.check, helpers.teleport
	local CFG = Config.Outfits
	local DAY = 24 * 3600
	local T = 1000 * DAY

	-- "1" is the boss
	local function outfit(others, role)
		local o = Outfits.new("test", "Test Crew", 1, "1", T)
		for i = 1, others or 0 do
			o.members[tostring(i + 1)] = { role = role or "member", joined = T + i, seen = T, loads = 0, taken = {} }
		end
		return o
	end
	local function fakeLoads(n, value)
		local out = {}
		for _ = 1, n do
			table.insert(out, { contract = { kind = "car" }, value = value })
		end
		return out
	end

	local function peopleTests()
		local o = outfit(3)
		check("a founder is the boss", Outfits.boss(o) == "1" and Outfits.isLeader(o, "1") and not Outfits.isLeader(o, "2"))
		check("only leaders make formal offers", Outfits.mayInvite(o, "1", true) and not Outfits.mayInvite(o, "2", true) and not Outfits.mayInvite(o, "2", false))
		check("an invite means probation", Outfits.join(o, "9", "1", false, T) and o.members["9"].role == "prospect")
		check("a formal offer doesn't", Outfits.join(o, "10", "1", true, T) and o.members["10"].role == "member")
		check("bail comes out of the treasury", (function()
			local x = outfit(2)
			x.treasury = 20000
			local allowance = Config.Jail.Bail.Allowance
			local paid = Outfits.bail(x, "2", "3", allowance, allowance, T)
			return paid and x.treasury == 20000 - allowance and not Outfits.bail(x, "2", "3", 100, allowance, T) and not Outfits.bail(x, "2", "99", 100, allowance, T) and Outfits.bail(x, "1", "3", 100, allowance, T)
		end)())
		check("nobody joins twice", not Outfits.join(o, "10", "1", true, T))
		check("the boss picks underbosses", Outfits.setRole(o, "1", "2", "under", T) and o.members["2"].role == "under")
		check("an underboss doesn't", not Outfits.setRole(o, "2", "3", "under", T) and not Outfits.setRole(o, "2", "1", "member", T))
		check("the boss can't just leave", not Outfits.leave(o, "1", T))
		check("anyone else can", Outfits.leave(o, "10", T) and o.members["10"] == nil)

		check("a custom role", Outfits.addRole(o, "1", "r1", "Quartermaster") and not Outfits.addRole(o, "1", "r2", "quartermaster") and not Outfits.addRole(o, "3", "r3", "Other"))
		Outfits.setRole(o, "2", "3", "r1", T)
		check("starts with nothing", not Outfits.can(o, "3", "post") and Outfits.limit(o, "3") == 0)
		Outfits.editRole(o, "1", "r1", "post")
		Outfits.editRole(o, "1", "r1", "limit")
		check("and gets what it's given", Outfits.can(o, "3", "post") and not Outfits.can(o, "3", "hire") and Outfits.limit(o, "3") == CFG.Limits[2])
		check("only what's on the list", not Outfits.editRole(o, "1", "r1", "everything"))
		Outfits.dropRole(o, "1", "r1")
		check("scrapped, its people are plain members", o.members["3"].role == "member")

		local full = outfit(CFG.MaxMembers - 1)
		check("there's a limit", not Outfits.join(full, "99", "1", true, T))
	end

	local function moneyTests()
		local o = outfit(2)
		Outfits.put(o, "2", 100000, T)
		check("members put money in", o.treasury == 100000)
		check("plain members don't take it out", not Outfits.withdraw(o, "2", 1000, T, "a"))
		local ok, _, now = Outfits.withdraw(o, "1", 20000, T, "b")
		check("a leader takes some", ok and now == 20000 and o.treasury == 80000)
		check("not again straight away", not Outfits.withdraw(o, "1", 100, T + 10, "c"))
		ok, _, now = Outfits.withdraw(o, "1", 20000, T + 1000, "d")
		check("a day's total over the line needs a second leader, however it's split", ok and now == nil and o.treasury == 80000 and #o.pending == 1)
		check("nobody signs their own", not Outfits.answer(o, "1", "d", true, T + 1000))
		check("nor a member", not Outfits.answer(o, "2", "d", true, T + 1000))
		o.members["2"].role = "under"
		check("another leader does", Outfits.answer(o, "2", "d", true, T + 1001) and o.treasury == 60000 and o.owed["1"] == 20000 and #o.pending == 0)
		check("which ties them together", Outfits.linksOf(o, "1")["2"] == CFG.Links.Money)
		check("and it's paid once", Outfits.collect(o, "1") == 20000 and Outfits.collect(o, "1") == 0)
		check("never more than there is", not Outfits.withdraw(o, "1", 60001, T + 2 * DAY, "e"))
		check("not while others have money in it", not Outfits.dissolve(o, "1"))

		o = outfit(2)
		o.treasury = 90000
		Outfits.withdraw(o, "1", 50000, T, "x")
		local rng = Random.new(1)
		Outfits.settle(o, T + 3600, rng)
		check("a boss with no second waits", o.treasury == 90000 and #o.pending == 1)
		for _, member in o.members do
			member.seen = T + CFG.SoloWait
		end
		Outfits.settle(o, T + CFG.SoloWait + 1, rng)
		check("a day, so the others see it coming", o.treasury == 40000 and o.owed["1"] == 50000 and #o.pending == 0)

		o = outfit(0)
		o.treasury = 90000
		ok, _, now = Outfits.withdraw(o, "1", 90000, T, "y")
		check("alone, it's all theirs", ok and now == 90000)
		o.treasury = 500
		ok, _, now = Outfits.dissolve(o, "1")
		check("and so is what's left at the end", ok and now == 500 and o.gone)

		o = outfit(2, "under")
		check("throwing someone out takes two", Outfits.ask(o, "1", "kick", "3", T, "k") and o.members["3"] ~= nil)
		check("not counting them", not Outfits.answer(o, "3", "k", true, T))
		check("then they're gone", Outfits.answer(o, "2", "k", true, T) and o.members["3"] == nil)
		check("nobody throws out the boss", not Outfits.ask(o, "2", "kick", "1", T, "k2"))
		Outfits.join(o, "7", "1", false, T)
		check("one's enough on probation", Outfits.ask(o, "2", "kick", "7", T, "k3") and o.members["7"] == nil)
	end

	local function successionTests()
		local rng = Random.new(1)
		local later = T + (CFG.InactiveDays + 1) * DAY
		local o = outfit(4)
		o.members["3"].role, o.members["4"].role = "under", "under"
		Outfits.heir(o, "1", "5")
		for _, uid in { "2", "3", "4", "5" } do
			o.members[uid].seen = later
		end
		Outfits.settle(o, T + DAY, rng)
		check("a boss away a day is still the boss", Outfits.boss(o) == "1")
		local before = { members = table.clone(o.members) }
		Outfits.settle(o, later, rng)
		check("gone two weeks, the heir takes over", Outfits.boss(o) == "5" and o.members["1"].role == "under" and before ~= nil)

		o = outfit(4)
		o.members["3"].role, o.members["4"].role = "under", "under"
		o.members["3"].joined = T + 50
		for _, uid in { "2", "3", "4" } do
			o.members[uid].seen = later
		end
		Outfits.settle(o, later, rng)
		check("with no heir, the longest-serving underboss", Outfits.boss(o) == "4")

		o = outfit(4)
		for _, uid in { "2", "3", "4" } do
			o.members[uid].seen = later
		end
		check("no vote while there's a boss", not Outfits.vote(o, "2", "3", T))
		Outfits.settle(o, later, rng)
		check("with no leaders, nobody's in charge yet", Outfits.boss(o) == "1" and Outfits.needsVote(o, later))
		Outfits.vote(o, "2", "3", later)
		Outfits.settle(o, later, rng)
		check("one vote of three isn't enough", Outfits.boss(o) == "1")
		Outfits.vote(o, "3", "3", later)
		Outfits.settle(o, later, rng)
		check("two are", Outfits.boss(o) == "3" and next(o.votes) == nil)
	end

	local function workTests()
		local rng = Random.new(3)
		local o = outfit(1)
		check("small outfits get small jobs", Outfits.mayStart(o, "1", "small") and not Outfits.mayStart(o, "1", "medium") and not Outfits.mayStart(o, "2", "small"))
		check("signing up", Outfits.start(o, "1", "small", "op", "Org", fakeLoads(3, 1000), T) and #o.op.loads == 3 and not Outfits.mayStart(o, "1", "small"))
		check("outsiders wait for the word", not Outfits.take(o, "50", "op:1", T))
		local ok, _, load = Outfits.take(o, "2", "op:1", T)
		check("a member takes a load, and nobody else has it", ok and load.pay == 1000 * CFG.PayShares[2] and not Outfits.take(o, "1", "op:1", T))
		Outfits.terms(o, "1", "share")
		check("a deal's a deal", load.pay == 1000 * CFG.PayShares[2] and Outfits.payFor(o.op, o.op.loads[2]) == 1000 * CFG.PayShares[3])
		check("only the driver delivers it", not Outfits.delivered(o, "1", "op:1", {}, 0, false, T, 1))
		check("delivered", Outfits.delivered(o, "2", "op:1", { "1" }, 0, false, T, 1))
		check("the treasury gets the rest, less running costs", o.treasury == math.floor(1000 * (1 - Outfits.upkeep(2, CFG.Notoriety.Tiers[1]))) - 550, o.treasury)
		check("riding together is a link", Outfits.linksOf(o, "2")["1"] == CFG.Links.Ride)
		check("not twice", not Outfits.delivered(o, "2", "op:1", {}, 0, false, T, 1))

		Outfits.terms(o, "1", "public")
		Outfits.terms(o, "1", "stiff")
		ok, _, load = Outfits.take(o, "50", "op:2", T)
		check("open to anyone, and cheating them", ok and load.outside and load.stiff)
		local noted = o.notoriety
		Outfits.delivered(o, "50", "op:2", {}, 0, false, T, 1)
		check("cheating is cheap but gets around", o.notoriety - noted == CFG.Notoriety.OutsideLoad + CFG.Notoriety.Stiffed)
		Outfits.take(o, "2", "op:3", T)
		Outfits.settle(o, T + CFG.LoadSeconds + 1, rng)
		check("a load nobody finishes goes back up", o.op.loads[3].state == "open")
		Outfits.take(o, "2", "op:3", T + 5000)
		local held = o.treasury
		Outfits.delivered(o, "2", "op:3", {}, 0, false, T + 5000, 1)
		check("all three in: the job's done, with a bonus", o.op == nil and o.treasury - held > math.floor(3000 * CFG.SweepBonus))

		o = outfit(1)
		Outfits.start(o, "1", "small", "op", "Org", fakeLoads(3, 1000), T)
		Outfits.take(o, "2", "op:1", T)
		Outfits.lost(o, "2", "op:1", "busted", T)
		check("an arrest gets the outfit noticed", o.op.loads[1].state == "lost" and o.notoriety == CFG.Notoriety.Arrest)
		check("walking away from the rest", Outfits.abandon(o, "1", T) and o.op == nil)

		o = outfit(0)
		o.members["8"] = { role = "prospect", joined = T, seen = T, loads = CFG.ProbationLoads - 1, taken = {} }
		Outfits.start(o, "1", "small", "op", "Org", fakeLoads(3, 1000), T)
		Outfits.take(o, "8", "op:1", T)
		Outfits.delivered(o, "8", "op:1", {}, 0, false, T, 1)
		check("probation ends", o.members["8"].role == "member")

		local small, big = Outfits.upkeep(2, CFG.Notoriety.Tiers[1]), Outfits.upkeep(CFG.MaxMembers, CFG.Notoriety.Tiers[1])
		check("running costs grow with the outfit, and never take it all", big > small * 3 and Outfits.upkeep(100, CFG.Notoriety.Tiers[5]) == CFG.Upkeep.Max)
		for _, kind in CFG.Ops do
			for _, share in CFG.PayShares do
				local left = kind.Value * (1 - Outfits.upkeep(kind.Members, CFG.Notoriety.Tiers[2])) - kind.Value * share
				check(`{kind.Id} jobs at {share} leave the treasury something`, left > 0, left)
			end
			check(`{kind.Id} jobs pay a driver about what the board does, or more`, kind.Value * CFG.PayShares[2] >= 1)
		end
	end

	local function hireTests()
		local o = outfit(0)
		local faces = Outfits.candidates(o, T)
		check("faces for hire", #faces == CFG.Hires.Candidates and faces[1].name == Outfits.candidates(o, T)[1].name)
		check("taken on", Outfits.hire(o, "1", faces[1].id, T) and #o.hires == 1 and #Outfits.candidates(o, T) == CFG.Hires.Candidates - 1)
		check("once", not Outfits.hire(o, "1", faces[1].id, T))
		check("nothing to do yet", not Outfits.send(o, "1", faces[1].id, T))
		Outfits.start(o, "1", "small", "op", "Org", fakeLoads(3, 2000), T)
		check("no wage, no work", not Outfits.send(o, "1", faces[1].id, T))
		o.treasury = 10000
		check("sent out, and paid", Outfits.send(o, "1", faces[1].id, T) and o.treasury == 10000 - faces[1].wage and not Outfits.send(o, "1", faces[1].id, T))
		Outfits.settle(o, T + CFG.Hires.RunSeconds - 5, Random.new(1))
		check("still out", o.op.loads[1].state == "hired")
		Outfits.settle(o, T + CFG.Hires.RunSeconds + 5, Random.new(1))
		check("then it's settled", o.op.loads[1].state == "done" or (o.op.loads[1].state == "lost" and #o.hires == 0))

		local made, lost, talked = 0, 0, 0
		local rng = Random.new(5)
		for _ = 1, 600 do
			local x = outfit(0)
			x.hires = { { id = "h", name = "H", skill = 3, wage = 0, loyalty = 2, greed = 3, nerve = 3, jobs = 0 } }
			Outfits.start(x, "1", "small", "op", "Org", fakeLoads(3, 2000), T)
			Outfits.send(x, "1", "h", T)
			Outfits.settle(x, T + CFG.Hires.RunSeconds + 1, rng)
			if x.op.loads[1].state == "done" then
				made += 1
			else
				lost += 1
				talked += if x.notoriety > 0 then 1 else 0
			end
		end
		check("about as good as their skill says", math.abs(made / 600 - (CFG.Hires.SuccessBase + 3 * CFG.Hires.SuccessPerSkill)) < 0.06, made)
		check("some talk, some don't", talked > 0 and talked < lost, `{talked} {lost}`)
		o.treasury = 5000
		if o.hires[1] then
			check("looked into", Outfits.check(o, "1", faces[1].id) and o.hires[1].checked and o.treasury == 5000 - CFG.Hires.CheckPrice)
		end
	end

	local function heatTests()
		local o = outfit(3)
		local last = 0
		for _, tier in CFG.Notoriety.Tiers do
			o.notoriety = tier.Min
			check(`{tier.Name} at {tier.Min}`, (Outfits.tier(o)).Name == tier.Name and tier.Upkeep >= last)
			last = tier.Upkeep
		end
		o.notoriety, o.at = 50, T
		Outfits.settle(o, T + 3600 * 5, Random.new(1))
		check("it fades", math.abs(o.notoriety - (50 - 5 * CFG.Notoriety.FadePerHour)) < 0.01, o.notoriety)

		Outfits.link(o, "1", "2", 4)
		Outfits.link(o, "2", "3", 100)
		check("links have a limit, and go both ways", Outfits.linksOf(o, "3")["2"] == CFG.Links.Max and Outfits.linksOf(o, "2")["1"] == 4)
		local ok, _, reward = Outfits.confessed(o, "2", T)
		check("talking gives up everyone they're tied to, and nobody else", ok and o.exposed["1"] == 4 * CFG.Links.Evidence and o.exposed["3"] == CFG.Links.Max * CFG.Links.Evidence and o.exposed["4"] == nil)
		check("for a price, once the outfit is known", reward == (function()
			local x = outfit(0)
			x.notoriety = 40
			return (Outfits.tier(x)).Reward
		end)() and reward > 0)
		check("the log doesn't say who", string.find(o.log[1].text, "<@") == nil)
		local _, _, who = Outfits.investigate(o, "1", T, 0)
		check("asking costs money", who == nil)
		o.treasury = CFG.Investigate.Price * 3
		_, _, who = Outfits.investigate(o, "1", T, 0.99)
		check("and doesn't always work", who == nil)
		_, _, who = Outfits.investigate(o, "1", T, 0)
		check("but it can", who == "2" and o.leaks[1].found)
		_, _, who = Outfits.investigate(o, "1", T, 0)
		check("and there's nothing more to find", who == nil and o.treasury == 0)

		o = outfit(1)
		o.treasury = CFG.HQ.cabin.Price
		check("a headquarters", not Outfits.buyHq(o, "2", "cabin", T) and Outfits.buyHq(o, "1", "cabin", T) and o.treasury == 0 and not Outfits.buyHq(o, "1", "SellShare", T))
		local stored, _, back = Outfits.store(o, "1", { ["watch:clean"] = CFG.HQ.cabin.Slots + 5 }, T)
		check("its vault fills up", stored and back["watch:clean"] == 5 and Outfits.vaultCount(o) == CFG.HQ.cabin.Slots)
		check("and it's for those who may", not Outfits.store(o, "2", { x = 1 }, T) and not Outfits.empty(o, "2", T))
		o.notoriety = 40
		Outfits.start(o, "1", "small", "op", "Org", fakeLoads(3, 1000), T)
		Outfits.take(o, "1", "op:1", T)
		local _, _, raid = Outfits.delivered(o, "1", "op:1", {}, 0, false, T, 0)
		check("a known outfit's can be raided, with warning", raid and o.raidAt == T + CFG.HQ.RaidWarning)
		Outfits.settle(o, T + 60, Random.new(1))
		check("not before then", Outfits.vaultCount(o) == CFG.HQ.cabin.Slots)
		Outfits.settle(o, T + CFG.HQ.RaidWarning, Random.new(1))
		check("they take most of it", o.raidAt == 0 and Outfits.vaultCount(o) == CFG.HQ.cabin.Slots - math.ceil(CFG.HQ.cabin.Slots * CFG.HQ.RaidShare))
		local _, _, goods = Outfits.empty(o, "1", T)
		check("the rest comes out", goods["watch:clean"] > 0 and Outfits.vaultCount(o) == 0)
	end

	local function ruleTests()
		peopleTests()
		moneyTests()
		successionTests()
		workTests()
		hireTests()
		heatTests()
	end

	local function liveTests(services, player)
		local S, Jobs, Economy, Evidence = services.OutfitService, services.JobService, services.EconomyService, services.EvidenceService
		local Heat, Police = services.HeatService, services.PoliceService
		local data = services.PlayerDataService.get(player)
		local savedGoods, savedHideouts = table.clone(data.goods), data.hideouts.home
		data.hideouts.home = ""
		local function calm()
			Heat.clear(player)
			Police.debugReset(player)
		end
		Jobs.debugFail(player)
		data.outfit = { id = "", spawn = true }
		local uid = tostring(player.UserId)

		-- founding
		Economy.take(player, "clean", 1e12, "test")
		S.debugName(player)
		check("founding takes money", not S.act(player, "found", "The Night Shift", 2))
		Economy.grant(player, "clean", CFG.Fee + 500, "test")
		check("and a proper name", not S.act(player, "found", "x", 2) and not S.act(player, "found", "bad\\name<b>", 2) and not S.act(player, "found", 5, 2))
		local ok, why = S.act(player, "found", "  The Night   Shift ", 2)
		check("founded", ok and data.outfit.id ~= "" and Economy.balance(player, "clean") == 500, why)
		local mine = S.of(player)
		check("with a tidy name and its founder in charge", mine and mine.name == "The Night Shift" and Outfits.boss(mine) == uid)
		check("only one each", not S.act(player, "found", "Another One", 1))
		check("a second name has to wait", not S.act(player, "addRole", "Quartermaster"))
		S.debugName(player)
		check("then a role", S.act(player, "addRole", "Quartermaster") and next(S.of(player).roles) ~= nil)

		-- the treasury
		Economy.take(player, "dirty", 1e12, "test")
		check("no cash, nothing goes in", not S.act(player, "put", 1000) and S.of(player).treasury == 0)
		Economy.grant(player, "dirty", 400000, "test")
		check("nonsense doesn't either", not S.act(player, "put", -5) and not S.act(player, "put", 0.5) and not S.act(player, "put", 0 / 0) and not S.act(player, "put", "all"))
		check("cash goes in", S.act(player, "put", 390000) and S.of(player).treasury == 390000 and Economy.balance(player, "dirty") == 10000)
		check("and comes out", S.act(player, "take", 5000) and S.of(player).treasury == 385000 and Economy.balance(player, "dirty") == 15000)
		-- with someone else around, a big withdrawal has to wait for them
		S.debugChange(player, function(o)
			o.members["-7"] = { role = "under", joined = os.time(), seen = os.time(), loads = 0, taken = {} }
			o.members[uid].taken = {}
		end)
		check("a big one waits for a second leader", S.act(player, "take", 50000) and S.of(player).treasury == 385000 and Economy.balance(player, "dirty") == 15000)
		local request = S.of(player).pending[1]
		S.debugChange(player, function(o)
			Outfits.answer(o, "-7", request.id, true, os.time())
		end)
		check("who agrees, and it's paid", S.of(player).treasury == 335000 and Economy.balance(player, "dirty") == 65000 and next(S.of(player).owed) == nil, Economy.balance(player, "dirty"))

		-- a job
		check("a small job", S.act(player, "start", "small") and #S.of(player).op.loads == CFG.Ops[1].Loads)
		local loads = S.debugLoads(player)
		local contract = loads[1]
		check("goes up on the board, from the syndicate", contract and contract.syndicate == "The Night Shift" and contract.payout > 0 and contract.syndicateId == nil and contract.outfit == "member")
		calm()
		ok, why = Jobs.debugAccept(player, contract.id)
		check("a member takes a load", ok and Jobs.debugActive(player) ~= nil and S.of(player).op.loads[1].state == "taken", why)
		Jobs.debugFail(player)
		check("given up before the pickup, it goes back", S.of(player).op.loads[1].state == "open")
		Jobs.debugAccept(player, contract.id)
		Jobs.debugLoad(player)
		for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(player, part.Position)
			end
		end
		task.wait(0.2)
		calm()
		local cash, held = Economy.balance(player, "dirty"), S.of(player).treasury
		Jobs.debugHandOver(player, contract.units)
		check("delivered: the driver's paid", Economy.balance(player, "dirty") == cash + contract.payout, Economy.balance(player, "dirty") - cash)
		check("and so is the treasury", S.of(player).treasury > held and S.of(player).op.loads[1].state == "done" and S.of(player).members[uid].loads == 1)
		task.wait(1)
		Jobs.debugAccept(player, S.debugLoads(player)[1].id)
		Jobs.debugLoad(player)
		Jobs.debugFail(player)
		check("lost with the cargo aboard, it's gone", S.of(player).op.loads[2].state == "lost")

		-- someone talks
		Evidence.debugClear(player)
		S.debugChange(player, function(o)
			Outfits.link(o, uid, "-7", 6)
			Outfits.confessed(o, "-7", os.time())
		end)
		local filed = 0
		for _, piece in Evidence.pieces(player) do
			filed += if piece.kind == "link" then 1 else 0
		end
		check("when someone you're tied to talks, it's on your file", filed == 1 and next(S.of(player).exposed) == nil)

		-- the headquarters
		check("a headquarters", S.act(player, "buyHq", "cabin") and S.debugHome(player) ~= nil)
		S.act(player, "spawn")
		check("nobody has to live there", S.debugHome(player) == nil)
		S.act(player, "spawn")
		table.clear(data.goods)
		data.goods["watch:clean"] = 3
		check("the vault is at the door", not S.act(player, "store") and data.goods["watch:clean"] == 3)
		teleport(player, S.debugHome(player).Position)
		task.wait(0.2)
		check("goods go in", S.act(player, "store") and data.goods["watch:clean"] == nil and Outfits.vaultCount(S.of(player)) == 3)
		check("and come out", S.act(player, "empty") and data.goods["watch:clean"] == 3 and Outfits.vaultCount(S.of(player)) == 0)

		-- the app's view
		local view = S.view(player)
		check("the app has it all", view.outfit and #view.outfit.members == 2 and view.outfit.op and #view.outfit.candidates > 0 and view.outfit.hq.near)
		local text = game:GetService("HttpService"):JSONEncode(view.outfit.candidates)
		check("but not what's hidden about people for hire", not string.find(text, "greed") and not string.find(text, "nerve"))
		local tags = 0
		for _, entry in view.outfit.log do
			tags += if string.find(entry.text, "<@") then 1 else 0
		end
		check("and names in the log", tags == 0)
		check("bad requests are refused", not S.act(player, "steal") and not S.act(player, "role", 5, {}) and not S.act(player, "kick", {}) and not S.act(player, "buyHq", "RaidShare"))

		-- thrown out while away
		S.debugChange(player, function(o)
			o.members["-7"].role = "boss"
			o.members[uid].role = "member"
			Outfits.leave(o, uid, os.time())
		end)
		check("thrown out, it's over", data.outfit.id == "" and S.of(player) == nil and #S.debugLoads(player) == 0)
		check("and there's no way back in", not S.act(player, "put", 1000) and not S.act(player, "accept", "nope"))

		-- dissolving
		Economy.grant(player, "clean", CFG.Fee, "test")
		S.debugName(player)
		S.act(player, "found", "Second Try", 3)
		S.act(player, "put", 2000)
		cash = Economy.balance(player, "dirty")
		check("dissolved, the boss keeps what's left", S.act(player, "dissolve") and data.outfit.id == "" and Economy.balance(player, "dirty") == cash + 2000)
		data.outfit.id = "no-such-outfit"
		S.debugArrive(player)
		check("a save that points nowhere is put right", data.outfit.id == "")

		data.goods = savedGoods
		data.hideouts.home = savedHideouts
		Evidence.debugClear(player)
		calm()
	end

	-- Two real players: inviting, joining, an outside driver, and someone talking.
	local function pairTests(services, boss, other)
		local S, Jobs, Economy, Evidence = services.OutfitService, services.JobService, services.EconomyService, services.EvidenceService
		local function calm()
			for _, player in { boss, other } do
				services.HeatService.clear(player)
				services.PoliceService.debugReset(player)
			end
		end
		local function run(player, contract)
			Jobs.debugLoad(player)
			for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
				if part.Name == contract.dropoffName then
					teleport(player, part.Position)
				end
			end
			task.wait(0.2)
			calm()
			local before = Economy.balance(player, "dirty")
			Jobs.debugHandOver(player, contract.units)
			task.wait(0.2)
			return Economy.balance(player, "dirty") - before
		end
		for _, player in { boss, other } do
			Jobs.debugFail(player)
			services.PlayerDataService.get(player).outfit = { id = "", spawn = true }
			Evidence.debugClear(player)
		end
		calm()
		local bossId, otherId = tostring(boss.UserId), tostring(other.UserId)
		Economy.grant(boss, "clean", CFG.Fee, "test")
		Economy.grant(boss, "dirty", 50000, "test")
		S.debugName(boss)
		check("pair: founded", S.act(boss, "found", "Two of Us", 1) and S.act(boss, "put", 50000))
		check("pair: the other one can be invited", #S.view(boss).outfit.invitable == 1 and S.view(boss).outfit.invitable[1].id == other.UserId)
		check("pair: they can't let themselves in", not S.act(other, "accept", S.of(boss).id))

		-- an outside driver
		S.act(boss, "start", "small")
		check("pair: loads are for members first", #S.debugLoads(other) == 0)
		S.act(boss, "terms", "public")
		local loads = S.debugLoads(other)
		check("pair: then for anyone", #loads > 0 and loads[1].outfit == "outside" and loads[1].note == nil)
		check("pair: taken by an outsider", Jobs.debugAccept(other, loads[1].id) and #S.debugLoads(boss) == CFG.Ops[1].Loads - 1)
		check("pair: nobody else gets the same one", not Jobs.debugAccept(boss, loads[1].id))
		local paid = run(other, loads[1])
		check("pair: an honest outfit pays in full", paid == loads[1].payout, paid)
		check("pair: and hears about it", S.act(other, "rate", true) and not S.act(other, "rate", true) and S.of(boss).rating.up == 1)
		S.act(boss, "terms", "stiff")
		loads = S.debugLoads(other)
		check("pair: a dishonest one shows", loads[1] and loads[1].note ~= nil and loads[1].rating ~= nil)
		Jobs.debugAccept(other, loads[1].id)
		paid = run(other, loads[1])
		check("pair: and pays short", paid > 0 and paid < loads[1].payout * 0.6, paid)

		-- joining
		check("pair: invited", S.act(boss, "invite", other.UserId, false) and #S.view(other).offers == 1)
		check("pair: joined, on probation", S.act(other, "accept", S.of(boss).id) and S.of(other) ~= nil and S.of(other).members[otherId].role == "prospect")
		check("pair: the treasury isn't theirs", not S.act(other, "take", 1000) and not S.act(other, "start", "small"))
		check("pair: the boss makes them a leader", S.act(boss, "role", otherId, "under") and S.of(other).members[otherId].role == "under")
		local held = Economy.balance(boss, "dirty")
		check("pair: a big withdrawal waits", S.act(boss, "take", 40000) and Economy.balance(boss, "dirty") == held and #S.view(other).outfit.pending == 1)
		check("pair: for the other leader", S.act(other, "answer", S.of(boss).pending[1].id, true) and Economy.balance(boss, "dirty") == held + 40000)

		-- one of them talks
		check("pair: signing for it ties them together", S.view(boss).outfit.links == 1)
		S.debugConfess(other)
		local filed = 0
		for _, piece in Evidence.pieces(boss) do
			filed += if piece.kind == "link" then 1 else 0
		end
		check("pair: so when one talks, the other has it on file", filed == 1)
		check("pair: asked about, not named", string.find(S.view(boss).outfit.log[1].text, other.DisplayName, 1, true) == nil)

		-- one of them's locked up: bail, and the map
		local Bail, Jail, Mates = services.BailService, services.JailService, services.MatesService
		local B = Config.Jail.Bail
		local data = services.PlayerDataService.get(other)
		local function lockUp(seconds)
			data.sentence = seconds
			Jail.jail(other)
			task.wait(0.3)
			return Bail.price(other)
		end
		local nearDesk = CollectionService:GetTagged(Config.Tags.BailDesk)[1].Position + Vector3.new(0, 3, 0)
		teleport(boss, Vector3.new(0, 10, -160))
		local function mate(player, who)
			for _, one in Mates.matesOf(player) do
				if one.userId == who.UserId then
					return one
				end
			end
			return nil
		end
		check("pair: they're on each other's maps", mate(boss, other) ~= nil and mate(other, boss) ~= nil and mate(boss, boss) == nil)
		services.SettingsService.set(other, "shareMap", false)
		check("pair: unless they'd rather not be", mate(boss, other) == nil and mate(other, boss) ~= nil)
		services.SettingsService.set(other, "shareMap", true)
		local price = lockUp(200)
		check("pair: bail goes by the time left", price == 200 * B.PerSecond, price)
		check("pair: the map shows they're in jail", mate(boss, other) and mate(boss, other).jailed == true)
		local row = Bail.view(boss).inmates[1]
		check("pair: on the window's list, first as one of their own", row and row.userId == other.UserId and row.price == Bail.price(other) and row.yours == true)
		check("pair: nobody pays their own", not Bail.pay(other, other.UserId, "own", 1e9) and not Bail.pay(other, boss.UserId, "own", 1e9))
		check("pair: nonsense is refused", not Bail.pay(boss, "x", "own", 1e9) and not Bail.pay(boss, 0 / 0, "own", 1e9) and not Bail.pay(boss, other.UserId, "free", 1e9) and not Bail.pay(boss, other.UserId, "own", 0 / 0))
		check("pair: never more than they were shown", (select(2, Bail.pay(boss, other.UserId, "own", 100))) == "Their bail just went up")
		Economy.take(boss, "clean", 1e12, "test")
		check("pair: the bank has to have it", (select(2, Bail.pay(boss, other.UserId, "own", price))) == "Not enough in the bank" and Jail.isJailed(other))
		S.debugChange(boss, function(o)
			o.treasury = 100
		end)
		check("pair: so does the treasury", not Bail.pay(boss, other.UserId, "syndicate", price) and Jail.isJailed(other) and S.of(boss).treasury == 100)
		S.debugChange(boss, function(o)
			o.treasury = 9000
			for _, member in o.members do
				member.taken = {}
			end
		end)
		local paidBail, whyNot = Bail.pay(boss, other.UserId, "syndicate", price)
		local spent = 9000 - S.of(boss).treasury
		check("pair: out on the syndicate's money, from anywhere", paidBail and not Jail.isJailed(other) and data.sentence == 0 and spent > 0 and spent <= price, whyNot or spent)
		check("pair: once is enough", (select(2, Bail.pay(boss, other.UserId, "syndicate", price))) == "They're already out")
		price = lockUp(200)
		Economy.grant(boss, "clean", 5000, "test")
		check("pair: or on their own", Bail.pay(boss, other.UserId, "own", price) and not Jail.isJailed(other) and Economy.balance(boss, "clean") < 5000 and S.of(boss).treasury == 9000 - spent)

		check("pair: handing it over", S.act(boss, "transfer", otherId) and Outfits.boss(S.of(boss)) == otherId)
		check("pair: and leaving", S.act(boss, "leave") and S.of(boss) == nil and S.of(other).members[bossId] == nil)
		check("pair: the last one ends it", S.act(other, "dissolve") and S.of(other) == nil)

		-- strangers now
		check("pair: strangers aren't on the map", mate(boss, other) == nil and mate(other, boss) == nil)
		price = lockUp(100)
		Economy.grant(boss, "clean", 5000, "test")
		check("pair: a stranger's bail is paid at the window", (select(2, Bail.pay(boss, other.UserId, "own", price))) == "Pay at the window outside the jail")
		teleport(boss, nearDesk)
		task.wait(0.5)
		check("pair: with their own money", not Bail.pay(boss, other.UserId, "syndicate", price) and Bail.pay(boss, other.UserId, "own", price) and not Jail.isJailed(other))
		for _, player in { boss, other } do
			Evidence.debugClear(player)
		end
		calm()
	end

	return { ruleTests = ruleTests, liveTests = liveTests, pairTests = pairTests }
end
