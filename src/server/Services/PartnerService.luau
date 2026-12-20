--!strict
-- Jobs with a friend: a player on a job (the host) brings one other player along. The job stays the
-- host's: JobService knows nothing of partners beyond the hooks set here. The partner is sent the
-- same job updates (with `host` in the details), and is paid on top of the host when it's
-- delivered, if they rode along for most of the trip and were there at the end (Jobs/Partners).
-- They can't cancel, skim or take the cargo, and lose nothing when a job goes wrong.
--
-- A pair stays together from job to job until either ends it, one leaves or is jailed, or the host
-- has had no job for a while. Invites come from the host's phone, or by saying yes when someone
-- gets in their car. The Partner attribute on both is the other's name, PartnerId their user id.
--
-- The partner can shoot from the passenger seat (shared: SeatShooting), heat from either's gunfire
-- goes to both, and rivals come for the cargo more often (SurpriseService).
--
-- Remotes: InvitePartner (userId) -> (ok, err?); AnswerInvite (accept) -> (ok, err?);
-- LeavePartner () -> ok; PartnerUpdate -> client: a PartnerUpdate (Types)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local Partners = require(script.Parent.Parent.Jobs.Partners)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local CombatService = require(script.Parent.CombatService)
local EconomyService = require(script.Parent.EconomyService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local SettingsService = require(script.Parent.SettingsService)
local VehicleService = require(script.Parent.VehicleService)

local CFG = Config.Partners
local CHECK_SECONDS = 1

type Pair = {
	host: Player,
	partner: Player,
	-- this job, since the cargo was loaded (or they joined): seconds it's taken, and how many of
	-- them the partner was along for
	trip: number,
	ridden: number,
	-- when the host last had a job (os.clock())
	busyAt: number,
	-- deliveries together
	jobs: number,
	-- who was after the host when last checked (a syndicate)
	huntedBy: string?,
}

local PartnerService = {}

-- by either of the two
local pairOf: { [Player]: Pair } = {}
-- invites waiting for an answer, by who was asked
local invites: { [Player]: { host: Player, expires: number } } = {}
-- when each host last asked each player (os.clock())
local asked: { [Player]: { [number]: number } } = {}
-- who each host has been asked about already ("they got in your car"), for this job
local offered: { [Player]: { contractId: string, riders: { [number]: boolean } } } = {}
-- when each player was paid as a partner in the last hour (by user id, so rejoining doesn't reset it)
local paidAt: { [number]: { number } } = {}
-- the tests turn off the "they got in your car" question
local paused = false

local partnerUpdate = Remotes.event("PartnerUpdate")
local contractUpdated = Remotes.event("ContractUpdated")
local runUpdated = Remotes.event("RunUpdated")
local notice = Remotes.event("Notice")

local function tell(player: Player, update: Types.PartnerUpdate)
	if player.Parent == Players then
		partnerUpdate:FireClient(player, update)
	end
end

local function note(player: Player, title: string, text: string)
	tell(player, { kind = "note", title = title, text = text })
end

-- Job news for the partner's phone. `host` in the details marks it as someone else's job.
local function sendJob(pair: Pair, status: string, contract: Types.Contract, details: Types.ContractDetails?)
	if pair.partner.Parent == Players then
		local mine: Types.ContractDetails = details or {}
		mine.host = pair.host.DisplayName
		contractUpdated:FireClient(pair.partner, status, contract, mine)
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function apart(a: Player, b: Player): number
	local from, to = rootOf(a), rootOf(b)
	return if from and to then (from.Position - to.Position).Magnitude else math.huge
end

local function paidThisHour(player: Player): number
	local times = paidAt[player.UserId]
	if not times then
		return 0
	end
	local now = os.clock()
	while times[1] and now - times[1] > 3600 do
		table.remove(times, 1)
	end
	return #times
end

---------------------------------------------------------------------------------------------------
-- Pairing up and splitting
---------------------------------------------------------------------------------------------------

local function dropInvite(target: Player)
	if invites[target] then
		invites[target] = nil
		tell(target, { kind = "clear" })
	end
end

-- Ends the pair. `hostText` and `partnerText` say why, to each of them.
local function split(pair: Pair, reason: string, hostText: string, partnerText: string)
	if pairOf[pair.host] ~= pair then
		return
	end
	pairOf[pair.host], pairOf[pair.partner] = nil, nil
	pair.host:SetAttribute("Partner", nil)
	pair.partner:SetAttribute("Partner", nil)
	pair.host:SetAttribute("PartnerId", nil)
	pair.partner:SetAttribute("PartnerId", nil)
	local job = JobService.progressOf(pair.host)
	if job then
		sendJob(pair, "canceled", job.contract)
	end
	if pair.partner.Parent == Players then
		runUpdated:FireClient(pair.partner, nil)
	end
	note(pair.host, "On your own again", hostText)
	note(pair.partner, "No longer riding along", partnerText)
	Analytics.event(pair.host, "PartnerSplit", pair.jobs, { reason })
end

local function pairUp(host: Player, partner: Player)
	local pair: Pair = { host = host, partner = partner, trip = 0, ridden = 0, busyAt = os.clock(), jobs = 0, huntedBy = nil }
	pairOf[host], pairOf[partner] = pair, pair
	host:SetAttribute("Partner", partner.DisplayName)
	partner:SetAttribute("Partner", host.DisplayName)
	host:SetAttribute("PartnerId", partner.UserId)
	partner:SetAttribute("PartnerId", host.UserId)
	note(host, `{partner.DisplayName} is in`, `You make {math.round(CFG.HostBonus * 100)}% more with them along. Keep them close.`)
	Analytics.event(host, "PartnerJoined", 1, { ProgressionService.rank(host).Id, ProgressionService.rank(partner).Id })
	-- bring them up to date with the job
	local job = JobService.progressOf(host)
	if job then
		sendJob(pair, "accepted", job.contract)
		if job.loadedAt then
			sendJob(pair, "pickedUp", job.contract, { collector = job.collector })
			runUpdated:FireClient(partner, job.run)
		end
	end
end

-- The host's partner, if one is along for the ride: close by, or in the seat beside them.
function PartnerService.along(host: Player, inCar: boolean?): Player?
	local pair = pairOf[host]
	if not pair or pair.host ~= host or apart(host, pair.partner) > CFG.NearDistance then
		return nil
	end
	if inCar then
		local car = VehicleService.getOccupiedCar(host)
		if not car or VehicleService.getOccupiedCar(pair.partner) ~= car then
			return nil
		end
	end
	return pair.partner
end

-- Who shares the heat when `player` shoots: the other of the two, if they're together.
local function heatMate(player: Player): Player?
	local pair = pairOf[player]
	if not CFG.SharedHeat or not pair then
		return nil
	end
	local other = if pair.host == player then pair.partner else pair.host
	return if apart(player, other) <= CFG.NearDistance then other else nil
end

-- Why `target` can't join `host` now, or nil if they can. Checked when they're asked and again
-- when they answer.
local function whyNot(host: Player, target: Player): string?
	local name = target.DisplayName
	local job = JobService.progressOf(host)
	if not job then
		return "Take a job first"
	elseif job.contract.starter then
		return "Do your first job on your own"
	elseif pairOf[host] then
		return if pairOf[host].host == host then "You already have a partner" else "You're riding on someone else's job"
	elseif job.loadedAt and os.clock() - job.loadedAt > CFG.JoinSeconds then
		return "It's too late to bring someone in on this run"
	elseif target == host or target.Parent ~= Players or not PlayerDataService.get(target) then
		return "They're not around"
	elseif not SettingsService.enabled(target, "partners") then
		return `{name} isn't taking invites`
	elseif JobService.isGuided(target) then
		return `{name} is still on their first job`
	elseif JobService.isOnJob(target) or pairOf[target] then
		return `{name} is busy with another job`
	elseif target:GetAttribute("Jailed") or HeatService.isWanted(target) then
		return `{name} has the police to deal with`
	elseif apart(host, target) > CFG.InviteDistance then
		return `{name} is too far away`
	end
	return nil
end

-- Whether the host asked them moments ago and got nowhere.
local function askedLately(host: Player, target: Player): boolean
	local last = asked[host] and asked[host][target.UserId]
	return last ~= nil and os.clock() - last < CFG.AskAgainSeconds
end

-- `host` asks the player with `userId` along on their job.
function PartnerService.invite(host: Player, userId: unknown): (boolean, string?)
	if not CFG.Enabled then
		return false, "Not right now"
	end
	local target = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if not target then
		return false, "They're not around"
	end
	local problem = whyNot(host, target)
	if problem then
		return false, problem
	elseif invites[target] then
		return false, `{target.DisplayName} is thinking about an invite already`
	end
	local now = os.clock()
	asked[host] = asked[host] or {}
	if askedLately(host, target) then
		return false, `Give {target.DisplayName} a minute before you ask again`
	end
	for _, invite in invites do
		if invite.host == host then
			return false, "You're waiting for an answer already"
		end
	end
	asked[host][target.UserId] = now
	invites[target] = { host = host, expires = now + CFG.InviteSeconds }
	local contract = (JobService.progressOf(host) :: JobService.Progress).contract
	tell(target, {
		kind = "invite",
		name = host.DisplayName,
		cargo = contract.cargo or "cargo",
		place = contract.dropoffName,
		-- (an undisclosed job keeps its secret, and goods aren't priced on the card)
		pay = if contract.payout > 0 and contract.terms ~= "items"
			then Partners.pay(contract.payout, contract.kind, ProgressionService.rank(target).Id)
			else nil,
		seconds = CFG.InviteSeconds,
	})
	return true, nil
end

-- The answer to an invite.
function PartnerService.answer(target: Player, accept: unknown): (boolean, string?)
	local invite = invites[target]
	if typeof(accept) ~= "boolean" or not invite then
		return false, "That offer's gone"
	end
	local host = invite.host
	dropInvite(target)
	if not accept then
		note(host, "Not this time", `{target.DisplayName} said no.`)
		Analytics.event(host, "PartnerDeclined", 1, { "declined" })
		return true, nil
	end
	local problem = whyNot(host, target)
	if problem then
		-- (the reasons are worded for the host)
		note(host, "No partner", `{problem}.`)
		return false, "You can't join them now"
	end
	-- (the wait is for people who said no: two who split up can team up again at once)
	if asked[host] then
		asked[host][target.UserId] = nil
	end
	pairUp(host, target)
	return true, nil
end

-- Either of the two calls it off.
function PartnerService.leave(player: Player): boolean
	local pair = pairOf[player]
	if not pair then
		return false
	end
	if pair.host == player then
		split(pair, "host", `You sent {pair.partner.DisplayName} off.`, `{pair.host.DisplayName} is going on alone.`)
	else
		split(pair, "partner", `{pair.partner.DisplayName} got out of it. The job's still yours.`, `You left {pair.host.DisplayName}'s job.`)
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- The job
---------------------------------------------------------------------------------------------------

-- The host reached the collector. Returns what settles the partner's side once the job pays, or
-- nil when they're alone. It takes what the job paid for (before bonuses, and as if nothing was
-- skimmed: that's the host's business) and whether the host is in good standing, and returns the
-- host's bonus.
local function arrive(host: Player): ((jobPay: number, clean: boolean) -> number)?
	local pair = pairOf[host]
	local job = JobService.progressOf(host)
	if not pair or pair.host ~= host or not job then
		return nil
	end
	local partner, contract = pair.partner, job.contract
	local unpaid = Partners.unpaid(apart(host, partner) <= CFG.NearDistance, pair.ridden, pair.trip, paidThisHour(partner))
	return function(jobPay: number, clean: boolean): number
		if partner.Parent ~= Players then
			return 0
		end
		local rank = ProgressionService.rank(partner).Id
		local paid = if unpaid then 0 else Partners.pay(jobPay, contract.kind, rank)
		local streetRep, promoted = 0, nil
		if not unpaid then
			paidAt[partner.UserId] = paidAt[partner.UserId] or {}
			table.insert(paidAt[partner.UserId], os.clock())
			if paid > 0 then
				EconomyService.grant(partner, "dirty", paid, "partner")
			end
			streetRep, promoted = ProgressionService.add(partner, Partners.streetRep(contract.kind, contract.tier, rank))
			pair.jobs += 1
		end
		sendJob(pair, "delivered", contract, {
			paid = paid,
			streetRep = if streetRep > 0 then streetRep else nil,
			unpaid = unpaid,
		})
		if promoted then
			notice:FireClient(partner, "promoted", `You're a {promoted.Name} now.`)
			Analytics.event(partner, "promoted", 1, { promoted.Id })
		end
		Analytics.event(partner, "PartnerPaid", paid, { unpaid or "paid", JobKinds.of(contract.kind).Id, contract.tier or "" })
		return if clean and not unpaid then Partners.hostBonus(jobPay) else 0
	end
end

local function onJob(player: Player, status: string, contract: Types.Contract?, details: Types.ContractDetails?)
	if status == "accepted" or status == "delivered" or status == "failed" or status == "busted" or status == "canceled" then
		offered[player] = nil
	end
	local pair = pairOf[player]
	if not pair or pair.host ~= player or not contract then
		return
	end
	if status == "accepted" or status == "pickedUp" then
		pair.trip, pair.ridden = 0, 0
		sendJob(pair, status, contract, { collector = details and details.collector })
	elseif status == "rerouted" then
		sendJob(pair, status, contract, {
			collector = details and details.collector,
			buyer = details and details.buyer,
			betrayed = details and details.betrayed,
		})
	elseif status == "failed" or status == "busted" or status == "canceled" then
		sendJob(pair, status, contract, { robbedBy = details and details.robbedBy })
	end
	-- ("delivered" goes out with the partner's pay: see arrive)
end

---------------------------------------------------------------------------------------------------
-- Keeping watch
---------------------------------------------------------------------------------------------------

-- Someone in the passenger seat of a host who has no partner: ask the host about them, once a job.
local function askAboutRider(host: Player)
	local job = JobService.progressOf(host)
	if not job or pairOf[host] then
		return
	end
	local car = VehicleService.getOccupiedCar(host)
	local seat = car and car:GetAttribute("OwnerUserId") == host.UserId and car:FindFirstChild("PassengerSeat")
	local humanoid = if seat and seat:IsA("Seat") then seat.Occupant else nil
	local rider = humanoid and Players:GetPlayerFromCharacter(humanoid.Parent)
	if not rider or whyNot(host, rider) or invites[rider] or askedLately(host, rider) then
		return
	end
	local record = offered[host]
	if not record or record.contractId ~= job.contract.id then
		record = { contractId = job.contract.id, riders = {} }
		offered[host] = record
	end
	if not record.riders[rider.UserId] then
		record.riders[rider.UserId] = true
		tell(host, { kind = "rider", name = rider.DisplayName, userId = rider.UserId, seconds = CFG.InviteSeconds })
	end
end

local function check(dt: number)
	local now = os.clock()
	for target, invite in table.clone(invites) do
		if now > invite.expires or invite.host.Parent ~= Players then
			dropInvite(target)
			note(invite.host, "No answer", `{target.DisplayName} didn't answer.`)
			Analytics.event(invite.host, "PartnerDeclined", 1, { "ignored" })
		end
	end
	for player, pair in table.clone(pairOf) do
		if player ~= pair.host then
			continue
		end
		local job = JobService.progressOf(pair.host)
		if job then
			pair.busyAt = now
			if job.loadedAt then
				pair.trip += dt
				if apart(pair.host, pair.partner) <= CFG.NearDistance then
					pair.ridden += dt
				end
			end
		end
		-- the partner hears when someone's after the host, and what they can do about it
		local hunter = pair.host:GetAttribute("HuntedBy") :: string?
		if hunter ~= pair.huntedBy then
			pair.huntedBy = hunter
			local syndicate = Syndicates.get(hunter or "")
			if syndicate then
				note(
					pair.partner,
					`{syndicate.name} are after you two`,
					if SeatShooting.seatOf(pair.partner) then "Get your pistol out and shoot their car." else `Help {pair.host.DisplayName} lose them.`
				)
			end
		end
		if pair.partner:GetAttribute("Jailed") then
			split(pair, "jailed", `{pair.partner.DisplayName} got locked up.`, "You're no use to them in here.")
		elseif pair.host:GetAttribute("Jailed") then
			split(pair, "jailed", "You can't run jobs from in here.", `{pair.host.DisplayName} got locked up.`)
		elseif now - pair.busyAt > CFG.IdleSeconds then
			split(pair, "idle", `No job for a while, so {pair.partner.DisplayName} moved on.`, `{pair.host.DisplayName} hasn't had a job for a while.`)
		end
	end
	if not paused then
		for _, host in Players:GetPlayers() do
			askAboutRider(host)
		end
	end
end

function PartnerService.init()
	JobService.onStatus(onJob)
	CombatService.setHeatMate(heatMate)
	JobService.setPartners({
		-- a partner can't start a job of their own in the middle of someone else's; between jobs,
		-- taking one ends the pair
		refuse = function(player: Player): string?
			local pair = pairOf[player]
			if pair and pair.partner == player then
				if JobService.isOnJob(pair.host) then
					return `You're on {pair.host.DisplayName}'s job. Leave it first`
				end
				split(pair, "own job", `{player.DisplayName} took a job of their own.`, `You're working for yourself again.`)
			end
			return nil
		end,
		cancel = function(player: Player): boolean
			local pair = pairOf[player]
			return pair ~= nil and pair.partner == player and PartnerService.leave(player)
		end,
		arrive = arrive,
		run = function(host: Player, run: Types.RunView?)
			local pair = pairOf[host]
			if pair and pair.host == host and pair.partner.Parent == Players then
				runUpdated:FireClient(pair.partner, run)
			end
		end,
	})
	Remotes.func("InvitePartner").OnServerInvoke = PartnerService.invite
	Remotes.func("AnswerInvite").OnServerInvoke = PartnerService.answer
	Remotes.func("LeavePartner").OnServerInvoke = PartnerService.leave
	PlayerDataService.onLeft(function(player)
		local pair = pairOf[player]
		if pair then
			split(pair, "left", `{player.DisplayName} left the game.`, `{player.DisplayName} left the game.`)
		end
		invites[player] = nil
		asked[player] = nil
		offered[player] = nil
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(CHECK_SECONDS)
			local now = os.clock()
			local ok, err = pcall(check, now - last)
			last = now
			if not ok then
				warn("[PartnerService]", err)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsPartners)
---------------------------------------------------------------------------------------------------

function PartnerService.debugPause(on: boolean)
	paused = on
end

function PartnerService.debugPair(player: Player): Pair?
	return pairOf[player]
end

function PartnerService.debugInvite(player: Player): { host: Player, expires: number }?
	return invites[player]
end

-- Whether the host has been asked about `rider` getting in their car, for this job.
function PartnerService.debugAskedAbout(host: Player, rider: Player): boolean
	local record = offered[host]
	return record ~= nil and record.riders[rider.UserId] == true
end

-- Forgets who has been asked and paid lately.
function PartnerService.debugReset()
	table.clear(asked)
	table.clear(paidAt)
	table.clear(offered)
end

-- As if the player had been paid as a partner `count` times just now.
function PartnerService.debugPaid(player: Player, count: number)
	paidAt[player.UserId] = table.create(count, os.clock())
end

return PartnerService
