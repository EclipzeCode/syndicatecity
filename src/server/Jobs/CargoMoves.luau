--!strict
-- Works out how a crate gets between the player's car and the pickup or dropoff, tells every client
-- to play it (client: ActionController) and reports back when the crate reaches the boot. The job
-- itself has already moved on by then: this is only presentation, and the player can't stop it
-- counting by walking off or dying.
--
-- At the pickup the contact (an NPC from Jobs/Avatars) lifts the crate and hands it over; at the
-- dropoff the collector takes it and sets it down beside them. On foot with the car close by, the
-- player carries the crate between the NPC and the boot. Sitting in the car, the NPC swings it
-- in or takes it straight out of the back. With no car around, it changes hands where they stand.
-- Without an NPC (none given, or on a client it hasn't streamed to) the player does it alone.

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

-- `owner`: whose car the crate goes in, if it's not the player's own (a partner carrying for them).
local function sceneFor(player: Player, owner: Player?): Scene?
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
	local car = VehicleService.nearestOwnVehicle(owner or player, root.Position, math.huge)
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

-- An NPC that can take part: a model with a root, turned to face `toward`. Returns its root.
local function readyNpc(npc: Model?, toward: Vector3): BasePart?
	local root = npc and npc:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not npc or not root or not npc.Parent then
		return nil
	end
	local from = root.Position
	local look = Vector3.new(toward.X, from.Y, toward.Z)
	if (look - from).Magnitude > 0.5 then
		npc:PivotTo(CFrame.lookAt(from, look))
	end
	return root
end

-- Where on the ground beside an NPC a crate sits: in front and a little to their right.
local function besideNpc(npc: Model, root: BasePart): CFrame
	local humanoid = npc:FindFirstChildOfClass("Humanoid")
	local feet = root.Position.Y - root.Size.Y / 2 - (if humanoid then humanoid.HipHeight else 2)
	local spot = root.CFrame:PointToWorldSpace(Vector3.new(1.6, 0, -2.2))
	return CFrame.new(spot.X, feet + MOVES.CrateSize.Y / 2, spot.Z) * root.CFrame.Rotation
end

-- Plays the pickup. `onStowed` runs once the crate is in the boot. `npc` is the contact.
function CargoMoves.load(player: Player, pickup: Vector3, onStowed: () -> (), npc: Model?, owner: Player?)
	local scene = sceneFor(player, owner)
	if not scene then
		onStowed()
		return
	end
	local npcRoot = readyNpc(npc, scene.root.Position)
	if npc and npcRoot then
		local ground = besideNpc(npc, npcRoot)
		local walk = if scene.bootStand and not scene.seated then walkSeconds(scene.root.Position, scene.bootStand) else 0
		local duration = if scene.seated then MOVES.NpcLiftSeconds + MOVES.TossSeconds else MOVES.HandSeconds + walk + MOVES.PlaceSeconds
		actionEvent:FireAllClients(scene.character, "LoadCargo", {
			duration = duration,
			seated = scene.seated,
			ground = ground,
			boot = scene.boot,
			bootStand = scene.bootStand,
			walk = walk,
			npc = npc,
		})
		task.delay(duration, onStowed)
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
-- `npc` is the collector.
function CargoMoves.unload(player: Player, dropoff: Vector3, onTaken: () -> (), onDelivered: () -> (), npc: Model?, owner: Player?)
	local scene = sceneFor(player, owner)
	if not scene then
		onTaken()
		onDelivered()
		return
	end
	local npcRoot = readyNpc(npc, scene.bootStand or scene.root.Position)
	if npc and npcRoot then
		local ground = besideNpc(npc, npcRoot)
		if scene.seated or not scene.bootStand then
			-- straight from the back of the car (or the player's hands) to the collector
			local duration = MOVES.TossSeconds + MOVES.NpcPutDownSeconds
			actionEvent:FireAllClients(scene.character, "UnloadCargo", {
				duration = duration,
				seated = scene.seated,
				ground = ground,
				boot = scene.boot,
				walk = 0,
				npc = npc,
			})
			onTaken()
			task.delay(duration, onDelivered)
			return
		end
		local bootStand = scene.bootStand :: Vector3
		local approach = walkSeconds(scene.root.Position, bootStand)
		-- stop an arm's length in front of the collector
		local front = npcRoot.CFrame:PointToWorldSpace(Vector3.new(0, 0, -3.4))
		local stand = Vector3.new(front.X, scene.root.Position.Y, front.Z)
		local walk = walkSeconds(bootStand, stand)
		local duration = approach + MOVES.LiftSeconds + walk + MOVES.HandOverSeconds + MOVES.NpcPutDownSeconds
		actionEvent:FireAllClients(scene.character, "UnloadCargo", {
			duration = duration,
			seated = false,
			ground = ground,
			boot = scene.boot,
			bootStand = bootStand,
			groundStand = stand,
			walk = walk,
			approach = approach,
			npc = npc,
		})
		task.delay(approach, onTaken)
		task.delay(duration, onDelivered)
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
