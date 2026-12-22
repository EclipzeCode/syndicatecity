-- Tests for police stings (Jobs/Stings, JobService). ServerTests passes in its helpers;
-- Debug:Invoke("sting tests") runs these alone.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local ContactLines = require(ServerScriptService.Server.Jobs.ContactLines)
local Stings = require(ServerScriptService.Server.Jobs.Stings)

return function(helpers)
	local check, teleport = helpers.check, helpers.teleport
	local CFG = Config.Stings

	local function ruleTests()
		local rng = Random.new(7)
		check("only cash jobs of a Runner's size or more can be a sting", Stings.possible("car", "disclosed") and Stings.possible("van", "disclosed")
			and not Stings.possible("backpack", "disclosed") and not Stings.possible("car", "upfront") and not Stings.possible("plane", "disclosed"))
		local count, onCard, atPickup = 0, 0, 0
		for _ = 1, 4000 do
			count += if Stings.roll(rng, "car", "disclosed") then 1 else 0
			local signs = Stings.signs(rng)
			onCard += if table.find(signs, "pay") or table.find(signs, "note") then 1 else 0
			atPickup += if table.find(signs, "contact") then 1 else 0
		end
		check("about as often as they should", math.abs(count / 4000 - CFG.Chance) < 0.03, count)
		check("there's always a sign on the card", onCard == 4000)
		check("and often one at the pickup", math.abs(atPickup / 4000 - CFG.SecondSignChance) < 0.04, atPickup)
		check("the pay sign is hard to miss, and more than a scam's", Stings.promise(rng, 1000) >= 1800 and CFG.PayScale[1] > Config.Payments.GenerousScale[2])
		check("walking away pays less than a job", Stings.thanks(1000) > 0 and Stings.thanks(1000) < 1000 * 0.6)
	end

	local function liveTests(services, player)
		local Jobs, Rep, Economy, Evidence = services.JobService, services.ReputationService, services.EconomyService, services.EvidenceService
		local Heat, Police = services.HeatService, services.PoliceService
		local savedRep = Rep.get(player, "saltline")
		local function calm()
			Heat.clear(player)
			Police.debugReset(player)
		end
		local function startJob(sting)
			Jobs.debugFail(player)
			calm()
			local contract = Jobs.debugBoardWithTerms("disclosed", "saltline")
			Jobs.debugSetDebt(player, "saltline", 0)
			Jobs.debugAccept(player, contract.id)
			Jobs.debugSetScam(player, false)
			Jobs.debugSetSting(player, sting)
			return contract
		end
		local function drive(contract)
			Jobs.debugLoad(player)
			for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
				if part.Name == contract.dropoffName then
					teleport(player, part.Position)
				end
			end
			task.wait(0.2)
			calm()
		end
		local function filed()
			local count = 0
			for _, piece in Evidence.pieces(player) do
				count += if piece.kind == "sting" then 1 else 0
			end
			return count
		end

		-- the board
		Jobs.debugPauseStings(false)
		local noted, wrong = 0, 0
		for _ = 1, 250 do
			local contract = Jobs.debugGenerate("car")
			if contract and table.find(ContactLines.Notes.sting, contract.note or "") then
				noted += 1
				wrong += if contract.terms ~= "disclosed" then 1 else 0
			end
			if contract then
				for key in contract :: any do
					wrong += if string.find(string.lower(key), "sting") then 1 else 0
				end
			end
		end
		Jobs.debugPauseStings(true)
		check("stings turn up on the board, and only their signs show", noted > 0 and wrong == 0, `{noted} {wrong}`)

		Rep.add(player, "saltline", 30 - Rep.get(player, "saltline"))
		Evidence.debugClear(player)

		-- handing it over
		local contract = startJob(true)
		drive(contract)
		Jobs.debugOpenHandover(player)
		local reply = Jobs.debugHandoverAction(player, "ask")
		check("a cop doesn't know the word", reply and reply.kind == "suspicious" and not reply.close and table.find(ContactLines.Collector.stingAsk, reply.line) ~= nil)
		check("and the police can't move it somewhere else", Jobs.midRun(player) == nil)
		local rep, cash = Rep.get(player, "saltline"), Economy.balance(player, "dirty")
		local before = filed()
		check("handing it over springs it", Jobs.debugAnswerHandover(player, contract.units))
		check("the cargo's gone and nobody pays", Jobs.debugActive(player) == nil and Economy.balance(player, "dirty") == cash and not player:GetAttribute("HasCargo"))
		check("but the syndicate doesn't mind: it was never theirs", Rep.get(player, "saltline") == rep)
		check("wanted on the spot", Heat.isWanted(player) and Heat.getHeat(player) >= CFG.Heat - 5, Heat.getHeat(player))
		check("and it's on file", filed() == before + 1)
		Police.endSwarm()
		calm()

		-- walking away at the handover
		contract = startJob(true)
		drive(contract)
		before = filed()
		Jobs.debugOpenHandover(player)
		rep, cash = Rep.get(player, "saltline"), Economy.balance(player, "dirty")
		reply = Jobs.debugHandoverAction(player, "refuse")
		check("they can be left standing there", reply and reply.close and Jobs.debugActive(player) == nil)
		check("the syndicate's grateful", Rep.get(player, "saltline") == rep + CFG.ThanksRep and Economy.balance(player, "dirty") > cash)
		check("and the police have nothing", not Heat.isWanted(player) and filed() == before)

		-- an honest job is still an honest job
		contract = startJob(false)
		drive(contract)
		Jobs.debugOpenHandover(player)
		reply = Jobs.debugHandoverAction(player, "ask")
		check("a real collector knows the word", reply and reply.kind == "word")
		Jobs.debugFail(player)
		task.wait(1)

		calm()
		Evidence.debugClear(player)
		Jobs.debugResetAsks(player)
		Jobs.debugSetDebt(player, "saltline", 0)
		Rep.add(player, "saltline", savedRep - Rep.get(player, "saltline"))
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
