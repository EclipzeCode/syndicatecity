--!strict
-- Turf (Config.Pvp.Turf): six districts, each held by a player syndicate or by nobody. Members'
-- deliveries earn points in the districts they start and end in; enough of them takes one that's
-- free. One that's held goes to a short fight at a marked spot, unless none of its holders are here:
-- whoever has more people in the ring scores, and in the ring the two sides can hurt each other
-- without anyone being fair game. Holding a district pays a little on top of jobs there.
--
-- The Rooks (Config.Rooks), whom nobody plays, hold some of it from the start, so there's a fight to be
-- had with one syndicate on: in the ring they count as people, until they're knocked out.
--
-- It's this server's turf: it starts over with a new one.
-- Remote: TurfUpdate ("map", zones) to everyone when it changes hands; ("fight", …) every second to
-- the two sides.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local PvpRules = require(script.Parent.Parent.Combat.PvpRules)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local EconomyService = require(script.Parent.EconomyService)
local JobService = require(script.Parent.JobService)
local OutfitService = require(script.Parent.OutfitService)
local ProgressionService = require(script.Parent.ProgressionService)
local PvpService = require(script.Parent.PvpService)

local CFG = Config.Pvp.Turf
local ROOKS = Config.Rooks
local MARGIN = 120

type Side = { id: string, name: string, color: Color3 }
type Fight = { rival: Side, scores: { holder: number, rival: number }, stage: "gather" | "fight", endsAt: number, crew: Crew? }
-- the computer-run side of a fight: who's there, how many more will come, and when the next one does
type Crew = { fighters: { Fighters.Fighter }, spares: number, nextAt: number }
type District = {
	id: string,
	name: string,
	spot: Vector3,
	place: string,
	-- for the map (nil: not drawn)
	center: Vector3?,
	size: Vector2?,
	holder: Side?,
	-- syndicate id -> points towards taking it
	points: { [string]: number },
	fight: Fight?,
}

local TurfService = {}

local update = Remotes.event("TurfUpdate")
local notice = Remotes.event("Notice")
local districts: { District } = {}
-- the crew nobody plays (Config.Rooks)
local rooks: Side = { id = ROOKS.Id, name = ROOKS.Name, color = ROOKS.Color }
local rooksPaused = false
local attackAt = os.clock() + ROOKS.Turf.AttackSeconds

local function sideOf(player: Player): Side?
	local outfit = OutfitService.of(player)
	return if outfit then { id = outfit.id, name = outfit.name, color = Config.Outfits.Colors[outfit.color] or Config.Outfits.Colors[1] } else nil
end

local function membersOf(id: string): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if OutfitService.idOf(player) == id then
			table.insert(list, player)
		end
	end
	return list
end

local function able(player: Player): boolean
	return PvpRules.rankIndex(ProgressionService.rank(player).Id) >= PvpRules.rankIndex(Config.Pvp.MinRank) and not player:GetAttribute("Jailed") and not player:GetAttribute("Arena")
end

local function tell(id: string, text: string)
	for _, player in membersOf(id) do
		notice:FireClient(player, "turf", text)
	end
end

local function standing(player: Player, district: District, reach: number): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or not able(player) then
		return false
	end
	local away = character:GetPivot().Position - district.spot
	return Vector2.new(away.X, away.Z).Magnitude <= reach and math.abs(away.Y) < 40
end

local function inRing(id: string, district: District): number
	local count = 0
	if id == ROOKS.Id then
		local crew = district.fight and district.fight.crew
		return if crew then Fighters.standing(crew.fighters) else 0
	end
	for _, player in membersOf(id) do
		count += if standing(player, district, CFG.Radius) then 1 else 0
	end
	return count
end

local function zones(): { Types.TurfZone }
	local list = {}
	for _, district in districts do
		if district.holder and district.center and district.size then
			table.insert(list, { center = district.center, size = district.size, color = district.holder.color, name = district.name, holder = district.holder.name })
		end
	end
	return list
end

local function endFight(district: District)
	local fight = district.fight
	if fight and fight.crew then
		Fighters.clear(fight.crew.fighters)
	end
	district.fight = nil
end

