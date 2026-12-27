--!strict
-- Minimal shooting, kept stylized for a Mild maturity rating: hitscan shots with tracer and spark
-- effects, no blood, and players who drop to 0 health are "knocked out" and respawn.
-- Every player gets a pistol; it works on foot, and from the passenger seat of a partner's car
-- (shared: SeatShooting). The rest of the gear (Shared/Weapons) comes from the black market. Shots
-- are validated and resolved on the server; whether they can hurt a player is up to PvpService.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local GearTools = require(script.Parent.Parent.Combat.GearTools)
local HeatService = require(script.Parent.HeatService)

local PISTOL = Config.Weapons.Pistol

type GunState = {
	ammo: number,
	lastShot: number,
	reloading: boolean,
	-- automatics: when anyone last heard it (os.clock), and hits on cars short of a whole one
	heardAt: number,
	carWear: number,
}

local CombatService = {}

local states: { [Player]: { [string]: GunState } } = {}
-- when each player put their eye to a scope (os.clock)
local scopedAt: { [Player]: number } = {}
local copHitListeners: { (car: Model, shooter: Player) -> () } = {}
-- every shot a player fires: where from, and what it hit (witnesses, security cameras)
local shotListeners: { (player: Player, origin: Vector3, result: RaycastResult?) -> () } = {}
local knockoutHandler: ((player: Player) -> boolean)? = nil
-- other knockout handlers (the hit squads), asked when the police one doesn't claim it
local extraKnockoutHandlers: { (player: Player) -> boolean } = {}
-- every car a player's shot hits (hit squads: RetaliationService)
local carHitListeners: { (car: Model, shooter: Player) -> () } = {}
-- told when a player hurts somebody who isn't one
local foeHitListeners: { (foe: Model, attacker: Player) -> () } = {}
-- every shot that hits the police helicopter, and how many hits it counts as
local craftHitListeners: { (craft: Model, shooter: Player, hits: number) -> () } = {}

-- who shares the heat from a player's gunfire, if anyone (PartnerService)
local heatMate: ((player: Player) -> { Player })? = nil
local rng = Random.new()

-- Players against players (PvpService): hurting one if the rules allow it (whether it did), a hit on
-- a car that may have one in it, throwing something (whether it was), how well NPCs can aim at
-- someone there, and how many of a market item a player has.
export type PvpHooks = {
	hurt: (attacker: Player, victim: Player, damage: number, weapon: Weapons.Def) -> boolean,
	hitCar: (attacker: Player, car: Model, damage: number, weapon: Weapons.Def) -> (),
	throw: (player: Player, weapon: Weapons.Def, origin: Vector3, target: Vector3) -> boolean,
	cover: (position: Vector3) -> number,
	count: (player: Player, item: string) -> number,
	-- they've gone down: whether another player did it (and it's been settled)
	down: (player: Player) -> boolean,
}
local pvp: PvpHooks? = nil

-- The gun shop (GunShopService): the finish on a player's gun, and what a shot hits on its range (the
-- target, whether it went down, and whether that was to its head).
local finishOf: ((player: Player, weaponId: string) -> string?)? = nil
local rangeHit: ((player: Player, instance: BasePart, damage: number, at: Vector3, headTimes: number) -> (Model?, boolean, boolean))? = nil
-- how far behind its rate an automatic can fall and still catch up, so shots that arrive bunched up
-- count, and how often its noise is a new one
local AUTO_SLACK = 0.26
local AUTO_NOISE = 0.5

local shotFired = Remotes.event("ShotFired")
local notice = Remotes.event("Notice")
local swungEvent = Remotes.event("Swung")
local hitLanded = Remotes.event("HitLanded")

-- What one shot did to each thing it hit, for whoever fired it: numbers and a mark (TargetController).
-- (`head`: any of it was to the head)
type Hit = { at: Vector3, amount: number, down: boolean, kind: string, head: boolean? }
type Hits = { [Model]: Hit }

