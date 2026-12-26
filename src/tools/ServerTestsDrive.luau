-- Tests for filling up from the driver's seat (Shared/FuelZones, VehicleService.fill).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FuelZones = require(ReplicatedStorage.Shared.FuelZones)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local F = Config.Vehicles.Fuel

	local function ruleTests()
		check("planes, boats and supercars pay more for it", FuelZones.priceOf("Plane") == 100 and FuelZones.priceOf("Boat") == 5 and FuelZones.priceOf("Seraph") == 10
			and FuelZones.priceOf("Kestrel") == 10 and FuelZones.priceOf("Sedan") == F.PricePerPercent and FuelZones.priceOf(nil) == F.PricePerPercent)
		check("a plane goes two and a half times as far", F.TankStuds.Plane == 225000)
		local strip = FuelZones.List[1]
		check("in the box is in", FuelZones.inside("car", strip.at + Vector3.new(strip.half.X - 1, 2, 0)) == strip)
		check("past the line is out", FuelZones.inside("car", strip.at + Vector3.new(strip.half.X + 1, 2, 0)) == nil)
		check("flying over doesn't count", FuelZones.inside("car", strip.at + Vector3.new(0, 40, 0)) == nil)
		check("a plane needs an airfield", FuelZones.inside("plane", strip.at) == nil)
		local _, gap = FuelZones.nearest("car", strip.at + Vector3.new(strip.half.X + 30, 0, 0))
		check("how far off it is", math.abs(gap - 30) < 0.01, gap)
		local kinds = {}
		for _, zone in FuelZones.List do
			kinds[zone.kind] = (kinds[zone.kind] or 0) + 1
		end
		check("somewhere for everything to fill up", kinds.car == 6 and kinds.plane == 2 and kinds.boat == 3)
	end

	local function liveTests(services, player)
		local Vehicles = services.VehicleService
		local data = services.PlayerDataService.get(player)
		local savedFuel = table.clone(data.fuel)
		local dirty, clean = data.dirtyCash, data.cleanCash
		for _, pump in CollectionService:GetTagged(Config.Tags.FuelPump) do
			check("every pump's in a box", FuelZones.inside("car", pump.Position) ~= nil)
		end
		for _, pad in CollectionService:GetTagged(Config.Tags.CarSpawn) do
			local kind = FuelZones.kindOf(pad:GetAttribute("VehicleType"))
			if kind ~= "car" then
				local _, gap = FuelZones.nearest(kind, pad.Position)
				check(`the {kind} at {pad:GetAttribute("Lot")} is by a box`, gap < 12, gap)
			end
		end
		local zone = FuelZones.List[1]
		teleport(player, zone.at + Vector3.new(0, 3, 14))
		task.wait(0.5)
		local car = Vehicles.debugGive(player, "Sedan", CFrame.new(zone.at + Vector3.new(0, 3.5, 6)), 2)
		task.wait(1)
		data.dirtyCash, data.cleanCash = 40, 1000
		check("not from outside the car", not Vehicles.fill(player))
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		local function sit()
			car.DriverSeat:Sit(humanoid)
			return waitFor(5, function()
				return Vehicles.getDriver(car) == player
			end)
		end
		check("at the wheel", sit())
		Vehicles.debugSetFuel(car, 40)
		local got, why
		local started = os.clock()
		check("it starts from the driver's seat", (Vehicles.fill(player, function(percent, ended)
			got, why = percent, ended
		end)))
		check("and says so", car:GetAttribute("Filling") == true)
		waitFor(6, function()
			return got ~= nil
		end)
		local took = os.clock() - started
		check("it fills up", got == 60 and why == "full" and Vehicles.getFuel(car) > 99.9, `{got} {why} {Vehicles.getFuel(car)}`)
		check("in a couple of seconds", took > 1 and took < 4, took)
		check("dirty cash first, then clean", data.dirtyCash == 0 and math.abs(data.cleanCash - 980) <= 1, `{data.dirtyCash} {data.cleanCash}`)
		check("a full tank takes no more", not Vehicles.fill(player))
		car:SetAttribute("Tank", true)
		check("the long-range tank goes twice as far", VehiclePhysics.factor(car, "Fuel") == 0.5, VehiclePhysics.factor(car, "Fuel"))
		car:SetAttribute("Tank", nil)

		Vehicles.debugSetFuel(car, 10)
		got = nil
		Vehicles.fill(player, function(percent, ended)
			got, why = percent, ended
		end)
		task.wait(0.6)
		Vehicles.fill(player)
		waitFor(2, function()
			return got ~= nil
		end)
		check("asking again stops it", why == "stopped" and got and got > 5 and got < 60, `{got} {why}`)

		Vehicles.debugSetFuel(car, 10)
		got = nil
		Vehicles.fill(player, function(percent, ended)
			got, why = percent, ended
		end)
		task.wait(0.4)
		car:PivotTo(car:GetPivot() + Vector3.new(0, 0, -90))
		waitFor(2, function()
			return got ~= nil
		end)
		check("driving off stops it", why == "left", why)
		check("no filling up on the road", not Vehicles.fill(player))

		car:PivotTo(CFrame.new(zone.at + Vector3.new(0, 3.5, 6)))
		task.wait(1)
		Vehicles.debugSetFuel(car, 0)
		data.dirtyCash, data.cleanCash = 12, 0
		got = nil
		Vehicles.fill(player, function(percent, ended)
			got, why = percent, ended
		end)
		waitFor(4, function()
			return got ~= nil
		end)
		check("you get what you can pay for", why == "broke" and got == 12 and data.dirtyCash == 0, `{got} {why} {data.dirtyCash}`)

		-- the rims stay inside the tires, whichever models are in
		local proud: string? = nil
		for _, corner in { "FL", "FR", "RL", "RR" } do
			local tire = car:FindFirstChild("Wheel" .. corner) :: BasePart?
			local rim = car:FindFirstChild("Hubcap" .. corner) :: BasePart?
			if tire and rim then
				local side = if string.sub(corner, 2) == "L" then -1 else 1
				local out = tire.CFrame:PointToObjectSpace(rim.Position).X * side + rim.Size.X / 2
				if out > tire.Size.X / 2 then
					proud = `{corner} by {out - tire.Size.X / 2}`
				end
			end
		end
		check("no rim stands out past its tire", proud == nil, proud)
		local open: string? = nil
		for _, template in game:GetService("ServerStorage").Assets.Vehicles:GetChildren() do
			for _, p in template:GetChildren() do
				if p:IsA("MeshPart") and (string.find(p.Name, "^Wheel") or string.find(p.Name, "^Hubcap")) and not (p :: any).DoubleSided then
					open = `{template.Name}'s {p.Name}`
				end
			end
		end
		check("no tire or rim can be seen through", open == nil, open)
		-- what's a crash and what's only hard driving, up out of everything's way
		do
			local CrashSense = require(game:GetService("ReplicatedStorage").Shared.CrashSense)
			local at = CFrame.new(0, 3000, 0)
			local set = Instance.new("Folder")
			set.Name = "CrashTest"
			set.Parent = workspace
			local function block(size: Vector3, cf: CFrame): Part
				local b = Instance.new("Part")
				b.Anchored, b.Size, b.CFrame, b.Parent = true, size, at * cf, set
				return b
			end
			local body = block(Vector3.new(7.4, 2.4, 15), CFrame.identity)
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = { body }
			params.RespectCanCollide = true
			local V = Vector3.new
			-- (a wall 1 stud off its right side and one 1 stud ahead, then a curb and a slope ahead)
			local side = block(V(1, 10, 60), CFrame.new(5.2, 0, 0))
			check("a hard turn beside a wall isn't a crash", CrashSense.struck(body, V(0, 0, -109), V(-15, 0, 1), params) == nil)
			check("nor is braking beside one", CrashSense.struck(body, V(0, 0, -109), V(0, 0, 16), params) == nil)
			check("sliding into it is", CrashSense.struck(body, V(100, 0, -60), V(-101, 0, 5), params) ~= nil)
			check("scraping along it isn't", CrashSense.struck(body, V(60, 0, -90), V(-66, 0, 5), params) == nil)
			side:Destroy()
			local wall = block(V(40, 10, 1), CFrame.new(0, 0, -9))
			local hit, hard = CrashSense.struck(body, V(0, 0, -95), V(0, 0, 95), params)
			check("driving into a wall at speed is a crash", hit ~= nil and hard >= 94, hard)
			check("bumping it at town speed isn't", CrashSense.struck(body, V(0, 0, -75), V(0, 0, 80), params) == nil)
			check("it's seen coming", (CrashSense.ahead(body, V(0, 0, -95), 0.09, params)) ~= nil)
			wall:Destroy()
			local curb = block(V(40, 1, 8), CFrame.new(0, -1.2, -12))
			check("a curb isn't one", CrashSense.struck(body, V(0, 0, -100), V(0, 0, 30), params) == nil and CrashSense.ahead(body, V(0, 0, -100), 0.09, params) == nil)
			curb:Destroy()
			block(V(40, 1, 40), CFrame.new(0, 1, -26) * CFrame.Angles(math.rad(22), 0, 0))
			check("nor is a slope", CrashSense.struck(body, V(0, 0, -100), V(0, 0, 30), params) == nil and CrashSense.ahead(body, V(0, 0, -100), 0.09, params) == nil)
			set:Destroy()
		end

		humanoid.Sit = false
		task.wait(0.5)
		car:Destroy()
		data.fuel = savedFuel
		data.dirtyCash, data.cleanCash = dirty, clean
		player:SetAttribute("DirtyCash", dirty)
		player:SetAttribute("CleanCash", clean)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
