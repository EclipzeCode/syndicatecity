-- Tests for prices on heads, turf, convoys and the arena (PriceService, TurfService, ConvoyService,
-- ArenaService). ruleTests are pure, liveTests need one player, pairTests two.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local PvpRules = require(ServerScriptService.Server.Combat.PvpRules)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local PRICE, TURF, CONVOY, ARENA = Config.Pvp.Price, Config.Pvp.Turf, Config.Pvp.Convoy, Config.Pvp.Arena

	local function ruleTests()
		check("a price starts small", PvpRules.price(0) == PRICE.First)
		check("goes up", PvpRules.price(PRICE.First) == PRICE.First + PRICE.More)
		check("and stops somewhere", PvpRules.price(PRICE.Max) == PRICE.Max and PvpRules.price(PRICE.Max - 1) == PRICE.Max)
		check("cargo comes before a price, and a price before being wanted", PvpRules.fair(true, true, true, true) == "cargo" and PvpRules.fair(false, true, true, true) == "marked")
		local scores = { holder = 0, rival = 0 }
		PvpRules.ring(1, 1, scores)
		check("a contested ring scores for nobody", scores.holder == 0 and scores.rival == 0)
		PvpRules.ring(0, 0, scores)
		check("nor does an empty one", scores.holder == 0 and scores.rival == 0)
		PvpRules.ring(1, 2, scores)
		PvpRules.ring(2, 0, scores)
		check("more people in it scores", scores.holder == 1 and scores.rival == 1)
		check("a draw is held", PvpRules.settled(scores, true) == "holder" and PvpRules.settled(scores, false) == nil)
		check("whoever's ahead when time's up has it", PvpRules.settled({ holder = 3, rival = 4 }, true) == "rival")
		check("or whoever gets there first", PvpRules.settled({ holder = 0, rival = TURF.Score }, false) == "rival" and PvpRules.settled({ holder = TURF.Score, rival = 0 }, false) == "holder")
		check("a fight can be won in time", TURF.FightSeconds > TURF.Score * 2)
		check("there are six districts", #TURF.Districts == 6)
		for item in ARENA.Loadout do
			local found = false
			for _, weapon in Weapons.List do
				found = found or weapon.Item == item
			end
			check(`the arena's {item} is a real weapon`, found)
		end
	end

	local function ideaTests()
		local Ideas = require(ReplicatedStorage.Shared.Ideas)
		local function state(over): any
			local s = { rank = "courier", streetRep = 0, contracts = 1, dirtyCash = 0, cleanCash = 0, others = 0, pot = 0, outfit = false, convoy = false, hunts = {} }
			for key, value in over do
				s[key] = value
			end
			return s
		end
		local function has(list, id)
			for i, idea in list do
				if idea.id == id then
					return i
				end
			end
			return nil
		end
		local new = Ideas.list(state({}))
		check("there's always something to do", #new >= 2 and (has(new, "job") or has(new, "rank")) ~= nil)
		check("couriers aren't sent after trouble", not has(new, "risky") and not has(new, "arena"))
		check("a lot of cash comes first", Ideas.list(state({ rank = "hauler", streetRep = 200, dirtyCash = 9000, pot = 900 }))[1].id == "bank")
		local hunting = Ideas.list(state({ rank = "hauler", streetRep = 200, hunts = { { id = "x", name = "The Rooks", amount = 1500, kind = "convoy" } } }))
		check("somebody to go after comes before the rest", hunting[1].id == "x" and hunting[1].hunt == "x")
		check("only what they can afford", has(Ideas.list(state({ rank = "hauler", streetRep = 200, cleanCash = 7999, car = { name = "van", price = 8000, shop = "X" } })), "car") == nil)
		check("and then it's suggested", has(Ideas.list(state({ rank = "hauler", streetRep = 200, cleanCash = 8000, car = { name = "van", price = 8000, shop = "X" } })), "car") ~= nil)
		check("friends only when there are any", has(Ideas.list(state({ others = 2 })), "partner") ~= nil and not has(new, "partner"))
		local top = Ideas.list(state({ rank = "kingpin", streetRep = 5000, contracts = 400, others = 4, cleanCash = 1e6 }))
		check("even at the top", #top == 5)
		for _, idea in top do
			check(`"{idea.title}" goes somewhere`, idea.app ~= nil or idea.place ~= nil or idea.hunt ~= nil)
		end
	end

	local function setUp(services, player)
		services.GuideService.skip(player)
		services.HeatService.clear(player)
		services.PoliceService.debugReset(player)
		services.PvpService.debugReset(player)
		services.PriceService.debugClear(player)
		services.JobService.debugFail(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = humanoid.MaxHealth
			humanoid.WalkSpeed = Config.Movement.WalkSpeed
		end
	end
	local function setOutfit(services, player, name)
		services.PlayerDataService.get(player).outfit = { id = "", spawn = true }
		player:SetAttribute("Outfit", nil)
		if name then
			services.EconomyService.grant(player, "clean", Config.Outfits.Fee, "test")
			services.OutfitService.debugName(player)
			return services.OutfitService.act(player, "found", name, 2)
		end
		return true
	end

	-- The crew nobody plays: their turf, their van, and a new player's first chase.
	local function rookTests(services, player)
		local Turf, Rooks, Jobs, Combat = services.TurfService, services.RookService, services.JobService, services.CombatService
		local data = services.PlayerDataService.get(player)
		local savedOutfit, savedRank, savedRep = data.outfit, data.rank, data.streetRep
		setUp(services, player)
		services.ProgressionService.debugSet(player, 400, "captain")
		Rooks.debugPause(true)
		Turf.debugReset()
		setOutfit(services, player, "Rook Testers")
		Turf.debugRooks("Docks")
		Turf.debugEarn(player, "Docks", TURF.Need)
		local docks = Turf.debugDistrict("Docks")
		check("the Rooks don't give turf up for nothing", docks.fight ~= nil and docks.fight.crew ~= nil)
		if docks.fight then
			local function fighters()
				local count, list = 0, {}
				for _, fighter in docks.fight and docks.fight.crew.fighters or {} do
					if fighter.alive then
						count += 1
						table.insert(list, fighter)
					end
				end
				return count, list
			end
			teleport(player, docks.spot + Vector3.new(4, 4, 0))
			Turf.debugStep(docks.fight.endsAt + 1)
			local now = workspace:GetServerTimeNow()
			Turf.debugStep(now)
			local count, list = fighters()
			check("two of them turn up for one player", count == Config.Rooks.Turf.Crew, count)
			task.wait(1.5)
			for _, fighter in list do
				local ground = workspace:Raycast(fighter.ground.Position + Vector3.new(0, 1, 0), Vector3.new(0, -4, 0))
				check("standing on the ground", ground ~= nil, fighter.ground.Position)
				check("and holding the ring", ((fighter.ground.Position - docks.spot) * Vector3.new(1, 0, 1)).Magnitude <= TURF.Radius)
			end
			check("which counts for them", docks.fight.scores.holder > 0, docks.fight.scores.holder)
			for _ = 1, 4 do
				local _, left = fighters()
				for _, fighter in left do
					fighter.humanoid:TakeDamage(1000)
				end
				task.wait(0.3)
			end
			check("they can be knocked out", fighters() == 0)
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			humanoid.Health = humanoid.MaxHealth
			for _ = 1, TURF.Score + 2 do
				if docks.fight then
					docks.fight.crew.nextAt = math.huge
					Turf.debugStep(now)
				end
			end
			check("then the ring's worth holding", docks.fight == nil and docks.holder ~= nil and docks.holder.name == "Rook Testers", docks.holder and docks.holder.name)
			setUp(services, player)
			Turf.debugRooks(nil)
			check("they come back for it", docks.fight ~= nil and docks.fight.rival.name == Config.Rooks.Name)
		end
		Turf.debugReset()
		check("and nobody's left standing about", workspace:FindFirstChild("Rook") == nil)

		-- the van
		setUp(services, player)
		local run = nil
		for _ = 1, 6 do
			run = run or Rooks.debugStart("ridgeback", "escort")
			if not run then
				task.wait(1)
			end
		end
		check("their van sets out", run ~= nil)
		if run then
			check("and is heard about", services.HuntService.get("convoy:crew") ~= nil and #services.HuntService.known(player) == 1)
			local from = run.car:GetPivot().Position
			task.wait(8)
			check("it drives", (run.car:GetPivot().Position - from).Magnitude > 60, (run.car:GetPivot().Position - from).Magnitude)
			local view = services.HuntService.get("convoy:crew")
			check("it says whose it is, and what they're driving", view ~= nil and view.view.name == "Ridgeback Outfit" and view.view.ride == "van" and view.view.escort == true)
			check("the second car keeps up", (run.escort.car:GetPivot().Position - run.car:GetPivot().Position).Magnitude < 140, (run.escort.car:GetPivot().Position - run.car:GetPivot().Position).Magnitude)
			for _ = 1, run.ride.Health do
				Combat.debugCarHit(run.car, player)
			end
			check("shooting it up stops it", waitFor(6, function()
				return run.stopped and #run.crew == run.ride.Crew + run.ride.Escort.Crew and run.prompt ~= nil
			end))
			local at = run.car:GetPivot()
			teleport(player, (at * CFrame.new(0, 2, 18)).Position)
			for _, fighter in run.crew do
				fighter.humanoid:TakeDamage(1000)
			end
			task.wait(0.4)
			check("a wreck, with nobody left to guard it", run.car:GetAttribute("ShotDamage") == 1 and run.car:GetAttribute("BrokenDown") == true and services.HuntService.get("convoy:crew").view.left == 0)
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			humanoid.Health = humanoid.MaxHealth
			for _, old in services.VehicleService.getPlayerVehicles(player) do
				old:Destroy()
			end
			local ok, why = Jobs.startStolen(player, run.pay)
			check("nowhere to put it without a car", not ok and why ~= nil, why)
			services.VehicleService.debugGive(player, "Sedan", at * CFrame.new(0, 3, 34))
			task.wait(0.5)
			ok, why = Jobs.startStolen(player, run.pay)
			local contract = Jobs.debugActive(player)
			check("with one, the load's a job", ok and contract ~= nil and contract.stolen and contract.payout == run.pay and player:GetAttribute("HasCargo") == true, why)
			check("no second one on top", not Jobs.startStolen(player, 100))
			Jobs.debugFail(player)
			Rooks.debugEnd()
			-- somebody else each time, and the second car can be dealt with first
			local names, last, same = {}, nil, 0
			for _ = 1, 6 do
				local other = Rooks.debugStart()
				if other then
					names[other.who.Id] = true
					same += if other.who.Id == last then 1 else 0
					last = other.who.Id
				end
			end
			local kinds = 0
			for _ in names do
				kinds += 1
			end
			check("it isn't always the same crew", kinds >= 2 and same == 0, kinds)
			local guarded = Rooks.debugStart("marlow", "escort")
			if guarded then
				for _ = 1, guarded.ride.Escort.Health do
					Combat.debugCarHit(guarded.escort.car, player)
				end
				check("the second car can be shot out of it", guarded.escort.out and not guarded.stopped)
				Rooks.debugStop()
				check("which leaves fewer to fight", waitFor(6, function()
					return #guarded.crew == guarded.ride.Crew
				end))
			end
			Rooks.debugEnd()
		end

		-- the chase in the first job
		setUp(services, player)
		services.GuideService.debugRestart(player)
		local starter = Jobs.debugStarter(player)
		check("the first job's there", starter ~= nil)
		if starter then
			Jobs.debugAccept(player, starter.id)
			local pickup
			for _, part in CollectionService:GetTagged(Config.Tags.Pickup) do
				pickup = if part.Name == starter.pickupName then part else pickup
			end
			teleport(player, pickup.Position)
			local car = services.VehicleService.debugGive(player, "Sedan", CFrame.new(pickup.Position + Vector3.new(0, 4, 14)))
			Jobs.debugLoad(player)
			task.wait(0.5)
			car:FindFirstChild("DriverSeat"):Sit(player.Character:FindFirstChildOfClass("Humanoid"))
			task.wait(1)
			check("no chase before they're on the road", services.RetaliationService.debugSquad(player) == nil)
			car:PivotTo(car:GetPivot() + Vector3.new(0, 2, Config.Guide.ChaseAfter + 30))
			check("then a car comes after them", waitFor(12, function()
				return services.RetaliationService.debugSquad(player) ~= nil
			end))
			local before = services.EconomyService.balance(player, "dirty")
			services.RetaliationService.debugCatch(player)
			check("getting away pays nothing if they didn't", services.EconomyService.balance(player, "dirty") == before)
			check("and the cargo's safe either way", player:GetAttribute("HasCargo") == true)
		end
		setUp(services, player)
		data.outfit = savedOutfit
		player:SetAttribute("Outfit", nil)
		services.ProgressionService.debugSet(player, savedRep, savedRank)
	end

	local function liveTests(services, player)
		local Price, Turf, Arena, Rivals, Pvp = services.PriceService, services.TurfService, services.ArenaService, services.RivalsService, services.PvpService
		local data = services.PlayerDataService.get(player)
		local savedOutfit = data.outfit
		setUp(services, player)
		setOutfit(services, player, nil)
		Turf.debugReset()
		check("nobody to hunt them, no price", not Price.raise(player, "Test.") and player:GetAttribute("Price") == nil)
		for _, def in TURF.Districts do
			local district = Turf.debugDistrict(def.Id)
			check(`{def.Name} has a spot to fight at`, district.spot.Magnitude > 1, def.Spot)
			check(`{def.Name}'s spot isn't a safe place`, not Pvp.isSafe(district.spot))
			check(`{def.Name} is on the map if it should be`, (district.center ~= nil) == def.Map)
		end
		local view = Rivals.view(player)
		check("the app shows every district and two sizes of match", #view.turf == #TURF.Districts and #view.arena.modes == 2)
		check("no convoys without a syndicate", not view.convoy.can and view.convoy.why ~= nil, view.convoy.why)
		local ok, why = Rivals.act(player, "nonsense")
		check("nonsense does nothing", not ok and why ~= nil)

		-- turf nobody holds
		check("a syndicate for it", setOutfit(services, player, "Turf Testers"))
		Turf.debugEarn(player, "Docks", TURF.Need - 1)
		check("nearly there", Turf.debugDistrict("Docks").holder == nil and Turf.view(player)[2].points == TURF.Need - 1)
		Turf.debugEarn(player, "Docks", 1)
		check("free turf goes to whoever earns it", Turf.debugDistrict("Docks").holder ~= nil and Turf.view(player)[2].mine)

		-- a delivery there pays more
		local Jobs, Economy = services.JobService, services.EconomyService
		local contract = Jobs.debugBoardWithTerms("disclosed")
		if contract then
			for _, def in TURF.Districts do
				local d = Turf.debugDistrict(def.Id)
				d.holder = Turf.debugDistrict("Docks").holder
			end
			Jobs.debugAccept(player, contract.id)
			Jobs.debugSetTrait(player, nil)
			Jobs.debugSetScam(player, false)
			Jobs.debugLoad(player)
			for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
				if part.Name == contract.dropoffName then
					teleport(player, part.Position)
				end
			end
			task.wait(0.3)
			services.HeatService.clear(player)
			local before = Economy.balance(player, "dirty")
			Jobs.debugHandOver(player, 999)
			waitFor(4, function()
				return Economy.balance(player, "dirty") - before > contract.payout
			end)
			local got = Economy.balance(player, "dirty") - before
			check("jobs on your turf pay a tenth more", math.abs(got - contract.payout * (1 + TURF.PayShare)) <= 10, `{got} for {contract.payout}`)
		else
			check("a job to try it with", false)
		end
		check("alone, a convoy has to wait", not services.ConvoyService.mayStart(player))

		-- the arena's door
		setUp(services, player)
		services.HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
		check("not while wanted", not Arena.join(player, "duel"))
		services.HeatService.clear(player)
		check("anyone else can wait for a match", Arena.join(player, "duel") and Arena.view(player).modes[1].queued)
		check("in one line at a time", Arena.join(player, "teams") and not Arena.view(player).modes[1].queued and Arena.view(player).modes[2].queued)
		check("and give up", Arena.leave(player) and not Arena.view(player).modes[2].queued)
		check("there are rooms", workspace:FindFirstChild("Arena") ~= nil and #workspace.Arena:GetChildren() == ARENA.Rooms)
		local room = Arena.debugRoom()
		for side = 1, 2 do
			for _, at in room.starts[side] do
				local params = OverlapParams.new()
				check("nothing's in the way of a start", #workspace:GetPartBoundsInBox(at, Vector3.new(3, 5, 3), params) == 0)
				check("which has a floor", workspace:Raycast(at.Position, Vector3.new(0, -6, 0)) ~= nil)
			end
		end
		for _, at in room.booth do
			check("so does the booth", workspace:Raycast(at.Position, Vector3.new(0, -6, 0)) ~= nil and #workspace:GetPartBoundsInBox(at, Vector3.new(3, 5, 3)) == 0)
		end
		Turf.debugReset()
		data.outfit = savedOutfit
		player:SetAttribute("Outfit", nil)
	end

	local function pairTests(services, one, two)
		local Price, Turf, Arena, Convoy = services.PriceService, services.TurfService, services.ArenaService, services.ConvoyService
		local Pvp, Combat, Jobs, Economy, Progression = services.PvpService, services.CombatService, services.JobService, services.EconomyService, services.ProgressionService
		services.PartnerService.debugReset()
		Turf.debugReset()
		for _, player in { one, two } do
			setUp(services, player)
			setOutfit(services, player, nil)
			Progression.debugSet(player, 400, "captain")
		end
		local field = Vector3.new(700, 0, 1250)
		local function apart()
			teleport(one, field)
			teleport(two, field + Vector3.new(14, 0, 0))
			task.wait(0.4)
			Pvp.debugReset(one)
			Pvp.debugReset(two)
		end
		local function health(player)
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			return if humanoid then humanoid.Health else 0
		end
		local pistol = Weapons.get("Pistol")

		-- a price: put on, outlasted, collected
		apart()
		check("pair: nobody's a target yet", not Pvp.canHurt(two, one))
		check("pair: a price goes on", Price.raise(one, "Test.") and one:GetAttribute("Price") == PRICE.First)
		check("pair: which makes them one", Pvp.canHurt(two, one) and Pvp.fair(one) == "marked")
		local hunt = services.HuntService.get(`price:{one.UserId}`)
		check("pair: the other one hears", hunt ~= nil and hunt.told[two] == true and hunt.told[one] == nil)
		local at = one.Character:GetPivot().Position
		check("pair: only roughly where", hunt ~= nil and (hunt.view.position - at).Magnitude <= PRICE.AreaRadius + 1)
		check("pair: it goes up", Price.raise(one, "Test.") and one:GetAttribute("Price") == PRICE.First + PRICE.More)
		local before = Economy.balance(one, "dirty")
		Price.debugStep(PRICE.Seconds + 1)
		check("pair: outlasting it pays half", Economy.balance(one, "dirty") - before == math.floor((PRICE.First + PRICE.More) * PRICE.SurviveShare), Economy.balance(one, "dirty") - before)
		check("pair: and it's gone", one:GetAttribute("Price") == nil and services.HuntService.get(`price:{one.UserId}`) == nil)
		Price.raise(one, "Test.")
		for _, spawn in workspace:GetDescendants() do
			if spawn:IsA("SpawnLocation") then
				teleport(one, spawn.Position + Vector3.new(0, 4, 0))
				break
			end
		end
		task.wait(0.4)
		local left = Price.of(one).left
		Price.debugStep(20)
		check("pair: the clock stops at the motel", Price.of(one).left == left, left - Price.of(one).left)
		apart()
		before = Economy.balance(two, "dirty")
		Economy.take(one, "dirty", Economy.balance(one, "dirty"), "test")
		for _ = 1, 12 do
			if health(one) > 0 then
				Pvp.hurt(two, one, 20, pistol)
			end
		end
		task.wait(0.6)
		check("pair: whoever knocks them out collects", Economy.balance(two, "dirty") - before == PRICE.First, Economy.balance(two, "dirty") - before)
		check("pair: once", one:GetAttribute("Price") == nil)
		waitFor(12, function()
			return health(one) > 0
		end)
		task.wait(1)

		-- the arena
		for _, player in { one, two } do
			setUp(services, player)
		end
		apart()
		services.PlayerDataService.get(one).inventory = { smoke = 2 }
		Combat.refreshGear(one)
		local was = two.Character:GetPivot().Position
		check("pair: both in line", Arena.join(one, "duel") and Arena.join(two, "duel"))
		check("pair: a match starts", waitFor(5, function()
			return one:GetAttribute("Arena") ~= nil and one:GetAttribute("Arena") == two:GetAttribute("Arena")
		end))
		task.wait(1)
		local room = workspace.Arena
		check("pair: up in the room", one.Character:GetPivot().Position.Y > ARENA.Height - 10 and room ~= nil)
		check("pair: nobody can be hurt before it starts", not Pvp.canHurt(one, two))
		waitFor(ARENA.CountSeconds + 3, function()
			return Pvp.canHurt(one, two)
		end)
		check("pair: then they can, with nothing on them", Pvp.canHurt(one, two) and Pvp.canHurt(two, one))
		local function has(player, id)
			return player.Backpack:FindFirstChild(id) ~= nil or player.Character:FindFirstChild(id) ~= nil
		end
		check("pair: with the same gear", has(one, "Shotgun") and has(two, "Shotgun") and has(one, "Rifle") and has(two, "Rifle"))
		check("pair: and none of their own", not has(one, "Smoke"))
		local cash = Economy.balance(two, "dirty")
		for round = 1, ARENA.WinRounds do
			waitFor(ARENA.CountSeconds + ARENA.BreakSeconds + 4, function()
				return Pvp.canHurt(one, two)
			end)
			for _ = 1, 8 do
				Pvp.hurt(one, two, 20, pistol)
			end
			check(`pair: round {round}: nobody's really knocked out`, health(two) > 0)
			task.wait(0.4)
		end
		check("pair: the match ends", waitFor(ARENA.BreakSeconds * 3 + 3, function()
			return one:GetAttribute("Arena") == nil and two:GetAttribute("Arena") == nil
		end))
		task.wait(1)
		check("pair: back where they were", (two.Character:GetPivot().Position - was).Magnitude < 12, two.Character:GetPivot().Position)
		check("pair: having lost nothing", Economy.balance(two, "dirty") == cash and health(two) > 0)
		check("pair: with their own gear", has(one, "Smoke") and not has(one, "Shotgun"))
		check("pair: and able to move", not two.Character.HumanoidRootPart.Anchored)
		check("pair: no heat from it", not services.HeatService.isWanted(one))
		local state = services.PlayerDataService.get(one).feats
		check("pair: a win counts", (state.progress.arena or 0) >= 1 or state.done.arena ~= nil)
		-- walking out
		task.wait(0.5)
		apart()
		Arena.debugStart("duel", { one, two }, 0.3)
		task.wait(1)
		Arena.leave(one)
		check("pair: leaving gives it to the other", one:GetAttribute("Arena") == nil and waitFor(8, function()
			return two:GetAttribute("Arena") == nil
		end))
		services.PlayerDataService.get(one).inventory = {}

		-- turf: a district taken from its holder
		for _, player in { one, two } do
			setUp(services, player)
		end
		check("pair: two syndicates", setOutfit(services, one, "The Holders") and setOutfit(services, two, "The Rivals"))
		Turf.debugEarn(one, "Country", TURF.Need)
		Turf.debugEarn(two, "Country", TURF.Need)
		local district = Turf.debugDistrict("Country")
		check("pair: held turf has to be fought for", district.fight ~= nil and district.holder.name == "The Holders")
		if district.fight then
			local spot = district.spot + Vector3.new(0, 4, 0)
			teleport(one, spot + Vector3.new(8, 0, 0))
			teleport(two, spot - Vector3.new(8, 0, 0))
			task.wait(0.5)
			Pvp.debugReset(one)
			Pvp.debugReset(two)
			check("pair: not before it starts", not Pvp.canHurt(one, two))
			Turf.debugStep(district.fight.endsAt + 1)
			check("pair: in the ring, they can fight", district.fight.stage == "fight" and Pvp.canHurt(one, two) and Pvp.canHurt(two, one))
			teleport(one, field)
			task.wait(0.4)
			check("pair: not from outside it", not Pvp.canHurt(one, two) and not Pvp.canHurt(two, one))
			local now = workspace:GetServerTimeNow()
			for _ = 1, TURF.Score do
				if district.fight then
					Turf.debugStep(now)
				end
			end
			check("pair: holding it takes it", district.fight == nil and district.holder.name == "The Rivals", district.holder.name)
		end
		Turf.debugReset()

		-- a convoy: both in one syndicate
		setOutfit(services, two, nil)
		local S = services.OutfitService
		S.debugChange(one, function(outfit)
			outfit.members[tostring(two.UserId)] = table.clone(outfit.members[tostring(one.UserId)])
			outfit.members[tostring(two.UserId)].role = "prospect"
		end)
		services.PlayerDataService.get(two).outfit = { id = S.of(one).id, spawn = true }
		for _, player in { one, two } do
			setUp(services, player)
		end
		Convoy.debugReady(one)
		check("pair: a prospect can't start one", not Convoy.mayStart(two))
		local ok, why = Convoy.start(one)
		check("pair: a boss can", ok, why)
		local contract = Jobs.debugActive(one)
		check("pair: it's a big risky van load", contract ~= nil and contract.convoy and contract.highRisk and contract.kind == "van")
		check("pair: one at a time", not Convoy.mayStart(one))
		if contract then
			for _, part in CollectionService:GetTagged(Config.Tags.Pickup) do
				if part.Name == contract.pickupName then
					teleport(one, part.Position)
					services.VehicleService.debugGive(one, "Van", CFrame.new(part.Position + Vector3.new(0, 4, 16)))
				end
			end
			task.wait(0.6)
			Jobs.debugLoad(one)
			check("pair: loaded into a van", waitFor(10, function()
				return one:GetAttribute("CargoInBoot") == true
			end))
			local told = services.HuntService.get(`convoy:{S.of(one).id}`)
			check("pair: everyone else is told", told ~= nil and told.view.position ~= nil)
			check("pair: not their own side", told ~= nil and not told.told[two])
			for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
				if part.Name == contract.dropoffName then
					teleport(one, part.Position)
					teleport(two, part.Position + Vector3.new(6, 3, 6))
				end
			end
			task.wait(0.4)
			services.HeatService.clear(one)
			before = Economy.balance(two, "dirty")
			Jobs.debugHandOver(one, 999)
			waitFor(5, function()
				return Economy.balance(two, "dirty") > before
			end)
			local share = math.round(contract.payout * CONVOY.EscortShare / 10) * 10
			check("pair: the escort's paid", math.abs(Economy.balance(two, "dirty") - before - share) <= 10, `{Economy.balance(two, "dirty") - before} of {share}`)
			check("pair: and it's over", Convoy.of(one) == nil and services.HuntService.get(`convoy:{S.of(one).id}`) == nil)
			check("pair: not again straight away", not Convoy.mayStart(one))
		end
		for _, player in { one, two } do
			setUp(services, player)
			setOutfit(services, player, nil)
		end
	end

	return { ruleTests = ruleTests, liveTests = liveTests, pairTests = pairTests, ideaTests = ideaTests, rookTests = rookTests }
end
