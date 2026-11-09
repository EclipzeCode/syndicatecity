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

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Types = require(ReplicatedStorage.Shared.Types)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local CargoMoves = require(script.Parent.Parent.Jobs.CargoMoves)
local Collectors = require(script.Parent.Parent.Jobs.Collectors)
local Handoff = require(script.Parent.Parent.Jobs.Handoff)
local HeatService = require(script.Parent.HeatService)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ReputationService = require(script.Parent.ReputationService)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local Reputation = require(script.Parent.Parent.Jobs.Reputation)
local Payments = require(script.Parent.Parent.Jobs.Payments)
local ContactLines = require(script.Parent.Parent.Jobs.ContactLines)
local Goods = require(script.Parent.Parent.Market.Goods)
local GoodsService = require(script.Parent.GoodsService)
local VehicleService = require(script.Parent.VehicleService)
local EvidenceService = require(script.Parent.EvidenceService)
local WitnessService = require(script.Parent.WitnessService)

type Contract = Types.Contract
-- what the player never sees: the job's real worth, whether it's a scam and its warning signs
type Secret = {
	base: number,
	scam: boolean,
	tells: { Payments.Tell },
}
type ActiveJob = {
	contract: Contract,
	secret: Secret,
	hasCargo: boolean,
	-- what the contact paid at the pickup on upfront terms
	paidUpfront: number,
	-- the crate, lying where the player dropped it, until it's picked up or the police take it
	dropped: BasePart?,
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
local rng = Random.new()
-- see addCargoCover
local cargoCovers: { (Player) -> boolean } = {}

local contractUpdated = Remotes.event("ContractUpdated")
local notice = Remotes.event("Notice")

local function notify(player: Player, status: Types.JobStatus, contract: Contract?, details: Types.ContractDetails?)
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
	for _, pickup in pickups do
		for _, dropoff in dropoffs do
			local seconds = if hasGraph
				then RoadGraph.routeTime(pickup.Position, dropoff.Position, Config.Jobs.RouteSpeeds)
				else (dropoff.Position - pickup.Position).Magnitude / Config.Jobs.RouteSpeeds.street
			local tooClose = seconds < Config.Jobs.MinRouteSeconds
				or (dropoff.Position - pickup.Position).Magnitude < Config.Jobs.MinRouteDistance
			-- (the test points spawned on an empty baseplate are allowed to be close)
			if tooClose and not pickup:GetAttribute("TestPoint") then
				continue
			end
			for _, tier in Config.Jobs.Tiers do
				if seconds <= tier.MaxSeconds then
					routesByTier[tier.Name] = routesByTier[tier.Name] or {}
					table.insert(routesByTier[tier.Name], { pickup = pickup, dropoff = dropoff, seconds = seconds })
					break
				end
			end
		end
	end
end

local function pickTier(): Tier?
	-- a tier missing from the board goes first, so there's always a short and a long option;
	-- then starter jobs, until there are enough for players with no reputation yet
	local onBoard: { [string]: boolean } = {}
	local starters = 0
	for _, contract in board do
		if contract.tier then
			onBoard[contract.tier] = true
		end
		if (contract.minReputation or 0) <= 0 then
			starters += 1
		end
	end
	local needStarter = starters < Config.Jobs.MinStarterJobs
	local available, total = {}, 0
	for _, tier in Config.Jobs.Tiers do
		if routesByTier[tier.Name] and #routesByTier[tier.Name] > 0 then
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

local function generateContract(): Contract?
	local tier = pickTier()
	if not tier then
		return nil
	end
	local routes = routesByTier[tier.Name]
	local route = routes[rng:NextInteger(1, #routes)]
	-- the pickup's owner; points nobody claims go to anyone
	local syndicate = Syndicates.forPickup(route.pickup.Name) or Syndicates.List[rng:NextInteger(1, #Syndicates.List)]
	local base = Payments.round(rng:NextInteger(tier.Payout[1], tier.Payout[2]) * syndicate.generosity)

	local terms = Payments.pickTerms(rng, false)
	local scam = rng:NextNumber() < Payments.scamChance(syndicate.honesty, 0, terms)
	local tells = Payments.pickTells(rng, scam)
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
	local note = if table.find(tells, "note")
		then ContactLines.Notes.shady[rng:NextInteger(1, #ContactLines.Notes.shady)]
		elseif rng:NextNumber() < Config.Payments.HonestNoteChance then ContactLines.Notes.honest[rng:NextInteger(1, #ContactLines.Notes.honest)]
		else nil
	-- upfront jobs never scam, so their promise is never "generous" either
	local promised = if terms == "undisclosed"
		then 0
		else Payments.promised(base, terms, terms ~= "upfront" and table.find(tells, "generous") ~= nil, rng)
	-- goods: the card promises so many units of one kind, at their street value
	local good, goodsCount
	if terms == "items" then
		good, goodsCount = Goods.pickPayment(promised)
		promised = good.value * goodsCount
	end
	local id = HttpService:GenerateGUID(false)
	secrets[id] = { base = base, scam = scam, tells = tells }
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
		cargo = tier.Cargo[rng:NextInteger(1, #tier.Cargo)],
		risk = tier.Risk * syndicate.policePriority,
		routeSeconds = math.floor(route.seconds + 0.5),
		minReputation = tier.MinReputation,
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

local function isWithinReach(player: Player, part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil
		and root:IsA("BasePart")
		and (root.Position - part.Position).Magnitude <= Config.Jobs.InteractDistance
end

local function setCargo(player: Player, value: boolean)
	player:SetAttribute("HasCargo", value)
	if not value then
		player:SetAttribute("CargoInBoot", false)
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
	return Reputation.canTake(ReputationService.get(player, contract.syndicateId or ""), contract.tier)
end

-- Whether the job's cargo has been loaded and not delivered yet (in the car, or dropped).
local function holdsCargo(job: ActiveJob): boolean
	return job.hasCargo or job.dropped ~= nil
end

-- Reputation lost when a job goes wrong after the cargo was loaded (the syndicate's goods are
-- gone); a job dropped before the pickup costs nothing.
local function repLoss(player: Player, job: ActiveJob, reason: Reputation.Loss): number
	local syndicate = Syndicates.get(job.contract.syndicateId or "")
	if not syndicate or not holdsCargo(job) then
		return 0
	end
	return ReputationService.add(player, syndicate.id, Reputation.lossFor(syndicate.vengefulness, reason))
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

local function failJob(player: Player, status: Types.JobStatus)
	local job = activeJobs[player]
	if not job then
		return
	end
	activeJobs[player] = nil
	Handoff.release(player)
	Collectors.release(player)
	local change = repLoss(player, job, if status == "busted" then "busted" else "failed")
	local debt = owe(player, job)
	if job.dropped then
		job.dropped:Destroy()
		job.dropped = nil
	end
	setCargo(player, false)
	notify(player, status, job.contract, { reputation = change, debt = if debt > 0 then debt else nil })
end

-- Arrest: the police confiscate the cargo and the contract is over.
function JobService.bust(player: Player)
	failJob(player, "busted")
end

-- The syndicate the player last took a job for, if any.
function JobService.lastSyndicate(player: Player): string?
	return lastSyndicate[player]
end

-- Whether the player has taken a contract and not finished it yet.
function JobService.isOnJob(player: Player): boolean
	return activeJobs[player] ~= nil
end

-- How much police attention the player's cargo draws (0 when they aren't carrying any).
function JobService.getCargoRisk(player: Player): number
	local job = activeJobs[player]
	if not job or not job.hasCargo then
		return 0
	end
	for _, cover in cargoCovers do
		if cover(player) then
			return 0
		end
	end
	return job.contract.risk or 1
end

-- Lets another service hide a player's cargo from the police: while `cover(player)` is true,
-- getCargoRisk is 0 (the market's hidden compartment).
function JobService.addCargoCover(cover: (Player) -> boolean)
	table.insert(cargoCovers, cover)
end

local function onAccept(player: Player, contractId: unknown, bypassReputation: boolean?): (boolean, string?)
	-- nothing works from a cell (JailService)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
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
	for index, contract in board do
		if contract.id == contractId then
			if not (bypassReputation or canTake(player, contract)) then
				return false, `{contract.syndicate} doesn't trust you with that yet`
			end
			if contract.terms == "upfront" and debtTo(player, contract.syndicateId) > 0 then
				return false, `{contract.syndicate} won't pay you upfront until you've cleared your debt`
			end
			table.remove(board, index)
			local secret = secrets[contract.id] or { base = contract.payout, scam = false, tells = {} }
			secrets[contract.id] = nil
			local syndicate = Syndicates.get(contract.syndicateId or "")
			if secret.scam and syndicate then
				secret.scam = Payments.keepScam(rng, syndicate.honesty, ReputationService.get(player, syndicate.id))
			end
			activeJobs[player] = { contract = contract, secret = secret, hasCargo = false, paidUpfront = 0 }
			lastSyndicate[player] = contract.syndicateId
			local passcode = Handoff.prepare(player, contract, table.find(secret.tells, "nervous") ~= nil)
			notify(player, "accepted", contract, { passcode = passcode })
			return true, nil
		end
	end
	return false, "That contract is no longer available"
end

-- Handoff callbacks: the contact may hand over cargo only for the player's current contract,
-- once. Both are checked again on every request.
local function canPickUp(player: Player, contractId: string): boolean
	local job = activeJobs[player]
	return job ~= nil and job.contract.id == contractId and not job.hasCargo and not job.dropped
end

local function routeOf(contract: Contract): string
	return `{contract.pickupName}>{contract.dropoffName}`
end

-- The player's own car, if it's close enough to `position` to be the one they're using.
local function carNear(player: Player, position: Vector3): Model?
	local car = VehicleService.getPlayerCar(player)
	local chassis = car and car.PrimaryPart
	if car and chassis and (chassis.Position - position).Magnitude <= 120 then
		return car
	end
	return nil
end

-- The contact or collector who handled the crate may talk to the police later.
local function mayInform(player: Player, job: ActiveJob, place: string, car: Model?)
	local syndicate = Syndicates.get(job.contract.syndicateId or "")
	WitnessService.informant(player, if syndicate then syndicate.honesty else 0.5, place, job.contract.id, car)
end

local function loadCargo(player: Player, contractId: string): boolean
	if not canPickUp(player, contractId) then
		return false
	end
	local job = activeJobs[player] :: ActiveJob
	job.hasCargo = true
	setCargo(player, true)
	-- the contact hands the crate over, so look them up before they're let go
	local contact = Handoff.contactAt(job.contract.pickupName)
	Handoff.release(player, Config.Jobs.Contact.LingerSeconds)
	Collectors.expect(player, job.contract.dropoffName)
	-- the car the cargo goes into is now part of the job, and so is this run
	local pickupAt = pointNamed(pickups, job.contract.pickupName) or (player.Character and player.Character:GetPivot().Position) or Vector3.zero
	local car = carNear(player, pickupAt)
	if car then
		VehicleService.markUsed(car, job.contract.id)
	end
	EvidenceService.noteRun(player, car, job.contract.pickupName, job.contract.dropoffName, job.contract.id)
	mayInform(player, job, job.contract.pickupName, car)
	if job.contract.terms == "upfront" and job.contract.payout > 0 then
		job.paidUpfront = job.contract.payout
		EconomyService.grant(player, "dirty", job.paidUpfront, "upfront")
	end
	notify(player, "pickedUp", job.contract, { paid = if job.paidUpfront > 0 then job.paidUpfront else nil })
	local root = player.Character and player.Character:GetPivot().Position or Vector3.zero
	CargoMoves.load(player, pointNamed(pickups, job.contract.pickupName) or root, function()
		-- the job may have ended while the crate was on its way
		if activeJobs[player] == job then
			player:SetAttribute("CargoInBoot", true)
			cargoSound(player, "CargoLoad")
		end
	end, contact)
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

local function onDropoff(player: Player, part: BasePart)
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.contract.dropoffName ~= part.Name or not isWithinReach(player, part) then
		return
	end
	activeJobs[player] = nil
	local car = carNear(player, part.Position)
	if car then
		VehicleService.markUsed(car, job.contract.id)
	end
	mayInform(player, job, part.Name, car)
	-- the collector stays to take the crate and set it down, then a moment more
	local collector = Collectors.modelAt(part.Name)
	Collectors.release(player, Config.Jobs.Contact.LingerSeconds + 8)
	-- the crate stays in the boot until the player has walked round to take it out
	player:SetAttribute("HasCargo", false)
	CargoMoves.unload(player, part.Position, function()
		player:SetAttribute("CargoInBoot", false)
	end, function()
		cargoSound(player, "CargoUnload")
	end, collector)
	-- TODO(v0.2 M4): item payments
	local contract, secret = job.contract, job.secret
	local terms = (contract.terms or "disclosed") :: Payments.Terms
	local amount = Payments.onDelivery(secret.base, contract.payout, terms, secret.scam, rng)
	-- what the player owes this syndicate comes out of its payouts first
	local debt = debtTo(player, contract.syndicateId)
	local kept, repaid = Payments.settle(amount, debt)
	if repaid > 0 then
		setDebt(player, contract.syndicateId or "", debt - repaid)
	end
	if kept > 0 then
		EconomyService.grant(player, "dirty", kept, "payout")
	end
	-- goods: some may be hot (more often from syndicates the police watch), a scam's are fakes
	local goodsGiven, hotGiven = 0, 0
	if terms == "items" then
		local good = goodsFor(contract)
		local syndicate = Syndicates.get(contract.syndicateId or "")
		if good then
			local hotChance = Config.Fence.HotChance * (if syndicate then syndicate.policePriority else 1)
			for _, variant in Goods.variants(rng, contract.goodsCount or 1, secret.scam, hotChance) do
				if GoodsService.add(player, Goods.key(good.id, variant), 1) then
					goodsGiven += 1
					hotGiven += if variant == "hot" then 1 else 0
				end
			end
		end
	end
	local change = ReputationService.add(player, contract.syndicateId or "", Reputation.gainFor(contract.tier))
	notify(player, "delivered", contract, {
		reputation = change,
		paid = kept,
		repaid = if repaid > 0 then repaid else nil,
		-- a goods scam only shows at the fence
		scammed = (secret.scam and terms ~= "items") or nil,
		goods = if goodsGiven > 0 then goodsGiven else nil,
		hot = if hotGiven > 0 then hotGiven else nil,
	})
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
	-- straight into the boot when the car is right there; otherwise it's carried
	local car = VehicleService.getPlayerCar(player)
	local chassis = car and car.PrimaryPart
	if chassis and (chassis.Position - position).Magnitude <= Config.Jobs.CargoMoves.CarReach then
		player:SetAttribute("CargoInBoot", true)
	end
	local source = `cargo:{job.contract.id}`
	EvidenceService.remove(player, function(piece)
		return piece.source == source
	end)
	cargoSound(player, "CargoLoad")
	notice:FireClient(player, "cargoBack", `Back on track: deliver to {job.contract.dropoffName}.`)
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
		end
	end)
	crate.Parent = workspace
	job.dropped = crate

	EvidenceService.record(player, "cargo", Config.Evidence.Strength.DroppedCargo, {
		job = job.contract.id,
		route = routeOf(job.contract),
		source = `cargo:{job.contract.id}`,
	})
	local minutes = math.floor(Config.Evidence.RecoverSeconds / 60 + 0.5)
	notice:FireClient(player, "cargoDropped", `You dropped the cargo. Get it back within {minutes} minutes, before the police find it.`)
	task.delay(Config.Evidence.RecoverSeconds, function()
		if activeJobs[player] == job and job.dropped == crate then
			-- the police collected it: the evidence stays, the job is over
			failJob(player, "failed")
		end
	end)
end

local function watchCharacter(player: Player)
	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			local job = activeJobs[player]
			-- wanted players who go down are arrested instead; PoliceService handles that
			if job and job.hasCargo and not HeatService.isWanted(player) then
				dropCargo(player, job, character:GetPivot().Position)
			end
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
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
	Handoff.init(pickups, { canPickUp = canPickUp, loadCargo = loadCargo })
	Collectors.init(dropoffs, onDropoff)
	-- cargo in a car that goes in the water is gone
	VehicleService.onCarSank(function(owner)
		local job = activeJobs[owner]
		if job and job.hasCargo then
			failJob(owner, "failed")
		end
	end)
	refillBoard()

	-- each player gets their own copy of the board, marked with what they can't take yet
	Remotes.func("GetContracts").OnServerInvoke = function(player: Player)
		local view = table.create(#board)
		for _, contract in board do
			local copy = table.clone(contract)
			copy.locked = not canTake(player, contract)
			table.insert(view, copy)
		end
		return view
	end
	Remotes.func("AcceptContract").OnServerInvoke = function(player: Player, contractId: unknown)
		return onAccept(player, contractId)
	end

	Players.PlayerAdded:Connect(watchCharacter)
	for _, player in Players:GetPlayers() do
		watchCharacter(player)
	end
	-- leaving with the cargo is walking off with the syndicate's goods (and any upfront pay)
	PlayerDataService.onLeaving(function(player)
		local job = activeJobs[player]
		if job then
			repLoss(player, job, "abandoned")
			owe(player, job)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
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

-- Studio test hooks (see Tools.ServerTests). debugAccept skips the reputation check unless
-- `respectReputation` is set.
function JobService.debugAccept(player: Player, contractId: string?, respectReputation: boolean?): (boolean, string?)
	return onAccept(player, contractId or (board[1] and board[1].id), not respectReputation)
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
	refillBoard()
	local pick
	for _, contract in board do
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
			local fresh = generateContract()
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
		end
	end
	return pick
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

function JobService.debugBoard(): { Contract }
	refillBoard()
	return board
end

function JobService.debugDropoff(player: Player)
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

function JobService.debugLoad(player: Player)
	local job = activeJobs[player]
	if job then
		loadCargo(player, job.contract.id)
	end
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
