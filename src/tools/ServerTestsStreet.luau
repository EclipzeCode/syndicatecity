-- Tests for street races, stunts and motorcycles (RaceService, StuntService, BikeService, Shared/Street).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Street = require(ReplicatedStorage.Shared.Street)
local VehicleStats = require(ReplicatedStorage.Shared.VehicleStats)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local RACES = Config.Races

	local function ruleTests()
		check("a pot is twice everyone's buy-in", Street.pot(200, 3, 0, false) == 1200)
		check("computer-run racers double what a winner takes home", Street.pot(200, 1, 3, false) == 2000)
		check("and four times as much for a Courier", Street.pot(100, 1, 3, false) == 2000)
		check("there's more in it at night", Street.pot(200, 2, 0, true) == 1000)
		check("winner takes all of a small race", Street.prize(600, 1, 3) == 600 and Street.prize(600, 2, 3) == 0)
		local fair = true
		for _, pot in { 100, 250, 770, 5000 } do
			fair = fair and Street.prize(pot, 1, 4) + Street.prize(pot, 2, 4) == pot and Street.prize(pot, 3, 4) == 0
		end
		check("a big one pays second too, and pays out what's in it", fair)
		check("racers ease off out in front", Street.pace(90, 500, 1000, 0) < 90 and Street.pace(90, -500, 1000, 0) > 90)
		check("and slow for corners", Street.pace(90, 0, 30, math.pi / 2) < 50 and Street.pace(90, 0, 400, math.pi / 2) == 90 and Street.pace(90, 0, 30, 0.1) == 90)
		check("a drift needs an angle and some speed", Street.driftScore(5, 60, 0, 1) == 0 and Street.driftScore(40, 10, 0, 1) == 0 and Street.driftScore(40, 60, 0, 1) > 0)
		check("and builds", Street.driftScore(40, 60, 4, 1) > Street.driftScore(40, 60, 0, 1))
		check("a lap time reads right", Street.clock(643) == "1:04.3" and Street.clock(59) == "0:05.9")
		check("so do places", Street.place(1) == "1st" and Street.place(3) == "3rd" and Street.place(4) == "4th")
		local keys, sound = {}, true
		for _, stunt in Street.Stunts do
			sound = sound and not keys[stunt.key] and stunt.target > 0
			keys[stunt.key] = true
		end
		check("every stunt is its own", sound and #Street.Stunts == #Config.Stunts.Jumps + #Config.Stunts.Drifts + #Config.Stunts.Traps)
		check("a motorcycle has stats to show", #VehicleStats.of("Motorcycle") == 6)
	end

	local function liveTests(services, player)
		local Races, Stunts, Vehicles, Jobs = services.RaceService, services.StuntService, services.VehicleService, services.JobService
		local Economy, Heat = services.EconomyService, services.HeatService
		local data = services.PlayerDataService.get(player)
		services.GuideService.skip(player)
		Jobs.debugFail(player)
		Heat.clear(player)
		Races.debugReset(player)
		local before = { street = data.street, rank = data.rank, rep = data.streetRep, cars = data.cars }
		data.street = { races = {}, stunts = {}, paid = {}, wins = 0 }
		services.ProgressionService.debugSet(player, 15, "runner")
		local function sit(car)
			for _ = 1, 20 do
				local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
				if car.DriverSeat.Occupant == humanoid then
					return true
				end
				car.DriverSeat:Sit(humanoid)
				task.wait(0.2)
			end
			return false
		end
		-- (the client has the car: put it somewhere, going some way, and have it stay)
		local function put(car, cframe, velocity)
			car.PrimaryPart:SetNetworkOwner(nil)
			car:PivotTo(cframe)
			car.PrimaryPart.AssemblyLinearVelocity = velocity or Vector3.zero
			car.PrimaryPart.AssemblyAngularVelocity = Vector3.zero
		end

		-- every route is one that can be driven
		for _, route in RACES.Routes do
			local course = Races.debugCourse(route.Id)
			local sound = course ~= nil and #course.gates >= 4 and course.length > 1500
			local last = course and course.line.Position
			for _, gate in course and course.gates or {} do
				sound = sound and (gate - last).Magnitude < 1200
				last = gate
			end
			check(`{route.Name} goes somewhere`, sound, course and `{#course.gates} gates, {math.floor(course.length)} studs`)
			check(`{route.Name} has a sign up`, course and course.label ~= nil and course.label.Text ~= "")
		end

		local up, low = 0, true
		for _, sign in workspace.Street:GetChildren() do
			local face = sign:FindFirstChild("Face")
			local prompt = face and face:FindFirstChild("RacePrompt")
			for _, route in prompt and RACES.Routes or {} do
				if prompt.ObjectText == route.Name then
					local line = Races.debugCourse(route.Id).line
					up += 1
					low = low and math.abs(face.Position.Y - 8.4 - line.Y) < 3 and (face.Position - line.Position).Magnitude < 85
				end
			end
		end
		check("the signs are down by the road", up == #RACES.Routes and low, up)

		local id = RACES.Routes[1].Id
		local course = Races.debugCourse(id)
		teleport(player, (course.line * CFrame.new(20, 2, 20)).Position)
		check("not on foot", not Races.enter(player, id, false))
		local car = Vehicles.debugGive(player, "Sedan", course.line * CFrame.new(9, 4, 20))
		check("at the wheel", sit(car))
		check("not a race there isn't", not Races.enter(player, "nowhere", false) and not Races.enter(player, 5, true))
		Economy.take(player, "dirty", Economy.balance(player, "dirty"), "test")
		check("not for money they haven't got", not Races.enter(player, id, true))
		Economy.grant(player, "dirty", 1000, "test")
		Heat.raiseTo(player, 80)
		check("not with the police after them", not Races.enter(player, id, false))
		Heat.clear(player)
		Races.debugLobby(30)
		local ok, why = Races.enter(player, id, true)
		check("in for the money", ok and Economy.balance(player, "dirty") == 800, why)
		check("only once", not Races.enter(player, id, true))
		check("and out again with it back", Races.leave(player) and Economy.balance(player, "dirty") == 1000 and Races.debugRace(id) == nil)
		Races.debugLobby(0.5)
		check("back in", (Races.enter(player, id, true)))
		check("the grid fills up", waitFor(6, function()
			local race = Races.debugRace(id)
			return race ~= nil and race.state == "grid" and #race.racers == RACES.Fill
		end))
		local race = Races.debugRace(id)
		if race then
			check("the pot's right", race.pot == Street.pot(200, 1, 3, race.night), race.pot)
			race.night = true
			local spots = {}
			for _, racer in race.racers do
				table.insert(spots, racer.car:GetPivot().Position)
			end
			check("nobody jumps the start", waitFor(4, function()
				return car.PrimaryPart.AssemblyLinearVelocity.Magnitude < 3
			end) and race.state == "grid")
			local square = true
			for _, racer in race.racers do
				local at = racer.car:GetPivot()
				square = square and at.LookVector:Dot(course.line.LookVector) > 0.98 and at.UpVector.Y > 0.98
			end
			check("everyone's facing the right way", square)
			check("they're off", waitFor(8, function()
				return race.state == "racing"
			end))
			task.wait(5)
			local moved, ahead = 0, 0
			for i, racer in race.racers do
				if racer.driver then
					moved += if (racer.car:GetPivot().Position - spots[i]).Magnitude > 120 then 1 else 0
					ahead += if racer.gate > 1 then 1 else 0
				end
			end
			check("the others race", moved == 3 and ahead == 3, `{moved} moved, {ahead} through a gate`)
			local mine
			for _, racer in race.racers do
				mine = if racer.player == player then racer else mine
			end
			check("and leave a parked car behind", mine.place == 4, mine.place)
			-- gates have to be taken in order
			put(car, CFrame.new(course.gates[5] + Vector3.new(0, 4, 0)))
			task.wait(0.4)
			check("no short cuts", mine.gate <= 2, mine.gate)
			for i = mine.gate, #course.gates do
				put(car, CFrame.new(course.gates[i] + Vector3.new(0, 4, 0)))
				waitFor(2, function()
					return mine.gate > i
				end)
				if i == #course.gates - 2 then
					check("at night, somebody calls it in", Heat.isWanted(player))
				end
			end
			check("home first", waitFor(3, function()
				return mine.tenths ~= nil
			end) and mine.place == 1, mine.place)
			check("paid", Economy.balance(player, "dirty") == 800 + Street.prize(race.pot, 1, 4), Economy.balance(player, "dirty"))
			check("it's their best, and a win", data.street.races[id] == mine.tenths and data.street.wins == 1)
			check("and that's the end of it", waitFor(3, function()
				return Races.debugRace(id) == nil and player:GetAttribute("Racing") == nil
			end))
			Heat.clear(player)
			if #game:GetService("Players"):GetPlayers() == 1 then
				put(car, course.line * CFrame.new(9, 4, 20))
				task.wait(0.4)
				check("they won't race for money again straight away", not Races.enter(player, id, true))
				check("but they will for nothing", (Races.enter(player, id, false)))
				Races.leave(player)
			end
		end

		-- stunts
		local jump = Street.stunt("jump:coast")
		local foot = Stunts.debugFoot("jump:coast")
		check("the ramp's there", foot ~= nil)
		teleport(player, (foot * CFrame.new(20, 2, 40)).Position)
		car = Vehicles.debugGive(player, "Sedan", foot * CFrame.new(0, 5, 60))
		sit(car)
		task.wait(0.5)
		local clean = Economy.balance(player, "dirty")
		-- (it's their client that drives it: a push while it changes hands can get lost, so try again)
		for _ = 1, 4 do
			put(car, foot * CFrame.new(0, 3.2, 32), foot.LookVector * 105)
			car.PrimaryPart:SetNetworkOwner(player)
			if waitFor(4, function()
				return data.street.stunts[jump.key] ~= nil
			end) then
				break
			end
			sit(car)
		end
		check("over the ramp, and it's measured", data.street.stunts[jump.key] ~= nil)
		local flew = data.street.stunts[jump.key] or 0
		check("a good way", flew > 50 and flew < 260, flew)
		if flew >= jump.target then
			check("and it pays", Economy.balance(player, "dirty") == clean + Config.Stunts.Pay and data.street.paid[jump.key])
		end
		clean = Economy.balance(player, "dirty")
		Stunts.score(player, jump, jump.target + 100)
		Stunts.score(player, jump, jump.target + 120)
		check("only once each", Economy.balance(player, "dirty") <= clean + Config.Stunts.Pay and data.street.stunts[jump.key] == jump.target + 120)
		local trap = Config.Stunts.Traps[3]
		local way = CFrame.lookAlong(trap.At, trap.Direction)
		teleport(player, (way * CFrame.new(30, 2, 60)).Position)
		car = Vehicles.debugGive(player, "Sedan", way * CFrame.new(9, 5, 90))
		sit(car)
		task.wait(0.5)
		put(car, way * CFrame.new(9, 4.5, 60), way.LookVector * 100)
		check("the camera clocks them", waitFor(5, function()
			return (data.street.stunts["trap:avenue"] or 0) > 45
		end), data.street.stunts["trap:avenue"])
		local view = Stunts.view(player)
		check("it's all in the app", #view == #Street.Stunts and #Races.view(player) == #RACES.Routes)

		-- a motorcycle
		local open = course.line * CFrame.new(9, 4, 20)
		teleport(player, open.Position)
		local bike = Vehicles.debugGive(player, "Motorcycle", open)
		check("it stands up", waitFor(3, function()
			return bike.PrimaryPart.AssemblyLinearVelocity.Magnitude < 1
		end) and bike.PrimaryPart.CFrame.UpVector.Y > 0.97 and bike.PrimaryPart.Position.Y > course.line.Y + 1, bike.PrimaryPart.CFrame.UpVector.Y)
		check("someone gets on", sit(bike))
		check("and holds the bars", waitFor(6, function()
			sit(bike)
			return player.Character:FindFirstChildOfClass("Humanoid"):FindFirstChild("RideLeftHand") ~= nil
		end), (function()
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			local names = {}
			for _, child in humanoid:GetChildren() do
				table.insert(names, child.Name)
			end
			return `{humanoid.SeatPart} on {bike.DriverSeat.Occupant}, in the world {bike:IsDescendantOf(workspace)}; {table.concat(names, " ")}`
		end)())
		check("small loads only", Vehicles.fits(bike, 6) and not Vehicles.fits(bike, 7) and not Vehicles.fits(bike, 3, true) and Vehicles.fits(car, 12, true))
		task.wait(0.4)
		services.BikeService.throw(bike, bike:GetPivot().LookVector * 60)
		check("a hard knock throws them", waitFor(3, function()
			return player.Character:FindFirstChildOfClass("Humanoid").SeatPart == nil
		end))
		check("and they let go", waitFor(2, function()
			return player.Character:FindFirstChildOfClass("Humanoid"):FindFirstChild("RideLeftHand") == nil
		end))
		data.cars = table.clone(data.cars)
		data.cars.Motorcycle = true
		check("no wheels or stripes for it", not services.LooksService.set(player, "Motorcycle", "livery.Stripes"))
		task.wait(3)

		data.street, data.cars = before.street, before.cars
		services.ProgressionService.debugSet(player, before.rep, before.rank)
		Races.debugLobby(nil)
		Races.debugReset(player)
		Heat.clear(player)
		player.Character:FindFirstChildOfClass("Humanoid").Health = 100
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
