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
			local fine = #stats == 7
			for _, stat in stats do
				fine = fine and stat.bars >= 1 and stat.bars <= 5 and stat.bars % 1 == 0 and stat.text ~= ""
			end
			check(`{id} has seven stats, each out of five`, fine)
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
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
