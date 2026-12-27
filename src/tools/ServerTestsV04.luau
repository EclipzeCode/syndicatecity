-- v0.4 M4-M5 tests (job sizes and ranks; crash pads, perks and lieutenants), split out of
-- Tools.ServerTests because Studio caps a script's source at 200,000 characters. ServerTests
-- passes in its helpers (check, teleport, rootOf, waitFor) and runs what this returns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Progression = require(ServerScriptService.Server.Jobs.Progression)
local Reputation = require(ServerScriptService.Server.Jobs.Reputation)
local JobKinds = require(ServerScriptService.Server.Jobs.JobKinds)
local Crew = require(ServerScriptService.Server.Jobs.Crew)
local Retaliation = require(ServerScriptService.Server.Jobs.Retaliation)

return function(helpers)
	local check, teleport, rootOf, waitFor = helpers.check, helpers.teleport, helpers.rootOf, helpers.waitFor

	-- v0.4 M4: job sizes and ranks (pure).
	local function jobKindRuleTests()
		local K = JobKinds
		local backpack, car, van, boat, plane = K.get("backpack"), K.get("car"), K.get("van"), K.get("boat"), K.get("plane")
		check("there's a job size for every rank", backpack and car and van and boat and plane
			and backpack.Rank == "courier" and car.Rank == "runner" and van.Rank == "hauler" and boat.Rank == "captain" and plane.Rank == "kingpin")
		local courier = K.forRank("courier")
		check("couriers only carry backpacks", #courier == 1 and courier[1].Id == "backpack")
		check("a kingpin can take any job", #K.forRank("kingpin") == #Config.Jobs.Kinds)
		check("ranks gate job sizes", K.allows("runner", "car") and not K.allows("runner", "van") and K.allows("captain", "van")
			and not K.allows("captain", "plane") and K.allows("kingpin", "backpack"))
		check("contracts from before v0.4 are car jobs", K.of(nil).Id == "car" and K.allows("runner", nil) and not K.allows("courier", nil))
		check("backpacks are short runs only", K.hasTier(backpack, "Routine") and not K.hasTier(backpack, "High-value") and K.hasTier(car, "High-value"))
		check("vans, boats and planes need their vehicle", K.vehicle(van) == "Van" and K.vehicle(boat) == "Boat" and K.vehicle(plane) == "Plane"
			and K.vehicle(car) == nil and K.vehicle(backpack) == nil)
		check("bigger jobs pay more", K.payout(plane, 1000) > K.payout(boat, 1000) and K.payout(boat, 1000) > K.payout(van, 1000)
			and K.payout(van, 1000) > K.payout(car, 1000) and K.payout(car, 1000) == 1000 and K.payout(backpack, 1000) < 1000)
		check("and carry more", K.units(plane, 6) > K.units(van, 6) and K.units(van, 6) > K.units(car, 6) and K.units(car, 6) == 6 and K.units(backpack, 1) >= 1)
		check("a backpack draws less attention", K.risk(backpack, 1) < K.risk(car, 1) and K.risk(car, 1) == 1)
		check("Street Rep grows with the job", K.streetRep(car, "Routine") == Progression.gainFor("Routine")
			and K.streetRep(plane, "Routine") > K.streetRep(boat, "Routine") and K.streetRep(boat, "Routine") > K.streetRep(car, "Routine"))
		local all = { backpack = true, car = true, van = true, boat = true, plane = true }
		local first = K.pick({}, all, 0.99)
		local second = K.pick({ backpack = backpack.MinOnBoard }, all, 0.99)
		check("the board deals each size's minimum first", first and first.Id == "backpack" and second and second.Id == "car")
		local full = { backpack = 3, car = 3, van = 1, boat = 1, plane = 1 }
		local low, high = K.pick(full, all, 0), K.pick(full, all, 0.999)
		check("then by weight", low and low.Id == "backpack" and high and high.Id == "plane")
		local only = K.pick({}, { car = true }, 0.5)
		check("sizes with no routes aren't dealt", only and only.Id == "car" and K.pick({}, {}, 0.5) == nil)
		local D = Config.Jobs.Drop
		local zone = Vector3.new(100, 0, 100)
		check("a drop over the zone lands", (K.dropHits(Vector3.new(130, 200, 120), zone)))
		check("too far off misses", not (K.dropHits(Vector3.new(100 + D.Radius + 5, 100, 100), zone)))
		check("too high misses", not (K.dropHits(Vector3.new(100, D.MaxHeight + 10, 100), zone)))
		local T = Config.Vehicles.Types
		check("planes take off faster than they stall", T.Plane.TakeoffSpeed > T.Plane.StallSpeed and T.Plane.MaxSpeed > T.Plane.TakeoffSpeed)
		check("boats and planes need a rank", T.Boat.Rank == "captain" and T.Plane.Rank == "kingpin" and T.Sedan.Rank == nil)
		local craft = Config.Dealership.Craft
		check("and are sold, planes for the most", craft.Boat and craft.Plane and craft.Plane.Price > craft.Boat.Price
			and craft.Boat.Price > Config.Dealership.Cars[2].Price and craft.Plane.Repair < craft.Plane.Price)

		-- v0.6 boat routes keep to the water (MapBuilder's water grid)
		local WaterRoute = require(ReplicatedStorage.Shared.WaterRoute)
		local grid = WaterRoute.grid()
		check("the map has a water grid", grid ~= nil)
		local waterways = workspace.Map:FindFirstChild("Waterways")
		local function dockAt(name: string): Vector3?
			local holder = waterways and waterways:FindFirstChild(name)
			return if holder and holder:IsA("Model") then holder:GetPivot().Position else nil
		end
		local docks = { "Mill Creek Landing", "Boathouse Pier", "West Cove Buoy", "Southern Buoy", "Riverside Wharf" }
		local allFound, allWet, everyDock = true, true, true
		for i = 1, #docks - 1 do
			local a, b = dockAt(docks[i]), dockAt(docks[i + 1])
			if not a or not b then
				everyDock = false
				continue
			end
			local path = WaterRoute.find(a, b)
			if not path then
				allFound = false
				continue
			end
			-- every leg between the first and last open water stays on water
			for k = 3, #path - 1 do
				local from, to = path[k - 1], path[k]
				local n = math.max(1, math.ceil((to - from).Magnitude / 8))
				for s = 1, n - 1 do
					if not WaterRoute.isWater(from:Lerp(to, s / n)) then
						allWet = false
					end
				end
			end
		end
		check("boat docks are on the map", everyDock)
		check("there's a way by water between the docks", allFound)
		check("and it never crosses land", allWet)
		check("land isn't water", not WaterRoute.isWater(Vector3.new(0, 0, 0)) and WaterRoute.isWater(Vector3.new(1180, -8, -2700)))
	end

	-- v0.4 M4 live: the board's job sizes, rank gates, Courier backpacks and promotions, the van,
	-- boat and plane checks at the pickup, boat and plane physics, and plane drops.
	local function jobKindTests(services, player)
		local Jobs, P, Vehicles = services.JobService, services.ProgressionService, services.VehicleService
		local data = services.PlayerDataService.get(player)
		-- (jobs paid in goods leave goods behind, some hot; taken back at the end)
		local savedGoods = table.clone(data.goods)
		local CS = game:GetService("CollectionService")
		Jobs.debugFail(player)
		local function point(tag, name)
			for _, part in CS:GetTagged(tag) do
				if part.Name == name then
					return part
				end
			end
			return nil
		end
		local function deliverAt(contract)
			local part = point(Config.Tags.Dropoff, contract.dropoffName)
			teleport(player, part.Position)
			task.wait(0.2)
			Jobs.debugDropoff(player)
		end

		-- the board
		local counts = {}
		local labelled, boatPoints, planePoints = true, true, true
		for _, c in Jobs.debugFullBoard() do
			local kind = JobKinds.get(c.kind)
			counts[c.kind or "?"] = (counts[c.kind or "?"] or 0) + 1
			labelled = labelled and kind ~= nil and c.rank == kind.Rank
			if c.kind == "boat" then
				local a, b = point(Config.Tags.Pickup, c.pickupName), point(Config.Tags.Dropoff, c.dropoffName)
				boatPoints = boatPoints and a and b and a:GetAttribute("Kind") == "boat" and b:GetAttribute("Kind") == "boat"
			elseif c.kind == "plane" then
				planePoints = planePoints and point(Config.Tags.Pickup, c.pickupName):GetAttribute("Kind") == "plane" and point(Config.Tags.Dropoff, c.dropoffName):GetAttribute("Kind") == "plane"
			elseif c.kind then
				local a = point(Config.Tags.Pickup, c.pickupName)
				boatPoints = boatPoints and a and a:GetAttribute("Kind") == nil
			end
		end
		check("the board offers every job size", counts.backpack and counts.car and counts.van and counts.boat and counts.plane, counts)
		check("every contract says its size and rank", labelled)
		check("boat jobs run between docks, road jobs between road points", boatPoints)
		check("plane jobs fly from the airstrips to drop zones", planePoints)
		local boatRoutes = Jobs.debugOpenRoutes("boat")
		local planeRoutes = Jobs.debugOpenRoutes("plane")
		check("boats and planes have routes in more than one tier", boatRoutes.Routine and boatRoutes.Standard and planeRoutes.Routine and planeRoutes.Standard, { boatRoutes, planeRoutes })
		-- plane jobs go all over the map, a proper flight away, and the drops take turns (these
		-- aren't put up, so they're mostly of the one size the board is short of)
		local zones, nearest = 0, math.huge
		for _, list in planeRoutes do
			for _, route in list do
				zones += 1
				local a, b = point(Config.Tags.Pickup, route.pickup), point(Config.Tags.Dropoff, route.dropoff)
				nearest = math.min(nearest, (a.Position - b.Position).Magnitude)
			end
		end
		check("there are plenty of drop zones", zones >= 10, zones)
		check("all of them far from the airstrip they leave", nearest >= Config.Jobs.MinOpenDistance.plane, nearest)
		local drops, kinds, repeated, last = {}, 0, 0, nil
		for _ = 1, 24 do
			local c = Jobs.debugGenerate("plane")
			if c then
				repeated += if c.dropoffName == last then 1 else 0
				last = c.dropoffName
				if not drops[last] then
					drops[last] = true
					kinds += 1
				end
			end
		end
		check("plane drops keep changing", kinds >= 3 and repeated == 0, `{kinds} drops, {repeated} repeats`)

		-- a Courier: backpack jobs only, and a promotion to Runner
		local runner = Config.Progression.Ranks[2]
		P.debugSet(player, runner.StreetRep - 1, "courier")
		local car = Jobs.debugBoardWithTerms("disclosed")
		Jobs.debugSetDebt(player, car.syndicateId, 0)
		local ok, err = Jobs.debugAccept(player, car.id, true)
		check("a courier can't take a car job", not ok and typeof(err) == "string" and string.find(err, "Runner") ~= nil, err)
		check("and the board says so", not Jobs.debugCanTake(player, car))
		local pack = Jobs.debugBoardKind("backpack")
		Jobs.debugSetDebt(player, pack.syndicateId, 0)
		-- (a newcomer's standing with the syndicate: none, good or bad; put back afterwards)
		local Rep = services.ReputationService
		local savedRep = Rep.get(player, pack.syndicateId)
		Rep.add(player, pack.syndicateId, -savedRep)
		ok, err = Jobs.debugAccept(player, pack.id, true)
		check("but can take a backpack job", ok, err)
		Jobs.debugSetScam(player, false)
		check("a backpack needs no vehicle", Jobs.debugRefusal(player) == nil)
		Jobs.debugLoad(player)
		check("the cargo goes on the courier's back", player:GetAttribute("HasCargo") == true and player:GetAttribute("CargoOnBack") == true
			and player.Character:FindFirstChild("CargoBackpack") ~= nil and player:GetAttribute("CargoInBoot") ~= true)
		check("and draws less police attention", services.JobService.getCargoRisk(player) == pack.risk and pack.risk < 1, pack.risk)
		local done = data.contractsDone
		deliverAt(pack)
		check("delivered: the backpack comes off", Jobs.debugActive(player) == nil and player:GetAttribute("CargoOnBack") ~= true
			and player.Character:FindFirstChild("CargoBackpack") == nil and data.contractsDone == done + 1)
		check("Street Rep earned, and a promotion", P.streetRep(player) == runner.StreetRep - 1 + JobKinds.streetRep(JobKinds.get("backpack"), pack.tier)
			and P.rank(player).Id == "runner" and player:GetAttribute("Rank") == "runner", P.streetRep(player))
		-- (the syndicate may still want more reputation for it, but the rank is no longer the bar)
		ok, err = Jobs.debugAccept(player, car.id, true)
		check("a runner can take the car job now", ok or (typeof(err) == "string" and string.find(err, "jobs are for") == nil), err)
		Jobs.debugFail(player)
		Rep.add(player, pack.syndicateId, savedRep - Rep.get(player, pack.syndicateId))

		-- a dropped backpack comes back on the back
		pack = Jobs.debugBoardKind("backpack")
		Jobs.debugSetDebt(player, pack.syndicateId, 0)
		Jobs.debugAccept(player, pack.id)
		Jobs.debugLoad(player)
		Jobs.debugDrop(player, rootOf(player).Position)
		check("a dropped backpack is off the back", player:GetAttribute("CargoOnBack") ~= true)
		Jobs.debugRecover(player)
		check("and back on once recovered", player:GetAttribute("CargoOnBack") == true)
		Jobs.debugFail(player)
		check("a failed job takes the backpack too", player.Character:FindFirstChild("CargoBackpack") == nil)

		-- v0.6 boats and planes: a rank to buy one, owning one to take it out, and repairs
		local Dealer = services.DealershipService
		local savedCars, savedWrecked = table.clone(data.cars), table.clone(data.wrecked or {})
		data.cars.Boat, data.cars.Plane = nil, nil
		data.wrecked = {}
		P.debugSet(player, runner.StreetRep, "runner")
		local allowed, why = Vehicles.canTakeOut(player, "Boat")
		check("a runner can't take a boat out", not allowed and typeof(why) == "string" and string.find(why, "Captain") ~= nil, why)
		check("cars still go by the dealership", (Vehicles.canTakeOut(player, "Sedan")))
		Dealer.debugReset(player)
		services.EconomyService.grant(player, "clean", Config.Dealership.Craft.Boat.Price, "test")
		local bought, buyWhy = Dealer.buyCar(player, "Boat")
		check("nor buy one", not bought and typeof(buyWhy) == "string" and string.find(buyWhy, "Captain") ~= nil, buyWhy)
		P.debugSet(player, 900, "kingpin")
		allowed, why = Vehicles.canTakeOut(player, "Plane")
		check("a kingpin still has to own a plane", not allowed and typeof(why) == "string" and string.find(why, "own") ~= nil, why)
		local cleanBefore = services.EconomyService.balance(player, "clean")
		Dealer.debugReset(player)
		check("buying a boat takes the price in clean money", (Dealer.buyCar(player, "Boat"))
			and services.EconomyService.balance(player, "clean") == cleanBefore - Config.Dealership.Craft.Boat.Price)
		data.cars.Plane = true
		check("an owner takes boats and planes out", (Vehicles.canTakeOut(player, "Boat")) and (Vehicles.canTakeOut(player, "Plane")))
		check("but only at the office", not (Vehicles.takeOutCraft(player, "Boat")))
		Dealer.markWrecked(player, "Plane")
		allowed, why = Vehicles.canTakeOut(player, "Plane")
		check("a wrecked plane stays in until it's repaired", not allowed and typeof(why) == "string" and string.find(why, "repair") ~= nil, why)
		services.EconomyService.grant(player, "clean", Config.Dealership.Craft.Plane.Repair, "test")
		Dealer.debugReset(player)
		check("the repair puts it back", (Dealer.repair(player, "Plane")) and (Vehicles.canTakeOut(player, "Plane")))

		-- v0.10 the car kiosks in the parking lots: any car you own, onto a free bay
		local kiosks = CS:GetTagged(Config.Tags.CarKiosk)
		check("the parking lots have car kiosks", #kiosks >= 15, #kiosks)
		local screen, bays = nil, {}
		for _, k in kiosks do
			local found = {}
			for _, c in k:GetChildren() do
				if c.Name == "Bay" then
					table.insert(found, c)
				end
			end
			if #found == 2 then
				screen, bays = k, found
				break
			end
		end
		check("one with two bays", screen ~= nil)
		if screen then
			Vehicles.debugClearCooldown(player)
			check("away from a kiosk, nothing comes", not (Vehicles.takeOutAtKiosk(player, "Sedan")))
			teleport(player, screen.Position - screen.CFrame.LookVector * 3)
			task.wait(0.2)
			local savedVan = data.cars.Van
			data.cars.Van = nil
			check("a car you don't own doesn't come", not (Vehicles.takeOutAtKiosk(player, "Van")))
			data.cars.Van = savedVan
			check("nor a boat", not (Vehicles.takeOutAtKiosk(player, "Boat")))
			local function onBay(car: Model?): BasePart?
				for _, b in bays do
					local flat = (car and car:GetPivot().Position or Vector3.zero) - b.Position
					if car and Vector3.new(flat.X, 0, flat.Z).Magnitude < 3 then
						return b
					end
				end
				return nil
			end
			Vehicles.debugClearCooldown(player)
			local took, why = Vehicles.takeOutAtKiosk(player, "Sedan")
			local kioskCar = Vehicles.getPlayerCar(player)
			local firstBay = onBay(kioskCar)
			check("a car you own comes out onto a bay", took and firstBay ~= nil, why)
			-- your own car on the bay doesn't block it: it's put away
			Vehicles.debugClearCooldown(player)
			local tookAgain, whyAgain = Vehicles.takeOutAtKiosk(player, "Sedan")
			task.wait(0.3)
			local again = Vehicles.getPlayerCar(player)
			check("(again)", tookAgain, whyAgain)
			check("taking another puts the first away", kioskCar ~= nil and kioskCar.Parent == nil and again ~= nil and onBay(again) ~= nil)
		end

		-- v0.6 slots: a car and a craft at once; a craft replaces a craft, never the car
		local slotAt = rootOf(player).Position + Vector3.new(0, 4, 40)
		local slotCar = Vehicles.debugGive(player, "Sedan", CFrame.new(slotAt))
		local slotBoat = Vehicles.debugGive(player, "Boat", CFrame.new(1180, Config.Vehicles.Water.SurfaceY + 1, 300))
		check("a car and a boat can both be out", slotCar.Parent ~= nil and slotBoat.Parent ~= nil
			and Vehicles.getPlayerCar(player) == slotCar and Vehicles.getPlayerCraft(player) == slotBoat)
		local slotPlane = Vehicles.debugGive(player, "Plane", CFrame.new(1530, 5.3, 1450) * CFrame.Angles(0, -math.pi / 2, 0))
		check("a plane replaces the boat", slotBoat.Parent == nil and Vehicles.getPlayerCraft(player) == slotPlane)
		check("and leaves the car", slotCar.Parent ~= nil and Vehicles.getPlayerCar(player) == slotCar)
		local slotVan = Vehicles.debugGive(player, "Van", CFrame.new(slotAt))
		check("a van replaces the car and leaves the plane", slotCar.Parent == nil and slotPlane.Parent ~= nil and Vehicles.getPlayerCar(player) == slotVan)
		Vehicles.debugIdle(player, Config.Vehicles.Craft.IdleSeconds - 30)
		check("a plane left alone is only warned about first", slotPlane.Parent ~= nil)
		Vehicles.debugIdle(player, Config.Vehicles.Craft.IdleSeconds + 1)
		check("and put away once it's been left long enough", slotPlane.Parent == nil and Vehicles.getPlayerCraft(player) == nil and slotVan.Parent ~= nil)
		data.cars = savedCars
		data.wrecked = savedWrecked

		-- a van job: the contact won't load it into a sedan
		local vanJob = Jobs.debugBoardKind("van")
		Jobs.debugSetDebt(player, vanJob.syndicateId, 0)
		Jobs.debugAccept(player, vanJob.id)
		local pickup = point(Config.Tags.Pickup, vanJob.pickupName)
		teleport(player, pickup.Position + Vector3.new(6, 0, 0))
		Vehicles.debugGive(player, "Sedan", CFrame.new(pickup.Position + Vector3.new(0, 4, 18)))
		task.wait(0.2)
		check("a van job won't fit in a sedan", Jobs.debugRefusal(player) ~= nil and string.find(Jobs.debugRefusal(player), "van") ~= nil, Jobs.debugRefusal(player))
		Jobs.debugLoad(player)
		check("so nothing's loaded", select(2, Jobs.debugActive(player)) == false)
		Vehicles.debugGive(player, "Van", CFrame.new(pickup.Position + Vector3.new(0, 4, 18)))
		task.wait(0.2)
		check("a van will do", Jobs.debugRefusal(player) == nil)
		Jobs.debugLoad(player)
		check("and it's loaded", select(2, Jobs.debugActive(player)) == true)
		Jobs.debugFail(player)
		table.clear(data.debts)

		-- boats float, and run aground off the water
		local B = Config.Vehicles.Types.Boat
		local floatY = Config.Vehicles.Water.SurfaceY - B.Draft + B.Size.Y / 2
		local boat = Vehicles.debugGive(player, "Boat", CFrame.new(1180, floatY + 2, 300))
		task.wait(1.5)
		local chassis = boat.PrimaryPart
		check("a boat floats on the water", boat.Parent ~= nil and not boat:GetAttribute("Sinking") and math.abs(chassis.Position.Y - floatY) < 0.8, chassis.Position.Y)
		local start = chassis.Position
		Vehicles.setAIInput(boat, { throttle = 1, steer = 0 })
		task.wait(2.5)
		check("and goes when the throttle's open", (chassis.Position - start).Magnitude > 40 and not boat:GetAttribute("Sinking"), (chassis.Position - start).Magnitude)
		Vehicles.setAIInput(boat, nil)
		local beached = Vehicles.debugGive(player, "Boat", CFrame.new(980, 4, 300))
		task.wait(1)
		local beachedAt = beached.PrimaryPart.Position
		Vehicles.setAIInput(beached, { throttle = 1, steer = 0 })
		task.wait(1.5)
		check("on land it's stuck", beached.Parent ~= nil and (beached.PrimaryPart.Position - beachedAt).Magnitude < 6, (beached.PrimaryPart.Position - beachedAt).Magnitude)
		Vehicles.setAIInput(beached, nil)

		-- a boat job: dock to dock
		local boatJob = Jobs.debugBoardKind("boat")
		Jobs.debugSetDebt(player, boatJob.syndicateId, 0)
		Jobs.debugAccept(player, boatJob.id)
		Jobs.debugSetScam(player, false)
		pickup = point(Config.Tags.Pickup, boatJob.pickupName)
		teleport(player, pickup.Position)
		task.wait(0.2)
		check("a boat job needs a boat", Jobs.debugRefusal(player) ~= nil and string.find(Jobs.debugRefusal(player), "boat") ~= nil)
		Vehicles.debugGive(player, "Boat", CFrame.new(pickup.Position.X + 20, floatY, pickup.Position.Z))
		task.wait(0.3)
		check("one alongside the dock will do", Jobs.debugRefusal(player) == nil, Jobs.debugRefusal(player))
		Jobs.debugLoad(player)
		check("the boat's loaded", select(2, Jobs.debugActive(player)) == true)
		local rep = P.streetRep(player)
		done = data.contractsDone
		deliverAt(boatJob)
		check("delivered at the other dock, for more Street Rep", Jobs.debugActive(player) == nil and data.contractsDone == done + 1
			and P.streetRep(player) == rep + JobKinds.streetRep(JobKinds.get("boat"), boatJob.tier))
		table.clear(data.debts)

		-- planes take off, and one that stops dead has crashed
		local plane = Vehicles.debugGive(player, "Plane", CFrame.new(1530, 5.3, 1450) * CFrame.Angles(0, -math.pi / 2, 0))
		task.wait(1)
		local pc = plane.PrimaryPart
		local groundY = pc.Position.Y
		task.wait(0.5)
		local flat = Vector3.new(pc.AssemblyLinearVelocity.X, 0, pc.AssemblyLinearVelocity.Z).Magnitude
		check("a parked plane sits on its gear", plane.Parent ~= nil and not plane:GetAttribute("Sinking") and flat < 1
			and math.abs(pc.Position.Y - groundY) < 0.3, `{flat} {pc.Position.Y - groundY}`)
		Vehicles.setAIInput(plane, { throttle = 1, steer = 0, pitch = 0 })
		check("it builds up speed down the runway", waitFor(8, function()
			return pc.AssemblyLinearVelocity.Magnitude >= Config.Vehicles.Types.Plane.TakeoffSpeed
		end), pc.AssemblyLinearVelocity.Magnitude)
		Vehicles.setAIInput(plane, { throttle = 1, steer = 0, pitch = 1 })
		check("and climbs off it", waitFor(5, function()
			return pc.Position.Y > groundY + 40
		end), pc.Position.Y - groundY)
		-- turning: it rolls into a bank over a moment, not all at once, and levels out the same way
		local function bankDeg(): number
			local _, _, roll = pc.CFrame:ToEulerAnglesYXZ()
			return math.abs(math.deg(roll))
		end
		Vehicles.setAIInput(plane, { throttle = 1, steer = 1, pitch = 0 })
		task.wait(0.1)
		local early = bankDeg()
		task.wait(1.1)
		local full = bankDeg()
		check("a turn banks in gradually", early < 12 and full > 25, `{early} then {full}`)
		Vehicles.setAIInput(plane, { throttle = 1, steer = 0, pitch = 0 })
		task.wait(0.1)
		local easing = bankDeg()
		task.wait(1.2)
		check("and levels out gradually", easing > 15 and bankDeg() < 4, `{easing} then {bankDeg()}`)
		pc.AssemblyLinearVelocity = Vector3.zero
		check("a plane that stops dead is wrecked", waitFor(2, function()
			return plane:GetAttribute("Sinking") == true
		end))
		Vehicles.setAIInput(plane, nil)

		-- v0.6 landing help: a plane brought down hard over the runway still lands in one piece,
		-- whether it dives at full throttle or stalls in a banked turn
		local PT = Config.Vehicles.Types.Plane
		local function landsSafely(label: string, input: { throttle: number, steer: number, pitch: number }, prime: number)
			local lander = Vehicles.debugGive(player, "Plane", CFrame.new(1520, 140, 1450) * CFrame.Angles(0, -math.pi / 2, 0))
			local lc = lander.PrimaryPart
			lc.AssemblyLinearVelocity = lc.CFrame.LookVector * prime
			Vehicles.setAIInput(lander, input)
			local notSelf = RaycastParams.new()
			notSelf.FilterType = Enum.RaycastFilterType.Exclude
			notSelf.FilterDescendantsInstances = { lander }
			local landed = waitFor(20, function()
				local below = workspace:Raycast(lc.Position, Vector3.new(0, -12, 0), notSelf)
				return lander:GetAttribute("Sinking") == true or (below ~= nil and lc.Position.Y - lc.Size.Y / 2 - below.Position.Y <= PT.RideHeight + 0.6)
			end)
			task.wait(1)
			check(label, landed and lander.Parent ~= nil and lander:GetAttribute("Sinking") ~= true, `{lander:GetAttribute("Sinking")} {lc.Position}`)
			Vehicles.setAIInput(lander, nil)
		end
		-- v0.11 on the ground: it rolls over a hill without digging in, and S backs it up from a
		-- standstill, but doesn't after braking to one; no fuel closes the throttle
		do
			local wedge = Instance.new("WedgePart")
			wedge.Anchored = true
			wedge.Size = Vector3.new(60, 14, 90)
			wedge.CFrame = CFrame.new(1640, 7.4, 1450) * CFrame.Angles(0, math.pi / 2, 0)
			wedge.Parent = workspace
			local roller = Vehicles.debugGive(player, "Plane", CFrame.new(1530, 5.3, 1450) * CFrame.Angles(0, -math.pi / 2, 0))
			local rc = roller.PrimaryPart
			task.wait(0.5)
			-- (the wedge climbs toward its back, +Z in its own frame)
			local uphill = wedge.CFrame:VectorToWorldSpace(Vector3.zAxis).X > 0
			check("the test ramp climbs the way the plane rolls", uphill)
			Vehicles.setAIInput(roller, { throttle = 0.6, steer = 0, pitch = 0 })
			task.wait(1)
			Vehicles.setAIInput(roller, { throttle = 0, steer = 0, pitch = 0 })
			check("a plane rolls up a slope", waitFor(8, function()
				return rc.Position.Y > 13 and rc.AssemblyLinearVelocity.Magnitude > 20
			end), `{rc.Position} at {rc.AssemblyLinearVelocity.Magnitude}`)
			wedge:Destroy()
			roller = Vehicles.debugGive(player, "Plane", CFrame.new(1700, 5.3, 1450) * CFrame.Angles(0, -math.pi / 2, 0))
			rc = roller.PrimaryPart
			task.wait(0.5)
			Vehicles.setAIInput(roller, { throttle = 1, steer = 0, pitch = 0 })
			task.wait(0.5)
			Vehicles.setAIInput(roller, { throttle = -1, steer = 0, pitch = 0 })
			task.wait(3)
			local stopped = rc.Position.X
			task.wait(0.5)
			check("S brakes it to a stop, and it stays there", math.abs(rc.Position.X - stopped) < 0.5, rc.Position.X - stopped)
			Vehicles.setAIInput(roller, { throttle = 0, steer = 0, pitch = 0 })
			task.wait(0.2)
			Vehicles.setAIInput(roller, { throttle = -1, steer = 0, pitch = 0 })
			task.wait(1.5)
			check("S again backs it up", rc.Position.X < stopped - 6, rc.Position.X - stopped)
			Vehicles.setAIInput(roller, { throttle = 1, steer = 0, pitch = 0 })
			task.wait(1.5)
			local going = rc.AssemblyLinearVelocity.X
			Vehicles.setAIInput(roller, { throttle = 1, steer = 0, pitch = 0, cut = true })
			check("W takes it forward again, until the fuel's gone", going > 5 and waitFor(5, function()
				return rc.AssemblyLinearVelocity.Magnitude < 1
			end), going)
			Vehicles.setAIInput(roller, nil)
		end
		landsSafely("a full-throttle dive onto the runway lands safely", { throttle = 1, steer = 0, pitch = -1 }, PT.MaxSpeed)
		landsSafely("so does a slow banked stall", { throttle = 0, steer = 1, pitch = 0 }, PT.StallSpeed - 10)
		-- (the crash above marked the tester's plane wrecked)
		data.wrecked = table.clone(savedWrecked)

		-- plane drops: on target delivers, off target loses it
		local function planeJob()
			local job = Jobs.debugBoardKind("plane")
			Jobs.debugSetDebt(player, job.syndicateId, 0)
			Jobs.debugAccept(player, job.id)
			Jobs.debugSetScam(player, false)
			local apron = point(Config.Tags.Pickup, job.pickupName)
			teleport(player, apron.Position)
			-- (on the runway beside whichever airfield's apron the job leaves from)
			Vehicles.debugGive(player, "Plane", CFrame.new(apron.Position.X - 70, groundY, apron.Position.Z + 55) * CFrame.Angles(0, -math.pi / 2, 0))
			task.wait(0.3)
			return job
		end
		local dropJob = planeJob()
		check("the plane on the runway is close enough to load", Jobs.debugRefusal(player) == nil, Jobs.debugRefusal(player))
		Jobs.debugLoad(player)
		check("the plane's loaded", select(2, Jobs.debugActive(player)) == true)
		local zone = point(Config.Tags.Dropoff, dropJob.dropoffName)
		rep = P.streetRep(player)
		done = data.contractsDone
		check("a drop over the zone is on target", Jobs.debugAirDrop(player, zone.Position + Vector3.new(30, 180, -20)) == true)
		check("and can't be dropped twice", Jobs.debugAirDrop(player, zone.Position + Vector3.new(30, 180, -20)) == nil)
		check("the crate lands and the job's done", waitFor(Config.Jobs.Drop.FallSeconds + 2, function()
			return Jobs.debugActive(player) == nil
		end) and data.contractsDone == done + 1 and P.streetRep(player) == rep + JobKinds.streetRep(JobKinds.get("plane"), dropJob.tier))
		planeJob()
		Jobs.debugLoad(player)
		done = data.contractsDone
		check("a drop far off target misses", Jobs.debugAirDrop(player, zone.Position + Vector3.new(Config.Jobs.Drop.Radius + 300, 120, 0)) == false)
		check("and the job's lost", waitFor(Config.Jobs.Drop.FallSeconds + 2, function()
			return Jobs.debugActive(player) == nil
		end) and data.contractsDone == done)
		Jobs.debugDropCargo(player)
		check("dropping needs a job in a plane", Jobs.debugActive(player) == nil)

		-- what the runs put on file (informants, patterns, the abandoned vehicles) would set the
		-- police on the player in the tests after these
		table.clear(data.debts)
		Vehicles.impound(player)
		for key, n in table.clone(data.goods) do
			if n > (savedGoods[key] or 0) then
				services.GoodsService.take(player, key, n - (savedGoods[key] or 0))
			end
		end
		services.WitnessService.debugReset(player)
		services.EvidenceService.debugClear(player)
		services.HeatService.clear(player)
		services.PoliceService.debugReset(player)
	end

	-- v0.4 M5: crash pads, perks and lieutenants (pure).
	local function crewRuleTests()
		local CC = Config.Crew
		local pad = { place = "", paidUntil = 0, dirtyRent = 0, stash = { dirty = 0, items = {}, goods = {} } }
		check("no pad, no rent", not Crew.rented(pad, 1000))
		Crew.payRent(pad, "motel", 1000, false)
		check("rent buys a day", Crew.rented(pad, 1000) and pad.paidUntil == 1000 + CC.RentSeconds and pad.dirtyRent == 0)
		Crew.payRent(pad, "motel", 2000, true)
		check("paying again extends it", pad.paidUntil == 1000 + 2 * CC.RentSeconds)
		check("dirty rent is remembered", pad.dirtyRent == CC.CrashPads.motel.Rent)
		check("and runs out", not Crew.rented(pad, pad.paidUntil + 1))
		Crew.payRent(pad, "apartment", 3000, false)
		check("a new place starts fresh", pad.place == "apartment" and pad.paidUntil == 3000 + CC.RentSeconds)
		check("raids get likelier with dirty rent", Crew.raidChance(pad) > 0 and Crew.raidChance({ place = "motel", paidUntil = 0, dirtyRent = 0, stash = pad.stash }) == 0)
		check("but not certain", Crew.raidChance({ place = "motel", paidUntil = 0, dirtyRent = 1e9, stash = pad.stash }) == CC.MaxRaidChance)
		local stash = { dirty = 1000, items = { plates = 2 }, goods = { ["watch:hot"] = 3 } }
		check("the stash counts its things", Crew.units(stash) == 5)
		local cashRoom, slots = Crew.room(stash, "motel")
		check("and how much more fits", cashRoom == CC.CrashPads.motel.StashCash - 1000 and slots == CC.CrashPads.motel.StashSlots - 5)
		check("an apartment holds more than a motel room", CC.CrashPads.apartment.StashCash > CC.CrashPads.motel.StashCash
			and CC.CrashPads.apartment.StashSlots > CC.CrashPads.motel.StashSlots and CC.CrashPads.apartment.Rent > CC.CrashPads.motel.Rent)

		local trusted = Crew.perk("trusted")
		check("perks come from reputation with several syndicates", trusted ~= nil
			and not Crew.earns(trusted, { marlow = 100 }) and Crew.earns(trusted, { marlow = trusted.Reputation, saltline = trusted.Reputation }))
		local new = Crew.newPerks({ marlow = 50, saltline = 50, ridgeback = 50 }, { trusted = true })
		local ids = {}
		for _, perk in new do
			ids[perk.Id] = true
		end
		check("every perk in reach, except ones already earned", ids.ghost and ids.neutral and ids.fixer and not ids.trusted)
		check("Neutral Ground needs all three", not Crew.earns(Crew.perk("neutral"), { marlow = 99, saltline = 99 }))

		local L = CC.Lieutenant
		check("syndicates offer positions to the close and the senior", #Crew.offers({ marlow = L.Reputation, saltline = 0 }, L.Rank, "") == 1
			and #Crew.offers({ marlow = L.Reputation }, "runner", "") == 0 and #Crew.offers({ marlow = L.Reputation }, L.Rank, "saltline") == 0)
		check("a lieutenant's own jobs pay more", Crew.pay(1000, "marlow", "marlow") == math.floor(1000 * (1 + L.PayBonus)) and Crew.pay(1000, "saltline", "marlow") == 1000)
		check("other syndicates' work earns less reputation", Crew.repGain(4, "saltline", "marlow", false) == math.floor(4 * L.RivalRepFactor)
			and Crew.repGain(4, "marlow", "marlow", false) == 4 and Crew.repGain(4, "saltline", "", false) == 4)
		check("unless on Neutral Ground", Crew.repGain(4, "saltline", "marlow", true) == 4)
		check("losses aren't halved", Crew.repGain(-6, "saltline", "marlow", false) == -6)
		check("a Fixer's cut", Crew.brokerCut(1000) == math.floor(1000 * (Crew.perk("fixer") :: any).Cut))
	end

	-- v0.4 M5 live: renting and paying in dirty cash, the stash at the door, raids, spawning at
	-- the pad, perks from reputation, Ghost, lieutenant pay and penalties, and Fixer brokering.
	local function crewTests(services, player)
		local CrewS, Economy, Rep, Jobs = services.CrewService, services.EconomyService, services.ReputationService, services.JobService
		local data = services.PlayerDataService.get(player)
		local saved = {
			pad = data.crashPad,
			perks = table.clone(data.perks),
			lieutenant = data.lieutenant,
			rep = table.clone(data.reputation),
			goods = table.clone(data.goods),
			inventory = table.clone(data.inventory),
		}
		data.crashPad = { place = "", paidUntil = 0, dirtyRent = 0, stash = { dirty = 0, items = {}, goods = {} } }
		table.clear(data.perks)
		data.lieutenant = ""
		Jobs.debugFail(player)
		services.EvidenceService.debugClear(player)
		local CC = Config.Crew
		local function setRep(id, value)
			Rep.add(player, id, value - Rep.get(player, id))
		end

		-- renting
		Economy.grant(player, "clean", 20000, "test")
		local clean = Economy.balance(player, "clean")
		local ok, err = CrewS.rent(player, "motel", "clean")
		check("renting a motel room from the bank", ok and Economy.balance(player, "clean") == clean - CC.CrashPads.motel.Rent, err)
		check("the phone knows where you live", player:GetAttribute("CrashPad") == "motel" and (player:GetAttribute("CrashPadUntil") or 0) > os.time())
		check("clean rent leaves no trail", data.crashPad.dirtyRent == 0 and #services.EvidenceService.pieces(player) == 0)
		check("rent for somewhere that doesn't exist is refused", not (CrewS.rent(player, "castle", "clean")))
		check("rent in monopoly money is refused", not (CrewS.rent(player, "motel", "gold")))
		Economy.grant(player, "dirty", 20000, "test")
		local dirty = Economy.balance(player, "dirty")
		ok = CrewS.rent(player, "motel", "dirty")
		check("cash rent works", ok and Economy.balance(player, "dirty") == dirty - CC.CrashPads.motel.Rent)
		check("but leaves a trail", data.crashPad.dirtyRent == CC.CrashPads.motel.Rent and #services.EvidenceService.pieces(player) == 1)

		-- the stash at the door
		local door
		for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.CrashPad) do
			if part.Name == "motel" then
				door = part
			end
		end
		check("the map has the motel room's door", door ~= nil)
		teleport(player, door.Position + door.CFrame.LookVector * 40)
		task.wait(0.2)
		local done, why = CrewS.stash(player, "put")
		check("the stash is at the door", not done and why == "Get to your door first", why)
		teleport(player, door.Position + door.CFrame.LookVector * 4)
		task.wait(0.2)
		table.clear(data.goods)
		table.clear(data.inventory)
		services.GoodsService.add(player, "watch:hot", 2)
		data.inventory.plates = 1
		dirty = Economy.balance(player, "dirty")
		done = CrewS.stash(player, "put")
		local cashIn = math.min(dirty, CC.CrashPads.motel.StashCash)
		check("stashing takes cash, goods and gear", done and data.crashPad.stash.dirty == cashIn and Economy.balance(player, "dirty") == dirty - cashIn
			and data.crashPad.stash.goods["watch:hot"] == 2 and data.crashPad.stash.items.plates == 1 and data.goods["watch:hot"] == nil and data.inventory.plates == nil)
		check("hot goods in the stash don't hold heat up", player:GetAttribute("HotGoods") == 0)
		CrewS.debugRaid(player, false)
		check("an arrest leaves the stash alone", not CrewS.debugJailed(player) and data.crashPad.stash.dirty == cashIn)
		done = CrewS.stash(player, "take")
		check("emptying it hands it all back", done and Economy.balance(player, "dirty") == dirty and data.goods["watch:hot"] == 2 and data.inventory.plates == 1
			and Crew.units(data.crashPad.stash) == 0 and data.crashPad.stash.dirty == 0)
		CrewS.stash(player, "put")
		CrewS.debugRaid(player, true)
		check("unless the landlord talks: a raid takes it", CrewS.debugJailed(player) and data.crashPad.stash.dirty == 0 and Crew.units(data.crashPad.stash) == 0)
		check("and the landlord forgets", data.crashPad.dirtyRent == 0)

		-- spawning at the pad
		teleport(player, door.Position + door.CFrame.LookVector * 300)
		CrewS.debugCharacter(player)
		check("you spawn at your door", (rootOf(player).Position - door.Position).Magnitude < 10, (rootOf(player).Position - door.Position).Magnitude)
		-- a bigger stash won't move into a smaller place
		CrewS.rent(player, "apartment", "clean")
		data.crashPad.stash.dirty = CC.CrashPads.motel.StashCash + 1
		ok, err = CrewS.rent(player, "motel", "clean")
		check("a big stash won't fit in a motel room", not ok and typeof(err) == "string" and string.find(err, "fit") ~= nil, err)
		data.crashPad.stash.dirty = 0

		-- perks
		setRep("marlow", 50)
		setRep("saltline", 50)
		setRep("ridgeback", 0)
		local new = CrewS.checkPerks(player)
		check("reputation with two syndicates earns perks", data.perks.trusted and data.perks.ghost and data.perks.fixer and not data.perks.neutral, #new)
		check("the phone hears about them", string.find(player:GetAttribute("Perks") or "", "fixer") ~= nil)
		check("and they're only handed out once", #CrewS.checkPerks(player) == 0)
		-- Ghost: evidence fades faster
		services.EvidenceService.debugClear(player)
		services.EvidenceService.add(player, { kind = "debug", strength = 40 })
		services.EvidenceService.debugFade(player, Config.Evidence.OnlineHalfLife)
		local ghosted = services.EvidenceService.pieces(player)[1]
		data.perks.ghost = nil
		services.EvidenceService.debugClear(player)
		services.EvidenceService.add(player, { kind = "debug", strength = 40 })
		services.EvidenceService.debugFade(player, Config.Evidence.OnlineHalfLife)
		local plain = services.EvidenceService.pieces(player)[1]
		check("Ghost: the evidence on you fades faster", ghosted and plain and ghosted.strength < plain.strength - 1, `{ghosted and ghosted.strength} vs {plain and plain.strength}`)
		services.EvidenceService.debugClear(player)
		data.perks.ghost = true

		-- lieutenants
		setRep("marlow", CC.Lieutenant.Reputation)
		local view = CrewS.view(player)
		local offered = false
		for _, offer in view.offers do
			offered = offered or offer.id == "marlow"
		end
		check("a close syndicate offers a lieutenant position", offered)
		check("an offer that isn't on the table is refused", not (CrewS.lieutenant(player, "accept", "saltline")))
		ok = CrewS.lieutenant(player, "accept", "marlow")
		check("sworn in", ok and data.lieutenant == "marlow" and player:GetAttribute("Lieutenant") == "marlow")
		check("and no more offers", #CrewS.view(player).offers == 0)
		local function deliver(syndicateId)
			local contract = Jobs.debugBoardWithTerms("disclosed", syndicateId)
			Jobs.debugSetDebt(player, syndicateId, 0)
			Jobs.debugAccept(player, contract.id)
			Jobs.debugSetScam(player, false)
			Jobs.debugLoad(player)
			for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
				if part.Name == contract.dropoffName then
					teleport(player, part.Position)
				end
			end
			task.wait(0.2)
			local cash, rep = Economy.balance(player, "dirty"), Rep.get(player, syndicateId)
			Jobs.debugDropoff(player)
			return contract, Economy.balance(player, "dirty") - cash, Rep.get(player, syndicateId) - rep
		end
		services.RetaliationService.debugSetRivalChance(0)
		local contract, paid = deliver("marlow")
		check("their jobs pay a lieutenant more", paid == Crew.pay(contract.payout, "marlow", "marlow"), `{paid} for {contract.payout}`)
		setRep("saltline", 30)
		local rival, _, gained = deliver("saltline")
		check("other syndicates' work earns less reputation", gained == Crew.repGain(Reputation.gainFor(rival.tier), "saltline", "marlow", false), gained)
		data.perks.neutral = true
		rival, _, gained = deliver("saltline")
		check("on Neutral Ground it doesn't", gained == Reputation.gainFor(rival.tier), gained)
		local before = Rep.get(player, "marlow")
		ok = CrewS.lieutenant(player, "quit")
		check("quitting costs reputation with them", ok and data.lieutenant == "" and Rep.get(player, "marlow") == Reputation.clamp(before + CC.Lieutenant.QuitRep))

		-- Fixer: broker a contract for a cut
		Jobs.debugBrokerReset(player)
		local job = Jobs.debugBoardWithTerms("disclosed")
		local cash = Economy.balance(player, "dirty")
		local brokered, text = Jobs.debugBroker(player, job.id, true)
		check("a Fixer brokers a job", brokered, text)
		local onBoard = false
		for _, c in Jobs.debugFullBoard() do
			onBoard = onBoard or c.id == job.id
		end
		check("it leaves the board", not onBoard)
		check("and pays the cut", Economy.balance(player, "dirty") > cash and Economy.balance(player, "dirty") - cash <= job.payout, Economy.balance(player, "dirty") - cash)
		local again = Jobs.debugBoardWithTerms("disclosed")
		brokered, text = Jobs.debugBroker(player, again.id)
		check("one now and then", not brokered and typeof(text) == "string" and string.find(text, "free") ~= nil, text)
		data.perks.fixer = nil
		Jobs.debugBrokerReset(player)
		check("only a Fixer brokers", not (Jobs.debugBroker(player, again.id)))
		-- (v0.4 M6) and only work the Fixer's rank could do
		data.perks.fixer = true
		Jobs.debugBrokerReset(player)
		local plane = Jobs.debugBoardKind("plane")
		services.ProgressionService.debugSet(player, Config.Progression.Ranks[2].StreetRep, "runner")
		brokered, text = Jobs.debugBroker(player, plane.id)
		check("a Runner can't broker a plane drop", not brokered and typeof(text) == "string" and string.find(text, "Kingpin") ~= nil, text)
		services.ProgressionService.debugSet(player, 900, "kingpin")
		data.perks.fixer = nil

		-- put it all back
		Jobs.debugBrokerReset(player)
		services.RetaliationService.debugSetRivalChance(nil)
		data.crashPad = saved.pad
		table.clear(data.perks)
		for k, v in saved.perks do
			data.perks[k] = v
		end
		data.lieutenant = saved.lieutenant
		for id, score in saved.rep do
			setRep(id, score)
		end
		table.clear(data.goods)
		for k, v in saved.goods do
			data.goods[k] = v
		end
		services.GoodsService.take(player, "watch:hot", 0)
		table.clear(data.inventory)
		for k, v in saved.inventory do
			data.inventory[k] = v
		end
		table.clear(data.debts)
		services.EvidenceService.debugClear(player)
		services.WitnessService.debugReset(player)
		services.HeatService.clear(player)
		CrewS.checkPerks(player)
	end

	-- v0.4 M6: the balance the numbers are meant to keep (the simulation behind them is in the
	-- design doc's v0.4 section).
	local function balanceTests()
		local K, P = JobKinds, Config.Progression.Ranks
		local function jobsFor(fromRank, toRank, kind, tier)
			local need = P[toRank].StreetRep - P[fromRank].StreetRep
			return math.ceil(need / K.streetRep(K.get(kind) :: any, tier))
		end
		local toRunner = jobsFor(1, 2, "backpack", "Routine")
		local toHauler = jobsFor(2, 3, "car", "High-value")
		local toCaptain = jobsFor(3, 4, "van", "High-value")
		local toKingpin = jobsFor(4, 5, "boat", "High-value")
		check("a Courier is a Runner after about five backpack jobs", toRunner >= 4 and toRunner <= 6, toRunner)
		check("each rank after takes more work than the last", toHauler < toCaptain and toCaptain < toKingpin, `{toHauler} {toCaptain} {toKingpin}`)
		check("but no rank takes more than 40 of its best jobs", toKingpin <= 40, toKingpin)
		-- money: every size pays more than the one below, and the top two aren't far apart
		local last = 0
		local rising = true
		for _, kind in Config.Jobs.Kinds do
			rising = rising and kind.PayScale > last
			last = kind.PayScale
		end
		check("every job size pays more than the one below", rising)
		-- v0.6 boats and planes are bought, so they pay well; each pays for itself in a fair number
		-- of its best runs (a High-value job at the middle of its range)
		check("a plane drop pays clearly more than a boat run", K.get("plane").PayScale / K.get("boat").PayScale >= 1.25)
		local best = Config.Jobs.Tiers[#Config.Jobs.Tiers]
		local function runsToPayOff(kind: string, vehicle: string): number
			return Config.Dealership.Craft[vehicle].Price / K.payout(K.get(kind) :: any, (best.Payout[1] + best.Payout[2]) / 2, best.Name)
		end
		local boatRuns, planeRuns = runsToPayOff("boat", "Boat"), runsToPayOff("plane", "Plane")
		check("a boat pays for itself in 2 to 25 runs, a plane in more", boatRuns >= 2 and boatRuns <= 25 and planeRuns > boatRuns and planeRuns <= 30, `{boatRuns} {planeRuns}`)
		-- skims: one unit is a warning even for the most vengeful; greed is a fine from anyone
		local mostVengeful, leastVengeful = 0, 1
		for _, syndicate in require(ServerScriptService.Server.Jobs.Syndicates).List do
			mostVengeful = math.max(mostVengeful, syndicate.vengefulness)
			leastVengeful = math.min(leastVengeful, syndicate.vengefulness)
		end
		check("a small skim's first catch is only a warning", Retaliation.levelFor(Retaliation.caughtScore(1 / 5, mostVengeful)) == Retaliation.WARNING)
		check("a greedy skim's first catch is at least a fine, from anyone", Retaliation.levelFor(Retaliation.caughtScore(0.9, leastVengeful)) >= Retaliation.FINE)
		check("and the most vengeful send a crew", Retaliation.levelFor(Retaliation.caughtScore(0.8, mostVengeful)) >= Retaliation.SQUAD)
		-- crash pads: a day's rent is a few jobs' pay, and cash rent is a risk, not a certainty
		local CC = Config.Crew
		local tiers = Config.Jobs.Tiers
		local routine = (tiers[1].Payout[1] + tiers[1].Payout[2]) / 2
		local high = (tiers[3].Payout[1] + tiers[3].Payout[2]) / 2
		check("a motel room costs a handful of Courier jobs", CC.CrashPads.motel.Rent <= 5 * K.payout(K.get("backpack") :: any, routine))
		check("an apartment a handful of Runner jobs", CC.CrashPads.apartment.Rent <= 5 * K.payout(K.get("car") :: any, high))
		check("one cash rent on the apartment is under a 1-in-4 raid",
			Crew.raidChance({ place = "apartment", paidUntil = 0, dirtyRent = CC.CrashPads.apartment.Rent, stash = { dirty = 0, items = {}, goods = {} } }) < 0.25)
		-- perks and positions are a bonus, not a replacement for doing the work
		local fixer = Crew.perk("fixer") :: any
		check("a broker's cut is well under the job's pay", fixer.Cut <= 0.2 and fixer.CooldownSeconds >= 3 * fixer.BrokerSeconds)
		check("a lieutenant's bonus is modest", CC.Lieutenant.PayBonus <= 0.25 and CC.Lieutenant.RivalRepFactor >= 0.5)
	end

	-- v0.6 the garage's tires and brakes: what they do to the car (pure), and fitting them (live).
	local function garageTests(services, player)
		local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)
		local PARTS = Config.Dealership.Parts
		local OFF = Config.Vehicles.Offroad
		local stock = Config.Vehicles.Types.Sedan
		local function tuned(attributes: { [string]: any })
			local car = Instance.new("Model")
			for key, value in attributes do
				car:SetAttribute(key, value)
			end
			local t = VehiclePhysics.withParts(car, stock)
			car:Destroy()
			return t
		end
		check("a car with no parts drives stock", tuned({}) == stock)
		local offroad, sports, brakes = tuned({ Tires = "offroad" }), tuned({ Tires = "sports" }), tuned({ Brakes = true })
		check("off-road tires are faster on grass and sand", offroad.MaxSpeed * (offroad.OffroadSpeedFactor or 0) > 1.8 * stock.MaxSpeed * OFF.SpeedFactor
			and (offroad.OffroadAccelFactor or 0) > OFF.AccelFactor)
		check("for a little top speed on the road", offroad.MaxSpeed < stock.MaxSpeed and offroad.MaxSpeed >= 0.9 * stock.MaxSpeed)
		check("sports tires turn sharper and grip harder", sports.TurnRate > stock.TurnRate and sports.Grip > stock.Grip and sports.MaxSpeed == stock.MaxSpeed)
		check("but bog down off-road", (sports.OffroadSpeedFactor or 1) < OFF.SpeedFactor)
		check("brakes stop harder", brakes.Brake > stock.Brake and brakes.TurnRate == stock.TurnRate)
		check("parts don't touch boats", VehiclePhysics.withParts(Instance.new("Model"), Config.Vehicles.Types.Boat) == Config.Vehicles.Types.Boat)

		local Dealer, Vehicles = services.DealershipService, services.VehicleService
		local CollectionService = game:GetService("CollectionService")
		local data = services.PlayerDataService.get(player)
		local saved = { dirty = data.dirtyCash, mods = data.mods }
		data.mods = {}
		data.dirtyCash = PARTS.offroad.Price + PARTS.sports.Price + PARTS.brakes.Price + PARTS.offroad.Price
		local garage = CollectionService:GetTagged(Config.Tags.ChopShop)[1]
		if not garage then
			check("the map has the garage", false)
			return
		end
		teleport(player, garage.Position)
		task.wait(0.2)
		Dealer.debugReset(player)
		check("off-road tires are fitted for dirty cash", (Dealer.buyMod(player, "Sedan", "offroad")) and Dealer.hasMod(player, "Sedan", "offroad")
			and data.dirtyCash == PARTS.sports.Price + PARTS.brakes.Price + PARTS.offroad.Price)
		Dealer.debugReset(player)
		check("sports tires replace them", (Dealer.buyMod(player, "Sedan", "sports")) and Dealer.hasMod(player, "Sedan", "sports")
			and not Dealer.hasMod(player, "Sedan", "offroad"))
		Dealer.debugReset(player)
		check("brakes go on as well", (Dealer.buyMod(player, "Sedan", "brakes")) and Dealer.hasMod(player, "Sedan", "brakes") and Dealer.hasMod(player, "Sedan", "sports"))
		local view = Dealer.view(player)
		check("the garage shows what's fitted", view.cars[1].mods.sports == true and view.cars[1].mods.brakes == true and view.cars[1].mods.offroad == false)
		local spot = garage.Position + Vector3.new(0, 3, 30)
		local car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot), 2)
		check("the car comes with its parts", car:GetAttribute("Tires") == "sports" and car:GetAttribute("Brakes") == true)
		Dealer.debugReset(player)
		check("tires fitted while it's out go straight on", (Dealer.buyMod(player, "Sedan", "offroad")) and car:GetAttribute("Tires") == "offroad")
		Dealer.debugReset(player)
		check("no parts for boats, nor parts the garage doesn't sell", not Dealer.buyMod(player, "Boat", "offroad") and not Dealer.buyMod(player, "Sedan", "nitro"))

		-- v0.10 supercars: sold at Joule Exotics, and tuned at the garage
		local K, Cop = Config.Vehicles.Types.Kestrel, Config.Vehicles.Types.Police
		check("supercars are sold at Joule Exotics, the rest at Pinehaven Motors", Dealer.shopOf("Kestrel") == "Joule Exotics"
			and Dealer.shopOf("Voltaic") == "Joule Exotics" and Dealer.shopOf("Van") == "Pinehaven Motors")
		local desk
		for _, part in CollectionService:GetTagged(Config.Tags.Dealer) do
			if part:GetAttribute("Shop") == "Joule Exotics" then
				desk = part
			end
		end
		check("Joule Exotics has a counter", desk ~= nil)
		if desk then
			teleport(player, desk.Position)
			task.wait(0.2)
			local _, shop = Dealer.counterAt(player)
			check("standing at it, that's the shop", shop == "Joule Exotics", shop)
			teleport(player, garage.Position)
			task.wait(0.2)
		end
		local savedKestrel = data.cars.Kestrel
		data.cars.Kestrel = nil
		Dealer.debugReset(player)
		check("you can't tune a supercar you don't own", not Dealer.buyMod(player, "Kestrel", "tune"))
		data.cars.Kestrel = true
		data.dirtyCash = PARTS.tune.Price + PARTS.aero.Price
		Dealer.debugReset(player)
		check("a sedan can't take the engine tune", not Dealer.buyMod(player, "Sedan", "tune"))
		Dealer.debugReset(player)
		check("a supercar gets the engine tune", (Dealer.buyMod(player, "Kestrel", "tune")) and Dealer.hasMod(player, "Kestrel", "tune"))
		Dealer.debugReset(player)
		check("and the aero kit", (Dealer.buyMod(player, "Kestrel", "aero")) and data.dirtyCash == 0)
		local super = Vehicles.debugGive(player, "Kestrel", CFrame.new(spot), 1)
		local wingShown = true
		for _, p in super:GetChildren() do
			if p:IsA("BasePart") and string.sub(p.Name, 1, 8) == "AeroWing" then
				wingShown = wingShown and p.Transparency == 0
			end
		end
		check("it comes out tuned, its wing showing", super:GetAttribute("Tune") == true and super:GetAttribute("Aero") == true and wingShown)
		local fitted = VehiclePhysics.withParts(super, K)
		check("faster, quicker and grippier for it", fitted.MaxSpeed > K.MaxSpeed and fitted.Acceleration > K.Acceleration and fitted.Grip > K.Grip)
		check("even stock, a supercar outruns a patrol car", K.MaxSpeed > Cop.MaxSpeed and K.Acceleration > Cop.Acceleration)
		data.cars.Kestrel = savedKestrel
		data.dirtyCash, data.mods = saved.dirty, saved.mods
		player:SetAttribute("DirtyCash", saved.dirty)
		Dealer.debugReset(player)
		-- a fresh car with the player's own parts
		Vehicles.debugGive(player, "Sedan", CFrame.new(spot), 2)
	end

	-- v0.7: Joule Junction's roads and contracts, and robbing it.
	local function jouleTests(services, player)
		local CollectionService = game:GetService("CollectionService")
		local Goods = require(ServerScriptService.Server.Market.Goods)
		local RoadGraph = require(ServerScriptService.Server.Navigation.RoadGraph)
		local Robbery, Jobs, Heat, GoodsService = services.RobberyService, services.JobService, services.HeatService, services.GoodsService
		local ROB = Config.Robbery
		local data = services.PlayerDataService.get(player)

		-- contracts
		local points = {}
		for _, tag in { Config.Tags.Pickup, Config.Tags.Dropoff } do
			for _, part in CollectionService:GetTagged(tag) do
				if part:GetAttribute("District") == "Joule Junction" then
					table.insert(points, part)
				end
			end
		end
		check("Joule Junction has two pickups and two dropoffs", #points == 4, #points)
		local plain, rich = Instance.new("Part"), Instance.new("Part")
		plain:SetAttribute("District", "Downtown")
		rich:SetAttribute("District", "Joule Junction")
		local premium = JobKinds.premium(plain, rich)
		check("its work is always high-value and pays more", premium and premium.Tier == "High-value" and premium.PayScale > 1
			and JobKinds.premium(rich, plain) == premium and JobKinds.premium(plain, plain) == nil)
		local motel, reachable = nil, true
		for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
			if part.Name == "Sunset Motel" then
				motel = part
			end
		end
		for _, part in points do
			local seconds = motel and RoadGraph.routeTime(motel.Position, part.Position, Config.Jobs.RouteSpeeds) or math.huge
			reachable = reachable and seconds < 170
		end
		check("it can be driven to from the motel", reachable)

		-- what there is to rob
		Robbery.debugReset(player)
		local spots = Robbery.debugSpots()
		local byKind, venues, complete = {}, {}, true
		for _, spot in spots do
			byKind[spot.kind] = byKind[spot.kind] or spot
			venues[spot.venue] = true
			complete = complete and spot.loot > 0 and not spot.empty and spot.part:FindFirstChild("RobPrompt") ~= nil
		end
		local kinds, missing = 0, nil
		for kind in ROB.Kinds do
			kinds += 1
			missing = if byKind[kind] then missing else kind
		end
		check("there's one of everything to rob", missing == nil and kinds >= 7, missing)
		check("every spot has loot on show and a prompt", complete and #spots >= 20, #spots)
		check("in the jeweler's, the vault, the gallery, the casino and the villas", venues["Joule Jewelers"] and venues["Crown Vault"]
			and venues["Halcyon Gallery"] and venues["Golden Volt Casino"] and venues["Villa Ampere"] and venues["Villa Curie"] and venues["Villa Franklin"] and venues["Villa Edison"])
		local pins = 0
		for _, value in ReplicatedStorage.GpsPlaces:GetChildren() do
			pins += if value:GetAttribute("Kind") == "rob" then 1 else 0
		end
		check("they're on the GPS", pins == 5, pins)

		-- v0.10 Joule Heights: a gated community down by the shore
		local heights = workspace.Map:FindFirstChild("JouleHeights")
		local shells, circles, fits = 0, 0, 0
		for _, d in (if heights then heights:GetDescendants() else {}) do
			if d.Name == "VillaShell" then
				shells += 1
				-- (its rooms are on the side the shell has its windows on)
				local glass, rooms = d:FindFirstChild("WindowsLitA"), false
				local side = if glass then math.sign(d:GetPivot():PointToObjectSpace(glass.Position).X) else 0
				for _, hall in heights:GetDescendants() do
					if hall.Name == "Villa" and hall:IsA("Model") and (hall:GetPivot().Position - (d:GetPivot() * CFrame.new(11 * side, 0, 10)).Position).Magnitude < 14 then
						rooms = true
					end
				end
				fits += if rooms then 1 else 0
			end
			circles += if d.Name == "TurningCircle" then 1 else 0
		end
		check("Joule Heights has thirteen homes and two cul-de-sacs", shells >= 13 and circles == 2, `{shells} {circles}`)
		check("and every home's rooms are inside its walls", fits == shells, `{fits} of {shells}`)
		local leaves = CollectionService:GetTagged(Config.Tags.AutoGate)
		check("and one gate, in its wall by the shore", #leaves == 2 and leaves[1].Position.Z > 1700, #leaves)
		if #leaves == 2 then
			local World = require(ServerScriptService.Server.Services.WorldService)
			-- (from the service, not the leaf: a passing car may be holding it open just now)
			local closedAt = World.gateShutAt(leaves[1]) or leaves[1].Position
			local car = services.VehicleService.debugGive(player, "Sedan", CFrame.new(closedAt + Vector3.new(0, 3, -25)), 1)
			task.wait(2.2)
			check("the gate opens for a car", World.gateOpen(leaves[1]) and (leaves[1].Position - closedAt).Magnitude > 10)
			car:PivotTo(CFrame.new(closedAt + Vector3.new(0, 3, -200)))
			task.wait(2.2)
			for _ = 1, 24 do -- (a passing car keeps it open a while longer)
				if not World.gateOpen(leaves[1]) and (leaves[1].Position - closedAt).Magnitude < 0.5 then
					break
				end
				task.wait(0.5)
			end
			check("and shuts behind it", not World.gateOpen(leaves[1]) and (leaves[1].Position - closedAt).Magnitude < 0.5)
		end
		if missing then
			return
		end

		-- robbing it
		local saved = { dirty = data.dirtyCash, goods = table.clone(data.goods) }
		data.goods = {}
		Heat.clear(player)
		services.PoliceService.grace(player, 60)
		local case, drawer = byKind.display.part, byKind.cash.part
		teleport(player, case.Position + Vector3.new(0, 80, 0))
		check("you have to be in reach", not Robbery.debugRob(player, case))
		teleport(player, case.Position + Vector3.new(0, 1, -4))
		task.wait(0.2)
		local ok = Robbery.debugRob(player, case)
		check("a display case gives hot goods", ok and GoodsService.hotCount(player) == 1
			and (GoodsService.count(player, Goods.key("watch_tray", "hot")) + GoodsService.count(player, Goods.key("jewel_box", "hot"))) == 1)
		check("and heat", Heat.getHeat(player) >= ROB.Kinds.display.Heat * 0.8, Heat.getHeat(player))
		check("and sets the alarm off", Robbery.debugAlarm(case:GetAttribute("Venue")))
		local hidden = true
		for _, piece in case:GetChildren() do
			hidden = hidden and (piece.Name ~= "Loot" or piece.Transparency == 1)
		end
		check("then it's empty", hidden and not case.RobPrompt.Enabled and case:GetAttribute("Empty") == true and not Robbery.debugRob(player, case))
		teleport(player, drawer.Position + Vector3.new(0, 1, -4))
		task.wait(0.2)
		local before = data.dirtyCash
		check("a cash drawer gives dirty cash", Robbery.debugRob(player, drawer) and data.dirtyCash - before >= ROB.Kinds.cash.Cash[1]
			and data.dirtyCash - before <= ROB.Kinds.cash.Cash[2], data.dirtyCash - before)
		Robbery.debugSeize(player)
		check("an arrest takes the haul back", data.dirtyCash == before and GoodsService.hotCount(player) == 0, data.dirtyCash - before)
		Robbery.debugReset(player)
		check("and places restock", case.RobPrompt.Enabled and case:GetAttribute("Empty") == false)
		check("a vault is worth more than anything else", ROB.Kinds.vault.Cash[1] > ROB.Kinds.safe.Cash[2])

		-- v0.10 quiet: cut the alarm first
		local venue = drawer:GetAttribute("Venue")
		local boxes = 0
		for _, d in workspace.Map:GetDescendants() do
			boxes += if d.Name == "SecurityBox" and d:GetAttribute("Venue") == venue and d:FindFirstChild("CutPrompt") then 1 else 0
		end
		check("each venue has a security box", boxes == 1, boxes)
		Heat.clear(player)
		check("cutting it makes the venue quiet", Robbery.debugCut(player, venue) and Robbery.debugQuiet(venue))
		check("and its spots slower to rob", math.abs((Robbery.debugHold(drawer) :: number) - ROB.Kinds.cash.Hold * ROB.Quiet.HoldFactor) < 0.01)
		Robbery.debugReaction("calm")
		player:SetAttribute("LastRobbery", nil)
		before = data.dirtyCash
		check("a quiet robbery pays more", Robbery.debugRob(player, drawer)
			and data.dirtyCash - before >= math.floor(ROB.Kinds.cash.Cash[1] * ROB.Quiet.CashFactor / 10) * 10, data.dirtyCash - before)
		check("with no alarm and nothing on camera", not Robbery.debugAlarm(venue) and player:GetAttribute("LastRobbery") == nil)
		check("and less heat", Heat.getHeat(player) <= math.ceil(ROB.Kinds.cash.Heat * ROB.Quiet.HeatFactor) + 1, Heat.getHeat(player))
		Robbery.debugReset(player)
		Heat.clear(player)
		Robbery.debugCut(player, venue)
		Robbery.debugReaction("panic")
		check("a panic button sets the alarm off anyway", Robbery.debugRob(player, drawer) and Robbery.debugAlarm(venue) and not Robbery.debugQuiet(venue))
		check("and a going alarm can't be cut", not Robbery.debugCut(player, venue))
		Robbery.debugSeize(player)
		Robbery.debugReset(player)
		check("the holds go back to normal", Robbery.debugHold(drawer) == ROB.Kinds.cash.Hold)

		data.goods = saved.goods
		data.dirtyCash = saved.dirty
		player:SetAttribute("DirtyCash", saved.dirty)
		GoodsService.take(player, "watch", 0)
		Heat.clear(player)
		services.EvidenceService.debugClear(player)
		services.PoliceService.debugReset(player)
		Jobs.debugFail(player)
	end

	-- The guided first job: who gets it, what's in it, and that nothing in it can go wrong.
	local function guideTests(services, player)
		local Handoff = require(ServerScriptService.Server.Jobs.Handoff)
		local Data, Jobs, Guide, Ranks = services.PlayerDataService, services.JobService, services.GuideService, services.ProgressionService
		local G = Config.Guide

		local function save(contracts)
			return { schema = 4, contractsDone = contracts, streetRep = 0, runs = {}, convictions = 0, guide = "", reputation = {}, evidence = {} }
		end
		local veteran, newcomer = save(3), save(0)
		Data.debugMigrate(veteran)
		Data.debugMigrate(newcomer)
		check("players who have worked before aren't guided", veteran.guide == "done", veteran.guide)
		check("a save that never took a job is", newcomer.guide == "", newcomer.guide)

		local data = Data.get(player)
		Jobs.debugFail(player)
		local streetRep, rank = Ranks.streetRep(player), Ranks.rank(player).Id
		Ranks.debugSet(player, 0, "courier")
		Guide.debugRestart(player)
		check("a new player is guided", player:GetAttribute("Guide") == "active" and Guide.isActive(player))
		local first = Jobs.debugStarter(player)
		check("their board is one easy job", first and first.starter and first.kind == "backpack" and first.units == 1
			and first.terms == "disclosed" and first.payout == G.Payout and first.pickupName == G.Pickup and first.dropoffName == G.Dropoff)
		if not first then
			return
		end
		local function point(tag, name)
			for _, part in game:GetService("CollectionService"):GetTagged(tag) do
				if part.Name == name then
					return part
				end
			end
			return nil
		end
		check("between places on the map", point(Config.Tags.Pickup, G.Pickup) ~= nil and point(Config.Tags.Dropoff, G.Dropoff) ~= nil)
		check("the same one each time they look", Jobs.debugStarter(player) == first)

		local runs, reputation = #data.runs, data.reputation[first.syndicateId] or 0
		Jobs.debugPauseImpostors(false)
		check("a courier can take it", Jobs.debugAccept(player, first.id, true) == true and Guide.debugStep(player) == 3, Guide.debugStep(player))
		local _, options, correct = Handoff.debugPending(player)
		local _, word = Jobs.debugCodeWords(player)
		check("the contact asks for the code word", options and correct and word and options[correct] == word, options and options[correct or 1])
		Jobs.debugLoad(player)
		local impostor = Jobs.debugCodeWords(player)
		Jobs.debugPauseImpostors(true)
		check("nobody else waits at the dropoff", impostor == nil, impostor)
		check("the police don't care about it", Jobs.getCargoRisk(player) == 0 and Guide.debugStep(player) == 4)
		check("and it isn't on file", #data.runs == runs)
		Jobs.debugFail(player)
		check("losing it costs nothing", (data.reputation[first.syndicateId] or 0) == reputation)
		local again = Jobs.debugStarter(player)
		check("and it's offered again", again ~= nil and again.id ~= first.id and player:GetAttribute("Guide") == "active")

		local cash = data.dirtyCash
		Jobs.debugAccept(player, again and again.id, true)
		Jobs.debugLoad(player)
		teleport(player, point(Config.Tags.Dropoff, G.Dropoff).Position + Vector3.new(0, 3, 4))
		task.wait(0.2)
		Jobs.debugHandOver(player, 1, false)
		check("delivering it pays what it said", data.dirtyCash - cash == G.Payout, data.dirtyCash - cash)
		check("earns Street Rep", Ranks.streetRep(player) > 0)
		check("and ends the guide for good", data.guide == "done" and player:GetAttribute("Guide") == "done" and Jobs.debugStarter(player) == nil)

		Guide.debugRestart(player)
		Guide.skip(player)
		check("it can be skipped", data.guide == "skipped" and player:GetAttribute("Guide") == "done" and Jobs.debugStarter(player) == nil)
		Guide.skip(player)
		check("skipping twice changes nothing", data.guide == "skipped")
		Ranks.debugSet(player, streetRep, rank)
	end

	-- the public stats behind the Ranks app's search and top 100
	local function publicStatsTests(services, player)
		local S, Data, Settings = services.PublicStatsService, services.PlayerDataService, services.SettingsService
		local data = Data.get(player)
		local contracts, listed = data.contractsDone, data.phone.listed
		local function find(query)
			S.debugRefresh(player)
			return S.find(player, query)
		end

		data.contractsDone = 7
		data.phone.listed = true
		local record, score = S.debugPublish(player)
		check("a player's stats are published", record and not record.hidden and record.contracts == 7 and record.rank == data.rank and score == 7, score)
		local keys = {}
		for key in record or {} do
			table.insert(keys, key)
		end
		table.sort(keys)
		check("and nothing private with them", table.concat(keys, ",") == "contracts,hidden,rank,streetRep", table.concat(keys, ","))

		S.debugSeed(900000001, "SeedTop", { hidden = false, rank = "hauler", streetRep = 200, contracts = 90 })
		S.debugSeed(900000002, "SeedLow", { hidden = false, rank = "courier", streetRep = 3, contracts = 1 })
		S.debugSeed(900000003, "SeedShy", { hidden = true })
		S.debugSeed(900000004, "SeedNone", nil)
		S.debugSeed(900000005, "SeedZero", { hidden = false, rank = "courier", streetRep = 0, contracts = 0 })
		local hit = find("seedtop")
		check("search finds someone by username", hit.ok and hit.profile.userId == 900000001 and hit.profile.rank == "hauler" and hit.profile.contracts == 90, hit.message)
		check("with or without the @", find(" @SeedTop ").ok)
		check("or by id, from the board", find(900000002).ok)
		check("not straight after the last one", S.find(player, "SeedLow").ok == false)
		local shy = find("SeedShy")
		check("a private player's stats stay private", not shy.ok and shy.profile == nil and string.find(shy.message, "private") ~= nil, shy.message)
		local never = find("SeedNone")
		check("someone who's never played says so", not never.ok and string.find(never.message, "hasn't played") ~= nil, never.message)
		for _, bad in { "", "ab", "two words", "semi;colon", string.rep("a", 21), string.rep("a", 5000), 1.5, -4, 0 / 0, math.huge, true, {} } do
			check(`a bad search ({string.sub(tostring(bad), 1, 12)}) is refused`, not find(bad).ok)
		end
		check("and so is none at all", not find(nil).ok)

		local function places()
			S.debugRefresh(player)
			local view = S.top(player)
			local order = {}
			for _, entry in view.entries do
				table.insert(order, if entry.userId == player.UserId then "me" else entry.name)
			end
			return table.concat(order, ","), view
		end
		local order, view = places()
		check("the board runs from the most contracts down", view.ok and order == "SeedTop,me,SeedLow", order)

		check("stats can be hidden", Settings.set(player, "listed", false))
		S.debugRefresh(player)
		check("which takes the player off the board", not string.find((places()), "me") and select(2, places()).hidden)
		record, score = S.debugPublish(player)
		check("and wipes their public record", record and record.hidden and record.contracts == nil and record.rank == nil and score == nil)
		local own = find(player.Name)
		check("though they can still look at their own", own.ok and own.profile.hidden and own.profile.contracts == 7, own.message)
		Settings.set(player, "listed", true)
		record, score = S.debugPublish(player)
		check("and shown again", record and not record.hidden and score == 7)

		check("a save can be read without opening it", Data.peek(900000004) == nil)
		for i = 1, 5 do
			S.debugSeed(900000000 + i, "Seed", nil)
		end
		data.contractsDone, data.phone.listed = contracts, listed
		S.debugPublish(player)
		S.debugRefresh(player)
	end

	-- the first-time tips
	local function tipTests(services, player)
		local Tips = require(ServerScriptService.Server.Tips)
		local T, Data, Heat, Guide = services.TipService, services.PlayerDataService, services.HeatService, services.GuideService
		local CFG = Config.Tips
		local function due(changes)
			local state = { heat = 0, wanted = false, jailed = false, busted = false, dirtyCash = 0, contracts = 0 }
			for key, value in changes do
				state[key] = value
			end
			local ids = {}
			for _, tip in Tips.List do
				if tip.when(state) then
					table.insert(ids, tip.id)
				end
			end
			return table.concat(ids, ",")
		end
		check("no tips when nothing's happening", due({}) == "", due({}))
		check("heat brings its tip", due({ heat = CFG.Heat }) == "heat" and due({ heat = CFG.Heat - 1 }) == "")
		check("a chase has its own", due({ heat = 60, wanted = true, dirtyCash = 1e6, contracts = 50 }) == "wanted")
		check("so do an arrest and jail", due({ busted = true }) == "arrest" and due({ busted = true, jailed = true, dirtyCash = 1e6 }) == "jail")
		check("and dirty cash", due({ dirtyCash = CFG.Cash }) == "cash")
		check("the market waits for a few contracts", due({ dirtyCash = CFG.Cash, contracts = CFG.MarketContracts }) == "cash,market")

		local function save(contracts)
			return { schema = 5, contractsDone = contracts, streetRep = 0, convictions = 0, guide = "done", evidence = {} }
		end
		local veteran, newcomer = save(CFG.VeteranContracts), save(1)
		Data.debugMigrate(veteran)
		Data.debugMigrate(newcomer)
		local known = 0
		for _ in veteran.tips do
			known += 1
		end
		check("a pot on a streak has one too", due({ streakPot = 50 }) == "streak" and due({ streakPot = 50, wanted = true }) == "wanted")
		check("veterans aren't given tips", known == #Tips.List, known)
		check("newcomers are", next(newcomer.tips) == nil)

		local data = Data.get(player)
		local tips, cash, contracts, guide = data.tips, data.dirtyCash, data.contractsDone, data.guide
		Heat.clear(player)
		T.debugReset(player)
		data.dirtyCash, data.contractsDone = 0, 0
		local now = os.clock()
		check("nothing to say yet", T.debugCheck(player, now) == nil)
		data.dirtyCash = CFG.Cash
		check("a tip lets the moment pass first", T.debugCheck(player, now) == nil and T.debugCheck(player, now + 1) == nil)
		check("then shows", T.debugCheck(player, now + 6) == "cash" and data.tips.cash == true)
		data.contractsDone = CFG.MarketContracts
		T.debugCheck(player, now + 7)
		check("the next one keeps its distance", T.debugCheck(player, now + 15) == nil)
		check("and then shows too", T.debugCheck(player, now + 6 + CFG.GapSeconds) == "market")
		check("each shows only once", T.debugCheck(player, now + 200) == nil and T.debugCheck(player, now + 300) == nil)
		T.debugReset(player)
		Guide.debugRestart(player)
		T.debugCheck(player, now)
		check("none during the guided first job", T.debugCheck(player, now + 30) == nil)
		Guide.skip(player)
		T.debugCheck(player, now + 31)
		check("but after it they start", T.debugCheck(player, now + 40) == "cash")
		T.debugReset(player)
		data.tips, data.dirtyCash, data.contractsDone, data.guide = tips, cash, contracts, guide
	end

	-- the Ranks app's rules (Shared/Goals)
	local function goalRuleTests()
		local Goals = require(game:GetService("ReplicatedStorage").Shared.Goals)
		local Kinds = require(ServerScriptService.Server.Jobs.JobKinds)
		local R, Gain = Config.Progression.Ranks, Config.Progression.Gain
		for _, rank in R do
			check(`{rank.Name} says what it unlocks`, Goals.unlocks(rank.Id) ~= "", Goals.unlocks(rank.Id))
		end
		check("unknown ranks count as the lowest", Goals.index(nil) == 1 and Goals.index("nonsense") == 1)
		local fewest, most = Goals.jobsLeft("courier", 0)
		check("a courier's jobs to the next rank", fewest == most and fewest == math.ceil(R[2].StreetRep / Kinds.streetRep(Kinds.get("backpack"), "Routine")), fewest)
		fewest, most = Goals.jobsLeft("runner", R[2].StreetRep)
		local need, car = R[3].StreetRep - R[2].StreetRep, Kinds.get("car")
		check("a runner's, by the size they take", fewest == math.ceil(need / Kinds.streetRep(car, "High-value")) and most == math.ceil(need / Kinds.streetRep(car, "Routine")), `{fewest}-{most}`)
		check("no jobs left at the top", Goals.jobsLeft(R[#R].Id, 900) == nil)
		check("progress runs from rank to rank", Goals.progress("runner", R[2].StreetRep) == 0 and Goals.progress("courier", R[2].StreetRep / 2) == 0.5 and Goals.progress("kingpin", 0) == 1)
		check("a kept rank never shows negative progress", Goals.progress("hauler", 0) == 0)
		check("milestones", Goals.milestone(0) == 10 and Goals.milestone(10) == 25 and Goals.milestone(1000) == 2000 and Goals.milestone(2500) == 3000)
		local function suggest(changes)
			local state = { rank = "courier", streetRep = 0, contracts = 0, dirtyCash = 0, guided = false, jailed = false, escaped = false }
			for key, value in changes do
				state[key] = value
			end
			return Goals.suggest(state)
		end
		check("suggests the next rank", suggest({}).title == `Become a {R[2].Name}` and suggest({}).app == "contracts", suggest({}).title)
		check("one job short says so", string.find(suggest({ streetRep = R[2].StreetRep - Gain.Routine }).body, "One more job") ~= nil)
		local top = suggest({ rank = "kingpin", contracts = 60 }).title
		check("a kingpin gets a milestone", top == "Deliver 100 contracts", top)
		check("a newcomer is sent to their first job", suggest({ guided = true }).title == "Do your first job")
		check("the job in hand comes first", suggest({ stage = "pickedUp", dirtyCash = 1e6 }).app == "gps")
		check("a full wallet goes to the bank", suggest({ dirtyCash = Goals.CarryingALot }).app == "bank" and suggest({ dirtyCash = Goals.CarryingALot - 1 }).app ~= "bank")
		check("no button in jail", suggest({ jailed = true, stage = "accepted" }).app == "")
		local list = {
			{ rank = "courier", streetRep = 20, contracts = 9, name = "a" },
			{ rank = "kingpin", streetRep = 0, contracts = 0, name = "b" },
			{ rank = "courier", streetRep = 20, contracts = 12, name = "d" },
			{ rank = "courier", streetRep = 25, contracts = 1, name = "c" },
			{ rank = "courier", streetRep = 20, contracts = 9, name = "B" },
			{ streetRep = 0, contracts = 0, name = "z" },
		}
		table.sort(list, Goals.above)
		local order = ""
		for _, entry in list do
			order ..= entry.name
		end
		check("players are listed best first", order == "bcdaBz", order)
		local short = `{Goals.short(950)} {Goals.short(12_500)} {Goals.short(999_999)} {Goals.short(2_000_000_000)}`
		check("short numbers", short == "950 12.5K 999K 2B", short)
	end

	return {
		goalRuleTests = goalRuleTests,
		tipTests = tipTests,
		publicStatsTests = publicStatsTests,
		guideTests = guideTests,
		garageTests = garageTests,
		jouleTests = jouleTests,
		balanceTests = balanceTests,
		jobKindRuleTests = jobKindRuleTests,
		jobKindTests = jobKindTests,
		crewRuleTests = crewRuleTests,
		crewTests = crewTests,
	}
end
