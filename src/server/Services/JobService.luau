--!strict
-- Contract board and the pickup -> dropoff job loop.
-- Pickup and dropoff points are any BaseParts tagged with Config.Tags.Pickup / Config.Tags.Dropoff;
-- each part's Name is shown to players, so give them unique, readable names.
--
-- Contracts are sorted into tiers (Config.Jobs.Tiers) by the estimated drive between their pickup
-- and dropoff along the road graph, so the board mixes short runs with long hauls. At the pickup,
-- a contact (Jobs/Handoff) checks the player's code before loading the cargo; at the dropoff the
-- player hands it over with a prompt as before.
--
-- Every contract belongs to the syndicate that runs its pickup (Jobs/Syndicates), which scales its
-- payout and cargo risk. The board is shared, but each player only gets to take the jobs their
-- reputation with that syndicate allows (Jobs/Reputation); the rest show as locked.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Types = require(ReplicatedStorage.Shared.Types)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local CargoMoves = require(script.Parent.Parent.Jobs.CargoMoves)
local Handoff = require(script.Parent.Parent.Jobs.Handoff)
local HeatService = require(script.Parent.HeatService)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ReputationService = require(script.Parent.ReputationService)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local Reputation = require(script.Parent.Parent.Jobs.Reputation)
local VehicleService = require(script.Parent.VehicleService)

type Contract = Types.Contract
type ActiveJob = {
	contract: Contract,
	hasCargo: boolean,
}
type Tier = typeof(Config.Jobs.Tiers[1])
-- a pickup/dropoff pairing and its estimated drive
type Route = { pickup: BasePart, dropoff: BasePart, seconds: number }

local JobService = {}

local board: { Contract } = {}
local activeJobs: { [Player]: ActiveJob } = {}
local pickups: { BasePart } = {}
local dropoffs: { BasePart } = {}
local routesByTier: { [string]: { Route } } = {}
local rng = Random.new()
-- see addCargoCover
local cargoCovers: { (Player) -> boolean } = {}

local contractUpdated = Remotes.event("ContractUpdated")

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
		part.Parent = workspace
		CollectionService:AddTag(part, tag)
	end
	make("Test Pickup", Config.Tags.Pickup, Vector3.new(0, 0.5, 40), Color3.fromRGB(255, 196, 0))
	make("Test Dropoff", Config.Tags.Dropoff, Vector3.new(200, 0.5, 40), Color3.fromRGB(0, 190, 255))
end

