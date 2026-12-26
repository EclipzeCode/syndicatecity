--!strict
-- Police AI. Patrol cars work district beats on the road graph (Workspace.Map.RoadGraph) and
-- keep an eye on the players around them. Each car runs a small state machine (see
-- Police/Suspicion): it notices suspicious behavior it can actually see (speeding, cargo up
-- close), builds suspicion while that lasts, tails the player if it gets suspicious enough, and
-- calls a pursuit if the player keeps it up. Driving clean lets suspicion decay and the patrol
-- goes back to its beat.
--
-- Pursuits are the wanted state: when a player becomes wanted (from a patrol escalating, or heat
-- from anything else), the nearest cops switch on their sirens and chase: straight at the player
-- while they can see them, along the road graph when they can't. A cop that stays close to a slow
-- or stopped player busts them. Cops shoot only at wanted players on foot, and can be disabled by
-- shooting their car.
--
-- Getting away (the wanted state ending without a bust) leaves evidence: the police have a
-- description of the car the player was last seen in during the chase, or of the player
-- themselves if they were on foot (EvidenceService).
--
-- Bribes (v0.4): a patrol that's tailing or chasing a player carries an "Offer a bribe" prompt
-- (Police/Bribe). Bent cops look bored and mostly take it; straight ones look alert and mostly
-- don't, and a refused bribe makes things worse.
--
-- Warrants: a player whose file has reached the warrant band is recognized by any patrol that
-- gets a good enough look at them (or at a car on file; Police/Warrant), and that patrol moves in
-- to arrest them at once, heat or no heat. An arrest with an open case or worse isn't settled
-- with a fine: it's handed to the case handler (interrogation; see setCaseHandler).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local Suspicion = require(script.Parent.Parent.Police.Suspicion)
local Bribe = require(script.Parent.Parent.Police.Bribe)
local Warrant = require(script.Parent.Parent.Police.Warrant)
local CombatService = require(script.Parent.CombatService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local VehicleService = require(script.Parent.VehicleService)
local WorldService = require(script.Parent.WorldService)

local POLICE = Config.Police
local DETECT = POLICE.Detection
local TUNING = Config.Vehicles.Types.Police
local IS_STUDIO = RunService:IsStudio()

local SUSPICION: Suspicion.Config = {
	SpeedingPerSecond = DETECT.SpeedingPerSecond,
	SpeedingFullOver = Config.Heat.SpeedingFullOver,
	CargoPerSecond = DETECT.CargoPerSecond,
	CargoSuspicionCap = DETECT.CargoSuspicionCap,
	HeatMultiplier = DETECT.HeatMultiplier,
	DecayPerSecond = DETECT.DecayPerSecond,
	InvestigateThreshold = DETECT.InvestigateThreshold,
	PursuitThreshold = DETECT.PursuitThreshold,
	ClearThreshold = DETECT.ClearThreshold,
	LoseSightSeconds = DETECT.LoseSightSeconds,
	InvestigateMaxSeconds = DETECT.InvestigateMaxSeconds,
}
local NOTHING_SEEN: Suspicion.Observation = { speedOver = 0, cargoRisk = 0, heat = 0 }
local WARRANT = Config.Warrant
local RECOGNITION: Warrant.Config = {
	RecognizeSeconds = WARRANT.RecognizeSeconds,
	DecayPerSecond = WARRANT.DecayPerSecond,
	InCarFace = WARRANT.InCarFace,
	FakePlatesFactor = Config.Evidence.FakePlatesFactor,
	DisguiseFactor = Config.Evidence.DisguiseFactor,
}
local WARRANT_BAND = Warrant.bandIndex(Config.Evidence.Bands, WARRANT.Band)
local INTERROGATE_BAND = Warrant.bandIndex(Config.Evidence.Bands, WARRANT.InterrogateFrom)

type Cop = {
	car: Model,
	chassis: BasePart,
	-- where it's going and how (lane, route, jams, what's in its way): see Navigation/Driver
	driver: Driver.State,
	-- the district this car patrols; nil for backup cars called in for a pursuit
	beat: string?,
	state: Suspicion.State,
	stateSince: number,
	-- the player being pursued (Pursuing)
	target: Player?,
	-- the player being observed or investigated, how suspicious they look, and when last seen
	watch: Player?,
	suspicion: number,
	lastSeen: number,
	-- players this car leaves alone until the given time (after an encounter)
	ignoreUntil: { [Player]: number },
	health: number,
	disabledUntil: number,
	lastShot: number,
	sees: boolean,
	-- v0.4 bribes: whether this cop is bent, the prompt on the car, and the players who've tried
	-- this encounter already
	bent: boolean,
	bribePrompt: ProximityPrompt,
	bribed: { [Player]: boolean },
	-- somewhere it's been called to (PoliceService.swarm), and until when (os.clock)
	rally: { at: Vector3, untilTime: number, there: boolean }?,
	-- here for a server event: it takes no notice of players who are out of those
	extra: boolean?,
}

local PoliceService = {}

