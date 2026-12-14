--!strict
-- People hit by cars. A car going faster than Config.Impact.KnockSpeed that runs into a player on
-- foot knocks them down: they tumble away and get back up (stylized, no blood) and take a little
-- damage that grows with speed. A player at the wheel gets heat for it, and anyone who sees it is
-- a witness ("witness:hit"). Traffic, police and hit-squad cars knock people down the same way.
--
-- The knocked-down player's own client does the tumbling (it owns the character's physics):
-- the server sends CharacterAction "Knockdown" with the shove (ActionController).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local HeatService = require(script.Parent.HeatService)
local VehicleService = require(script.Parent.VehicleService)
local WitnessService = require(script.Parent.WitnessService)

local CFG = Config.Impact

local ImpactService = {}

-- os.clock() until which each player can't be knocked down again
local immuneUntil: { [Player]: number } = {}
local listeners: { (victim: Player, car: Model, driver: Player?, speed: number) -> () } = {}

local actionEvent = Remotes.event("CharacterAction")

-- The damage a hit at `speed` (studs/s) does.
function ImpactService.damageFor(speed: number): number
	if speed < CFG.KnockSpeed then
		return 0
	end
	return math.clamp(math.floor(CFG.DamageMin + (speed - CFG.KnockSpeed) * CFG.DamagePerSpeed), CFG.DamageMin, CFG.DamageMax)
end

-- Whether a point (in the car's own space) is inside the car's footprint, grown by Reach.
local function inside(car: Model, chassis: BasePart, point: Vector3): boolean
	local tuning = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string? or ""]
	local size = if tuning then tuning.Size else chassis.Size
	local rel = chassis.CFrame:PointToObjectSpace(point)
	return math.abs(rel.X) <= size.X / 2 + CFG.Reach
		and math.abs(rel.Z) <= size.Z / 2 + CFG.Reach
		and rel.Y > -4
		and rel.Y < size.Y + 6
end

-- Knocks `victim` down: `car` hit them at `velocity`.
function ImpactService.knockDown(victim: Player, car: Model, velocity: Vector3)
	local character = victim.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	immuneUntil[victim] = os.clock() + CFG.ImmuneSeconds
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = flat.Magnitude
	-- thrown along the car's way, a bit to the side the car hit them on, and up
	local chassis = car.PrimaryPart :: BasePart
	local side = chassis.CFrame.RightVector * math.sign(chassis.CFrame:PointToObjectSpace(root.Position).X + 0.01)
	local shove = flat * CFG.Launch + side * speed * 0.25 + Vector3.new(0, CFG.Lift, 0)
	actionEvent:FireAllClients(character, "Knockdown", { velocity = shove, duration = CFG.DownSeconds })
	humanoid:TakeDamage(ImpactService.damageFor(speed))

	local driver = VehicleService.getDriver(car)
	if driver and driver ~= victim then
		HeatService.add(driver, CFG.DriverHeat)
		WitnessService.saw(driver, "hit", root.Position, car)
	end
	Analytics.event(victim, "KnockedDown", math.floor(speed), { if driver then "player" elseif car:GetAttribute("VehicleType") == "Police" then "police" else "npc" })
	for _, listener in listeners do
		task.spawn(listener, victim, car, driver, speed)
	end
end

-- Runs `listener` whenever a car knocks a player down (the driver is nil for an NPC car).
function ImpactService.onKnockDown(listener: (victim: Player, car: Model, driver: Player?, speed: number) -> ())
	table.insert(listeners, listener)
end

local function check()
	local now = os.clock()
	local people = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and humanoid and humanoid.Health > 0 and humanoid.SeatPart == nil and (immuneUntil[player] or 0) <= now and not root.Anchored then
			table.insert(people, { player = player, root = root })
		end
	end
	if #people == 0 then
		return
	end
	for _, car in CollectionService:GetTagged("Vehicle") do
		local chassis = car:IsA("Model") and car.PrimaryPart
		if not chassis then
			continue
		end
		local velocity = chassis.AssemblyLinearVelocity
		local flat = Vector3.new(velocity.X, 0, velocity.Z)
		if flat.Magnitude < CFG.KnockSpeed then
			continue
		end
		for _, person in people do
			local offset = person.root.Position - chassis.Position
			-- only what's ahead of the car's way of travel, and close enough to touch
			if offset.Magnitude < 30 and offset:Dot(flat) > 0 and inside(car :: Model, chassis, person.root.Position) then
				ImpactService.knockDown(person.player, car :: Model, velocity)
			end
		end
	end
end

function ImpactService.init()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CFG.Interval then
			elapsed = 0
			check()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		immuneUntil[player] = nil
	end)
end

-- Clears the player's knock-down immunity. Tests only.
function ImpactService.debugReset(player: Player)
	immuneUntil[player] = nil
end

return ImpactService
