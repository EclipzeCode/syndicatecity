--!strict
-- Jobs with friends: a player on a job (the host) brings up to Config.Partners.CrewSize - 1 others
-- along, as many as the job's vehicle has seats for (Jobs/Partners.seats). The job stays the
-- host's: JobService knows nothing of the crew beyond the hooks set here. Each member is sent the
-- same job updates (with `host` in the details), and is paid on top of the host when it's
-- delivered, if they rode along for most of the trip and were there at the end (Jobs/Partners).
-- The more of them came, the smaller each cut. They can't cancel or skim, and lose nothing when a
-- job goes wrong.
--
-- With the host close by, a member can do the talking at the pickup and the dropoff (standIn).
-- Jobs in a row that go well are worth more to all of them (Partners.teamShare; the TeamShare
-- attribute is what the next one adds). If someone is arrested with the cargo loaded the rest can
-- still finish: the nearest member takes over the host's job for a while (JobService.bust), or the
-- host delivers it in time for an arrested member to be paid. FinishBy on whoever's left is when
-- that runs out. That happens once a job.
--
-- A crew stays together from job to job until the host ends it, everyone leaves, the host leaves
-- or is jailed, or the host has had no job for a while; a member can leave on their own. Invites
-- come from the host's phone, or by saying yes when someone gets in their car. On a member the
-- Partner attribute is the host's name and PartnerId the host's user id; on the host, Partner names
-- the crew, PartnerId is the first member's id and CrewSize how many there are (2 or more).
--
-- Members can shoot from the passenger seats (shared: SeatShooting), heat from anyone's gunfire
-- goes to the others close by, and rivals come for the cargo more often (SurpriseService).
--
-- Remotes: InvitePartner (userId) -> (ok, err?); AnswerInvite (accept) -> (ok, err?);
-- LeavePartner () -> ok; PartnerUpdate -> client: a PartnerUpdate (Types)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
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

type Member = {
	player: Player,
	-- seconds of this job's trip they were along for
	ridden: number,
	-- they were arrested on this job: the host has until then (server time) to deliver it for them
	-- to be paid
	owedUntil: number?,
}

export type Crew = {
	host: Player,
	-- in the order they joined
	members: { Member },
	-- this job, since the cargo was loaded (or they joined): seconds it's taken
	trip: number,
	-- when the host last had a job (os.clock())
	busyAt: number,
	-- deliveries together
	jobs: number,
	-- jobs in a row that went well
	team: number,
	-- someone was arrested on this job and the rest are finishing it: once a job
	finishing: boolean,
	-- who was after the host when last checked (a syndicate)
	huntedBy: string?,
}

local PartnerService = {}

-- by any of them
local crewOf: { [Player]: Crew } = {}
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

local function memberOf(crew: Crew, player: Player): Member?
	for _, member in crew.members do
		if member.player == player then
			return member
		end
	end
	return nil
end

-- "Ann", "Ann and Bo", "Ann, Bo and Cy"
local function namesOf(players: { Player }): string
	local names = {}
	for _, player in players do
		table.insert(names, player.DisplayName)
	end
	if #names <= 1 then
		return names[1] or ""
	end
	return `{table.concat(names, ", ", 1, #names - 1)} and {names[#names]}`
end

local function memberPlayers(crew: Crew): { Player }
	local list = {}
	for _, member in crew.members do
		table.insert(list, member.player)
	end
	return list
end

-- Whether a member can do the talking on this job: not when the cargo's on the host's back.
local function canStandIn(contract: Types.Contract): boolean
	return CFG.StandIn and not contract.starter and JobKinds.of(contract.kind).Id ~= "backpack"
end

-- Job news for the members' phones (just `only`'s, if given). `host` in the details marks it as
-- someone else's job, and `passcode` that they can do the talking on it.
local function sendJob(crew: Crew, status: string, contract: Types.Contract, details: Types.ContractDetails?, only: Player?)
	for _, member in crew.members do
		local player = member.player
		if player.Parent == Players and (only == nil or only == player) then
			local mine: Types.ContractDetails = table.clone(details or {})
			mine.host = crew.host.DisplayName
			contractUpdated:FireClient(player, status, contract, mine)
		end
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
-- Joining and leaving
---------------------------------------------------------------------------------------------------

