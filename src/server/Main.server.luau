--!strict
-- Server entry point. Services are initialized in dependency order.

local Remotes = require(game:GetService("ReplicatedStorage").Shared.Remotes)
local Services = script.Parent.Services

local PlayerDataService = require(Services.PlayerDataService)
local EconomyService = require(Services.EconomyService)
local ReputationService = require(Services.ReputationService)
local ProgressionService = require(Services.ProgressionService)
local BountyService = require(Services.BountyService)
local HeatService = require(Services.HeatService)
local EvidenceService = require(Services.EvidenceService)
local InsiderService = require(Services.InsiderService)
local SettingsService = require(Services.SettingsService)
local VehicleService = require(Services.VehicleService)
local JobService = require(Services.JobService)
local StreakService = require(Services.StreakService)
local SurpriseService = require(Services.SurpriseService)
local PartnerService = require(Services.PartnerService)
local CombatService = require(Services.CombatService)
local RetaliationService = require(Services.RetaliationService)
local ImpactService = require(Services.ImpactService)
local PoliceService = require(Services.PoliceService)
local TrafficService = require(Services.TrafficService)
local WitnessService = require(Services.WitnessService)
local CameraService = require(Services.CameraService)
local WorldService = require(Services.WorldService)
local PvpService = require(Services.PvpService)
local GadgetService = require(Services.GadgetService)
local FeatService = require(Services.FeatService)
local LooksService = require(Services.LooksService)
local MarketService = require(Services.MarketService)
local InterrogationService = require(Services.InterrogationService)
local JailService = require(Services.JailService)
local YardService = require(Services.YardService)
local GoodsService = require(Services.GoodsService)
local BankService = require(Services.BankService)
local DealershipService = require(Services.DealershipService)
local CrewService = require(Services.CrewService)
local HideoutService = require(Services.HideoutService)
local OutfitService = require(Services.OutfitService)
local BailService = require(Services.BailService)
local CompoundService = require(Services.CompoundService)
local MatesService = require(Services.MatesService)
local RobberyService = require(Services.RobberyService)
local GuideService = require(Services.GuideService)
local TipService = require(Services.TipService)
local RunStatsService = require(Services.RunStatsService)
local PublicStatsService = require(Services.PublicStatsService)
local BestsService = require(Services.BestsService)
local HeistService = require(Services.HeistService)
local EventService = require(Services.EventService)
local HuntService = require(Services.HuntService)
local PriceService = require(Services.PriceService)
local TurfService = require(Services.TurfService)
local ConvoyService = require(Services.ConvoyService)
local RivalYardService = require(Services.RivalYardService)
local SlackwaterService = require(Services.SlackwaterService)
local RookService = require(Services.RookService)
local IdeasService = require(Services.IdeasService)
local BikeService = require(Services.BikeService)
local StuntService = require(Services.StuntService)
local RaceService = require(Services.RaceService)
local WeatherService = require(Services.WeatherService)
local PatrolService = require(Services.PatrolService)
local EmoteService = require(Services.EmoteService)
local RadioService = require(Services.RadioService)
local PoolService = require(Services.PoolService)
local ArcadeService = require(Services.ArcadeService)
local MeetService = require(Services.MeetService)
local HangoutService = require(Services.HangoutService)
local FrontService = require(Services.FrontService)
local HqService = require(Services.HqService)
local HandService = require(Services.HandService)
local DuckService = require(Services.DuckService)
local StoryService = require(Services.StoryService)
local SideService = require(Services.SideService)
local TaleService = require(Services.TaleService)
local TrainService = require(Services.TrainService)
local RouteService = require(Services.RouteService)
local CasinoService = require(Services.CasinoService)
local RoadsideService = require(Services.RoadsideService)
local JailbreakService = require(Services.JailbreakService)
local LootService = require(Services.LootService)
local OddCargoService = require(Services.OddCargoService)
local HelicopterService = require(Services.HelicopterService)
local ArenaService = require(Services.ArenaService)
local RivalsService = require(Services.RivalsService)
local AdminService = require(Services.AdminService)
local GunShopService = require(Services.GunShopService)
local BodyShopService = require(Services.BodyShopService)

