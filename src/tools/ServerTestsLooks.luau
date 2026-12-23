-- Tests for how cars look (Shared/Looks, LooksService). ServerTests passes in its helpers;
-- Debug:Invoke("feat tests") runs these with the feats.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Looks = require(ReplicatedStorage.Shared.Looks)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local CarFactory = require(ServerScriptService.Server.Vehicles.CarFactory)

return function(helpers)
	local check = helpers.check

	-- stand-ins for the modeled rims
	local function fakeRims()
		local rims = Instance.new("Model")
		for _, name in { "WheelBlade", "WheelBladeDark", "WheelCrown", "WheelCrownDark" } do
			local p = Instance.new("Part")
			p.Name, p.Size, p.Anchored = name, Vector3.new(0.6, 2.2, 2.2), true
			p.CFrame = CFrame.new(0.2, 0, 20)
			p.Parent = rims
		end
		return rims
	end

	local function ruleTests()
		local sound, stock = true, true
		for _, look in Looks.List do
			local feat = Feats.forLook(look.id)
			sound = sound and Looks.get(look.id) == look and table.find(Looks.Slots, look.slot) ~= nil
			-- (never sold and earned both)
			sound = sound and not (feat and look.price) and (look.price == nil or look.price > 0)
		end
		for _, slot in Looks.Slots do
			stock = stock and Looks.isFree(Looks.stock(slot))
		end
		check("every look is free, sold or earned", sound)
		check("what a car comes with is free", stock)
		local real = true
		for _, feat in Feats.List do
			real = real and (feat.reward.look == nil or (Looks.get(feat.reward.look) ~= nil and (Looks.get(feat.reward.look) :: any).price == nil))
		end
		check("every look a feat gives is real, and never sold", real)
		local horns = true
		for _, look in Looks.List do
			if look.slot == "horn" then
				local notes = Looks.Horns[look.id]
				horns = horns and notes ~= nil and #notes > 0
				for _, note in notes or {} do
					horns = horns and Sounds.Defs[note.sound] ~= nil and note.at + note.length < Config.Looks.HornCooldown
				end
			end
		end
		check("every horn has something to play, and is done before the next", horns)
		check("a look in the wrong slot counts for nothing", Looks.on({ glow = "horn.duet" }, "glow").id == "glow.none")
		check("nor does a made-up one", Looks.on({ finish = "finish.gold" }, "finish").id == "finish.gloss" and Looks.on(nil, "horn").id == "horn.basic")

		local rims = fakeRims()
		local car = CarFactory.build("Sedan", Color3.new(0.2, 0.3, 0.9), CFrame.new(0, 500, 0))
		local body = car:FindFirstChild("Body")
		if body then
			Looks.dress(car, { finish = "finish.metallic", wheels = "wheels.blade", glow = "glow.cyan", horn = "horn.beep" }, body.Color, rims)
			check("the finish goes on its body", body.Material == Enum.Material.Metal and body.Reflectance > 0)
			check("its color stays", body.Color == car:GetAttribute("Paint"))
			local count, outside, left = 0, true, 0
			for _, p in car:GetChildren() do
				if p.Name == "RimPart" then
					count += 1
					local x = car.PrimaryPart.CFrame:PointToObjectSpace(p.Position).X
					outside = outside and math.abs(x) > car.PrimaryPart.Size.X / 2 - 1.6 and math.abs(x) < car.PrimaryPart.Size.X / 2 + 1
					left += if x < 0 then 1 else 0
				end
			end
			check("new rims on all four wheels", count == 8 and left == 4 and outside, count)
			check("in place of its own", car.HubcapFL.Transparency == 1)
			check("the glow and horn are written on it", car:GetAttribute("Glow") == "glow.cyan" and car:GetAttribute("Horn") == "horn.beep")
			Looks.dress(car, nil, body.Color, rims)
			check("and it all comes off", body.Material == Enum.Material.SmoothPlastic and not car:FindFirstChild("RimPart") and car.HubcapFL.Transparency == 0 and car:GetAttribute("Glow") == "glow.none")
		end
		car:Destroy()
		rims:Destroy()
	end

	local function liveTests(services, player)
		local Service, Dealer, Vehicles = services.LooksService, services.DealershipService, services.VehicleService
		local data = services.PlayerDataService.get(player)
		local saved = { looks = data.looks, worn = data.worn, cars = data.cars, clean = data.cleanCash, feats = data.feats }
		data.looks, data.worn, data.cars, data.cleanCash, data.feats = {}, {}, {}, 13000, Feats.new()
		check("nothing to begin with", not Service.unlocked(player, Looks.get("finish.matte")) and Service.unlocked(player, Looks.get("finish.gloss")))
		check("not without knowing the price", not Service.set(player, "Sedan", "finish.matte", nil) and not Service.set(player, "Sedan", "finish.matte", 1) and data.cleanCash == 13000)
		check("bought and put on", Service.set(player, "Sedan", "finish.matte", 4000) and data.cleanCash == 9000 and data.worn.Sedan.finish == "finish.matte")
		check("back to gloss for nothing", Service.set(player, "Sedan", "finish.gloss") and data.worn.Sedan == nil and data.cleanCash == 9000)
		check("and on again", Service.set(player, "Sedan", "finish.matte") and data.cleanCash == 9000)
		check("not on a car that isn't theirs", not Service.set(player, "Van", "finish.matte") and not Service.set(player, "Boat", "finish.matte") and not Service.set(player, "Police", "finish.matte"))
		data.cars = { Van = true }
		check("on every car that is", Service.set(player, "Van", "finish.matte") and data.cleanCash == 9000)
		check("not enough money", not Service.set(player, "Sedan", "glow.cyan", 10000) and data.cleanCash == 9000 and not data.looks["glow.cyan"])
		check("some have to be earned", not Service.set(player, "Sedan", "horn.duet", 0) and not Service.set(player, "Sedan", "horn.duet"))
		services.FeatService.count(player, "partner", 10)
		check("and then they're theirs", Service.set(player, "Sedan", "horn.duet") and data.worn.Sedan.horn == "horn.duet")
		check("rubbish is refused", not Service.set(player, "Sedan", "nonsense") and not Service.set(player, 7, "horn.duet") and not Service.set(player, "Sedan", nil))
		if not Service.available("wheels") then
			check("no wheels before there are models of them", not Service.set(player, "Sedan", "wheels.blade", 5000) and data.cleanCash == 9000)
		end

		-- on the car itself
		local at = player.Character:GetPivot() * CFrame.new(0, 3, -16)
		local car = Vehicles.debugGive(player, "Sedan", at)
		check("a car comes out wearing them", car:GetAttribute("Finish") == "finish.matte" and car:GetAttribute("Horn") == "horn.duet" and car.Body.Reflectance == 0)
		local key = car:GetAttribute("CarKey")
		data.cleanCash = 20000
		check("the one that's out changes at once", Service.set(player, "Sedan", "glow.pink", 10000) and car:GetAttribute("Glow") == "glow.pink")
		check("the police know it all the same", car:GetAttribute("CarKey") == key)
		check("the horn's only for the driver", not Service.horn(player))
		car.DriverSeat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
		task.wait(0.6)
		-- (once: helpers.waitFor asks again when it's done, and by then it's too soon)
		local sounded = false
		check("who can sound it", helpers.waitFor(4, function()
			if not car.DriverSeat.Occupant then
				car.DriverSeat:Sit(player.Character:FindFirstChildOfClass("Humanoid"))
			end
			sounded = sounded or Service.horn(player)
			return sounded
		end))
		check("once in a while", not Service.horn(player))
		player.Character:FindFirstChildOfClass("Humanoid").Sit = false
		task.wait(0.4)
		local view = Service.view(player)
		check("the showroom's told all of it", view.unlocked["glow.pink"] and not view.unlocked["glow.cyan"] and view.worn.Sedan.glow == "glow.pink" and view.progress["finish.pearl"] ~= nil)
		check("the counter's where it's done", not Dealer.isAt(player, Config.Tags.Dealer))
		car:Destroy()
		data.looks, data.worn, data.cars, data.cleanCash, data.feats = saved.looks, saved.worn, saved.cars, saved.clean, saved.feats
		player:SetAttribute("CleanCash", saved.clean)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