local function tell(player: Player, hits: Hits)
	for model, hit in hits do
		hitLanded:FireClient(player, model, hit.at, hit.amount, hit.down, hit.kind, hit.head)
	end
end

-- The gun's state for this player (made the first time it's asked for).
local function stateOf(player: Player, weapon: Weapons.Def): GunState?
	local mine = states[player]
	if not mine then
		return nil
	end
	local state = mine[weapon.Id]
	if not state then
		state = { ammo = weapon.MagazineSize, lastShot = 0, reloading = false, heardAt = -math.huge, carWear = 0 }
		mine[weapon.Id] = state
	end
	return state
end

local function toolNamed(player: Player, id: string): Tool?
	local character, backpack = player.Character, player:FindFirstChildOfClass("Backpack")
	local tool = (character and character:FindFirstChild(id)) or (backpack and backpack:FindFirstChild(id))
	return if tool and tool:IsA("Tool") then tool else nil
end

local function setAmmo(player: Player, weapon: Weapons.Def, state: GunState, ammo: number)
	state.ammo = ammo
	local tool = toolNamed(player, weapon.Id)
	if tool then
		tool:SetAttribute("Ammo", ammo)
	end
end

local function reload(player: Player)
	local _, weapon = Weapons.held(player.Character)
	local state = weapon and stateOf(player, weapon)
	if not weapon or not state or weapon.Kind ~= "gun" or state.reloading or state.ammo == weapon.MagazineSize then
		return
	end
	state.reloading = true
	player:SetAttribute("Reloading", true)
	local mine = states[player]
	task.delay(weapon.ReloadSeconds, function()
		-- (put away halfway through: it isn't loaded)
		if states[player] == mine and state.reloading then
			state.reloading = false
			player:SetAttribute("Reloading", false)
			setAmmo(player, weapon, state, weapon.MagazineSize)
		end
	end)
end

local function stopReload(player: Player, weapon: Weapons.Def)
	local mine = states[player]
	local state = mine and mine[weapon.Id]
	if state and state.reloading then
		state.reloading = false
		player:SetAttribute("Reloading", false)
	end
end

local function isNearPolice(position: Vector3): boolean
	local vehicles = workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return false
	end
	for _, car in vehicles:GetChildren() do
		if car:GetAttribute("VehicleType") == "Police" and car:IsA("Model") and car.PrimaryPart then
			if (car.PrimaryPart.Position - position).Magnitude <= PISTOL.NearPoliceRadius then
				return true
			end
		end
	end
	return false
end

-- The car a part belongs to, if any (cars carry a VehicleType attribute on their model), or the
-- police helicopter (a Craft one: HelicopterService).
local function vehicleOf(instance: Instance): Model?
	local model = instance:FindFirstAncestorOfClass("Model")
	while model do
		if model:GetAttribute("VehicleType") or model:GetAttribute("Craft") then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- Somewhere shots are nobody else's business: the arena, the gun shop's range, a rival's yard in
-- Slackwater (RivalYardService), where the police don't bother going.
local function indoors(player: Player): boolean
	return player:GetAttribute("Arena") ~= nil or player:GetAttribute("Range") == true or player:GetAttribute("RivalYard") ~= nil
end

-- Heat from shooting, for the player and whoever they're working with.
local function addHeat(player: Player, amount: number)
	if indoors(player) then
		return
	end
	HeatService.add(player, amount)
	for _, mate in if heatMate then heatMate(player) else {} do
		HeatService.add(mate, amount)
	end
end

-- What a shot (or a swing) did to `instance`: whoever it belongs to is hurt, if the rules allow it.
-- Returns whether it hit somebody, and the car it hit. `at` is where, for `hits`.
local function strike(player: Player, weapon: Weapons.Def, instance: BasePart, damage: number, at: Vector3, hits: Hits, head: boolean?): (boolean, Model?)
	local model = instance:FindFirstAncestorOfClass("Model")
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if model and humanoid then
		-- contacts and collectors (Jobs/Avatars) can't be hurt
		if model:GetAttribute("Npc") or humanoid.Health <= 0 then
			return false, nil
		end
		local victim = Players:GetPlayerFromCharacter(model)
		local before = humanoid.Health
		if victim then
			if pvp == nil or not pvp.hurt(player, victim, damage, weapon) then
				return false, nil
			end
		else
			humanoid:TakeDamage(damage)
			for _, listener in foeHitListeners do
				listener(model, player)
			end
		end
		local hit = hits[model] or { at = at, amount = 0, down = false, kind = "person" }
		hit.amount += before - math.max(0, humanoid.Health)
		hit.down = humanoid.Health <= 0
		hit.head = hit.head or head
		hits[model] = hit
		return true, nil
	end
	return false, vehicleOf(instance)
end

-- One shot's effect on a car, however many pellets of it hit.
local function wearCar(player: Player, weapon: Weapons.Def, car: Model, damage: number, first: boolean)
	if weapon.CarHits <= 0 then
		return
	end
	if car:GetAttribute("Craft") then
		if first then
			addHeat(player, PISTOL.HeatForHittingCop)
		end
		for _, listener in craftHitListeners do
			listener(car, player, weapon.CarHits)
		end
		return
	end
	-- (a burst counts once with the police and the syndicates)
	if not first then
		if pvp then
			pvp.hitCar(player, car, damage, weapon)
		end
		return
	end
	-- (seats and wheels belong to the car model)
	if car:GetAttribute("VehicleType") == "Police" then
		addHeat(player, PISTOL.HeatForHittingCop)
		for _, listener in copHitListeners do
			task.spawn(listener, car, player)
		end
	end
	for _, listener in carHitListeners do
		task.spawn(listener, car, player)
	end
	if pvp then
		pvp.hitCar(player, car, damage, weapon)
	end
end

-- The same, and how much of it that used up (in hundredths), for `hits`.
local function strikeCar(player: Player, weapon: Weapons.Def, car: Model, damage: number, first: boolean, at: Vector3, hits: Hits)
	local before = (car:GetAttribute("ShotDamage") :: number?) or 0
	wearCar(player, weapon, car, damage, first)
	local worn = ((car:GetAttribute("ShotDamage") :: number?) or 0) - before
	if worn > 0 then
		hits[car] = { at = at, amount = worn * 100, down = before + worn >= 1, kind = "car" }
	end
end

-- Whoever's nearest in front of the player gets it.
local function swing(player: Player, weapon: Weapons.Def, character: Model, target: Vector3)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local flat = (target - root.Position) * Vector3.new(1, 0, 1)
	local facing = if flat.Magnitude > 0.5 then flat.Unit else root.CFrame.LookVector
	local best: BasePart?, bestDistance = nil, weapon.Range
	local bodies: { Instance } = CollectionService:GetTagged("Fighter")
	for _, other in Players:GetPlayers() do
		if other ~= player and other.Character then
			table.insert(bodies, other.Character)
		end
	end
	for _, body in bodies do
		local theirs = body:FindFirstChild("HumanoidRootPart") :: BasePart?
		if theirs then
			local offset = theirs.Position - root.Position
			local level = offset * Vector3.new(1, 0, 1)
			if offset.Magnitude <= bestDistance and (level.Magnitude < 2 or level.Unit:Dot(facing) > 0.45) then
				best, bestDistance = theirs, offset.Magnitude
			end
		end
	end
	local hit = false
	if best then
		-- (not through a wall)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character, best.Parent :: Instance }
		if not workspace:Raycast(root.Position, best.Position - root.Position, params) then
			local hits: Hits = {}
			hit = strike(player, weapon, best, weapon.Damage, best.Position, hits)
			tell(player, hits)
		end
	end
	swungEvent:FireAllClients(character, if best and hit then best.Position else nil)
