--!strict
-- Witnesses: the people who see what players do and tell the police about it a little later.
-- Anyone tagged "Witness" (the contacts and collectors from Jobs/Avatars, the shop and bank staff
-- this service puts at the map's StaffSpot parts) and every traffic driver can be one.
--
-- When something happens (a gunshot, a hit-and-run on a traffic car) every witness in range with
-- a clear view of it is noted, up to Config.Evidence.WitnessesPerIncident, and each one reports
-- after a delay (ReportDelay). The report describes what they saw at that moment: the car, if the
-- player was in one (fake plates halve it), and the player, cut by a disguise. A witness reports
-- the same player at most once every WitnessCooldown seconds.
--
-- Contacts and collectors are different: they're part of the job, so they only talk if the
-- police pick them up later, more often for dishonest syndicates (see informant()).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local CombatService = require(script.Parent.CombatService)
local EvidenceService = require(script.Parent.EvidenceService)
local TrafficService = require(script.Parent.TrafficService)
local VehicleService = require(script.Parent.VehicleService)

local EVIDENCE = Config.Evidence

local WitnessService = {}

type Pending = { player: Player, kind: string, strength: number, sighting: EvidenceService.Sighting, at: number }

local pending: { Pending } = {}
-- witness (a model) -> player -> when they last reported them (os.clock)
local lastReport: { [Instance]: { [Player]: number } } = {}
local rng = Random.new()
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.IgnoreWater = true

local function delayIn(range: { number }): number
	return rng:NextNumber(range[1], range[2])
end

-- Every potential witness right now, and where they look from.
local function witnesses(): { { model: Instance, eye: Vector3 } }
	local list = {}
	for _, model in CollectionService:GetTagged("Witness") do
		if model:IsA("Model") and model:IsDescendantOf(workspace) then
			local head = model:FindFirstChild("Head")
			local eye = if head and head:IsA("BasePart") then head.Position else model:GetPivot().Position + Vector3.new(0, 2, 0)
			table.insert(list, { model = model, eye = eye })
		end
	end
	for _, car in CollectionService:GetTagged("Vehicle") do
		local chassis = car:IsA("Model") and car.PrimaryPart
		if chassis and car:GetAttribute("Traffic") == true and car:IsDescendantOf(workspace) then
			table.insert(list, { model = car, eye = chassis.Position + Vector3.new(0, 3, 0) })
		end
	end
	return list
end

-- Whether `eye` has a clear view of `position` (nothing solid between them but the player, their
-- car and the witness).
local function canSee(eye: Vector3, position: Vector3, ignore: { Instance }): boolean
	sightParams.FilterDescendantsInstances = ignore
	local offset = position - eye
	if offset.Magnitude < 1 then
		return true
	end
	local hit = workspace:Raycast(eye, offset, sightParams)
	return hit == nil or (hit.Position - position).Magnitude < 3
end

local function queue(player: Player, kind: string, strength: number, sighting: EvidenceService.Sighting, delaySeconds: number)
	table.insert(pending, { player = player, kind = kind, strength = strength, sighting = sighting, at = os.clock() + delaySeconds })
end

-- Something happened at `position` that people would remember (`what`: "shooting", "crash", "robbery"; the
-- evidence's kind is "witness:<what>"). `car` is the player's car if it's what was seen;
-- otherwise the car they're sitting in, if any. `seenBy` is a witness who certainly saw it (the
-- driver they hit), checked first. Returns how many witnesses will report it.
function WitnessService.saw(player: Player, what: string, position: Vector3, car: Model?, seenBy: Instance?): number
	local now = os.clock()
	local character = player.Character
	local inCar = car or VehicleService.getOccupiedCar(player)
	local list = witnesses()
	if seenBy then
		table.sort(list, function(a, b)
			return a.model == seenBy and b.model ~= seenBy
		end)
	end
	local count = 0
	for _, witness in list do
		if count >= EVIDENCE.WitnessesPerIncident then
			break
		end
		local reports = lastReport[witness.model]
		if reports and reports[player] and now - reports[player] < EVIDENCE.WitnessCooldown then
			continue
		end
		local close = (witness.eye - position).Magnitude <= EVIDENCE.WitnessRange
		local ignore: { Instance } = { witness.model }
		if character then
			table.insert(ignore, character)
		end
		if inCar then
			table.insert(ignore, inCar)
		end
		if witness.model == seenBy or (close and canSee(witness.eye, position, ignore)) then
			lastReport[witness.model] = reports or {}
			lastReport[witness.model][player] = now
			queue(player, `witness:{what}`, EVIDENCE.Strength.Witness, EvidenceService.sight(player, inCar, true), delayIn(EVIDENCE.ReportDelay))
			count += 1
		end
	end
	return count
end

-- A contact or collector from a syndicate this honest handled the player's cargo: they may talk
-- to the police later. Returns whether they will.
function WitnessService.informant(player: Player, honesty: number, place: string, job: string?, car: Model?): boolean
	if rng:NextNumber() >= Evidence.informantChance(honesty, EVIDENCE.Strength) then
		return false
	end
	local sighting = EvidenceService.sight(player, car or VehicleService.getOccupiedCar(player), true)
	sighting.place, sighting.job = place, job
	queue(player, "informant", EVIDENCE.Strength.Informant, sighting, delayIn(EVIDENCE.InformantDelay))
	return true
end

-- Contacts and collectors who haven't talked yet lose the player's number (a fresh burner):
-- their reports are dropped. Returns how many.
function WitnessService.forgetInformants(player: Player): number
	local count = 0
	for i = #pending, 1, -1 do
		if pending[i].player == player and pending[i].kind == "informant" then
			table.remove(pending, i)
			count += 1
		end
	end
	return count
end

local function deliver(report: Pending)
	if report.player.Parent == Players then
		EvidenceService.record(report.player, report.kind, report.strength, report.sighting)
	end
end

-- Shop and bank staff at the map's StaffSpot parts (they stand on the part, facing its front).
local function placeStaff()
	local folder = Instance.new("Folder")
	folder.Name = "Staff"
	folder.Parent = workspace
	for _, spot in CollectionService:GetTagged(Config.Tags.Staff) do
		if spot:IsA("BasePart") then
			local ground = spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0)
			local model = Avatars.make("collector", ground, folder)
			model.Name = (spot:GetAttribute("Role") :: string?) or "Staff"
		end
	end
