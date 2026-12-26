-- Tests for front businesses, the inside of a syndicate's headquarters and car parts with a tradeoff.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local VehicleStats = require(ReplicatedStorage.Shared.VehicleStats)
local Fronts = require(ServerScriptService.Server.Jobs.Fronts)
local Outfits = require(ServerScriptService.Server.Jobs.Outfits)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Fronts
	local HQ = Config.Outfits.HQ
	local T = 1e9

	local function ruleTests()
		local f = Fronts.new()
		check("no business does nothing", Fronts.run(f, 60, T) == 0)
		f.kind = "wash"
		f.till = 100000
		local per = Fronts.perMinute(f)
		local clean, audited = Fronts.run(f, 60, T)
		check("a front cleans a minute's worth, less its cut", f.till == 100000 - per and clean == math.floor(per * (1 - CFG.Paces.steady.Cut)) and not audited, clean)
		check("steady never gets noticed", f.notice == 0)
		check("customers pay too", f.takings > 0)
		Fronts.run(f, 1e6, T)
		check("takings stop piling up, and the till can't go under", f.till == 0 and f.takings <= Fronts.takingsPerMinute(f) * CFG.TakingsMinutes)
		local plain = Fronts.perMinute(f)
		for _, thing in CFG.Decor do
			f.decor[thing.Id] = true
		end
		local dressed = Fronts.perMinute(f)
		f.decor[CFG.Decor[1].Id] = false
		check("looking good brings people in, put away it doesn't", dressed > plain and Fronts.perMinute(f) < dressed)
		f.pace = "hard"
		f.till = 1e8
		local n, shut, lost, seconds = 0, false, 0, 0
		repeat
			n += 1
			seconds += 60
			_, shut, lost = Fronts.run(f, 60, T)
		until shut or n > 10000
		check("flat out, the tax inspector comes in the end", shut and lost > 0 and Fronts.isShut(f, T) and not Fronts.isShut(f, T + CFG.AuditSeconds) and n > 5, n)
		check("shut, nothing moves", Fronts.run(f, 60, T) == 0)
		local loot, time = Fronts.breakLoot(f), Fronts.breakSeconds(f)
		f.up.safe = true
		check("a safe's slower and holds on to more", Fronts.breakSeconds(f) > time and Fronts.breakLoot(f) <= loot and loot <= CFG.Break.Most)
		local ok = true
		for _, id in CFG.Order do
			f.kind = id
			ok = ok and Fronts.sellPrice(f) < Fronts.kind(id).Price + Fronts.upgradePrice(id, "safe")
		end
		check("nothing sells for more than it cost", ok)
		local apart = true
		for i, a in CFG.Lots do
			for j = i + 1, #CFG.Lots do
				apart = apart and (a.At - CFG.Lots[j].At).Magnitude > 60
			end
		end
		check("lots don't share ground", apart and #CFG.Lots == 10)

		-- headquarters
		local o = Outfits.new("t", "Test", 1, "1", T)
		check("nothing to add without one", not Outfits.upgradeHq(o, "1", "vault", T) and Outfits.slots(o) == 0)
		o.treasury = 1e6
		Outfits.buyHq(o, "1", "cabin", T)
		local slots, warning, before = Outfits.slots(o), Outfits.raidWarning(o), o.treasury
		check("the treasury adds to it once", Outfits.upgradeHq(o, "1", "vault", T) and o.treasury == before - Outfits.hqUpgrade("vault").Price and not Outfits.upgradeHq(o, "1", "vault", T))
		check("a bigger vault, a longer warning", Outfits.slots(o) == math.floor(slots * HQ.VaultRoom) and Outfits.upgradeHq(o, "1", "lookout", T) and Outfits.raidWarning(o) == warning * 2)
		o.members["2"] = { role = "member", joined = T, seen = T, loads = 0, taken = {} }
		check("that's for leaders, and only what's on the list", not Outfits.upgradeHq(o, "2", "garage", T) and not Outfits.upgradeHq(o, "1", "pool", T))
		o.members["2"] = nil
		local worth, had = Outfits.hqWorth(o), o.treasury
		check("sold, half of it all comes back", Outfits.ask(o, "1", "sellHq", nil, T, "sale") and o.treasury == had + worth and next(o.hqUp) == nil and worth > HQ.cabin.Price * HQ.SellShare)
		Outfits.tally(o, "loads", 50)
		local cups = {}
		for _, trophy in Outfits.trophies(o) do
			cups[trophy.id] = trophy
		end
		check("the trophies count up", cups.loads.tier == 2 and cups.loads.goal == 200 and cups.turf.tier == 0 and cups.members.have == 1)
		o.hqUp, o.stats = nil, nil
		Outfits.settle(o, T, Random.new(1))
		check("a syndicate from before all this still loads", o.hqUp and o.stats and #Outfits.trophies(o) == #HQ.Trophies)

		-- car parts
		local bad
		for _, slot in Config.Dealership.Slots do
			for _, id in slot.Parts do
				if id ~= "boost" and not Config.Dealership.Parts[id] then
					bad = `{slot.Id} {id}`
				end
			end
		end
		check("every slot's parts are real", bad == nil, bad)
		-- (each one that shares its place is better at something and worse at something else)
		local free
		for _, slot in Config.Dealership.Slots do
			for _, id in if slot.Id == "engine" or slot.Id == "suspension" then slot.Parts else {} do
				local up, down = false, false
				local plain = VehicleStats.of("Sedan", {})
				for i, stat in VehicleStats.of("Sedan", { [id] = true }) do
					up = up or stat.value > plain[i].value
					down = down or stat.value < plain[i].value
				end
				free = if up and down then free else id
			end
		end
		check("every engine and ride gives something up", free == nil, free)
		local swapped = VehicleStats.with({ race = true, boost = true }, "torque")
		check("one engine at a time, the old one kept", swapped.torque and swapped.race == false and swapped.boost)
	end

	local function liveTests(services, player)
		local S, Hq, Outfit = services.FrontService, services.HqService, services.OutfitService
		local Economy, Heat, Police, Vehicle = services.EconomyService, services.HeatService, services.PoliceService, services.VehicleService
		local data = services.PlayerDataService.get(player)
		local keep, hadOutfit = data.front, data.outfit
		local hadClean, hadDirty = Economy.balance(player, "clean"), Economy.balance(player, "dirty")
		Police.leaveAlone(player, true)
		Heat.clear(player)
		S.debugPause(true)
		S.debugSet(player, nil)

		local lots = S.debugLots()
		check("ten lots, all for lease", #lots == 10 and lots[1].built.door:FindFirstChild("Lease") ~= nil)
		local clean = Economy.balance(player, "clean")
		if clean > 0 then
			Economy.spend(player, "clean", clean, "test")
		end
		check("no money, no business", not S.act(player, "buy", "wash"))
		Economy.grant(player, "clean", 2000000, "test")
		check("bought, it's on a lot", S.act(player, "buy", "wash") and S.debugLot(player) ~= nil and Economy.balance(player, "clean") == 2000000 - CFG.Kinds.wash.Price)
		check("one each", not S.act(player, "buy", "diner"))
		local lot = S.debugLot(player)
		local door = lot.built.door
		check("its door is its owner's", door:GetAttribute("Owner") == tostring(player.UserId) and door:FindFirstChild("Manage") ~= nil and door:FindFirstChild("Break") ~= nil and CollectionService:HasTag(door, "FrontDoor"))
		Economy.grant(player, "dirty", 50000, "test")
		teleport(player, door.Position + Vector3.new(0, 300, 0))
		task.wait(0.1)
		check("cash goes in at the door", not S.act(player, "till", 20000))
		teleport(player, door.Position + door.CFrame.LookVector * 4)
		task.wait(0.3)
		local dirty = Economy.balance(player, "dirty")
		check("and there it does", S.act(player, "till", 20000) and data.front.till == 20000 and Economy.balance(player, "dirty") == dirty - 20000)
		check("odd amounts don't", not S.act(player, "till", 0 / 0) and not S.act(player, "till", -5000) and not S.act(player, "till", "all") and not S.act(player, "till", 1500.5))
		local bank = Economy.balance(player, "clean")
		S.debugStep(60)
		check("a minute cleans some", Economy.balance(player, "clean") > bank and data.front.till < 20000)
		data.front.takings = 500
		bank = Economy.balance(player, "clean")
		check("takings are picked up at the door", S.act(player, "collect") and Economy.balance(player, "clean") == bank + 500 and not S.act(player, "collect"))
		check("an upgrade, once", S.act(player, "upgrade", "doorman") and not S.act(player, "upgrade", "doorman") and not S.act(player, "upgrade", "moat"))
		bank = Economy.balance(player, "clean")
		local thing = CFG.Decor[1]
		check("something outside, put away and out again for nothing", S.act(player, "decor", thing.Id) and S.act(player, "decor", thing.Id) and data.front.decor[thing.Id] == false and S.act(player, "decor", thing.Id) and Economy.balance(player, "clean") == bank - thing.Price)
		check("painted and renamed", S.act(player, "paint", 4) and data.front.paint == 4 and S.act(player, "name") and data.front.name == 2 and not S.act(player, "paint", 99) and not S.act(player, "pace", "warp"))
		door = lot.built.door
		check("the building follows", door.Parent ~= nil and #workspace.Fronts:GetChildren() == 10)
		check("the app has it", (function()
			local view = S.view(player)
			return view.mine and view.mine.near and view.mine.where and view.mine.style == thing.Style
		end)())
		check("nobody breaks into their own", S.debugBreak(player, player) == false)

		-- The Rooks come round
		data.front.till = 100000
		check("The Rooks come for a cut", S.debugShake(player) and lot.trouble ~= nil and #lot.trouble.crew == CFG.Shakedown.Crew - 1)
		check("no selling or painting with them there", not S.act(player, "sell") and not S.act(player, "paint", 2))
		lot.trouble.endsAt = 0
		check("left alone, they take it", waitFor(5, function()
			return lot.trouble == nil
		end) and data.front.till < 100000 and data.front.till >= 100000 - CFG.Shakedown.Most, data.front.till)
		S.debugShake(player)
		local till = data.front.till
		for _, fighter in lot.trouble.crew do
			local humanoid = fighter.model and fighter.model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Health = 0
			end
			fighter.health = 0
		end
		local gone = waitFor(5, function()
			return lot.trouble == nil
		end)
		check("seen off, they get nothing", gone and data.front.till == till)
		if lot.trouble then
			lot.trouble.endsAt = 0
			task.wait(0.5)
		end
		data.front.till = 5000
		check("it won't sell with cash in the till", not S.act(player, "sell"))
		data.front.till = 0
		check("sold, the lot's free", S.act(player, "sell") and data.front.kind == "" and S.debugLot(player) == nil and lot.built.door:FindFirstChild("Lease") ~= nil)

		-- the headquarters
		local before = data.outfit.id
		if Outfit.of(player) then
			check("(already in a syndicate, so the headquarters wasn't tested)", false)
		else
			data.outfit = { id = "", spawn = true }
			Economy.grant(player, "clean", Config.Outfits.Fee, "test")
			Economy.grant(player, "dirty", 1000000, "test")
			Outfit.debugName(player)
			local founded, why = Outfit.act(player, "found", "Test House", 2)
			check("a syndicate to try it with", founded, why)
			Outfit.debugChange(player, function(o)
				o.treasury = 1000000
			end)
			check("no way in without one", not Hq.enter(player, "HQ"))
			-- (a stronghold first: its hall goes up on a lot of the syndicate's own)
			check("a stronghold's bought from the treasury", Outfit.act(player, "buyHq", "stronghold"))
			local fort = Outfit.hqDoor(player)
			local n = fort and tonumber(string.match(fort.Name, "^stronghold(%d+)$"))
			check("it has a lot of its own", n ~= nil, fort and fort.Name)
			if n then
				services.CompoundService.debugSettle()
				local lot = services.CompoundService.debugLot(n)
				check("with its hall, its flag and its name", lot.parts.Hall.Parent == lot.model and lot.parts.Flag.Parent == lot.model and lot.parts.House.Parent ~= lot.model and lot.sign.Text == string.upper(Outfit.of(player).name), lot.sign.Text)
				check("and nobody else's stash at the door", not lot.doors.compound.StashPut.Enabled)
				Outfit.act(player, "sellHq")
				services.CompoundService.debugSettle()
				check("sold, it's a house for sale again", lot.parts.House.Parent == lot.model and lot.parts.Hall.Parent ~= lot.model and lot.doors.compound.StashPut.Enabled)
			end
			Outfit.debugChange(player, function(o)
				o.treasury = 1000000
			end)
			Outfit.act(player, "buyHq", "warehouse")
			Hq.debugTick()
			local at = Outfit.hqDoor(player)
			check("members see the way in", at ~= nil and player:GetAttribute("HqDoor") == at.Name)
			teleport(player, at.Position + at.CFrame.LookVector * 4)
			task.wait(0.3)
			Heat.raiseTo(player, 100)
			local wanted = Heat.isWanted(player)
			check("not with the police watching", not wanted or not Hq.enter(player, at.Name))
			Heat.clear(player)
			local ok, reason = Hq.enter(player, at.Name)
			check("in they go", ok and Hq.isInside(player), reason)
			local room = Hq.debugRoom(player)
			local function deep()
				return player.Character:GetPivot().Position.Y
			end
			task.wait(1.5)
			check("and they stand on its floor", math.abs(deep() - room.base.Position.Y - 3) < 2.5, deep() - room.base.Position.Y)
			data.goods["watch:clean"] = 2
			check("the vault's in reach in there", Outfit.act(player, "store") and data.goods["watch:clean"] == nil)
			Outfit.act(player, "empty")
			for _, upgrade in HQ.Upgrades do
				check(`it gets a {string.lower(upgrade.Name)}`, Outfit.act(player, "upgradeHq", upgrade.Id))
			end
			Hq.debugTick()
			local new = Hq.debugRoom(player)
			check("the room shows it at once", new.looks ~= room.looks and new.room.model.Parent ~= nil and room.room.model.Parent == nil and new.base == room.base and new.room.kiosk ~= nil)
			check("the garage comes out on a lot", new.room.kiosk:FindFirstChild("Bay") ~= nil and new.room.kiosk.Bay.Position.Y > -50)
			local price = services.DealershipService.priceFor and services.DealershipService.priceFor(player, "race")
			check("the workshop's cheaper", typeof(price) ~= "number" or price < Config.Dealership.Parts.race.Price, price)
			Hq.debugLeave(player)
			task.wait(0.5)
			check("and out again at the door", not Hq.isInside(player) and (player.Character:GetPivot().Position - at.Position).Magnitude < 16)
			Hq.enter(player, at.Name)
			teleport(player, new.room.kiosk.Position + (new.base.Position - new.room.kiosk.Position).Unit * 4)
			task.wait(Config.Vehicles.SpawnCooldown + 0.2)
			local took, whyNot = Vehicle.takeOutAtKiosk(player, "Sedan")
			check("a car from the garage takes its driver along", took and waitFor(4, function()
				return not Hq.isInside(player) and deep() > -50 and Vehicle.getOccupiedCar(player) ~= nil
			end), whyNot)
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			humanoid.Sit = false
			task.wait(0.5)
			teleport(player, at.Position + at.CFrame.LookVector * 4)
			task.wait(0.3)
			Hq.enter(player, at.Name)
			Outfit.act(player, "sellHq")
			Hq.debugTick()
			task.wait(0.3)
			check("sold, everyone's put outside", not Hq.isInside(player) and deep() > -100)
			Outfit.act(player, "dissolve")
			Hq.debugTick()
			check("and the door's nobody's", player:GetAttribute("HqDoor") == nil and data.outfit.id == before)
			data.outfit = hadOutfit
		end

		data.goods["watch:clean"] = nil
		for currency, had in { clean = hadClean, dirty = hadDirty } do
			Economy.take(player, currency, 1e12, "test")
			Economy.grant(player, currency, had, "test")
		end
		S.debugSet(player, keep)
		S.debugPause(false)
		Heat.clear(player)
		Police.leaveAlone(player, false)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
