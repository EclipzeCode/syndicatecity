-- Tests for the gun shop: the guns against each other, their stats and finishes (pure), then buying,
-- finishes and the range (GunShopService), for one player. ServerTests passes in its helpers;
-- Debug:Invoke("guns tests") runs just these.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local GunFinishes = require(ReplicatedStorage.Shared.GunFinishes)
local GunStats = require(ReplicatedStorage.Shared.GunStats)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local GearTools = require(ServerScriptService.Server.Combat.GearTools)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor

	-- What a gun does a second at a distance, reloads and all.
	local function sustained(id: string, distance: number): number
		local w = Weapons.get(id)
		local perShot = Weapons.damageAt(w, distance) * w.Pellets * w.Burst
		local shots = w.MagazineSize / w.Burst
		return perShot * shots / ((shots - 1) * w.FireInterval + w.ReloadSeconds)
	end

	local function ruleTests()
		-- hits to the head
		local body = Instance.new("Model")
		local function part(name: string, at: Vector3, parent: Instance): Part
			local p = Instance.new("Part")
			p.Name, p.Size, p.Position, p.Parent = name, Vector3.new(1.2, 1.2, 1.2), at, parent
			return p
		end
		local head, chest = part("Head", Vector3.new(0, 5, 0), body), part("UpperTorso", Vector3.new(0, 3, 0), body)
		local hat, bag = Instance.new("Accessory"), Instance.new("Accessory")
		hat.Parent, bag.Parent = body, body
		local brim, strap = part("Handle", Vector3.new(0, 5.8, 0), hat), part("Handle", Vector3.new(0, 3, 1), bag)
		check("the head, and a hat on it, is a headshot", Weapons.isHead(head, head.Position) and Weapons.isHead(brim, brim.Position))
		check("the chest, and a backpack, isn't", not Weapons.isHead(chest, chest.Position) and not Weapons.isHead(strap, strap.Position))
		body:Destroy()
		for _, weapon in Weapons.List do
			check(`{weapon.Name} does more to the head`, weapon.Head > 1 and weapon.Head <= 2, weapon.Head)
		end
		local guns = {}
		for _, weapon in Weapons.List do
			if weapon.Kind == "gun" then
				table.insert(guns, weapon.Id)
			end
		end
		check("there are eight guns", #guns == 8, #guns)
		-- different, not stronger
		local best = {}
		for _, distance in { 10, 60, 200, 400 } do
			local top, most = nil, 0
			for _, id in guns do
				local w = Weapons.get(id)
				local much = if distance <= w.Range then sustained(id, distance) else 0
				if much > most then
					top, most = id, much
				end
			end
			best[distance] = top
		end
		check("what's best depends on how far off they are", best[10] ~= best[60] and best[60] ~= best[400], `{best[10]}, {best[60]}, {best[200]}, {best[400]}`)
		for _, id in guns do
			check(`{id} doesn't outclass a pistol by much`, sustained(id, 60) < sustained("Pistol", 60) * 1.8, `{sustained(id, 60)} against {sustained("Pistol", 60)}`)
		end
		check("the SMG fires while it's held, and from a seat", Weapons.get("Smg").Auto and Weapons.get("Smg").FromSeat)
		check("of the rest only the pistol fires from a seat", Weapons.get("Pistol").FromSeat and not Weapons.get("Revolver").FromSeat and not Weapons.get("Lever").FromSeat)

		for _, id in guns do
			local stats = GunStats.of(id)
			local fine = #stats == 8
			for _, stat in stats do
				fine = fine and stat.bars >= 1 and stat.bars <= 5 and stat.bars % 1 == 0 and stat.text ~= ""
			end
			check(`{id} has eight stats, each out of five`, fine)
		end
		local function bars(id: string, stat: string): number
			for _, s in GunStats.of(id) do
				if s.id == stat then
					return s.bars
				end
			end
			return 0
		end
		check("the bars say what each is good at", bars("Marksman", "range") == 5 and bars("DoubleBarrel", "range") == 1 and bars("Smg", "rate") == 5 and bars("Marksman", "damage") > bars("Pistol", "damage"))
		check("a scoped rifle's accurate and a shotgun isn't", bars("Marksman", "steady") >= 4 and bars("DoubleBarrel", "steady") <= 2, `{bars("Marksman", "steady")} {bars("DoubleBarrel", "steady")}`)

		check("DPS is the damage times the fire rate", GunStats.dps(Weapons.get("Smg")) == 69 and GunStats.dps(Weapons.get("Pistol")) == 50 and GunStats.dps(Weapons.get("Rifle")) == 53, GunStats.dps(Weapons.get("Smg")))

		-- finishes
		for _, id in guns do
			local tool = GearTools.build(Weapons.get(id))
			local before, shine = {}, {}
			for _, p in tool:GetChildren() do
				if p:IsA("BasePart") then
					before[p], shine[p] = p.Color, p.Reflectance
				end
			end
			check(`{id} is built with what it needs`, tool:FindFirstChild("Slide") ~= nil and tool.Handle:FindFirstChild("Muzzle") ~= nil and tool:GetAttribute("Weapon") == id)
			GearTools.finish(tool, id, "gold")
			local changed = 0
			for p, color in before do
				changed += if p.Color ~= color then 1 else 0
			end
			GearTools.finish(tool, id, nil)
			local back = true
			for p, color in before do
				back = back and p.Color == color and p.Reflectance == shine[p]
			end
			check(`a finish goes on {id}, and comes off without a trace`, changed >= 2 and back, changed)
			tool:Destroy()
		end
		-- what each rank carries, and what's locked behind them (Unlocks, GunCarry)
		local Unlocks, GunCarry = require(ReplicatedStorage.Shared.Unlocks), require(ReplicatedStorage.Shared.GunCarry)
		check("one gun, then two, then three", Unlocks.guns("courier") == 1 and Unlocks.guns("runner") == 1 and Unlocks.guns("hauler") == 2 and Unlocks.guns("captain") == 2 and Unlocks.guns("kingpin") == 3)
		check("and it says who carries more", Unlocks.moreGuns("courier") == "Hauler" and Unlocks.moreGuns("captain") == "Kingpin" and Unlocks.moreGuns("kingpin") == nil)
		local all = GunCarry.owned({ smg = 1, lever = 1, baton = 1 })
		check("a baton's not a gun", all.Pistol and all.Smg and all.Lever and not all.Baton and not all.Shotgun)
		check("the best of them until they pick", table.concat(GunCarry.of(nil, all, 2), " ") == "Smg Lever")
		check("then what they picked, as far as it goes", table.concat(GunCarry.of({ "Rifle", "Pistol", "Pistol", "Lever", "Smg" }, all, 2), " ") == "Pistol Lever")
		check("even nothing", #GunCarry.of({}, all, 3) == 0)
		for _, pair in { { "Van", "hauler" }, { "Motorcycle", "runner" }, { "Kestrel", "hauler" }, { "Seraph", "captain" }, { "Voltaic", "kingpin" }, { "Boat", "captain" }, { "Plane", "kingpin" } } do
			check(`{pair[1]}s take a {pair[2]}`, Unlocks.car(pair[1]) == pair[2], Unlocks.car(pair[1]))
		end
		check("a sedan doesn't take anything", Unlocks.car("Sedan") == nil and Unlocks.allows("courier", nil))
		for _, pair in { { "saltline", "runner" }, { "marlow", "hauler" }, { "ridgeback", "captain" }, { "cards", "kingpin" } } do
			check(`{pair[1]} takes a {pair[2]}`, Unlocks.tale(pair[1]) == pair[2], Unlocks.tale(pair[1]))
		end
		check("why not", Unlocks.why("runner", "captain") ~= nil and Unlocks.why("captain", "runner") == nil and Unlocks.gap("runner", 20, "runner") == "You're a Runner")
		for _, rank in Config.Progression.Ranks do
			local titles = {}
			for _, line in Unlocks.list(rank.Id) do
				titles[line.title] = line.text ~= ""
			end
			check(`{rank.Name}s get something to drive, shoot and own`, titles.Vehicles and titles.Guns and titles.Jobs and (rank.Id == "courier" or titles.Property))
		end
		check("every finish but the first costs something", GunFinishes.List[1].price == 0 and GunFinishes.get("gold").price > 0 and GunFinishes.get("nope") == nil and GunFinishes.get(4) == nil)
	end

	local function liveTests(services, player)
		local Guns, Combat, Market, Progression, Economy = services.GunShopService, services.CombatService, services.MarketService, services.ProgressionService, services.EconomyService
		local data = services.PlayerDataService.get(player)
		local savedInventory, savedGuns, savedRep, savedRank, savedCash, savedOrders = data.inventory, data.guns, Progression.streetRep(player), Progression.rank(player).Id, data.dirtyCash, table.clone(data.orders)
		services.GuideService.skip(player)
		services.HeatService.clear(player)
		services.PoliceService.debugReset(player)
		services.JobService.debugFail(player)
		data.inventory, data.guns = {}, { finishes = {}, worn = {} }
		table.clear(data.orders)
		Combat.refreshGear(player)
		local character = player.Character
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")
		local PRICES = Config.Market.Items

		check("a gun of each kind is on show", ReplicatedStorage.Showroom:FindFirstChild("Gun_Pistol") ~= nil and ReplicatedStorage.Showroom:FindFirstChild("Gun_Lever") ~= nil)
		Progression.debugSet(player, 0, "courier")
		data.dirtyCash = 0
		Economy.grant(player, "dirty", 50000, "test")
		local ok, why = Market.buy(player, "shotgun")
		check("the phone doesn't sell guns any more", not ok and string.find(tostring(why), "Slackwater") ~= nil, why)
		ok, why = Guns.buy(player, "Revolver", PRICES.revolver.Price)
		check("a courier can't buy a revolver", not ok and string.find(tostring(why), "Runner") ~= nil, why)
		Progression.debugSet(player, 900, "kingpin")
		for _, bad in { "Baton", "Rocket", 7, "Pistol" } do
			Guns.debugReset(player)
			check(`they don't sell {tostring(bad)}`, not Guns.buy(player, bad, 0))
		end
		Guns.debugReset(player)
		check("not at a price they weren't shown", not Guns.buy(player, "Revolver", 1))
		Guns.debugReset(player)
		local before = Economy.balance(player, "dirty")
		ok, why = Guns.buy(player, "Revolver", PRICES.revolver.Price)
		check("a kingpin can", ok, why)
		check("for what it costs", before - Economy.balance(player, "dirty") == PRICES.revolver.Price)
		check("and it's in the backpack", backpack:FindFirstChild("Revolver") ~= nil)
		Guns.debugReset(player)
		check("not twice", not Guns.buy(player, "Revolver", PRICES.revolver.Price))
		data.dirtyCash = 10
		Guns.debugReset(player)
		ok, why = Guns.buy(player, "Lever", PRICES.lever.Price)
		check("nor without the money", not ok and data.inventory.lever == nil and data.dirtyCash == 10, why)
		Economy.grant(player, "dirty", 50000, "test")

		-- only so many at once
		Progression.debugSet(player, 15, "runner")
		data.guns.carried = { "Pistol" }
		Combat.refreshGear(player)
		check("one that's put away isn't on them", backpack:FindFirstChild("Revolver") == nil and backpack:FindFirstChild("Pistol") ~= nil)
		Guns.debugReset(player)
		ok, why = Guns.carry(player, "Revolver", true)
		check("a runner carries one", not ok and string.find(tostring(why), "Runner") ~= nil, why)
		check("so the pistol goes away first", Guns.carry(player, "Pistol", false) and backpack:FindFirstChild("Pistol") == nil)
		task.wait(0.2)
		ok, why = Guns.carry(player, "Revolver", true)
		check("and the revolver comes along", ok and backpack:FindFirstChild("Revolver") ~= nil, why)
		check("not one they don't own", not Guns.carry(player, "Smg", true) and not Guns.carry(player, 5, true))
		local counts = Guns.view(player)
		check("the shop says so", counts.carrying == 1 and counts.limit == 1 and counts.guns[2].carried and not counts.guns[1].carried)
		Combat.debugFire(player, character:GetPivot().Position + Vector3.new(0, 80, 1))
		Progression.debugSet(player, 900, "kingpin")
		Guns.debugReset(player)
		ok, why = Guns.carry(player, "Pistol", true)
		check("a kingpin carries both", ok and backpack:FindFirstChild("Pistol") ~= nil and backpack:FindFirstChild("Revolver") ~= nil, why)
		humanoid:EquipTool(backpack.Pistol)
		task.wait(0.3)
		Combat.debugFire(player, character:GetPivot().Position + Vector3.new(0, 80, 1))
		ok, why = Guns.carry(player, "Revolver", false)
		check("no swapping right after a shot", not ok and string.find(tostring(why), "fight") ~= nil, why)
		humanoid:UnequipTools()
		services.HeatService.clear(player)
		Guns.debugReset(player)
		-- a new one takes the pistol's place when they're full, or it's put away
		Progression.debugSet(player, 200, "hauler")
		data.guns.carried = { "Pistol", "Revolver" }
		ok, why = Guns.buy(player, "Shotgun", PRICES.shotgun.Price)
		check("a new gun takes the pistol's place", ok and table.concat(Guns.carriedBy(player), " ") == "Shotgun Revolver", why)
		Guns.debugReset(player)
		data.dirtyCash = 50000
		ok, why = Guns.buy(player, "Lever", PRICES.lever.Price)
		check("the next is put away", ok and data.inventory.lever == 1 and backpack:FindFirstChild("Lever") == nil and #Guns.carriedBy(player) == 2, why)
		Guns.debugReset(player)
		ok, why = Guns.buy(player, "DoubleBarrel", PRICES.double.Price)
		check("a hauler can't buy the double-barrel", not ok and string.find(tostring(why), "Captain") ~= nil, why)

		-- and everything else that's locked
		local Dealer = services.DealershipService
		local savedCars, savedMods, savedClean = data.cars, data.mods, Economy.balance(player, "clean")
		data.cars, data.mods = { Sedan = true }, {}
		Economy.grant(player, "clean", 2000000, "test")
		Progression.debugSet(player, 0, "courier")
		for _, id in { "Van", "Motorcycle", "Kestrel", "Seraph", "Voltaic" } do
			Dealer.debugReset(player)
			ok, why = Dealer.buyCar(player, id)
			check(`a courier can't buy a {id}`, not ok and string.find(tostring(why), "Courier") ~= nil, why)
		end
		Dealer.debugReset(player)
		data.dirtyCash = 90000
		ok, why = Dealer.buyMod(player, "Sedan", "race")
		check("nor a race engine", not ok and string.find(tostring(why), "Hauler") ~= nil, why)
		data.mods = { Sedan = { race = false } }
		Dealer.debugReset(player)
		check("but one that's theirs goes back on", (Dealer.buyMod(player, "Sedan", "race")))
		Progression.debugSet(player, 200, "hauler")
		Dealer.debugReset(player)
		ok, why = Dealer.buyCar(player, "Kestrel")
		check("a hauler can buy a Kestrel", ok, why)
		Dealer.debugReset(player)
		check("not a Seraph", not Dealer.buyCar(player, "Seraph"))
		data.cars, data.mods = savedCars, savedMods
		Economy.spend(player, "clean", math.max(0, Economy.balance(player, "clean") - savedClean), "test")

		Progression.debugSet(player, 900, "kingpin")
		data.inventory = { revolver = 1 }
		data.guns.carried = nil
		data.dirtyCash = 50010
		Combat.refreshGear(player)

		-- finishes
		Guns.debugReset(player)
		check("no finish on a gun that isn't theirs", not Guns.setFinish(player, "Lever", "night", GunFinishes.get("night").price))
		Guns.debugReset(player)
		before = Economy.balance(player, "dirty")
		ok, why = Guns.setFinish(player, "Revolver", "night", GunFinishes.get("night").price)
		check("a finish goes on for its price", ok and before - Economy.balance(player, "dirty") == GunFinishes.get("night").price, why)
		check("and the one in the backpack has it", backpack.Revolver:GetAttribute("Finish") == "night")
		Guns.debugReset(player)
		before = Economy.balance(player, "dirty")
		ok = Guns.setFinish(player, "Pistol", "night")
		check("the next gun gets it for nothing", ok and before == Economy.balance(player, "dirty") and Guns.finishOf(player, "Pistol") == "night")
		Guns.debugReset(player)
		ok = Guns.setFinish(player, "Pistol", "stock")
		check("and it comes off", ok and Guns.finishOf(player, "Pistol") == nil and Guns.finishOf(player, "Revolver") == "night")
		local seen = Guns.view(player)
		check("the shop shows it all, cheapest first", #seen.guns == 8 and seen.guns[1].id == "Pistol" and seen.guns[2].owned and seen.guns[2].finish == "night" and seen.finishes.night == true, #seen.guns)

		-- an automatic, somewhere out of the way
		data.inventory.smg = 1
		Combat.refreshGear(player)
		teleport(player, workspace:FindFirstChildWhichIsA("SpawnLocation", true).Position + Vector3.new(0, 4, 0))
		humanoid:EquipTool(backpack.Smg)
		task.wait(0.4)
		local smg = character:FindFirstChild("Smg")
		local at = character:GetPivot().Position
		for _ = 1, 10 do
			Combat.debugFire(player, at + Vector3.new(0, 80, 1))
		end
		local spent = Config.Weapons.Smg.MagazineSize - smg:GetAttribute("Ammo")
		check("shots that come bunched up count, but only a few", spent >= 2 and spent <= 4, spent)
		task.wait(0.5)
		local start, was = os.clock(), smg:GetAttribute("Ammo")
		while os.clock() - start < 1 do
			Combat.debugFire(player, at + Vector3.new(0, 80, 1))
			task.wait()
		end
		local fired = was - smg:GetAttribute("Ammo")
		check("and it never beats its own rate by more than that", fired >= 6 and fired <= math.ceil(1 / Config.Weapons.Smg.FireInterval) + 3, fired)
		humanoid:UnequipTools()

		local lanes = CollectionService:GetTagged(Config.Tags.RangeLane)
		local counter = CollectionService:GetTagged(Config.Tags.GunCounter)[1]
		if counter then
			teleport(player, counter.Position + Vector3.new(0, 4, 0))
			task.wait(0.3)
			check("the counter's somewhere to stand at, and safe", Guns.debugIsAt(player) and services.PvpService.isSafe(counter.Position))
			check("the phone knows where it is", Market.view(player).guns ~= nil)
		else
			check("(no gun shop in this map yet)", true)
		end
		if #lanes > 0 then
			data.inventory = {}
			Combat.refreshGear(player)
			services.HeatService.clear(player)
			Guns.debugReset(player)
			ok, why = Guns.try(player, "Marksman")
			check("anyone can try a gun on the range", ok, why)
			task.wait(0.6)
			local loan = character:FindFirstChild("Marksman")
			check("with it in hand, though it isn't theirs", loan ~= nil and data.inventory.marksman == nil and player:GetAttribute("Range") == true)
			-- (the lever-action for the shooting: the marksman rifle's all over the place without its scope)
			Guns.debugReset(player)
			ok, why = Guns.try(player, "Lever")
			task.wait(0.6)
			loan = character:FindFirstChild("Lever")
			check("and swap it for another", ok and loan ~= nil and backpack:FindFirstChild("Marksman") == nil, why)
			local target, nearest = nil, math.huge
			for _, model in CollectionService:GetTagged(Config.Tags.RangeTarget) do
				local to = model:GetPivot().Position - character:GetPivot().Position
				if math.abs(to.X) < 3 and to.Magnitude < nearest then
					target, nearest = model, to.Magnitude
				end
			end
			check("there's a target down the lane", target ~= nil)
			if target and loan then
				local home = target:GetPivot()
				local heat = services.HeatService.getHeat(player)
				for _ = 1, 3 do
					Combat.debugFire(player, home.Position + Vector3.new(0, 3.7, 0))
					task.wait(0.9)
				end
				local fell = waitFor(1.5, function()
					return target:GetPivot().UpVector.Y < 0.3
				end)
				check("three of those put it down", fell)
				check("and it gets back up", waitFor(5, function()
					return target:GetPivot().UpVector.Y > 0.999
				end))
				-- (once it's all the way up)
				task.wait(0.5)
				Combat.debugFire(player, home.Position + Vector3.new(0, 3.7, 0))
				task.wait(0.9)
				local body = Guns.debugTaken(target)
				Combat.debugFire(player, home.Position + Vector3.new(0, 5.95, 0))
				task.wait(0.2)
				local head = Guns.debugTaken(target) - body
				local times = require(ReplicatedStorage.Shared.Weapons).get("Lever").Head
				check("its round plate counts as the head", body > 0 and math.abs(head - body * times) < body * 0.1, `{body} {head}`)
				check("nobody hears it", services.HeatService.getHeat(player) <= heat)
			end
			teleport(player, workspace:FindFirstChildWhichIsA("SpawnLocation", true).Position + Vector3.new(0, 4, 0))
			check("it goes back when they leave", waitFor(3, function()
				return character:FindFirstChild("Lever") == nil and backpack:FindFirstChild("Lever") == nil and player:GetAttribute("Range") == nil
			end))
		else
			check("(no range in this map yet)", true)
		end

		data.inventory, data.guns, data.dirtyCash = savedInventory, savedGuns, savedCash
		for _, order in savedOrders do
			table.insert(data.orders, order)
		end
		Progression.debugSet(player, savedRep, savedRank)
		Combat.refreshGear(player)
		Combat.refill(player)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