local nodes = RoadGraph.nodes
local cops: { Cop } = {}
local beatCenters: { [string]: Vector3 } = {}
local bustProgress: { [Player]: number } = {}
local releaseOnSpawn: { [Player]: boolean } = {}
local attention: { [Player]: string } = {}
-- the car each wanted player was last seen in during their chase (false: on foot)
local chaseCar: { [Player]: Model | false } = {}
-- players being arrested right now (their wanted state ending isn't an escape)
local busting: { [Player]: boolean } = {}
-- how close the patrols are to recognizing each player with a warrant (0..1)
local recognition: { [Player]: number } = {}
-- players the warrant patrols leave alone until this time (os.clock): just walked out of an
-- interview room
local graceUntil: { [Player]: number } = {}
-- what an arrest with an open case turns into (interrogation); nil: a fine like any other bust
local caseHandler: ((player: Player, knockedOut: boolean) -> ())? = nil
-- told about every arrest, before the fine or the interview (v0.7 RobberyService)
local bustListeners: { (player: Player, heat: number) -> () } = {}
local rng = Random.new()
-- patrols on top of a beat's own (PoliceService.setExtra), and who such cars leave alone
local extraPatrols: { [string]: number } = {}
local exempt: ((Player) -> boolean)? = nil

-- how far they can see somewhere, as a share of the usual (WeatherService), and who the helicopter
-- has its eye on (HelicopterService)
local sightAt: (Vector3) -> number = function()
	return 1
end
local eyes: { (Player) -> boolean } = {}
-- whether an officer (PatrolService) is near enough to arrest someone, and who the police leave be
local hands: (Player) -> boolean = function()
	return false
end
-- (weak, so nobody who's left is kept)
local leftAlone: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any
-- when each wanted player was last seen by any of them
local lastSeenAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

local notice = Remotes.event("Notice")
local actionEvent = Remotes.event("CharacterAction")

-- how long the player is held for the arrest animation before being released
local ARREST_SECONDS = 2.5

-- (defined with the bribes, below)
local refreshBribePrompt: (cop: Cop) -> ()

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

---------------------------------------------------------------------------------------------------
-- Cops
---------------------------------------------------------------------------------------------------

local function setSiren(cop: Cop, on: boolean)
	cop.car:SetAttribute("Siren", on)
end

-- The state is on the car as an attribute so it's easy to watch in Studio while debugging.
local function setState(cop: Cop, state: Suspicion.State)
	cop.state = state
	cop.stateSince = os.clock()
	cop.car:SetAttribute("PoliceState", state)
end

-- A new patrol car on a free stretch of road (see Driver.findSpawn), or nil when there's no
-- room right now; the fleet upkeep tries again a moment later.
local function spawnCop(spot: Driver.Spawn?, beat: string?): Cop?
	if not spot then
		return nil
	end
	local car = VehicleService.spawn("Police", Palette.PoliceWhite, spot.cframe)
	-- headlights on only at night
	WorldService.autoHeadlights(car)
	local chassis = car.PrimaryPart :: BasePart
	CollectionService:AddTag(chassis, Config.Tags.Patrol)
	car:SetAttribute("Siren", false)
	car:SetAttribute("Beat", beat or "Backup")

	local smoke = Instance.new("Smoke")
	smoke.Name = "DisabledSmoke"
	smoke.Color = Color3.fromRGB(90, 90, 96)
	smoke.Opacity = 0.35
	smoke.RiseVelocity = 6
	smoke.Size = 3
	smoke.Enabled = false
	smoke.Parent = chassis

	local bent = rng:NextNumber() < Config.Bribe.BentChance
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BribePrompt"
	prompt.ActionText = "Offer a bribe"
	prompt.ObjectText = Bribe.demeanor(bent)
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = Config.Bribe.Reach
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = chassis

	local cop: Cop = {
		car = car,
		chassis = chassis,
		driver = Driver.new(car, spot.from, spot.to),
		beat = beat,
		state = "Patrolling",
		stateSince = os.clock(),
		target = nil,
		watch = nil,
		suspicion = 0,
		lastSeen = 0,
		ignoreUntil = {},
		health = POLICE.CarHealth,
		disabledUntil = 0,
		lastShot = 0,
		sees = false,
		bent = bent,
		bribePrompt = prompt,
		bribed = {},
	}
	prompt.Triggered:Connect(function(player)
		PoliceService.offerBribe(cop, player)
	end)
	setState(cop, "Patrolling")
	table.insert(cops, cop)
	return cop
end

local function removeCop(cop: Cop)
	local index = table.find(cops, cop)
	if index then
		table.remove(cops, index)
	end
	cop.car:Destroy()
end

local function hasLineOfSight(cop: Cop, root: BasePart): boolean
	local origin = cop.chassis.Position + cop.chassis.CFrame.UpVector * 4
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { cop.car }
	local character = root.Parent
	if character then
		table.insert(ignore, character)
	end
	local car = root.Parent and Players:GetPlayerFromCharacter(root.Parent)
	local playerCar = car and VehicleService.getOccupiedCar(car)
	if playerCar then
		table.insert(ignore, playerCar)
	end
	params.FilterDescendantsInstances = ignore
	return workspace:Raycast(origin, root.Position - origin, params) == nil
end

-- Back to the nearest road node, then on along its beat.
local function returnToRoute(cop: Cop)
	cop.driver.path = {}
	cop.driver.from = nil
	cop.driver.to = RoadGraph.nearest(cop.chassis.Position)
	setState(cop, "Returning")
end

-- Ends the car's observation or investigation. The player gets a breather from this car.
local function endEncounter(cop: Cop, nextState: Suspicion.State)
	local player = cop.watch
	if player then
		cop.ignoreUntil[player] = os.clock() + DETECT.CooldownSeconds
	end
	cop.watch = nil
	cop.suspicion = 0
	if IS_STUDIO then
		cop.car:SetAttribute("Suspicion", nil)
	end
	if nextState == "Returning" then
		returnToRoute(cop)
	else
		setState(cop, nextState)
	end
end

local function returnToPatrol(cop: Cop)
	if cop.target then
		cop.ignoreUntil[cop.target] = os.clock() + DETECT.CooldownSeconds
	end
	cop.target = nil
	setSiren(cop, false)
	if cop.watch then
		endEncounter(cop, "Returning")
	else
		returnToRoute(cop)
	end
end

-- Whether `cop` is chasing the player, or someone in the same car as them.
local function isAfter(cop: Cop, player: Player): boolean
	local target = cop.target
	if not target or target == player then
		return target == player
	end
	local car = VehicleService.getOccupiedCar(player)
	return car ~= nil and VehicleService.getOccupiedCar(target) == car
end

-- more cars after some players than others (HeistService)
local pursuitBoost: ((Player) -> number)? = nil

local function pursuersOf(player: Player): number
	local count = 0
	for _, cop in cops do
		if isAfter(cop, player) then
			count += 1
		end
	end
	return count
end

local function startPursuit(cop: Cop, player: Player)
	if cop.watch then
		-- quietly drop whatever else it was looking at
		cop.watch = nil
		cop.suspicion = 0
	end
	cop.target = player
	cop.driver.nextPathTime = 0
	setSiren(cop, true)
	setState(cop, "Pursuing")
end

local function assignPursuers(player: Player)
	local root = rootOf(player)
	if not root or leftAlone[player] then
		return
	end
	local needed = POLICE.PursuersPerPlayer + (if pursuitBoost then pursuitBoost(player) else 0) - pursuersOf(player)
	if needed <= 0 then
		return
	end
	local now = os.clock()
	local free = {}
	for _, cop in cops do
		if cop.target == nil and cop.disabledUntil < now then
			table.insert(free, cop)
		end
	end
	-- the car that was already investigating this player goes first, then the nearest
	table.sort(free, function(a, b)
		if (a.watch == player) ~= (b.watch == player) then
			return a.watch == player
		end
		return (a.chassis.Position - root.Position).Magnitude < (b.chassis.Position - root.Position).Magnitude
	end)
	for i = 1, math.min(needed, #free) do
		startPursuit(free[i], player)
	end
	needed -= #free
	-- call in backup from a road node out of sight
	local most = POLICE.MaxCops
	for _, extra in extraPatrols do
		most += extra
	end
	while needed > 0 and #cops < most do
		local spot = Driver.findSpawn(rng, { near = NumberRange.new(250, 550), around = root.Position })
			or Driver.findSpawn(rng, { near = NumberRange.new(550, 1200), around = root.Position })
		local cop = spawnCop(spot, nil)
		if not cop then
			break
		end
		startPursuit(cop, player)
		needed -= 1
	end
end

local function releasePursuers(player: Player)
	for _, cop in cops do
		if cop.target == player then
			returnToPatrol(cop)
		end
	end
	bustProgress[player] = nil
	player:SetAttribute("BustProgress", 0)
end

-- Drops every observation and investigation of a player (they left, or were arrested).
local function forgetPlayer(player: Player)
	for _, cop in cops do
		if cop.watch == player then
			endEncounter(cop, if cop.state == "Investigating" then "Returning" else "Patrolling")
		end
		cop.ignoreUntil[player] = nil
	end
end

---------------------------------------------------------------------------------------------------
-- Arrest
---------------------------------------------------------------------------------------------------

local function releasePoint(): CFrame?
	for _, part in CollectionService:GetTagged(Config.Tags.PoliceRelease) do
		if part:IsA("BasePart") then
			return part.CFrame + Vector3.new(0, 3, 0)
		end
	end
	return nil
end

function PoliceService.bust(player: Player, knockedOut: boolean?)
	releasePursuers(player)
	forgetPlayer(player)
	busting[player] = true
	chaseCar[player] = nil
	-- (who arrested them gets paid by how badly they were wanted)
	local heat = HeatService.getHeat(player)
	HeatService.clear(player)
	busting[player] = nil
	JobService.bust(player)
	VehicleService.impound(player)
	recognition[player] = nil
	for _, listener in bustListeners do
		listener(player, heat)
	end
	-- a real case against them (or a jailbreak, whatever the file says): not a fine, an interview
	-- room or straight back to jail
	local handler = caseHandler
	local _, band = EvidenceService.band(player)
	if handler and (player:GetAttribute("Escaped") ~= nil or (INTERROGATE_BAND > 0 and band >= INTERROGATE_BAND)) then
		Analytics.event(player, "Arrest", 1, { if player:GetAttribute("Escaped") ~= nil then "recapture" else "interview" })
		handler(player, knockedOut == true)
		return
	end
	-- only carried (dirty) cash is at risk; the bank is safe
	local fine = EconomyService.take(player, "dirty", math.floor(EconomyService.balance(player, "dirty") * POLICE.BustFinePercent), "bustFine")
	notice:FireClient(player, "busted", `BUSTED! Fined ${fine}. Your car was impounded.`)
	Analytics.event(player, "Arrest", 1, { "fine" })

	if knockedOut then
		releaseOnSpawn[player] = true
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:UnequipTools()
		humanoid.Sit = false
		humanoid.WalkSpeed = 0
		actionEvent:FireAllClients(character, "Arrest", { duration = ARREST_SECONDS })
	end
	task.delay(ARREST_SECONDS, function()
		local point = releasePoint()
		if character and character.Parent and point then
			character:PivotTo(point)
		end
		if humanoid then
			humanoid.WalkSpeed = Config.Movement.WalkSpeed
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Detection
---------------------------------------------------------------------------------------------------

-- What `cop` can see of `player` right now, or nil if it can't see them. Line of sight is only
-- checked when `needSight` (the player is being watched) or there is something to see.
local function observe(cop: Cop, player: Player, needSight: boolean): Suspicion.Observation?
	local root = rootOf(player)
	if not root then
		return nil
	end
	local distance = (root.Position - cop.chassis.Position).Magnitude
	local clear = sightAt(root.Position)
	if distance > DETECT.Range * clear then
		return nil
	end
	local risk = JobService.getCargoRisk(player)
	local obs: Suspicion.Observation = {
		speedOver = HeatService.getSpeedOver(player),
		cargoRisk = if risk > 0 and distance <= DETECT.CargoRange * math.max(risk, 1) * clear then risk else 0,
		heat = HeatService.getHeat(player) / Config.Heat.Max,
	}
	if not needSight and not Suspicion.isSuspicious(obs, SUSPICION) then
		return nil
	end
	-- rays are the expensive part, so they come last
	if DETECT.RequireLineOfSight and not hasLineOfSight(cop, root) then
		return nil
	end
	return obs
end

-- A patrolling car looks for the most suspicious player it can see and starts observing them.
local function lookAround(cop: Cop, now: number, watched: { [Player]: boolean })
	local best: Player?, bestRate = nil, 0
	for _, player in Players:GetPlayers() do
		if watched[player] or leftAlone[player] or HeatService.isWanted(player) or (cop.ignoreUntil[player] or 0) > now or (cop.extra and exempt and exempt(player)) then
			continue
		end
		local obs = observe(cop, player, false)
		if obs then
			local speeding, cargo = Suspicion.rates(obs, SUSPICION)
			if speeding + cargo > bestRate then
				best, bestRate = player, speeding + cargo
			end
		end
	end
	if best then
		cop.watch = best
		cop.suspicion = 0
		cop.lastSeen = now
		watched[best] = true
		setState(cop, "Observing")
	end
end

-- Advances an observation or investigation by dt, escalating or ending it as the rules say.
local function updateEncounter(cop: Cop, dt: number, now: number)
	local player = cop.watch :: Player
	if not player.Parent or HeatService.isWanted(player) then
		-- wanted players belong to the pursuit; assignPursuers prefers this car
		endEncounter(cop, if cop.state == "Investigating" then "Returning" else "Patrolling")
		return
	end
	local obs = observe(cop, player, true)
	if obs then
		cop.lastSeen = now
	end
	local before = cop.suspicion
	cop.suspicion = Suspicion.step(before, obs or NOTHING_SEEN, dt, SUSPICION)
	if cop.suspicion > before then
		HeatService.add(player, (cop.suspicion - before) * DETECT.HeatPerSuspicion)
	end
	if IS_STUDIO then
		cop.car:SetAttribute("Suspicion", math.floor(cop.suspicion))
	end

	local nextState = Suspicion.nextState(cop.state, cop.suspicion, now - cop.lastSeen, now - cop.stateSince, SUSPICION)
	if nextState == cop.state then
		return
	elseif nextState == "Investigating" then
		cop.driver.nextPathTime = 0
		setState(cop, "Investigating")
	elseif nextState == "Pursuing" then
		-- this car calls it in; reaching the wanted threshold brings the rest of the pursuit
		startPursuit(cop, player)
		HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
	else
		endEncounter(cop, nextState)
	end
end

-- Mirrors the strongest attention on each player to their PoliceAttention attribute ("",
-- "watched", "tailed") for the HUD, with a notice when a tail starts or ends.
local function updateAttention()
	local levels: { [Player]: string } = {}
	for _, cop in cops do
		local player = cop.watch
		if player then
			if cop.state == "Investigating" then
				levels[player] = "tailed"
			elseif levels[player] == nil then
				levels[player] = "watched"
			end
		end
	end
	for _, player in Players:GetPlayers() do
		local level = levels[player] or ""
		local previous = attention[player] or ""
		if level ~= previous then
			attention[player] = level
			player:SetAttribute("PoliceAttention", level)
			if level == "tailed" then
				notice:FireClient(player, "tailed", "A patrol car is tailing you. Drive clean and it may lose interest.")
			elseif previous == "tailed" and not HeatService.isWanted(player) then
				notice:FireClient(player, "clear", "The patrol lost interest.")
			end
		end
	end
end

-- Turns a patrol car's attention to `player` (if it isn't already busy with someone else) and
-- adds `amount` suspicion. Returns false if it's busy.
local function jolt(cop: Cop, player: Player, amount: number, now: number): boolean
	if HeatService.isWanted(player) or (cop.watch and cop.watch ~= player) then
		return false
	end
	if not cop.watch then
		cop.watch = player
		cop.suspicion = 0
		setState(cop, "Observing")
	end
	cop.lastSeen = now
	local before = cop.suspicion
	cop.suspicion = Suspicion.bump(before, amount, SUSPICION)
	HeatService.add(player, (cop.suspicion - before) * DETECT.HeatPerSuspicion)
	return true
end

-- What the patrol car's own driving runs into: a player ramming it, or a player standing or
-- parked in its way who doesn't move.
local function reactToDriving(cop: Cop, dt: number, now: number)
	local driver = cop.driver
	local impact = driver.lastImpact
	if impact then
		driver.lastImpact = nil
		if now - impact.time < 1 then
			local scale = math.clamp(impact.strength / DETECT.RamFullImpact, 0.5, 2.5)
			jolt(cop, impact.player, DETECT.RamSuspicion * scale, now)
		end
	end
	local blocker = driver.blockedBy
	local player = blocker and blocker.player
	if player and cop.state ~= "Investigating" and driver.blockedFor >= DETECT.BlockPatienceSeconds then
		jolt(cop, player, DETECT.BlockSuspicionPerSecond * dt, now)
	end
end

-- How easy a patrol finds it to place this player right now (Police/Warrant).
local function recognizability(player: Player): number
	local car = VehicleService.getOccupiedCar(player)
	local key = car and car:GetAttribute("CarKey")
	local known = typeof(key) == "string" and EvidenceService.knowsCar(player, key)
	return Warrant.factor(car == nil, EvidenceService.isDisguised(player), known, car ~= nil and car:GetAttribute("FakePlates") == true, RECOGNITION)
end

-- Patrols looking for players with a warrant: the best look any free patrol in range has gets
-- them closer to being recognized; once they are, that patrol moves in.
local function lookForWanted(dt: number, now: number)
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local _, band = EvidenceService.band(player)
		if not root or leftAlone[player] or WARRANT_BAND == 0 or band < WARRANT_BAND or HeatService.isWanted(player) or (graceUntil[player] or 0) > now then
			recognition[player] = nil
			continue
		end
		local factor = recognizability(player)
		local seer: Cop? = nil
		if factor > 0 then
			for _, cop in cops do
				if cop.disabledUntil <= now and cop.state ~= "Pursuing" and (cop.ignoreUntil[player] or 0) <= now
					and (cop.chassis.Position - root.Position).Magnitude <= WARRANT.RecognizeRange * sightAt(root.Position)
					and hasLineOfSight(cop, root)
				then
					seer = cop
					break
				end
			end
		end
		local value = Warrant.step(recognition[player] or 0, if seer then factor else 0, dt, RECOGNITION)
		recognition[player] = if value > 0 then value else nil
		if seer and value >= 1 then
			recognition[player] = nil
			startPursuit(seer, player)
			notice:FireClient(player, "warrant", "A patrol recognized you. There's a warrant out for your arrest.")
			HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
		end
	end
end

local function detect(dt: number)
	local now = os.clock()
	-- one car per player at a time, so a player isn't stalked by a convoy
	local watched: { [Player]: boolean } = {}
	for _, cop in cops do
		if cop.watch then
			watched[cop.watch] = true
		end
	end
	for _, cop in cops do
		if cop.disabledUntil > now or cop.state == "Pursuing" then
			continue
		end
		if cop.watch then
			updateEncounter(cop, dt, now)
		else
			lookAround(cop, now, watched)
		end
		reactToDriving(cop, dt, now)
	end
	lookForWanted(dt, now)
	updateAttention()
end

---------------------------------------------------------------------------------------------------
-- Driving
---------------------------------------------------------------------------------------------------

-- The next node after arriving at `cop.driver.to`: on its beat when it can, heading back toward the
-- beat when it has wandered off it, never straight back unless it's a dead end, and never down a
-- road that leads nowhere else (into the airstrip's lot) or into a quiet part unless there's no
-- other way (one that's in there after somebody drives itself back out).
local function nextPatrolNode(cop: Cop): string
	local here = nodes[cop.driver.to]
	local options, onBeat = {}, {}
	local through = 0
	local function passable(id: string): boolean
		return #nodes[id].links > 1 and (here.quiet or not nodes[id].quiet)
	end
	for _, id in here.links do
		if id ~= cop.driver.from and passable(id) then
			through += 1
		end
	end
	for _, id in here.links do
		if id ~= cop.driver.from and (through == 0 or passable(id)) then
			table.insert(options, id)
			if cop.beat and nodes[id].district == cop.beat then
				table.insert(onBeat, id)
			end
		end
	end
	if #options == 0 then
		return cop.driver.from or here.links[1]
	end
	local beat = cop.beat
	if beat and #onBeat > 0 and rng:NextNumber() < POLICE.BeatStayChance then
		return onBeat[rng:NextInteger(1, #onBeat)]
	elseif beat and #onBeat == 0 and here.district ~= beat and beatCenters[beat] then
		local center = beatCenters[beat]
		table.sort(options, function(a, b)
			return (nodes[a].position - center).Magnitude < (nodes[b].position - center).Magnitude
		end)
		return options[1]
	end
	return options[rng:NextInteger(1, #options)]
end

local function patrol(cop: Cop, speed: number, dt: number, now: number)
	local rally = cop.rally
	if rally and now >= rally.untilTime then
		cop.rally = nil
		cop.car:SetAttribute("Rally", nil)
		setSiren(cop, false)
		returnToRoute(cop)
	elseif rally then
		if cop.car:GetAttribute("Siren") ~= true then
			setSiren(cop, true)
		end
		local away = (cop.chassis.Position - rally.at).Magnitude
		-- there: it circles the nearest streets, and comes back if they take it too far
		if away > (if rally.there then POLICE.Swarm.Leash else POLICE.Swarm.Reach) then
			rally.there = false
			Driver.followRoads(cop.driver, rally.at, POLICE.Swarm.Speed, dt, now)
			return
		elseif not rally.there then
			rally.there = true
			returnToRoute(cop)
		end
	end
	local arrived = Driver.advance(cop.driver, function()
		return nextPatrolNode(cop)
	end)
	if arrived and cop.state == "Returning" then
		setState(cop, "Patrolling")
	end
	Driver.cruise(cop.driver, speed, dt, now)
end

-- Investigating: no sirens, just a car in the mirror that keeps about TailDistance back.
local function tail(cop: Cop, player: Player, dt: number, now: number)
	local root = rootOf(player)
	if not root then
		patrol(cop, POLICE.PatrolSpeed, dt, now)
		return
	end
	local distance = (root.Position - cop.chassis.Position).Magnitude
	if now - cop.lastSeen < 1 and distance < 160 then
		local playerSpeed = root.AssemblyLinearVelocity.Magnitude
		local desired = if distance > DETECT.TailDistance * 1.4
			then math.min(TUNING.MaxSpeed * 0.85, playerSpeed + 25)
			elseif distance < DETECT.TailDistance * 0.7 then math.max(0, playerSpeed - 10)
			else playerSpeed
		Driver.drive(cop.driver, root.Position, desired, dt, now, { ignore = Driver.ignoring(player) })
		cop.driver.path = {}
		return
	end
	Driver.followRoads(cop.driver, root.Position, TUNING.MaxSpeed * 0.75, dt, now, { ignore = Driver.ignoring(player) })
end

local function chase(cop: Cop, player: Player, dt: number, now: number)
	local root = rootOf(player)
	if not root then
		returnToPatrol(cop)
		return
	end
	local position = cop.chassis.Position
	local toPlayer = root.Position - position
	local distance = toPlayer.Magnitude
	cop.sees = distance <= POLICE.SightRange * sightAt(root.Position) and hasLineOfSight(cop, root)

	local ignore = { ignore = Driver.ignoring(player) }
	local character = root.Parent
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local onFoot = humanoid ~= nil and humanoid.SeatPart == nil

	if cop.sees and onFoot and distance <= POLICE.ShootRange then
		local fleeing = root.AssemblyLinearVelocity.Magnitude > POLICE.BustMaxSpeed
		if fleeing then
			-- a runner gets warning shots from the car window
			Driver.drive(cop.driver, root.Position, 0, dt, now, ignore)
			if now - cop.lastShot >= POLICE.ShootInterval then
				cop.lastShot = now
				CombatService.policeShoot(position + cop.chassis.CFrame.UpVector * 4, player)
			end
		else
			-- someone standing still gets arrested, not shot: pull up next to them
			Driver.drive(cop.driver, root.Position, math.clamp(distance - 12, 0, 30), dt, now, ignore)
		end
		return
	end

	if cop.sees then
		local targetVelocity = root.AssemblyLinearVelocity
		local lead = if distance > 30 then targetVelocity * math.clamp(distance / 120, 0, 0.6) else Vector3.zero
		local desired = if distance < 25 then math.max(targetVelocity.Magnitude, 8) else TUNING.MaxSpeed
		Driver.drive(cop.driver, root.Position + lead, desired, dt, now, ignore)
		cop.driver.path = {}
		return
	end

	Driver.followRoads(cop.driver, root.Position, TUNING.MaxSpeed * 0.9, dt, now, ignore)
end

local function updateDisabled(cop: Cop, now: number): boolean
	if cop.disabledUntil > now then
		VehicleService.setAIInput(cop.car, { throttle = 0, steer = 0, parked = true })
		return true
	end
	if cop.health <= 0 then
		cop.health = POLICE.CarHealth
		cop.car:SetAttribute("BrokenDown", false)
		cop.car:SetAttribute("ShotDamage", 0)
		local smoke = cop.chassis:FindFirstChild("DisabledSmoke") :: Smoke?
		if smoke then
			smoke.Enabled = false
		end
	end
	return false
end

-- Knocks a patrol car out for a while, and calls another after whoever it was chasing.
local function disable(cop: Cop)
	cop.health = 0
	cop.disabledUntil = os.clock() + POLICE.DisabledSeconds
	-- clients cut the engine and play it dying, then a hiss (CarSoundController)
	cop.car:SetAttribute("BrokenDown", true)
	local smoke = cop.chassis:FindFirstChild("DisabledSmoke") :: Smoke?
	if smoke then
		smoke.Enabled = true
	end
	local target = cop.target
	returnToPatrol(cop)
	if target then
		assignPursuers(target)
	end
end

local function onCopHit(car: Model, _shooter: Player)
	for _, cop in cops do
		if cop.car == car and cop.disabledUntil <= os.clock() then
			cop.health -= 1
			-- how shot up it is, 0 to 1: clients show it (ShotEffects)
			cop.car:SetAttribute("ShotDamage", 1 - math.max(0, cop.health) / POLICE.CarHealth)
			if cop.health <= 0 then
				disable(cop)
			end
			return
		end
	end
end

local function updateBust(player: Player, dt: number)
	local root = rootOf(player)
	if not root then
		return
	end
	local close = hands(player)
	for _, cop in cops do
		if isAfter(cop, player) and cop.disabledUntil <= os.clock() then
			if (cop.chassis.Position - root.Position).Magnitude <= POLICE.BustDistance then
				close = true
				break
			end
		end
	end
	local progress = bustProgress[player] or 0
	if close and root.AssemblyLinearVelocity.Magnitude <= POLICE.BustMaxSpeed then
		progress += dt / POLICE.BustSeconds
	else
		progress = math.max(0, progress - dt / POLICE.BustSeconds)
	end
	bustProgress[player] = progress
	player:SetAttribute("BustProgress", math.floor(progress * 20) / 20)
	if progress >= 1 then
		PoliceService.bust(player)
	end
end

---------------------------------------------------------------------------------------------------
-- Bribes
---------------------------------------------------------------------------------------------------

-- The player a patrol is dealing with right now (tailing or chasing), or nil.
local function encounterOf(cop: Cop): (Player?, boolean)
	if cop.state == "Pursuing" and cop.target then
		return cop.target, true
	elseif cop.state == "Investigating" and cop.watch then
		return cop.watch, false
	end
	return nil, false
end

-- Shows the bribe prompt on a patrol that's dealing with someone who hasn't tried yet, with the
-- price for them.
refreshBribePrompt = function(cop: Cop)
	local player, pursuing = encounterOf(cop)
	local open = player ~= nil and not cop.bribed[player] and cop.disabledUntil <= os.clock()
	if open and player then
		cop.bribePrompt.ActionText = `Offer a bribe ({"$" .. Bribe.price(HeatService.getHeat(player), pursuing)})`
	end
	if cop.bribePrompt.Enabled ~= open then
		cop.bribePrompt.Enabled = open
	end
	if not player then
		table.clear(cop.bribed)
	end
end

-- `player` offers `cop` a bribe. `force` decides whether it's taken (tests); otherwise it's a
-- roll on the cop's honesty. Returns "taken", "refused", or why it couldn't be offered.
function PoliceService.offerBribe(cop: Cop, player: Player, force: boolean?): string
	local subject, pursuing = encounterOf(cop)
	if subject ~= player or cop.bribed[player] or player:GetAttribute("Jailed") then
		return "not now"
	end
	local root = rootOf(player)
	if not root or (root.Position - cop.chassis.Position).Magnitude > Config.Bribe.Reach + 8 then
		return "too far"
	end
	local price = Bribe.price(HeatService.getHeat(player), pursuing)
	if EconomyService.balance(player, "dirty") < price then
		notice:FireClient(player, "bribe", `You don't have ${price} on you.`)
		return "broke"
	end
	cop.bribed[player] = true
	cop.bribePrompt.Enabled = false
	local taken = if force ~= nil then force else rng:NextNumber() < Bribe.acceptChance(cop.bent, pursuing)
	if taken then
		EconomyService.spend(player, "dirty", price, "bribe")
		if pursuing then
			-- not an escape: they let you go
			busting[player] = true
			HeatService.clear(player)
			busting[player] = nil
		else
			HeatService.clear(player)
			endEncounter(cop, "Returning")
		end
		cop.ignoreUntil[player] = os.clock() + DETECT.CooldownSeconds * 2
		notice:FireClient(player, "bribe", `The officer pockets ${price} and looks the other way.`)
	else
		HeatService.add(player, Config.Bribe.RefusedHeat)
		local car = VehicleService.getOccupiedCar(player)
		EvidenceService.record(player, "bribe", Config.Evidence.Strength.Bribe, EvidenceService.sight(player, car, true))
		if not pursuing then
			startPursuit(cop, player)
			HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
		end
		notice:FireClient(player, "bribe", "\"That's bribery.\" You've made it worse.")
	end
	Analytics.event(player, "Bribe", price, { if taken then "taken" else "refused", if pursuing then "chase" else "tail", if cop.bent then "bent" else "straight" })
	return if taken then "taken" else "refused"
end

---------------------------------------------------------------------------------------------------
-- Upkeep
---------------------------------------------------------------------------------------------------

-- Replaces cars that sank, fell off the map or keep getting stuck, and tops patrol beats back up.
local function maintainFleet()
	for _, cop in table.clone(cops) do
		local lost = not cop.car.Parent or cop.chassis.Position.Y < -4
		if lost or cop.driver.needsRespawn then
			local target = cop.target
			local beat = cop.beat
			if cop.watch then
				endEncounter(cop, "Patrolling")
			end
			removeCop(cop)
			-- backup cars only come back while their pursuit is on
			if beat or target then
				local replacement = spawnCop(Driver.findSpawn(rng, { district = beat }), beat)
				if replacement and cop.extra then
					replacement.extra = true
				end
				if replacement and target and HeatService.isWanted(target) then
					startPursuit(replacement, target)
				end
			end
		end
	end
	for beat, count in POLICE.Beats do
		local own, extras = 0, 0
		for _, cop in cops do
			if cop.beat == beat then
				if cop.extra then
					extras += 1
				else
					own += 1
				end
			end
		end
		for _ = own + 1, count do
			if not spawnCop(Driver.findSpawn(rng, { district = beat }), beat) then
				break
			end
		end
		for _ = extras + 1, extraPatrols[beat] or 0 do
			local cop = spawnCop(Driver.findSpawn(rng, { district = beat }), beat)
			if not cop then
				break
			end
			cop.extra = true
			cop.car:SetAttribute("Extra", true)
		end
		-- (over: they drive on like backup, and go once nobody's around)
		if extras > (extraPatrols[beat] or 0) then
			for _, cop in cops do
				if cop.beat == beat and cop.extra then
					cop.beat = nil
				end
			end
		end
	end
	-- retire backup cars once they're idle and nobody is around to see it
	for _, cop in table.clone(cops) do
		if cop.beat == nil and cop.target == nil and not cop.rally then
			local nearPlayer = false
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root and (root.Position - cop.chassis.Position).Magnitude < 300 then
					nearPlayer = true
				end
			end
			if not nearPlayer then
				if cop.watch then
					endEncounter(cop, "Patrolling")
				end
				removeCop(cop)
			end
		end
	end
end

local detectTimer = 0
local maintenanceTimer = 0

local function update(dt: number)
	local now = os.clock()
	for _, cop in table.clone(cops) do
		if not cop.car.Parent then
			continue
		end
		if updateDisabled(cop, now) then
			continue
		end
		refreshBribePrompt(cop)
		local target = cop.target
		if cop.state == "Pursuing" and target and target.Parent then
			chase(cop, target, dt, now)
		elseif cop.state == "Investigating" and cop.watch then
			tail(cop, cop.watch, dt, now)
		else
			if cop.state == "Pursuing" then
				-- the pursuit ended without the usual release (the target left)
				returnToPatrol(cop)
			end
			cop.sees = false
			-- a car that's watching someone eases off a little
			patrol(cop, if cop.state == "Observing" then POLICE.PatrolSpeed * 0.8 else POLICE.PatrolSpeed, dt, now)
		end
	end

	detectTimer += dt
	if detectTimer >= DETECT.IntervalSeconds then
		detect(detectTimer)
		detectTimer = 0
	end

	for _, player in Players:GetPlayers() do
		if HeatService.isWanted(player) then
			local car = VehicleService.getOccupiedCar(player)
			chaseCar[player] = car or (if chaseCar[player] == nil then false else chaseCar[player])
			local seen = false
			for _, look in eyes do
				seen = seen or look(player)
			end
			for _, cop in cops do
				if isAfter(cop, player) and cop.sees then
					seen = true
					break
				end
			end
			if seen then
				lastSeenAt[player] = os.clock()
			end
			HeatService.add(player, (if seen then POLICE.SeenHeatPerSecond else -POLICE.UnseenExtraDecayPerSecond) * dt)
			updateBust(player, dt)
		end
	end

	maintenanceTimer += dt
	if maintenanceTimer >= 2 then
		maintenanceTimer = 0
		for _, player in Players:GetPlayers() do
			if HeatService.isWanted(player) then
				assignPursuers(player)
			end
		end
		maintainFleet()
	end
end

function PoliceService.init()
	if not RoadGraph.load() then
		warn("[PoliceService] No Workspace.Map.RoadGraph; police are disabled. Build the map with MapBuilder.")
		return
	end

	-- cargo handed to a sting: whoever did it is wanted on the spot, it's on the file of whoever's
	-- job it was, and the cars are on their way
	JobService.onSting(function(who, owner, place, job)
		local S = Config.Stings
		local sighting = EvidenceService.sight(owner, nil, who == owner)
		sighting.place, sighting.job = place.Name, job
		EvidenceService.record(owner, "sting", Config.Evidence.Strength.Sting, sighting)
		HeatService.raiseTo(who, S.Heat)
		PoliceService.swarm(place.Position, S.Cars, S.CarSeconds)
	end)

	-- the middle of each district, so a patrol that wandered off its beat can head back
	local sums: { [string]: Vector3 } = {}
	local counts: { [string]: number } = {}
	for _, node in nodes do
		sums[node.district] = (sums[node.district] or Vector3.zero) + node.position
		counts[node.district] = (counts[node.district] or 0) + 1
	end
	for district, sum in sums do
		beatCenters[district] = sum / counts[district]
	end

	HeatService.onWantedChanged(function(player, isWanted)
		if isWanted then
			chaseCar[player] = VehicleService.getOccupiedCar(player) or false
			assignPursuers(player)
			notice:FireClient(player, "wanted", "WANTED! Lose the cops.")
		else
			releasePursuers(player)
			local car = chaseCar[player]
			chaseCar[player] = nil
			if not busting[player] and player.Parent == Players and car ~= nil then
				PoliceService.escaped(player, car or nil)
			end
		end
	end)

	CombatService.onCopHit(onCopHit)
	CombatService.setKnockoutHandler(function(player)
		if HeatService.isWanted(player) then
			PoliceService.bust(player, true)
			return true
		end
		return false
	end)

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			if releaseOnSpawn[player] then
				releaseOnSpawn[player] = nil
				local point = releasePoint()
				if point then
					task.defer(function()
						character:PivotTo(point)
					end)
				end
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		releasePursuers(player)
		forgetPlayer(player)
		releaseOnSpawn[player] = nil
		attention[player] = nil
		chaseCar[player] = nil
		recognition[player] = nil
		graceUntil[player] = nil
	end)

	-- the patrol fleet, spread over each beat
	for beat, count in POLICE.Beats do
		for _ = 1, count do
			spawnCop(Driver.findSpawn(rng, { district = beat }), beat)
		end
	end

	RunService.Heartbeat:Connect(update)
end

function PoliceService.setSight(sight: (Vector3) -> number)
	sightAt = sight
end

-- Something else that can see for the police (HelicopterService, PatrolService).
function PoliceService.addEyes(sees: (Player) -> boolean)
	table.insert(eyes, sees)
end

function PoliceService.setHands(near: (Player) -> boolean)
	hands = near
end

-- The police take no notice of this player, whatever they do (an officer on a shift).
function PoliceService.leaveAlone(player: Player, on: boolean)
	leftAlone[player] = if on then true else nil
end

-- Whether any of them has seen a wanted player in the last few seconds.
function PoliceService.canSee(player: Player): boolean
	return os.clock() - (lastSeenAt[player] or -math.huge) < 4
end

function PoliceService.releaseFrom(player: Player)
	releasePursuers(player)
	forgetPlayer(player)
end

-- How many more police cars than usual go after a wanted player (fewer, below zero).
function PoliceService.setPursuitBoost(boost: (Player) -> number)
	pursuitBoost = boost
end

-- Stops the nearest police car after any of `players` within `reach` of `position` (a heist's
-- spikes). Returns it, or nil if there's none.
function PoliceService.spike(players: { Player }, position: Vector3, reach: number): Model?
	local nearest: Cop? = nil
	local best = reach
	for _, cop in cops do
		local distance = (cop.chassis.Position - position).Magnitude
		if cop.state == "Pursuing" and cop.target and table.find(players, cop.target) and cop.disabledUntil <= os.clock() and distance <= best then
			nearest, best = cop, distance
		end
	end
	if not nearest then
		return nil
	end
	disable(nearest)
	return nearest.car
end

-- Sends `count` extra police cars to `position` with their sirens on, for `seconds`; they keep an
-- eye out there like any patrol, then drive off. Returns how many came.
function PoliceService.swarm(position: Vector3, count: number, seconds: number): number
	local came = 0
	for _ = 1, count do
		local spot = nil
		for _, far in POLICE.Swarm.From do
			spot = spot or Driver.findSpawn(rng, { around = position, near = NumberRange.new(260, far), nearOnly = true })
		end
		local cop = spawnCop(spot)
		if cop then
			cop.rally = { at = position, untilTime = os.clock() + seconds, there = false }
			cop.extra = true
			cop.car:SetAttribute("Rally", true)
			came += 1
		end
	end
	return came
end

-- Puts `count` more patrol cars on a district's beat than it usually has (0: back to normal).
function PoliceService.setExtra(district: string, count: number)
	extraPatrols[district] = if count > 0 then count else nil
	maintenanceTimer = math.huge
end

-- Cars that are only here for a server event leave the players alone for whom `isExempt` is true.
function PoliceService.setExempt(isExempt: (Player) -> boolean)
	exempt = isExempt
end

-- Calls off every car a swarm brought.
function PoliceService.endSwarm()
	for _, cop in cops do
		if cop.rally then
			cop.rally.untilTime = 0
		end
	end
end

-- Whether a police car that's still running is within `reach` of `position`.
function PoliceService.near(position: Vector3, reach: number): boolean
	for _, cop in cops do
		if cop.disabledUntil <= os.clock() and (cop.chassis.Position - position).Magnitude <= reach then
			return true
		end
	end
	return false
end

-- Calls `listener` at every arrest, before the fine or the interview.
function PoliceService.onBust(listener: (player: Player, heat: number) -> ())
	table.insert(bustListeners, listener)
end

-- Sets what an arrest with an open case (or worse) turns into instead of a fine: the handler gets
-- the player once their cargo is taken and their car impounded (`knockedOut`: they were taken
-- down rather than cuffed, and are respawning).
function PoliceService.setCaseHandler(handler: ((player: Player, knockedOut: boolean) -> ())?)
	caseHandler = handler
end

function PoliceService.getCaseHandler(): ((player: Player, knockedOut: boolean) -> ())?
	return caseHandler
end

-- Where released players are let out (in front of the downtown station).
function PoliceService.releaseCFrame(): CFrame?
	return releasePoint()
end

-- Patrols won't recognize the player for `seconds`, warrant or not (let go after questioning).
function PoliceService.grace(player: Player, seconds: number)
	graceUntil[player] = os.clock() + seconds
	recognition[player] = nil
end

-- How close the patrols are to recognizing a player with a warrant (0..1). Tests and debugging.
function PoliceService.debugRecognition(player: Player): number
	return recognition[player] or 0
end

-- The player got away from a chase: the police have a description of `car` (the one they were
-- last seen in; it now counts as used), or of the player on foot.
function PoliceService.escaped(player: Player, car: Model?)
	if car and car.Parent then
		VehicleService.markUsed(car)
	end
	local sighting = EvidenceService.sight(player, car, car == nil)
	EvidenceService.record(player, "escape", Config.Evidence.Strength.Escape, sighting)
end

-- Studio test hook: as if `player` had just rammed the nearest patrol car. Returns that car.
function PoliceService.debugRam(player: Player, strength: number): Model?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local best, bestDistance = nil, math.huge
	for _, cop in cops do
		local d = (cop.chassis.Position - root.Position).Magnitude
		if cop.state == "Patrolling" and d < bestDistance then
			best, bestDistance = cop, d
		end
	end
	if best then
		best.driver.lastImpact = { player = player, strength = strength, time = os.clock() }
		return best.car
	end
	return nil
end

-- Puts the patrol nearest the player onto them (tailing, or chasing if `pursuing`), bent or
-- straight, and has the player offer it a bribe that's `taken` or not. Returns the outcome and
-- the patrol's car.
function PoliceService.debugBribe(player: Player, pursuing: boolean, taken: boolean): (string, Model?)
	local root = rootOf(player)
	if not root then
		return "no player", nil
	end
	local best, bestDistance = nil, math.huge
	for _, cop in cops do
		local distance = (cop.chassis.Position - root.Position).Magnitude
		if cop.disabledUntil <= os.clock() and distance < bestDistance then
			best, bestDistance = cop, distance
		end
	end
	local cop = best :: Cop?
	if not cop then
		return "no cop", nil
	end
	cop.bribed[player] = nil
	cop.ignoreUntil[player] = nil
	-- park it right next to the player for the offer
	cop.car:PivotTo(CFrame.new(root.Position + Vector3.new(10, 2, 0)))
	if pursuing then
		startPursuit(cop, player)
		HeatService.raiseTo(player, Config.Heat.WantedThreshold + 5)
	else
		cop.watch = player
		cop.suspicion = DETECT.InvestigateThreshold
		cop.lastSeen = os.clock()
		setState(cop, "Investigating")
	end
	refreshBribePrompt(cop)
	return PoliceService.offerBribe(cop, player, taken), cop.car
end

-- The bribe prompt on a patrol car: whether it's showing, its text, and what the cop's like.
function PoliceService.debugBribePrompt(car: Model): (boolean, string, boolean)
	for _, cop in cops do
		if cop.car == car then
			return cop.bribePrompt.Enabled, cop.bribePrompt.ActionText, cop.bent
		end
	end
	return false, "", false
end

-- Studio test hook: as if the police had never met `player`: pursuits called off, observations
-- and investigations dropped, cooldowns forgotten. Lets test runs start from the same state.
function PoliceService.debugReset(player: Player)
	releasePursuers(player)
	forgetPlayer(player)
	recognition[player] = nil
	graceUntil[player] = nil
	updateAttention()
end

-- Studio test hook: a snapshot of every patrol car's state (see Tools.ServerTests). `ignoring`
-- is when the car's cooldown on each player ends (os.clock time).
function PoliceService.debugSnapshot(): { { state: string, beat: string?, watch: Player?, target: Player?, suspicion: number, car: Model, blockedFor: number, ignoring: { [Player]: number }, disabled: boolean } }
	local snapshot = {}
	local now = os.clock()
	for _, cop in cops do
		table.insert(snapshot, {
			state = cop.state,
			beat = cop.beat,
			watch = cop.watch,
			target = cop.target,
			suspicion = cop.suspicion,
			car = cop.car,
			blockedFor = cop.driver.blockedFor,
			ignoring = table.clone(cop.ignoreUntil),
			disabled = cop.disabledUntil > now,
		})
	end
	return snapshot
end

return PoliceService
