--!strict
-- What the syndicates do about players who skim from them (v0.4). The rules are in
-- Jobs/Retaliation, the numbers in Config.Retaliation; grudges live in the save (Data.grudges).
--
-- A caught skim raises the syndicate's grudge score, and each level the score reaches is a step
-- on the ladder: a warning call, a fine (a debt taken from later payouts), an armed hit-squad car,
-- a bounty, a ban. Scores fade over time, slower for vengeful syndicates; a ban never lifts.
--
-- The hit squad is a car in the syndicate's colors that hunts the player down along the roads.
-- It shoots only at players on foot, with the same stylized gunfire as the police, and can be
-- escaped (out-driven, hidden from, or its car shot out). Being caught (sitting still next to
-- it, or knocked out by it) costs a share of the player's dirty cash, and settles the grudge
-- down below the squad level. A bounty sends hunters the same way until it's collected or paid
-- off from the phone (Contracts). While a bounty is open, or after a ban, the syndicate offers
-- no work.
--
-- A syndicate's rivals sometimes pay the player when a skim on it comes out. Confessing to the
-- police (InterrogationService) is snitching: a bounty from the syndicate the player worked for.
--
-- The same driving also runs a rival syndicate's car after the cargo on a job (chase, for
-- SurpriseService). That isn't about any grudge: it never shoots, backs off near the dropoff or
-- when the police turn up, and what losing it or being caught means is up to the caller.
--
-- Remotes: GetGrudges () -> { GrudgeView }; SettleBounty (syndicateId) -> (ok, err?)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local Retaliation = require(script.Parent.Parent.Jobs.Retaliation)
local Skim = require(script.Parent.Parent.Jobs.Skim)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local CombatService = require(script.Parent.CombatService)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ReputationService = require(script.Parent.ReputationService)
local VehicleService = require(script.Parent.VehicleService)
local WorldService = require(script.Parent.WorldService)

local CFG = Config.Retaliation
local SURPRISES = Config.Runs.Surprises
local SEDAN = Config.Vehicles.Types.Sedan

type Grudge = Retaliation.Grudge
-- How a rival's chase ended: lost for good, its car shot out, the dropoff reached, caught, never
-- met, the police after the player, or called off (the job or the player gone).
export type ChaseEnd = "escaped" | "disabled" | "safe" | "caught" | "missed" | "police" | "gone"
type Squad = {
	player: Player,
	syndicateId: string,
	-- "squad": a hit squad; "bounty": hunters after the bounty; "rival": after the cargo
	kind: string,
	car: Model,
	chassis: BasePart,
	driver: Driver.State,
	started: number,
	lastSeen: number,
	lastShot: number,
	health: number,
	maxHealth: number,
	-- how close they are to cornering the player (0..1)
	catch: number,
	-- a rival's car: where the player is safe from it, whether it has caught sight of them yet,
	-- and who to tell how it ended
	safeAt: Vector3?,
	seen: boolean?,
	onEnd: ((outcome: ChaseEnd) -> ())?,
	-- a new player's first chase: a slower car, that can't take the cargo
	gentle: boolean?,
}

local RetaliationService = {}

