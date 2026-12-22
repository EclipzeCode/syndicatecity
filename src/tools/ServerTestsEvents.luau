-- Tests for server events (EventService, Events/HotDrop). ServerTests passes in its helpers.
-- liveTests (one player) runs with the rest, or alone with Debug:Invoke("event tests"); crewTests
-- needs three players and runs after ServerTestsPartners' crew tests.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local HotDrop = require(ServerScriptService.Server.Events.HotDrop)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local EVENTS = Config.Events
	local CFG = EVENTS.HotDrop

	local function ground(position)
		return position + Vector3.new(0, 4, 0)
	end

	local function rallied()
		local count = 0
		for _, car in CollectionService:GetTagged("Vehicle") do
			if car:GetAttribute("Rally") then
				count += 1
			end
		end
		return count
	end

	local function hotDropTests(services, player)
		local Events, Heat, Economy, Settings = services.EventService, services.HeatService, services.EconomyService, services.SettingsService
		local character = player.Character
		local humanoid = character:FindFirstChildOfClass("Humanoid")

		-- every roadside spot has somewhere open to land, or is passed over
		local spots, buyersShort = 0, {}
		for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
			if (part:GetAttribute("Kind") or "road") == "road" then
				local at = HotDrop.landingNear(part.Position)
				if at then
					spots += 1
					local buyers = HotDrop.pickBuyers(at)
					if #buyers ~= CFG.Buyers then
						table.insert(buyersShort, part.Name)
					end
				end
				task.wait()
			end
		end
		check("a hot drop has plenty of places to land", spots >= 12, spots)
		check("with three buyers for each", #buyersShort == 0, table.concat(buyersShort, ", "))

		local drop = Events.debugStart("hotdrop")
		check("a hot drop starts", drop ~= nil and drop.stage == "falling")
		if not drop then
			return
		end
		check("only one event at a time", Events.debugStart("hotdrop") == drop)
		check("with a parachute, and nobody can take it in the air", drop.crate:FindFirstChild("Parachute") ~= nil and HotDrop.grab(drop, player) ~= nil)
		check("the buyers are apart", (drop.buyers[1].position - drop.buyers[2].position).Magnitude > 200)
		teleport(player, ground(drop.position + Vector3.new(6, 0, 0)))
		Heat.clear(player)
		drop.landsAt = 0
		check("it lands", waitFor(2, function()
			return drop.stage == "down"
		end) and drop.crate:FindFirstChild("Parachute") == nil)
		check("on the ground", (drop.crate:GetPivot().Position - drop.position).Magnitude < 3, drop.crate:GetPivot().Position - drop.position)
		check("the police come", rallied() > 0, rallied())

		-- taking it with the police there
		Settings.set(player, "events", false)
		check("not with events off", HotDrop.grab(drop, player) ~= nil and drop.stage == "down")
		Settings.set(player, "events", true)
		player:SetAttribute("HasCargo", true)
		check("nor with cargo to deliver", HotDrop.grab(drop, player) ~= nil)
		player:SetAttribute("HasCargo", nil)
		drop.swarmUntil = 0
		check("you can take it", HotDrop.grab(drop, player) == nil and drop.stage == "carried" and drop.carrier == player)
		check("quietly, once the police have gone", not Heat.isWanted(player) and Heat.getHeat(player) >= CFG.GrabHeat - 3, Heat.getHeat(player))
		check("it's on your back, and the buyers are out", character:FindFirstChild("HotCrate") ~= nil and drop.rings.Parent == workspace and player:GetAttribute("HotCrate") == true)
		check("nobody takes it twice", HotDrop.grab(drop, player) ~= nil)

		-- on foot you move as before: only cars can catch up and take it
		check("you can still run", humanoid.WalkSpeed >= Config.Movement.WalkSpeed)

		-- into a boat with it
		local lost = drop.position
		local boat = services.VehicleService.debugGive(player, "Boat", CFrame.new(1180, -6, 600))
		task.wait(0.3)
		boat:FindFirstChildWhichIsA("VehicleSeat", true):Sit(humanoid)
		check("it doesn't go by water", waitFor(4, function()
			return drop.stage == "down"
		end) and character:FindFirstChild("HotCrate") == nil)
		check("and stays where it was on dry ground", (drop.position - lost).Magnitude < 60 or drop.position.Y > -4, drop.position)
		humanoid.Sit = false
		task.wait(0.3)
		boat:Destroy()

		-- switching events off lets go of it
		teleport(player, ground(drop.position + Vector3.new(5, 0, 0)))
		check("it can be picked up again", HotDrop.grab(drop, player) == nil, drop.stage)
		Settings.set(player, "events", false)
		check("switching events off lets go of it", waitFor(2, function()
			return drop.stage == "down"
		end))
		Settings.set(player, "events", true)
		teleport(player, ground(drop.position + Vector3.new(5, 0, 0)))
		HotDrop.grab(drop, player)

		-- the sale
		Heat.raiseTo(player, Config.Heat.WantedThreshold + 20)
		local buyer = drop.buyers[1]
		teleport(player, ground(buyer.position))
		task.wait(0.6)
		check("no sale with the police on you", Events.debugActive() == drop and drop.stage == "carried")
		local cash = Economy.balance(player, "dirty")
		Heat.clear(player)
		check("the buyer pays", waitFor(3, function()
			return Events.debugActive() == nil
		end) and Economy.balance(player, "dirty") - cash == CFG.Pay, Economy.balance(player, "dirty") - cash)
		check("and it's all cleared away", player:GetAttribute("HotCrate") == nil and character:FindFirstChild("HotCrate") == nil and workspace:FindFirstChild("HotDrop") == nil and workspace:FindFirstChild("HotDropBuyers") == nil)
		check("the police go home", waitFor(3, function()
			return rallied() == 0
		end), rallied())

		-- with the police still there
		drop = Events.debugStart("hotdrop")
		teleport(player, ground(drop.position + Vector3.new(6, 0, 0)))
		Heat.clear(player)
		drop.landsAt = 0
		waitFor(2, function()
			return drop.stage == "down"
		end)
		local near = services.PoliceService.near
		services.PoliceService.near = function()
			return true
		end
		HotDrop.grab(drop, player)
		services.PoliceService.near = near
		check("taken under their noses, you're wanted", Heat.isWanted(player))
		drop.overAt = 0
		check("the buyers don't wait forever", waitFor(2, function()
			return Events.debugActive() == nil
		end) and player:GetAttribute("HotCrate") == nil)
		Heat.clear(player)

		drop = Events.debugStart("hotdrop")
		drop.landsAt = 0
		waitFor(2, function()
			return drop.stage == "down"
		end)
		drop.overAt = 0
		check("nor does the crate", waitFor(2, function()
			return Events.debugActive() == nil
		end) and drop.grabbed == false and drop.result ~= nil)
	end

	local function liveTests(services, player)
		local Events = services.EventService
		services.GuideService.skip(player)
		Events.debugEnd()
		Events.debugPause(false)
		check("none with too few players", Events.debugDue(true) == nil and Events.debugNextIn() > EVENTS.ShortSeconds - 5, Events.debugNextIn())
		local few = EVENTS.MinPlayers
		EVENTS.MinPlayers = 1
		services.SettingsService.set(player, "events", false)
		check("someone with events off doesn't count", not Events.joins(player) and Events.debugDue(true) == nil)
		services.SettingsService.set(player, "events", true)
		check("with enough, it comes", Events.debugDue(true) ~= nil)
		EVENTS.MinPlayers = few
		Events.debugPause(true)
		Events.debugEnd()
		check("and it ends", Events.debugActive() == nil)
		check("the next event is a while off", Events.debugNextIn() > EVENTS.Every[1] - 5 and Events.debugNextIn() <= EVENTS.Every[2], Events.debugNextIn())
		hotDropTests(services, player)
		Events.debugEnd()
	end

	-- Taking the crate off each other: `a` and `b` ride with the host, or don't.
	local function crewTests(services, host, a, b)
		local Events, Economy, Heat, Partner, Vehicles = services.EventService, services.EconomyService, services.HeatService, services.PartnerService, services.VehicleService
		Partner.leave(host)
		for _, player in { host, a, b } do
			services.JobService.debugFail(player)
			Heat.clear(player)
		end
		local drop = Events.debugStart("hotdrop", "Orchard Field") or Events.debugStart("hotdrop")
		check("a hot drop for three", drop ~= nil)
		drop.landsAt = 0
		waitFor(2, function()
			return drop.stage == "down"
		end)
		drop.swarmUntil = 0
		teleport(host, ground(drop.position + Vector3.new(6, 0, 0)))
		check("the first one there has it", HotDrop.grab(drop, host) == nil and drop.carrier == host)

		local moved = {}
		-- `thief` parks a car right beside the carrier
		local function pullUp(thief, carrier)
			local at = carrier.Character:GetPivot().Position
			local humanoid = thief.Character:FindFirstChildOfClass("Humanoid")
			if humanoid.SeatPart then
				-- still in a car from the tests before
				humanoid.Sit = false
				waitFor(3, function()
					return humanoid.SeatPart == nil
				end)
				task.wait(0.3)
			end
			teleport(thief, at + Vector3.new(14, 0, 0))
			local car = Vehicles.debugGive(thief, "Sedan", CFrame.new(at + Vector3.new(10, 1, 0)))
			task.wait(0.6)
			car:FindFirstChild("DriverSeat"):Sit(thief.Character:FindFirstChildOfClass("Humanoid"))
			waitFor(3, function()
				return Vehicles.getDriver(car) == thief
			end)
			-- (a client that's behind can pull its character, and now the car, back to where it was)
			local stayed = 0
			for _ = 1, 12 do
				task.wait(0.6)
				local beside = carrier.Character:GetPivot().Position
				local off = (car:GetPivot().Position - beside).Magnitude
				if off < 15 then
					stayed += 1
					if stayed >= 3 then
						break
					end
				else
					stayed = 0
					table.insert(moved, math.round(off))
					car:PivotTo(CFrame.new(beside + Vector3.new(10, 1, 0)))
				end
			end
			return car
		end
		-- (what there is to know when nobody's taking it)
		local function describe(thief, carrier)
			local car = Vehicles.getOccupiedCar(thief)
			local root = carrier.Character.PrimaryPart
			return `stage {drop.stage}, carrier {drop.carrier}, safe for {drop.safeUntil - os.clock()}, car {car}, driver {car and Vehicles.getDriver(car)}, `
				.. `{car and (car.PrimaryPart.Position - root.Position).Magnitude} studs off, at {car and car.PrimaryPart.AssemblyLinearVelocity.Magnitude} and {root.AssemblyLinearVelocity.Magnitude}, `
				.. `joins {Events.joins(thief)}, cargo {thief:GetAttribute("HasCargo")} {thief:GetAttribute("CarryingCrate")}, anchored {thief.Character.PrimaryPart.Anchored}, crews {Partner.hostOf(thief)} {Partner.hostOf(carrier)}, at {car and car.PrimaryPart.Position} {car == Vehicles.getPlayerCar(thief)}, moved back {table.concat(moved, " ")}, carrier at {root.Position}, crate at {drop.position}`
		end
		drop.safeUntil = math.huge
		local car = pullUp(a, host)
		drop.safeUntil = os.clock() + 1.5
		task.wait(0.8)
		check("not right after it changed hands", drop.carrier == host and drop.taking == 0)
		check("then a car stopped beside them starts taking it", waitFor(4, function()
			return drop.thief == a
		end) and a:GetAttribute("CrateTaking") ~= nil and host:GetAttribute("CrateLosing") ~= nil, describe(a, host))
		local from = os.clock()
		check("and has it in about four seconds", waitFor(6, function()
			return drop.carrier == a
		end) and os.clock() - from > CFG.TakeSeconds - 1.5, os.clock() - from)
		check("nothing's left on the one who lost it", host:GetAttribute("HotCrate") == nil and host.Character:FindFirstChild("HotCrate") == nil and host:GetAttribute("CrateLosing") == nil and a:GetAttribute("CrateTaking") == nil)

		-- driving off stops it
		drop.safeUntil = math.huge
		local other = pullUp(b, a)
		drop.safeUntil = 0
		check("someone else tries", waitFor(4, function()
			return drop.thief == b
		end))
		other:PivotTo(other:GetPivot() + Vector3.new(80, 2, 0))
		check("getting away stops it", waitFor(3, function()
			return drop.thief == nil
		end) and drop.carrier == a and drop.taking == 0)

		-- a crew doesn't rob its own, and shares the sale
		b.Character:FindFirstChildOfClass("Humanoid").Sit = false
		a.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		car:Destroy()
		other:Destroy()
		services.JobService.debugAccept(a)
		teleport(b, a.Character:GetPivot().Position + Vector3.new(8, 0, 0))
		local asked, why = Partner.invite(a, b.UserId)
		check("two of them team up", asked and Partner.answer(b, true) and Partner.hostOf(b) == a, why)
		pullUp(b, a)
		drop.safeUntil = 0
		task.wait(1)
		check("a crew doesn't take it off its own", drop.thief == nil and drop.carrier == a)
		b.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		local buyer = drop.buyers[1]
		for i, player in { b, a } do
			Heat.clear(player)
			if i == 1 then
				teleport(b, ground(buyer.position + Vector3.new(CFG.SellDistance + 14, 0, 0)))
			end
		end
		local had = { Economy.balance(a, "dirty"), Economy.balance(b, "dirty"), Economy.balance(host, "dirty") }
		teleport(a, ground(buyer.position))
		check("sold", waitFor(4, function()
			return Events.debugActive() == nil
		end))
		local share = math.round(CFG.Pay * CFG.MateShare / 10) * 10
		check("the carrier's paid", Economy.balance(a, "dirty") - had[1] == CFG.Pay, Economy.balance(a, "dirty") - had[1])
		check("so is their crew", Economy.balance(b, "dirty") - had[2] == share, Economy.balance(b, "dirty") - had[2])
		check("and nobody else", Economy.balance(host, "dirty") == had[3])
		Events.debugEnd()
		Partner.leave(a)
		services.JobService.debugFail(a)
	end

	return { liveTests = liveTests, crewTests = crewTests }
end
