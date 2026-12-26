-- Tests for the weather, odd cargo and the police helicopter (WeatherService, OddCargoService,
-- HelicopterService, Shared/Weather).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local LightingPresets = require(ReplicatedStorage.Shared.LightingPresets)
local Mood = require(ReplicatedStorage.Shared.Mood)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Weather = require(ReplicatedStorage.Shared.Weather)

local TOWN, DESERT = Vector3.new(300, 0, 0), Vector3.new(-3400, 0, 1700)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local ODD = Config.Runs.Odd

	local function ruleTests()
		check("the desert's where it is", Weather.inDesert(DESERT) and not Weather.inDesert(TOWN) and not Weather.inDesert(Vector3.new(-2500, 0, -1000)))
		check("rain stays out of it", Weather.at("rain", TOWN) == "rain" and Weather.at("rain", DESERT) == "clear")
		check("dust stays in it", Weather.at("dust", DESERT) == "dust" and Weather.at("dust", TOWN) == "clear")
		check("fog's everywhere", Weather.at("fog", TOWN) == "fog" and Weather.at("fog", DESERT) == "fog")
		check("nothing's clear", Weather.at(nil, TOWN) == "clear" and Weather.sight("clear") == 1)
		check("they see less the thicker it gets", Weather.sight("rain") < 1 and Weather.sight("fog") < Weather.sight("rain") and Weather.sight("dust") < Weather.sight("fog"))
		local grip, brake = Weather.road("rain")
		check("rain's slick", grip < 1 and brake < 1 and Weather.road("fog") == 1)
		local fair = true
		for i = 0, 20 do
			fair = fair and Weather.pick(i / 20, "rain", false) == "fog" and Weather.pick(i / 20, "fog", true) ~= "fog"
		end
		check("never the same twice, no dust with nobody there", fair)
		local noon = LightingPresets.at(12)
		check("clear leaves the light alone", Weather.grade(noon, { rain = 0, fog = 0, dust = 0 }) == noon)
		local wet = Weather.grade(noon, { rain = 1 })
		local town, plain = Mood.amounts(Vector3.new(3420, 10, 1240)), Mood.amounts(Vector3.new(0, 10, 0))
		check("it's always gray in Slackwater, and nowhere near downtown", town.gloom == 1 and Weather.grade(noon, town).Saturation < 0 and Weather.grade(noon, plain) == noon)
		check("nor from high over it", Mood.amounts(Vector3.new(3420, 600, 1240)).gloom == 0)
		check("rain's darker and hazier", wet.Brightness < noon.Brightness and wet.Haze >= noon.Haze and noon.Haze == LightingPresets.at(12).Haze)

		local now = RunRules.condition
		check("a goat's worth less each time", now("lively", 3, 100, 50, 0) == 1 and now("lively", 0, 0, 50, 2) < now("lively", 0, 0, 50, 1))
		check("a bang costs half", now("ticking", 5, 500, 50, 0) == 1 and now("ticking", 0, 0, 50, 1) == 0.5)
		check("ice goes with time", now("melting", 0, 60, 50) < now("melting", 0, 10, 50) and now("melting", 0, 9999, 50) == RunRules.get("melting").Min)
		check("a piano minds corners and crashes", now("sliding", 1, 0, 50, 1) == now("sliding", 2, 0, 50, 0) and now("sliding", 1, 0, 50) < 1)
		check("the odd ones are odd", RunRules.isOdd("lively") and RunRules.isOdd("ticking") and not RunRules.isOdd("fragile") and not RunRules.isOdd(nil))
	end

	local function liveTests(services, player)
		local WeatherS, Odd, Copter = services.WeatherService, services.OddCargoService, services.HelicopterService
		local Vehicles, Jobs, Heat, Police = services.VehicleService, services.JobService, services.HeatService, services.PoliceService
		services.GuideService.skip(player)
		Jobs.debugFail(player)
		Heat.clear(player)
		local function rootOf()
			return player.Character.HumanoidRootPart
		end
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

		-- (the police would have them in jail before it's over)
		Police.releaseFrom(player)
		Police.leaveAlone(player, true)
		services.JailService.debugReset(player)

		-- the weather
		WeatherS.set("rain")
		check("it rains", workspace:GetAttribute("Weather") == "rain" and WeatherS.at(TOWN) == "rain" and WeatherS.at(DESERT) == "clear")
		check("and stops", WeatherS.debugDue() == "clear")
		local nextKind = WeatherS.debugDue()
		check("then something else", nextKind ~= "clear" and nextKind ~= "rain", nextKind)
		WeatherS.set("clear")

		-- a load on the roof, out on a straight road
		Jobs.debugPauseRuns(false)
		local before = services.ProgressionService.rank(player)
		local start = CFrame.lookAt(Vector3.new(320, 4, 0), Vector3.new(800, 4, 0))
		local car
		local function load(trait)
			Jobs.debugFail(player)
			Heat.clear(player)
			local contract = Jobs.debugBoardWithTerms("standard") or Jobs.debugBoardWithTerms("collect")
			local ok, why = Jobs.debugAccept(player, contract and contract.id)
			Jobs.debugSetTrait(player, trait)
			teleport(player, start.Position + Vector3.new(0, 2, 12))
			car = Vehicles.debugGive(player, "Sedan", start)
			local at = sit(car)
			Jobs.debugLoad(player)
			player:SetAttribute("CargoInBoot", true)
			local there = waitFor(4, function()
				local on = Odd.debugLoad(player)
				return on ~= nil and on.trait == trait and on.model ~= nil and on.car == car
			end)
			check(`{trait}: it's on the roof`, ok and at and there, why or tostring(at))
			return Odd.debugLoad(player)
		end
		-- the server drives, so the speeds are its own
		local function under(velocity, turn)
			car.PrimaryPart:SetNetworkOwner(nil)
			car.PrimaryPart.AssemblyLinearVelocity = velocity
			car.PrimaryPart.AssemblyAngularVelocity = Vector3.new(0, turn or 0, 0)
		end
		local function away(on)
			on.from = car:GetPivot().Position - Vector3.new(ODD.StartsAfter + 50, 0, 0)
			waitFor(2, function()
				return on.started
			end)
		end

		local on = load("lively")
		if on then
			check("it rides with the car", on.model.PrimaryPart.AssemblyRootPart == car.PrimaryPart.AssemblyRootPart)
			check("it's quiet till they're off", not on.started and on.still == 0)
			away(on)
			on.still = ODD.GoatSeconds - 0.3
			check("the goat gets off", waitFor(12, function()
				return on.loose ~= nil
			end))
			local goat = on.loose
			check("so there's nothing to deliver", player:GetAttribute("HasCargo") ~= true and Jobs.debugRun(player).harm == 1)
			check("it's by the car", goat and (goat.Position - car:GetPivot().Position).Magnitude < 30)
			local was = goat and goat.Position
			check("and it wanders", waitFor(12, function()
				return goat ~= nil and (goat.Position - was).Magnitude > 2
			end))
			check("they catch it", Odd.catch(player) and player:GetAttribute("HasCargo") == true)
			check("it's back up", waitFor(4, function()
				local again = Odd.debugLoad(player)
				return again ~= nil and again.loose == nil and again.model ~= nil and workspace:FindFirstChild("LooseGoat") == nil
			end) or player:GetAttribute("CargoInBoot") ~= true)
			check("can't catch it twice", not Odd.catch(player))
		end

		on = load("ticking")
		if on then
			away(on)
			on.fuse = 1
			check("it goes off if they dawdle", waitFor(5, function()
				return on.fuse <= 0
			end) and Jobs.debugRun(player).harm == 1)
			task.wait(0.4)
			check("once, and the job's still on", Jobs.debugRun(player).harm == 1 and player:GetAttribute("HasCargo") == true and on.model == nil)
		end

		on = load("sliding")
		if on then
			away(on)
			local slid = waitFor(4, function()
				under(car.PrimaryPart.CFrame.LookVector * 60, 2)
				return (Jobs.debugRun(player).harm or 0) >= 1
			end)
			check("the piano slides in a hard corner", slid and on.side ~= 0)
			under(Vector3.zero)
		end

		on = load("melting")
		if on then
			away(on)
			local run = Jobs.debugRun(player)
			local full = on.model.PrimaryPart and on.size
			run.startedAt -= 90
			check("the ice shrinks", waitFor(3, function()
				return on.size < full
			end), on.size)
		end
		Jobs.debugFail(player)
		Jobs.debugPauseRuns(true)
		check("nothing left on the roof after", waitFor(3, function()
			return Odd.debugLoad(player) == nil and car:FindFirstChild("IceBlock") == nil
		end))

		-- the helicopter
		local open = Vector3.new(560, 4, 0)
		teleport(player, open)
		Heat.raiseTo(player, 95)
		local craft = Copter.debugSend(player, true)
		check("one comes", craft ~= nil and craft.state == "coming")
		local found = waitFor(20, function()
			Heat.raiseTo(player, 95)
			return craft.sees and craft.state == "on"
		end)
		check("it finds them out in the open", found, craft.state)
		check("and stays up", craft.root.Position.Y > 50, craft.root.Position.Y)
		check("shining its light on them", craft.model:GetAttribute("Sees") == true and craft.model:GetAttribute("Aim") ~= nil)
		local roof = Instance.new("Part")
		roof.Name = "TestRoof"
		roof.Anchored = true
		roof.Size = Vector3.new(300, 1, 300)
		roof.CFrame = CFrame.new(rootOf().Position + Vector3.new(0, 9, 0))
		roof.Transparency = 0.8
		roof.Parent = workspace
		check("not through a roof", waitFor(2, function()
			return not craft.sees
		end))
		craft.seen -= Config.Police.Helicopter.LoseSeconds
		check("it goes looking", waitFor(2, function()
			return craft.state == "searching"
		end), craft.state)
		roof:Destroy()
		check("and spots them if they come out", waitFor(4, function()
			Heat.raiseTo(player, 95)
			return craft.state == "on"
		end), craft.state)
		roof = Instance.new("Part")
		roof.Anchored = true
		roof.Size = Vector3.new(300, 1, 300)
		roof.CFrame = CFrame.new(rootOf().Position + Vector3.new(0, 9, 0))
		roof.Parent = workspace
		waitFor(2, function()
			return not craft.sees
		end)
		craft.seen -= Config.Police.Helicopter.LoseSeconds
		waitFor(2, function()
			return craft.state == "searching"
		end)
		Heat.raiseTo(player, 95)
		craft.seen -= Config.Police.Helicopter.SearchSeconds + 5
		check("it gives up in the end", waitFor(2, function()
			return craft.state == "leaving"
		end), craft.state)
		roof:Destroy()
		local height = craft.root.Position.Y
		task.wait(2)
		check("flying up, not down", craft.root.Position.Y > height, craft.root.Position.Y)
		check("and goes home", waitFor(12, function()
			return Copter.debugCraft(player) == nil and craft.model.Parent == nil
		end))

		-- shot down: from the ground, with whatever they've got
		Heat.raiseTo(player, 95)
		craft = Copter.debugSend(player, true)
		waitFor(20, function()
			Heat.raiseTo(player, 95)
			return craft.state == "on"
		end)
		local Combat = services.CombatService
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		humanoid.Sit = false
		task.wait(0.4)
		local pistol = player.Backpack:FindFirstChild("Pistol")
		if pistol then
			humanoid:EquipTool(pistol)
			task.wait(0.4)
			local full = craft.health
			waitFor(8, function()
				pistol:SetAttribute("Ammo", 5)
				Combat.debugFire(player, craft.model.HitBox.Position)
				task.wait(Config.Weapons.Pistol.FireInterval + 0.05)
				return craft.health < full
			end)
			check("a shot at it tells", craft.health < full and craft.model:GetAttribute("ShotDamage") > 0, `{craft.health} {(craft.model.HitBox.Position - player.Character:GetPivot().Position).Magnitude}`)
			check("but it takes plenty", full >= 40 and craft.state == "on", full)
			craft.health = 1
			waitFor(8, function()
				pistol:SetAttribute("Ammo", 5)
				Combat.debugFire(player, craft.model.HitBox.Position)
				task.wait(Config.Weapons.Pistol.FireInterval + 0.05)
				return craft.state == "down"
			end)
			check("then it's down", craft.state == "down" and not craft.sees)
			check("and gone once it's hit the ground", waitFor(11, function()
				return Copter.debugCraft(player) == nil and craft.model.Parent == nil
			end))
			humanoid:UnequipTools()
		end
		Heat.clear(player)
		Police.debugReset(player)
		Police.leaveAlone(player, false)
		Vehicles.debugGive(player, "Sedan", start)
		check("rank's as it was", services.ProgressionService.rank(player).Id == before.Id)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