local function dropInvite(target: Player)
	if invites[target] then
		invites[target] = nil
		tell(target, { kind = "clear" })
	end
end

-- What the crew's next job together adds for all of them.
local function showTeam(crew: Crew, count: number)
	crew.team = count
	local share = Partners.teamShare(count + 1)
	crew.host:SetAttribute("TeamShare", if share > 0 and #crew.members > 0 then share else nil)
	for _, member in crew.members do
		member.player:SetAttribute("TeamShare", if share > 0 then share else nil)
	end
end

-- The host's FinishBy: the soonest an arrested member's cut runs out.
local function showOwed(crew: Crew)
	local soonest: number? = nil
	for _, member in crew.members do
		if member.owedUntil and (not soonest or member.owedUntil < soonest) then
			soonest = member.owedUntil
		end
	end
	-- (a member finishing the host's job has their own FinishBy: JobService)
	local finishing = false
	for _, member in crew.members do
		finishing = finishing or JobService.finishingFor(member.player) == crew.host
	end
	if not finishing then
		crew.host:SetAttribute("FinishBy", soonest)
	end
end

local function clearOwed(crew: Crew)
	for _, member in crew.members do
		member.owedUntil = nil
	end
	showOwed(crew)
end

-- The names on everyone (see the top).
local function showNames(crew: Crew)
	local host = crew.host
	local players = memberPlayers(crew)
	host:SetAttribute("Partner", if #players > 0 then namesOf(players) else nil)
	host:SetAttribute("PartnerId", if players[1] then players[1].UserId else nil)
	host:SetAttribute("CrewSize", if #players > 1 then #players else nil)
	for _, player in players do
		player:SetAttribute("Partner", host.DisplayName)
		player:SetAttribute("PartnerId", host.UserId)
	end
end

-- Takes `member` out of the crew. `hostText` and `memberText` say why, to each of them (nil: tell
-- the host nothing, unless they're left alone). The crew ends with its last member.
local function removeMember(crew: Crew, member: Member, reason: string, hostText: string?, memberText: string)
	if crewOf[member.player] ~= crew then
		return
	end
	local player = member.player
	-- (a job they were finishing for the host ends with it)
	if JobService.finishingFor(player) == crew.host then
		JobService.stopFinishing(player)
		crew.finishing = false
	end
	table.remove(crew.members, table.find(crew.members, member) :: number)
	crewOf[player] = nil
	player:SetAttribute("Partner", nil)
	player:SetAttribute("PartnerId", nil)
	player:SetAttribute("TeamShare", nil)
	local job = JobService.progressOf(crew.host)
	if player.Parent == Players then
		if job then
			contractUpdated:FireClient(player, "canceled", job.contract, { host = crew.host.DisplayName })
		end
		runUpdated:FireClient(player, nil)
	end
	note(player, "No longer riding along", memberText)
	showOwed(crew)
	if #crew.members == 0 then
		crewOf[crew.host] = nil
		crew.host:SetAttribute("TeamShare", nil)
		crew.host:SetAttribute("FinishBy", nil)
		note(crew.host, "On your own again", hostText or memberText)
	elseif hostText then
		note(crew.host, `{player.DisplayName} is out`, hostText)
	end
	showNames(crew)
	Analytics.event(crew.host, "PartnerSplit", crew.jobs, { reason })
end

-- Ends the crew. `hostText` and `memberText` say why.
local function disband(crew: Crew, reason: string, hostText: string, memberText: string)
	for _, member in table.clone(crew.members) do
		removeMember(crew, member, reason, if #crew.members == 1 then hostText else nil, memberText)
	end
end

local function join(host: Player, player: Player)
	local crew: Crew = crewOf[host]
		or { host = host, members = {}, trip = 0, busyAt = os.clock(), jobs = 0, team = 0, finishing = false, huntedBy = nil }
	crewOf[host] = crew
	table.insert(crew.members, { player = player, ridden = 0, owedUntil = nil })
	crewOf[player] = crew
	showNames(crew)
	showTeam(crew, crew.team)
	note(
		host,
		`{player.DisplayName} is in`,
		if #crew.members == 1
			then `You make {math.round(CFG.HostBonus * 100)}% more with them along. Keep them close.`
			else `That's {#crew.members} riding with you. Keep them close.`
	)
	for _, member in crew.members do
		if member.player ~= player then
			note(member.player, `{player.DisplayName} is in`, `They're riding with {host.DisplayName} too.`)
		end
	end
	Analytics.event(host, "PartnerJoined", #crew.members, { ProgressionService.rank(host).Id, ProgressionService.rank(player).Id })
	-- bring them up to date with the job
	local job = JobService.progressOf(host)
	if job then
		local passcode = if canStandIn(job.contract) then job.passcode else nil
		sendJob(crew, "accepted", job.contract, { passcode = passcode }, player)
		if job.loadedAt then
			sendJob(crew, "pickedUp", job.contract, { collector = job.collector, passcode = passcode }, player)
			runUpdated:FireClient(player, job.run)
		end
	end
end

-- The crew members along for the host's ride: close by, or in the host's car with `inCar`.
function PartnerService.crewAlong(host: Player, inCar: boolean?): { Player }
	local crew = crewOf[host]
	local list = {}
	if not crew or crew.host ~= host then
		return list
	end
	local car = if inCar then VehicleService.getOccupiedCar(host) else nil
	for _, member in crew.members do
		local player = member.player
		if apart(host, player) <= CFG.NearDistance and (not inCar or (car ~= nil and VehicleService.getOccupiedCar(player) == car)) then
			table.insert(list, player)
		end
	end
	return list
end

-- Everyone in the host's crew but the host (none if they're not hosting one).
function PartnerService.membersOf(host: Player): { Player }
	local crew = crewOf[host]
	return if crew and crew.host == host then memberPlayers(crew) else {}
end

-- Whose crew the player is in (themselves, if they host it), if any.
function PartnerService.hostOf(player: Player): Player?
	local crew = crewOf[player]
	return if crew then crew.host else nil
end

-- The first of the host's crew along for the ride, if any (see crewAlong).
function PartnerService.along(host: Player, inCar: boolean?): Player?
	return PartnerService.crewAlong(host, inCar)[1]
end

-- Who shares the heat when `player` shoots: the rest of the crew close by.
local function heatMates(player: Player): { Player }
	local crew = crewOf[player]
	local list = {}
	if not CFG.SharedHeat or not crew then
		return list
	end
	local everyone = memberPlayers(crew)
	table.insert(everyone, crew.host)
	for _, other in everyone do
		if other ~= player and apart(player, other) <= CFG.NearDistance then
			table.insert(list, other)
		end
	end
	return list
end

-- Why `target` can't join `host` now, or nil if they can. Checked when they're asked and again
-- when they answer.
local function whyNot(host: Player, target: Player): string?
	local name = target.DisplayName
	local job = JobService.progressOf(host)
	local crew = crewOf[host]
	if crew and crew.host ~= host then
		return "You're riding on someone else's job"
	elseif not job then
		return "Take a job first"
	elseif job.contract.starter then
		return "Do your first job on your own"
	elseif crew and #crew.members >= Partners.seats(job.contract.kind) then
		return if Partners.seats(job.contract.kind) == 1
			then `There's only room for one more on a {string.lower(JobKinds.of(job.contract.kind).Name)} job`
			else "Your crew's full"
	elseif crew and crew.finishing then
		return "Not while your crew's finishing this one"
	elseif job.loadedAt and os.clock() - job.loadedAt > CFG.JoinSeconds then
		return "It's too late to bring someone in on this run"
	elseif target == host or target.Parent ~= Players or not PlayerDataService.get(target) then
		return "They're not around"
	elseif not SettingsService.enabled(target, "partners") then
		return `{name} isn't taking invites`
	elseif JobService.isGuided(target) then
		return `{name} is still on their first job`
	elseif JobService.isOnJob(target) or crewOf[target] then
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
	local crew = crewOf[host]
	tell(target, {
		kind = "invite",
		name = host.DisplayName,
		cargo = contract.cargo or "cargo",
		place = contract.dropoffName,
		-- (an undisclosed job keeps its secret, and goods aren't priced on the card)
		pay = if contract.payout > 0 and contract.terms ~= "items"
			then Partners.pay(contract.payout, contract.kind, ProgressionService.rank(target).Id, nil, (if crew then #crew.members else 0) + 1)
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
		note(host, "Nobody new", `{problem}.`)
		return false, "You can't join them now"
	end
	-- (the wait is for people who said no: two who split up can team up again at once)
	if asked[host] then
		asked[host][target.UserId] = nil
	end
	join(host, target)
	return true, nil
end

-- The host ends the crew, or a member leaves it.
function PartnerService.leave(player: Player): boolean
	local crew = crewOf[player]
	if not crew then
		return false
	end
	if crew.host == player then
		disband(crew, "host", `You sent {namesOf(memberPlayers(crew))} off.`, `{player.DisplayName} is going on alone.`)
	else
		removeMember(crew, memberOf(crew, player) :: Member, "partner", `{player.DisplayName} got out of it. The job's still yours.`, `You left {crew.host.DisplayName}'s job.`)
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- The job
---------------------------------------------------------------------------------------------------

type Due = { player: Player, unpaid: ("away" | "ride" | "limit")?, finished: boolean }

-- The host reached the collector. Returns what settles the crew's side once the job pays, or nil
-- when they're alone. It takes what the job paid for (before bonuses, and as if nothing was
-- skimmed: that's the host's business) and whether the host is in good standing, and returns the
-- host's bonus.
local function arrive(host: Player, contract: Types.Contract): ((jobPay: number, clean: boolean) -> number)?
	local crew = crewOf[host]
	if not crew or crew.host ~= host then
		return nil
	end
	local now = workspace:GetServerTimeNow()
	local team = Partners.teamShare(crew.team + 1)
	-- who's paid: close by, or arrested and the job got there in time, or the one who finished it
	local due: { Due } = {}
	for _, member in crew.members do
		local player = member.player
		local finished = JobService.finishingFor(player) == host
		local covered = finished or (member.owedUntil ~= nil and now <= member.owedUntil)
		table.insert(due, {
			player = player,
			unpaid = Partners.unpaid(covered or apart(host, player) <= CFG.NearDistance, member.ridden, crew.trip, paidThisHour(player)),
			finished = finished,
		})
	end
	clearOwed(crew)
	crew.finishing = false
	local size = #due
	return function(jobPay: number, clean: boolean): number
		local paidCount = 0
		for _, entry in due do
			local partner = entry.player
			if partner.Parent ~= Players then
				continue
			end
			local unpaid = entry.unpaid
			local rank = ProgressionService.rank(partner).Id
			-- (a heist is split evenly: each gets what the host does)
			local paid = if unpaid then 0 elseif contract.heist then jobPay else Partners.pay(jobPay, contract.kind, rank, team, size)
			local streetRep, promoted = 0, nil
			if not unpaid then
				paidCount += 1
				paidAt[partner.UserId] = paidAt[partner.UserId] or {}
				table.insert(paidAt[partner.UserId], os.clock())
				if paid > 0 then
					EconomyService.grant(partner, "dirty", paid, "partner")
				end
				streetRep, promoted = ProgressionService.add(partner, Partners.streetRep(contract.kind, contract.tier, rank))
			end
			sendJob(crew, "delivered", contract, {
				paid = paid,
				streetRep = if streetRep > 0 then streetRep else nil,
				unpaid = unpaid,
				teamShare = if not unpaid and team > 0 then team else nil,
				finishedBy = if entry.finished then partner.DisplayName else nil,
			}, partner)
			if promoted then
				notice:FireClient(partner, "promoted", `You're a {promoted.Name} now.`)
				Analytics.event(partner, "promoted", 1, { promoted.Id })
			end
			Analytics.event(partner, "PartnerPaid", paid, { unpaid or "paid", JobKinds.of(contract.kind).Id, contract.tier or "", tostring(size) })
		end
		if paidCount > 0 then
			crew.jobs += 1
			if crewOf[host] == crew then
				showTeam(crew, crew.team + 1)
			end
		end
		return if clean and not contract.heist then Partners.hostBonus(jobPay, team, paidCount) else 0
	end
end

local function onJob(player: Player, status: string, contract: Types.Contract?, details: Types.ContractDetails?)
	if status == "accepted" or status == "delivered" or status == "failed" or status == "busted" or status == "canceled" then
		offered[player] = nil
	end
	local crew = crewOf[player]
	if not crew or crew.host ~= player or not contract then
		return
	end
	if status == "accepted" or status == "pickedUp" then
		crew.trip = 0
		for _, member in crew.members do
			member.ridden = 0
		end
		clearOwed(crew)
		crew.finishing = false
		sendJob(crew, status, contract, {
			collector = details and details.collector,
			passcode = if canStandIn(contract) then details and details.passcode else nil,
		})
	elseif status == "rerouted" then
		local job = JobService.progressOf(player)
		sendJob(crew, status, contract, {
			collector = details and details.collector,
			passcode = if job and canStandIn(contract) then job.passcode else nil,
			buyer = details and details.buyer,
			betrayed = details and details.betrayed,
		})
	elseif status == "failed" or status == "busted" or status == "canceled" then
		clearOwed(crew)
		-- (a busted host whose crew's taking over isn't done yet: see arrested)
		if status ~= "busted" or not (details and details.finishedBy) then
			crew.finishing = false
		end
		-- (dropping a job before the pickup is no harm done, nor is walking away from a sting)
		if status ~= "canceled" or (details and (details.reputation or 0) < 0) then
			showTeam(crew, 0)
		end
		sendJob(crew, status, contract, { robbedBy = details and details.robbedBy })
	end
	-- ("delivered" goes out with each member's pay: see arrive)
end

-- Whose job `who` can do the talking on: their host's, if the host is close by. Otherwise nil, and
-- what the contact has to say about it.
local function standIn(who: Player): (Player?, string?)
	local crew = crewOf[who]
	local job = crew and crew.host ~= who and JobService.progressOf(crew.host)
	if not crew or not job or not canStandIn(job.contract) or who:GetAttribute("Jailed") then
		return nil, nil
	elseif apart(crew.host, who) > CFG.NearDistance then
		return nil, `Not without {crew.host.DisplayName}. Get them over here.`
	end
	return crew.host, nil
end

-- `player` has just been arrested. Returns who takes over their job, if that's how it goes.
local function arrested(player: Player): Player?
	local crew = crewOf[player]
	if not CFG.FinishTogether or not crew then
		return nil
	end
	local host = crew.host
	local job = JobService.progressOf(host)
	if not job or not job.loadedAt or job.contract.starter or crew.finishing then
		return nil
	end
	local member = memberOf(crew, player)
	if member then
		-- (a member who hadn't earned their cut by now isn't owed one)
		if Partners.unpaid(apart(host, player) <= CFG.NearDistance, member.ridden, crew.trip, 0) then
			return nil
		end
		crew.finishing = true
		local seconds = JobService.finishSeconds(host)
		member.owedUntil = workspace:GetServerTimeNow() + seconds
		showOwed(crew)
		note(host, `{player.DisplayName} got arrested`, `Deliver within {RunRules.clock(seconds)} and they still get their cut.`)
		note(player, "It's not over yet", `{host.DisplayName} has {RunRules.clock(seconds)} to finish the job. If they make it, you're still paid.`)
		Analytics.event(host, "FinishStarted", seconds, { JobKinds.of(job.contract.kind).Id, job.contract.tier or "", "host" })
		return nil
	end
	-- the host: the nearest member who's free takes over
	local taker: Player? = nil
	local nearest = math.huge
	for _, other in crew.members do
		local distance = apart(host, other.player)
		if distance <= CFG.NearDistance and distance < nearest and not other.player:GetAttribute("Jailed") then
			taker, nearest = other.player, distance
		end
	end
	if not taker then
		return nil
	end
	crew.finishing = true
	local finisher = taker :: Player
	-- (what's left depends on the job they've just taken over, so say so once they have)
	task.defer(function()
		if JobService.finishingFor(finisher) == host then
			local left = RunRules.clock(((finisher:GetAttribute("FinishBy") :: number?) or 0) - workspace:GetServerTimeNow())
			local all = if #crew.members > 1 then "you all" else "you both"
			note(finisher, `{host.DisplayName} got arrested`, `The cargo's with you now. Deliver it within {left} and {all} get paid.`)
			note(host, `{finisher.DisplayName} has the cargo`, `If they deliver it within {left}, {all} get paid.`)
			for _, other in crew.members do
				if other.player ~= finisher then
					note(other.player, `{host.DisplayName} got arrested`, `{finisher.DisplayName} has the cargo. Help them get it there within {left}.`)
				end
			end
		else
			crew.finishing = false
		end
	end)
	return finisher
end

---------------------------------------------------------------------------------------------------
-- Keeping watch
---------------------------------------------------------------------------------------------------

-- Someone in a passenger seat of the host's car who isn't in their crew: ask the host about them,
-- once a job, one at a time.
local function askAboutRider(host: Player)
	local job = JobService.progressOf(host)
	local crew = crewOf[host]
	if not job or (crew and crew.host ~= host) then
		return
	end
	local car = VehicleService.getOccupiedCar(host)
	if not car or car:GetAttribute("OwnerUserId") ~= host.UserId then
		return
	end
	for _, seat in car:GetChildren() do
		if not seat:IsA("Seat") or (seat.Name ~= "PassengerSeat" and seat.Name ~= "RearSeat") or not seat.Occupant then
			continue
		end
		local rider = Players:GetPlayerFromCharacter((seat.Occupant :: Humanoid).Parent)
		if not rider or crewOf[rider] or whyNot(host, rider) or invites[rider] or askedLately(host, rider) then
			continue
		end
		local record = offered[host]
		if not record or record.contractId ~= job.contract.id then
			record = { contractId = job.contract.id, riders = {} }
			offered[host] = record
		end
		local riders = (record :: { contractId: string, riders: { [number]: boolean } }).riders
		if not riders[rider.UserId] then
			riders[rider.UserId] = true
			tell(host, { kind = "rider", name = rider.DisplayName, userId = rider.UserId, seconds = CFG.InviteSeconds })
			return
		end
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
	local seen: { [Crew]: boolean } = {}
	for _, crew in table.clone(crewOf) do
		if seen[crew] or crewOf[crew.host] ~= crew then
			continue
		end
		seen[crew] = true
		local host = crew.host
		local job = JobService.progressOf(host)
		local finishing = false
		for _, member in crew.members do
			finishing = finishing or JobService.finishingFor(member.player) == host
		end
		local serverNow = workspace:GetServerTimeNow()
		local owing = false
		for _, member in crew.members do
			if member.owedUntil and serverNow > member.owedUntil then
				member.owedUntil = nil
				showOwed(crew)
				note(host, "Out of time", `There's nothing in it for {member.player.DisplayName} now, but the job's still yours.`)
				note(member.player, "Out of time", `{host.DisplayName} didn't make it in time for your cut.`)
			end
			owing = owing or member.owedUntil ~= nil
		end
		if finishing or host:GetAttribute("Heist") then
			-- (a heist in the works keeps them together too)
			crew.busyAt = now
		elseif job then
			crew.busyAt = now
			-- (the trip stops counting while someone's arrested on it)
			if job.loadedAt and not owing then
				crew.trip += dt
				for _, member in crew.members do
					if apart(host, member.player) <= CFG.NearDistance then
						member.ridden += dt
					end
				end
			end
		end
		-- the crew hears when someone's after the host, and what they can do about it
		local hunter = host:GetAttribute("HuntedBy") :: string?
		if hunter ~= crew.huntedBy then
			crew.huntedBy = hunter
			local syndicate = Syndicates.get(hunter or "")
			if syndicate then
				for _, member in crew.members do
					note(
						member.player,
						`{syndicate.name} are after you`,
						if SeatShooting.seatOf(member.player) then "Get your pistol out and shoot their car." else `Help {host.DisplayName} lose them.`
					)
				end
			end
		end
		if finishing or owing then
			-- someone's been arrested and the rest are finishing the job: that comes first
			continue
		elseif host:GetAttribute("Jailed") then
			disband(crew, "jailed", "You can't run jobs from in here.", `{host.DisplayName} got locked up.`)
		elseif now - crew.busyAt > CFG.IdleSeconds then
			disband(crew, "idle", "No job for a while, so your crew moved on.", `{host.DisplayName} hasn't had a job for a while.`)
		else
			for _, member in table.clone(crew.members) do
				if member.player:GetAttribute("Jailed") then
					removeMember(crew, member, "jailed", `{member.player.DisplayName} got locked up.`, "You're no use to them in here.")
				end
			end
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
	CombatService.setHeatMate(heatMates)
	JobService.setPartners({
		-- a member can't start a job of their own in the middle of someone else's; between jobs,
		-- taking one takes them out of the crew
		refuse = function(player: Player): string?
			local crew = crewOf[player]
			if not crew then
				return nil
			elseif crew.host:GetAttribute("Heist") then
				return "Not with a heist on"
			end
			local member = memberOf(crew, player)
			if member then
				if JobService.isOnJob(crew.host) then
					return `You're on {crew.host.DisplayName}'s job. Leave it first`
				end
				removeMember(crew, member, "own job", `{player.DisplayName} took a job of their own.`, `You're working for yourself again.`)
				return nil
			end
			for _, other in crew.members do
				if JobService.finishingFor(other.player) == player then
					return `{other.player.DisplayName} is finishing your last one`
				end
			end
			return nil
		end,
		cancel = function(player: Player): boolean
			local crew = crewOf[player]
			return crew ~= nil and crew.host ~= player and PartnerService.leave(player)
		end,
		arrive = arrive,
		standIn = standIn,
		arrested = arrested,
		run = function(host: Player, run: Types.RunView?)
			local crew = crewOf[host]
			if crew and crew.host == host then
				for _, member in crew.members do
					if member.player.Parent == Players then
						runUpdated:FireClient(member.player, run)
					end
				end
			end
		end,
	})
	Remotes.func("InvitePartner").OnServerInvoke = PartnerService.invite
	Remotes.func("AnswerInvite").OnServerInvoke = PartnerService.answer
	Remotes.func("LeavePartner").OnServerInvoke = PartnerService.leave
	PlayerDataService.onLeft(function(player)
		local crew = crewOf[player]
		if crew then
			if crew.host == player then
				disband(crew, "left", `{player.DisplayName} left the game.`, `{player.DisplayName} left the game.`)
			else
				removeMember(crew, memberOf(crew, player) :: Member, "left", `{player.DisplayName} left the game.`, `{player.DisplayName} left the game.`)
			end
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

-- The player's crew, read the way the two-player tests do: `partner` and `ridden` are the first
-- member's, `finishBy` whoever's owed (setting it moves their time), and anything else is the
-- crew's own. The same view each time, while the crew lasts.
local views: { [Crew]: any } = setmetatable({}, { __mode = "k" }) :: any
function PartnerService.debugPair(player: Player): any
	local crew = crewOf[player]
	if not crew then
		return nil
	end
	local c = crew :: Crew
	views[c] = views[c]
		or setmetatable({}, {
			__index = function(_, key)
				local first = c.members[1]
				if key == "partner" then
					return first and first.player
				elseif key == "ridden" then
					return if first then first.ridden else 0
				elseif key == "finishBy" then
					for _, member in c.members do
						if member.owedUntil then
							return member.owedUntil
						end
					end
					return nil
				end
				return (c :: any)[key]
			end,
			__newindex = function(_, key, value)
				if key == "finishBy" then
					for _, member in c.members do
						if member.owedUntil then
							member.owedUntil = value
						end
					end
				else
					(c :: any)[key] = value
				end
			end,
		})
	return views[c]
end

function PartnerService.debugCrew(player: Player): Crew?
	return crewOf[player]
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