local function take(district: District, side: Side)
	local before = district.holder
	district.holder = side
	endFight(district)
	table.clear(district.points)
	tell(side.id, `{district.name} is yours. Jobs there pay {math.round(CFG.PayShare * 100)}% more.`)
	if side.id ~= ROOKS.Id then
		OutfitService.tally(side.id, "turf", 1)
	end
	if before and before.id ~= side.id then
		tell(before.id, `{side.name} took {district.name} from you.`)
	end
	for _, player in membersOf(side.id) do
		Analytics.event(player, "TurfTaken", 1, { district.id })
	end
	update:FireAllClients("map", zones())
end

local function fightView(district: District, defending: boolean, stage: string?, text: string?): Types.TurfFight?
	local fight, holder = district.fight, district.holder
	if not fight or not holder then
		return nil
	end
	return {
		district = district.name,
		place = district.place,
		position = district.spot,
		radius = CFG.Radius,
		stage = (stage or fight.stage) :: any,
		defending = defending,
		rival = if defending then fight.rival.name else holder.name,
		mine = if defending then fight.scores.holder else fight.scores.rival,
		theirs = if defending then fight.scores.rival else fight.scores.holder,
		of = CFG.Score,
		endsAt = fight.endsAt,
		text = text,
	}
end

local function send(district: District, stage: string?, held: string?, rival: string?)
	local fight, holder = district.fight, district.holder
	if not fight or not holder then
		return
	end
	for _, player in membersOf(holder.id) do
		update:FireClient(player, "fight", fightView(district, true, stage, held))
	end
	for _, player in membersOf(fight.rival.id) do
		update:FireClient(player, "fight", fightView(district, false, stage, rival))
	end
end

local function begin(district: District, side: Side)
	local computer = side.id == ROOKS.Id or (district.holder ~= nil and district.holder.id == ROOKS.Id)
	district.fight = {
		rival = side,
		scores = { holder = 0, rival = 0 },
		stage = "gather",
		endsAt = workspace:GetServerTimeNow() + CFG.GatherSeconds,
		crew = if computer then { fighters = {}, spares = ROOKS.Turf.Spares, nextAt = 0 } else nil,
	}
	send(district)
end

-- Points for a syndicate, and what comes of having enough. One fight per syndicate at a time: the
-- points wait.
local function earn(district: District, side: Side, points: number)
	if district.holder and district.holder.id == side.id then
		return
	end
	district.points[side.id] = math.min(CFG.Need, (district.points[side.id] or 0) + points)
	if district.points[side.id] < CFG.Need or district.fight then
		return
	end
	local holder = district.holder
	local defenders = 0
	for _, player in if holder then membersOf(holder.id) else {} do
		defenders += if able(player) then 1 else 0
	end
	if not holder or (defenders == 0 and holder.id ~= ROOKS.Id) then
		take(district, side)
		return
	end
	for _, other in districts do
		local fight, theirs = other.fight, other.holder
		if fight and theirs and (fight.rival.id == side.id or theirs.id == side.id or (holder.id ~= ROOKS.Id and (fight.rival.id == holder.id or theirs.id == holder.id))) then
			return
		end
	end
	begin(district, side)
end

local function districtAt(position: Vector3): District?
	local node = RoadGraph.nodes[RoadGraph.nearest(position)]
	for i, def in CFG.Districts do
		if node and table.find(def.Districts, node.district) then
			return districts[i]
		end
	end
	return nil
end

local function pointAt(name: string): Vector3?
	for _, tag in { Config.Tags.Pickup, Config.Tags.Dropoff } do
		for _, part in CollectionService:GetTagged(tag) do
			if part.Name == name and part:IsA("BasePart") then
				return part.Position
			end
		end
	end
	return nil
end

-- The districts a job starts and ends in.
local function districtsOf(contract: Types.Contract): { District }
	local list = {}
	for _, name in { contract.pickupName, contract.dropoffName } do
		local position = pointAt(name)
		local district = position and districtAt(position)
		if district and not table.find(list, district) then
			table.insert(list, district)
		end
	end
	return list
end

local function onDelivered(player: Player, contract: Types.Contract, paid: number)
	local side = sideOf(player)
	if not side or contract.starter then
		return
	end
	local kind = JobKinds.of(contract.kind).Id
	local bonus = false
	for _, district in districtsOf(contract) do
		if district.holder and district.holder.id == side.id then
			bonus = true
		end
		earn(district, side, (CFG.Points :: any)[kind] or 10)
	end
	-- (paid upfront or in goods: a share of what that was worth)
	local worth = if contract.terms == "upfront" or contract.terms == "items" then contract.payout else paid
	local extra = math.round(worth * CFG.PayShare / 10) * 10
	if bonus and extra > 0 and EconomyService.grant(player, "dirty", extra, "turf") then
		notice:FireClient(player, "turfPay", `${extra} extra. It's your turf.`)
	end