end

function WitnessService.init()
	CombatService.onShot(function(player, origin)
		WitnessService.saw(player, "shooting", origin)
	end)
	TrafficService.onRammed(function(player, trafficCar)
		local chassis = trafficCar.PrimaryPart
		if chassis then
			WitnessService.saw(player, "crash", chassis.Position, VehicleService.getOccupiedCar(player), trafficCar)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for i = #pending, 1, -1 do
			if pending[i].player == player then
				table.remove(pending, i)
			end
		end
		for _, reports in lastReport do
			reports[player] = nil
		end
	end)
	CollectionService:GetInstanceRemovedSignal("Witness"):Connect(function(model)
		lastReport[model] = nil
	end)
	CollectionService:GetInstanceRemovedSignal("Vehicle"):Connect(function(model)
		lastReport[model] = nil
	end)

	-- the avatars take a moment to build (Jobs/Avatars); until then staff would be blocky
	task.spawn(function()
		local started = os.clock()
		while Avatars.readyCount("collector") == 0 and os.clock() - started < 20 do
			task.wait(1)
		end
		placeStaff()
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for i = #pending, 1, -1 do
				local report = pending[i]
				if now >= report.at then
					table.remove(pending, i)
					task.spawn(deliver, report)
				end
			end
		end
	end)
end

-- Studio test hooks: reports waiting to be made for a player; make them all now; forget who has
-- reported whom.
function WitnessService.debugPending(player: Player): number
	local count = 0
	for _, report in pending do
		if report.player == player then
			count += 1
		end
	end
	return count
end

function WitnessService.debugFlush(player: Player)
	for i = #pending, 1, -1 do
		local report = pending[i]
		if report.player == player then
			table.remove(pending, i)
			deliver(report)
		end
	end
end

-- When this witness last reported this player (os.clock), or nil.
function WitnessService.debugLastReport(witness: Instance, player: Player): number?
	local reports = lastReport[witness]
	return reports and reports[player]
end

function WitnessService.debugReset(player: Player)
	for i = #pending, 1, -1 do
		if pending[i].player == player then
			table.remove(pending, i)
		end
	end
	for _, reports in lastReport do
		reports[player] = nil
	end
end

return WitnessService
