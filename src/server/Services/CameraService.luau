--!strict
-- Security cameras. MapBuilder puts up camera mounts (poles and wall brackets tagged
-- Config.Tags.CameraMount, looking along their LookVector, named for where they are by their
-- Place attribute). Mounts with Fixed = true always carry a camera: the bank, the gas station,
-- downtown junctions, the docks gate. A few more cameras (Config.Evidence.Cameras.Roaming) move
-- between the other mounts every few minutes, so players can't learn where they all are.
--
-- A camera records a player it can see (in range, inside its field of view, nothing in the way)
-- who's up to something: carrying cargo, wanted, shooting, robbing, or speeding. Each sighting is a piece
-- of evidence about the car they're in (fake plates halve it) or, on foot, about them (a disguise
-- cuts it), at most once per camera every Cooldown seconds. A camera can be shot out; it stays
-- dark for RepairSeconds, and what it recorded of the shooter in the last WipeSeconds is gone.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local CombatService = require(script.Parent.CombatService)
local EvidenceService = require(script.Parent.EvidenceService)
local HeatService = require(script.Parent.HeatService)
local VehicleService = require(script.Parent.VehicleService)

local CAMERAS = Config.Evidence.Cameras
local LIVE_COLOR = Color3.fromRGB(255, 40, 40)
local DEAD_COLOR = Color3.fromRGB(40, 40, 40)

type Camera = {
	id: string,
	head: Model,
	lens: BasePart,
	light: BasePart,
	mount: BasePart?,
	roaming: boolean,
	brokenUntil: number,
	nextMove: number,
	-- player -> os.clock() of their last sighting
	lastSeen: { [Player]: number },
}

local CameraService = {}

local cameras: { Camera } = {}
local mounts: { BasePart } = {}
local folder: Folder
local rng = Random.new()
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.IgnoreWater = true

-- A camera head: a gray housing with a lens on the front (-Z of its pivot is the way it looks)
-- and a red light that's lit while it's working.
local function buildHead(id: string): (Model, BasePart, BasePart)
	local head = Instance.new("Model")
	head.Name = `Camera {id}`
	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = offset
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CastShadow = false
		p.Parent = head
		return p
	end
	local body = piece("Housing", Vector3.new(1.6, 1.4, 3), CFrame.new(), Color3.fromRGB(205, 208, 212))
	piece("Hood", Vector3.new(1.9, 0.25, 3.4), CFrame.new(0, 0.82, -0.2), Color3.fromRGB(170, 174, 180))
	local lens = piece("Lens", Vector3.new(1, 1, 0.3), CFrame.new(0, 0, -1.6), Color3.fromRGB(20, 22, 30), Enum.Material.Glass)
	local light = piece("Light", Vector3.new(0.3, 0.3, 0.3), CFrame.new(0.55, 0.45, -1.45), LIVE_COLOR, Enum.Material.Neon)
	head.PrimaryPart = body
	return head, lens, light
end

local function setBroken(camera: Camera, broken: boolean)
	camera.head:SetAttribute("Broken", broken)
	camera.light.Color = if broken then DEAD_COLOR else LIVE_COLOR
	camera.light.Material = if broken then Enum.Material.SmoothPlastic else Enum.Material.Neon
end

local function occupied(mount: BasePart): boolean
	for _, camera in cameras do
		if camera.mount == mount then
			return true
		end
	end
	return false
end

-- Puts a camera on a mount: its head sits on the mount, looking where the mount looks.
local function place(camera: Camera, mount: BasePart)
	camera.mount = mount
	camera.head:PivotTo(mount.CFrame * CFrame.new(0, mount.Size.Y / 2 + 0.7, 0))
	camera.head:SetAttribute("Place", (mount:GetAttribute("Place") :: string?) or mount.Name)
end

local function freeMounts(): { BasePart }
	local free = {}
	for _, mount in mounts do
		if mount:GetAttribute("Fixed") ~= true and not occupied(mount) then
			table.insert(free, mount)
		end
	end
	return free
end

local function addCamera(id: string, mount: BasePart, roaming: boolean): Camera
	local head, lens, light = buildHead(id)
	local camera: Camera = {
		id = id,
		head = head,
		lens = lens,
		light = light,
		mount = nil,
		roaming = roaming,
		brokenUntil = 0,
		nextMove = os.clock() + CAMERAS.RoamSeconds + rng:NextNumber(-CAMERAS.RoamJitter, CAMERAS.RoamJitter),
		lastSeen = {},
	}
	place(camera, mount)
	head:SetAttribute("CameraId", id)
	head:SetAttribute("Roaming", roaming)
	CollectionService:AddTag(head, Config.Tags.Camera)
	head.Parent = folder
	table.insert(cameras, camera)
	return camera