PlayerDataService.init()
EconomyService.init()
ReputationService.init()
ProgressionService.init()
BountyService.init()
HeatService.init()
EvidenceService.init()
InsiderService.init()
SettingsService.init()
GoodsService.init()
BankService.init()
DealershipService.init()
VehicleService.init()
JobService.init()
StreakService.init()
CombatService.init()
RetaliationService.init()
ImpactService.init()
PoliceService.init()
InterrogationService.init()
JailService.init()
YardService.init()
TrafficService.init()
WitnessService.init()
CameraService.init()
WorldService.init()
MarketService.init()
CrewService.init()
-- (who a compound's gate opens for)
HideoutService.setFriends(function(player)
	local host = PartnerService.hostOf(player) or player
	local list = OutfitService.members(player)
	for _, friend in { player, host, table.unpack(PartnerService.membersOf(host)) } do
		if not table.find(list, friend) then
			table.insert(list, friend)
		end
	end
	return list
end)
HideoutService.init()
RobberyService.init()
GuideService.init()
TipService.init()
RunStatsService.init()
SurpriseService.init()
PartnerService.init()
OutfitService.init()
CompoundService.init()
PvpService.init()
GadgetService.init()
FeatService.init()
LooksService.init()
BailService.init()
MatesService.init()
PublicStatsService.init()
BestsService.init()
HeistService.init()
EventService.init()
PriceService.init()
TurfService.init()
ConvoyService.init()
RookService.init()
BikeService.init()
StuntService.init()
RaceService.init()
WeatherService.init()
OddCargoService.init()
HelicopterService.init()
PatrolService.init()
JailbreakService.init()
LootService.init()
EmoteService.init()
RadioService.init()
PoolService.init()
ArcadeService.init()
MeetService.init()
HangoutService.init()
FrontService.init()
HqService.init()
HandService.init()
DuckService.init()
StoryService.init()
SideService.init()
TrainService.init()
RouteService.init()
CasinoService.init()
RoadsideService.init()
TaleService.init()
IdeasService.init()

Remotes.func("GetStreet").OnServerInvoke = function(player: Player)
	return { races = RaceService.view(player), stunts = StuntService.view(player), train = TrainService.view(), casino = CasinoService.view(player) }
end
Remotes.func("GetRoutes").OnServerInvoke = RouteService.view
Remotes.func("SideAction").OnServerInvoke = function(player: Player, action: unknown, id: unknown)
	if action == "route" then
		return RouteService.pay(player, id)
	elseif action == "prep" then
		return CasinoService.prep(player, id)
	end
	return false, "Bad request"
end
ArenaService.init()
RivalsService.init()
AdminService.init()
GunShopService.init()
BodyShopService.init()
RivalYardService.init()
SlackwaterService.init()

Remotes.event("ClientReady").OnServerEvent:Connect(function(player)
	player:SetAttribute("ClientReady", true)
end)

-- Studio-only test hook: game.ServerStorage.Debug:Invoke("heat", 60) gives every player heat;
-- Invoke("test") runs Tools.ServerTests against the live services; Invoke("contact") accepts a
-- contract and opens its pickup contact's dialogue; Invoke("evidence", 60) adds evidence;
-- Invoke("grudge", 110) sets the Marlow Family's grudge (v0.4 retaliation); Invoke("surprise", 2)
-- puts every player on a loaded car job, at the wheel at its pickup, with a surprise on the way
-- (1: a new dropoff, 2: a rival's car, 3: a buyer's offer).
if game:GetService("RunService"):IsStudio() then
	-- A sedan next to the player, on whichever side there's ground (some pickups are at the edge of
	-- a pier).
	local function carBeside(player: Player): Model
		local at = (player.Character :: Model):GetPivot()
		local beside = at * CFrame.new(0, 4, -14)
		for _, offset in { CFrame.new(0, 4, -14), CFrame.new(0, 4, 14), CFrame.new(14, 4, 0), CFrame.new(-14, 4, 0) } do
			local ground = workspace:Raycast((at * offset).Position, Vector3.new(0, -14, 0))
			if ground and ground.Material ~= Enum.Material.Water then
				beside = at * offset
				break
			end
		end
		return VehicleService.debugGive(player, "Sedan", beside)
	end
	local debug = Instance.new("BindableFunction")
	debug.Name = "Debug"
	debug.OnInvoke = function(command: string, value: number?)
		-- ("pvp tests": just those)
		local only = string.match(command, "^(%a+) tests$")
		if only or command == "test" or command == "contact" or command == "partners" then
			local tests = require(game:GetService("ServerStorage").Tools.ServerTests :: ModuleScript) :: any
			local services = {}
			for _, module in script.Parent.Services:GetChildren() do
				services[module.Name] = require(module) :: any
			end
			local LONGER: { [string]: string } = { event = "events", hideout = "hideouts", sting = "stings", outfit = "outfits", feat = "feats" }
			return tests(services, if only then LONGER[only] or only else command)
		end
		if command == "pair" then
			-- Invoke("pair"): the first two players paired up in a car, on a loaded job (then
			-- Invoke("rival") for a chase)
			local host, mate = table.unpack(game:GetService("Players"):GetPlayers())
			if not mate then
				return "needs two players"
			end
			PartnerService.leave(host)
			PartnerService.debugReset()
			for _, player in { host, mate } do
				GuideService.skip(player)
				JobService.debugFail(player)
			end
			ProgressionService.debugSet(host, 900, "kingpin")
			local offered = JobService.debugBoardWithTerms("disclosed")
			JobService.debugAccept(host, offered and offered.id)
			JobService.debugSetTrait(host, nil)
			local car = carBeside(host)
			mate.Character:PivotTo(host.Character:GetPivot() * CFrame.new(5, 0, 0))
			task.wait(1)
			print("[Debug] pair:", PartnerService.invite(host, mate.UserId), PartnerService.answer(mate, true))
			JobService.debugLoad(host)
			car:FindFirstChild("DriverSeat"):Sit(host.Character:FindFirstChildOfClass("Humanoid"))
			car:FindFirstChild("PassengerSeat"):Sit(mate.Character:FindFirstChildOfClass("Humanoid"))
			return true
		end
		if command == "own" then
			-- Invoke("own"): everyone owns every car, the boat and the plane
			local dealership = require(game:GetService("ReplicatedStorage").Shared.Config).Dealership
			for _, player in game:GetService("Players"):GetPlayers() do
				local data = PlayerDataService.get(player)
				for _, car in if data then dealership.Cars else {} do
					(data :: any).cars[car.Type] = true
				end
				for craft in if data then dealership.Craft else {} do
					(data :: any).cars[craft] = true
				end
			end
			return true
		end
		if command == "gear" then
			-- Invoke("gear"): everyone has one of every weapon, and a vest on
			for _, player in game:GetService("Players"):GetPlayers() do
				local data = PlayerDataService.get(player)
				if data then
					data.inventory.baton, data.inventory.shotgun, data.inventory.smoke = 1, 1, 4
					data.inventory.revolver, data.inventory.smg, data.inventory.double, data.inventory.lever = 1, 1, 1, 1
					data.guns.carried = nil
					data.inventory.rifle, data.inventory.marksman, data.inventory.spikes, data.inventory.emp = 1, 1, 4, 2
					PvpService.wearVest(player)
					CombatService.refreshGear(player)
				end
			end
			return true
		end
		if command == "event" then
			-- Invoke("event", "hotdrop") or "crackdown": that server event now, whoever's on (nil or 0 ends it);
			-- "land" brings a hot drop down at once
			local on = EventService.debugActive()
			if (value :: any) == "land" then
				if on and on.landsAt then
					on.landsAt = 0
				end
			elseif type(value) == "string" then
				EventService.debugEnd()
				for _, player in game:GetService("Players"):GetPlayers() do
					GuideService.skip(player)
				end
				on = EventService.debugStart(value)
				return on ~= nil and (on.place or true)
			else
				EventService.debugEnd()
			end
			return true
		end
		if command == "rooks" then
			-- Invoke("rooks"): the Rooks' van sets out; Invoke("rooks", "stop") stops it where it is
			if (value :: any) == "stop" then
				RookService.debugStop()
			else
				-- (Invoke("rooks", "marlow armored"): whose it is, and in what)
				local words = string.split(tostring(value or ""), " ")
				RookService.debugStart(words[1], words[2])
			end
			local run = RookService.debugRun()
			return run ~= nil and run.car:GetPivot().Position
		end
		if command == "routes" then
			-- Invoke("routes", 10): AI cars time that many contract routes (takes a few minutes)
			return (require(game:GetService("ServerStorage").Tools.RouteTimes :: ModuleScript) :: any)(value)
		end
		if command == "pay" then
			-- Invoke("pay"): what 600 fresh jobs of each kind and tier are worth
			return JobService.debugPay(value or 600)
		end
		if command == "board" then
			-- Invoke("board", 40): that many made-up players on the top 100 (in Studio's memory only)
			local ranks = { "courier", "runner", "hauler", "captain", "kingpin" }
			for i = 1, value or 40 do
				PublicStatsService.debugSeed(900000000 + i, `Smuggler_{i}`, { hidden = i == 3, rank = ranks[i % 5 + 1], streetRep = i * 25, contracts = if i == 3 then nil else i * i * 3 })
			end
			return true
		end
		for _, player in game:GetService("Players"):GetPlayers() do
			if command == "heat" then
				HeatService.add(player, value or 60)
			elseif command == "weather" then
				-- Invoke("weather", "rain"), "fog", "dust" or "clear"
				WeatherService.set(value or "clear")
			elseif command == "patrol" then
				-- Invoke("patrol"): signs on for a shift, with a call straight away (0: signs off)
				if value == 0 then
					PatrolService.finish(player)
				else
					print("[Debug] patrol:", PatrolService.signOn(player))
					PatrolService.debugCall(player)
				end
			elseif command == "breach" then
				JailbreakService.debugBreach(nil)
			elseif command == "helicopter" then
				HeatService.raiseTo(player, 95)
				HelicopterService.debugSend(player, value ~= 0)
			elseif command == "surprise" then
				GuideService.skip(player)
				JobService.debugFail(player)
				RetaliationService.debugEndSquad(player)
				-- (cash on delivery: dropping upfront jobs leaves debts that block the next one)
				local offered = JobService.debugBoardWithTerms("disclosed")
				JobService.debugAccept(player, offered and offered.id)
				JobService.debugSetTrait(player, nil)
				local contract = JobService.debugActive(player)
				for _, pickup in game:GetService("CollectionService"):GetTagged(require(game:GetService("ReplicatedStorage").Shared.Config).Tags.Pickup) do
					if contract and pickup.Name == contract.pickupName and player.Character then
						player:RequestStreamAroundAsync((pickup :: BasePart).Position, 3)
						player.Character:PivotTo((pickup :: BasePart).CFrame + Vector3.new(0, 4, 0))
					end
				end
				local car = carBeside(player)
				JobService.debugLoad(player)
				task.wait(5)
				local seat = car:FindFirstChildWhichIsA("VehicleSeat", true)
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if seat and humanoid then
					seat:Sit(humanoid)
					task.wait(0.5)
				end
				print("[Debug] surprise:", SurpriseService.debugStart(player, ({ "reroute", "chase", "offer" } :: { any })[value or 1]))
			elseif command == "rep" then
				-- Invoke("rep", 30): that much reputation with every syndicate
				for _, syndicate in require(script.Parent.Jobs.Syndicates).List do
					ReputationService.add(player, syndicate.id, value or 30)
				end
			elseif command == "goods" then
				-- Invoke("goods"): a hot gold watch and two clean laptops, for the fence
				GoodsService.add(player, "watch:hot", 1)
				GoodsService.add(player, "laptops", 2)
			elseif command == "evidence" then
				-- Invoke("evidence", 60): a piece of evidence that strong (0 empties the file)
				if value == 0 then
					EvidenceService.debugClear(player)
				else
					EvidenceService.add(player, { kind = "debug", strength = value or 30 })
				end
			elseif command == "grudge" then
				-- Invoke("grudge", 110): the Marlow Family's grudge at that score (Config.Retaliation.Levels)
				RetaliationService.debugSetScore(player, "marlow", value or 110)
			elseif command == "mission" then
				-- Invoke("mission", "van"): that mission of the story, from the top (Shared/Missions)
				StoryService.debugStart(player, value)
			elseif command == "train" then
				-- Invoke("train", 20): the freight train, as if it left that long ago
				TrainService.debugGo(value)
			elseif command == "casino" then
				-- Invoke("casino"): the groundwork's all done, and it can be done alone
				ProgressionService.debugSet(player, math.max(ProgressionService.streetRep(player), 150), "hauler")
				CasinoService.debugReady(player, true)
				CasinoService.debugMinCrew(1)
			elseif command == "roadside" then
				-- Invoke("roadside", "lift"): somebody at the roadside ahead (Shared/Roadside), while driving
				print("[Debug] roadside:", RoadsideService.start(player, value))
			elseif command == "scene" then
				-- Invoke("scene", "cardsTable"): that cutscene, wherever they are
				local data: any = PlayerDataService.get(player)
				if data and typeof(value) == "string" then
					data.tales.seen[value] = true
					print("[Debug] scene:", (require(Services.SceneService) :: any).again(player, value))
				end
			elseif command == "hands" then
				-- Invoke("hands"): June, Benny and Tino all work for them
				for _, who in { "june", "benny", "tino" } do
					HandService.hire(player, who)
				end
			elseif command == "cash" then
				EconomyService.grant(player, "dirty", value or 1000, "debug")
			elseif command == "clean" then
				-- Invoke("clean", 200000): clean money in the bank (v0.6: buying a boat or plane)
				EconomyService.grant(player, "clean", value or 1000, "debug")
			elseif command == "rival" then
				-- Invoke("rival"): loads the cargo of whoever's on a job, and sends a rival after it
				-- (for two players: pair up and get in a car first)
				if JobService.isOnJob(player) then
					if player:GetAttribute("HasCargo") ~= true then
						JobService.debugLoad(player)
					end
					print("[Debug] rival:", SurpriseService.debugStart(player, "chase"))
				end
			elseif command == "arrest" then
				-- Invoke("arrest", userId): arrests that player (nil: everyone)
				if value == nil or player.UserId == value then
					PoliceService.bust(player)
				end
			elseif command == "heist" then
				-- Invoke("heist"): a heist call now, even alone and below the rank (Invoke("heist", 0)
				-- ends one that's on; "Docks" or "Airfield" asks for that one)
				if value == 0 then
					HeistService.debugEnd()
				else
					HeistService.debugMinCrew(1)
					ProgressionService.debugSet(player, math.max(ProgressionService.streetRep(player), 900), "kingpin")
					print("[Debug] heist call:", HeistService.debugCall(player, if value == "Docks" or value == "Airfield" then value else nil) or "sent")
				end
			elseif command == "bests" then
				-- Invoke("bests"): a few sample bests, and a friend faster on one route, for the Ranks app
				BestsService.debugSample(player)
			elseif command == "boat" then
				-- Invoke("boat", 600): a boat on the river at that z
				VehicleService.debugGive(player, "Boat", CFrame.new(1180, -6, value or 600))
			elseif command == "car" and player.Character then
				-- Invoke("car"[, "Kestrel"]): a sedan (or that car) on the ground just in front of them, facing the same way
				VehicleService.debugGive(player, if type(value) == "string" then value else "Sedan", player.Character:GetPivot() * CFrame.new(0, 1.5, -14))
			elseif command == "fuel" then
				-- Invoke("fuel", 10): that much in the tank of what they're driving
				local car = VehicleService.getOccupiedCar(player)
				if car then
					VehicleService.debugSetFuel(car, value or 10)
				end
			elseif command == "plane" and player.Character then
				-- Invoke("plane"): a plane on the ground just in front of them, facing the same way
				VehicleService.debugGive(player, "Plane", player.Character:GetPivot() * CFrame.new(0, 4, -24))
			end
		end
		return true
	end
	debug.Parent = game:GetService("ServerStorage")
	-- a two-player test, started with "partners" as its argument (Tools.ServerTestsPartners)
	task.spawn(function()
		local tests = game:GetService("StudioTestService")
		local ok, argument = pcall(tests.GetTestArgs, tests)
		if ok and (argument == "partners" or argument == "crew") then
			-- ("crew": three of them)
			local players = game:GetService("Players")
			while #players:GetPlayers() < (if argument == "crew" then 3 else 2) do
				task.wait(0.5)
			end
			task.wait(12)
			local _, result = pcall(debug.Invoke, debug, "partners")
			tests:EndTest(tostring(result))
		end
	end)
end
