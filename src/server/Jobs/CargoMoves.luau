--!strict
-- Works out how a crate gets between the player's car and the pickup or dropoff, tells every client
-- to play it (client: ActionController) and reports back when the crate reaches the boot. The job
-- itself has already moved on by then: this is only presentation, and the player can't stop it
-- counting by walking off or dying.
--
-- On foot with the car close by, the player carries the crate. Sitting in the car, the crate goes
-- in or out by itself. With no car around, the player handles it where they stand.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehicleService = require(script.Parent.Parent.Services.VehicleService)

local MOVES = Config.Jobs.CargoMoves

local CargoMoves = {}

local actionEvent = Remotes.event("CharacterAction")

type Scene = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	seated: boolean,
	feetY: number,
	boot: CFrame?,
	bootStand: Vector3?,
}

local function walkSeconds(from: Vector3, to: Vector3): number
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	return math.min(flat.Magnitude / Config.Movement.WalkSpeed, MOVES.MaxWalkSeconds)
end

local function sceneFor(player: Player): Scene?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return nil
	end
	local scene: Scene = {
		character = character,
		humanoid = humanoid,
		root = root,
		seated = humanoid.SeatPart ~= nil,
		feetY = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight,
		boot = nil,
		bootStand = nil,
	}
	local car = VehicleService.getPlayerCar(player)
	local crate = car and car:FindFirstChild("CargoCrate") :: BasePart?
	local chassis = car and car.PrimaryPart
	if crate and chassis and (crate.Position - root.Position).Magnitude <= MOVES.CarReach then
		scene.boot = crate.CFrame
		local behind = chassis.CFrame:PointToWorldSpace(Vector3.new(0, 0, chassis.Size.Z / 2 + 3))
		scene.bootStand = Vector3.new(behind.X, root.Position.Y, behind.Z)
	end
	humanoid:UnequipTools()
	return scene
end

-- The ground `gap` studs from `point` toward the player, for the crate to sit on.
local function groundSpot(scene: Scene, point: Vector3, gap: number): CFrame
	local flat = Vector3.new(scene.root.Position.X - point.X, 0, scene.root.Position.Z - point.Z)
	local toward = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, 1)
	local spot = Vector3.new(point.X, scene.feetY + MOVES.CrateSize.Y / 2, point.Z) + toward * math.min(gap, flat.Magnitude)
	return CFrame.lookAt(spot, spot + toward)
end

-- Plays the pickup. `onStowed` runs once the crate is in the boot.
function CargoMoves.load(player: Player, pickup: Vector3, onStowed: () -> ())
	local scene = sceneFor(player)
	if not scene then
		onStowed()
		return
	end
	-- the crate waits on the ground just in front of the player
	local ground = groundSpot(scene, scene.root.Position + (pickup - scene.root.Position).Unit * 3.5, 0)
	local walk = if scene.bootStand and not scene.seated then walkSeconds(scene.root.Position, scene.bootStand) else 0
	local duration = if scene.seated then MOVES.TossSeconds else MOVES.LiftSeconds + walk + MOVES.PlaceSeconds
	actionEvent:FireAllClients(scene.character, "LoadCargo", {
		duration = duration,
		seated = scene.seated,
		ground = ground,
		boot = scene.boot,
		bootStand = scene.bootStand,
		walk = walk,
	})
	task.delay(duration, onStowed)
end

-- Plays the delivery. `onTaken` runs when the crate leaves the boot, `onDelivered` when it's down.
function CargoMoves.unload(player: Player, dropoff: Vector3, onTaken: () -> (), onDelivered: () -> ())
	local scene = sceneFor(player)
	if not scene then
		onTaken()
		onDelivered()
		return
	end
	local ground = groundSpot(scene, dropoff, 6)
	if scene.seated or not scene.bootStand then
		actionEvent:FireAllClients(scene.character, "UnloadCargo", {
			duration = MOVES.TossSeconds,
			seated = scene.seated,
			ground = ground,
			boot = scene.boot,
			walk = 0,
		})
		onTaken()
		task.delay(MOVES.TossSeconds, onDelivered)
		return
	end
	local bootStand = scene.bootStand :: Vector3
	local approach = walkSeconds(scene.root.Position, bootStand)
	-- stop short of the crate, facing it
	local away = Vector3.new(bootStand.X - ground.X, 0, bootStand.Z - ground.Z)
	local stand = ground.Position + (if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)) * 3.5
	stand = Vector3.new(stand.X, scene.root.Position.Y, stand.Z)
	local walk = walkSeconds(bootStand, stand)
	local duration = approach + MOVES.LiftSeconds + walk + MOVES.PlaceSeconds
	actionEvent:FireAllClients(scene.character, "UnloadCargo", {
		duration = duration,
		seated = false,
		ground = ground,
		boot = scene.boot,
		bootStand = bootStand,
		groundStand = stand,
		walk = walk,
		approach = approach,
	})
	task.delay(approach, onTaken)
	task.delay(duration, onDelivered)
end

return CargoMoves
