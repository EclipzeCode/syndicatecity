--!strict
-- Heists (Config.Heist; rules in Jobs/Heists, the set in Heists/DocksSite). Now and then a crew's
-- host who holds the rank gets a call: a syndicate wants a container off the freighter at the docks.
-- Saying no, or nothing, costs nothing. One heist runs at a time on a server.
--
--   scout    the crew heads for the docks. Once one of them has looked around (ScoutDistance for
--            ScoutSeconds) the guards, the cameras and the fuse box show on everyone's map.
--            Meanwhile they plan (Config.Heist.Plan): the host picks the getaway, the way out and
--            any paid help, and each rider a role. It's set, and the help paid for, as the clock starts.
--   take     one of them talks to the gate guard (cover while they stay with him) or cuts the
--            floodlights (cover for a while, and some heat), and the others carry crates from the
--            container to the host's van against the clock. A guard without cover, or a camera,
--            that sees a crate go by sets off the alarm: the police are called, and nothing more can
--            be taken.
--   getaway  the host's van leaves the docks with at least one crate: from here it's an ordinary
--            delivery to a buyer far off (JobService.startHeist), with the police keener than ever
--            (heat, more cars after them, a cargo they notice). The crew splits the pay evenly
--            (PartnerService). Arrested with the goods: much more evidence than usual.
--
-- The Heist attribute on the host says one's in the works (PartnerService keeps the crew together
-- meanwhile); HeistHot on the crew sends more police cars after them (PoliceService).
--
-- HeistRole on each of them says what they do ("driver" | "muscle" | "lookout" | "talker");
-- HeistSight puts the police on their map (MarketService's scanner feed).
--
-- Remotes: AnswerHeist (accept) -> (ok, err?); PlanHeist (action, value) -> (ok, err?); HeistUpdate -> client: a HeistUpdate (Types)

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local EconomyService = require(script.Parent.EconomyService)
local DocksSite = require(script.Parent.Parent.Heists.DocksSite)
local Heists = require(script.Parent.Parent.Jobs.Heists)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local EvidenceService = require(script.Parent.EvidenceService)
local HeatService = require(script.Parent.HeatService)
local InterrogationService = require(script.Parent.InterrogationService)
local JobService = require(script.Parent.JobService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local ProgressionService = require(script.Parent.ProgressionService)
local VehicleService = require(script.Parent.VehicleService)

local CFG = Config.Heist
local DOCKS = CFG.Docks
local PLAN = CFG.Plan
local ROLES = CFG.Roles
local TICK = 0.2
local CALL_CHECK = 5
-- the set stays up this long after the van's left (or it all went wrong), then goes
local TEARDOWN_SECONDS = 30

type Plan = {
	vehicle: "van" | "car",
	route: "straight" | "back",
	cop: boolean,
	lookout: boolean,
	locked: boolean,
	-- role -> who has it
	roles: { [string]: Player },
}

type Heist = {
	host: Player,
	syndicateId: string,
	-- how many split the pay, fixed when they said yes
	crewSize: number,
	stage: "scout" | "take" | "getaway",
	site: DocksSite.Site,
	scoutSeconds: number,
	scouted: boolean,
	-- server time the clock runs out (nil: not started), and whether it has
	clockEndsAt: number?,
	closed: boolean,
	cover: ("talk" | "distract")?,
	talker: Player?,
	distractUntil: number?,
	-- who's carrying a crate, and the crate on them
	carriers: { [Player]: BasePart },
	taken: number,
	loaded: number,
	van: Model?,
	alarm: boolean,
	-- os.clock() it's called off by if the goods haven't left by then
	deadline: number,
	-- where the goods are going, settled from the start so the way there can be planned
	buyer: string?,
	plan: Plan,
	-- the back roads' point, if this buyer has one, and whether the goods have been past it
	via: Vector3?,
	viaDone: boolean,
	-- os.clock() the bent cop has to stop looking away, once they've started
	copUntil: number?,
	spikes: number,
}

local HeistService = {}

local active: Heist? = nil
-- calls waiting for an answer, by host
local calls: { [Player]: { syndicateId: string, expires: number } } = {}
-- os.clock() each player can next be called (after some play)
local due: { [Player]: number } = {}
local rng = Random.new()
local minCrew = CFG.MinCrew
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.IgnoreWater = true

local heistUpdate = Remotes.event("HeistUpdate")

local function tell(player: Player, update: Types.HeistUpdate)
	if player.Parent == Players then
		heistUpdate:FireClient(player, update)
	end
end

-- The host and everyone riding with them.
local function crewOf(host: Player): { Player }
	local list = { host }
	for _, member in PartnerService.membersOf(host) do
		table.insert(list, member)
	end
	return list
end

local function tellCrew(heist: Heist, update: Types.HeistUpdate)
	for _, player in crewOf(heist.host) do
		tell(player, update)
	end
end

local function note(heist: Heist, title: string, text: string)
	tellCrew(heist, { kind = "note", title = title, text = text })
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function inCrew(heist: Heist, player: Player): boolean
	return player == heist.host or PartnerService.hostOf(player) == heist.host
end

-- What the crew's map and tracker show.
local function marksOf(heist: Heist): { Types.HeistMark }
	local marks: { Types.HeistMark } = { { position = DOCKS.Container, kind = "site", label = "The container" } }
	if not heist.scouted then
		return marks
	end
	for _, guard in heist.site.guards do
		table.insert(marks, { position = guard.ground.Position, kind = "guard", label = "Guard" })
	end
	table.insert(marks, { position = DOCKS.GatePost, kind = "guard", label = "Gate guard" })
	for _, head in heist.site.cameras do
		if head.Parent and head:GetAttribute("Broken") ~= true then
			table.insert(marks, { position = head:GetPivot().Position, kind = "camera", label = "Camera" })
		end
	end
	table.insert(marks, { position = DOCKS.FuseBox, kind = "fuse", label = "Fuse box" })
	return marks
end

local function planOf(heist: Heist): Types.HeistPlan
	local plan = heist.plan
	local names: { [string]: string } = { driver = heist.host.DisplayName }
	for role, player in plan.roles do
		names[role] = player.DisplayName
	end
	return {
		vehicle = plan.vehicle,
		route = plan.route,
		cop = plan.cop,
		lookout = plan.lookout,
		locked = plan.locked,
		carAllowed = heist.crewSize <= PLAN.CarCrew,
		via = heist.via,
		roles = names,
		spikes = heist.spikes,
	}
end

local function stateOf(heist: Heist): Types.HeistUpdate
	local syndicate = Syndicates.get(heist.syndicateId)
	return {
		kind = "state",
		syndicate = if syndicate then syndicate.name else nil,
		stage = heist.stage,
		site = DOCKS.Container,
		scouted = heist.scouted,
		marks = marksOf(heist),
		plan = planOf(heist),
		crates = Heists.capacity(heist.plan.vehicle),
		loaded = heist.loaded,
		clockEndsAt = if heist.closed then nil else heist.clockEndsAt,
		cover = heist.cover,
		alarm = heist.alarm or nil,
		buyer = heist.buyer,
		pay = Heists.share(Heists.capacity(heist.plan.vehicle), heist.crewSize),
	}
end

local function broadcast(heist: Heist)
	heist.site.model:SetAttribute("Scouted", heist.scouted)
	heist.site.model:SetAttribute("HostId", heist.host.UserId)
	tellCrew(heist, stateOf(heist))
end

---------------------------------------------------------------------------------------------------
-- Carrying crates
---------------------------------------------------------------------------------------------------

local function setCarrying(player: Player, crate: BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local old = character and character:FindFirstChild("HeistCrate")
	if old then
		old:Destroy()
	end
	player:SetAttribute("CarryingCrate", if crate then true else nil)
	if humanoid then
		humanoid.WalkSpeed = if crate then (if player:GetAttribute("HeistRole") == "muscle" then ROLES.MuscleSpeed else CFG.CarrySpeed) else Config.Movement.WalkSpeed
	end
	if not crate or not character then
		return
	end
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not torso then
		return
	end
	local held = crate:Clone()
	held.Name = "HeistCrate"
	held.Anchored = false
	held.CanCollide = false
	held.CanQuery = false
	held.CanTouch = false
	held.Massless = true
	held.Size = Vector3.new(2.2, 2, 2.2)
	held.CFrame = torso.CFrame * CFrame.new(0, -0.3, -torso.Size.Z / 2 - 1.2)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = held
	weld.Parent = held
	held.Parent = character
end

local function drop(heist: Heist, player: Player)
	if heist.carriers[player] then
		heist.carriers[player] = nil
		setCarrying(player, nil)
	end
end

-- The host's getaway, if it's out: the van, or their car if that's the plan.
local function vanOf(heist: Heist): Model?
	local car = VehicleService.getPlayerCar(heist.host)
	local kind = car and car:GetAttribute("VehicleType")
	return if car and (kind == "Van") == (heist.plan.vehicle == "van") then car else nil
end

-- "van" or "car", for the crew's news.
local function rideName(heist: Heist): string
	return heist.plan.vehicle
end

---------------------------------------------------------------------------------------------------
-- Starting and ending
---------------------------------------------------------------------------------------------------

-- (everyone, not just the crew as it is now: someone may have left it on the way)
local function clearHot(heist: Heist)
	for _, player in Players:GetPlayers() do
		player:SetAttribute("HeistHot", nil)
		player:SetAttribute("HeistRole", nil)
		player:SetAttribute("HeistSight", nil)
	end
	heist.host:SetAttribute("HeistHot", nil)
end

-- Whether the goods are still on their way: with the host, or someone finishing for them.
local function stillMoving(heist: Heist): boolean
	if heist.host.Parent ~= Players then
		return false
	elseif JobService.isOnJob(heist.host) then
		return true
	end
	for _, player in Players:GetPlayers() do
		if JobService.finishingFor(player) == heist.host then
			return true
		end
	end
	return false
end

-- Ends it. `title` and `text` say how, to the crew.
local function finish(heist: Heist, outcome: string, title: string, text: string)
	if active ~= heist then
		return
	end
	active = nil
	for player in table.clone(heist.carriers) do
		drop(heist, player)
	end
	tellCrew(heist, { kind = "over", title = title, text = text })
	clearHot(heist)
	heist.host:SetAttribute("Heist", nil)
	due[heist.host] = os.clock() + Heists.nextCall(rng:NextNumber())
	-- (after a getaway the set's already coming down: see getaway)
	if heist.stage ~= "getaway" then
		local site = heist.site
		task.delay(1, function()
			DocksSite.destroy(site)
		end)
	end
	Analytics.event(heist.host, "HeistOver", heist.loaded, { outcome, tostring(heist.crewSize), if heist.alarm then "alarm" else "quiet" })
end

-- Everywhere the goods could go.
local function dropoffPoints(): { [string]: Vector3 }
	local points: { [string]: Vector3 } = {}
	for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
		if part:IsA("BasePart") and part:GetAttribute("Kind") == nil then
			points[part.Name] = part.Position
		end
	end
	return points
end

-- A point on the road that makes for a fair way round to `to`, from a few picked at random; nil if
-- none of them do.
local function backRoads(to: Vector3): Vector3?
	if #RoadGraph.ids == 0 then
		return nil
	end
	local from = DOCKS.Container
	local direct = RoadGraph.routeLength(from, to)
	local best: Vector3?, bestScore = nil, math.huge
	for _ = 1, 20 do
		local point = RoadGraph.nodes[RoadGraph.ids[rng:NextInteger(1, #RoadGraph.ids)]].position
		if (point - from).Magnitude > 400 and (point - to).Magnitude > 400 then
			local score = Heists.detour(direct, RoadGraph.routeLength(from, point) + RoadGraph.routeLength(point, to))
			if score and score < bestScore then
				best, bestScore = point, score
			end
		end
	end
	return best
end

-- Tells each of them what they do, for the client and the services that ask.
local function showRoles(heist: Heist)
	for _, player in crewOf(heist.host) do
		player:SetAttribute("HeistRole", if player == heist.host then "driver" else nil)
	end
	for role, player in heist.plan.roles do
		player:SetAttribute("HeistRole", role)
	end
end

local function start(host: Player, syndicateId: string)
	local site = DocksSite.build(workspace)
	local points = dropoffPoints()
	local buyer = Heists.buyer(points, DOCKS.Container, rng:NextNumber())
	-- everyone starts with something to do; they can swap
	local roles: { [string]: Player } = {}
	for i, member in PartnerService.membersOf(host) do
		if Heists.Roles[i] then
			roles[Heists.Roles[i]] = member
		end
	end
	local heist: Heist = {
		host = host,
		syndicateId = syndicateId,
		crewSize = #crewOf(host),
		stage = "scout",
		site = site,
		scoutSeconds = 0,
		scouted = false,
		clockEndsAt = nil,
		closed = false,
		cover = nil,
		talker = nil,
		distractUntil = nil,
		carriers = {},
		taken = 0,
		loaded = 0,
		van = nil,
		alarm = false,
		deadline = os.clock() + CFG.TimeLimit,
		buyer = buyer,
		plan = { vehicle = "van", route = "straight", cop = false, lookout = false, locked = false, roles = roles },
		via = if buyer then backRoads(points[buyer]) else nil,
		viaDone = false,
		copUntil = nil,
		spikes = ROLES.Spikes,
	}
	active = heist
	host:SetAttribute("Heist", true)
	showRoles(heist)
	local syndicate = Syndicates.get(syndicateId)
	note(heist, "The docks job is on", `{if syndicate then syndicate.name else "Someone"} wants the container off the Saltline Star. Make a plan, and look around before you touch anything.`)
	broadcast(heist)
	Analytics.event(host, "HeistStarted", heist.crewSize, { syndicateId })
end

-- `host` is called about a heist.
local function call(host: Player)
	local syndicateId = CFG.Callers[rng:NextInteger(1, #CFG.Callers)]
	local syndicate = Syndicates.get(syndicateId)
	calls[host] = { syndicateId = syndicateId, expires = os.clock() + CFG.AnswerSeconds }
	tell(host, {
		kind = "call",
		syndicate = if syndicate then syndicate.name else nil,
		pay = Heists.share(CFG.Crates, #crewOf(host)),
		seconds = CFG.AnswerSeconds,
	})
	Analytics.event(host, "HeistCalled", #crewOf(host), { syndicateId })
end

-- Why `host` can't be called (or start one) right now, if they can't.
local function whyNot(host: Player): string?
	local crewHost = PartnerService.hostOf(host)
	local size = if crewHost == host then #crewOf(host) else 1
	-- (riding in someone else's crew counts as busy)
	local busy = active ~= nil
		or JobService.isOnJob(host)
		or host:GetAttribute("Jailed") == true
		or InterrogationService.isInterrogating(host)
		or HeatService.isWanted(host)
		or (crewHost ~= nil and crewHost ~= host)
	if size < minCrew then
		return "crew"
	end
	-- (minCrew is lower only in the tests)
	return Heists.whyNot(ProgressionService.rank(host).Id, math.max(size, CFG.MinCrew), busy)
end

-- The host's answer to a call.
function HeistService.answer(host: Player, accept: unknown): (boolean, string?)
	local pending = calls[host]
	if typeof(accept) ~= "boolean" or not pending then
		return false, "That call's over"
	end
	calls[host] = nil
	tell(host, { kind = "clear" })
	if not accept then
		due[host] = os.clock() + Heists.nextCall(rng:NextNumber())
		Analytics.event(host, "HeistDeclined", 1, { pending.syndicateId })
		return true, nil
	end
	local problem = whyNot(host)
	if problem then
		due[host] = os.clock() + Heists.nextCall(rng:NextNumber())
		return false, if problem == "crew" then "You need your crew with you" else "Not right now"
	end
	start(host, pending.syndicateId)
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- The take
---------------------------------------------------------------------------------------------------

local function near(player: Player, position: Vector3, reach: number): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - position).Magnitude <= reach
end

-- The plan's set: whatever help is on it is paid for now.
local function lockPlan(heist: Heist)
	local plan = heist.plan
	if plan.locked then
		return
	end
	plan.locked = true
	if plan.cop and not EconomyService.spend(heist.host, "dirty", PLAN.CopPrice, "heist") then
		plan.cop = false
		note(heist, "No bent cop", "There wasn't the cash to pay them.")
	end
	if plan.lookout and not EconomyService.spend(heist.host, "dirty", PLAN.LookoutPrice, "heist") then
		plan.lookout = false
		note(heist, "No hired lookout", "There wasn't the cash to pay them.")
	end
	for _, player in crewOf(heist.host) do
		player:SetAttribute("HeistSight", if plan.lookout or plan.roles.lookout == player then true else nil)
	end
	Analytics.event(heist.host, "HeistPlanned", Heists.helpPrice(plan.cop, plan.lookout), { plan.vehicle, plan.route, `{if plan.cop then "cop" else ""}{if plan.lookout then "lookout" else ""}` })
end

-- The bent cop starts looking the other way, the first time it's needed.
local function lookAway(heist: Heist)
	if heist.plan.cop and not heist.copUntil then
		heist.copUntil = os.clock() + PLAN.CopSeconds
		note(heist, "Your cop's looking away", `No new police cars for {PLAN.CopSeconds} seconds.`)
	end
end

-- The heist's plan, from the crew's phones: what the host decides, and each rider's own role.
local function planned(player: Player, action: unknown, value: unknown): (boolean, string?)
	local heist = active
	if not heist or not inCrew(heist, player) then
		return false, "This isn't your job"
	elseif heist.plan.locked or heist.stage == "getaway" then
		return false, "It's too late to change the plan"
	end
	local plan = heist.plan
	if action == "role" then
		if player == heist.host then
			return false, "You're driving"
		elseif typeof(value) ~= "string" or not table.find(Heists.Roles, value) then
			return false, "Not right now"
		end
		Heists.assign(plan.roles, player, value)
		showRoles(heist)
	elseif player ~= heist.host then
		return false, "That's up to the driver"
	elseif action == "vehicle" and (value == "van" or value == "car") then
		if value == "car" and heist.crewSize > PLAN.CarCrew then
			return false, "You won't all fit in a car"
		end
		plan.vehicle = value :: any
	elseif action == "route" and (value == "straight" or value == "back") then
		if value == "back" and not heist.via then
			return false, "There's no way round to this buyer"
		end
		plan.route = value :: any
	elseif action == "help" and (value == "cop" or value == "lookout") then
		local cop = if value == "cop" then not plan.cop else plan.cop
		local lookout = if value == "lookout" then not plan.lookout else plan.lookout
		local price = Heists.helpPrice(cop, lookout)
		if price > Heists.helpPrice(plan.cop, plan.lookout) and EconomyService.balance(player, "dirty") < price then
			return false, "You haven't got the dirty cash"
		end
		plan.cop, plan.lookout = cop, lookout
	else
		return false, "Not right now"
	end
	broadcast(heist)
	return true, nil
end

-- The Muscle throws spikes from the getaway: the nearest police car behind it stops.
local function throwSpikes(player: Player): (boolean, string?)
	local heist = active
	if not heist or heist.plan.roles.muscle ~= player or heist.stage ~= "getaway" then
		return false, "Not right now"
	elseif heist.spikes <= 0 then
		return false, "You're out of spikes"
	end
	local car = VehicleService.getOccupiedCar(player)
	if not car or car ~= vanOf(heist) then
		return false, "Get in first"
	end
	local stopped = PoliceService.spike(crewOf(heist.host), car:GetPivot().Position, ROLES.SpikeReach)
	if not stopped then
		return false, "No one's close enough"
	end
	heist.spikes -= 1
	note(heist, `{player.DisplayName} threw spikes`, "That's one police car out of it.")
	broadcast(heist)
	return true, nil
end

function HeistService.plan(player: Player, action: unknown, value: unknown): (boolean, string?)
	if action == "spikes" then
		return throwSpikes(player)
	end
	return planned(player, action, value)
end

local function startClock(heist: Heist)
	lockPlan(heist)
	if not heist.clockEndsAt then
		heist.clockEndsAt = workspace:GetServerTimeNow() + CFG.ClockSeconds
	end
end

-- Why `player` can't do something at the docks right now (nil: they can).
local function cantAct(heist: Heist?, player: Player): string?
	if not heist or not inCrew(heist, player) then
		return "This isn't your job"
	elseif heist.stage ~= "take" or not heist.scouted then
		return "Look around first"
	elseif heist.closed then
		return "It's too late for that"
	elseif not rootOf(player) then
		return "Not right now"
	end
	return nil
end

-- `player` lifts a crate at the container. `anywhere`: tests only, from wherever they stand.
local function take(player: Player, anywhere: boolean?): (boolean, string?)
	local heist = active
	local problem = cantAct(heist, player)
	if problem then
		return false, problem
	end
	local h = heist :: Heist
	if h.carriers[player] then
		return false, "Your hands are full"
	elseif h.taken >= Heists.capacity(h.plan.vehicle) then
		return false, if h.plan.vehicle == "car" then "That's all the car takes" else "The container's empty"
	elseif not anywhere and not near(player, h.site.doorway.Position, 12) then
		return false, "Get closer"
	end
	local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.SeatPart then
		return false, "Get out first"
	end
	h.taken += 1
	-- (the stack goes down from the front)
	local crate = h.site.crates[CFG.Crates - h.taken + 1]
	h.carriers[player] = crate
	setCarrying(player, crate)
	crate.Transparency = 1
	crate.CanCollide = false
	startClock(h)
	broadcast(h)
	return true, nil
end

-- How far the talker can be from the gate guard.
local function talkReach(player: Player): number
	return if player:GetAttribute("HeistRole") == "talker" then ROLES.TalkerReach else CFG.TalkReach
end

local function talk(player: Player, anywhere: boolean?): (boolean, string?)
	local heist = active
	local problem = cantAct(heist, player)
	if problem then
		return false, problem
	end
	local h = heist :: Heist
	if h.carriers[player] then
		return false, "Put the crate down first"
	elseif not anywhere and not near(player, DOCKS.GatePost, CFG.TalkReach) then
		return false, "Get closer"
	end
	h.cover, h.talker, h.distractUntil = "talk", player, nil
	DocksSite.setLights(h.site, true)
	startClock(h)
	note(h, `{player.DisplayName} is talking to the guard`, "Keep it quiet. The guards are looking the other way while they're there.")
	broadcast(h)
	return true, nil
end

local function cutLights(player: Player, anywhere: boolean?): (boolean, string?)
	local heist = active
	local problem = cantAct(heist, player)
	if problem then
		return false, problem
	end
	local h = heist :: Heist
	if not anywhere and not near(player, DOCKS.FuseBox, 12) then
		return false, "Get closer"
	elseif h.distractUntil then
		return false, "They're already out"
	end
	h.cover, h.talker = "distract", nil
	h.distractUntil = os.clock() + CFG.DistractSeconds
	DocksSite.setLights(h.site, false)
	HeatService.add(player, CFG.DistractHeat)
	startClock(h)
	note(h, "The floodlights are out", `The guards are off to see why. You've got {CFG.DistractSeconds} seconds.`)
	broadcast(h)
	return true, nil
end

-- Someone saw a crate go by: the police are on their way, and that's the end of taking any more.
local function alarm(heist: Heist, by: string)
	if heist.alarm then
		return
	end
	heist.alarm = true
	heist.closed = true
	for _, player in crewOf(heist.host) do
		if near(player, DOCKS.Container, CFG.AlarmReach) then
			HeatService.raiseTo(player, Heists.heat(true))
			player:SetAttribute("HeistHot", true)
		end
	end
	lookAway(heist)
	note(heist, "The alarm's gone up", `A {by} saw you. The police are coming: get what you've got out of here.`)
	broadcast(heist)
	Analytics.event(heist.host, "HeistAlarm", heist.loaded, { by })
end

local function seen(heist: Heist, position: Vector3, ignore: { Instance }): string?
	local covered = heist.cover ~= nil
	-- (nor the cameras themselves, which look out from inside their housings)
	local skip = table.clone(ignore)
	for _, head in heist.site.cameras do
		table.insert(skip, head)
	end
	local function clear(from: Vector3): boolean
		sightParams.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(from, position - from, sightParams)
		return hit == nil or (hit.Position - position).Magnitude < 3
	end
	for _, guard in heist.site.guards do
		local eye = DocksSite.eye(guard)
		if Heists.guardSees(eye, position, covered) and clear(eye.Position) then
			return "guard"
		end
	end
	for _, head in heist.site.cameras do
		local eye = head:GetPivot()
		if head.Parent and Heists.cameraSees(eye, position, head:GetAttribute("Broken") ~= true) and clear(eye.Position) then
			return "camera"
		end
	end
	return nil
end

-- The van's away with the goods: from here it's a delivery.
local function getaway(heist: Heist, van: Model)
	local dropoffs = dropoffPoints()
	local buyer = heist.buyer
	local syndicate = Syndicates.get(heist.syndicateId)
	if not buyer or not dropoffs[buyer] or not syndicate then
		return
	end
	local kind = rideName(heist)
	local seconds = math.floor(RoadGraph.routeTime(van:GetPivot().Position, dropoffs[buyer], Config.Jobs.RouteSpeeds) + 0.5)
	local contract: Types.Contract = {
		id = HttpService:GenerateGUID(false),
		syndicate = syndicate.name,
		syndicateId = syndicate.id,
		syndicateColor = syndicate.color,
		pickupName = "the docks",
		dropoffName = buyer,
		payout = Heists.share(heist.loaded, heist.crewSize, not heist.alarm),
		terms = "disclosed",
		tier = "High-value",
		cargo = "Container goods",
		risk = CFG.Risk,
		routeSeconds = seconds,
		units = heist.loaded,
		kind = kind,
		rank = CFG.Rank,
		targetSeconds = RunRules.targetSeconds(kind, seconds),
		heist = true,
	}
	if not JobService.startHeist(heist.host, contract, van) then
		return
	end
	heist.stage = "getaway"
	heist.closed = true
	for player in table.clone(heist.carriers) do
		drop(heist, player)
	end
	for _, player in crewOf(heist.host) do
		player:SetAttribute("HeistHot", true)
		if near(player, van:GetPivot().Position, 40) then
			HeatService.raiseTo(player, math.max(HeatService.getHeat(player), Heists.heat(heist.alarm)))
		end
	end
	lookAway(heist)
	note(heist, "You're out with the goods", `{heist.loaded} crate{if heist.loaded == 1 then "" else "s"} for the buyer at {buyer}{if heist.alarm then "" else ", who's paying extra for no alarm"}. The police are looking for that {kind}.`)
	broadcast(heist)
	Analytics.event(heist.host, "HeistGetaway", heist.loaded, { if heist.alarm then "alarm" else "quiet", JobKinds.of(kind).Id })
	-- the set comes down once they're gone (the job ends the heist: onJob)
	local site = heist.site
	task.delay(TEARDOWN_SECONDS, function()
		DocksSite.destroy(site)
	end)
end

---------------------------------------------------------------------------------------------------
-- Keeping watch
---------------------------------------------------------------------------------------------------

-- The back roads: once the goods are past the point, the police have lost the trail.
local function checkBackRoads(heist: Heist)
	local van = vanOf(heist)
	if heist.plan.route ~= "back" or heist.viaDone or not heist.via or not van then
		return
	end
	local offset = van:GetPivot().Position - heist.via
	if Vector2.new(offset.X, offset.Z).Magnitude > PLAN.BackReach then
		return
	end
	heist.viaDone = true
	for _, player in crewOf(heist.host) do
		if near(player, van:GetPivot().Position, 40) then
			player:SetAttribute("HeistHot", nil)
			HeatService.add(player, -PLAN.BackHeat)
		end
	end
	note(heist, "They've lost the trail", "The extra police are looking the wrong way. On to the buyer.")
	broadcast(heist)
end

local function update(heist: Heist, dt: number)
	local host = heist.host
	-- a rider who's gone leaves their role
	for role, player in table.clone(heist.plan.roles) do
		if player.Parent ~= Players or not inCrew(heist, player) then
			heist.plan.roles[role] = nil
			player:SetAttribute("HeistRole", nil)
			player:SetAttribute("HeistSight", nil)
			player:SetAttribute("HeistHot", nil)
		end
	end
	if heist.copUntil and os.clock() > heist.copUntil and heist.plan.cop then
		heist.plan.cop = false
		note(heist, "Your cop's back on the air", "The police can call for more cars again.")
	end
	if heist.stage == "getaway" then
		-- (onJob ends it as the host's job does; this is for the host leaving, or a crewmate finishing)
		if not stillMoving(heist) then
			finish(heist, "ended", "The docks job's over", "Lie low for a bit.")
		else
			checkBackRoads(heist)
		end
		return
	end
	if host.Parent ~= Players then
		finish(heist, "left", "The docks job is off", `{host.DisplayName} left.`)
		return
	elseif PartnerService.hostOf(host) ~= host and minCrew >= CFG.MinCrew then
		finish(heist, "crew", "The docks job is off", "The crew broke up.")
		return
	elseif host:GetAttribute("Jailed") then
		finish(heist, "jailed", "The docks job is off", `{host.DisplayName} got locked up.`)
		return
	elseif os.clock() > heist.deadline then
		finish(heist, "late", "The docks job is off", "Too slow. The buyer's moved on.")
		return
	end
	local crew = crewOf(host)

	-- looking around
	if not heist.scouted then
		local close = false
		for _, player in crew do
			close = close or near(player, DOCKS.Container, CFG.ScoutDistance)
		end
		heist.scoutSeconds = if close then heist.scoutSeconds + dt else 0
		if heist.scoutSeconds >= CFG.ScoutSeconds then
			heist.scouted = true
			heist.stage = "take"
			note(heist, "You've had a look", "Two guards, two cameras, the gate and a fuse box for the lights: they're on your map. Keep the crates out of sight.")
			broadcast(heist)
		end
	end

	-- cover
	if heist.cover == "talk" and (not heist.talker or not near(heist.talker, DOCKS.GatePost, talkReach(heist.talker))) then
		heist.cover, heist.talker = nil, nil
		note(heist, "The guard's done talking", "The guards can see again.")
		broadcast(heist)
	elseif heist.cover == "distract" and heist.distractUntil and os.clock() > heist.distractUntil then
		heist.cover, heist.distractUntil = nil, nil
		DocksSite.setLights(heist.site, true)
		note(heist, "The lights are back", "The guards can see again.")
		broadcast(heist)
	end

	-- the guards: on their beats, or busy with the cover
	for _, guard in heist.site.guards do
		if heist.cover == "distract" then
			DocksSite.step(guard, dt, DOCKS.FuseBox + (guard.beat[1] - DOCKS.FuseBox).Unit * 6, DOCKS.FuseBox)
		elseif heist.cover == "talk" then
			DocksSite.step(guard, dt, guard.ground.Position, DOCKS.GatePost)
		else
			DocksSite.step(guard, dt)
		end
	end

	-- the clock
	local now = workspace:GetServerTimeNow()
	if heist.clockEndsAt and not heist.closed and now >= heist.clockEndsAt then
		heist.closed = true
		note(heist, "Time's up", "The shift's changing. Get what you've got into the van and go.")
		broadcast(heist)
	end

	-- crates on the move: seen, dropped or loaded
	local van = vanOf(heist)
	heist.van = van
	for player, _ in table.clone(heist.carriers) do
		local root = rootOf(player)
		if not root or player.Parent ~= Players or not inCrew(heist, player) then
			drop(heist, player)
			continue
		end
		local by = seen(heist, root.Position, { player.Character :: Model, heist.site.model })
		if by then
			alarm(heist, by)
		end
		local slot = van and van:FindFirstChild("CargoCrate") :: BasePart?
		if van and slot and (slot.Position - root.Position).Magnitude <= CFG.LoadReach then
			drop(heist, player)
			heist.loaded += 1
			van:SetAttribute("HeistCrates", heist.loaded)
			slot.Transparency = 0
			broadcast(heist)
		end
	end

	-- out of the docks with the goods
	if van and heist.loaded > 0 and VehicleService.getDriver(van) == host then
		local away = Vector2.new(van:GetPivot().Position.X - DOCKS.Container.X, van:GetPivot().Position.Z - DOCKS.Container.Z).Magnitude
		if away >= CFG.ExitDistance then
			getaway(heist, van)
			return
		end
	end
	if heist.closed and heist.loaded == 0 and next(heist.carriers) == nil then
		finish(heist, "empty", "Nothing came off the docks", "Maybe next time.")
	end
end

-- The getaway's job, as it goes.
local function onJob(player: Player, status: string, contract: Types.Contract?, details: Types.ContractDetails?)
	local heist = active
	if not heist or heist.stage ~= "getaway" or player ~= heist.host or not contract or not contract.heist then
		if contract and contract.heist and status == "busted" then
			EvidenceService.record(player, "heist", CFG.CaughtEvidence)
		end
		return
	end
	if status == "busted" then
		EvidenceService.record(player, "heist", CFG.CaughtEvidence)
		-- (someone else in the crew may be finishing it: JobService.bust)
		if details and details.finishedBy then
			return
		end
		finish(heist, "busted", "The goods are gone", "The police have the van's load.")
	elseif status == "delivered" then
		finish(heist, "getaway", "The docks job's done", "Clean work. Lie low for a bit.")
	elseif status == "failed" or status == "canceled" then
		finish(heist, "failed", "The goods are gone", "The docks job came to nothing.")
	end
end

local function checkCalls()
	local now = os.clock()
	for host, pending in table.clone(calls) do
		if now > pending.expires or host.Parent ~= Players then
			calls[host] = nil
			tell(host, { kind = "clear" })
			due[host] = now + Heists.nextCall(rng:NextNumber())
		end
	end
	for _, player in Players:GetPlayers() do
		if not due[player] then
			due[player] = now + Heists.nextCall(rng:NextNumber())
		elseif now >= due[player] and not calls[player] and not whyNot(player) then
			call(player)
		end
	end
end

function HeistService.init()
	JobService.onStatus(onJob)
	PoliceService.setPursuitBoost(function(player)
		local heist = active
		if heist and heist.copUntil and os.clock() < heist.copUntil and inCrew(heist, player) then
			return -math.huge
		end
		return if player:GetAttribute("HeistHot") and heist and heist.plan.vehicle ~= "car" then CFG.ExtraPursuers else 0
	end)
	Remotes.func("PlanHeist").OnServerInvoke = HeistService.plan
	Remotes.func("AnswerHeist").OnServerInvoke = HeistService.answer
	PlayerDataService.onLeft(function(player)
		calls[player] = nil
		due[player] = nil
		local heist = active
		if heist then
			drop(heist, player)
			if heist.talker == player then
				heist.talker = nil
			end
		end
	end)
	-- the prompts at the docks, when there's a heist on
	local function onPrompt(prompt: ProximityPrompt, player: Player)
		local heist = active
		if not heist or not prompt:IsDescendantOf(heist.site.model) then
			return
		end
		local ok, err
		if prompt.Name == "TakePrompt" then
			ok, err = take(player)
		elseif prompt.Name == "TalkPrompt" then
			ok, err = talk(player)
		elseif prompt.Name == "FusePrompt" then
			ok, err = cutLights(player)
		else
			return
		end
		if not ok and err then
			tell(player, { kind = "note", title = "Not now", text = `{err}.` })
		end
	end
	game:GetService("ProximityPromptService").PromptTriggered:Connect(onPrompt)
	task.spawn(function()
		local sinceCalls = 0
		while true do
			local dt = task.wait(TICK)
			local heist = active
			if heist then
				local ok, err = pcall(update, heist, dt)
				if not ok then
					warn("[HeistService]", err)
				end
			end
			sinceCalls += dt
			if sinceCalls >= CALL_CHECK then
				sinceCalls = 0
				local ok, err = pcall(checkCalls)
				if not ok then
					warn("[HeistService]", err)
				end
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (Tools.ServerTestsHeist)
---------------------------------------------------------------------------------------------------

-- Lets a heist run with a smaller crew (1: alone).
function HeistService.debugMinCrew(count: number?)
	minCrew = count or CFG.MinCrew
end

function HeistService.debugCall(host: Player): string?
	local problem = whyNot(host)
	if not problem then
		call(host)
	end
	return problem
end

function HeistService.debugCalled(host: Player): boolean
	return calls[host] ~= nil
end

function HeistService.debugDue(host: Player): number?
	return due[host]
end

function HeistService.debugActive(): Heist?
	return active
end

function HeistService.debugScout()
	local heist = active
	if heist and not heist.scouted then
		heist.scoutSeconds = CFG.ScoutSeconds
		heist.scouted = true
		heist.stage = "take"
		broadcast(heist)
	end
end

HeistService.debugTake = take
HeistService.debugTalk = talk
HeistService.debugCutLights = cutLights

function HeistService.debugAlarm(by: string)
	if active then
		alarm(active, by)
	end
end

function HeistService.debugTick(dt: number)
	if active then
		update(active, dt)
	end
end

function HeistService.debugSeen(position: Vector3): string?
	return if active then seen(active, position, { active.site.model }) else nil
end

function HeistService.debugEnd()
	if active then
		finish(active, "test", "Over", "The test ended it.")
	end
end

return HeistService
