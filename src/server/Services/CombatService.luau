--!strict
-- Minimal shooting, kept stylized for a Mild maturity rating: hitscan shots with tracer and spark
-- effects, no blood, and players who drop to 0 health are "knocked out" and respawn.
-- Every player gets a pistol; it works on foot, and from the passenger seat of a partner's car
-- (shared: SeatShooting). Shots are validated and resolved on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local HeatService = require(script.Parent.HeatService)

local WEAPON = Config.Weapons.Pistol
local TOOL_NAME = "Pistol"

type GunState = {
	ammo: number,
	lastShot: number,
	reloading: boolean,
}

local CombatService = {}

local states: { [Player]: GunState } = {}
local copHitListeners: { (car: Model, shooter: Player) -> () } = {}
-- every shot a player fires: where from, and what it hit (witnesses, security cameras)
local shotListeners: { (player: Player, origin: Vector3, result: RaycastResult?) -> () } = {}
local knockoutHandler: ((player: Player) -> boolean)? = nil
-- other knockout handlers (the hit squads), asked when the police one doesn't claim it
local extraKnockoutHandlers: { (player: Player) -> boolean } = {}
-- every car a player's shot hits (hit squads: RetaliationService)
local carHitListeners: { (car: Model, shooter: Player) -> () } = {}

-- who shares the heat from a player's gunfire, if anyone (PartnerService)
local heatMate: ((player: Player) -> { Player })? = nil
local rng = Random.new()

local shotFired = Remotes.event("ShotFired")
local notice = Remotes.event("Notice")

-- `moves`: on a Weld, whose C0 can be animated, rather than fixed in place.
local function gunPart(tool: Tool, handle: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, moves: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CFrame = handle.CFrame * offset
	if moves then
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = p
		weld.C0 = offset
		weld.Parent = p
	else
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = p
		weld.Parent = p
	end
	p.Parent = tool
	return p
end

-- Chunky, slightly toy-like pistol built from parts (a Blender mesh replaces it later).
local function buildPistol(): Tool
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "Pistol"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = CFrame.new(0, -0.45, 0.35)

	local body = Color3.fromRGB(58, 60, 70)
	local dark = Color3.fromRGB(34, 35, 42)
	-- the frame, with everything else welded to it
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 0.28, 1.75)
	handle.Color = body
	handle.Material = Enum.Material.SmoothPlastic
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Parent = tool

	local rake = CFrame.Angles(math.rad(-15), 0, 0)
	gunPart(tool, handle, "Grip", Vector3.new(0.4, 1.05, 0.55), CFrame.new(0, -0.62, 0.55) * rake, body)
	gunPart(tool, handle, "GripPanel", Vector3.new(0.46, 0.7, 0.36), CFrame.new(0, -0.6, 0.55) * rake, dark)
	gunPart(tool, handle, "Mag", Vector3.new(0.34, 0.16, 0.5), CFrame.new(0, -0.62, 0.55) * rake * CFrame.new(0, -0.58, 0), dark)
	gunPart(tool, handle, "Guard", Vector3.new(0.14, 0.1, 0.5), CFrame.new(0, -0.46, 0.02), body)
	gunPart(tool, handle, "GuardFront", Vector3.new(0.14, 0.36, 0.1), CFrame.new(0, -0.3, -0.25), body)
	gunPart(tool, handle, "Trigger", Vector3.new(0.1, 0.24, 0.1), CFrame.new(0, -0.24, 0.1) * CFrame.Angles(math.rad(20), 0, 0), dark)
	gunPart(tool, handle, "Barrel", Vector3.new(0.22, 0.22, 0.5), CFrame.new(0, 0.22, -0.8), dark)
	-- the slide, and what rides on it, are on Welds: clients run it back with each shot
	-- (ShootingAnimation)
	local slide = gunPart(tool, handle, "Slide", Vector3.new(0.46, 0.36, 1.9), CFrame.new(0, 0.28, 0), body:Lerp(Color3.new(1, 1, 1), 0.08), true)
	gunPart(tool, slide, "Stripe", Vector3.new(0.48, 0.12, 1.3), CFrame.new(0, -0.02, -0.25), Color3.fromRGB(255, 176, 48), true)
	gunPart(tool, slide, "Serrations", Vector3.new(0.49, 0.26, 0.3), CFrame.new(0, 0, 0.7), dark, true)
	gunPart(tool, slide, "FrontSight", Vector3.new(0.08, 0.1, 0.12), CFrame.new(0, 0.22, -0.85), Color3.fromRGB(255, 176, 48), true)
	gunPart(tool, slide, "RearSight", Vector3.new(0.3, 0.1, 0.12), CFrame.new(0, 0.22, 0.82), dark, true)

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0.22, -1.08)
	muzzle.Parent = handle
	-- where spent casings come out
	local port = Instance.new("Attachment")
	port.Name = "Port"
	port.Position = Vector3.new(0.25, 0.4, 0.1)
	port.Parent = handle

	tool:SetAttribute("Ammo", WEAPON.MagazineSize)
	tool:SetAttribute("MagazineSize", WEAPON.MagazineSize)
	return tool
end

local function getTool(player: Player): Tool?
	local character = player.Character
	local tool = character and character:FindFirstChild(TOOL_NAME)
	return if tool and tool:IsA("Tool") then tool else nil
end

local function setAmmo(player: Player, ammo: number)
	local state = states[player]
	state.ammo = ammo
	local tool = getTool(player) or (player:FindFirstChild("Backpack") and player.Backpack:FindFirstChild(TOOL_NAME))
	if tool then
		tool:SetAttribute("Ammo", ammo)
	end