end

-- Sends one round on its way (the first of a burst, or a later one) and settles what it hits.
-- Returns whether it went off.
local function discharge(player: Player, weapon: Weapons.Def, state: GunState, character: Model, handle: BasePart, target: Vector3, from: unknown, round: number): boolean
	local seat, seatCar = SeatShooting.seatOf(player)
	local muzzle = handle:FindFirstChild("Muzzle") :: Attachment?
	local origin = if muzzle then muzzle.WorldPosition else handle.Position
	local direction = target - origin
	local ignore: { Instance } = { character }
	if seat and seatCar and typeof(from) == "Vector3" then
		origin = SeatShooting.origin(seat, seatCar)
		direction = target - from
		ignore = SeatShooting.ignored(character, seatCar)
	end
	setAmmo(player, weapon, state, state.ammo - 1)
	-- (also false for a direction that isn't a number)
	if not (direction.Magnitude >= 0.1 and direction.Magnitude < math.huge) then
		return false
	end
	direction = direction.Unit * weapon.Range
	-- (aiming down it keeps shots closer together)
	local loose = if player:GetAttribute("Aiming") then Config.Weapons.Aim.Spread else 1
	if seat then
		direction = SeatShooting.scatter(direction, SeatShooting.spread(seat.AssemblyLinearVelocity.Magnitude) * loose, rng)
	elseif weapon.Scoped and os.clock() - (scopedAt[player] or math.huge) < weapon.SteadySeconds then
		direction = SeatShooting.scatter(direction, weapon.HipSpread, rng)
	elseif round > 1 or weapon.Auto then
		direction = SeatShooting.scatter(direction, weapon.Spread * loose, rng)
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	-- where each pellet went, for the clients: position, whether it hit someone, the car it hit
	local first: RaycastResult?
	local shots: { { hit: Vector3, person: boolean, car: Model? } } = {}
	local cars: { [Model]: { damage: number, at: Vector3 } } = {}
	local hits: Hits = {}
	for i = 1, weapon.Pellets do
		local way = if i == 1 then direction else SeatShooting.scatter(direction, weapon.Spread * loose, rng)
		local result = workspace:Raycast(origin, way, params)
		local person, car = false, nil :: Model?
		if result then
			local damage = Weapons.damageAt(weapon, result.Distance)
			local target, down, plate = nil :: Model?, false, false
			if rangeHit and player:GetAttribute("Range") then
				target, down, plate = rangeHit(player, result.Instance, damage, result.Position, weapon.Head)
			end
			if target then
				local hit = hits[target] or { at = result.Position, amount = 0, down = false, kind = "target" }
				hit.amount += if plate then damage * weapon.Head else damage
				hit.down = hit.down or down
				hit.head = hit.head or plate
				hits[target] = hit
			else
				local head = Weapons.isHead(result.Instance, result.Position)
				person, car = strike(player, weapon, result.Instance, if head then damage * weapon.Head else damage, result.Position, hits, head)
			end
			if car then
				local on = cars[car] or { damage = 0, at = result.Position }
				on.damage += damage
				cars[car] = on
			end
		end
		if i == 1 then
			first = result
		end
		table.insert(shots, { hit = if result then result.Position else origin + way, person = person, car = car })
	end
	for car, on in cars do
		local whole = round == 1
		if weapon.Auto then
			-- (its little rounds add up to a hit now and then)
			state.carWear += weapon.CarHits
			whole = state.carWear >= 1
			state.carWear -= if whole then 1 else 0
		end
		strikeCar(player, weapon, car, on.damage, whole, on.at, hits)
	end

	-- (a burst is one noise)
	if round == 1 then
		addHeat(player, if isNearPolice(origin) then PISTOL.HeatPerShotNearPolice * (if weapon.Auto then 0.25 else 1) elseif seat then math.min(PISTOL.Seat.HeatPerShot, weapon.HeatPerShot * 0.4) else weapon.HeatPerShot)
	end
	local main = shots[1]
	tell(player, hits)
	shotFired:FireAllClients(origin, main.hit, main.person, character, if main.car then "car" else nil, main.car, if #shots > 1 then shots else nil)
	player:SetAttribute("LastShot", workspace:GetServerTimeNow())
	local now = os.clock()
	if round == 1 and not indoors(player) and (not weapon.Auto or now - state.heardAt >= AUTO_NOISE) then
		state.heardAt = now
		for _, listener in shotListeners do
			task.spawn(listener, player, origin, first)
		end
	end

	if state.ammo <= 0 then
		reload(player)
	end
	return true
end

-- `from`: from a car seat, where the shot left from on the player's own screen. Only the way from
-- there to `target` counts: at speed, the car has moved on by the time this gets here.
local function onFire(player: Player, target: unknown, from: unknown)
	if typeof(target) ~= "Vector3" or target ~= target or player:GetAttribute("Jailed") then
		return
	end
	local character = player.Character
	local tool, weapon = Weapons.held(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local handle = tool and tool:FindFirstChild("Handle") :: BasePart?
	if not tool or not weapon or not humanoid or not handle or not character then
		return
	end
	local state = stateOf(player, weapon)
	if not state then
		return
	end
	local seat = SeatShooting.seatOf(player)
	if humanoid.SeatPart ~= nil and (not seat or not weapon.FromSeat or typeof(from) ~= "Vector3" or from ~= from) then
		return
	end
	if humanoid.Health <= 0 or state.reloading then
		return
	end
	local now = os.clock()
	-- small tolerance for network jitter
	if now - state.lastShot < (if weapon.Auto then weapon.FireInterval - 0.02 else weapon.FireInterval * 0.85) then
		return
	end
	if weapon.Kind == "melee" then
		state.lastShot = now
		swing(player, weapon, character, target)
		return
	elseif weapon.Kind == "throw" then
		state.lastShot = now
		if pvp and pvp.throw(player, weapon, handle.Position, target) then
			swungEvent:FireAllClients(character, nil)
		end
		return
	end
	if state.ammo <= 0 then
		reload(player)
		return
	end
	-- (an automatic's next is due from when this one was, however late it came)
	state.lastShot = if weapon.Auto then math.max(state.lastShot + weapon.FireInterval, now - AUTO_SLACK) else now
	if not discharge(player, weapon, state, character, handle, target, from, 1) then
		return
	end
	-- the rest of a burst, as long as it's still in hand
	for round = 2, weapon.Burst do
		task.delay(weapon.Gap * (round - 1), function()
			if states[player] and states[player][weapon.Id] == state and state.ammo > 0 and not state.reloading and tool.Parent == character and humanoid.Health > 0 then
				discharge(player, weapon, state, character, handle, target, from, round)
			end
		end)
	end
end

-- Police shots at a wanted player on foot. Misses still show a tracer so it reads as a warning.
function CombatService.policeShoot(origin: Vector3, player: Player)
	CombatService.npcShoot(origin, player, Config.Police.ShootAccuracy, Config.Police.ShootDamage)
end

-- A shot from an NPC (police, a hit squad) at a player on foot, stylized like every other shot.
-- Returns whether it hit them.
function CombatService.npcShoot(origin: Vector3, player: Player, baseAccuracy: number, damage: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	-- moving targets are harder to hit
	local speed = root.AssemblyLinearVelocity.Magnitude
	local accuracy = baseAccuracy * (if speed > 10 then 0.6 else 1) * (if pvp then pvp.cover(root.Position) else 1)
	local hit = math.random() < accuracy
	local aim = root.Position
	if not hit then
		aim += Vector3.new(math.random(-6, 6), math.random(-2, 4), math.random(-6, 6))
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local vehicles = workspace:FindFirstChild("Vehicles")
	params.FilterDescendantsInstances = if vehicles then { vehicles } else {}
	local direction = (aim - origin).Unit * (Config.Police.ShootRange + 20)
	local result = workspace:Raycast(origin, direction, params)
	local hitPosition = if result then result.Position else origin + direction
	local hitCharacter = false
	if hit and result and result.Instance:IsDescendantOf(character :: Model) then
		humanoid:TakeDamage(damage)
		hitCharacter = true
	end
	local hitKind = if result and not hitCharacter and vehicleOf(result.Instance) then "car" else nil
	shotFired:FireAllClients(origin, hitPosition, hitCharacter, nil, hitKind)
	return hitCharacter
end

-- Runs `listener` whenever a player's shot hits a car (any car; police cars also go to onCopHit).
function CombatService.onCarHit(listener: (car: Model, shooter: Player) -> ())
	table.insert(carHitListeners, listener)
end

-- Runs `listener` whenever a player hurts one of the computer-run crews (Combat/Fighters).
function CombatService.onFoeHit(listener: (foe: Model, attacker: Player) -> ())
	table.insert(foeHitListeners, listener)
end

-- As if `attacker` had hurt `foe`. Tests only.
function CombatService.debugFoeHit(foe: Model, attacker: Player, damage: number)
	local humanoid = foe:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:TakeDamage(damage)
	end
	for _, listener in foeHitListeners do
		listener(foe, attacker)
	end
end

-- As if `shooter` had shot `car` (tells the car-hit listeners). Tests only.
function CombatService.debugCarHit(car: Model, shooter: Player)
	for _, listener in carHitListeners do
		listener(car, shooter)
	end
end

-- Adds a knockout handler asked after the police one: true claims the knockout (its own notice
-- instead of the usual one).
function CombatService.addKnockoutHandler(handler: (player: Player) -> boolean)
	table.insert(extraKnockoutHandlers, handler)
end

-- Runs `listener` for every shot a player fires, with the muzzle's position and what the bullet
-- hit (nil for a miss).
function CombatService.onShot(listener: (player: Player, origin: Vector3, result: RaycastResult?) -> ())
	table.insert(shotListeners, listener)
end

-- Runs `listener` for every shot that hits the police helicopter.
function CombatService.onCraftHit(listener: (craft: Model, shooter: Player, hits: number) -> ())
	table.insert(craftHitListeners, listener)
end

function CombatService.onCopHit(listener: (car: Model, shooter: Player) -> ())
	table.insert(copHitListeners, listener)
end

-- Sets who shares the heat from a player's gunfire (nil: nobody).
function CombatService.setHeatMate(mate: (player: Player) -> { Player })
	heatMate = mate
end

-- As if the player had fired (validated like the real remote). Tests only.
function CombatService.debugFire(player: Player, target: unknown, from: unknown)
	onFire(player, target, from)
end

-- PoliceService claims knockouts of wanted players (they become arrests); returns true if handled.
function CombatService.setKnockoutHandler(handler: (player: Player) -> boolean)
	knockoutHandler = handler
end

function CombatService.setPvp(hooks: PvpHooks)
	pvp = hooks
end

function CombatService.setFinishOf(of: (player: Player, weaponId: string) -> string?)
	finishOf = of
end

-- Whether the player has this gun on them, for the one that everybody owns (GunShopService; the rest
-- come through the pvp hook's count).
local carriedOf: ((player: Player, weaponId: string) -> boolean)? = nil
function CombatService.setCarried(of: (player: Player, weaponId: string) -> boolean)
	carriedOf = of
end

function CombatService.setRange(hit: (player: Player, instance: BasePart, damage: number, at: Vector3, headTimes: number) -> (Model?, boolean, boolean))
	rangeHit = hit
end

-- Gives the player the tools for the gear they have on them, in order, and takes back what they've run out of.
function CombatService.refreshGear(player: Player)
	local character, backpack = player.Character, player:FindFirstChildOfClass("Backpack")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not backpack or not humanoid or humanoid.Health <= 0 or not states[player] then
		return
	end
	for _, weapon in Weapons.List do
		local count = if weapon.Item then (if pvp then pvp.count(player, weapon.Item) else 0) elseif carriedOf and not carriedOf(player, weapon.Id) then 0 else 1
		local tool = toolNamed(player, weapon.Id)
		if count > 0 and not tool then
			tool = GearTools.build(weapon, finishOf and finishOf(player, weapon.Id))
			local state = states[player][weapon.Id]
			if state and weapon.Kind == "gun" then
				(tool :: Tool):SetAttribute("Ammo", state.ammo)
			end
			(tool :: Tool).Parent = backpack
		elseif count <= 0 and tool then
			tool:Destroy()
			tool = nil
		end
		if tool and weapon.Kind == "gun" then
			GearTools.finish(tool, weapon.Id, finishOf and finishOf(player, weapon.Id))
		end
		if tool and weapon.Kind == "throw" and tool:GetAttribute("Left") ~= count then
			tool:SetAttribute("Left", count)
		end
	end
end

-- Every gun they have is loaded again (the arena, between rounds).
function CombatService.refill(player: Player)
	if not states[player] then
		return
	end
	states[player] = {}
	player:SetAttribute("Reloading", false)
	for _, weapon in Weapons.List do
		local tool = toolNamed(player, weapon.Id)
		if tool and weapon.Kind == "gun" then
			tool:SetAttribute("Ammo", weapon.MagazineSize)
		end
	end
	CombatService.refreshGear(player)
end

-- The player aims down their gun, or stops: everyone sees it held up (the Aiming attribute), and the
-- glint if it's through a scope (Scoped).
local function onScope(player: Player, on: unknown)
	local _, weapon = Weapons.held(player.Character)
	local aiming = on == true and weapon ~= nil and weapon.Kind == "gun" and not player:GetAttribute("Jailed")
	if aiming ~= (player:GetAttribute("Aiming") == true) then
		player:SetAttribute("Aiming", if aiming then true else nil)
	end
	local looking = on == true and weapon ~= nil and weapon.Scoped and not player:GetAttribute("Jailed")
	if looking ~= (scopedAt[player] ~= nil) then
		scopedAt[player] = if looking then os.clock() else nil
		player:SetAttribute("Scoped", if looking then true else nil)
	end
end

-- As if the player had. Tests only.
function CombatService.debugScope(player: Player, on: boolean)
	onScope(player, on)
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	states[player] = {}
	player:SetAttribute("Reloading", false)
	onScope(player, false)
	player:WaitForChild("Backpack")
	CombatService.refreshGear(player)
	character.ChildRemoved:Connect(function(child)
		local weapon = Weapons.get(child:GetAttribute("Weapon"))
		if weapon then
			stopReload(player, weapon)
			onScope(player, false)
		end
	end)
	humanoid.Died:Connect(function()
		-- (another player's doing comes first: the police don't get someone who was robbed)
		local handled = (pvp ~= nil and pvp.down(player)) or (knockoutHandler ~= nil and knockoutHandler(player))
		for _, extra in extraKnockoutHandlers do
			if handled then
				break
			end
			handled = extra(player)
		end
		if not handled then
			notice:FireClient(player, "ko", "Knocked out! You'll wake up at the motel.")
		end
	end)
end

function CombatService.init()
	Remotes.event("FireWeapon").OnServerEvent:Connect(onFire)
	Remotes.event("ReloadWeapon").OnServerEvent:Connect(reload)
	Remotes.event("Scope").OnServerEvent:Connect(onScope)

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		scopedAt[player] = nil
	end)
end

return CombatService
