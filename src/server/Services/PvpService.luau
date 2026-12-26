--!strict
-- Players against players. Who can hurt whom is in Combat/PvpRules: only someone carrying high-risk
-- cargo, wanted, or who's attacked somebody lately is fair game, and only for those who are at least
-- Runners, away from safe places. This gathers the facts, does the damage CombatService asks about,
-- and settles knockouts:
--
--   money    a share of the dirty cash they carried goes to whoever did it (never the bank, cars or
--            gear), and a share of their Bounty on top, up to a limit for the winner's rank. Not for
--            someone well below them, or the same person more than a few times a day
--   cargo    a high-risk load is dropped where they fell, for anyone to take (JobService: takeCargo)
--   waking   nobody can touch them for a while
--
-- Also here: vests, smoke, a stun baton's slowing, and cars that stall when they're shot up.
-- For the client (PvpController): the player attributes PvpFair (why they're fair game), PvpSafe,
-- ProtectedUntil and Vest, and the "PvpUpdate" event.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Analytics = require(script.Parent.Parent.Analytics)
local PvpRules = require(script.Parent.Parent.Combat.PvpRules)
local BountyService = require(script.Parent.BountyService)
local CombatService = require(script.Parent.CombatService)
local EconomyService = require(script.Parent.EconomyService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local OutfitService = require(script.Parent.OutfitService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)

local CFG = Config.Pvp
local SMOKE = Config.Weapons.Smoke
-- how slowly someone moves who's been hit with a stun baton
local STUNNED_SPEED = 5

local PvpService = {}

local update = Remotes.event("PvpUpdate")
local notice = Remotes.event("Notice")

-- os.clock() times
local attackerUntil: { [Player]: number } = {}
local protectedUntil: { [Player]: number } = {}
local lastBlocked: { [Player]: number } = {}
-- who dealt the blow that put each player down
local downedBy: { [Player]: Player } = {}
local cars: { [Model]: { hits: number, lastHit: number, stalledUntil: number? } } = {}
local clouds: { { position: Vector3, untilTime: number } } = {}
local safeSpots: { { position: Vector3, radius: number } } = {}
-- Places with rules of their own (a fight over turf, the arena). `allow`: whether one can hurt the
-- other there (nil: the usual rules). `friendly`: nothing's at stake, so a vest doesn't count and
-- nobody becomes an attacker; `down` is told instead of anyone being knocked out.
export type Ground = {
	allow: (attacker: Player, victim: Player) -> boolean?,
	friendly: boolean?,
	down: ((attacker: Player, victim: Player) -> ())?,
	-- a count of a market item to go by instead of what they own (nil: what they own)
	count: ((player: Player, item: string) -> number?)?,
}
local grounds: { Ground } = {}
-- told about every knockout: (attacker, victim, how much was taken, whether it paid)
local downListeners: { (Player, Player, number, boolean) -> () } = {}

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. (string.gsub(text, "^,", ""))
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

function PvpService.isSafe(position: Vector3): boolean
	for _, spot in safeSpots do
		if (spot.position - position).Magnitude <= spot.radius then
			return true
		end
	end
	return false
end

-- On the same job, or in the same syndicate.
function PvpService.allies(a: Player, b: Player): boolean
	local hostA, hostB = PartnerService.hostOf(a) or a, PartnerService.hostOf(b) or b
	if hostA == hostB then
		return true
	end
	local outfit = OutfitService.idOf(a)
	return outfit ~= "" and outfit == OutfitService.idOf(b)
end

local function rankOf(player: Player): number
	return PvpRules.rankIndex(ProgressionService.rank(player).Id)
end

-- Why the player's fair game, if they are (riding with a high-risk load counts).
function PvpService.fair(player: Player): PvpRules.Why?
	local host = PartnerService.hostOf(player)
	return PvpRules.fair(
		-- (a hot drop's crate counts too: Events/HotDrop)
		player:GetAttribute("HotCrate") == true or JobService.carriesHighRisk(player) or (host ~= nil and JobService.carriesHighRisk(host)),
		HeatService.isWanted(player),
		(attackerUntil[player] or 0) > os.clock(),
		-- (PriceService)
		player:GetAttribute("Price") ~= nil
	)
end

local function sideOf(player: Player): PvpRules.Side
	local root = rootOf(player)
	return {
		rank = rankOf(player),
		jailed = player:GetAttribute("Jailed") ~= nil and player:GetAttribute("Jailed") ~= false,
		safe = root ~= nil and PvpService.isSafe(root.Position),
		protected = (protectedUntil[player] or 0) > os.clock(),
		fair = PvpService.fair(player),
	}
end

function PvpService.addGround(ground: Ground)
	table.insert(grounds, ground)
end

-- The place whose rules go for these two, and what it says.
local function groundOf(attacker: Player, victim: Player): (Ground?, boolean?)
	for _, ground in grounds do
		local allowed = ground.allow(attacker, victim)
		if allowed ~= nil then
			return ground, allowed
		end
	end
	return nil, nil
end

-- Whether the attacker can hurt the victim right now, and if not, why.
function PvpService.canHurt(attacker: Player, victim: Player): (boolean, string?)
	if attacker == victim then
		return false, nil
	elseif attacker:GetAttribute("OnDuty") then
		return false, "Officers make arrests"
	elseif victim:GetAttribute("InScene") or attacker:GetAttribute("InScene") then
		return false, "They're talking to somebody"
	end
	local _, allowed = groundOf(attacker, victim)
	if allowed ~= nil then
		return allowed, nil
	end
	return PvpRules.canHurt(sideOf(attacker), sideOf(victim), PvpService.allies(attacker, victim))
end

local function blocked(attacker: Player, why: string?)
	local now = os.clock()
	if why and now - (lastBlocked[attacker] or -math.huge) > 1.5 then
		lastBlocked[attacker] = now
		update:FireClient(attacker, "blocked", why)
	end
end

local function vestOf(player: Player): number
	return (player:GetAttribute("Vest") :: number?) or 0
end

local function setVest(player: Player, left: number)
	player:SetAttribute("Vest", if left > 0 then math.ceil(left) else nil)
	local character = player.Character
	local worn = character and character:FindFirstChild("ArmorVest")
	if left <= 0 and worn then
		worn:Destroy()
	end
end

-- The attacker is somebody's enemy now (unless they were hitting back).
local function markAttacker(attacker: Player, victim: Player)
	if (attackerUntil[victim] or 0) <= os.clock() then
		attackerUntil[attacker] = os.clock() + CFG.AggressorSeconds
	end
end

local function stun(humanoid: Humanoid, seconds: number)
	humanoid.WalkSpeed = STUNNED_SPEED
	local token = os.clock()
	humanoid:SetAttribute("Stunned", token)
	task.delay(seconds, function()
		if humanoid.Parent and humanoid:GetAttribute("Stunned") == token then
			humanoid:SetAttribute("Stunned", nil)
			-- (0: the police have them)
			if humanoid.WalkSpeed == STUNNED_SPEED then
				humanoid.WalkSpeed = Config.Movement.WalkSpeed
			end
		end
	end)
end

-- Hurts the victim, if the rules allow it. Returns whether they did.
function PvpService.hurt(attacker: Player, victim: Player, damage: number, weapon: Weapons.Def): boolean
	local ok, why = PvpService.canHurt(attacker, victim)
	if not ok then
		blocked(attacker, why)
		return false
	end
	local humanoid = victim.Character and victim.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local ground = groundOf(attacker, victim)
	if ground and ground.friendly then
		local over = humanoid.Health - damage <= 0
		if weapon.StunSeconds > 0 then
			stun(humanoid, weapon.StunSeconds)
		end
		local at = rootOf(attacker)
		update:FireClient(victim, "hurt", if at then at.Position else nil, attacker.DisplayName)
		update:FireClient(attacker, "hit", over)
		if not over then
			humanoid:TakeDamage(damage)
		elseif ground.down then
			ground.down(attacker, victim)
		end
		return true
	end
	if not ground then
		markAttacker(attacker, victim)
	end
	if not ground and rankOf(attacker) - rankOf(victim) >= CFG.RankGap then
		HeatService.add(attacker, CFG.BullyHeat)
	end
	local vest = vestOf(victim)
	local through, left = PvpRules.armor(damage, vest)
	if left ~= vest then
		setVest(victim, left)
	end
	if weapon.StunSeconds > 0 and humanoid.SeatPart == nil then
		stun(humanoid, weapon.StunSeconds)
	end
	local down = humanoid.Health - through <= 0
	if down then
		downedBy[victim] = attacker
		humanoid:SetAttribute("KnockedOutBy", attacker.UserId)
	end
	local from = rootOf(attacker)
	update:FireClient(victim, "hurt", if from then from.Position else nil, attacker.DisplayName)
	update:FireClient(attacker, "hit", down)
	if through > 0 then
		humanoid:TakeDamage(through)
	end
	return true
end

-- Settles a knockout, if a player did it (CombatService asks as they go down). Returns whether one did.
local function onDown(victim: Player): boolean
	local attacker = downedBy[victim]
	downedBy[victim] = nil
	if not attacker or attacker.Parent ~= Players then
		return false
	end
	local data, theirs = PlayerDataService.get(attacker), PlayerDataService.get(victim)
	local today = os.time() // 86400
	local before = if data then PvpRules.paidToday(data.pvpPaid, victim.UserId, today) else math.huge
	local pays = PvpRules.pays(rankOf(attacker), rankOf(victim), before)
	local took, bounty = 0, 0
	if pays and data then
		took, bounty = PvpRules.knockout(ProgressionService.rank(attacker).Id, EconomyService.balance(victim, "dirty"), if theirs then BountyService.netWorth(theirs) else 0)
		took = EconomyService.take(victim, "dirty", took, "knockout")
		if took + bounty > 0 then
			EconomyService.grant(attacker, "dirty", took + bounty, "knockout")
			PvpRules.countPaid(data.pvpPaid, victim.UserId, today)
		end
	end
	local won = took + bounty
	local lost = if took > 0 then ` and took {money(took)}` else ""
	local left = CFG.PaysPerDay - before - 1
	notice:FireClient(victim, "ko", `Knocked out! {attacker.DisplayName} got you{lost}. You'll wake up at the motel.`)
	notice:FireClient(attacker, "pvpWin", if won > 0
		then `You knocked out {victim.DisplayName}: +{money(won)}{if bounty > 0 then ` ({money(bounty)} for their bounty)` else ""}. {if left > 0 then `They'll pay {left} more {if left == 1 then "time" else "times"} today.` else "That's all they'll pay today."}`
		elseif not pays and before >= CFG.PaysPerDay then `You knocked out {victim.DisplayName}. They've paid you {CFG.PaysPerDay} times today, so nothing more until tomorrow.`
		elseif not pays then `You knocked out {victim.DisplayName}. Picking on a small-timer pays nothing.`
		else `You knocked out {victim.DisplayName}. They had nothing on them.`)
	Analytics.event(attacker, "PlayerKnockout", won, { ProgressionService.rank(attacker).Id, ProgressionService.rank(victim).Id })
	for _, listener in downListeners do
		task.spawn(listener, attacker, victim, won, pays)
	end
	return true
end

-- Runs `listener` for every player knocked out by another: who did it, to whom, what they made, and
-- whether it was a fair fight (not somebody well below them, or the same person all day).
function PvpService.onKnockout(listener: (attacker: Player, victim: Player, took: number, fair: boolean) -> ())
	table.insert(downListeners, listener)
end

---------------------------------------------------------------------------------------------------
-- Cars
---------------------------------------------------------------------------------------------------

local function stall(car: Model, seconds: number)
	local state = cars[car]
	if not state then
		state = { hits = 0, lastHit = 0 }
		cars[car] = state
	end
	state.stalledUntil = os.clock() + seconds
	car:SetAttribute("BrokenDown", true)
end

-- Stops a car's engine for a while (GadgetService).
function PvpService.stall(car: Model, seconds: number)
	stall(car, seconds)
end

-- The attacker has it in for the victim: they can be hit back.
function PvpService.provoke(attacker: Player, victim: Player)
	markAttacker(attacker, victim)
end

-- A shot at a car with someone fair game in it: it wears the car down until it stalls, and once the
-- car's stopped it gets through to them.
function PvpService.hitCar(attacker: Player, car: Model, damage: number, weapon: Weapons.Def)
	local tuning = Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
	local chassis = car.PrimaryPart
	if not tuning or not chassis or tuning.Kind == "plane" or car:GetAttribute("Sinking") then
		return
	end
	local target: Player? = nil
	for _, seat in car:GetChildren() do
		local occupant = if seat:IsA("Seat") or seat:IsA("VehicleSeat") then seat.Occupant else nil
		local rider = occupant and Players:GetPlayerFromCharacter(occupant.Parent :: Model)
		-- (the driver before anyone else)
		if rider and rider ~= attacker and (not target or seat:IsA("VehicleSeat")) and PvpService.canHurt(attacker, rider) then
			target = rider
		end
	end
	if not target then
		return
	end
	local state = cars[car]
	if not state then
		state = { hits = 0, lastHit = 0 }
		cars[car] = state
	end
	if state.stalledUntil or chassis.AssemblyLinearVelocity.Magnitude < CFG.SlowSpeed then
		PvpService.hurt(attacker, target, damage * CFG.ThroughShare, weapon)
		return
	end
	markAttacker(attacker, target)
	state.hits += weapon.CarHits
	state.lastHit = os.clock()
	-- clients show the damage (ShotEffects)
	local health = CFG.CarHealth * VehiclePhysics.factor(car, "CarHealth")
	car:SetAttribute("ShotDamage", math.min(1, state.hits / health))
	local root = rootOf(attacker)
	update:FireClient(target, "hurt", if root then root.Position else nil, attacker.DisplayName)
	update:FireClient(attacker, "hit", false)
	if state.hits >= health then
		stall(car, CFG.StallSeconds)
		notice:FireClient(target, "stalled", "They've shot your engine out. Get out, or hold them off until it starts.")
	end
end

local function updateCars(now: number)
	for car, state in cars do
		if not car.Parent then
			cars[car] = nil
		elseif state.stalledUntil then
			if now >= state.stalledUntil then
				cars[car] = nil
				car:SetAttribute("BrokenDown", false)
				car:SetAttribute("ShotDamage", 0)
			end
		elseif now - state.lastHit > CFG.MendSeconds then
			cars[car] = nil
			car:SetAttribute("ShotDamage", 0)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Vests and smoke
---------------------------------------------------------------------------------------------------

local function wearable(character: Model, torso: BasePart): Part
	local vest = Instance.new("Part")
	vest.Name = "ArmorVest"
	vest.Size = torso.Size * Vector3.new(1.08, 0.86, 1.28)
	vest.Color = Color3.fromRGB(46, 50, 62)
	vest.Material = Enum.Material.Fabric
	vest.CFrame = torso.CFrame * CFrame.new(0, 0.02, 0)
	local parts = { vest }
	local function detail(size: Vector3, at: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Name = "Detail"
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.Fabric
		p.CFrame = vest.CFrame * at
		p.Parent = vest
		table.insert(parts, p)
	end
	local s = vest.Size
	local pocket = Color3.fromRGB(66, 71, 86)
	for i = -1, 1 do
		detail(Vector3.new(s.X * 0.26, s.Y * 0.32, 0.16), CFrame.new(i * s.X * 0.3, -s.Y * 0.22, -s.Z / 2 - 0.06), pocket)
	end
	detail(Vector3.new(s.X * 0.86, s.Y * 0.1, 0.1), CFrame.new(0, s.Y * 0.16, -s.Z / 2 - 0.04), Color3.fromRGB(255, 176, 48))
	for _, x in { -0.32, 0.32 } do
		detail(Vector3.new(s.X * 0.2, 0.14, s.Z * 0.9), CFrame.new(x * s.X, s.Y / 2 + 0.05, 0), pocket)
	end
	for _, p in parts do
		p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = torso, p
		weld.Parent = p
	end
	vest.Parent = character
	return vest
end

-- Puts a vest on (MarketService: used from the phone).
function PvpService.wearVest(player: Player): (boolean, string?)
	local full = Config.Market.Items.vest.Armor
	if vestOf(player) >= full then
		return false, "You've got one on"
	end
	if player:GetAttribute("Arena") then
		return false, "Not in the arena"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local torso = character and character:FindFirstChild("UpperTorso") :: BasePart?
	if not character or not humanoid or humanoid.Health <= 0 or not torso then
		return false, "Not right now"
	end
	if not character:FindFirstChild("ArmorVest") then
		wearable(character, torso)
	end
	setVest(player, full)
	return true, nil
end

local function cloudAt(position: Vector3)
	local holder = Instance.new("Part")
	holder.Name = "SmokeCloud"
	holder.Anchored = true
	holder.CanCollide, holder.CanTouch, holder.CanQuery = false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.new(SMOKE.Radius * 1.3, 3, SMOKE.Radius * 1.3)
	holder.CFrame = CFrame.new(position + Vector3.new(0, 2, 0))
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(226, 228, 232), Color3.fromRGB(176, 180, 190))
	smoke.LightInfluence = 1
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(0.3, 13), NumberSequenceKeypoint.new(1, 16) })
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.15, 0.1),
		NumberSequenceKeypoint.new(0.75, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(2.4, 3.4)
	smoke.Speed = NumberRange.new(1, 3)
	smoke.SpreadAngle = Vector2.new(60, 60)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-20, 20)
	smoke.Rate = 26
	smoke.Shape = Enum.ParticleEmitterShape.Sphere
	smoke.Parent = holder
	holder.Parent = workspace
	smoke:Emit(18)
	table.insert(clouds, { position = position, untilTime = os.clock() + SMOKE.Seconds })
	task.delay(SMOKE.Seconds - 2, function()
		smoke.Enabled = false
	end)
	Debris:AddItem(holder, SMOKE.Seconds + 2)
