--!strict
-- Surprises on the way (Config.Runs.Surprises): about one road job in five changes after the cargo
-- is loaded, never more than once, never in a player's first few jobs, and never while they're
-- wanted. One of:
--   reroute  the syndicate moves the dropoff, pays extra, and the time to beat allows for it
--   chase    a rival syndicate's car comes for the cargo: lose it, shoot it out or reach the dropoff
--            and the job pays extra; get cornered and the cargo's gone (RetaliationService drives it)
--   offer    a rival's buyer wants the load for more than the job pays. Selling lets down the
--            syndicate it belongs to; saying no, or nothing, costs nothing
-- JobService does what each means for the job; this decides who gets what, and when.
--
-- Remotes: BuyerOffer (server -> client), AnswerOffer (accept) -> (ok, err?)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local BestsService = require(script.Parent.BestsService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RetaliationService = require(script.Parent.RetaliationService)
local VehicleService = require(script.Parent.VehicleService)

local CFG = Config.Runs.Surprises
local PAIR = Config.Partners
local CHECK_SECONDS = 1

export type Kind = "reroute" | "chase" | "offer"
type Plan = { contractId: string, at: number, giveUp: number }
type Offer = { contractId: string, buyerId: string, price: number, place: string, expires: number }

local SurpriseService = {}

local plans: { [Player]: Plan } = {}
local offers: { [Player]: Offer } = {}
local rng = Random.new()
-- the tests switch surprises off while they run
local paused = false

local notice = Remotes.event("Notice")
local buyerOffer = Remotes.event("BuyerOffer")

local function log(player: Player, kind: Kind, outcome: string)
	Analytics.event(player, "Surprise", 1, { kind, outcome })
end

-- A rival of the syndicate `contract` is for that `fits`, if there is one.
local function rivalOf(contract: Types.Contract, fits: (id: string) -> boolean): Syndicates.Syndicate?
	local syndicate = Syndicates.get(contract.syndicateId or "")
	local options = {}
	for _, id in if syndicate then syndicate.rivals else {} do
		if fits(id) then
			table.insert(options, id)
		end
	end
	return if #options > 0 then Syndicates.get(options[rng:NextInteger(1, #options)]) else nil
end

local function lieutenantOf(player: Player): string
	local data = PlayerDataService.get(player)
	return if data then data.lieutenant else ""
end

---------------------------------------------------------------------------------------------------
-- The surprises: each returns whether it happened
---------------------------------------------------------------------------------------------------

local function reroute(player: Player): boolean
	local place = JobService.otherDropoff(player)
	if not place or not JobService.reroute(player, place, CFG.ReroutePay) then
		return false
	end
	log(player, "reroute", "sent")
	return true
end

local function chase(player: Player, contract: Types.Contract): boolean
	-- only from car to car, and not after cargo that a nudge from behind would ruin
	local trait = RunRules.get(contract.trait)
	if not RunRules.isDriven(contract.kind) or not VehicleService.getOccupiedCar(player) or (trait and (trait.Id == "fragile" or RunRules.isOdd(trait.Id))) then
		return false
	end
	local rival = rivalOf(contract, function(id)
		-- (nobody robs their own lieutenant)
		return id ~= lieutenantOf(player)
	end)
	local dropoff = JobService.dropoffAt(player)
	if not rival or not dropoff then
		return false
	end
	-- two can shoot back, so it takes more to stop
	local health = if PAIR.SeatShooting and PartnerService.along(player, true) then PAIR.RivalHealth else nil
	local chaseFrom = os.clock()
	return RetaliationService.chase(player, rival.id, dropoff, health, function(outcome)
		log(player, "chase", outcome)
		-- shaking them off or stopping their car counts toward the fastest escape
		if outcome == "escaped" or outcome == "disabled" then
			BestsService.escaped(player, os.clock() - chaseFrom)
		end
		if player.Parent ~= Players then
			return
		end
		if outcome == "caught" then
			JobService.robbed(player, rival.name)
		elseif outcome == "escaped" or outcome == "disabled" or outcome == "safe" then
			local extra = JobService.addExtra(player, CFG.ChasePay)
			notice:FireClient(player, "rivalLost", `You kept the cargo. {contract.syndicate} adds ${extra} on delivery.`)
			local crew = PartnerService.crewAlong(player)
			for _, mate in crew do
				notice:FireClient(mate, "rivalLost", if #crew > 1 then "Your crew kept the cargo." else "You two kept the cargo.")
			end
		elseif outcome == "police" then
			notice:FireClient(player, "squadLost", `{rival.name} backed off when the police turned up.`)
		end
	end)
end

local function dropOffer(player: Player, outcome: string)
	if offers[player] then
		offers[player] = nil
		log(player, "offer", outcome)
		if player.Parent == Players then
			buyerOffer:FireClient(player, nil)
		end
	end
end

local function offer(player: Player, contract: Types.Contract): boolean
	-- (a syndicate's own lieutenant isn't asked)
	if contract.syndicateId == lieutenantOf(player) then
		return false
	end
	local buyer = rivalOf(contract, function(id)
		return not RetaliationService.blocks(player, id)
	end)
	local place = JobService.otherDropoff(player)
	local price = math.round(JobService.worth(contract) * CFG.OfferPay / 50) * 50
	if not buyer or not place or price <= 0 then
		return false
	end
	offers[player] = { contractId = contract.id, buyerId = buyer.id, price = price, place = place, expires = os.clock() + CFG.OfferSeconds }
	local view: Types.BuyerOffer = {
		buyer = buyer.name,
		color = buyer.color,
		cargo = contract.cargo or "cargo",
		price = price,
		place = place,
		syndicate = contract.syndicate,
		owed = JobService.paidUpfront(player),
		expiresAt = workspace:GetServerTimeNow() + CFG.OfferSeconds,
	}
	buyerOffer:FireClient(player, view)
	return true
end

-- The player's answer to the offer on the table.
function SurpriseService.answer(player: Player, accept: unknown): (boolean, string?)
	local current = offers[player]
	if typeof(accept) ~= "boolean" or not current then
		return false, "They're gone"
	end
	if not accept then
		dropOffer(player, "declined")
		return true, nil
	end
	if HeatService.isWanted(player) then
		return false, "They won't deal with the police on you"
	end
	local contract = JobService.midRun(player)
	if not contract or contract.id ~= current.contractId or os.clock() > current.expires or not JobService.sellTo(player, current.buyerId, current.price, current.place) then
		dropOffer(player, "ignored")
		return false, "Too late for that"
	end
	dropOffer(player, "sold")
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- Who gets one, and when
---------------------------------------------------------------------------------------------------

-- Whether a job just loaded may get a surprise at all (before rolling for it).
local function eligible(player: Player, contract: Types.Contract): boolean
	local data = PlayerDataService.get(player)
	return CFG.Enabled
		and data ~= nil
		and data.contractsDone >= CFG.AfterJobs
		and not contract.starter
		and table.find(CFG.Kinds, JobKinds.of(contract.kind).Id) ~= nil
end

-- How often a job gets one: more with a partner along.
local function chance(player: Player): number
	return if PartnerService.along(player) then PAIR.SurpriseChance else CFG.Chance
end

-- Starts one of the surprises that are switched on, in any order, until one works out. With a
-- partner along, a chase often goes first.
local function surprise(player: Player, contract: Types.Contract): Kind?
	local kinds: { Kind } = {}
	for kind, on in { reroute = CFG.Reroute, chase = CFG.Chase, offer = CFG.Offer } :: { [Kind]: boolean } do
		if on then
			table.insert(kinds, rng:NextInteger(1, #kinds + 1), kind)
		end
	end
	local at = table.find(kinds, "chase")
	if at and PartnerService.along(player) and rng:NextNumber() < PAIR.ChaseShare then
		table.insert(kinds, 1, table.remove(kinds, at) :: Kind)
	end
	for _, kind in kinds do
		local happened = if kind == "reroute" then reroute(player) elseif kind == "chase" then chase(player, contract) else offer(player, contract)
		if happened then
			return kind
		end
	end
	return nil
end

local function onJob(player: Player, status: string, contract: Types.Contract?)
	if status == "pickedUp" and contract then
		plans[player] = nil
		if not paused and eligible(player, contract) and rng:NextNumber() < chance(player) then
			local at = os.clock() + rng:NextNumber(CFG.Delay[1], CFG.Delay[2])
			plans[player] = { contractId = contract.id, at = at, giveUp = at + CFG.GiveUpSeconds }
		end
	elseif status == "delivered" or status == "failed" or status == "busted" or status == "canceled" then
		plans[player] = nil
		dropOffer(player, "ignored")
	end
end

local function check(now: number)
	for player, plan in table.clone(plans) do
		if now < plan.at then
			continue
		end
		local contract, left = JobService.midRun(player)
		if now > plan.giveUp or (contract and (contract.id ~= plan.contractId or left < CFG.MinSecondsLeft)) then
			plans[player] = nil
		elseif contract and not HeatService.isWanted(player) and player:GetAttribute("HuntedBy") == nil and surprise(player, contract) then
			plans[player] = nil
		end
	end
	for player, current in table.clone(offers) do
		if now > current.expires then
			dropOffer(player, "ignored")
		end
	end
end

function SurpriseService.init()
	JobService.onStatus(onJob)
	Remotes.func("AnswerOffer").OnServerInvoke = function(player: Player, accept: unknown)
		return SurpriseService.answer(player, accept)
	end
	PlayerDataService.onLeft(function(player)
		plans[player] = nil
		offers[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			local ok, err = pcall(check, os.clock())
			if not ok then
				warn("[SurpriseService]", err)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsSurprises)
---------------------------------------------------------------------------------------------------

function SurpriseService.debugPause(on: boolean)
	paused = on
	table.clear(plans)
end

-- Starts this surprise on the player's run now, whatever the odds. Returns whether it happened.
function SurpriseService.debugStart(player: Player, kind: Kind): boolean
	local contract = JobService.midRun(player)
	if not contract then
		return false
	end
	return if kind == "reroute" then reroute(player) elseif kind == "chase" then chase(player, contract) else offer(player, contract)
end

function SurpriseService.debugChance(player: Player): number
	return chance(player)
end

function SurpriseService.debugEligible(player: Player, contract: Types.Contract): boolean
	return eligible(player, contract)
end

-- Plans a surprise for the player's run, due now, as if the odds had come up.
function SurpriseService.debugPlan(player: Player)
	local contract = JobService.midRun(player)
	if contract then
		plans[player] = { contractId = contract.id, at = os.clock(), giveUp = os.clock() + CFG.GiveUpSeconds }
	end
end

function SurpriseService.debugPlanned(player: Player): boolean
	return plans[player] ~= nil
end

function SurpriseService.debugCheck()
	check(os.clock())
end

function SurpriseService.debugOffer(player: Player): Offer?
	return offers[player]
end

return SurpriseService