local squads: { [Player]: Squad } = {}
-- os.clock() a squad last hit each player (a knockout soon after is the squad's doing)
local lastSquadHit: { [Player]: number } = {}
local rng = Random.new()
-- the tests pin the rivals' odds
local rivalChance: number? = nil
-- the tests stop squads going out on their own
local dispatchPaused = false

local notice = Remotes.event("Notice")

local function vengefulnessOf(syndicateId: string): number
	local syndicate = Syndicates.get(syndicateId)
	return if syndicate then syndicate.vengefulness else 0.5
end

local function nameOf(syndicateId: string): string
	local syndicate = Syndicates.get(syndicateId)
	return if syndicate then syndicate.name else syndicateId
end

local function money(amount: number): string
	local s = tostring(math.floor(amount))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return "$" .. formatted
end

local function grudgeOf(player: Player, syndicateId: string, create: boolean): Grudge?
	local data = PlayerDataService.get(player)
	if not data then
		return nil
	end
	local grudge = data.grudges[syndicateId] :: Grudge?
	if not grudge and create then
		grudge = Skim.newGrudge() :: any
		data.grudges[syndicateId] = grudge :: any
	end
	return grudge
end

-- The street value of the last caught skim (what fines and bounties are scaled from).
local function lastCaughtValue(grudge: Grudge): number
	for i = #grudge.skims, 1, -1 do
		local skim = grudge.skims[i]
		if skim.caught then
			return skim.value
		end
	end
	return 0
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return root
end

-- Whether a squad can go after the player right now: up and about, not in jail or an interview
-- room (both are far below the city) or being held.
local function huntable(player: Player): BasePart?
	local root = rootOf(player)
	if not root or root.Anchored or player:GetAttribute("Jailed") or root.Position.Y < -60 then
		return nil
	end
	return root
end

---------------------------------------------------------------------------------------------------
-- The ladder
---------------------------------------------------------------------------------------------------

-- Carries out one step of the ladder; returns what the player is told.
local function act(player: Player, syndicateId: string, grudge: Grudge, level: number, value: number): string
	local name = nameOf(syndicateId)
	local now = os.time()
	if level == Retaliation.FINE then
		local fine = Retaliation.fine(value)
		local data = PlayerDataService.get(player)
		if data then
			data.debts[syndicateId] = (data.debts[syndicateId] or 0) + fine
		end
		return `{name} fined you {money(fine)}. It comes out of your next payouts from them.`
	elseif level == Retaliation.SQUAD then
		-- the car comes out a little after the call
		grudge.squadAt = now - CFG.SquadCooldown + CFG.SquadFirstDelay
		return `{name} sent a crew after you. Watch your mirrors.`
	elseif level == Retaliation.BOUNTY then
		grudge.bounty = math.max(grudge.bounty, Retaliation.bounty(value))
		grudge.squadAt = now - CFG.SquadCooldown + CFG.SquadFirstDelay
		return `{name} put a {money(grudge.bounty)} bounty on you. Pay it off in Contracts, or hunters will collect.`
	elseif level == Retaliation.BANNED then
		grudge.banned = true
		return `{name} is done with you. No more work from them, ever.`
	end
	return `{name}: "We counted. Don't let it happen again."`
end

-- Moves the grudge to the level its score is at now: climbing carries out each new step (the
-- player hears about the last one); fading just lowers the level (a ban stays).
local function escalate(player: Player, syndicateId: string, grudge: Grudge, value: number)
	local target = Retaliation.levelFor(grudge.score)
	if grudge.banned then
		target = Retaliation.BANNED
	end
	if target > grudge.level then
		local message = ""
		for _, level in Retaliation.steps(grudge.level, target) do
			message = act(player, syndicateId, grudge, level, value)
		end
		grudge.level = target
		notice:FireClient(player, "grudge", message)
		Analytics.event(player, "Retaliation", target, { syndicateId, Retaliation.Names[target] or "" })
	elseif target < grudge.level then
		grudge.level = target
	end
end

-- Rivals of `syndicateId` may pay for hearing it was skimmed (goods worth `value`).
local function rivalsHear(player: Player, syndicateId: string, value: number)
	local syndicate = Syndicates.get(syndicateId)
	if not syndicate then
		return
	end
	for _, rivalId in syndicate.rivals do
		local rival = Syndicates.get(rivalId)
		if rival and rng:NextNumber() < (rivalChance or CFG.RivalChance) then
			local bonus = Retaliation.rivalBonus(value)
			EconomyService.grant(player, "dirty", bonus, "rivalBonus")
			ReputationService.add(player, rivalId, CFG.RivalRep)
			notice:FireClient(player, "rival", `{rival.name} heard you shorted {syndicate.name}. They sent {money(bonus)}.`)
			Analytics.event(player, "RivalBonus", bonus, { rivalId, syndicateId })
		end
	end
end

-- A collector caught the player skimming `share` (0..1) of a job for `syndicateId`, goods worth
-- `value`: the grudge climbs, and rivals may hear of it. (JobService has already recorded the
-- skim in the grudge.)
function RetaliationService.caught(player: Player, syndicateId: string, share: number, value: number)
	local grudge = grudgeOf(player, syndicateId, true)
	if not grudge then
		return
	end
	local vengefulness = vengefulnessOf(syndicateId)
	Retaliation.update(grudge, os.time(), vengefulness)
	grudge.score += Retaliation.caughtScore(share, vengefulness)
	escalate(player, syndicateId, grudge, value)
	rivalsHear(player, syndicateId, value)
end

-- The player confessed to the police while working for `syndicateId`: a snitch gets a bounty of
-- at least `amount`. Returns the bounty now on them.
function RetaliationService.snitched(player: Player, syndicateId: string, amount: number): number
	local grudge = grudgeOf(player, syndicateId, true)
	if not grudge then
		return 0
	end
	Retaliation.update(grudge, os.time(), vengefulnessOf(syndicateId))
	grudge.score = math.max(grudge.score, CFG.Levels[Retaliation.BOUNTY])
	grudge.bounty += amount
	-- straight to the bounty: no warning call or fine for this
	grudge.level = math.max(grudge.level, Retaliation.SQUAD)
	escalate(player, syndicateId, grudge, 0)
	return grudge.bounty
end

-- Whether `syndicateId` refuses the player work (banned, or a bounty on them).
function RetaliationService.blocks(player: Player, syndicateId: string): boolean
	return Retaliation.blocks(grudgeOf(player, syndicateId, false))
end

-- The bounty `syndicateId` has on the player (0 for none).
function RetaliationService.bountyOf(player: Player, syndicateId: string): number
	local grudge = grudgeOf(player, syndicateId, false)
	return if grudge then grudge.bounty else 0
end

-- Each syndicate that holds something against the player, for the phone.
function RetaliationService.view(player: Player): { Types.GrudgeView }
	local out = {}
	for _, syndicate in Syndicates.List do
		local grudge = grudgeOf(player, syndicate.id, false)
		if grudge and (grudge.level > 0 or grudge.bounty > 0 or grudge.banned) then
			local squad = squads[player]
			table.insert(out, {
				syndicateId = syndicate.id,
				syndicate = syndicate.name,
				color = syndicate.color,
				level = grudge.level,
				stage = Retaliation.Names[grudge.level] or "",
				bounty = grudge.bounty,
				banned = grudge.banned,
				hunting = squad ~= nil and squad.kind ~= "rival" and squad.syndicateId == syndicate.id,
			})
		end
	end
	return out
end

local endSquad: (squad: Squad, outcome: string) -> ()

-- Pays off the bounty `syndicateId` has on the player, from their dirty cash. The grudge drops
-- below the squad level and any hunters go home (a ban still stands).
function RetaliationService.settle(player: Player, syndicateId: unknown): (boolean, string?)
	if typeof(syndicateId) ~= "string" or player:GetAttribute("Jailed") then
		return false, "Not now."
	end
	local grudge = grudgeOf(player, syndicateId, false)
	if not grudge or grudge.bounty <= 0 then
		return false, "There's no bounty to pay."
	end
	if not EconomyService.spend(player, "dirty", grudge.bounty, "bounty") then
		return false, `You need {money(grudge.bounty)} in cash.`
	end
	local paid = grudge.bounty
	grudge.bounty = 0
	Retaliation.update(grudge, os.time(), vengefulnessOf(syndicateId))
	grudge.score = math.min(grudge.score, Retaliation.below(Retaliation.SQUAD))
	escalate(player, syndicateId, grudge, 0)
	grudge.squadAt = os.time()
	local squad = squads[player]
	if squad and squad.syndicateId == syndicateId and squad.kind ~= "rival" then
		endSquad(squad, "called off")
	end
	notice:FireClient(player, "grudge", `Paid {nameOf(syndicateId)} {money(paid)}. The hunters are called off.`)
	Analytics.event(player, "BountyPaid", paid, { syndicateId })
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- Hit squads
---------------------------------------------------------------------------------------------------

local function setHunted(player: Player, syndicateId: string?)
	player:SetAttribute("HuntedBy", syndicateId)
end

endSquad = function(squad: Squad, outcome: string)
	if squads[squad.player] == squad then
		squads[squad.player] = nil
	end
	if squad.player.Parent == Players then
		setHunted(squad.player, nil)
	end
	VehicleService.setAIInput(squad.car, { throttle = 0, steer = 0, parked = true })
	local car = squad.car
	if outcome == "disabled" then
		car:SetAttribute("BrokenDown", true)
	end
	task.delay(if outcome == "disabled" then 10 elseif outcome == "caught" then 4 else 1, function()
		car:Destroy()
	end)
	if squad.onEnd then
		task.spawn(squad.onEnd, outcome :: ChaseEnd)
		return
	end
	if outcome == "escaped" or outcome == "disabled" then
		local name = nameOf(squad.syndicateId)
		local text = if outcome == "disabled"
			then `You shot out the {name} car. They're done, for now.`
			else `You lost the {name} car. They'll try again.`
		notice:FireClient(squad.player, "squadLost", text)
		Analytics.event(squad.player, "SquadEscaped", 1, { squad.syndicateId, outcome })
	end
end

-- Puts a car from `syndicate` on a road out of sight and sets it after the player. Nil if there's
-- nowhere to start from, no player to hunt, or someone's after them already.
local function sendCar(player: Player, syndicate: Syndicates.Syndicate, kind: string, near: NumberRange, far: NumberRange): Squad?
	local root = huntable(player)
	if not root or squads[player] or not RoadGraph.nodes or next(RoadGraph.nodes) == nil then
		return nil
	end
	-- (a rival has only so long to find the player, so a road far off is no use to it)
	local nearOnly = kind == "rival"
	local spot = Driver.findSpawn(rng, { near = near, around = root.Position, nearOnly = nearOnly })
		or Driver.findSpawn(rng, { near = far, around = root.Position, nearOnly = nearOnly })
	if not spot then
		return nil
	end
	local car = VehicleService.spawn("Sedan", syndicate.jacket, spot.cframe)
	car.Name = "HitSquad"
	car:SetAttribute("HitSquad", syndicate.id)
	WorldService.autoHeadlights(car)
	local now = os.clock()
	local squad: Squad = {
		player = player,
		syndicateId = syndicate.id,
		kind = kind,
		car = car,
		chassis = car.PrimaryPart :: BasePart,
		driver = Driver.new(car, spot.from, spot.to),
		started = now,
		lastSeen = now,
		lastShot = 0,
		health = CFG.SquadHealth,
		maxHealth = CFG.SquadHealth,
		catch = 0,
	}
	squads[player] = squad
	return squad
end

-- Sends a hit squad (`kind` "squad") or bounty hunters ("bounty") from `syndicateId` after the
-- player, from a road out of sight. False if there's nowhere to start from or no player to hunt.
local function dispatch(player: Player, syndicateId: string, kind: string): boolean
	local syndicate = Syndicates.get(syndicateId)
	local grudge = grudgeOf(player, syndicateId, false)
	if not syndicate or not grudge or not sendCar(player, syndicate, kind, NumberRange.new(250, 550), NumberRange.new(550, 1200)) then
		return false
	end
	grudge.squadAt = os.time()
	setHunted(player, syndicateId)
	notice:FireClient(player, "squad", if kind == "bounty"
		then `Bounty hunters are after you for {syndicate.name}. Lose them, or pay off the bounty.`
		else `A {syndicate.name} car is coming for you. Lose them, or shoot out their car.`)
	Analytics.event(player, "SquadSent", 1, { syndicateId, kind })
	return true
end

-- Sends a car from `syndicateId`, a rival of whoever the player's job is for, after their cargo.
-- They're safe from it close to `safeAt` (the dropoff). It takes `health` hits (nil: the usual).
-- `onEnd` hears how it ended, once. False if
-- it couldn't set out.
function RetaliationService.chase(player: Player, syndicateId: string, safeAt: Vector3, health: number?, onEnd: (outcome: ChaseEnd) -> (), gentle: boolean?): boolean
	local syndicate = Syndicates.get(syndicateId)
	local squad = syndicate and sendCar(player, syndicate, "rival", NumberRange.new(250, 400), NumberRange.new(400, 700))
	if not squad then
		return false
	end
	squad.safeAt, squad.seen, squad.onEnd, squad.gentle = safeAt, false, onEnd, gentle
	if health then
		squad.health, squad.maxHealth = health, health
	end
	return true
end

-- The player sold `syndicateId`'s cargo to a rival: the grudge climbs like a bad skim's.
function RetaliationService.betrayed(player: Player, syndicateId: string)
	local grudge = grudgeOf(player, syndicateId, true)
	if not grudge then
		return
	end
	local vengefulness = vengefulnessOf(syndicateId)
	Retaliation.update(grudge, os.time(), vengefulness)
	grudge.score += SURPRISES.BetrayScore * (0.5 + vengefulness)
	escalate(player, syndicateId, grudge, 0)
end

-- The squad got the player: a hit takes a share of their dirty cash, hunters take the bounty.
-- Either way the grudge drops below the squad level.
local function caughtBySquad(squad: Squad)
	if squad.kind == "rival" then
		endSquad(squad, "caught")
		return
	end
	local player = squad.player
	local grudge = grudgeOf(player, squad.syndicateId, false)
	local name = nameOf(squad.syndicateId)
	local text
	if grudge and squad.kind == "bounty" and grudge.bounty > 0 then
		local owed = grudge.bounty
		local took = EconomyService.take(player, "dirty", owed, "bountyCollected")
		took += EconomyService.take(player, "clean", owed - took, "bountyCollected")
		grudge.bounty = 0
		text = `Bounty hunters collected {money(took)} for {name}.`
	else
		local took = EconomyService.take(player, "dirty", math.floor(EconomyService.balance(player, "dirty") * CFG.RobShare), "hitSquad")
		text = `{name}'s crew caught up with you and took {money(took)}. Call it settled, for now.`
	end
	if grudge then
		Retaliation.update(grudge, os.time(), vengefulnessOf(squad.syndicateId))
		grudge.score = math.min(grudge.score, Retaliation.below(Retaliation.SQUAD))
		escalate(player, squad.syndicateId, grudge, 0)
		grudge.squadAt = os.time()
	end
	notice:FireClient(player, "squadCaught", text)
	Analytics.event(player, "SquadCaught", 1, { squad.syndicateId, squad.kind })
	endSquad(squad, "caught")
end

local function hasSight(squad: Squad, root: BasePart): boolean
	local origin = squad.chassis.Position + squad.chassis.CFrame.UpVector * 4
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { squad.car }
	if root.Parent then
		table.insert(ignore, root.Parent)
	end
	local playerCar = VehicleService.getOccupiedCar(squad.player)
	if playerCar then
		table.insert(ignore, playerCar)
	end
	params.FilterDescendantsInstances = ignore
	return workspace:Raycast(origin, root.Position - origin, params) == nil
end

-- What ends a rival's chase before it's lost or caught them, if anything has.
local function rivalDone(squad: Squad, root: BasePart, now: number): ChaseEnd?
	local player = squad.player
	if not player:GetAttribute("HasCargo") then
		return "gone"
	elseif player:GetAttribute("Wanted") then
		return "police"
	end
	local away = root.Position - (squad.safeAt :: Vector3)
	if Vector3.new(away.X, 0, away.Z).Magnitude <= SURPRISES.SafeDistance then
		return if squad.seen then "safe" else "missed"
	elseif not squad.seen and now - squad.started > SURPRISES.MeetSeconds then
		return "missed"
	elseif now - squad.started > SURPRISES.MaxSeconds then
		return "escaped"
	end
	return nil
end

local function stepSquad(squad: Squad, dt: number, now: number)
	local player = squad.player
	if not squad.car.Parent or player.Parent ~= Players then
		endSquad(squad, "gone")
		return
	end
	if squad.health <= 0 then
		endSquad(squad, "disabled")
		return
	end
	if now - squad.started > CFG.SquadMaxSeconds then
		endSquad(squad, "escaped")
		return
	end
	local root = huntable(player)
	if not root then
		-- arrested, jailed, knocked out by someone else: they'll be back another time
		endSquad(squad, "gone")
		return
	end
	local rival = squad.kind == "rival"
	local done = if rival then rivalDone(squad, root, now) else nil
	if done then
		endSquad(squad, done)
		return
	end
	local position = squad.chassis.Position
	local distance = (root.Position - position).Magnitude
	local sees = distance <= CFG.SquadSightRange and hasSight(squad, root)
	if sees then
		squad.lastSeen = now
		if rival and not squad.seen then
			squad.seen = true
			setHunted(player, squad.syndicateId)
			notice:FireClient(player, "rivalChase", `{nameOf(squad.syndicateId)} want your cargo. {if squad.gentle then "Step on it: lose them or make it to the dropoff." else "Lose them or reach the dropoff, and don't stop."}`)
		end
	elseif rival and not squad.seen then
		-- (still on the way)
		squad.lastSeen = now
	elseif now - squad.lastSeen > CFG.SquadLoseSeconds and distance > CFG.SquadLoseDistance then
		endSquad(squad, "escaped")
		return
	end

	local options = { ignore = Driver.ignoring(player) }
	local humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
	local onFoot = humanoid ~= nil and humanoid.SeatPart == nil
	-- (at full speed until it's caught up)
	local topSpeed = SEDAN.MaxSpeed * (if squad.gentle and squad.seen then Config.Guide.ChaseSpeed else CFG.SquadSpeed)
	if sees and onFoot and not rival and distance <= CFG.ShootRange then
		-- pull up near them and shoot from the window
		Driver.drive(squad.driver, root.Position, math.clamp(distance - 12, 0, 30), dt, now, options)
		if now - squad.lastShot >= CFG.ShootInterval then
			squad.lastShot = now
			if CombatService.npcShoot(position + squad.chassis.CFrame.UpVector * 4, player, CFG.ShootAccuracy, CFG.ShootDamage) then
				lastSquadHit[player] = now
			end
		end
	elseif sees and rival and distance <= CFG.CatchDistance - 2 and root.AssemblyLinearVelocity.Magnitude <= CFG.CatchMaxSpeed then
		-- got them boxed in: hold still beside them, rather than nudging them and backing off
		VehicleService.setAIInput(squad.car, { throttle = 0, steer = 0, parked = true })
		squad.driver.stuckTime = 0
		squad.driver.path = {}
	elseif sees then
		local velocity = root.AssemblyLinearVelocity
		local lead = if distance > 30 then velocity * math.clamp(distance / 120, 0, 0.6) else Vector3.zero
		local desired = if distance < 25 then math.max(velocity.Magnitude, 8) else topSpeed
		Driver.drive(squad.driver, root.Position + lead, desired, dt, now, options)
		squad.driver.path = {}
	else
		Driver.followRoads(squad.driver, root.Position, topSpeed * 0.9, dt, now, options)
	end

	-- cornered: close by and not getting away
	if not squad.gentle and distance <= CFG.CatchDistance and root.AssemblyLinearVelocity.Magnitude <= CFG.CatchMaxSpeed then
		squad.catch += dt / (if rival then SURPRISES.CatchSeconds else CFG.CatchSeconds)
	else
		squad.catch = math.max(0, squad.catch - dt / CFG.CatchSeconds)
	end
	if squad.catch >= 1 then
		caughtBySquad(squad)
	end
end

-- Fades every grudge the online players carry, and sends out the squads that are due.
local function tick()
	local now = os.time()
	for _, player in Players:GetPlayers() do
		local data = PlayerDataService.get(player)
		if not data then
			continue
		end
		for syndicateId, grudge in data.grudges do
			local g = grudge :: any
			Retaliation.update(g, now, vengefulnessOf(syndicateId))
			escalate(player, syndicateId, g, lastCaughtValue(g))
		end
		if not dispatchPaused and not squads[player] and huntable(player) then
			for syndicateId, grudge in data.grudges do
				local kind = Retaliation.squadDue(grudge :: any, now)
				if kind and dispatch(player, syndicateId, kind) then
					break
				end
			end
		end
	end
end

-- Puts the car hunting any of `players` out of action, if it's within `reach` of `position`
-- (GadgetService: spikes, an EMP). Returns whether one was.
function RetaliationService.disable(players: { Player }, position: Vector3, reach: number): boolean
	for _, squad in squads do
		local chassis = squad.car.PrimaryPart
		if squad.health > 0 and chassis and table.find(players, squad.player) and (chassis.Position - position).Magnitude <= reach then
			squad.health = 0
			squad.car:SetAttribute("ShotDamage", 1)
			return true
		end
	end
	return false
end

function RetaliationService.init()
	CombatService.onCarHit(function(car, _shooter)
		for _, squad in squads do
			if squad.car == car then
				squad.health -= 1
				-- clients show the damage (ShotEffects)
				car:SetAttribute("ShotDamage", 1 - math.max(0, squad.health) / squad.maxHealth)
			end
		end
	end)
	-- knocked out by the squad that's after them: that's being caught
	CombatService.addKnockoutHandler(function(player)
		local squad = squads[player]
		if squad and os.clock() - (lastSquadHit[player] or -math.huge) <= CFG.KnockoutSeconds then
			caughtBySquad(squad)
			return true
		end
		return false
	end)
	Remotes.func("GetGrudges").OnServerInvoke = function(player: Player)
		return RetaliationService.view(player)
	end
	Remotes.func("SettleBounty").OnServerInvoke = function(player: Player, syndicateId: unknown)
		return RetaliationService.settle(player, syndicateId)
	end
	PlayerDataService.onLeft(function(player)
		local squad = squads[player]
		if squad then
			endSquad(squad, "gone")
		end
		lastSquadHit[player] = nil
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, squad in table.clone(squads) do
			stepSquad(squad, dt, now)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			local ok, err = pcall(tick)
			if not ok then
				warn("[RetaliationService]", err)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTests)
---------------------------------------------------------------------------------------------------

-- Sets a grudge's score (as if it had just changed) and carries out the ladder, with skims worth
-- `value` behind it.
function RetaliationService.debugSetScore(player: Player, syndicateId: string, score: number, value: number?)
	local grudge = grudgeOf(player, syndicateId, true)
	if grudge then
		grudge.at = os.time()
		grudge.score = score
		escalate(player, syndicateId, grudge, value or 300)
	end
end

function RetaliationService.debugGrudge(player: Player, syndicateId: string): Grudge?
	return grudgeOf(player, syndicateId, false)
end

-- Sends a squad now (ignoring the cooldown). Returns its car.
function RetaliationService.debugDispatch(player: Player, syndicateId: string, kind: string): Model?
	if dispatch(player, syndicateId, kind) then
		return squads[player].car
	end
	return nil
end

function RetaliationService.debugSquad(player: Player): Model?
	local squad = squads[player]
	return if squad then squad.car else nil
end

-- As if the squad after the player had cornered them.
function RetaliationService.debugCatch(player: Player)
	local squad = squads[player]
	if squad then
		caughtBySquad(squad)
	end
end

-- As if the squad had just shot the player (a knockout now is the squad's).
function RetaliationService.debugShotBySquad(player: Player)
	lastSquadHit[player] = os.clock()
end

function RetaliationService.debugSetRivalChance(chance: number?)
	rivalChance = chance
end

-- Stops (or restarts) squads going out on their own.
function RetaliationService.debugPauseDispatch(paused: boolean)
	dispatchPaused = paused
end

-- Calls off any squad after the player, at once.
function RetaliationService.debugEndSquad(player: Player)
	local squad = squads[player]
	if squad then
		endSquad(squad, "gone")
	end
end

-- Runs the periodic fade-and-dispatch pass now.
function RetaliationService.debugTick()
	tick()
end

return RetaliationService