end

-- Throws a smoke can to land about where it's aimed. Returns whether they had one.
function PvpService.throw(player: Player, weapon: Weapons.Def, origin: Vector3, target: Vector3): boolean
	local data = PlayerDataService.get(player)
	local item = weapon.Item or ""
	local left = if data then data.inventory[item] or 0 else 0
	if not data or left < 1 then
		return false
	end
	data.inventory[item] = if left > 1 then left - 1 else nil
	local way = target - origin
	if way.Magnitude > weapon.Range then
		way = way.Unit * weapon.Range
	end
	local seconds = math.clamp(way.Magnitude / 62, 0.35, 1.5)
	local can = Instance.new("Part")
	can.Name = "SmokeCan"
	can.Shape = Enum.PartType.Cylinder
	can.Size = Vector3.new(1.1, 0.7, 0.7)
	can.Color = Color3.fromRGB(92, 108, 92)
	can.Material = Enum.Material.SmoothPlastic
	can.CanTouch, can.CanQuery = false, false
	-- (off cars, or it'd knock them about)
	can.CollisionGroup = "Default"
	can.CustomPhysicalProperties = PhysicalProperties.new(0.5, 1, 0.1)
	can.CFrame = CFrame.new(origin + way.Unit * 2.5)
	can.Parent = workspace
	can.AssemblyLinearVelocity = way / seconds + Vector3.new(0, workspace.Gravity * seconds / 2, 0)
	can.AssemblyAngularVelocity = Vector3.new(9, 4, 12)
	Debris:AddItem(can, 6)
	task.delay(seconds + 0.15, function()
		if can.Parent then
			cloudAt(can.Position)
			task.delay(1, function()
				can:Destroy()
			end)
		end
	end)
	CombatService.refreshGear(player)
	Analytics.event(player, "ItemUsed", 1, { item })
	return true
end

-- How well anyone but a player can aim at someone there.
function PvpService.cover(position: Vector3): number
	for _, cloud in clouds do
		if (cloud.position - position).Magnitude <= SMOKE.Radius then
			return SMOKE.NpcAccuracy
		end
	end
	return 1
end

---------------------------------------------------------------------------------------------------

-- Whether `robber` can walk off with the load `holder` dropped, and if not, why.
local function canRob(robber: Player, holder: Player): (boolean, string?)
	local least = PvpRules.rankIndex(CFG.MinRank)
	if not CFG.Enabled or robber:GetAttribute("Jailed") then
		return false, "Leave it"
	elseif PvpService.allies(robber, holder) then
		return false, `It's {holder.DisplayName}'s. They're with you.`
	elseif rankOf(robber) < least then
		return false, `That's trouble. Come back when you're a {Config.Progression.Ranks[least].Name}.`
	elseif rankOf(robber) - rankOf(holder) >= CFG.RankGap then
		return false, "Robbing small-timers? Nobody would buy it off you."
	end
	return true, nil
end

local function findSafeSpots()
	table.clear(safeSpots)
	for tag, radius in CFG.Safe do
		for _, part in CollectionService:GetTagged(tag) do
			if part:IsA("BasePart") then
				table.insert(safeSpots, { position = part.Position, radius = radius })
			end
		end
	end
	for _, spawn in workspace:GetDescendants() do
		if spawn:IsA("SpawnLocation") then
			table.insert(safeSpots, { position = spawn.Position, radius = CFG.SafeSpawn })
		end
	end
end

local function tick()
	local now = os.clock()
	for i = #clouds, 1, -1 do
		if now > clouds[i].untilTime then
			table.remove(clouds, i)
		end
	end
	updateCars(now)
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		-- (a Courier can't be touched, whatever they do)
		local fair = if rankOf(player) >= PvpRules.rankIndex(CFG.MinRank) then PvpService.fair(player) else nil
		player:SetAttribute("PvpFair", fair)
		player:SetAttribute("PvpSafe", if fair and root and PvpService.isSafe(root.Position) then true else nil)
		CombatService.refreshGear(player)
	end
end

function PvpService.init()
	findSafeSpots()
	CombatService.setPvp({
		hurt = PvpService.hurt,
		hitCar = PvpService.hitCar,
		throw = PvpService.throw,
		cover = PvpService.cover,
		down = onDown,
		count = function(player, item)
			for _, ground in grounds do
				local count = if ground.count then ground.count(player, item) else nil
				if count then
					return count
				end
			end
			local data = PlayerDataService.get(player)
			return if data then data.inventory[item] or 0 else 0
		end,
	})
	JobService.setRobbing(canRob)

	local function onPlayer(player: Player)
		local function onCharacter()
			protectedUntil[player] = os.clock() + CFG.ProtectSeconds
			player:SetAttribute("ProtectedUntil", workspace:GetServerTimeNow() + CFG.ProtectSeconds)
			player:SetAttribute("Vest", nil)
			attackerUntil[player] = nil
			downedBy[player] = nil
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter()
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		attackerUntil[player] = nil
		protectedUntil[player] = nil
		lastBlocked[player] = nil
		downedBy[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			tick()
		end
	end)
end

-- Nobody can touch them for a moment (back from the arena).
function PvpService.protect(player: Player)
	protectedUntil[player] = os.clock() + CFG.ProtectSeconds
	player:SetAttribute("ProtectedUntil", workspace:GetServerTimeNow() + CFG.ProtectSeconds)
end

-- No more waking-up protection, being an attacker, or knockouts remembered. Tests only.
function PvpService.debugReset(player: Player)
	protectedUntil[player] = nil
	attackerUntil[player] = nil
	local data = PlayerDataService.get(player)
	if data then
		data.pvpPaid = { day = 0, counts = {} }
	end
	setVest(player, 0)
end

-- Runs one check now instead of waiting for the next. Tests only.
function PvpService.debugTick()
	tick()
end

function PvpService.debugProtect(player: Player)
	protectedUntil[player] = os.clock() + CFG.ProtectSeconds
end

function PvpService.debugSafeSpots(): number
	return #safeSpots
end

return PvpService
