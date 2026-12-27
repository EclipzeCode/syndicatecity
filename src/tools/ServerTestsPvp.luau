-- Tests for players fighting players (Combat/PvpRules, PvpService, CombatService's gear, and robbing
-- high-risk loads in JobService). ruleTests are pure, liveTests need one player, pairTests two.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local PvpRules = require(ServerScriptService.Server.Combat.PvpRules)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Pvp

	local function ruleTests()
		local function side(over)
			local s = { rank = 3, jailed = false, safe = false, protected = false, fair = nil }
			for key, value in over or {} do
				s[key] = value
			end
			return s
		end
		local can = PvpRules.canHurt
		check("nobody can be attacked for just being there", not can(side(), side(), false))
		check("someone with a high-risk load can", can(side(), side({ fair = "cargo" }), false))
		check("someone wanted can", can(side(), side({ fair = "wanted" }), false))
		check("so can someone who's been attacking people", can(side(), side({ fair = "attacker" }), false))
		check("but not by their own side", not can(side(), side({ fair = "cargo" }), true))
		check("couriers can't be attacked", not can(side(), side({ rank = 1, fair = "wanted" }), false))
		check("or attack", not can(side({ rank = 1 }), side({ fair = "cargo" }), false))
		check("not at a safe place, whichever of them is there", not can(side({ safe = true }), side({ fair = "cargo" }), false) and not can(side(), side({ safe = true, fair = "cargo" }), false))
		check("not somebody who's just woken up", not can(side(), side({ protected = true, fair = "cargo" }), false))
		check("nor by them", not can(side({ protected = true }), side({ fair = "cargo" }), false))
		check("not in jail", not can(side({ jailed = true }), side({ fair = "cargo" }), false))
		local _, why = can(side(), side(), false)
		check("and they're told why", type(why) == "string" and #why > 0)
		check("the cargo comes first", PvpRules.fair(true, true, true) == "cargo" and PvpRules.fair(false, true, true) == "wanted"
			and PvpRules.fair(false, false, true) == "attacker" and PvpRules.fair(false, false, false) == nil)
		check("a knockout pays between equals", PvpRules.pays(3, 3, 0) and PvpRules.pays(4, 3, 0) and PvpRules.pays(2, 5, 0))
		check("not for picking on small-timers", not PvpRules.pays(4, 2, 0))
		local paid: any = { day = 0, counts = {} }
		for _ = 1, CFG.PaysPerDay do
			check("the same person pays a few times a day", PvpRules.pays(3, 3, PvpRules.paidToday(paid, 7, 100)))
			PvpRules.countPaid(paid, 7, 100)
		end
		check("then not again that day", not PvpRules.pays(3, 3, PvpRules.paidToday(paid, 7, 100)))
		check("but somebody else does, and they do tomorrow", PvpRules.paidToday(paid, 8, 100) == 0 and PvpRules.paidToday(paid, 7, 101) == 0)
		local taken, extra = PvpRules.knockout("runner", 10_000, 40_000)
		check("it takes a share of their cash, and some for their Bounty", taken == 10_000 * CFG.CashShare and extra == 40_000 * CFG.BountyShare, `{taken} {extra}`)
		local most = 0
		for _, rank in Config.Progression.Ranks do
			taken, extra = PvpRules.knockout(rank.Id, 10_000_000, 10_000_000)
			check(`no more than a {rank.Name}'s allowed, which goes up`, taken + extra == CFG.KnockoutMax[rank.Id] and taken + extra > most)
			most = taken + extra
		end
		check("$100,000 at the very most", most == 100_000 and CFG.TotalMax == 100_000)
		local through, left = PvpRules.armor(18, 45)
		check("a vest stops a hit", through == 0 and left == 27)
		through, left = PvpRules.armor(50, 45)
		check("until it's worn out", through == 5 and left == 0)
		check("a robbed load pays half", PvpRules.stolenPay(2000) == math.round(2000 * CFG.StolenShare))
		check("high-risk jobs pay more", CFG.HighRisk.PayScale > 1.2)
		check("nobody starts out in the fighting", PvpRules.rankIndex(CFG.MinRank) == 2)

		-- the weapons: none of them ends a fight in one go from any distance
		for _, weapon in Weapons.List do
			local atOnce = weapon.Damage * weapon.Pellets * weapon.Burst
			check(`{weapon.Name} doesn't end it in one hit`, atOnce <= 60, atOnce)
			check(`{weapon.Name} belongs to the market, or everyone`, weapon.Item == nil or (Config.Market.Items :: any)[weapon.Item] ~= nil)
		end
		local shotgun, pistol = Weapons.get("Shotgun"), Weapons.get("Pistol")
		local function each(weapon, distance)
			return Weapons.damageAt(weapon, distance) * weapon.Pellets / weapon.FireInterval
		end
		check("a shotgun beats a pistol up close", each(shotgun, 10) > each(pistol, 10), `{each(shotgun, 10)} against {each(pistol, 10)}`)
		check("and loses at range, before the pellets spread", each(shotgun, 85) < each(pistol, 85))
		local rifle, marksman = Weapons.get("Rifle"), Weapons.get("Marksman")
		check("a burst rifle beats a pistol, but not by a mile", each(rifle, 80) * rifle.Burst > each(pistol, 80) and each(rifle, 80) * rifle.Burst < each(pistol, 80) * 1.5, each(rifle, 80) * rifle.Burst)
		check("a marksman rifle loses to one up close", each(marksman, 20) < each(pistol, 20))
		check("but reaches further than anything", marksman.Range > rifle.Range * 2 and marksman.Scoped and marksman.Heavy)

		-- spikes: what counts as driving over them
		local crosses = require(ServerScriptService.Server.Services.GadgetService).crosses
		local strip = CFrame.new(100, 0, 100)
		check("a car that drives over a strip crosses it", crosses(strip, 15, Vector3.new(100, 2, 120), Vector3.new(100, 2, 80), 7))
		check("even between two looks at speed", crosses(strip, 15, Vector3.new(104, 2, 116), Vector3.new(104, 2, 86), 7))
		check("round the end of it doesn't", not crosses(strip, 15, Vector3.new(115, 2, 120), Vector3.new(115, 2, 80), 7))
		check("nor stopping short", not crosses(strip, 15, Vector3.new(100, 2, 140), Vector3.new(100, 2, 112), 7))
		check("nor on a bridge above", not crosses(strip, 15, Vector3.new(100, 30, 120), Vector3.new(100, 30, 80), 7))
		local EMP = CFG.Gadgets.Emp
		check("an EMP leaves time to drive clear", EMP.Radius / EMP.ChargeSeconds < Config.Vehicles.Types.Sedan.MaxSpeed)
	end

	local function setUp(services, player)
		services.GuideService.skip(player)
		services.HeatService.clear(player)
		services.PoliceService.debugReset(player)
		services.PvpService.debugReset(player)
		services.JobService.debugFail(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = humanoid.MaxHealth
			humanoid.WalkSpeed = Config.Movement.WalkSpeed
		end
	end

	local function liveTests(services, player)
		local Pvp, Combat, Market, Progression = services.PvpService, services.CombatService, services.MarketService, services.ProgressionService
		local Jobs, Heat = services.JobService, services.HeatService
		local data = services.PlayerDataService.get(player)
		local savedInventory, savedRep, savedRank = table.clone(data.inventory), Progression.streetRep(player), Progression.rank(player).Id
		setUp(services, player)
		data.inventory = {}
		Combat.refreshGear(player)
		check("there are safe places", Pvp.debugSafeSpots() > 10, Pvp.debugSafeSpots())
		for _, spawn in workspace:GetDescendants() do
			if spawn:IsA("SpawnLocation") then
				check("the motel is one", Pvp.isSafe(spawn.Position))
			end
		end
		check("out at sea isn't", not Pvp.isSafe(Vector3.new(0, 900, 0)))

		-- a tool in its mesh (stand-ins, in case the real ones aren't in the place yet)
		local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
		if assets then
			local GearTools = require(ServerScriptService.Server.Combat.GearTools)
			local real = assets:FindFirstChild("Gear")
			if real then
				real.Parent = nil
			end
			local plain = GearTools.build(Weapons.get("Pistol"))
			check("without a mesh its parts show", plain.Slide.Transparency == 0 and plain:FindFirstChild("MeshBody") == nil)
			local gear = Instance.new("Folder")
			gear.Name = "Gear"
			local template = Instance.new("Model")
			template.Name = "Pistol"
			for _, name in { "Body", "SlideStripe", "Mag" } do
				local p = Instance.new("Part")
				p.Name = name
				p.Anchored = true
				p.CFrame = CFrame.new(0, 0.3, -0.4)
				p.Parent = template
			end
			template.Parent = gear
			gear.Parent = assets
			local dressed = GearTools.build(Weapons.get("Pistol"))
			gear:Destroy()
			if real then
				real.Parent = assets
			end
			check("with one they don't", dressed.Slide.Transparency == 1 and dressed.Mag.Transparency == 1 and dressed.MeshBody.Transparency == 0 and dressed.MeshMag.Transparency == 0)
			check("the slide carries its own", dressed.MeshSlideStripe.Weld.Part0 == dressed.Slide and dressed.MeshBody.Weld.Part0 == dressed.Handle)
			check("and it's where it was made", ((dressed.Slide.CFrame * dressed.MeshSlideStripe.Weld.C0).Position - (dressed.Handle.CFrame * CFrame.new(0, 0.3, -0.4)).Position).Magnitude < 0.01)
			check("a mesh is never in the way", not dressed.MeshBody.Anchored and not dressed.MeshBody.CanCollide and not dressed.MeshBody.CanQuery)
			plain:Destroy()
			dressed:Destroy()
		end

		-- gear
		local backpack = player:FindFirstChildOfClass("Backpack")
		check("everyone has a pistol", backpack:FindFirstChild("Pistol") ~= nil or player.Character:FindFirstChild("Pistol") ~= nil)
		check("and nothing else to begin with", backpack:FindFirstChild("Baton") == nil and backpack:FindFirstChild("Shotgun") == nil)
		Progression.debugSet(player, 0, "courier")
		local Guns = services.GunShopService
		local ok, why = Guns.buy(player, "Shotgun", Config.Market.Items.shotgun.Price)
		check("a courier can't buy a shotgun", not ok and string.find(tostring(why), "Hauler") ~= nil, why)
		local view = Market.view(player)
		for _, item in view.items do
			if item.id == "baton" then
				check("the phone shows the rank it takes", item.needsRank == "Runner", item.needsRank)
			end
		end
		Progression.debugSet(player, 900, "kingpin")
		Market.debugReset(player)
		services.EconomyService.grant(player, "dirty", 200000, "test")
		Guns.debugReset(player)
		ok, why = Guns.buy(player, "Shotgun", Config.Market.Items.shotgun.Price)
		check("a kingpin can", ok, why)
		Market.debugReset(player, true)
		table.clear(data.orders)
		data.inventory = { baton = 1, shotgun = 1, smoke = 2, vest = 1 }
		Combat.refreshGear(player)
		for _, id in { "Baton", "Shotgun", "Smoke" } do
			local tool = backpack:FindFirstChild(id)
			check(`{id} is in the backpack once it's owned`, tool ~= nil and tool:GetAttribute("Weapon") == id and tool:FindFirstChild("Handle") ~= nil and tool.Handle:FindFirstChild("Muzzle") ~= nil)
		end
		check("smoke says how many are left", backpack:FindFirstChild("Smoke") and backpack.Smoke:GetAttribute("Left") == 2)

		-- on their own, out of the way: shots, smoke, and the vest
		teleport(player, workspace:FindFirstChildWhichIsA("SpawnLocation", true).Position + Vector3.new(0, 4, 0))
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		humanoid:EquipTool(backpack.Shotgun)
		task.wait(0.3)
		local shotgun = player.Character:FindFirstChild("Shotgun")
		local at = player.Character:GetPivot().Position
		local shells = shotgun:GetAttribute("Ammo")
		Combat.debugFire(player, at + Vector3.new(0, 80, 1))
		check("a shotgun uses a shell a shot", shotgun:GetAttribute("Ammo") == shells - 1, shotgun and shotgun:GetAttribute("Ammo"))
		Combat.debugFire(player, at + Vector3.new(0, 80, 1))
		check("and can't be fired again at once", shotgun:GetAttribute("Ammo") == shells - 1)
		humanoid:EquipTool(backpack.Pistol)
		task.wait(0.2)
		check("the pistol's magazine is its own", player.Character.Pistol:GetAttribute("Ammo") == Config.Weapons.Pistol.MagazineSize)
		humanoid:EquipTool(backpack.Smoke)
		task.wait(0.2)
		Combat.debugFire(player, at + player.Character:GetPivot().LookVector * 30)
		check("throwing smoke uses one up", data.inventory.smoke == 1, data.inventory.smoke)
		local cloud
		waitFor(4, function()
			cloud = workspace:FindFirstChild("SmokeCloud")
			return cloud ~= nil
		end)
		check("it makes a cloud", cloud ~= nil)
		check("that's hard to shoot into", cloud ~= nil and Pvp.cover(cloud.Position) == Config.Weapons.Smoke.NpcAccuracy and Pvp.cover(cloud.Position + Vector3.new(0, 0, 60)) == 1)
		ok, why = Market.use(player, "vest")
		check("a vest goes on", ok and player:GetAttribute("Vest") == Config.Market.Items.vest.Armor and player.Character:FindFirstChild("ArmorVest") ~= nil, why)
		check("and is used up", data.inventory.vest == nil)
		data.inventory.vest = 1
		ok = Market.use(player, "vest")
		check("not two at once", not ok and data.inventory.vest == 1)
		humanoid:UnequipTools()

		-- the burst rifle and the marksman rifle
		data.inventory.rifle, data.inventory.marksman = 1, 1
		data.guns.carried = { "Rifle", "Marksman", "Pistol" }
		Combat.refreshGear(player)
		humanoid:EquipTool(backpack.Rifle)
		task.wait(0.3)
		local rifle = player.Character:FindFirstChild("Rifle")
		at = player.Character:GetPivot().Position
		Combat.debugFire(player, at + Vector3.new(0, 80, 1))
		check("a burst starts with one round", rifle ~= nil and rifle:GetAttribute("Ammo") == Config.Weapons.Rifle.MagazineSize - 1)
		task.wait(0.35)
		check("and is three", rifle:GetAttribute("Ammo") == Config.Weapons.Rifle.MagazineSize - 3, rifle:GetAttribute("Ammo"))
		Combat.debugScope(player, true)
		check("it has no scope to look through", player:GetAttribute("Scoped") == nil)
		check("but it can be aimed", player:GetAttribute("Aiming") == true)
		humanoid:EquipTool(backpack.Marksman)
		task.wait(0.3)
		Combat.debugScope(player, true)
		check("a marksman rifle has, and it gives them away", player:GetAttribute("Scoped") == true)
		humanoid:UnequipTools()
		task.wait(0.1)
		check("until it's put away", player:GetAttribute("Scoped") == nil and player:GetAttribute("Aiming") == nil)
		Combat.debugScope(player, true)
		check("there's no aiming empty hands", player:GetAttribute("Aiming") == nil)

		-- car gadgets, somewhere they're allowed
		local Gadgets, Vehicles = services.GadgetService, services.VehicleService
		Gadgets.debugReset(player)
		data.inventory.spikes, data.inventory.emp = 2, 1
		check("no gadgets on foot", not Gadgets.use(player, "spikes") and data.inventory.spikes == 2)
		local pad = Instance.new("Part")
		pad.Name = "TestPad"
		pad.Anchored = true
		pad.Size = Vector3.new(80, 2, 80)
		pad.Position = Vector3.new(0, 700, 0)
		pad.Parent = workspace
		teleport(player, Vector3.new(0, 705, 0))
		local car = Vehicles.debugGive(player, "Sedan", CFrame.new(12, 705, 0))
		task.wait(1)
		car.DriverSeat:Sit(humanoid)
		task.wait(0.6)
		ok, why = Gadgets.use(player, "spikes")
		local strip = Gadgets.debugStrips()[1]
		check("a driver can drop spikes", ok and data.inventory.spikes == 1 and strip ~= nil, why)
		check("behind the car, on the ground", strip ~= nil and car.PrimaryPart.CFrame:PointToObjectSpace(strip.at.Position).Z > 6 and math.abs(strip.at.Position.Y - 701) < 0.5, strip and strip.at.Position)
		check("not two at once", not Gadgets.use(player, "spikes"))
		check("the strip isn't for their own car", car:GetAttribute("Flat") == nil)
		check("spikes take the tires", Gadgets.flatten(car) and car:GetAttribute("Flat") == true)
		local tuning = Config.Vehicles.Types.Sedan
		local flat = require(ReplicatedStorage.Shared.VehiclePhysics).withParts(car, tuning)
		check("which slows it down", flat.MaxSpeed < tuning.MaxSpeed * 0.6 and flat.Grip < tuning.Grip)
		waitFor(CFG.Gadgets.Spikes.FlatSeconds + 2, function()
			return car:GetAttribute("Flat") == nil
		end)
		check("for a while", car:GetAttribute("Flat") == nil)
		local tires = car:GetAttribute("Tires")
		car:SetAttribute("Tires", "offroad")
		check("off-road tires don't mind them", not Gadgets.flatten(car) and car:GetAttribute("Flat") == nil)
		car:SetAttribute("Tires", tires)
		Gadgets.debugReset(player)
		ok, why = Gadgets.use(player, "emp")
		check("an EMP charges first", ok and data.inventory.emp == nil and car:GetAttribute("EmpAt") ~= nil, why)
		task.wait(CFG.Gadgets.Emp.ChargeSeconds + 0.4)
		check("then goes off, leaving their own car running", car:GetAttribute("EmpAt") == nil and car:GetAttribute("BrokenDown") ~= true)
		check("with none left, nothing happens", not Gadgets.use(player, "emp"))
		Gadgets.debugReset()
		humanoid.Sit = false
		task.wait(0.4)
		teleport(player, workspace:FindFirstChildWhichIsA("SpawnLocation", true).Position + Vector3.new(0, 4, 0))
		car:Destroy()
		pad:Destroy()

		-- high-risk jobs on the board
		local found, tries, marked = 0, 0, true
		Jobs.debugPauseHighRisk(false)
		for _ = 1, 160 do
			local contract = Jobs.debugGenerate("car")
			if contract then
				tries += 1
				if contract.highRisk then
					found += 1
				end
			end
		end
		check("some car jobs are high-risk", tries > 0 and found > 0 and found < tries * 0.5, `{found} of {tries}`)
		for _ = 1, 60 do
			local contract = Jobs.debugGenerate("backpack")
			marked = marked and not (contract and contract.highRisk)
		end
		check("never a backpack's", marked)
		Jobs.debugPauseHighRisk(true)
		local paused = true
		for _ = 1, 40 do
			local contract = Jobs.debugGenerate("car")
			paused = paused and not (contract and contract.highRisk)
		end
		check("(none while they're off)", paused)
		local contract = Jobs.debugBoardWithTerms("disclosed")
		Jobs.debugAccept(player, contract.id)
		Jobs.debugLoad(player)
		check("an ordinary load doesn't make them a target", Pvp.fair(player) == nil, Pvp.fair(player))
		Jobs.debugHighRisk(player)
		check("a high-risk one does", Pvp.fair(player) == "cargo")
		Pvp.debugTick()
		check("and everyone can see it", player:GetAttribute("PvpFair") == "cargo")
		check("but not where they can't be touched", player:GetAttribute("PvpSafe") == true)
		Jobs.debugFail(player)
		Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
		check("being wanted does too", Pvp.fair(player) == "wanted")
		setUp(services, player)
		Pvp.debugTick()
		check("and it's over when it's over", player:GetAttribute("PvpFair") == nil)

		data.inventory = savedInventory
		data.guns.carried = nil
		Progression.debugSet(player, savedRep, savedRank)
		Combat.refreshGear(player)
		check("gear they don't own is taken back", backpack:FindFirstChild("Shotgun") == nil or (savedInventory.shotgun or 0) > 0)
	end

	-- Two real players: a robbery from start to finish.
	local function pairTests(services, runner, robber)
		local Pvp, Combat, Progression, Economy = services.PvpService, services.CombatService, services.ProgressionService, services.EconomyService
		local Jobs, Heat, Data = services.JobService, services.HeatService, services.PlayerDataService
		services.PartnerService.debugReset()
		-- somewhere flat with nobody about: a road far from anything safe
		local field: Vector3? = nil
		for x = -1400, 1400, 100 do
			for z = -1400, 1400, 100 do
				if not field then
					local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0))
					local over = hit and workspace:Raycast(Vector3.new(x + 12, 400, z), Vector3.new(0, -800, 0))
					if hit and over and hit.Material ~= Enum.Material.Water and over.Material ~= Enum.Material.Water and hit.Normal.Y > 0.98
						and hit.Position.Y < 30 and math.abs(hit.Position.Y - over.Position.Y) < 0.3
						and #workspace:GetPartBoundsInBox(CFrame.new(hit.Position + Vector3.new(6, 9, 0)), Vector3.new(24, 14, 14)) == 0
						and not Pvp.isSafe(hit.Position) then
						field = hit.Position
					end
				end
			end
		end
		check("there's somewhere to fight", field ~= nil)
		if not field then
			return
		end
		local function ready()
			for _, player in { runner, robber } do
				if not player.Character or not player.Character:FindFirstChildOfClass("Humanoid") or player.Character:FindFirstChildOfClass("Humanoid").Health <= 0 then
					waitFor(12, function()
						local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
						return humanoid ~= nil and humanoid.Health > 0 and player.Character:FindFirstChild("HumanoidRootPart") ~= nil
					end)
					task.wait(1)
				end
				setUp(services, player)
				player:SetAttribute("Jailed", nil)
			end
			teleport(runner, field + Vector3.new(0, 4, 0))
			teleport(robber, field + Vector3.new(12, 4, 0))
			task.wait(0.4)
		end
		local function health(player)
			return player.Character:FindFirstChildOfClass("Humanoid").Health
		end
		local function arm(player, id)
			local tool = player.Backpack:FindFirstChild(id)
			if tool then
				player.Character:FindFirstChildOfClass("Humanoid"):EquipTool(tool)
			end
			task.wait(0.25)
		end
		local function shoot(who, at)
			Combat.debugFire(who, at.Character.UpperTorso.Position)
			task.wait(Config.Weapons.Shotgun.FireInterval + 0.1)
		end
		for _, player in { runner, robber } do
			Progression.debugSet(player, 400, "captain")
			table.clear(Data.get(player).debts)
		end
		Data.get(robber).inventory = { shotgun = 1, baton = 1 }
		ready()
		Combat.refreshGear(robber)

		-- who can be hurt
		arm(robber, "Pistol")
		shoot(robber, runner)
		check("shooting a bystander does nothing", health(runner) == 100, health(runner))
		check("and doesn't make an attacker of them", Pvp.fair(robber) == nil or Heat.isWanted(robber))
		local contract = Jobs.debugBoardWithTerms("disclosed")
		local ok, why = Jobs.debugAccept(runner, contract.id)
		check("the runner takes a job", ok, why)
		Jobs.debugSetTrait(runner, nil)
		Jobs.debugSetScam(runner, false)
		Jobs.debugLoad(runner)
		Heat.clear(robber)
		shoot(robber, runner)
		check("nor somebody with an ordinary load", health(runner) == 100, health(runner))
		Jobs.debugHighRisk(runner)
		Pvp.debugProtect(runner)
		shoot(robber, runner)
		check("nor somebody who's just woken up", health(runner) == 100)
		Pvp.debugReset(runner)
		Heat.clear(robber)
		shoot(robber, runner)
		check("a high-risk load's runner can be shot", health(runner) < 100, health(runner))
		check("and their attacker can be shot back", Pvp.fair(robber) == "attacker" or Heat.isWanted(robber), Pvp.fair(robber))
		arm(runner, "Pistol")
		local before = health(robber)
		shoot(runner, robber)
		check("which hurts too", health(robber) < before, health(robber))
		Heat.clear(runner)
		check("defending themselves doesn't make them an attacker", Pvp.fair(runner) == "cargo")
		arm(robber, "Baton")
		teleport(robber, field + Vector3.new(5, 4, 0))
		task.wait(0.4)
		before = health(runner)
		Combat.debugFire(robber, runner.Character.UpperTorso.Position)
		task.wait(0.1)
		check("a baton reaches them", health(runner) < before, health(runner))
		check("and slows them down", runner.Character.Humanoid.WalkSpeed < Config.Movement.WalkSpeed / 2, runner.Character.Humanoid.WalkSpeed)
		task.wait(Config.Weapons.Baton.StunSeconds + 0.3)
		check("for a moment", runner.Character.Humanoid.WalkSpeed >= Config.Movement.WalkSpeed, runner.Character.Humanoid.WalkSpeed)

		-- the knockout: cash and cargo
		arm(robber, "Shotgun")
		Economy.take(runner, "dirty", Economy.balance(runner, "dirty"), "test")
		Economy.grant(runner, "dirty", 5000, "test")
		local bank = Economy.balance(runner, "clean")
		local pocket = Economy.balance(robber, "dirty")
		Heat.raiseTo(runner, Config.Heat.WantedThreshold + 5)
		for _ = 1, 8 do
			if health(runner) > 0 then
				shoot(robber, runner)
			end
		end
		check("the runner goes down", health(runner) <= 0, health(runner))
		task.wait(0.5)
		check("losing a tenth of their cash", Economy.balance(runner, "dirty") == 4500, Economy.balance(runner, "dirty"))
		check("to whoever did it", Economy.balance(robber, "dirty") - pocket == 500, Economy.balance(robber, "dirty") - pocket)
		check("and nothing from the bank", Economy.balance(runner, "clean") == bank)
		check("robbed, not arrested, even though they were wanted", runner:GetAttribute("Jailed") == nil or runner:GetAttribute("Jailed") == false)
		check("the load's on the ground, still theirs", runner:GetAttribute("HasCargo") ~= true and Jobs.isOnJob(runner))

		-- taking it
		Heat.clear(robber)
		Jobs.debugRob(robber, runner)
		local taken, loaded = Jobs.debugActive(robber)
		check("the robber walks off with it", taken ~= nil and loaded and robber:GetAttribute("HasCargo") == true)
		check("to the same dropoff, for half", taken ~= nil and taken.stolen == true and taken.dropoffName == contract.dropoffName and taken.payout < contract.payout, taken and taken.payout)
		check("for some other syndicate", taken ~= nil and taken.syndicateId ~= contract.syndicateId)
		check("which makes them a target", Pvp.fair(robber) == "cargo")
		check("the runner has a while to get it back", (runner:GetAttribute("TakeBackBy") or 0) > workspace:GetServerTimeNow() and Jobs.isOnJob(runner))

		-- taking it back
		ready()
		-- (ready lets go of both jobs: set the same thing up again)
		local function robbed()
			local again = Jobs.debugBoardWithTerms("disclosed")
			Jobs.debugAccept(runner, again.id)
			Jobs.debugSetTrait(runner, nil)
			Jobs.debugSetScam(runner, false)
			Jobs.debugLoad(runner)
			Jobs.debugHighRisk(runner)
			Jobs.debugDrop(runner, runner.Character:GetPivot().Position)
			Jobs.debugRob(robber, runner)
			return again
		end
		contract = robbed()
		check("robbed again", Jobs.isOnJob(robber) and robber:GetAttribute("HasCargo") == true)
		Jobs.debugDrop(robber, robber.Character:GetPivot().Position)
		Jobs.debugRob(runner, robber)
		check("the runner gets it back", runner:GetAttribute("HasCargo") == true and not Jobs.isOnJob(robber))
		local mine = Jobs.debugActive(runner)
		check("on the job they had", mine ~= nil and mine.id == contract.id and not mine.stolen and runner:GetAttribute("TakeBackBy") == nil)
		Jobs.debugFail(runner)

		-- delivering it
		contract = robbed()
		local rep = services.ReputationService.get(robber, contract.syndicateId)
		pocket = Economy.balance(robber, "dirty")
		local worth = Jobs.debugActive(robber).payout
		Heat.clear(robber)
		services.PoliceService.debugReset(robber)
		for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(robber, part.Position)
			end
		end
		task.wait(0.3)
		Heat.clear(robber)
		Jobs.debugHandOver(robber, 999)
		waitFor(4, function()
			return Economy.balance(robber, "dirty") ~= pocket
		end)
		check("the robber's paid for it", Economy.balance(robber, "dirty") - pocket == worth, `{Economy.balance(robber, "dirty") - pocket} for {worth}`)
		check("and the runner's job is over", not Jobs.isOnJob(runner) and runner:GetAttribute("TakeBackBy") == nil)
		check("nobody they robbed thinks better of them", services.ReputationService.get(robber, contract.syndicateId) <= rep)

		-- who can't
		contract = robbed()
		Jobs.debugFail(robber)
		Jobs.debugFail(runner)
		Progression.debugSet(robber, 900, "kingpin")
		Progression.debugSet(runner, 20, "runner")
		contract = robbed()
		check("a kingpin can't rob a runner", not Jobs.isOnJob(robber) and Jobs.isOnJob(runner))
		Jobs.debugFail(runner)

		Progression.debugSet(runner, 400, "captain")
		Progression.debugSet(robber, 400, "captain")
		ready()
		-- a car: shot until it stalls, and then whoever's in it can be hurt
		local car = services.VehicleService.debugGive(runner, "Sedan", CFrame.new(field + Vector3.new(0, 4, 24)))
		task.wait(1)
		car:FindFirstChild("DriverSeat"):Sit(runner.Character:FindFirstChildOfClass("Humanoid"))
		task.wait(0.6)
		contract = Jobs.debugBoardWithTerms("disclosed")
		Jobs.debugAccept(runner, contract.id)
		Jobs.debugLoad(runner)
		local gun = Weapons.get("Pistol")
		before = health(runner)
		Pvp.debugReset(runner)
		Pvp.debugReset(robber)
		Pvp.hitCar(robber, car, 15, gun)
		check("a car with an ordinary load can't be hurt", health(runner) == before and (car:GetAttribute("ShotDamage") or 0) == 0)
		Jobs.debugHighRisk(runner)
		Pvp.hitCar(robber, car, 15, gun)
		check("shots get through to them when it's stopped", math.abs(before - health(runner) - 15 * CFG.ThroughShare) < 0.5, before - health(runner))
		before = health(runner)
		for _ = 1, CFG.CarHealth do
			car.PrimaryPart.AssemblyLinearVelocity = Vector3.new(0, 0, 40)
			Pvp.hitCar(robber, car, 15, gun)
		end
		check("on the move, it's the car that takes them", health(runner) == before, before - health(runner))
		check("until it stalls", car:GetAttribute("BrokenDown") == true and car:GetAttribute("ShotDamage") == 1, car:GetAttribute("ShotDamage"))
		task.wait(CFG.StallSeconds + 1)
		check("then it starts again, good as new", car:GetAttribute("BrokenDown") == false and car:GetAttribute("ShotDamage") == 0)
		runner.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.3)
		car:Destroy()
		for _, player in { runner, robber } do
			setUp(services, player)
			Data.get(player).inventory = {}
			Combat.refreshGear(player)
		end
	end

	return { ruleTests = ruleTests, liveTests = liveTests, pairTests = pairTests }
end