-- Estimates every pickup -> dropoff drive and files it under its tier.
local function sortRoutes()
	local hasGraph = RoadGraph.load()
	table.clear(routesByTier)
	for _, pickup in pickups do
		for _, dropoff in dropoffs do
			local seconds = if hasGraph
				then RoadGraph.routeTime(pickup.Position, dropoff.Position, Config.Jobs.RouteSpeeds)
				else (dropoff.Position - pickup.Position).Magnitude / Config.Jobs.RouteSpeeds.street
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
	local payout = rng:NextInteger(tier.Payout[1], tier.Payout[2]) * syndicate.generosity
	return {
		id = HttpService:GenerateGUID(false),
		syndicate = syndicate.name,
		syndicateId = syndicate.id,
		syndicateColor = syndicate.color,
		pickupName = route.pickup.Name,
		dropoffName = route.dropoff.Name,
		payout = math.max(10, math.round(payout / 10) * 10),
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

local function canTake(player: Player, contract: Contract): boolean
	return Reputation.canTake(ReputationService.get(player, contract.syndicateId or ""), contract.tier)
end

-- Reputation lost when a job goes wrong after the cargo was loaded (the syndicate's goods are
-- gone); a job dropped before the pickup costs nothing.
local function repLoss(player: Player, job: ActiveJob, reason: Reputation.Loss): number
	local syndicate = Syndicates.get(job.contract.syndicateId or "")
	if not syndicate or not job.hasCargo then
		return 0
	end
	return ReputationService.add(player, syndicate.id, Reputation.lossFor(syndicate.vengefulness, reason))
end

local function failJob(player: Player, status: Types.JobStatus)
	local job = activeJobs[player]
	if not job then
		return
	end
	activeJobs[player] = nil
	Handoff.release(player)
	local change = repLoss(player, job, if status == "busted" then "busted" else "failed")
	setCargo(player, false)
	notify(player, status, job.contract, { reputation = change })
end

-- Arrest: the police confiscate the cargo and the contract is over.
function JobService.bust(player: Player)
	failJob(player, "busted")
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
			table.remove(board, index)
			activeJobs[player] = { contract = contract, hasCargo = false }
			local passcode = Handoff.prepare(player, contract)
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
	return job ~= nil and job.contract.id == contractId and not job.hasCargo
end

local function loadCargo(player: Player, contractId: string): boolean
	if not canPickUp(player, contractId) then
		return false
	end
	local job = activeJobs[player] :: ActiveJob
	job.hasCargo = true
	setCargo(player, true)
	Handoff.release(player, Config.Jobs.Contact.LingerSeconds)
	notify(player, "pickedUp", job.contract)
	local root = player.Character and player.Character:GetPivot().Position or Vector3.zero
	CargoMoves.load(player, pointNamed(pickups, job.contract.pickupName) or root, function()
		-- the job may have ended while the crate was on its way
		if activeJobs[player] == job then
			player:SetAttribute("CargoInBoot", true)
			cargoSound(player, "CargoLoad")
		end
	end)
	return true
end

local function onDropoff(player: Player, part: BasePart)
	local job = activeJobs[player]
	if not job or not job.hasCargo or job.contract.dropoffName ~= part.Name or not isWithinReach(player, part) then
		return
	end
	activeJobs[player] = nil
	-- the crate stays in the boot until the player has walked round to take it out
	player:SetAttribute("HasCargo", false)
	CargoMoves.unload(player, part.Position, function()
		player:SetAttribute("CargoInBoot", false)
	end, function()
		cargoSound(player, "CargoUnload")
	end)
	-- TODO(v0.2 M2): payment types (upfront, on delivery, undisclosed, items) and scams
	EconomyService.grant(player, "dirty", job.contract.payout, "payout")
	local change = ReputationService.add(player, job.contract.syndicateId or "", Reputation.gainFor(job.contract.tier))
	notify(player, "delivered", job.contract, { reputation = change })
end

local function addPrompt(part: BasePart, actionText: string, handler: (Player, BasePart) -> ())
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = part.Name
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = Config.Jobs.InteractDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		handler(player, part)
	end)
end

local function watchCharacter(player: Player)
	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			local job = activeJobs[player]
			-- wanted players who go down are arrested instead; PoliceService handles that
			if job and job.hasCargo and not HeatService.isWanted(player) then
				-- TODO(v0.3): dropped cargo becomes evidence
				failJob(player, "failed")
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

	Handoff.init(pickups, { canPickUp = canPickUp, loadCargo = loadCargo })
	-- cargo in a car that goes in the water is gone
	VehicleService.onCarSank(function(owner)
		local job = activeJobs[owner]
		if job and job.hasCargo then
			failJob(owner, "failed")
		end
	end)
	for _, part in dropoffs do
		addPrompt(part, "Deliver cargo", onDropoff)
	end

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
	-- leaving with the cargo is walking off with the syndicate's goods
	PlayerDataService.onLeaving(function(player)
		local job = activeJobs[player]
		if job then
			repLoss(player, job, "abandoned")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		activeJobs[player] = nil
	end)

	-- rotate one contract off the board every refresh so it doesn't go stale
	task.spawn(function()
		while true do
			task.wait(Config.Jobs.RefreshSeconds)
			if #board > 0 then
				table.remove(board, 1)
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

function JobService.debugCanTake(player: Player, contract: Contract): boolean
	return canTake(player, contract)
end

function JobService.debugActive(player: Player): (Contract?, boolean)
	local job = activeJobs[player]
	return if job then job.contract else nil, job ~= nil and job.hasCargo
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

return JobService
