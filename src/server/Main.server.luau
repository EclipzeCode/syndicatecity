--!strict
-- Server entry point. Services are initialized in dependency order.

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
local CombatService = require(Services.CombatService)
local RetaliationService = require(Services.RetaliationService)
local ImpactService = require(Services.ImpactService)
local PoliceService = require(Services.PoliceService)
local TrafficService = require(Services.TrafficService)
local WitnessService = require(Services.WitnessService)
local CameraService = require(Services.CameraService)
local WorldService = require(Services.WorldService)
local MarketService = require(Services.MarketService)
local InterrogationService = require(Services.InterrogationService)
local JailService = require(Services.JailService)
local GoodsService = require(Services.GoodsService)
local BankService = require(Services.BankService)
local DealershipService = require(Services.DealershipService)
local CrewService = require(Services.CrewService)
local RobberyService = require(Services.RobberyService)
local GuideService = require(Services.GuideService)
local TipService = require(Services.TipService)
local RunStatsService = require(Services.RunStatsService)
local PublicStatsService = require(Services.PublicStatsService)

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
TrafficService.init()
WitnessService.init()
CameraService.init()
WorldService.init()
MarketService.init()
CrewService.init()
RobberyService.init()
GuideService.init()
TipService.init()
RunStatsService.init()
PublicStatsService.init()

-- Studio-only test hook: game.ServerStorage.Debug:Invoke("heat", 60) gives every player heat;
-- Invoke("test") runs Tools.ServerTests against the live services; Invoke("contact") accepts a
-- contract and opens its pickup contact's dialogue; Invoke("evidence", 60) adds evidence;
-- Invoke("grudge", 110) sets the Marlow Family's grudge (v0.4 retaliation).
if game:GetService("RunService"):IsStudio() then
	local debug = Instance.new("BindableFunction")
	debug.Name = "Debug"
	debug.OnInvoke = function(command: string, value: number?)
		if command == "test" or command == "contact" then
			local tests = require(game:GetService("ServerStorage").Tools.ServerTests :: ModuleScript) :: any
			return tests({
				HeatService = HeatService,
				BountyService = BountyService,
				EvidenceService = EvidenceService,
				InsiderService = InsiderService,
				SettingsService = SettingsService,
				JobService = JobService,
				PlayerDataService = PlayerDataService,
				EconomyService = EconomyService,
				ReputationService = ReputationService,
				ProgressionService = ProgressionService,
				RetaliationService = RetaliationService,
				ImpactService = ImpactService,
				CombatService = CombatService,
				PoliceService = PoliceService,
				TrafficService = TrafficService,
				WitnessService = WitnessService,
				CameraService = CameraService,
				VehicleService = VehicleService,
				MarketService = MarketService,
				InterrogationService = InterrogationService,
				JailService = JailService,
				GoodsService = GoodsService,
				BankService = BankService,
				DealershipService = DealershipService,
				CrewService = CrewService,
				RobberyService = RobberyService,
				GuideService = GuideService,
				TipService = TipService,
				RunStatsService = RunStatsService,
				StreakService = StreakService,
				PublicStatsService = PublicStatsService,
			}, command)
		end
		if command == "routes" then
			-- Invoke("routes", 10): AI cars time that many contract routes (takes a few minutes)
			return (require(game:GetService("ServerStorage").Tools.RouteTimes :: ModuleScript) :: any)(value)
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
			elseif command == "cash" then
				EconomyService.grant(player, "dirty", value or 1000, "debug")
			elseif command == "clean" then
				-- Invoke("clean", 200000): clean money in the bank (v0.6: buying a boat or plane)
				EconomyService.grant(player, "clean", value or 1000, "debug")
			elseif command == "boat" then
				-- Invoke("boat", 600): a boat on the river at that z
				VehicleService.debugGive(player, "Boat", CFrame.new(1180, -6, value or 600))
			elseif command == "car" and player.Character then
				-- Invoke("car"): a sedan on the ground just in front of them, facing the same way
				VehicleService.debugGive(player, "Sedan", player.Character:GetPivot() * CFrame.new(0, 1.5, -14))
			end
		end
		return true
	end
	debug.Parent = game:GetService("ServerStorage")
end
