--!strict
-- Contract board and the pickup -> dropoff job loop.
-- Pickup and dropoff points are any BaseParts tagged with Config.Tags.Pickup / Config.Tags.Dropoff;
-- each part's Name is shown to players, so give them unique, readable names.
--
-- Contracts are sorted into tiers (Config.Jobs.Tiers) by the estimated drive between their pickup
-- and dropoff along the road graph, so the board mixes short runs with long hauls. At the pickup,
-- a contact (Jobs/Handoff) checks the player's code before loading the cargo; at the dropoff a
-- collector (Jobs/Collectors) takes it off their hands.
--
-- Every contract belongs to the syndicate that runs its pickup (Jobs/Syndicates), which scales its
-- payout and cargo risk. The board is shared, but each player only gets to take the jobs their
-- reputation with that syndicate allows (Jobs/Reputation); the rest show as locked.
--
-- Each contract also has payment terms (Jobs/Payments): upfront pay at the pickup, a stated
-- amount on delivery, an undisclosed one, or stolen goods for the fence (Market/Goods). Whether a job is a scam is decided when it's
-- generated and kept server-side (`secrets`), along with its warning signs.
--
-- Evidence (v0.3): a player who goes down with the cargo drops the crate where they fell. It
-- stays there for Config.Evidence.RecoverSeconds and can be picked up again; if it's still
-- there when that runs out, the police have it and the job is lost. Either way the drop is on
-- file until the crate is recovered. Each pickup also notes the run (EvidenceService.noteRun:
-- the same car or places again is a pattern) and marks the car as used, and the contact and the
-- collector may talk to the police later (WitnessService.informant).
--
-- v0.4 job sizes and ranks (Jobs/JobKinds, Config.Jobs.Kinds): every contract is a kind that
-- needs a rank. A Courier's backpack is worn (no car needed), a Runner's crate goes in a car
-- boot, a Hauler's load only fits a van, a Captain's runs between docks by boat and a Kingpin's
-- is flown from the airstrip and dropped by parachute over a drop zone ("DropCargo"). Boat and
-- plane points are pickups and dropoffs with a Kind attribute; their routes have no roads.
-- Every job delivered without a caught skim earns Street Rep (ProgressionService).
--
-- v0.4 M5 (Jobs/Crew): a lieutenant's own syndicate pays them more and never scams them, while
-- other syndicates' work earns less reputation (not on Neutral Ground); Trusted Courier keeps
-- fewer scams; a Fixer can broker a board contract to an NPC crew for a cut ("BrokerContract").
--
-- Cargo rules and bonuses (shared/RunRules, Config.Runs): some cargo comes with a rule (a
-- contract's `trait`) and pays more for it, and every job but the guided first one can earn
-- bonuses for being fast, smooth and unseen. `job.run` follows them from loading the cargo; the
-- player's tracker shows it ("RunUpdated") and the delivery's payout settles it. Deliveries also
-- build the hot streak, and losing the cargo, a caught skim or an arrest ends it (StreakService).
--
-- A few runs change on the way (SurpriseService): reroute moves the dropoff, sellTo turns the job
-- into one for a rival syndicate, addExtra puts something on top of the pay, and robbed loses it.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Types = require(ReplicatedStorage.Shared.Types)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local CargoMoves = require(script.Parent.Parent.Jobs.CargoMoves)
local Collectors = require(script.Parent.Parent.Jobs.Collectors)
local Endings = require(script.Parent.Parent.Jobs.Endings)
local Handoff = require(script.Parent.Parent.Jobs.Handoff)
local Skim = require(script.Parent.Parent.Jobs.Skim)
local Analytics = require(script.Parent.Parent.Analytics)
local HeatService = require(script.Parent.HeatService)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ReputationService = require(script.Parent.ReputationService)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local Reputation = require(script.Parent.Parent.Jobs.Reputation)
local Payments = require(script.Parent.Parent.Jobs.Payments)
local ContactLines = require(script.Parent.Parent.Jobs.ContactLines)
local Stings = require(script.Parent.Parent.Jobs.Stings)
local Goods = require(script.Parent.Parent.Market.Goods)
local GoodsService = require(script.Parent.GoodsService)
local RetaliationService = require(script.Parent.RetaliationService)
local ProgressionService = require(script.Parent.ProgressionService)
local StreakService = require(script.Parent.StreakService)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local Crew = require(script.Parent.Parent.Jobs.Crew)
local Partners = require(script.Parent.Parent.Jobs.Partners)
local Progression = require(script.Parent.Parent.Jobs.Progression)
local VehicleService = require(script.Parent.VehicleService)
local EvidenceService = require(script.Parent.EvidenceService)
local WitnessService = require(script.Parent.WitnessService)

type Contract = Types.Contract
-- what the player never sees: the job's real worth, whether it's a scam and its warning signs
type Secret = {
	base: number,
	scam: boolean,
	tells: { Payments.Tell },
	-- the police wrote this one (Jobs/Stings), and the signs of it it shows
	sting: { Stings.Sign }?,
}
type ActiveJob = {
	contract: Contract,
	secret: Secret,
	hasCargo: boolean,
	-- what the contact paid at the pickup on upfront terms
	paidUpfront: number,
	-- the crate, lying where the player dropped it, until it's picked up or the police take it
	dropped: BasePart?,
	-- v0.4 code words: the contract's word (the phone has it), the impostor waiting at the
	-- dropoff instead of the real collector (their name; nil once turned away, or if there's
	-- none), and who the player is talking to at the handover right now
	passcode: string,
	impostor: string?,
	talkingTo: ("real" | "impostor")?,
	-- v0.4 plane drops: the crate is on its way down
	dropping: boolean?,
	-- how the run is going, once the cargo's loaded (nil: no rules or bonuses on this one), and
	-- when it last took a crash (os.clock())
	run: Types.RunView?,
	lastCrash: number?,
	-- what a surprise on the way adds to the pay (SurpriseService)
	extra: number?,
	-- a police crackdown on the way has been paid for (it's in `extra`)
	crackdown: boolean?,
	-- the dropoff changed on the way (a reroute or a sale): the time doesn't count as a best
	rerouted: boolean?,
	-- when the cargo was loaded (os.clock())
	loadedAt: number?,
	-- the police don't look at the cargo until then (os.clock()): it's just been taken over
	graceUntil: number?,
	-- the player's finishing this for someone who was arrested (handOn): whose job it really is, who
	-- gets paid for it and answers for it. They have until finishBy (server time)
	owner: Player?,
	finishBy: number?,
	-- what a partner has already cost the host's name at the handover (blame)
	blamed: { [string]: boolean }?,
	-- who has the handover panel open
	openFor: { [Player]: boolean }?,
	-- high-risk cargo (Config.Pvp): who's walked off with this job's load, while its runner can still
	-- get it back; and on the robber's job, whose load it was
	stolenBy: Player?,
	stolenFrom: Player?,
}
-- How far along a player's job is, for PartnerService.
export type Progress = { contract: Contract, loadedAt: number?, collector: string?, passcode: string, run: Types.RunView? }
-- Jobs with a friend (PartnerService): why a player can't take a job of their own (nil if they can);
-- leaving someone else's (false: they're on none); what settles a partner's side of a delivery;
-- the run's state, for the partner's tracker; whose job a player can do the talking on (nil: nobody's,
-- and why not, if they'd expect to); and who finishes the job of someone just arrested, if anyone.
type PartnerHooks = {
	refuse: (Player) -> string?,
	cancel: (Player) -> boolean,
	arrive: (Player, Contract) -> ((jobPay: number, clean: boolean) -> number)?,
	run: (Player, Types.RunView?) -> (),
	standIn: (Player) -> (Player?, string?),
	arrested: (Player) -> Player?,
}
-- Player syndicates' loads (OutfitService), which sit on the board among everyone else's jobs: the
-- ones a player could take; taking one (the contract to work and whether it pays short, or why not);
-- and giving it back if they couldn't start after all. Their contract ids start with `prefix`.
type LoadHooks = {
	list: (Player) -> { Contract },
	claim: (Player, string) -> (Contract?, string?, boolean?),
	unclaim: (Player) -> (),
	prefix: string,
}
type Tier = typeof(Config.Jobs.Tiers[1])
-- a pickup/dropoff pairing and its estimated drive
type Route = { pickup: BasePart, dropoff: BasePart, seconds: number }

local JobService = {}

local board: { Contract } = {}
local secrets: { [string]: Secret } = {}
local activeJobs: { [Player]: ActiveJob } = {}
-- the syndicate each player last took a job for (interrogation: who hears if they confess)
local lastSyndicate: { [Player]: string } = {}
local pickups: { BasePart } = {}
local dropoffs: { BasePart } = {}
local routesByTier: { [string]: { Route } } = {}
-- v0.4 boat and plane routes (no roads), by points group ("boat", "plane") and tier
local openRoutes: { [string]: { [string]: { Route } } } = {}
local rng = Random.new()
-- see addCargoCover
local cargoCovers: { (Player) -> boolean } = {}
-- skims whose outcome hasn't landed yet (the collector is still reacting): settled early if the
-- player leaves
local pendingSettles: { [Player]: () -> () } = {}
-- when each player last asked each syndicate's collectors for the word (os.time), most recent last
local asks: { [Player]: { [string]: { number } } } = {}
-- the tests decide whether the next pickup gets an impostor, or switch them off for a while
local impostorOverride: { [Player]: boolean } = {}
local impostorsPaused = false
local runsPaused = false
local stingsPaused = false
local highRiskPaused = false
-- see setRobbing
local mayRob: ((robber: Player, holder: Player) -> (boolean, string?))? = nil
-- see setLoads
local loads: LoadHooks? = nil
local stingHook: ((who: Player, holder: Player, place: BasePart, job: string) -> ())? = nil
-- v0.4 M5 Fixer: the job each player is brokering (finish() pays the cut early, for tests), and
-- when they last brokered one (os.clock())
local brokering: { [Player]: { contract: Contract, finish: () -> () } } = {}
local lastBroker: { [Player]: number } = {}

-- what the pickup contact says when the job's vehicle isn't there (v0.4)
local VEHICLE_REFUSALS: { [string]: string } = {
	Van = "That lot won't fit in a car boot. Come back with a van.",
	Boat = "This goes out by water. Bring a boat round to the dock.",
	Plane = "It flies out tonight. Get a plane on the runway first.",
}

local contractUpdated = Remotes.event("ContractUpdated")
local notice = Remotes.event("Notice")
local collectorDialogue = Remotes.event("CollectorDialogue")
local runUpdated = Remotes.event("RunUpdated")

-- see onStatus
local statusCallbacks: { (Player, string, Contract?, Types.ContractDetails?) -> () } = {}
local partners: PartnerHooks? = nil
-- players being walked through their first job, and the contract waiting for each of them
local guided: { [Player]: boolean } = {}
local starters: { [Player]: Contract } = {}

local function tellStatus(player: Player, status: string, contract: Contract?, details: Types.ContractDetails?)
	for _, callback in statusCallbacks do
		task.spawn(callback, player, status, contract, details)
	end
end

local function notify(player: Player, status: Types.JobStatus, contract: Contract?, details: Types.ContractDetails?)
	tellStatus(player, status, contract, details)
	contractUpdated:FireClient(player, status, contract, details)
end

local function collectTagged(tag: string): { BasePart }
	local parts = {}
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") then
			table.insert(parts, instance)
		end
	end
	return parts
end

local function spawnTestPoints()
	local function make(name: string, tag: string, position: Vector3, color: Color3)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = Vector3.new(8, 1, 8)
		part.Position = position
		part.Color = color
		part.Material = Enum.Material.Neon
		part:SetAttribute("TestPoint", true)
		part.Parent = workspace
		CollectionService:AddTag(part, tag)
	end
	make("Test Pickup", Config.Tags.Pickup, Vector3.new(0, 0.5, 40), Color3.fromRGB(255, 196, 0))
	make("Test Dropoff", Config.Tags.Dropoff, Vector3.new(200, 0.5, 40), Color3.fromRGB(0, 190, 255))
end

-- Estimates every pickup -> dropoff drive and files it under its tier. Pairs that are too close
-- together (Config.Jobs.MinRouteSeconds / MinRouteDistance) aren't offered at all.
local function sortRoutes()
	local hasGraph = RoadGraph.load()
	table.clear(routesByTier)
	table.clear(openRoutes)
	-- boats and planes go straight: pair each group's own points
	for _, pickup in pickups do
		local points = JobKinds.pointsOf(pickup)
		if points == "road" then
			continue
		end
		for _, dropoff in dropoffs do
			local distance = (dropoff.Position - pickup.Position).Magnitude
			if JobKinds.pointsOf(dropoff) ~= points or distance < (Config.Jobs.MinOpenDistance[points] or Config.Jobs.MinRouteDistance) then
				continue
			end
			local seconds = JobKinds.openRouteSeconds(points, distance)
			for _, tier in Config.Jobs.Tiers do
				if seconds <= tier.MaxSeconds then
					openRoutes[points] = openRoutes[points] or {}
					openRoutes[points][tier.Name] = openRoutes[points][tier.Name] or {}
					table.insert(openRoutes[points][tier.Name], { pickup = pickup, dropoff = dropoff, seconds = seconds })
					break
				end
			end
		end
	end
	for _, pickup in pickups do
		if JobKinds.pointsOf(pickup) ~= "road" then
			continue
		end
		for _, dropoff in dropoffs do
			if JobKinds.pointsOf(dropoff) ~= "road" then
				continue
			end
			local seconds = if hasGraph
				then RoadGraph.routeTime(pickup.Position, dropoff.Position, Config.Jobs.RouteSpeeds)
				else (dropoff.Position - pickup.Position).Magnitude / Config.Jobs.RouteSpeeds.street
			local tooClose = seconds < Config.Jobs.MinRouteSeconds
				or (dropoff.Position - pickup.Position).Magnitude < Config.Jobs.MinRouteDistance
			-- (the test points spawned on an empty baseplate are allowed to be close)
			if tooClose and not pickup:GetAttribute("TestPoint") then
				continue
			end
			-- (a premium district's routes are all in its tier, however short)
			local premium = JobKinds.premium(pickup, dropoff)
			for _, tier in Config.Jobs.Tiers do
				if if premium then tier.Name == premium.Tier else seconds <= tier.MaxSeconds then
					routesByTier[tier.Name] = routesByTier[tier.Name] or {}
					table.insert(routesByTier[tier.Name], { pickup = pickup, dropoff = dropoff, seconds = seconds })
					break
				end
			end
		end
	end
end

-- The routes a kind of job can run in a tier.
local function routesFor(kind: JobKinds.Kind, tierName: string): { Route }?
	if not JobKinds.hasTier(kind, tierName) then
		return nil
	end
	local list = if kind.Points == "road" then routesByTier[tierName] else (openRoutes[kind.Points] or {})[tierName]
	return if list and #list > 0 then list else nil
end

-- Which kinds have any routes at all.
local function availableKinds(): { [string]: boolean }
	local available = {}
	for _, kind in Config.Jobs.Kinds do
		for _, tier in Config.Jobs.Tiers do
			if routesFor(kind, tier.Name) then
				available[kind.Id] = true
			end
		end
	end
	return available
end

-- The dropoffs each kind of job was last dealt, newest last, so the board keeps moving round the
-- map instead of sending everyone to the same few places.
local recentDropoffs: { [string]: { string } } = {}

local function remember(kindId: string, dropoff: string)
	local recent = recentDropoffs[kindId] or {}
	recentDropoffs[kindId] = recent
	table.insert(recent, dropoff)
	if #recent > 24 then
		table.remove(recent, 1)
	end
end

-- One of `routes`: a dropoff first, evenly among those dealt longest ago (so one with many
-- pickups in reach doesn't come up more), then any of its routes.
local function pickRoute(kindId: string, routes: { Route }): Route
	local byDropoff: { [string]: { Route } } = {}
	local names: { string } = {}
	for _, route in routes do
		local name = route.dropoff.Name
		if not byDropoff[name] then
			byDropoff[name] = {}
			table.insert(names, name)
		end
		table.insert(byDropoff[name], route)
	end
	local recent = recentDropoffs[kindId] or {}
	-- (the last time it was dealt counts)
	local dealtAt: { [string]: number } = {}
	for i, name in recent do
		dealtAt[name] = i
	end
	table.sort(names, function(a, b)
		local ia, ib = dealtAt[a] or 0, dealtAt[b] or 0
		return if ia ~= ib then ia < ib else a < b
	end)
	-- the ones never dealt are all as good as each other; otherwise the older half
	local fresh = 0
	for _, name in names do
		if not dealtAt[name] then
			fresh += 1
		end
	end
	local name = names[rng:NextInteger(1, if fresh > 0 then fresh else math.ceil(#names / 2))]
	local options = byDropoff[name]
	return options[rng:NextInteger(1, #options)]
end

local function pickTier(kind: JobKinds.Kind): Tier?
	-- a tier this kind is missing from the board goes first, so there's always a short and a
	-- long option; then starter jobs, until there are enough for players with no reputation yet
	local onBoard: { [string]: boolean } = {}
	local starters = 0
	for _, contract in board do
		if contract.tier and JobKinds.of(contract.kind).Id == kind.Id then
			onBoard[contract.tier] = true
		end
		if (contract.minReputation or 0) <= 0 then
			starters += 1
		end
	end
	-- (starter work is the first rank's: newcomers are Couriers)
	local needStarter = kind.Rank == Config.Progression.Ranks[1].Id and starters < Config.Jobs.MinStarterJobs
	local available, total = {}, 0
	for _, tier in Config.Jobs.Tiers do
		if routesFor(kind, tier.Name) then
			if not onBoard[tier.Name] or (needStarter and tier.MinReputation <= 0) then
				return tier
			end
			table.insert(available, tier)
			total += tier.Weight
		end
	end
	local roll = rng:NextNumber() * total
	for _, tier in available do
		roll -= tier.Weight
		if roll <= 0 then
			return tier
		end
	end
	return available[1]
end

-- Deals a new contract (of `forceKind`, a Config.Jobs.Kinds id, if given; tests), or nil if
-- there are no routes for it. `forceTier` picks its tier too.
local function generateContract(forceKind: string?, forceTier: Tier?): Contract?
	local kind
	if forceKind then
		kind = JobKinds.get(forceKind)
	else
		local counts: { [string]: number } = {}
		for _, contract in board do
			local id = JobKinds.of(contract.kind).Id
			counts[id] = (counts[id] or 0) + 1
		end
		kind = JobKinds.pick(counts, availableKinds(), rng:NextNumber())
	end
	if not kind then
		return nil
	end
	local tier = forceTier or pickTier(kind)
	if not tier then
		return nil
	end
	local routes = routesFor(kind, tier.Name) :: { Route }
	local route = pickRoute(kind.Id, routes)
	-- the pickup's owner; points nobody claims go to anyone
	local syndicate = Syndicates.forPickup(route.pickup.Name) or Syndicates.List[rng:NextInteger(1, #Syndicates.List)]
	local premium = JobKinds.premium(route.pickup, route.dropoff)
	local terms = Payments.pickTerms(rng, false)
	local cargo = tier.Cargo[rng:NextInteger(1, #tier.Cargo)]
	-- the cargo's own rule, which pays more
	local trait = RunRules.traitFor(cargo, kind.Id, terms)
	local base = JobKinds.payout(
		kind,
		Payments.round(
			rng:NextInteger(tier.Payout[1], tier.Payout[2])
				* syndicate.generosity
				* (if premium then premium.PayScale else 1)
				* JobKinds.distancePay(route.seconds)
				* (if trait then trait.PayScale else 1)
		),
		tier.Name
	)

	-- now and then the police wrote it: then it's no scam, and it has signs of its own
	local sting = if not stingsPaused and Stings.roll(rng, kind.Id, terms) then Stings.signs(rng) else nil
	local scam = not sting and rng:NextNumber() < Payments.scamChance(syndicate.honesty, 0, terms)
	local tells = if sting then {} else Payments.pickTells(rng, scam)
	-- a "remote" sign moves the dropoff somewhere out of the way, if this syndicate has such a run
	-- in the tier; otherwise it becomes a shady note instead
	local remoteAt = table.find(tells, "remote")
	if remoteAt then
		local remote = {}
		for _, r in routes do
			if r.pickup == route.pickup and table.find(Config.Payments.RemoteDropoffs, r.dropoff.Name) then
				table.insert(remote, r)
			end
		end
		if #remote > 0 then
			route = remote[rng:NextInteger(1, #remote)]
		else
			tells[remoteAt] = if table.find(tells, "note") then "nervous" else "note"
		end
	end
	remember(kind.Id, route.dropoff.Name)
	-- some loads are worth robbing (Config.Pvp.HighRisk): they pay more, and say so
	local RISKY = Config.Pvp.HighRisk
	local highRisk = Config.Pvp.Enabled and not highRiskPaused and not sting and not scam and table.find(RISKY.Kinds, kind.Id) ~= nil and rng:NextNumber() < RISKY.Chance
	if highRisk then
		base = Payments.round(base * RISKY.PayScale)
	end
	local note = if sting and table.find(sting, "note")
		then ContactLines.Notes.sting[rng:NextInteger(1, #ContactLines.Notes.sting)]
		elseif table.find(tells, "note")
		then ContactLines.Notes.shady[rng:NextInteger(1, #ContactLines.Notes.shady)]
		elseif rng:NextNumber() < Config.Payments.HonestNoteChance then ContactLines.Notes.honest[rng:NextInteger(1, #ContactLines.Notes.honest)]
		else nil
	-- upfront jobs never scam, so their promise is never "generous" either
	local promised = if terms == "undisclosed"
		then 0
		elseif sting and table.find(sting, "pay") then Stings.promise(rng, base)
		else Payments.promised(base, terms, terms ~= "upfront" and table.find(tells, "generous") ~= nil, rng)
	-- goods: the card promises so many units of one kind, at their street value
	local good, goodsCount
	if terms == "items" then
		good, goodsCount = Goods.pickPayment(promised)
		promised = good.value * goodsCount
	end
	local id = HttpService:GenerateGUID(false)
	secrets[id] = { base = base, scam = scam, tells = tells, sting = sting }
	return {
		id = id,
		syndicate = syndicate.name,
		syndicateId = syndicate.id,
		syndicateColor = syndicate.color,
		pickupName = route.pickup.Name,
		dropoffName = route.dropoff.Name,
		payout = promised,
		terms = terms,
		note = note,
		goodsName = good and good.name,
		goodsCount = goodsCount,
		tier = tier.Name,
		cargo = cargo,
		trait = if trait then trait.Id else nil,
		targetSeconds = RunRules.targetSeconds(kind.Id, route.seconds),
		risk = JobKinds.risk(kind, tier.Risk) * syndicate.policePriority * (if trait then trait.RiskScale else 1) * (if highRisk then RISKY.RiskScale else 1),
		highRisk = if highRisk then true else nil,
		routeSeconds = math.floor(route.seconds + 0.5),
		minReputation = tier.MinReputation,
		units = JobKinds.units(kind, rng:NextInteger(tier.Units[1], tier.Units[2])),
		kind = kind.Id,
		rank = kind.Rank,
	}
end

local function refillBoard()
	while #board < Config.Jobs.BoardSize do
		local contract = generateContract()
		if not contract then
			return
		end
		table.insert(board, contract)
	end
end

-- The guided first job (Config.Guide; GuideService), made for this player alone. Nil if the map
-- doesn't have its two points.
local function starterFor(player: Player): Contract?
	if starters[player] then
		return starters[player]
	end
	local G = Config.Guide
	local pickup, dropoff
	for _, part in pickups do
		pickup = if part.Name == G.Pickup then part else pickup
	end
	for _, part in dropoffs do
		dropoff = if part.Name == G.Dropoff then part else dropoff
	end
	if not pickup or not dropoff then
		return nil
	end
	local syndicate = Syndicates.forPickup(G.Pickup) or Syndicates.List[1]
	local kind = JobKinds.get("backpack") :: JobKinds.Kind
	local contract: Contract = {
		id = HttpService:GenerateGUID(false),
		syndicate = syndicate.name,
		syndicateId = syndicate.id,
		syndicateColor = syndicate.color,
		pickupName = G.Pickup,
		dropoffName = G.Dropoff,
		payout = G.Payout,
		terms = "disclosed",
		note = G.Note,
		tier = "Routine",
		cargo = G.Cargo,
		risk = 0,
		minReputation = 0,
		-- (one unit: nothing to keep back, so nothing to explain about skimming yet)
		units = 1,
		kind = kind.Id,
		rank = kind.Rank,
		starter = true,
	}
	starters[player] = contract
	return contract
end

local function isWithinReach(player: Player, part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil
		and root:IsA("BasePart")
		and (root.Position - part.Position).Magnitude <= Config.Jobs.InteractDistance
end

-- v0.4 Courier jobs: the cargo rides in a backpack on the player's back (CargoOnBack).
local function wearBackpack(player: Player, worn: boolean)
	local character = player.Character
	local old = character and character:FindFirstChild("CargoBackpack")
	if old then
		old:Destroy()
	end
	player:SetAttribute("CargoOnBack", worn)
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not worn or not character or not torso then
		return
	end
	local pack = Instance.new("Part")
	pack.Name = "CargoBackpack"
	pack.Size = Vector3.new(1.8, 2, 0.9)
	pack.Color = Color3.fromRGB(122, 88, 56)
	pack.Material = Enum.Material.Fabric
	pack.CanCollide = false
	pack.CanQuery = false
	pack.CanTouch = false
	pack.Massless = true
	pack.CFrame = torso.CFrame * CFrame.new(0, 0, torso.Size.Z / 2 + 0.45)
	local flap = Instance.new("Part")
	flap.Name = "Flap"
	flap.Size = Vector3.new(1.85, 0.7, 0.95)
	flap.Color = Color3.fromRGB(92, 64, 40)
	flap.Material = Enum.Material.Fabric
	flap.CanCollide = false
	flap.CanQuery = false
	flap.CanTouch = false
	flap.Massless = true
	flap.CFrame = pack.CFrame * CFrame.new(0, 0.7, 0)
	for _, p in { pack, flap } do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = p
		weld.Parent = p
	end
	flap.Parent = pack
	pack.Parent = character
end

local function setCargo(player: Player, value: boolean)
	player:SetAttribute("HasCargo", value)
	if not value then
		player:SetAttribute("CargoInBoot", false)
		if player:GetAttribute("CargoOnBack") then
			wearBackpack(player, false)
		end
	end
end

local function pointNamed(points: { BasePart }, name: string): Vector3?
	for _, part in points do
		if part.Name == name then
			return part.Position
		end
	end
	return nil
end

-- Plays a cargo sound where the crate goes: the player's car boot when it's parked close by,
-- otherwise the player themselves. Everyone nearby hears it.
local function cargoSound(player: Player, name: string)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local source: BasePart = root
	for _, car in CollectionService:GetTagged("Vehicle") do
		local crate = car:FindFirstChild("CargoCrate")
		if car:GetAttribute("OwnerUserId") == player.UserId and crate and crate:IsA("BasePart") then
			if (crate.Position - root.Position).Magnitude < 40 then
				source = crate
			end
			break
		end
	end
	Sounds.play(name, source)
end

local function debtTo(player: Player, syndicateId: string?): number
	local data = PlayerDataService.get(player)
	return if data then data.debts[syndicateId or ""] or 0 else 0
end

local function setDebt(player: Player, syndicateId: string, amount: number)
	local data = PlayerDataService.get(player)
	if data then
		data.debts[syndicateId] = if amount > 0 then amount else nil
	end
end

local function canTake(player: Player, contract: Contract): boolean
	-- banned for good, or a bounty on the player's head: no work from them (v0.4)
	if RetaliationService.blocks(player, contract.syndicateId or "") then
		return false
	end
	-- the job's size needs a rank (v0.4)
	if not JobKinds.allows(ProgressionService.rank(player).Id, contract.kind) then
		return false
	end
	return Reputation.canTake(ReputationService.get(player, contract.syndicateId or ""), contract.tier)
end

-- Whether the job's cargo has been loaded and not delivered yet (in the car, or dropped).
local function holdsCargo(job: ActiveJob): boolean
	return job.hasCargo or job.dropped ~= nil or job.stolenBy ~= nil
end

-- Reputation lost when a job goes wrong after the cargo was loaded (the syndicate's goods are
-- gone); a job dropped before the pickup costs nothing.
local function repLoss(player: Player, job: ActiveJob, reason: Reputation.Loss): number
	local syndicate = Syndicates.get(job.contract.syndicateId or "")
	if not syndicate or not holdsCargo(job) or job.contract.starter or job.contract.stolen then
		return 0
	end
	return ReputationService.add(player, syndicate.id, Endings.loss(player, syndicate.id, Reputation.lossFor(syndicate.vengefulness, reason)))
end

-- Paid upfront and lost the cargo: the player now owes the syndicate that money. Returns the
-- player's total debt to it.
local function owe(player: Player, job: ActiveJob): number
	local id = job.contract.syndicateId
	if not id or not holdsCargo(job) or job.paidUpfront <= 0 then
		return 0
	end
	local total = debtTo(player, id) + job.paidUpfront
	setDebt(player, id, total)
	return total
end

-- Shows the player's tracker how their run is going (or takes it away).
local function showRun(player: Player, run: Types.RunView?)
	if player.Parent == Players then
		runUpdated:FireClient(player, run)
	end
	if partners then
		partners.run(player, run)
	end
end

-- The cargo's loaded: from here on the clock runs, crashes count and being seen does too.
local function startRun(player: Player, job: ActiveJob)
	local contract = job.contract
	local target = contract.targetSeconds
	if contract.starter or runsPaused or not target then
		player:SetAttribute("HeavyCargo", nil)
		return
	end
	player:SetAttribute("HeavyCargo", if contract.trait == "heavy" then true else nil)
	local run: Types.RunView = {
		kind = contract.kind,
		trait = contract.trait,
		startedAt = workspace:GetServerTimeNow(),
		target = target,
		crashes = 0,
		spotted = HeatService.isWanted(player) or player:GetAttribute("PoliceAttention") == "tailed",
	}
	job.run = run
	showRun(player, run)
end

-- The player has reached the dropoff (or let the crate go over it): the clock stops.
local function stopClock(player: Player, job: ActiveJob)
	local run = job.run
	if run and not run.arrivedAt then
		run.arrivedAt = workspace:GetServerTimeNow()
		showRun(player, run)
	end
end

local function crashed(player: Player, job: ActiveJob)
	local run = job.run
	if not run or not RunRules.isDriven(run.kind) or run.arrivedAt then
		return
	end
	-- one crash knocks the car about more than once
	local now = os.clock()
	if job.lastCrash and now - job.lastCrash < Config.Runs.CrashGapSeconds then
		return
	end
	job.lastCrash = now
	run.crashes += 1
	showRun(player, run)
end

-- A patrol is tailing the player, or they're wanted: no longer unseen.
local function spotted(player: Player)
	local job = activeJobs[player]
	local run = job and job.run
	if run and not run.spotted and not run.arrivedAt then
		run.spotted = true
		showRun(player, run)
	end
end

-- Whose job `who` can act on at the pickup and the dropoff: their own, or the host's they're
-- riding with. Nil if nobody's, with why not if they'd expect to.
local function holderOf(who: Player): (Player?, string?)
	if activeJobs[who] then
		return who, nil
	elseif partners then
		return partners.standIn(who)
	end
	return nil, nil
end

-- Takes a crate back off the road, gives up a lent car: what's left of finishing someone's job.
local function endFinish(player: Player, job: ActiveJob, delaySeconds: number?)
	if job.owner then
		player:SetAttribute("FinishBy", nil)
		job.owner:SetAttribute("FinishBy", nil)
		VehicleService.endLoan(player, delaySeconds)
	end
end

local function failJob(player: Player, status: Types.JobStatus, impostor: boolean?, missed: boolean?, robbedBy: string?, sting: ("sprung" | "walked" | "dodged")?)
	local job = activeJobs[player]
	if not job then
		return
	end
	activeJobs[player] = nil
	player:SetAttribute("TakeBackBy", nil)
	showRun(player, nil)
	Handoff.release(player)
	Collectors.release(player)
	-- finishing it for someone who was arrested, it ends as their arrest would have: it's their name
	-- and their debt, and costs whoever tried nothing
	local owner = job.owner or player
	if job.owner and sting ~= "walked" then
		status = "failed"
	end
	-- a police sting was never the syndicate's cargo: nothing's owed for it, and they're grateful to
	-- whoever walked away from it
	local change, debt, thanks = 0, 0, 0
	if sting == "walked" then
		thanks = Stings.thanks(job.secret.base)
		change = ReputationService.add(owner, job.contract.syndicateId or "", Config.Stings.ThanksRep)
		EconomyService.grant(owner, "dirty", thanks, "payout")
	elseif not sting then
		change = repLoss(owner, job, if job.owner or status == "busted" or robbedBy then "busted" elseif status == "canceled" then "abandoned" else "failed")
		debt = owe(owner, job)
	end
	if sting then
		Analytics.event(owner, "Sting", thanks, { sting, table.concat(job.secret.sting or {}, "+") })
	end
	if sting ~= "walked" and holdsCargo(job) and not job.contract.starter and not job.contract.stolen and not job.owner then
		StreakService.lose(player, if status == "busted" then "busted" else "cargo")
	end
	if job.dropped then
		job.dropped:Destroy()
		job.dropped = nil
	end
	setCargo(player, false)
	endFinish(player, job, 5)
	notify(owner, status, job.contract, {
		reputation = change,
		debt = if debt > 0 then debt else nil,
		impostor = impostor,
		missed = missed,
		robbedBy = robbedBy,
		sting = sting,
		paid = if thanks > 0 then thanks else nil,
		finishedBy = if job.owner then player.DisplayName else nil,
	})
end

-- The player drops the job they're on (the phone's Cancel). Before the pickup it costs nothing;
-- with the cargo loaded the syndicate counts it as walking off with their goods (reputation, and
-- any upfront pay becomes a debt), like leaving the game mid-run.
local function onCancel(player: Player): (boolean, string?)
	local job = activeJobs[player]
	if not job and partners and partners.cancel(player) then
		-- (riding along on someone else's: they carry on without them)
		return true, nil
	elseif not job then
		return false, "You're not on a job"
	end
	if job.dropping then
		return false, "The crate's already on its way down"
	end
	if job.stolenBy then
		failJob(player, "failed", nil, nil, job.stolenBy.DisplayName)
		return true, nil
	end
	local sting: ("walked" | "dodged")? = if not job.secret.sting then nil elseif holdsCargo(job) then "walked" else "dodged"
	failJob(player, "canceled", nil, nil, nil, sting)
	return true, nil
end

-- Roughly how long there is to finish the job in `player`'s hands for someone arrested: the drive
-- that's left and some.
function JobService.finishSeconds(player: Player): number
	local job = activeJobs[player]
	local at = job and pointNamed(dropoffs, job.contract.dropoffName)
	local character = player.Character
	local drive = if at and character then RoadGraph.routeTime(character:GetPivot().Position, at, Config.Jobs.RouteSpeeds) else 0
	-- (no road there: as the crow flies, for a boat or a plane)
	if at and character and (drive ~= drive or drive >= 1e5) then
		drive = (character:GetPivot().Position - at).Magnitude / 60
	end
	return Partners.finishSeconds(drive)
end

-- `host` has been arrested with the cargo loaded, and `to` was there: they have the cargo now, and
-- the car, and a short time to deliver it for both. Returns whether they do.
local function handOn(host: Player, to: Player): boolean
	local job = activeJobs[host]
	if not job or not job.hasCargo or job.dropping or job.contract.starter or job.owner or activeJobs[to] then
		return false
	end
	local contract = job.contract
	local inBoot = host:GetAttribute("CargoInBoot") == true
	local onBack = host:GetAttribute("CargoOnBack") == true
	local heavy = host:GetAttribute("HeavyCargo")
	activeJobs[host], activeJobs[to] = nil, job
	job.owner, job.talkingTo = host, nil
	job.openFor = nil
	setCargo(host, false)
	showRun(host, nil)
	Collectors.release(host)
	local car = VehicleService.lend(host, to, 120)
	to:SetAttribute("HeavyCargo", heavy)
	setCargo(to, true)
	if onBack then
		wearBackpack(to, true)
	elseif inBoot and car then
		to:SetAttribute("CargoInBoot", true)
	end
	Collectors.expect(to, contract.dropoffName, job.impostor)
	showRun(to, job.run)
	-- the police got who they came for: whoever's left has a moment before they look twice
	HeatService.clear(to)
	local seconds = JobService.finishSeconds(to)
	job.finishBy = workspace:GetServerTimeNow() + seconds
	job.graceUntil = os.clock() + Config.Partners.Finish.Grace
	to:SetAttribute("FinishBy", job.finishBy)
	host:SetAttribute("FinishBy", job.finishBy)
	contractUpdated:FireClient(host, "busted", contract, { finishedBy = to.DisplayName })
	contractUpdated:FireClient(to, "pickedUp", contract, {
		collector = Collectors.nameFor(contract.dropoffName),
		passcode = job.passcode,
		finishing = host.DisplayName,
	})
	Analytics.event(to, "FinishStarted", seconds, { JobKinds.of(contract.kind).Id, contract.tier or "" })
	task.delay(seconds, function()
		if activeJobs[to] == job then
			notice:FireClient(to, "info", `Too late: {contract.syndicate} gave up on the cargo.`)
			failJob(to, "failed")
		end
	end)
	return true
end

-- Whose job the player is finishing for them, if they're doing that.
function JobService.finishingFor(player: Player): Player?
	local job = activeJobs[player]
	return if job then job.owner else nil
end

-- Gives up on finishing someone's job (the pair has split up).
function JobService.stopFinishing(player: Player)
	if JobService.finishingFor(player) then
		failJob(player, "failed")
	end
end

-- Arrest: the police confiscate the cargo and the contract is over, unless a partner who was there
-- can finish it.
function JobService.bust(player: Player)
	local heir = partners and partners.arrested(player)
	if not (heir and handOn(player, heir)) then
		failJob(player, "busted")
	end
	-- (with or without cargo)
	StreakService.lose(player, "busted")
end

---------------------------------------------------------------------------------------------------
-- Surprises on the way (SurpriseService decides when)
---------------------------------------------------------------------------------------------------

local function partNamed(points: { BasePart }, name: string): BasePart?
	for _, part in points do
		if part.Name == name then
			return part
		end
	end
	return nil
end

-- Estimated seconds by road from the player to `position`.
local function secondsTo(player: Player, position: Vector3): number
	local character = player.Character
	return if character then RoadGraph.routeTime(character:GetPivot().Position, position, Config.Jobs.RouteSpeeds) else math.huge
end

-- The player's job and how many seconds from the dropoff they are, if they're on the road with the
-- cargo aboard (not dropped, not at the dropoff yet). Nil otherwise.
local function onTheRoad(player: Player): (ActiveJob?, number)
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.dropping or job.contract.starter or job.secret.sting or (job.run and job.run.arrivedAt) then
		return nil, 0
	end
	local dropoff = partNamed(dropoffs, job.contract.dropoffName)
	if not dropoff or JobKinds.pointsOf(dropoff) ~= "road" or not RoadGraph.nodes or next(RoadGraph.nodes) == nil then
		return nil, 0
	end
	return job, secondsTo(player, dropoff.Position)
end

-- The contract the player is out delivering by road, and how many seconds they have left to go.
function JobService.midRun(player: Player): (Contract?, number)
	local job, left = onTheRoad(player)
	return if job then job.contract else nil, left
end

-- What the player's carrying now, and how it's going (OddCargoService).
function JobService.loadOf(player: Player): (Contract?, Types.RunView?)
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.dropping then
		return nil, nil
	end
	return job.contract, job.run
end

-- Something's happened to an odd load: it's worth less.
function JobService.harm(player: Player, times: number)
	local job = activeJobs[player]
	local run = job and job.run
	if run and not run.arrivedAt then
		run.harm = (run.harm or 0) + times
		showRun(player, run)
	end
end

-- The load's got away (`it`, out in the world): the job waits until it's caught.
function JobService.letGo(player: Player, it: BasePart): boolean
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.dropped then
		return false
	end
	job.hasCargo = false
	job.dropped = it
	setCargo(player, false)
	return true
end

-- Where the player's cargo is headed, if anywhere.
function JobService.dropoffAt(player: Player): Vector3?
	local job = activeJobs[player]
	return if job then pointNamed(dropoffs, job.contract.dropoffName) else nil
end

-- What a contract pays as far as the player can tell: an undisclosed one counts as an average job
-- of its kind, so nothing worked out from this gives it away.
function JobService.worth(contract: Contract): number
	if contract.payout > 0 then
		return contract.payout
	end
	for _, tier in Config.Jobs.Tiers do
		if tier.Name == contract.tier then
			return JobKinds.payout(JobKinds.of(contract.kind), (tier.Payout[1] + tier.Payout[2]) / 2, tier.Name)
		end
	end
	return 0
end

-- What the syndicate has already paid the player for the job they're on.
function JobService.paidUpfront(player: Player): number
	local job = activeJobs[player]
	return if job then job.paidUpfront else 0
end

-- Another dropoff for the player's cargo, not much further than the one they're headed for. Nil if
-- there's none (or they're not on the road).
function JobService.otherDropoff(player: Player): string?
	local job, left = onTheRoad(player)
	local pickup = job and partNamed(pickups, job.contract.pickupName)
	local current = job and partNamed(dropoffs, job.contract.dropoffName)
	if not job or not pickup or not current then
		return nil
	end
	local CFG = Config.Runs.Surprises
	local premium = JobKinds.premium(pickup, current)
	local options = {}
	for _, part in dropoffs do
		if part ~= current and JobKinds.pointsOf(part) == "road" and JobKinds.premium(pickup, part) == premium then
			local seconds = secondsTo(player, part.Position)
			if seconds >= CFG.MinRouteSeconds and seconds <= left + CFG.MaxExtraSeconds then
				table.insert(options, part.Name)
			end
		end
	end
	return if #options > 0 then options[rng:NextInteger(1, #options)] else nil
end

-- Sends the cargo to `dropoffName` from here: whoever is waiting moves there, and the time to beat
-- allows for the new drive (it never gets shorter).
local function sendTo(player: Player, job: ActiveJob, dropoffName: string)
	local contract = job.contract
	contract.dropoffName = dropoffName
	job.rerouted = true
	if job.impostor then
		job.impostor = Collectors.impostorName(dropoffName)
	end
	job.talkingTo = nil
	Collectors.expect(player, dropoffName, job.impostor)
	local run, position = job.run, pointNamed(dropoffs, dropoffName)
	if run and position then
		local elapsed = workspace:GetServerTimeNow() - run.startedAt
		local target = elapsed + RunRules.targetSeconds(contract.kind, secondsTo(player, position))
		run.target = math.max(run.target, math.ceil(target / 5) * 5)
		showRun(player, run)
	end
end

-- Adds `share` of the job's pay to what it pays on delivery. Returns how much.
function JobService.addExtra(player: Player, share: number): number
	local job = activeJobs[player]
	if not job then
		return 0
	end
	local amount = math.round(JobService.worth(job.contract) * share / 10) * 10
	job.extra = (job.extra or 0) + amount
	return amount
end

-- What a police crackdown on the way adds to a job (Events/Crackdown), as a share of its pay.
local crackdownBonus: ((Player, Vector3, Vector3) -> number)? = nil
function JobService.setCrackdownBonus(bonus: (Player, Vector3, Vector3) -> number)
	crackdownBonus = bonus
end

local function crackdownShare(player: Player, contract: Contract): number
	local pickup, dropoff = partNamed(pickups, contract.pickupName), partNamed(dropoffs, contract.dropoffName)
	if not crackdownBonus or contract.starter or contract.heist or not pickup or not dropoff or JobKinds.pointsOf(pickup) ~= "road" or JobKinds.pointsOf(dropoff) ~= "road" then
		return 0
	end
	return crackdownBonus(player, pickup.Position, dropoff.Position)
end

-- Adds that to the job the player's carrying the cargo of, once. Returns how much.
function JobService.crackdownMidRun(player: Player): number
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.owner or job.crackdown then
		return 0
	end
	local share = crackdownShare(player, job.contract)
	if share <= 0 then
		return 0
	end
	job.crackdown = true
	return JobService.addExtra(player, share)
end

-- The syndicate moves the dropoff to `dropoffName`, and pays `share` of the job's pay for it.
function JobService.reroute(player: Player, dropoffName: string, share: number): boolean
	local job = onTheRoad(player)
	if not job then
		return false
	end
	sendTo(player, job, dropoffName)
	local extra = JobService.addExtra(player, share)
	notify(player, "rerouted", job.contract, {
		collector = Collectors.nameFor(dropoffName),
		passcode = job.passcode,
		extra = extra,
	})
	return true
end

-- The player sells the load to `buyerId` instead, for `price` at `dropoffName`. The syndicate it
-- belonged to takes it as a betrayal (reputation, a grudge, and upfront pay is owed back); from
-- here on it's an ordinary job for the buyer.
function JobService.sellTo(player: Player, buyerId: string, price: number, dropoffName: string): boolean
	local job = onTheRoad(player)
	local buyer = Syndicates.get(buyerId)
	if not job or not buyer then
		return false
	end
	local old = job.contract
	local change = repLoss(player, job, "betrayed")
	local debt = owe(player, job)
	local contract = table.clone(old)
	contract.syndicate, contract.syndicateId, contract.syndicateColor = buyer.name, buyer.id, buyer.color
	contract.terms, contract.payout, contract.note = "disclosed", price, nil
	contract.goodsName, contract.goodsCount = nil, nil
	contract.outfit, contract.rating = nil, nil
	job.contract = contract
	job.secret = { base = price, scam = false, tells = {} }
	job.paidUpfront = 0
	job.impostor = nil
	job.extra = nil
	lastSyndicate[player] = buyer.id
	sendTo(player, job, dropoffName)
	notify(player, "rerouted", contract, {
		collector = Collectors.nameFor(dropoffName),
		passcode = job.passcode,
		buyer = buyer.name,
		betrayed = old.syndicate,
		reputation = change,
		debt = if debt > 0 then debt else nil,
	})
	RetaliationService.betrayed(player, old.syndicateId or "")
	return true
end

-- `byName`, a rival syndicate, took the cargo off the player: the job's lost.
function JobService.robbed(player: Player, byName: string)
	local job = activeJobs[player]
	if job and job.hasCargo then
		failJob(player, "failed", nil, nil, byName)
	end
end

-- The syndicate the player last took a job for, if any.
function JobService.lastSyndicate(player: Player): string?
	return lastSyndicate[player]
end

-- Whether the player has taken a contract and not finished it yet.
function JobService.isOnJob(player: Player): boolean
	return activeJobs[player] ~= nil
end

-- Runs `callback` with every job update sent to a player ("accepted", "pickedUp", "rerouted", "delivered",
-- "failed"...), and with "viewed" when they look at the board.
-- Personal bests (BestsService): told about every delivery, and returns how it measured up.
-- `seconds` is nil when the time doesn't count.
export type BestRun = { kind: string, pickup: string, dropoff: string, seconds: number?, paid: number, streak: number }
local bestsHook: ((Player, BestRun) -> Types.BestView?)? = nil
function JobService.setBestsHook(hook: (Player, BestRun) -> Types.BestView?)
	bestsHook = hook
end

function JobService.setLoads(hooks: LoadHooks)
	loads = hooks
end

-- A run for a player syndicate's load: an ordinary car job, less what can't be saved or belongs to
-- the syndicate that would have offered it, and what it's worth. Nil if there's none to be had.
function JobService.makeLoad(): (Contract?, number)
	local contract = generateContract("car")
	if not contract then
		return nil, 0
	end
	local secret = secrets[contract.id]
	secrets[contract.id] = nil
	contract.syndicate, contract.syndicateId, contract.syndicateColor = "", nil, nil
	contract.terms, contract.note, contract.goodsName, contract.goodsCount = "disclosed", nil, nil, nil
	contract.minReputation = 0
	return contract, if secret then secret.base else contract.payout
end

-- What happens when `who` hands `owner`'s cargo to a police sting at `place` (PoliceService).
function JobService.onSting(hook: (who: Player, owner: Player, place: BasePart, job: string) -> ())
	stingHook = hook
end

function JobService.onStatus(callback: (Player, string, Contract?, Types.ContractDetails?) -> ())
	table.insert(statusCallbacks, callback)
end

-- See PartnerHooks.
function JobService.setPartners(hooks: PartnerHooks)
	partners = hooks
end

-- The player's own job, if they're on one, and how far along it is.
function JobService.progressOf(player: Player): Progress?
	local job = activeJobs[player]
	return if job
		then {
			contract = job.contract,
			loadedAt = job.loadedAt,
			collector = if job.loadedAt then Collectors.nameFor(job.contract.dropoffName) else nil,
			passcode = job.passcode,
			run = job.run,
		}
		else nil
end

function JobService.isGuided(player: Player): boolean
	return guided[player] == true
end

-- Whether the player is being walked through their first job: then the board shows them only
-- that one (GuideService).
function JobService.setGuided(player: Player, on: boolean)
	guided[player] = if on then true else nil
	if not on then
		starters[player] = nil
	end
end

-- How much police attention the player's cargo draws (0 when they aren't carrying any).
function JobService.getCargoRisk(player: Player): number
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.dropping or (job.graceUntil and os.clock() < job.graceUntil) then
		return 0
	end
	for _, cover in cargoCovers do
		if cover(player) then
			return 0
		end
	end
	return Endings.risk(player, job.contract.syndicateId, job.contract.risk or 1)
end

-- Lets another service hide a player's cargo from the police: while `cover(player)` is true,
-- getCargoRisk is 0 (the market's hidden compartment).
function JobService.addCargoCover(cover: (Player) -> boolean)
	table.insert(cargoCovers, cover)
end

-- Puts the player on `contract` (theirs now: the caller has taken it off the board).
local function beginJob(player: Player, contract: Contract)
	local secret = secrets[contract.id] or { base = contract.payout, scam = false, tells = {} }
	secrets[contract.id] = nil
	local syndicate = Syndicates.get(contract.syndicateId or "")
	if secret.scam and syndicate then
		secret.scam = Payments.keepScam(rng, syndicate.honesty, ReputationService.get(player, syndicate.id))
	end
	-- (and how its tale ended, for a job that pays at the end)
	if syndicate and not secret.sting and (contract.terms or "disclosed") == "disclosed" and not contract.starter then
		local odds = Payments.scamChance(syndicate.honesty, ReputationService.get(player, syndicate.id), "disclosed")
		secret.scam = Endings.scam(player, syndicate.id, secret.scam, odds, rng)
	end
	-- v0.4 M5: a syndicate doesn't cheat its own lieutenant, and a Trusted Courier gets
	-- cheated less by everyone
	local data = PlayerDataService.get(player)
	if secret.scam and data and data.lieutenant ~= "" and data.lieutenant == contract.syndicateId then
		secret.scam = false
	end
	if secret.scam and data and data.perks.trusted then
		secret.scam = rng:NextNumber() < (Crew.perk("trusted") :: any).ScamFactor
	end
	if stingsPaused then
		secret.sting = nil
	end
	local signs = secret.sting
	local passcode = Handoff.prepare(player, contract, table.find(secret.tells, "nervous") ~= nil, contract.starter, signs ~= nil and table.find(signs, "contact") ~= nil)
	activeJobs[player] = { contract = contract, secret = secret, hasCargo = false, paidUpfront = 0, passcode = passcode }
	lastSyndicate[player] = contract.syndicateId
	notify(player, "accepted", contract, { passcode = passcode })
	-- a bent cop on the payroll usually hears about a sting
	if signs and data and data.insiderUntil > os.time() and rng:NextNumber() < Config.Stings.InsiderChance then
		local job = activeJobs[player]
		task.delay(rng:NextNumber(Config.Stings.InsiderDelay[1], Config.Stings.InsiderDelay[2]), function()
			if activeJobs[player] == job and player.Parent == Players then
				notice:FireClient(player, "stingTip", `That {contract.syndicate} job is one of ours. Don't hand anything over.`)
			end
		end)
	end
end

-- A heist's getaway (HeistService): the goods are already in `car`, so the job starts loaded, on
-- its way to the buyer at contract.dropoffName. The rest is an ordinary delivery. Returns whether
-- it started.
function JobService.startHeist(player: Player, contract: Contract, car: Model?): boolean
	if activeJobs[player] or not pointNamed(dropoffs, contract.dropoffName) then
		return false
	end
	local passcode = ContactLines.Codes[rng:NextInteger(1, #ContactLines.Codes)]
	local job: ActiveJob = {
		contract = contract,
		secret = { base = contract.payout, scam = false, tells = {} },
		hasCargo = true,
		paidUpfront = 0,
		passcode = passcode,
		loadedAt = os.clock(),
	}
	activeJobs[player] = job
	lastSyndicate[player] = contract.syndicateId
	-- (no impostors: the buyer's expecting them)
	Collectors.expect(player, contract.dropoffName, nil)
	if car then
		VehicleService.markUsed(car, contract.id)
	end
	EvidenceService.noteRun(player, car, contract.pickupName, contract.dropoffName, contract.id)
	notify(player, "accepted", contract, { passcode = passcode })
	setCargo(player, true)
	player:SetAttribute("CargoInBoot", true)
	startRun(player, job)
	notify(player, "pickedUp", contract, { collector = Collectors.nameFor(contract.dropoffName), passcode = passcode })
	return true
end

-- A load taken off somebody nobody plays (RookService), going to one of the syndicates for `pay`: theirs
-- to deliver, and like any stolen load, other players' to take.
function JobService.startStolen(player: Player, pay: number): (boolean, string?)
	local character = player.Character
	if player:GetAttribute("Jailed") or player:GetAttribute("Arena") or player:GetAttribute("OnDuty") or not character then
		return false, "Not right now"
	elseif activeJobs[player] then
		return false, "Finish the job you're on first"
	end
	local riding = if partners then partners.refuse(player) else nil
	if riding then
		return false, riding
	end
	local car = VehicleService.nearestOwnVehicle(player, character:GetPivot().Position, Config.Rooks.Convoy.CarReach)
	if not car then
		return false, "Bring your car over to load it into"
	end
	local contract = JobService.makeLoad()
	if not contract then
		return false, "Nobody's buying right now"
	end
	local buyer = Syndicates.List[rng:NextInteger(1, #Syndicates.List)]
	contract.syndicate, contract.syndicateId, contract.syndicateColor = buyer.name, buyer.id, buyer.color
	contract.payout, contract.trait, contract.targetSeconds = pay, nil, nil
	contract.stolen, contract.highRisk = true, true
	if JobService.startHeist(player, contract, car) then
		return true, nil
	end
	return false, "Not right now"
end

-- A van load worth `scale` times an ordinary one, on its way for a player syndicate (ConvoyService).
-- It's an ordinary high-risk job otherwise. Returns the contract, or nil and why not.
function JobService.startConvoy(player: Player, name: string, color: Color3, scale: number): (Contract?, string?)
	if player:GetAttribute("Jailed") or player:GetAttribute("Arena") then
		return nil, "Not right now"
	elseif activeJobs[player] then
		return nil, "Finish the job you're on first"
	elseif not PlayerDataService.get(player) then
		return nil, "Still loading your save"
	end
	local riding = if partners then partners.refuse(player) else nil
	if riding then
		return nil, riding
	end
	local contract = generateContract("van")
	if not contract then
		return nil, "Nothing to move right now"
	end
	local secret = secrets[contract.id]
	local base = Payments.round((if secret then secret.base else contract.payout) * scale / (if contract.highRisk then Config.Pvp.HighRisk.PayScale else 1))
	secrets[contract.id] = { base = base, scam = false, tells = {} }
	contract.syndicate, contract.syndicateId, contract.syndicateColor = name, nil, color
	contract.terms, contract.payout, contract.note = "disclosed", base, nil
	contract.goodsName, contract.goodsCount, contract.trait = nil, nil, nil
	contract.minReputation = 0
	contract.highRisk, contract.convoy = true, true
	beginJob(player, contract)
	return contract, nil
end

-- The load going at the Drowned Anchor (SlackwaterService): high-risk, for `pay` times an ordinary one's
-- worth. Only an offer, until takeBarJob.
function JobService.makeBarJob(player: Player, pay: number, risk: number): Contract?
	local rank = ProgressionService.rank(player).Id
	local contract = generateContract(if JobKinds.allows(rank, "van") then "van" else "car")
	if not contract then
		return nil
	end
	local secret = secrets[contract.id]
	secrets[contract.id] = nil
	contract.payout = Payments.round((if secret then secret.base else contract.payout) * pay / (if contract.highRisk then Config.Pvp.HighRisk.PayScale else 1))
	contract.risk *= risk / (if contract.highRisk then Config.Pvp.HighRisk.RiskScale else 1)
	contract.syndicate, contract.syndicateId, contract.syndicateColor = "The Drowned Anchor", nil, Color3.fromRGB(110, 204, 178)
	contract.terms, contract.note, contract.goodsName, contract.goodsCount = "disclosed", nil, nil, nil
	contract.minReputation = 0
	contract.highRisk = true
	return contract
end

function JobService.takeBarJob(player: Player, contract: Contract): (boolean, string?)
	if player:GetAttribute("Jailed") or player:GetAttribute("Arena") or player:GetAttribute("OnDuty") or player:GetAttribute("Heist") or player:GetAttribute("Racing") then
		return false, "Not right now"
	elseif activeJobs[player] or player:GetAttribute("Guide") == "active" then
		return false, "Finish the job you're on first"
	elseif not PlayerDataService.get(player) then
		return false, "Still loading your save"
	end
	local riding = if partners then partners.refuse(player) else nil
	if riding then
		return false, riding
	end
	beginJob(player, contract)
	return true, nil
end

-- whether someone's on a shift with the police (PatrolService): no jobs till it's over
local onDuty: (Player) -> boolean = function()
	return false
end
function JobService.setOffDuty(isOn: (Player) -> boolean)
	onDuty = isOn
end

function JobService.hasJob(player: Player): boolean
	return activeJobs[player] ~= nil
end

local function onAccept(player: Player, contractId: unknown, bypassReputation: boolean?): (boolean, string?)
	-- nothing works from a cell (JailService)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	elseif player:GetAttribute("Arena") then
		return false, "Not in the middle of a match"
	elseif onDuty(player) then
		return false, "Not while you're on patrol"
	end
	if typeof(contractId) ~= "string" then
		return false, "Bad request"
	end
	if activeJobs[player] then
		return false, "You already have a job"
	end
	if not PlayerDataService.get(player) then
		return false, "Still loading your save"
	end
	local riding = if partners then partners.refuse(player) else nil
	if riding then
		return false, riding
	end
	local starter = starters[player]
	if starter and starter.id == contractId then
		starters[player] = nil
		beginJob(player, starter)
		return true, nil
	end
	if loads and string.sub(contractId, 1, #loads.prefix) == loads.prefix then
		if not bypassReputation and not JobKinds.allows(ProgressionService.rank(player).Id, "car") then
			return false, "Loads like that are for Runners and up"
		end
		local contract, why, short = loads.claim(player, contractId)
		if not contract then
			return false, why
		end
		-- (taking it took a moment)
		if activeJobs[player] or player:GetAttribute("Jailed") or player.Parent ~= Players then
			loads.unclaim(player)
			return false, "You already have a job"
		end
		secrets[contract.id] = { base = contract.payout, scam = short == true, tells = {} }
		beginJob(player, contract)
		return true, nil
	end
	for index, contract in board do
		if contract.id == contractId then
			if not bypassReputation and not JobKinds.allows(ProgressionService.rank(player).Id, contract.kind) then
				local kind = JobKinds.of(contract.kind)
				local needed = Progression.get(kind.Rank)
				return false, `{kind.Name} jobs are for {if needed then needed.Name else kind.Rank}s. You're a {ProgressionService.rank(player).Name}.`
			end
			if not (bypassReputation or canTake(player, contract)) then
				return false, `{contract.syndicate} doesn't trust you with that yet`
			end
			if contract.terms == "upfront" and debtTo(player, contract.syndicateId) > 0 then
				return false, `{contract.syndicate} won't pay you upfront until you've cleared your debt`
			end
			table.remove(board, index)
			beginJob(player, contract)
			return true, nil
		end
	end
	return false, "That contract is no longer available"
end

-- Handoff callbacks: the contact may hand over cargo only for the player's current contract,
-- once. Both are checked again on every request.
local function canPickUp(player: Player, contractId: string): boolean
	local job = activeJobs[player]
	return job ~= nil and job.contract.id == contractId and not holdsCargo(job)
end

local function routeOf(contract: Contract): string
	return `{contract.pickupName}>{contract.dropoffName}`
end

-- The player's own vehicle (car or craft; of `vehicleType`, if given), if it's close enough to
-- `position` to be the one they're using.
local function carNear(player: Player, position: Vector3, vehicleType: string?): Model?
	return VehicleService.nearestOwnVehicle(player, position, 120, vehicleType)
end

-- The contact or collector who handled the crate may talk to the police later.
local function mayInform(player: Player, job: ActiveJob, place: string, car: Model?)
	if job.contract.starter then
		return
	end
	local syndicate = Syndicates.get(job.contract.syndicateId or "")
	WitnessService.informant(player, if syndicate then syndicate.honesty else 0.5, place, job.contract.id, car)
end

-- Why the contact won't load the cargo now: the job needs a van, boat or plane parked close by
-- and there isn't one (v0.4). Nil when they will.
local function refusal(player: Player, contractId: string): string?
	local job = activeJobs[player]
	if not job or job.contract.id ~= contractId then
		return nil
	end
	local vehicle = JobKinds.vehicle(JobKinds.of(job.contract.kind))
	local pickupAt = pointNamed(pickups, job.contract.pickupName) or (player.Character and player.Character:GetPivot().Position) or Vector3.zero
	if not vehicle then
		-- (a motorcycle only takes a small load)
		local car = carNear(player, pickupAt)
		if car and not VehicleService.fits(car, job.contract.units or 1, job.contract.trait == "heavy" or RunRules.isOdd(job.contract.trait)) then
			return "That won't fit on a motorcycle. Bring a car for this one."
		end
		return nil
	end
	if carNear(player, pickupAt, vehicle) then
		return nil
	end
	local line = VEHICLE_REFUSALS[vehicle] or `Bring a {string.lower(vehicle)}.`
	-- and where to get one (boats and planes from their own offices, not the dealership)
	local lot = VehicleService.nearestPad(vehicle, pickupAt)
	if lot and vehicle ~= "Van" then
		line ..= ` Take one out at {lot}.`
	end
	return line
end

-- `who`: who did the talking, if it wasn't the player (a partner, for them).
local function loadCargo(player: Player, contractId: string, who: Player?): boolean
	if not canPickUp(player, contractId) or refusal(player, contractId) then
		return false
	end
	local job = activeJobs[player] :: ActiveJob
	local kind = JobKinds.of(job.contract.kind)
	job.hasCargo = true
	job.loadedAt = os.clock()
	setCargo(player, true)
	-- the contact hands the crate over, so look them up before they're let go
	local contact = Handoff.contactAt(job.contract.pickupName)
	Handoff.release(player, Config.Jobs.Contact.LingerSeconds)
	-- now and then someone else is waiting at the dropoff (v0.4 code words)
	local override = impostorOverride[player]
	impostorOverride[player] = nil
	-- (nobody can check a code word from the air: plane drops never have one)
	local impostor = if override ~= nil then override else not impostorsPaused and not job.secret.sting and not job.contract.starter and kind.Id ~= "plane" and rng:NextNumber() < Config.CodeWords.ImpostorChance
	job.impostor = if impostor then Collectors.impostorName(job.contract.dropoffName) else nil
	Collectors.expect(player, job.contract.dropoffName, job.impostor)
	-- the car the cargo goes into is now part of the job, and so is this run
	local pickupAt = pointNamed(pickups, job.contract.pickupName) or (player.Character and player.Character:GetPivot().Position) or Vector3.zero
	local car = carNear(player, pickupAt, JobKinds.vehicle(kind)) or carNear(player, pickupAt)
	if car then
		VehicleService.markUsed(car, job.contract.id)
	end
	if not job.contract.starter then
		EvidenceService.noteRun(player, car, job.contract.pickupName, job.contract.dropoffName, job.contract.id)
	end
	mayInform(player, job, job.contract.pickupName, car)
	if job.contract.terms == "upfront" and job.contract.payout > 0 then
		job.paidUpfront = job.contract.payout
		EconomyService.grant(player, "dirty", job.paidUpfront, "upfront")
	end
	startRun(player, job)
	local crackdownPay = JobService.crackdownMidRun(player)
	notify(player, "pickedUp", job.contract, {
		crackdown = if crackdownPay > 0 then crackdownPay else nil,
		paid = if job.paidUpfront > 0 then job.paidUpfront else nil,
		collector = Collectors.nameFor(job.contract.dropoffName),
		passcode = job.passcode,
	})
	if kind.Id == "backpack" then
		-- a Courier's cargo goes straight on their back
		wearBackpack(player, true)
		cargoSound(player, "CargoLoad")
		return true
	end
	local root = player.Character and player.Character:GetPivot().Position or Vector3.zero
	CargoMoves.load(who or player, pointNamed(pickups, job.contract.pickupName) or root, function()
		-- the job may have ended while the crate was on its way
		if activeJobs[player] == job then
			player:SetAttribute("CargoInBoot", true)
			cargoSound(player, "CargoLoad")
		end
	end, contact, player)
	return true
end

-- The kind of goods an "items" contract pays with.
local function goodsFor(contract: Contract): Goods.Good?
	for _, good in Goods.List do
		if good.name == contract.goodsName then
			return good
		end
	end
	return nil
end

type HandoverResult = { kept: number, noticed: boolean, chance: number, beats: { Skim.Beat }, impostor: boolean?, sting: boolean? }

local function pick(lines: { string }): string
	return lines[rng:NextInteger(1, #lines)]
end

local function unitsOf(contract: Contract): number
	return math.max(1, contract.units or 1)
end

-- What the fence gives for one unit kept off this job: a share of what it pays.
local function unitWorth(contract: Contract): number
	return Goods.skimWorth(JobService.worth(contract), unitsOf(contract))
end

-- How many times the player has skimmed from this syndicate lately (caught or not).
local function recentSkims(player: Player, syndicateId: string?): number
	local data = PlayerDataService.get(player)
	local grudge = data and data.grudges[syndicateId or ""]
	return Skim.recent(grudge and grudge.skims, os.time(), Config.Skim.RecentSeconds)
end

-- The collector's prompt: opens the handover, where the player picks how many of the cargo's
-- units to hand over (HandOverCargo answers it). `viaImpostor`: it was the impostor's prompt.
local function onDropoff(who: Player, part: BasePart, viaImpostor: boolean?)
	local holder, problem = holderOf(who)
	if problem and isWithinReach(who, part) then
		Remotes.event("NpcSay"):FireClient(who, Collectors.modelAt(part.Name), problem, Collectors.nameFor(part.Name))
	end
	local job = holder and activeJobs[holder]
	if not holder or not job or not job.hasCargo or job.contract.dropoffName ~= part.Name or not isWithinReach(who, part) then
		return
	end
	-- whose job it is, and whether someone's standing in for them
	local player = job.owner or holder
	local standIn = who ~= player
	stopClock(holder, job)
	job.openFor = job.openFor or {};
	(job.openFor :: any)[who] = true
	local impostor = viaImpostor == true and job.impostor ~= nil
	job.talkingTo = if impostor then "impostor" else "real"
	local contract = job.contract
	local syndicate = Syndicates.get(contract.syndicateId or "")
	local wary = not standIn and not contract.starter and Skim.isWary(if syndicate then syndicate.vengefulness else 0.5, recentSkims(player, contract.syndicateId))
	local good = Goods.forCargo(contract.cargo)
	local hot = Skim.isHot(contract.risk)
	local units = unitsOf(contract)
	local view: Types.HandoverView = {
		color = if syndicate then syndicate.color else nil,
		collector = if impostor then job.impostor :: string else Collectors.nameFor(part.Name),
		syndicate = contract.syndicate,
		cargo = contract.cargo or "Cargo",
		units = units,
		-- (keeping some back is for the one whose job it is)
		minHanded = if standIn then units else math.min(Config.Skim.MinHanded, units),
		owner = if standIn then player.DisplayName else nil,
		unitOffer = if good then unitWorth(contract) else 0,
		hot = hot,
		line = pick(if impostor
			then ContactLines.Collector.impostorOpen
			elseif job.secret.sting
			then ContactLines.Collector.stingOpen
			elseif wary
			then ContactLines.Collector.wary
			elseif ContactLines.Collector.syndicate[contract.syndicateId or ""] and rng:NextNumber() < 0.5
			then ContactLines.Collector.syndicate[contract.syndicateId or ""]
			else ContactLines.Collector.open),
		wary = wary,
		npc = if impostor then (Collectors.impostorOf(holder)) else Collectors.modelAt(part.Name),
	}
	collectorDialogue:FireClient(who, "open", view)
end

-- the mark over the collector's head for each beat of their reaction, and its color
local BEAT_MARKS: { [string]: { mark: string, color: Color3 } } = {
	pause = { mark = "...", color = Color3.fromRGB(235, 235, 235) },
	recount = { mark = "?", color = Color3.fromRGB(255, 214, 92) },
	caught = { mark = "!", color = Color3.fromRGB(255, 92, 92) },
}

-- Plays the collector's reaction for `player` at `dropoffName` (the mark over their head, a look,
-- and each line on the player's handover panel), then calls `done`.
local function playReaction(player: Player, dropoffName: string, beats: { Skim.Beat }, done: () -> ())
	for _, beat in beats do
		local mark = BEAT_MARKS[beat.kind]
		local character = player.Character
		local lookAt = if beat.kind == "caught" and character then character:GetPivot().Position else nil
		Collectors.react(dropoffName, if mark then mark.mark else "", if mark then mark.color else nil, lookAt)
		if player.Parent == Players then
			collectorDialogue:FireClient(player, "beat", { kind = beat.kind, line = pick(ContactLines.Collector[beat.kind]) })
		end
		task.wait(beat.seconds)
	end
	Collectors.react(dropoffName, "")
	done()
	if player.Parent == Players then
		collectorDialogue:FireClient(player, "close")
	end
end

-- Hands `handed` of the cargo's units to the collector at `part` and keeps the rest. Whether the
-- collector notices a skim is rolled here (`forceNoticed` decides it instead, for the tests).
-- A full handover is settled at once; a skim is settled once the collector's reaction has
-- played out (at once if `instant`, or if the player leaves first). Returns what happened, or
-- nil if the handover wasn't valid.
local function deliver(who: Player, part: BasePart, handed: number, forceNoticed: boolean?, instant: boolean?, airDrop: boolean?): HandoverResult?
	-- `who` is doing the handing over. `holder` has the cargo (`who` is their partner, if it isn't
	-- them), and `player` is whose job it is (arrested, if it isn't the holder: handOn)
	local holder = holderOf(who)
	local job = holder and activeJobs[holder]
	if not holder or not job or not job.hasCargo or job.contract.dropoffName ~= part.Name or not (airDrop or isWithinReach(who, part)) then
		return nil
	end
	local player = job.owner or holder
	for other in job.openFor or {} do
		if other ~= who and other.Parent == Players then
			collectorDialogue:FireClient(other, "close")
		end
	end
	local contract, secret = job.contract, job.secret
	local units = unitsOf(contract)
	handed = if who ~= player then units else math.clamp(handed, math.min(Config.Skim.MinHanded, units), units)
	local kept = units - handed
	if job.talkingTo == "impostor" and job.impostor then
		-- handed to an impostor: the cargo's gone, like a failed job (what was kept back is still
		-- the player's)
		local good = Goods.forCargo(contract.cargo)
		if kept > 0 and good then
			GoodsService.add(player, Goods.key(good.id, if Skim.isHot(contract.risk) then "hot" else "clean", unitWorth(contract)), kept)
		end
		holder:SetAttribute("HasCargo", false)
		Analytics.event(who, "ImpostorHandover", handed, { contract.syndicateId or "", contract.tier or "" })
		if who.Parent == Players then
			collectorDialogue:FireClient(who, "beat", { kind = "caught", line = "Pleasure. Bye now." })
			collectorDialogue:FireClient(who, "close")
		end
		failJob(holder, "failed", true)
		return { kept = kept, noticed = false, chance = 0, beats = {}, impostor = true }
	end
	if secret.sting then
		-- handed to a cop: the cargo's gone (all of it: they take what was kept back too), and the
		-- cars are on their way
		holder:SetAttribute("HasCargo", false)
		if who.Parent == Players then
			collectorDialogue:FireClient(who, "beat", { kind = "caught", line = pick(ContactLines.Collector.stingSpring) })
		end
		Collectors.react(part.Name, "!", Color3.fromRGB(92, 150, 255), who.Character and who.Character:GetPivot().Position)
		task.delay(2.5, function()
			Collectors.react(part.Name, "")
			if who.Parent == Players then
				collectorDialogue:FireClient(who, "close")
			end
		end)
		failJob(holder, "failed", nil, nil, nil, "sprung")
		if stingHook then
			stingHook(who, player, part, contract.id)
		end
		return { kept = 0, noticed = false, chance = 0, beats = {}, sting = true }
	end
	stopClock(holder, job)
	-- (a partner has to be here now, not when the money comes)
	local settlePartner = if partners then partners.arrive(player, contract) else nil
	activeJobs[holder] = nil
	showRun(holder, nil)
	-- a robbed load handed in: whoever it was taken from has no way to get it back now
	local robbed = job.stolenFrom and activeJobs[job.stolenFrom]
	if job.stolenFrom and robbed and robbed.stolenBy == holder then
		failJob(job.stolenFrom, "failed", nil, nil, holder.DisplayName)
	end
	local car = carNear(holder, part.Position)
	if car then
		VehicleService.markUsed(car, contract.id)
	end
	if not job.owner then
		mayInform(player, job, part.Name, car)
	end
	-- (once the crate's out of it)
	endFinish(holder, job, 12)

	-- does the collector notice? (how much is missing, how vengeful they are, how often this
	-- player has done it lately, and how much they trust them)
	local syndicate = Syndicates.get(contract.syndicateId or "")
	local vengefulness = if syndicate then syndicate.vengefulness else 0.5
	local recent = recentSkims(player, contract.syndicateId)
	local chance = Skim.noticeChance(kept, units, vengefulness, recent, ReputationService.get(player, contract.syndicateId or ""))
	local noticed = kept > 0 and (if forceNoticed ~= nil then forceNoticed else rng:NextNumber() < chance)
	local beats = Skim.beats(kept, noticed, chance, rng:NextNumber())

	-- the units kept back are the player's now: goods for the fence, hot if this cargo draws
	-- the police; and the syndicate's grudge record remembers the skim either way
	local good = Goods.forCargo(contract.cargo)
	local hot = Skim.isHot(contract.risk)
	local data = PlayerDataService.get(player)
	if kept > 0 then
		if good then
			GoodsService.add(player, Goods.key(good.id, if hot then "hot" else "clean", unitWorth(contract)), kept)
		end
		if data and contract.syndicateId then
			local grudge = data.grudges[contract.syndicateId] or Skim.newGrudge()
			data.grudges[contract.syndicateId] = Skim.record(grudge, {
				at = os.time(),
				units = kept,
				value = (if good then unitWorth(contract) else 0) * kept,
				caught = noticed,
			})
		end
	end

	-- the collector stays to take the crate, react and set it down, then a moment more
	local collector = Collectors.modelAt(part.Name)
	local reacting = if kept > 0 then Skim.duration(beats) else 0
	Collectors.release(holder, Config.Jobs.Contact.LingerSeconds + 8 + reacting)

	local terms = (contract.terms or "disclosed") :: Payments.Terms
	local settled = false
	local function settle()
		if settled then
			return
		end
		settled = true
		pendingSettles[player] = nil
		local full = Payments.onDelivery(secret.base, contract.payout, terms, secret.scam, rng)
		local amount = Skim.payFor(full, handed, units, noticed)
		-- a lieutenant's own syndicate pays them more (v0.4 M5)
		local sworn = if data then data.lieutenant else ""
		amount = Crew.pay(amount, contract.syndicateId or "", sworn)
		-- and so does one whose tale ended that way
		amount = Endings.pay(player, contract.syndicateId, amount)
		-- what the cargo's rule took off, and the bonuses on top: a share of what the job pays,
		-- wherever it's paid. A caught skim gets none, nor does being stiffed (a goods scam does,
		-- or it would give the fakes away)
		local bonuses: { string }, bonusPaid, cargoLost = {}, 0, 0
		local run = job.run
		local pay = if terms == "upfront" then job.paidUpfront elseif terms == "items" then contract.payout else amount
		if run then
			local arrived = run.arrivedAt or run.startedAt
			if terms ~= "upfront" and terms ~= "items" then
				cargoLost = RunRules.lost(amount, RunRules.condition(run.trait, run.crashes, arrived - run.startedAt, run.target, run.harm))
			end
			if not noticed and not (secret.scam and terms ~= "items") then
				bonuses = RunRules.earned(run, arrived)
				bonusPaid = RunRules.bonusesPay(pay, bonuses)
			end
			amount += bonusPaid - cargoLost
			Analytics.event(player, "RunBonuses", #bonuses, {
				if #bonuses > 0 then table.concat(bonuses, "+") else "none",
				run.trait or "plain",
				JobKinds.of(contract.kind).Id,
			})
		end
		-- what their rank adds, on the same terms (Config.Progression.PayBonus)
		local rankPaid = 0
		if not noticed and not contract.heist and not contract.starter and not runsPaused and not (secret.scam and terms ~= "items") then
			rankPaid = math.round(pay * ProgressionService.payBonus(player) / 10) * 10
			amount += rankPaid
		end
		-- what a surprise on the way was worth (on the same terms as the bonuses)
		local surprisePaid = if not noticed and not (secret.scam and terms ~= "items") then job.extra or 0 else 0
		amount += surprisePaid
		-- a heist's Talker did the handover: the buyer pays a little more (HeistService's roles)
		local talkPaid = if contract.heist and not noticed and who:GetAttribute("HeistRole") == "talker"
			then math.round(full * Config.Heist.Roles.TalkerShare / 10) * 10
			else 0
		amount += talkPaid
		-- a partner's cut comes on top, worked out as if nothing was skimmed, and so does a little
		-- extra for bringing them (on the same terms as the bonuses)
		local partnerBonus = 0
		if settlePartner then
			local worth = if terms == "upfront" then job.paidUpfront elseif terms == "items" then contract.payout else full
			if run and terms ~= "upfront" and terms ~= "items" then
				worth -= RunRules.lost(full, RunRules.condition(run.trait, run.crashes, (run.arrivedAt or run.startedAt) - run.startedAt, run.target, run.harm))
			end
			-- (a heist is split evenly, and that goes for the bonuses)
			if contract.heist then
				worth += bonusPaid + surprisePaid + talkPaid
			end
			partnerBonus = settlePartner(worth, not noticed and not (secret.scam and terms ~= "items"))
			amount += partnerBonus
		end
		-- the hot streak: a share of what the job paid goes in the pot, or a caught skim empties it
		local streakAdded = 0
		if noticed then
			StreakService.lose(player, "skim")
		elseif not contract.starter and not contract.stolen and not runsPaused and not job.owner then
			streakAdded = StreakService.delivered(player, pay - cargoLost)
		end
		-- what the player owes this syndicate comes out of its payouts first
		local debt = debtTo(player, contract.syndicateId)
		local paid, repaid = Payments.settle(amount, debt)
		if repaid > 0 then
			setDebt(player, contract.syndicateId or "", debt - repaid)
		end
		-- a caught skim of a paid-upfront job: they want the kept share of that money back
		if noticed and job.paidUpfront > 0 and contract.syndicateId then
			setDebt(player, contract.syndicateId, debtTo(player, contract.syndicateId) + math.floor(job.paidUpfront * kept / units))
		end
		if paid > 0 then
			EconomyService.grant(player, "dirty", paid, "payout")
		end
		-- goods: some may be hot (more often from syndicates the police watch), a scam's are fakes;
		-- a caught skim pays only the share handed over
		local goodsGiven, hotGiven = 0, 0
		if terms == "items" then
			local payment = goodsFor(contract)
			local count = contract.goodsCount or 1
			if noticed then
				count = math.floor(count * handed / units)
			end
			if payment and count > 0 then
				local hotChance = Config.Fence.HotChance * (if syndicate then syndicate.policePriority else 1)
				for _, variant in Goods.variants(rng, count, secret.scam, hotChance) do
					if GoodsService.add(player, Goods.key(payment.id, variant), 1) then
						goodsGiven += 1
						hotGiven += if variant == "hot" then 1 else 0
					end
				end
			end
		end
		local change = if noticed
			then ReputationService.add(player, contract.syndicateId or "", Reputation.lossFor(vengefulness, "skimmed"))
			else ReputationService.add(
				player,
				contract.syndicateId or "",
				Crew.repGain(Reputation.gainFor(contract.tier), contract.syndicateId or "", sworn, data ~= nil and data.perks.neutral == true)
			)
		-- Street Rep for a clean job, by its tier and size (v0.4)
		local streetRep, promoted = 0, nil
		if not noticed then
			streetRep, promoted = ProgressionService.add(player, JobKinds.streetRep(JobKinds.of(contract.kind), contract.tier))
		end
		if promoted and player.Parent == Players then
			local unlocked = {}
			for _, kind in Config.Jobs.Kinds do
				if kind.Rank == promoted.Id then
					table.insert(unlocked, string.lower(kind.Name))
				end
			end
			local what = if #unlocked > 0 then ` {table.concat(unlocked, " and ")} jobs are open to you.` else ""
			notice:FireClient(player, "promoted", `You're a {promoted.Name} now.{what}`)
			Analytics.event(player, "promoted", 1, { promoted.Id })
		end
		-- the syndicate's grudge climbs, and its rivals hear about it (RetaliationService)
		if noticed and contract.syndicateId then
			RetaliationService.caught(player, contract.syndicateId, kept / units, (if good then unitWorth(contract) else 0) * kept)
		end
		if kept > 0 then
			Analytics.event(player, "skim", kept, { contract.syndicateId or "", if noticed then "caught" else "unnoticed", contract.tier or "" })
		end
		ProgressionService.contractDone(player)
		-- every delivery, by size and tier (v0.4 M6: rank pacing and pay in the live game)
		Analytics.event(player, "delivered", paid, {
			JobKinds.of(contract.kind).Id,
			contract.tier or "",
			contract.syndicateId or "",
			if noticed then "caught" elseif kept > 0 then "skimmed" else "clean",
		})
		-- how it measured up: the time counts when the run was measured, the dropoff never moved
		-- and the player finished it themselves
		local best: Types.BestView? = nil
		if bestsHook then
			local run = job.run
			local counts = run ~= nil and run.arrivedAt ~= nil and not job.rerouted and not job.owner and not contract.stolen
			local ok, result = pcall(bestsHook, player, {
				kind = JobKinds.of(contract.kind).Id,
				pickup = contract.pickupName,
				dropoff = contract.dropoffName,
				seconds = if counts and run then (run.arrivedAt :: number) - run.startedAt else nil,
				paid = paid,
				streak = if data then data.streak.count else 0,
			})
			best = if ok then result else nil
		end
		notify(player, "delivered", contract, {
			best = best,
			reputation = change,
			paid = paid,
			repaid = if repaid > 0 then repaid else nil,
			-- a goods scam only shows at the fence
			scammed = (secret.scam and terms ~= "items") or nil,
			goods = if goodsGiven > 0 then goodsGiven else nil,
			hot = if hotGiven > 0 then hotGiven else nil,
			skimmed = if kept > 0 then kept else nil,
			caught = if noticed then true else nil,
			streetRep = if streetRep > 0 then streetRep else nil,
			promoted = if promoted then promoted.Name else nil,
			bonuses = if #bonuses > 0 then bonuses else nil,
			bonusPaid = if bonusPaid > 0 then bonusPaid else nil,
			cargoLost = if cargoLost > 0 then cargoLost else nil,
			streakAdded = if streakAdded > 0 then streakAdded else nil,
			surprisePaid = if surprisePaid > 0 then surprisePaid else nil,
			rankPaid = if rankPaid > 0 then rankPaid else nil,
			talkPaid = if talkPaid > 0 then talkPaid else nil,
			partnerBonus = if partnerBonus > 0 then partnerBonus else nil,
			finishedBy = if job.owner then holder.DisplayName else nil,
		})
	end

	-- once the crate is down, the collector reacts (a full handover is already paid: just a
	-- quick count on the panel)
	local reacted = false
	local function onDown()
		if reacted then
			return
		end
		reacted = true
		task.spawn(playReaction, who, part.Name, beats, settle)
	end

	-- the crate stays in the boot until the player has walked round to take it out (a backpack
	-- comes straight off; a plane's crate has already landed)
	holder:SetAttribute("HasCargo", false)
	if airDrop then
		onDown()
	elseif holder:GetAttribute("CargoOnBack") then
		wearBackpack(holder, false)
		cargoSound(holder, "CargoUnload")
		onDown()
	else
		CargoMoves.unload(who, part.Position, function()
			holder:SetAttribute("CargoInBoot", false)
		end, function()
			cargoSound(holder, "CargoUnload")
			onDown()
		end, collector, holder)
	end

	if kept == 0 or instant then
		settle()
	else
		-- settled when the reaction ends, or straight away if the player leaves before that
		pendingSettles[player] = settle
	end
	-- in case the crate never gets put down (the player drove off with the boot open)
	task.delay(Config.Skim.MaxWaitForCrate, onDown)
	return { kept = kept, noticed = noticed, chance = chance, beats = beats }
end

local function fillWord(line: string, word: string): string
	return (string.gsub(line, "{word}", word))
end

-- At the handover, asking for the word ("ask") or turning the collector away ("refuse").
-- Returns what the collector says (`line`), how it reads (`kind`: "word", "annoyed",
-- "suspicious", "fled", "refused"), and whether the panel closes (`close`); nil if there's no
-- handover going on.
local function onHandoverAction(who: Player, action: unknown): { line: string, kind: string, close: boolean }?
	local holder = holderOf(who)
	local job = holder and activeJobs[holder]
	if not holder or not job or not job.hasCargo or not job.talkingTo or (action ~= "ask" and action ~= "refuse") then
		return nil
	end
	local part
	for _, p in dropoffs do
		if p.Name == job.contract.dropoffName then
			part = p
		end
	end
	if not part or not isWithinReach(who, part) then
		return nil
	end
	local player = job.owner or holder
	-- what rubs the collector the wrong way is on whoever's job it is. Someone standing in for them
	-- can only do each thing to their name once
	local function blame(what: string): boolean
		if who == player then
			return true
		end
		local blamed = job.blamed or {}
		job.blamed = blamed
		local first = not blamed[what]
		blamed[what] = true
		return first
	end
	local CW = Config.CodeWords
	local syndicateId = job.contract.syndicateId or ""
	local L = ContactLines.Collector
	if job.talkingTo == "impostor" and job.impostor then
		if action == "ask" then
			-- an impostor doesn't know it: a wrong word, a dodge, or a stammer
			local roll = rng:NextNumber()
			local line
			if roll < 0.4 then
				local wrong = job.passcode
				while wrong == job.passcode do
					wrong = pick(ContactLines.Codes)
				end
				line = fillWord(pick(L.impostorWrong), wrong)
			elseif roll < 0.7 then
				line = pick(L.impostorDodge)
			else
				line = pick(L.impostorNervous)
			end
			return { line = line, kind = "suspicious", close = false }
		end
		-- turned away: they run, and the real collector turns up shortly
		Collectors.flee(holder)
		job.impostor = nil
		job.talkingTo = nil
		ReputationService.add(player, syndicateId, CW.CaughtImpostorRep)
		Analytics.event(player, "ImpostorSpotted", 1, { syndicateId })
		notice:FireClient(who, "grudge", `Good eye. That wasn't {job.contract.syndicate}'s collector. The real one is on the way.`)
		task.delay(CW.RealArriveSeconds, function()
			if activeJobs[holder] == job then
				Collectors.expect(holder, job.contract.dropoffName)
			end
		end)
		return { line = pick(L.impostorFlees), kind = "fled", close = true }
	end
	if job.secret.sting then
		if action == "ask" then
			return { line = pick(L.stingAsk), kind = "suspicious", close = false }
		end
		failJob(holder, "canceled", nil, nil, nil, "walked")
		return { line = pick(L.stingWalk), kind = "fled", close = true }
	end
	if action == "refuse" then
		job.talkingTo = nil
		if blame("refuse") then
			ReputationService.add(player, syndicateId, CW.RefuseRealRep)
		end
		return { line = pick(L.refusedReal), kind = "refused", close = true }
	end
	-- asking an honest collector: fine now and then, insulting if it's every time
	if not blame("ask") then
		return { line = fillWord(pick(L.askHonest), job.passcode), kind = "word", close = false }
	end
	local now = os.time()
	local mine = asks[player] or {}
	asks[player] = mine
	local list = mine[syndicateId] or {}
	mine[syndicateId] = list
	table.insert(list, now)
	while #list > 0 and now - list[1] > CW.AskWindowSeconds do
		table.remove(list, 1)
	end
	if #list > CW.AskFree then
		ReputationService.add(player, syndicateId, CW.AskAnnoyRep)
		return { line = fillWord(pick(L.askAnnoyed), job.passcode), kind = "annoyed", close = false }
	end
	return { line = fillWord(pick(L.askHonest), job.passcode), kind = "word", close = false }
end

-- The player's answer at the handover: how many units to hand over.
local function onHandOver(player: Player, request: unknown): boolean
	local holder = holderOf(player)
	local job = holder and activeJobs[holder]
	if not job or not job.hasCargo then
		return false
	end
	local handed = Skim.handed(request, unitsOf(job.contract))
	if not handed then
		return false
	end
	for _, part in dropoffs do
		if part.Name == job.contract.dropoffName then
			return deliver(player, part, handed) ~= nil
		end
	end
	return false
end

-- Picks a dropped crate back up: the job carries on, and the drop is off the police file.
local function recoverCargo(player: Player, job: ActiveJob)
	local crate = job.dropped
	if not crate or activeJobs[player] ~= job then
		return
	end
	job.dropped = nil
	local position = crate.Position
	crate:Destroy()
	job.hasCargo = true
	setCargo(player, true)
	if JobKinds.of(job.contract.kind).Id == "backpack" then
		wearBackpack(player, true)
	end
	-- straight into the boot when the car is right there; otherwise it's carried
	if VehicleService.nearestOwnVehicle(player, position, Config.Jobs.CargoMoves.CarReach) then
		player:SetAttribute("CargoInBoot", true)
	end
	local source = `cargo:{job.contract.id}`
	EvidenceService.remove(player, function(piece)
		return piece.source == source
	end)
	cargoSound(player, "CargoLoad")
	notice:FireClient(player, "cargoBack", `Back on track: deliver to {job.contract.dropoffName}.`)
end

function JobService.catch(player: Player): boolean
	local job = activeJobs[player]
	if not job or not job.dropped then
		return false
	end
	recoverCargo(player, job)
	return job.hasCargo
end

-- The crate `holder` dropped is in `robber`'s hands: `job` was the holder's, and may itself have been
-- robbed from someone (`from`), who gets it straight back if that's who took it. Anyone else can
-- deliver it for a share of what it was worth, to somebody who doesn't ask, at the same dropoff:
-- its runner knows where to look, and has a while to get it back.
local function takeCargo(robber: Player, holder: Player, job: ActiveJob)
	local crate = job.dropped
	if not crate or activeJobs[holder] ~= job or not job.contract.highRisk then
		return
	end
	local character = robber.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return
	end
	local from = job.stolenFrom
	local theirs = from and activeJobs[from]
	if from == robber and theirs and theirs.stolenBy == holder then
		-- back where it belongs
		theirs.stolenBy = nil
		theirs.dropped = crate
		job.dropped = nil
		failJob(holder, "failed", nil, nil, robber.DisplayName)
		robber:SetAttribute("TakeBackBy", nil)
		recoverCargo(robber, theirs)
		Analytics.event(robber, "CargoRobbed", 0, { "back", JobKinds.of(theirs.contract.kind).Id })
		return
	end
	local ok, why = false, nil :: string?
	if mayRob then
		ok, why = mayRob(robber, holder)
	end
	if ok and (activeJobs[robber] or (partners and partners.refuse(robber))) then
		ok, why = false, "You've got a job on already"
	end
	if not ok then
		notice:FireClient(robber, "info", why or "Leave it")
		return
	end
	local position = crate.Position
	crate:Destroy()
	job.dropped = nil
	local old = job.contract
	-- whoever buys it: one of the other syndicates
	local buyers = {}
	for _, syndicate in Syndicates.List do
		if syndicate.id ~= old.syndicateId then
			table.insert(buyers, syndicate)
		end
	end
	local buyer = buyers[rng:NextInteger(1, #buyers)]
	-- (a load robbed twice over is still worth what it was to begin with)
	local pay = if old.stolen then old.payout else math.round(job.secret.base * Config.Pvp.StolenShare / 10) * 10
	local contract = table.clone(old)
	contract.id = HttpService:GenerateGUID(false)
	contract.syndicate, contract.syndicateId, contract.syndicateColor = buyer.name, buyer.id, buyer.color
	contract.terms, contract.payout, contract.note = "disclosed", pay, nil
	contract.goodsName, contract.goodsCount = nil, nil
	contract.trait, contract.targetSeconds = nil, nil
	contract.stolen, contract.convoy = true, nil
	local taken: ActiveJob = {
		contract = contract,
		secret = { base = pay, scam = false, tells = {} },
		hasCargo = true,
		paidUpfront = 0,
		passcode = job.passcode,
		loadedAt = os.clock(),
		stolenFrom = from or holder,
	}
	if from then
		-- robbed off a robber: they've lost it, and its runner's still after it
		if theirs and theirs.stolenBy == holder then
			theirs.stolenBy = robber
		end
		failJob(holder, "failed", nil, nil, robber.DisplayName)
	else
		job.stolenBy = robber
		local seconds = Config.Pvp.TakeBackSeconds
		holder:SetAttribute("TakeBackBy", workspace:GetServerTimeNow() + seconds)
		notice:FireClient(holder, "cargoTaken", `{robber.DisplayName} has your load, on the way to {old.dropoffName}. You've got {math.ceil(seconds / 30) / 2} minutes to get it back.`)
		task.delay(seconds, function()
			if activeJobs[holder] == job and job.stolenBy then
				failJob(holder, "failed", nil, nil, job.stolenBy.DisplayName)
			end
		end)
	end
	activeJobs[robber] = taken
	lastSyndicate[robber] = buyer.id
	setCargo(robber, true)
	if VehicleService.nearestOwnVehicle(robber, position, Config.Jobs.CargoMoves.CarReach) then
		robber:SetAttribute("CargoInBoot", true)
	end
	Collectors.expect(robber, contract.dropoffName, nil)
	cargoSound(robber, "CargoLoad")
	notify(robber, "pickedUp", contract, {
		collector = Collectors.nameFor(contract.dropoffName),
		passcode = taken.passcode,
		robbedFrom = holder.DisplayName,
	})
	Analytics.event(robber, "CargoRobbed", pay, { old.tier or "", JobKinds.of(old.kind).Id })
end

-- Whether another player can walk off with a load someone's dropped, and why not (PvpService).
function JobService.setRobbing(check: (robber: Player, holder: Player) -> (boolean, string?))
	mayRob = check
end

-- Whether the player has a high-risk load on them (or in their car).
function JobService.carriesHighRisk(player: Player): boolean
	local job = activeJobs[player]
	return job ~= nil and job.hasCargo and job.contract.highRisk == true
end

-- The player went down with the cargo: the crate falls where they were. They have
-- Config.Evidence.RecoverSeconds to come back for it before the police take it.
local function dropCargo(player: Player, job: ActiveJob, position: Vector3)
	job.hasCargo = false
	setCargo(player, false)
	local size = Config.Jobs.CargoMoves.CrateSize
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance, workspace:FindFirstChild("Vehicles") :: Instance }
	local ground = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
	local y = if ground then ground.Position.Y else position.Y - 2.5
	local crate = Instance.new("Part")
	crate.Name = "DroppedCargo"
	crate.Size = size
	crate.CFrame = CFrame.new(position.X, y + size.Y / 2, position.Z) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
	crate.Color = Color3.fromRGB(150, 108, 64)
	crate.Material = Enum.Material.WoodPlanks
	crate.Anchored = true
	crate:SetAttribute("OwnerUserId", player.UserId)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pick up cargo"
	prompt.ObjectText = job.contract.cargo or "Crate"
	prompt.HoldDuration = 0.8
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = crate
	prompt.Triggered:Connect(function(who)
		if who == player then
			recoverCargo(player, job)
		else
			takeCargo(who, player, job)
		end
	end)
	crate.Parent = workspace
	job.dropped = crate

	if not job.contract.starter and not job.contract.stolen and not job.owner then
		EvidenceService.record(player, "cargo", Config.Evidence.Strength.DroppedCargo, {
			job = job.contract.id,
			route = routeOf(job.contract),
			source = `cargo:{job.contract.id}`,
		})
	end
	local minutes = math.floor(Config.Evidence.RecoverSeconds / 60 + 0.5)
	notice:FireClient(player, "cargoDropped", `You dropped the cargo. Get it back within {minutes} minutes, before the police find it.`)
	task.delay(Config.Evidence.RecoverSeconds, function()
		if activeJobs[player] == job and job.dropped == crate then
			-- the police collected it: the evidence stays, the job is over
			failJob(player, "failed")
		end
	end)
end

-- v0.4 M5 Fixer perk: hands the board contract `contractId` to an NPC crew. The contract leaves
-- the board, and the player's cut of its worth comes in after BrokerSeconds. Returns ok and a
-- line for the phone, or false and why not.
local function broker(player: Player, contractId: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local fixer = Crew.perk("fixer") :: any
	if not data or not data.perks.fixer then
		return false, "Only a Fixer brokers jobs"
	end
	if typeof(contractId) ~= "string" then
		return false, "Bad request"
	end
	if brokering[player] then
		return false, "Your crew's still on the last one"
	end
	local now = os.clock()
	local since = now - (lastBroker[player] or -math.huge)
	if since < fixer.CooldownSeconds then
		return false, `Nobody's free for another {math.ceil(fixer.CooldownSeconds - since)}s`
	end
	for index, contract in board do
		if contract.id == contractId then
			if RetaliationService.blocks(player, contract.syndicateId or "") then
				return false, `{contract.syndicate} won't deal with you`
			end
			-- only work the player's rank could do: a crew won't take a plane job from a Runner
			if not JobKinds.allows(ProgressionService.rank(player).Id, contract.kind) then
				local kind = JobKinds.of(contract.kind)
				local needed = Progression.get(kind.Rank)
				return false, `{kind.Name} jobs are for {if needed then needed.Name else kind.Rank}s`
			end
			table.remove(board, index)
			local secret = secrets[contract.id]
			secrets[contract.id] = nil
			-- (the crew walks into a police sting: they get away, but there's no cut)
			local sting = secret ~= nil and secret.sting ~= nil and not stingsPaused
			local cut = Crew.brokerCut(if secret then secret.base else contract.payout)
			lastBroker[player] = now
			local entry
			local function finish()
				if brokering[player] ~= entry then
					return
				end
				brokering[player] = nil
				if player.Parent ~= Players then
					return
				end
				if sting then
					notice:FireClient(player, "broker", `The {contract.syndicate} job was a police sting. Your crew got away, but there's no cut.`)
					return
				end
				EconomyService.grant(player, "dirty", cut, "broker")
				notice:FireClient(player, "broker", `The {contract.syndicate} job went through. Your cut: ${cut}.`)
				Analytics.event(player, "broker", cut, { contract.syndicateId or "" })
			end
			entry = { contract = contract, finish = finish }
			brokering[player] = entry
			task.delay(fixer.BrokerSeconds, finish)
			refillBoard()
			return true, `Brokered. Your ${cut} cut comes in about {fixer.BrokerSeconds}s.`
		end
	end
	return false, "That contract is no longer available"
end

-- A parachuting crate, falling from `from` to `to` over Config.Jobs.Drop.FallSeconds (only to
-- look at: the job is decided by where it was let go).
local function parachute(from: Vector3, to: Vector3)
	local crate = Instance.new("Part")
	crate.Name = "AirDrop"
	crate.Size = Config.Jobs.CargoMoves.CrateSize
	crate.Color = Color3.fromRGB(150, 108, 64)
	crate.Material = Enum.Material.WoodPlanks
	crate.Anchored = true
	crate.CanCollide = false
	crate.CanQuery = false
	local canopy = Instance.new("Part")
	canopy.Name = "Canopy"
	canopy.Shape = Enum.PartType.Ball
	canopy.Size = Vector3.new(10, 4, 10)
	canopy.Color = Color3.fromRGB(240, 96, 64)
	canopy.Anchored = true
	canopy.CanCollide = false
	canopy.CanQuery = false
	local seconds = Config.Jobs.Drop.FallSeconds
	local started = os.clock()
	crate.CFrame = CFrame.new(from)
	canopy.CFrame = CFrame.new(from + Vector3.new(0, 7, 0))
	crate.Parent = workspace
	canopy.Parent = crate
	task.spawn(function()
		while crate.Parent do
			local t = math.min(1, (os.clock() - started) / seconds)
			local at = from:Lerp(to, t)
			crate.CFrame = CFrame.new(at)
			canopy.CFrame = CFrame.new(at + Vector3.new(0, 7, 0))
			if t >= 1 then
				break
			end
			task.wait()
		end
		canopy:Destroy()
		task.delay(6, function()
			crate:Destroy()
		end)
	end)
end

-- Lets the plane's crate go at `from` (v0.4 plane drops). Over the drop zone it parachutes down
-- to the collector and the job is delivered; anywhere else it's lost. Returns whether it was
-- on target, or nil if there was nothing to drop.
local function dropFrom(player: Player, from: Vector3): boolean?
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.dropping or JobKinds.of(job.contract.kind).Id ~= "plane" then
		return nil
	end
	local zone
	for _, part in dropoffs do
		if part.Name == job.contract.dropoffName then
			zone = part
		end
	end
	if not zone then
		return nil
	end
	job.dropping = true
	stopClock(player, job)
	player:SetAttribute("CargoInBoot", false)
	local hits, off = JobKinds.dropHits(from, zone.Position)
	local landing
	if hits then
		landing = zone.Position + Vector3.new(rng:NextNumber(-6, 6), Config.Jobs.CargoMoves.CrateSize.Y / 2, rng:NextNumber(-6, 6))
	else
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { workspace:FindFirstChild("Vehicles") :: Instance }
		local ground = workspace:Raycast(from, Vector3.new(0, -2000, 0), params)
		landing = if ground then ground.Position + Vector3.new(0, 1, 0) else from - Vector3.new(0, 200, 0)
	end
	parachute(from, landing)
	Analytics.event(player, "airDrop", math.floor(off), { if hits then "hit" else "missed" })
	task.delay(Config.Jobs.Drop.FallSeconds, function()
		if activeJobs[player] ~= job then
			return
		end
		if hits then
			deliver(player, zone, unitsOf(job.contract), false, true, true)
		else
			notice:FireClient(player, "info", `The drop missed {job.contract.dropoffName} by {math.floor(off)}m. The cargo's lost.`)
			failJob(player, "failed", nil, true)
		end
	end)
	return hits
end

-- The pilot's "DropCargo" request: only from the seat of their own plane.
local function onDropCargo(player: Player)
	local plane = VehicleService.getOccupiedCar(player)
	local chassis = plane and plane.PrimaryPart
	if not plane or not chassis or not table.find(VehicleService.getPlayerVehicles(player), plane) or plane:GetAttribute("VehicleType") ~= "Plane" then
		return
	end
	dropFrom(player, chassis.Position - Vector3.new(0, chassis.Size.Y, 0))
end

local function watchCharacter(player: Player)
	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			local job = activeJobs[player]
			-- wanted players who go down are arrested instead; PoliceService handles that
			-- (unless it was another player: then they've been robbed, not arrested)
			if job and job.hasCargo and (humanoid:GetAttribute("KnockedOutBy") or not HeatService.isWanted(player)) then
				dropCargo(player, job, character:GetPivot().Position)
			end
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player:GetAttributeChangedSignal("PoliceAttention"):Connect(function()
		if player:GetAttribute("PoliceAttention") == "tailed" then
			spotted(player)
		end
	end)
end

function JobService.init()
	pickups = collectTagged(Config.Tags.Pickup)
	dropoffs = collectTagged(Config.Tags.Dropoff)
	if (#pickups == 0 or #dropoffs == 0) and Config.Debug.SpawnTestPoints then
		spawnTestPoints()
		pickups = collectTagged(Config.Tags.Pickup)
		dropoffs = collectTagged(Config.Tags.Dropoff)
	end
	if #pickups == 0 or #dropoffs == 0 then
		warn("[JobService] No pickup or dropoff points tagged; the contract board will stay empty")
	end
	sortRoutes()

	local syndicateIds = {}
	for _, syndicate in Syndicates.List do
		table.insert(syndicateIds, syndicate.id)
	end
	Avatars.init(syndicateIds)
	Handoff.init(pickups, { canPickUp = canPickUp, loadCargo = loadCargo, refuse = refusal, holderOf = holderOf })
	Remotes.event("DropCargo").OnServerEvent:Connect(onDropCargo)
	Remotes.func("BrokerContract").OnServerInvoke = broker
	Collectors.init(dropoffs, onDropoff)
	-- cargo in a car that goes in the water is gone
	VehicleService.onCarSank(function(owner)
		local job = activeJobs[owner]
		if job and job.hasCargo then
			failJob(owner, "failed")
		end
	end)
	HeatService.onWantedChanged(function(player, wanted)
		if wanted then
			spotted(player)
		end
	end)
	VehicleService.onKnock(function(owner, car)
		local job = activeJobs[owner]
		if job and job.hasCargo and VehicleService.getOccupiedCar(owner) == car then
			crashed(owner, job)
		end
	end)
	refillBoard()

	-- each player gets their own copy of the board, marked with what they can't take yet
	Remotes.func("GetContracts").OnServerInvoke = function(player: Player)
		tellStatus(player, "viewed")
		-- a new player sees only their first job, until they've taken it
		local first = if guided[player] and not activeJobs[player] then starterFor(player) else nil
		if first then
			return { first }
		end
		-- (player syndicates' loads come first)
		local view = if loads then loads.list(player) else {}
		for _, contract in view do
			contract.needsRank = not JobKinds.allows(ProgressionService.rank(player).Id, contract.kind) or nil
			contract.locked = contract.needsRank == true
		end
		for _, contract in board do
			local copy = table.clone(contract)
			copy.locked = not canTake(player, contract)
			local crackdown = crackdownShare(player, contract)
			copy.crackdown = if crackdown > 0 then crackdown else nil
			copy.needsRank = not JobKinds.allows(ProgressionService.rank(player).Id, contract.kind) or nil
			if copy.locked and RetaliationService.blocks(player, contract.syndicateId or "") then
				copy.blocked = if RetaliationService.bountyOf(player, contract.syndicateId or "") > 0 then "bounty" else "banned"
			end
			table.insert(view, copy)
		end
		return view
	end
	Remotes.func("AcceptContract").OnServerInvoke = function(player: Player, contractId: unknown)
		return onAccept(player, contractId)
	end
	Remotes.func("CancelContract").OnServerInvoke = onCancel
	Remotes.func("HandOverCargo").OnServerInvoke = onHandOver
	Remotes.func("HandoverAction").OnServerInvoke = onHandoverAction

	Players.PlayerAdded:Connect(watchCharacter)
	for _, player in Players:GetPlayers() do
		watchCharacter(player)
	end
	-- leaving with the cargo is walking off with the syndicate's goods (and any upfront pay)
	PlayerDataService.onLeaving(function(player)
		local settle = pendingSettles[player]
		if settle then
			settle()
		end
		-- someone finishing their job for them has nobody to finish it for
		for holder, theirs in table.clone(activeJobs) do
			if theirs.owner == player then
				failJob(holder, "failed")
			end
		end
		local job = activeJobs[player]
		if job and job.owner then
			failJob(player, "failed")
		elseif job then
			repLoss(player, job, "abandoned")
			owe(player, job)
			-- (a crate left lying in the street counts as cargo too)
			if job.dropped then
				StreakService.quit(player)
			end
		end
	end)
	PlayerDataService.onLeft(function(player)
		asks[player] = nil
		guided[player] = nil
		starters[player] = nil
		impostorOverride[player] = nil
		brokering[player] = nil
		lastBroker[player] = nil
		local job = activeJobs[player]
		if job and job.dropped then
			job.dropped:Destroy()
		end
		activeJobs[player] = nil
		lastSyndicate[player] = nil
	end)

	-- rotate one contract off the board every refresh so it doesn't go stale
	task.spawn(function()
		while true do
			task.wait(Config.Jobs.RefreshSeconds)
			if #board > 0 then
				local stale = table.remove(board, 1) :: Contract
				secrets[stale.id] = nil
			end
			refillBoard()
		end
	end)
end

-- The board's car jobs (the pre-v0.4 kind the older tests drive): at least four of them, in
-- every tier.
local function carBoard(): { Contract }
	refillBoard()
	local cars = {}
	local tiers: { [string]: boolean } = {}
	for _, contract in board do
		if JobKinds.of(contract.kind).Id == "car" then
			table.insert(cars, contract)
			tiers[contract.tier or ""] = true
		end
	end
	local function missingTier(): boolean
		for _, tier in Config.Jobs.Tiers do
			if not tiers[tier.Name] then
				return true
			end
		end
		return false
	end
	for _ = 1, 10 do
		if #cars >= 4 and not missingTier() then
			break
		end
		-- (a car job deals a tier the board's car jobs are missing first)
		local fresh = generateContract("car")
		if not fresh then
			break
		end
		table.insert(board, fresh)
		table.insert(cars, fresh)
		tiers[fresh.tier or ""] = true
	end
	return cars
end

-- Studio test hooks (see Tools.ServerTests). debugAccept skips the reputation check unless
-- `respectReputation` is set.
function JobService.debugAccept(player: Player, contractId: string?, respectReputation: boolean?): (boolean, string?)
	return onAccept(player, contractId or (carBoard()[1] and carBoard()[1].id), not respectReputation)
end

-- The guided first job waiting for the player, as their board shows it. Tests only.
function JobService.debugStarter(player: Player): Contract?
	return if guided[player] and not activeJobs[player] then starterFor(player) else nil
end

-- Forces the player's current job to be (or not be) a scam.
function JobService.debugSetScam(player: Player, scam: boolean)
	local job = activeJobs[player]
	if job then
		job.secret.scam = scam
	end
end

function JobService.debugDebt(player: Player, syndicateId: string): number
	return debtTo(player, syndicateId)
end

function JobService.debugSetDebt(player: Player, syndicateId: string, amount: number)
	setDebt(player, syndicateId, amount)
end

-- A contract on the board with the given terms; if there's none, the last one is switched to
-- them (tests). `syndicateId` narrows it to one syndicate.
function JobService.debugBoardWithTerms(terms: string, syndicateId: string?): Contract?
	local pick
	for _, contract in carBoard() do
		if not syndicateId or contract.syndicateId == syndicateId then
			if contract.terms == terms then
				return contract
			end
			pick = contract
		end
	end
	-- none from that syndicate on the board: deal new ones until one is
	if not pick and syndicateId then
		for _ = 1, 60 do
			local fresh = generateContract("car")
			if fresh and fresh.syndicateId == syndicateId then
				table.insert(board, fresh)
				pick = fresh
				break
			elseif fresh then
				secrets[fresh.id] = nil
			end
		end
	end
	if pick then
		local secret = secrets[pick.id]
		local base = if secret then secret.base else pick.payout
		pick.terms = terms
		pick.payout = if terms == "undisclosed" then 0 else Payments.promised(base, terms :: Payments.Terms, false, rng)
		pick.goodsName, pick.goodsCount = nil, nil
		if terms == "items" then
			local good, count = Goods.pickPayment(pick.payout)
			pick.goodsName, pick.goodsCount, pick.payout = good.name, count, good.value * count
		end
		if secret then
			secret.scam = false
			secret.sting = nil
		end
	end
	return pick
end

-- Makes the player's current job a police sting (or not). Tests only.
function JobService.debugSetSting(player: Player, on: boolean)
	local job = activeJobs[player]
	if job then
		job.secret.sting = if on then { "pay" } else nil
	end
end

-- Stops (or restarts) stings: none come up, and one already on the board is an honest job.
-- No high-risk jobs dealt; the ones on the board become ordinary ones. Tests only.
function JobService.debugPauseHighRisk(paused: boolean)
	highRiskPaused = paused
	if paused then
		for _, contract in board do
			contract.highRisk = nil
		end
	end
end

-- Makes the player's job a high-risk one. Tests only.
function JobService.debugHighRisk(player: Player)
	local job = activeJobs[player]
	if job then
		job.contract.highRisk = true
	end
end

-- As if `robber` had picked up the load `holder` dropped. Tests only.
function JobService.debugRob(robber: Player, holder: Player)
	local job = activeJobs[holder]
	if job then
		takeCargo(robber, holder, job)
	end
end

function JobService.debugPauseStings(paused: boolean)
	stingsPaused = paused
end

function JobService.debugCanTake(player: Player, contract: Contract): boolean
	return canTake(player, contract)
end

function JobService.debugActive(player: Player): (Contract?, boolean)
	local job = activeJobs[player]
	return if job then job.contract else nil, job ~= nil and job.hasCargo
end

-- Every route jobs can be offered on: tier name -> { { pickup, dropoff, seconds } }.
function JobService.debugRoutes(): { [string]: { { pickup: string, dropoff: string, seconds: number, distance: number } } }
	local view = {}
	for tier, routes in routesByTier do
		view[tier] = {}
		for _, route in routes do
			table.insert(view[tier], {
				pickup = route.pickup.Name,
				dropoff = route.dropoff.Name,
				seconds = route.seconds,
				distance = (route.dropoff.Position - route.pickup.Position).Magnitude,
			})
		end
	end
	return view
end

-- A new contract of one kind, as the board would deal it, but not put up. Tests only.
function JobService.debugGenerate(kindId: string): Contract?
	return generateContract(kindId)
end

-- What `count` fresh jobs of each kind are worth in cash, for balancing: kind, then tier or syndicate,
-- how many, and the 5th percentile, average and 95th. (Before terms: upfront, goods and surprises.)
-- The same number of each tier the kind has routes for, whatever's on the board.
function JobService.debugPay(count: number): string
	local lines = {}
	for _, kind in Config.Jobs.Kinds do
		local groups: { [string]: { number } } = {}
		for _, tier in Config.Jobs.Tiers do
			if not routesFor(kind, tier.Name) then
				continue
			end
			for i = 1, count do
				local contract = generateContract(kind.Id, tier) :: Contract
				local base = secrets[contract.id].base
				secrets[contract.id] = nil
				for _, key in { tier.Name, `{tier.Name}, {contract.syndicate}` } do
					groups[key] = groups[key] or {}
					table.insert(groups[key], base)
				end
				if i % 100 == 0 then
					task.wait()
				end
			end
		end
		for key, list in groups do
			table.sort(list)
			local sum = 0
			for _, n in list do
				sum += n
			end
			table.insert(lines, `{kind.Id} | {key} | {#list} | {list[math.ceil(#list * 0.05)]} | {math.round(sum / #list)} | {list[math.ceil(#list * 0.95)]}`)
		end
	end
	return table.concat(lines, "\n")
end

-- The board's car jobs (see carBoard); debugFullBoard has every kind.
function JobService.debugBoard(): { Contract }
	return carBoard()
end

-- (topped up to each kind's MinOnBoard, which the tests' extra car jobs can crowd out)
function JobService.debugFullBoard(): { Contract }
	refillBoard()
	local available = availableKinds()
	for _, kind in Config.Jobs.Kinds do
		local count = 0
		for _, contract in board do
			count += if JobKinds.of(contract.kind).Id == kind.Id then 1 else 0
		end
		for _ = count + 1, if available[kind.Id] then kind.MinOnBoard else 0 do
			local fresh = generateContract(kind.Id)
			if fresh then
				table.insert(board, fresh)
			end
		end
	end
	return board
end

-- A contract of `kindId` on the board (dealt fresh if there's none), optionally from one
-- syndicate. Tests.
function JobService.debugBoardKind(kindId: string, syndicateId: string?): Contract?
	refillBoard()
	for _, contract in board do
		if JobKinds.of(contract.kind).Id == kindId and (not syndicateId or contract.syndicateId == syndicateId) then
			return contract
		end
	end
	for _ = 1, 60 do
		local fresh = generateContract(kindId)
		if not fresh then
			return nil
		end
		if not syndicateId or fresh.syndicateId == syndicateId then
			table.insert(board, fresh)
			return fresh
		end
		secrets[fresh.id] = nil
	end
	return nil
end

-- The boat and plane routes, like debugRoutes.
function JobService.debugOpenRoutes(points: string): { [string]: { { pickup: string, dropoff: string, seconds: number } } }
	local view = {}
	for tier, routes in openRoutes[points] or {} do
		view[tier] = {}
		for _, route in routes do
			table.insert(view[tier], { pickup = route.pickup.Name, dropoff = route.dropoff.Name, seconds = route.seconds })
		end
	end
	return view
end

-- What the pickup contact says if they won't load the player's cargo now (nil: they will).
function JobService.debugRefusal(player: Player): string?
	local job = activeJobs[player]
	return if job then refusal(player, job.contract.id) else nil
end

-- Lets the player's plane crate go at `from` (no plane needed). Returns whether it was on target.
function JobService.debugAirDrop(player: Player, from: Vector3): boolean?
	return dropFrom(player, from)
end

-- The Fixer's BrokerContract request; `now`: pay the cut straight away. Tests only.
function JobService.debugBroker(player: Player, contractId: string, now: boolean?): (boolean, string?)
	local ok, text = broker(player, contractId)
	local entry = brokering[player]
	if ok and now and entry then
		entry.finish()
	end
	return ok, text
end

function JobService.debugBrokerReset(player: Player)
	brokering[player] = nil
	lastBroker[player] = nil
end

-- The pilot's DropCargo request, as the remote sends it.
function JobService.debugDropCargo(player: Player)
	onDropCargo(player)
end

-- Hands the whole cargo over at once (no handover panel), as if the player had kept nothing.
function JobService.debugDropoff(player: Player)
	local job = activeJobs[player]
	if not job then
		return
	end
	for _, part in dropoffs do
		if part.Name == job.contract.dropoffName then
			deliver(player, part, unitsOf(job.contract))
		end
	end
end

-- Hands `handed` units over and keeps the rest; `noticed` decides whether the collector notices
-- (nil: rolled). Settled at once, unless `live` (then after the collector's reaction, as in
-- play). Returns what happened.
function JobService.debugHandOver(player: Player, handed: number, noticed: boolean?, live: boolean?): HandoverResult?
	local holder = holderOf(player)
	local job = holder and activeJobs[holder]
	if not job then
		return nil
	end
	for _, part in dropoffs do
		if part.Name == job.contract.dropoffName then
			return deliver(player, part, handed, noticed, not live)
		end
	end
	return nil
end

-- Opens the handover panel for the player, as the collector's prompt does. Tests only.
function JobService.debugOpenHandover(player: Player)
	local job = activeJobs[player]
	if not job then
		return
	end
	for _, part in dropoffs do
		if part.Name == job.contract.dropoffName then
			onDropoff(player, part)
		end
	end
end

-- As if the player had answered the handover with `request` (validated like the real remote).
function JobService.debugAnswerHandover(player: Player, request: unknown): boolean
	return onHandOver(player, request)
end

-- Whether the player's next pickup gets an impostor at the dropoff (nil: rolled). Tests only.
function JobService.debugForceImpostor(player: Player, impostor: boolean?)
	impostorOverride[player] = impostor
end

-- The impostor waiting for the player's cargo (their name), and the job's code word. Tests only.
function JobService.debugCodeWords(player: Player): (string?, string?)
	local job = activeJobs[player]
	return if job then job.impostor else nil, if job then job.passcode else nil
end

-- Opens the handover with the impostor (`impostor`) or the real collector, as their prompt
-- does. Tests only.
function JobService.debugTalkTo(player: Player, impostor: boolean)
	local holder = holderOf(player)
	local job = holder and activeJobs[holder]
	if not job then
		return
	end
	for _, part in dropoffs do
		if part.Name == job.contract.dropoffName then
			onDropoff(player, part, impostor)
		end
	end
end

-- As if the player had pressed "Ask for the word" or "Not you" at the handover.
function JobService.debugHandoverAction(player: Player, action: unknown): { line: string, kind: string, close: boolean }?
	return onHandoverAction(player, action)
end

-- Stops (or restarts) impostors turning up on their own. Tests only.
function JobService.debugPauseImpostors(paused: boolean)
	impostorsPaused = paused
end

-- No cargo rules, bonuses or streak on jobs loaded while paused, so they pay what they say. Tests only.
function JobService.debugPauseRuns(paused: boolean)
	runsPaused = paused
end

-- How the player's run is going, if they're on one. Tests only.
function JobService.debugRun(player: Player): Types.RunView?
	local job = activeJobs[player]
	return job and job.run
end

-- Gives the player's contract this rule and these terms, before it's loaded. Tests only.
function JobService.debugSetTrait(player: Player, trait: string?, terms: string?)
	local job = activeJobs[player]
	if job then
		job.contract.trait = trait
		job.contract.terms = terms or job.contract.terms
	end
end

-- As if the player's car had just hit something hard. Tests only.
function JobService.debugCrash(player: Player)
	local job = activeJobs[player]
	if job then
		crashed(player, job)
	end
end

-- Forgets when the player last asked collectors for the word. Tests only.
function JobService.debugResetAsks(player: Player)
	asks[player] = nil
end

-- Whether a skim's outcome is still waiting on the collector's reaction. Tests only.
function JobService.debugPendingSkim(player: Player): boolean
	return pendingSettles[player] ~= nil
end

function JobService.debugLoad(player: Player)
	local job = activeJobs[player]
	if job then
		loadCargo(player, job.contract.id)
	end
end

-- As the phone's Cancel does.
function JobService.debugCancel(player: Player): (boolean, string?)
	return onCancel(player)
end

function JobService.debugFail(player: Player)
	failJob(player, "failed")
end

-- As if the player had gone down with the cargo at `position`; returns the crate.
function JobService.debugDrop(player: Player, position: Vector3): BasePart?
	local job = activeJobs[player]
	if job and job.hasCargo then
		dropCargo(player, job, position)
		return job.dropped
	end
	return nil
end

-- Whether the pickup contact would hand the player's current job's cargo over now.
function JobService.debugCanLoad(player: Player): boolean
	local job = activeJobs[player]
	return job ~= nil and canPickUp(player, job.contract.id)
end

function JobService.debugRecover(player: Player)
	local job = activeJobs[player]
	if job then
		recoverCargo(player, job)
	end
end

return JobService