end

-- Points for something done in a district that isn't a delivery (RivalYardService).
function TurfService.award(player: Player, id: string, points: number)
	local side = sideOf(player)
	for _, district in districts do
		if side and district.id == id then
			earn(district, side, points)
		end
	end
end

-- Sends one of them in, from the edge of the ring.
local function sendRook(district: District, crew: Crew)
	local angle = math.random() * math.pi * 2
	local from = district.spot + Vector3.new(math.cos(angle), 0, math.sin(angle)) * CFG.Radius * 0.5
	table.insert(crew.fighters, Fighters.make(from + Vector3.new(0, 3, 0), CFG.Radius * 0.6, {
		kind = ROOKS.Look,
		name = "Rook",
		health = ROOKS.Health,
		parent = workspace,
		accuracy = ROOKS.Accuracy,
		damage = ROOKS.Damage,
	}))
end

-- The players' side of a fight with them.
local function against(district: District): { Player }
	local fight, holder = district.fight, district.holder
	if not fight or not holder then
		return {}
	end
	local list = {}
	for _, player in membersOf(if holder.id == ROOKS.Id then fight.rival.id else holder.id) do
		if standing(player, district, CFG.Radius * 1.6) then
			table.insert(list, player)
		end
	end
	return list
end

-- Keeps their numbers up while there are any left to send.
local function fillCrew(district: District, crew: Crew)
	local now = os.clock()
	if crew.nextAt == 0 then
		crew.nextAt = now + ROOKS.Turf.ReturnSeconds
		for _ = 1, math.min(ROOKS.Turf.Most, ROOKS.Turf.Crew + ROOKS.Turf.PerPlayer * math.max(0, #against(district) - 1)) do
			sendRook(district, crew)
		end
	elseif crew.spares > 0 and now >= crew.nextAt and Fighters.standing(crew.fighters) < ROOKS.Turf.Crew then
		crew.spares -= 1
		crew.nextAt = now + ROOKS.Turf.ReturnSeconds
		sendRook(district, crew)
	end
end

-- Now and then they come for something a player syndicate holds, if it's quiet and any of its
-- members are free to answer.
local function mayAttack()
	local now = os.clock()
	if rooksPaused or not ROOKS.Enabled or now < attackAt then
		return
	end
	attackAt = now + 60
	if #Players:GetPlayers() > ROOKS.QuietPlayers then
		return
	end
	local options = {}
	for _, district in districts do
		if district.fight then
			return
		elseif district.holder and district.holder.id ~= ROOKS.Id then
			for _, player in membersOf(district.holder.id) do
				if able(player) and not JobService.isOnJob(player) and player:GetAttribute("Guide") ~= "active" then
					table.insert(options, district)
					break
				end
			end
		end
	end
	if #options > 0 then
		attackAt = now + ROOKS.Turf.AttackSeconds
		begin(options[math.random(#options)], rooks)
	end
end

local function step(now: number)
	for _, district in districts do
		local fight, holder = district.fight, district.holder
		if not fight or not holder then
			continue
		end
		local computer = fight.rival.id == ROOKS.Id
		if computer and #membersOf(holder.id) == 0 then
			-- (nobody left to fight them for it)
			endFight(district)
			continue
		elseif not computer and #membersOf(fight.rival.id) == 0 then
			-- they've all gone home
			send(district, "over", `{fight.rival.name} backed off. {district.name} is still yours.`)
			district.points[fight.rival.id] = nil
			endFight(district)
			continue
		end
		if fight.stage == "gather" then
			if now >= fight.endsAt then
				fight.stage, fight.endsAt = "fight", now + CFG.FightSeconds
			end
			send(district)
			continue
		end
		if fight.crew then
			fillCrew(district, fight.crew)
		end
		PvpRules.ring(inRing(holder.id, district), inRing(fight.rival.id, district), fight.scores)
		local winner = PvpRules.settled(fight.scores, now >= fight.endsAt)
		if winner == "rival" then
			send(district, "over", `{fight.rival.name} took {district.name}.`, `{district.name} is yours!`)
			take(district, fight.rival)
		elseif winner == "holder" then
			send(district, "over", `You held {district.name}.`, `{holder.name} held {district.name}.`)
			district.points[fight.rival.id] = nil
			endFight(district)
		else
			send(district)
		end
	end
end

-- In a fight's ring the two sides can hurt each other, whatever else they're up to.
local function allow(attacker: Player, victim: Player): boolean?
	for _, district in districts do
		local fight, holder = district.fight, district.holder
		if not fight or not holder or fight.stage ~= "fight" then
			continue
		end
		local a, b = OutfitService.idOf(attacker), OutfitService.idOf(victim)
		local rivals = (a == holder.id and b == fight.rival.id) or (b == holder.id and a == fight.rival.id)
		if rivals and standing(attacker, district, CFG.Radius * 1.6) and standing(victim, district, CFG.Radius * 1.6) then
			return true
		end
	end
	return nil
end

export type Row = {
	id: string,
	name: string,
	holder: string?,
	color: Color3?,
	mine: boolean,
	points: number,
	need: number,
	fighting: string?,
}

function TurfService.view(player: Player): { Row }
	local side = sideOf(player)
	local rows = {}
	for _, district in districts do
		table.insert(rows, {
			id = district.id,
			name = district.name,
			holder = if district.holder then district.holder.name else nil,
			color = if district.holder then district.holder.color else nil,
			mine = side ~= nil and district.holder ~= nil and district.holder.id == side.id,
			points = if side then district.points[side.id] or 0 else 0,
			need = CFG.Need,
			fighting = if district.fight then district.place else nil,
		})
	end
	return rows
end

function TurfService.init()
	if #RoadGraph.ids == 0 then
		RoadGraph.load()
	end
	for i, def in CFG.Districts do
		local center: Vector3?, size: Vector2? = nil, nil
		if def.Map then
			local low, high = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
			for _, node in RoadGraph.nodes do
				if table.find(def.Districts, node.district) then
					low, high = low:Min(node.position), high:Max(node.position)
				end
			end
			if low.X <= high.X then
				center = (low + high) / 2
				size = Vector2.new(high.X - low.X + MARGIN * 2, high.Z - low.Z + MARGIN * 2)
			end
		end
		districts[i] = { id = def.Id, name = def.Name, place = def.Spot, spot = pointAt(def.Spot) or Vector3.zero, center = center, size = size, points = {} }
	end
	PvpService.addGround({ allow = allow })
	JobService.onStatus(function(player, status, contract, details)
		if status == "delivered" and contract then
			onDelivered(player, contract, if details and (details :: any).paid then (details :: any).paid else 0)
		end
	end)
	Remotes.event("ClientReady").OnServerEvent:Connect(function(player)
		update:FireClient(player, "map", zones())
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			step(workspace:GetServerTimeNow())
			mayAttack()
		end
	end)
	-- the Rooks have some of it to begin with
	if ROOKS.Enabled then
		for _, district in districts do
			if table.find(ROOKS.Turf.Starts, district.id) then
				district.holder = rooks
			end
		end
	end
	RunService.Heartbeat:Connect(function(dt)
		for _, district in districts do
			local crew = district.fight and district.fight.crew
			if crew and #crew.fighters > 0 then
				local targets = against(district)
				for _, fighter in crew.fighters do
					Fighters.step(fighter, dt, targets)
				end
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsRivals)
---------------------------------------------------------------------------------------------------

function TurfService.debugDistrict(id: string): any
	for _, district in districts do
		if district.id == id then
			return district
		end
	end
	return nil
end

function TurfService.debugEarn(player: Player, id: string, points: number)
	local side = sideOf(player)
	if side then
		earn(TurfService.debugDistrict(id), side, points)
	end
end

function TurfService.debugStep(now: number)
	step(now)
end

-- The Rooks hold that one, or (nil) come for whatever they can.
function TurfService.debugRooks(id: string?)
	if id then
		TurfService.debugDistrict(id).holder = rooks
	else
		rooksPaused, attackAt = false, 0
		mayAttack()
	end
end

function TurfService.debugReset()
	rooksPaused = true
	for _, district in districts do
		send(district, "over", "Called off.", "Called off.")
		endFight(district)
		district.holder = nil
		table.clear(district.points)
	end
	update:FireAllClients("map", {})
end

return TurfService
