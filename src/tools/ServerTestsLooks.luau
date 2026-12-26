-- Tests for how cars look (Shared/Looks, LooksService) and the body shop (BodyShopService). ServerTests
-- passes in its helpers; Debug:Invoke("looks tests") runs these, and "feat tests" does with the feats.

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

		-- the body shop's
		local only, wraps, moves = true, 0, true
		for _, look in Looks.List do
			if look.shop then
				only = only and look.shop == "body" and look.price ~= nil and Feats.forLook(look.id) == nil
			end
			only = only and (not look.wrap or (look.shop == "body" and look.slot == "livery" and look.kind ~= nil and look.color ~= nil))
			wraps += if look.wrap then 1 else 0
			-- (nothing flashes: no light turns quicker than this)
			moves = moves and (not (look.pulse or look.cycle) or (look.period or 0) >= 2)
		end
		check("what only the body shop sells has a price, and isn't a feat's", only and wraps >= 10, wraps)
		check("no light flashes", moves)
		check("boats and planes take some of them", Looks.fits("tint", "Boat") and Looks.fits("glow", "Boat") and not Looks.fits("smoke", "Boat") and Looks.fits("smoke", "Plane") and not Looks.fits("wheels", "Plane"))
		check("motorcycles aren't glazed", Looks.fits("flame", "Motorcycle") and Looks.fits("smoke", "Motorcycle") and not Looks.fits("tint", "Motorcycle"))
		check("a wrap goes on anything, a livery only on cars", Looks.fitsLook(Looks.get("livery.Kraken"), "Plane") and Looks.fitsLook(Looks.get("livery.none"), "Boat") and not Looks.fitsLook(Looks.get("livery.Stripes"), "Boat") and Looks.fitsLook(Looks.get("livery.Stripes"), "Van"))
		local deep = Looks.get("glow.deep") :: any
		check("a pulse goes there and back", Looks.colorAt(deep, 0) == deep.color and Looks.colorAt(deep, deep.period / 2) == deep.pulse)

		local fake = Instance.new("Model")
		for _, name in { "Camo", "CamoB" } do
			for _, kind in { "Sedan", "Boat", "Plane" } do
				local p = Instance.new("Part")
				p.Name, p.Size, p.Anchored, p.CFrame = kind .. name, Vector3.new(7, 4, 12), true, CFrame.new(0.5, 1, 2)
				p.Parent = fake
			end
		end
		for i, kind in { "Sedan", "Boat", "Plane" } do
			local v = CarFactory.build(kind, Color3.new(0.9, 0.2, 0.2), CFrame.new(60 * i, 520, 0) * CFrame.Angles(0, 1, 0))
			local worn = { livery = "livery.NightCamo", tint = "tint.ruby", plate = "plate.custom", smoke = "smoke.red", finish = "finish.foil" }
			Looks.dress(v, worn, v.Body.Color, nil, fake, "TEST 1")
			local parts, words, placed, joined = 0, 0, true, true
			for _, p in v:GetChildren() do
				if p.Name == "WrapPart" then
					parts += 1
					placed = placed and (p.Position - v.PrimaryPart.CFrame * Vector3.new(0.5, 1, 2)).Magnitude < 0.05
					joined = joined and not p.Anchored and not p.CanCollide and p:FindFirstChildOfClass("Weld") ~= nil
				elseif p.Name == "PlateText" then
					words += 1
					joined = joined and not p.Anchored and p.SurfaceGui.TextLabel.Text == "TEST 1"
					-- (facing out, near its skin)
					local at = v.PrimaryPart.CFrame:PointToObjectSpace(p.Position)
					local out = v.PrimaryPart.CFrame:VectorToObjectSpace(p.CFrame.LookVector)
					placed = placed and out:Dot(Vector3.new(at.X, 0, if math.abs(at.X) > 1 then 0 else at.Z).Unit) > 0.9
				end
			end
			check(`{kind}: a wrap in its two colors, and its words, where they go`, parts == 2 and words == 2 and placed and joined, `{parts} {words} {placed} {joined}`)
			check(`{kind}: its glass is tinted`, v.Windows.Color == (Looks.get("tint.ruby") :: any).color and v:GetAttribute("Smoke") == "smoke.red" and v.Body.Material == Enum.Material.Foil)
			Looks.dress(v, nil, v.Body.Color, nil, fake, "TEST 1")
			check(`{kind}: and it all comes off`, not v:FindFirstChild("WrapPart") and not v:FindFirstChild("PlateText") and v.Windows.Color ~= (Looks.get("tint.ruby") :: any).color)
			v:Destroy()
		end
		fake:Destroy()
	end

	-- Midnight Body Shop, over its counter (BodyShopService)
	local function bodyTests(services, player)
		local Shop, Service, Data = services.BodyShopService, services.LooksService, services.PlayerDataService
		local data = Data.get(player)
		local saved = { looks = data.looks, worn = data.worn, cars = data.cars, clean = data.cleanCash, dirty = data.dirtyCash, plates = data.plates, paints = data.paints }
		data.looks, data.worn, data.cars, data.plates, data.paints = {}, {}, { Boat = true }, {}, {}
		data.cleanCash, data.dirtyCash = 50000, 60000
		local function go(run, ...)
			Shop.debugReset(player)
			return run(player, ...)
		end
		check("a tint, for dirty cash", go(Shop.look, "Sedan", "tint.limo", 6000) and data.dirtyCash == 54000 and data.cleanCash == 50000 and data.worn.Sedan.tint == "tint.limo")
		check("it goes on their boat for nothing", go(Shop.look, "Boat", "tint.limo") and data.dirtyCash == 54000)
		check("the showroom can't sell it", not Service.set(player, "Sedan", "tint.ruby", 10000) and data.cleanCash == 50000 and not data.looks["tint.ruby"])
		check("but puts on what's theirs", Service.set(player, "Sedan", "tint.stock") and Service.set(player, "Sedan", "tint.limo"))
		check("nor does the body shop sell the showroom's", not go(Shop.look, "Sedan", "finish.matte", 4000) and data.dirtyCash == 54000)
		check("feats aren't for sale here either", not go(Shop.look, "Sedan", "finish.pearl", 0) and not data.looks["finish.pearl"])
		check("no smoke for a boat", not go(Shop.look, "Boat", "smoke.red", 12000) and data.dirtyCash == 54000)
		check("not for a plane they haven't got", not go(Shop.look, "Plane", "smoke.red", 12000))
		check("not without the right price", not go(Shop.look, "Sedan", "smoke.red", 1) and not go(Shop.look, "Sedan", "smoke.red"))
		if not Service.stocked(Looks.get("livery.Kraken")) then
			check("no wraps before there are models of them", not go(Shop.look, "Sedan", "livery.Kraken", 50000) and data.dirtyCash == 54000)
		else
			check("a wrap", go(Shop.look, "Sedan", "livery.Dazzle", 32000) and data.dirtyCash == 22000)
			data.dirtyCash = 54000
		end
		check("paint on a boat, for dirty cash", go(Shop.paint, 2, "Boat") and data.paints.Boat == 2 and data.dirtyCash == 54000 - Config.BodyShop.PaintPrice)
		check("which a showroom won't do", not services.DealershipService.buyPaint(player, 3, "Boat"))

		data.dirtyCash = 32000
		check("no plate without words", not go(Shop.look, "Sedan", "plate.custom", 24000) and data.dirtyCash == 32000)
		check("too long, too odd or empty", not go(Shop.plate, "Sedan", "TOOLONGFORIT", 24000) and not go(Shop.plate, "Sedan", "A-B", 24000) and not go(Shop.plate, "Sedan", "  ", 24000) and not go(Shop.plate, "Sedan", 7, 24000) and data.dirtyCash == 32000)
		check("tidied up", Service.plateWords("  ab  12 ", "Sedan") == "AB 12" and Service.plateWords("SEA WITCH 2", "Boat") == "SEA WITCH 2" and Service.plateWords("SEA WITCH 2", "Sedan") == nil)
		check("a plate", go(Shop.plate, "Sedan", "fast 1", 24000) and data.plates.Sedan == "FAST 1" and data.dirtyCash == 8000 and data.worn.Sedan.plate == "plate.custom")
		local again, why = Shop.plate(player, "Sedan", "OTHER")
		check("one new one a minute", not again and why ~= nil and data.plates.Sedan == "FAST 1")
		check("changes are free after that", go(Shop.plate, "Boat", "SEA WITCH") and data.plates.Boat == "SEA WITCH" and data.dirtyCash == 8000)
		player:SetAttribute("PoliceAttention", "suspicious")
		check("not with the police on them", not go(Shop.look, "Sedan", "tint.stock"))
		player:SetAttribute("PoliceAttention", nil)

		local car = services.VehicleService.debugGive(player, "Sedan", player.Character:GetPivot() * CFrame.new(0, 3, -16))
		-- (what the garage fits, it fits too: DealershipService)
		local Dealer = services.DealershipService
		local mods = data.mods
		data.mods, data.dirtyCash = {}, 26000
		Dealer.debugReset(player)
		local fitted, no = Dealer.buyMod(player, "Sedan", "tank")
		check("a long-range tank, for dirty cash", fitted and data.dirtyCash == 1000 and Dealer.hasMod(player, "Sedan", "tank"), no)
		check("and it's in the car that's out", car:GetAttribute("Tank") == true)
		data.mods = mods
		check("the car comes out wearing it", car:FindFirstChild("PlateText") ~= nil and car.PlateText.SurfaceGui.TextLabel.Text == "FAST 1" and car.Windows.Color == (Looks.get("tint.limo") :: any).color)
		check("and what's out changes at once", go(Shop.look, "Sedan", "plate.blank") and not car:FindFirstChild("PlateText"))
		car:Destroy()
		data.looks, data.worn, data.cars, data.cleanCash, data.dirtyCash, data.plates, data.paints = saved.looks, saved.worn, saved.cars, saved.clean, saved.dirty, saved.plates, saved.paints
		player:SetAttribute("CleanCash", saved.clean)
		player:SetAttribute("DirtyCash", saved.dirty)
		Shop.debugReset(player)
	end

	local function carTests(services, player)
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

	local function liveTests(services, player)
		carTests(services, player)
		bodyTests(services, player)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