end

local function reload(player: Player)
	local state = states[player]
	if not state or state.reloading or state.ammo == WEAPON.MagazineSize then
		return
	end
	state.reloading = true
	player:SetAttribute("Reloading", true)
	task.delay(WEAPON.ReloadSeconds, function()
		if states[player] == state then
			state.reloading = false
			player:SetAttribute("Reloading", false)
			setAmmo(player, WEAPON.MagazineSize)
		end
	end)
end

local function isNearPolice(position: Vector3): boolean
	local vehicles = workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return false
	end
	for _, car in vehicles:GetChildren() do
		if car:GetAttribute("VehicleType") == "Police" and car:IsA("Model") and car.PrimaryPart then
			if (car.PrimaryPart.Position - position).Magnitude <= WEAPON.NearPoliceRadius then
				return true
			end
		end
	end
	return false
end

-- The car a part belongs to, if any (cars carry a VehicleType attribute on their model).
local function vehicleOf(instance: Instance): Model?
	local model = instance:FindFirstAncestorOfClass("Model")
	while model do
		if model:GetAttribute("VehicleType") then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- Heat from shooting, for the player and whoever they're working with.
local function addHeat(player: Player, amount: number)
	HeatService.add(player, amount)
	for _, mate in if heatMate then heatMate(player) else {} do
		HeatService.add(mate, amount)
	end
end

-- `from`: from a car seat, where the shot left from on the player's own screen. Only the way from
-- there to `target` counts: at speed, the car has moved on by the time this gets here.
local function onFire(player: Player, target: unknown, from: unknown)
	if typeof(target) ~= "Vector3" or target ~= target or player:GetAttribute("Jailed") then
		return
	end
	local state = states[player]
	local tool = getTool(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local handle = tool and tool:FindFirstChild("Handle") :: BasePart?
	if not state or not tool or not humanoid or not handle or not character then
		return
	end
	local seat, seatCar = SeatShooting.seatOf(player)
	if humanoid.SeatPart ~= nil and (not seat or typeof(from) ~= "Vector3" or from ~= from) then
		return
	end
	if humanoid.Health <= 0 or state.reloading then
		return
	end
	local now = os.clock()
	-- small tolerance for network jitter
	if now - state.lastShot < WEAPON.FireInterval * 0.85 then
		return
	end
	if state.ammo <= 0 then
		reload(player)
		return
	end
	state.lastShot = now
	setAmmo(player, state.ammo - 1)

	local muzzle = handle:FindFirstChild("Muzzle") :: Attachment?
	local origin = if muzzle then muzzle.WorldPosition else handle.Position
	local direction = (target :: Vector3) - origin
	local ignore: { Instance } = { character }
	if seat and seatCar then
		origin = SeatShooting.origin(seat, seatCar)
		direction = (target :: Vector3) - (from :: Vector3)
		ignore = SeatShooting.ignored(character, seatCar)
	end
	-- (also false for a direction that isn't a number)
	if not (direction.Magnitude >= 0.1 and direction.Magnitude < math.huge) then
		return
	end
	direction = direction.Unit * WEAPON.Range
	if seat then
		direction = SeatShooting.scatter(direction, SeatShooting.spread(seat.AssemblyLinearVelocity.Magnitude), rng)
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = workspace:Raycast(origin, direction, params)
	local hitPosition = if result then result.Position else origin + direction
	local hitCharacter = false
	local hitCar = if result then vehicleOf(result.Instance) else nil
	local hitKind = if hitCar then "car" else nil

	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local victimHumanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model and model:GetAttribute("Npc") then
			-- contacts and collectors (Jobs/Avatars) can't be hurt
			hitCharacter = false
		elseif model and victimHumanoid and victimHumanoid.Health > 0 then
			victimHumanoid:TakeDamage(WEAPON.Damage)
			hitCharacter = true
		elseif model then
			-- hits on any part of a police car (seats and wheels belong to the car model)
			local car = if model:GetAttribute("VehicleType") then model else model:FindFirstAncestorOfClass("Model")
			if car and car:GetAttribute("VehicleType") == "Police" then
				addHeat(player, WEAPON.HeatForHittingCop)
				for _, listener in copHitListeners do
					task.spawn(listener, car, player)
				end
			end
			if car and car:GetAttribute("VehicleType") then
				for _, listener in carHitListeners do
					task.spawn(listener, car, player)
				end
			end
		end
	end

	addHeat(player, if isNearPolice(origin) then WEAPON.HeatPerShotNearPolice elseif seat then WEAPON.Seat.HeatPerShot else WEAPON.HeatPerShot)
	shotFired:FireAllClients(origin, hitPosition, hitCharacter, character, hitKind, hitCar)
	player:SetAttribute("LastShot", workspace:GetServerTimeNow())
	for _, listener in shotListeners do
		task.spawn(listener, player, origin, result)
	end

	if state.ammo <= 0 then
		reload(player)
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
	local accuracy = baseAccuracy * (if speed > 10 then 0.6 else 1)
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

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	states[player] = { ammo = WEAPON.MagazineSize, lastShot = 0, reloading = false }
	player:SetAttribute("Reloading", false)
	local backpack = player:WaitForChild("Backpack")
	if not backpack:FindFirstChild(TOOL_NAME) then
		buildPistol().Parent = backpack
	end
	humanoid.Died:Connect(function()
		local handled = knockoutHandler ~= nil and knockoutHandler(player)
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
	end)
end

return CombatService