end

-- Moves a roaming camera to another free mount.
local function roam(camera: Camera)
	local free = freeMounts()
	if #free > 0 then
		place(camera, free[rng:NextInteger(1, #free)])
	end
	camera.nextMove = os.clock() + CAMERAS.RoamSeconds + rng:NextNumber(-CAMERAS.RoamJitter, CAMERAS.RoamJitter)
end

-- Whether the player is doing something a camera would flag.
local function upToSomething(player: Player): boolean
	if player:GetAttribute("HasCargo") == true or HeatService.isWanted(player) then
		return true
	end
	local lastShot = player:GetAttribute("LastShot")
	if typeof(lastShot) == "number" and workspace:GetServerTimeNow() - lastShot <= CAMERAS.ShotMemory then
		return true
	end
	local lastRobbery = player:GetAttribute("LastRobbery")
	if typeof(lastRobbery) == "number" and workspace:GetServerTimeNow() - lastRobbery <= CAMERAS.RobberyMemory then
		return true
	end
	return HeatService.getSpeedOver(player) > 0
end

local function canSee(camera: Camera, root: BasePart, ignore: { Instance }): boolean
	local eye = camera.lens.CFrame
	if not Evidence.inView(eye, root.Position, CAMERAS.Range, CAMERAS.FieldOfView) then
		return false
	end
	sightParams.FilterDescendantsInstances = ignore
	local offset = root.Position - eye.Position
	local hit = workspace:Raycast(eye.Position, offset, sightParams)
	return hit == nil or (hit.Position - root.Position).Magnitude < 3
end

-- One look around by every working camera.
local function scan(now: number)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not character or not root or not upToSomething(player) then
			continue
		end
		local car = VehicleService.getOccupiedCar(player)
		local ignore: { Instance } = { character }
		if car then
			table.insert(ignore, car)
		end
		for _, camera in cameras do
			if camera.brokenUntil > now then
				continue
			end
			local last = camera.lastSeen[player]
			if last and now - last < CAMERAS.Cooldown then
				continue
			end
			table.insert(ignore, camera.head)
			local seen = canSee(camera, root, ignore)
			table.remove(ignore)
			if seen then
				camera.lastSeen[player] = now
				local sighting = EvidenceService.sight(player, car, car == nil)
				sighting.place = camera.head:GetAttribute("Place") :: string?
				sighting.source = `camera:{camera.id}`
				EvidenceService.record(player, "camera", Config.Evidence.Strength.Camera, sighting)
			end
		end
	end
end

local function cameraOf(instance: Instance): Camera?
	for _, camera in cameras do
		if instance:IsDescendantOf(camera.head) then
			return camera
		end
	end
	return nil
end

-- Shoots a camera out: it goes dark until it's repaired, and its recent footage of the shooter
-- goes with it. Returns whether it was working.
function CameraService.breakCamera(camera: Camera, shooter: Player?): boolean
	local now = os.clock()
	if camera.brokenUntil > now then
		return false
	end
	camera.brokenUntil = now + CAMERAS.RepairSeconds
	setBroken(camera, true)
	if shooter then
		local source = `camera:{camera.id}`
		local since = os.time() - CAMERAS.WipeSeconds
		EvidenceService.remove(shooter, function(piece)
			return piece.source == source and piece.createdAt >= since
		end)
	end
	local sparks = Instance.new("Sparkles")
	sparks.SparkleColor = Color3.fromRGB(255, 200, 120)
	sparks.Parent = camera.head.PrimaryPart
	task.delay(1.5, function()
		sparks:Destroy()
	end)
	return true
end

function CameraService.init()
	folder = Instance.new("Folder")
	folder.Name = "SecurityCameras"
	folder.Parent = workspace

	for _, mount in CollectionService:GetTagged(Config.Tags.CameraMount) do
		if mount:IsA("BasePart") then
			table.insert(mounts, mount)
		end
	end
	-- sorted, so camera ids don't depend on the order the tags come back in
	table.sort(mounts, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	for index, mount in mounts do
		if mount:GetAttribute("Fixed") == true then
			addCamera(`F{index}`, mount, false)
		end
	end
	for i = 1, CAMERAS.Roaming do
		local free = freeMounts()
		if #free == 0 then
			break
		end
		addCamera(`R{i}`, free[rng:NextInteger(1, #free)], true)
	end

	CombatService.onShot(function(player, _origin, result)
		local camera = result and cameraOf(result.Instance)
		if camera then
			CameraService.breakCamera(camera, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for _, camera in cameras do
			camera.lastSeen[player] = nil
		end
	end)

	task.spawn(function()
		while true do
			task.wait(CAMERAS.IntervalSeconds)
			local now = os.clock()
			for _, camera in cameras do
				if camera.brokenUntil > 0 and camera.brokenUntil <= now then
					camera.brokenUntil = 0
					setBroken(camera, false)
				end
				if camera.roaming and now >= camera.nextMove then
					roam(camera)
				end
			end
			scan(now)
		end
	end)
end

-- A camera that's there for good from now on, on a pole at `at` (on the ground) looking at `look`
-- (HeistService). Returns its head; the Broken attribute says when it's been shot out.
function CameraService.addFixed(id: string, at: Vector3, look: Vector3, place: string): Model
	local pole = Instance.new("Part")
	pole.Name = `CameraPole {id}`
	pole.Size = Vector3.new(0.6, 12, 0.6)
	pole.Color = Color3.fromRGB(96, 102, 110)
	pole.Material = Enum.Material.Metal
	pole.Anchored = true
	pole.CanCollide = false
	local flat = Vector3.new(look.X, at.Y + 12, look.Z)
	pole.CFrame = CFrame.lookAt(at + Vector3.new(0, 6, 0), Vector3.new(flat.X, at.Y + 6, flat.Z))
	pole:SetAttribute("Place", place)
	pole:SetAttribute("Fixed", true)
	pole.Parent = folder
	table.insert(mounts, pole)
	local camera = addCamera(id, pole, false)
	-- (tilted down at what it watches)
	local eye = pole.CFrame * CFrame.new(0, pole.Size.Y / 2 + 0.7, 0)
	camera.head:PivotTo(CFrame.lookAt(eye.Position, look))
	return camera.head
end

-- Takes a camera put up with addFixed down again.
function CameraService.remove(head: Model)
	for i, camera in cameras do
		if camera.head == head then
			table.remove(cameras, i)
			if camera.mount then
				table.remove(mounts, table.find(mounts, camera.mount) :: number)
				camera.mount:Destroy()
			end
			head:Destroy()
			return
		end
	end
end

-- Studio test hooks: every camera (id, head, place, working), moving one onto a spot looking at
-- a point, scanning now, and forgetting who each camera has seen.
function CameraService.debugCameras(): { { id: string, head: Model, place: string?, working: boolean, roaming: boolean } }
	local list = {}
	for _, camera in cameras do
		table.insert(list, {
			id = camera.id,
			head = camera.head,
			place = camera.head:GetAttribute("Place") :: string?,
			working = camera.brokenUntil <= os.clock(),
			roaming = camera.roaming,
		})
	end
	return list
end

function CameraService.debugAim(id: string, from: Vector3, at: Vector3)
	for _, camera in cameras do
		if camera.id == id then
			-- the head looks along -Z, like CFrame.lookAt
			camera.head:PivotTo(CFrame.lookAt(from, at) * CFrame.new(0, 0, 1.6))
		end
	end
end

function CameraService.debugReturn(id: string)
	for _, camera in cameras do
		if camera.id == id and camera.mount then
			place(camera, camera.mount)
		end
	end
end

function CameraService.debugScan()
	scan(os.clock())
end

function CameraService.debugRoam(id: string): string?
	for _, camera in cameras do
		if camera.id == id then
			roam(camera)
			return camera.head:GetAttribute("Place") :: string?
		end
	end
	return nil
end

function CameraService.debugReset(player: Player)
	for _, camera in cameras do
		camera.lastSeen[player] = nil
		if camera.brokenUntil > 0 then
			camera.brokenUntil = 0
			setBroken(camera, false)
		end
	end
end

function CameraService.debugBreak(id: string, shooter: Player?): boolean
	for _, camera in cameras do
		if camera.id == id then
			return CameraService.breakCamera(camera, shooter)
		end
	end
	return false
end

return CameraService
