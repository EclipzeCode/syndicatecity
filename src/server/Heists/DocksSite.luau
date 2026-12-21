--!strict
-- The docks heist's set (Config.Heist.Docks), put up when a crew takes the job and taken down after:
-- an open container of crates on the quay beside the freighter, the guard post on the road side, a
-- fuse box for the floodlights over the container, two guards walking their beats and two cameras
-- on poles. Built from code, like the cars, so it needs nothing in the place file.
--
-- HeistService runs it: the prompts here only say what was asked for, the service decides. A prompt
-- is on for everyone on the server; each client hides the ones that aren't for its crew
-- (HeistController). Parts carry the HeistMark attribute ("guard", "camera", "fuse", "site") for the
-- map, once the crew has looked around.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local CameraService = require(script.Parent.Parent.Services.CameraService)

local CFG = Config.Heist
local DOCKS = CFG.Docks
local WALK_ANIMATION = "rbxassetid://507777826"
local VEST = Color3.fromRGB(255, 196, 40)
local LIGHT = Color3.fromRGB(255, 236, 200)

export type Guard = {
	model: Model,
	-- where it stands relative to its ground spot
	offset: CFrame,
	beat: { Vector3 },
	-- the beat end it's walking to
	toward: number,
	-- its spot on the ground, facing the way it looks
	ground: CFrame,
	walk: AnimationTrack?,
}

export type Site = {
	model: Model,
	-- the container's doorway: where crates are taken from, and what its prompt says
	doorway: BasePart,
	takePrompt: ProximityPrompt,
	talkPrompt: ProximityPrompt,
	fusePrompt: ProximityPrompt,
	gateGuard: Model,
	guards: { Guard },
	cameras: { Model },
	crates: { BasePart },
	lights: { Light },
}

local DocksSite = {}

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function prompt(parent: BasePart, action: string, object: string, hold: number, name: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.E
	-- (off until the crew's own clients turn it on: HeistController)
	p.Enabled = false
	p.Parent = parent
	return p
end

-- A hi-vis vest over whatever the avatar wears, so guards read as guards.
local function vest(model: Model)
	local torso = (model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")) :: BasePart?
	if not torso then
		return
	end
	local v = part(model, {
		Name = "Vest",
		Size = torso.Size + Vector3.new(0.15, -0.1, 0.15),
		CFrame = torso.CFrame,
		Color = VEST,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Anchored = false,
		Massless = true,
	})
	local band = part(v, {
		Name = "Band",
		Size = Vector3.new(v.Size.X + 0.02, 0.25, v.Size.Z + 0.02),
		CFrame = v.CFrame * CFrame.new(0, -0.2, 0),
		Color = Color3.fromRGB(220, 226, 232),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Anchored = false,
		Massless = true,
	})
	for _, p in { v, band } do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = p
		weld.Parent = p
	end
end

local function guardAt(parent: Instance, ground: CFrame): (Model, CFrame)
	local model = Avatars.make("collector", ground, parent, VEST)
	model.Name = "Guard"
	vest(model)
	model:SetAttribute("HeistMark", "guard")
	CollectionService:AddTag(model, "HeistGuard")
	return model, ground:Inverse() * model:GetPivot()
end

-- An open container, doors swung back, `crates` stacked at the far end. Returns the doorway.
local function container(model: Model, crates: { BasePart }): BasePart
	local base = CFrame.new(DOCKS.Container)
	local color = Palette.Containers[2] or Color3.fromRGB(180, 64, 52)
	local length, width, height = 24, 8, 8.6
	local box = Instance.new("Model")
	box.Name = "Container"
	box.Parent = model
	local function panel(name: string, size: Vector3, at: Vector3)
		part(box, { Name = name, Size = size, CFrame = base * CFrame.new(at), Color = color, Material = Enum.Material.CorrodedMetal })
	end
	panel("Floor", Vector3.new(length, 0.4, width), Vector3.new(0, 0.2, 0))
	panel("Roof", Vector3.new(length, 0.3, width), Vector3.new(0, height - 0.15, 0))
	panel("WallN", Vector3.new(length, height, 0.3), Vector3.new(0, height / 2, -width / 2 + 0.15))
	panel("WallS", Vector3.new(length, height, 0.3), Vector3.new(0, height / 2, width / 2 - 0.15))
	panel("Back", Vector3.new(0.3, height, width), Vector3.new(length / 2 - 0.15, height / 2, 0))
	-- ribs down the sides
	for x = -length / 2 + 1.5, length / 2 - 1.5, 2 do
		for _, z in { -width / 2 - 0.05, width / 2 + 0.05 } do
			part(box, { Name = "Rib", Size = Vector3.new(0.35, height - 0.4, 0.2), CFrame = base * CFrame.new(x, height / 2, z), Color = color:Lerp(Color3.new(0, 0, 0), 0.18), CanCollide = false })
		end
	end
	-- the doors, swung right back against the sides
	for _, side in { -1, 1 } do
		part(box, {
			Name = "Door",
			Size = Vector3.new(width / 2, height - 0.2, 0.25),
			CFrame = base * CFrame.new(-length / 2 - width / 4, height / 2, side * (width / 2 + 0.3)),
			Color = color,
			Material = Enum.Material.CorrodedMetal,
		})
	end
	-- the crates, two wide, stacked from the back
	for i = 1, CFG.Crates do
		local column = math.floor((i - 1) / 4)
		local within = (i - 1) % 4
		local crate = part(box, {
			Name = "Crate",
			Size = Vector3.new(2.6, 2.4, 2.8),
			CFrame = base * CFrame.new(length / 2 - 2 - column * 3, 0.4 + 1.2 + math.floor(within / 2) * 2.45, (within % 2 - 0.5) * 3.2),
			Color = Palette.Wood,
			Material = Enum.Material.WoodPlanks,
		})
		table.insert(crates, crate)
	end
	local doorway = part(model, {
		Name = "Doorway",
		Size = Vector3.new(2, 4, width - 1),
		CFrame = base * CFrame.new(-length / 2 + 1.5, 2.4, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	doorway:SetAttribute("HeistMark", "site")
	return doorway
end

-- The guard post: a booth with its barrier arm, the guard beside it looking at the road.
local function gatePost(model: Model): Model
	local base = CFrame.new(DOCKS.GatePost)
	local booth = part(model, { Name = "Booth", Size = Vector3.new(6, 8, 6), CFrame = base * CFrame.new(0, 4, 0), Color = Palette.PoliceWhite or Color3.fromRGB(235, 236, 240) })
	part(model, { Name = "BoothRoof", Size = Vector3.new(7.2, 0.5, 7.2), CFrame = booth.CFrame * CFrame.new(0, 4.25, 0), Color = Color3.fromRGB(46, 50, 58) })
	part(model, { Name = "BoothWindow", Size = Vector3.new(0.2, 2.6, 4.4), CFrame = booth.CFrame * CFrame.new(-3.05, 1, 0), Color = Color3.fromRGB(120, 170, 200), Material = Enum.Material.Glass, Transparency = 0.3 })
	part(model, { Name = "BarrierPost", Size = Vector3.new(1, 3.4, 1), CFrame = base * CFrame.new(-4.5, 1.7, -4), Color = Color3.fromRGB(46, 50, 58) })
	for i = 0, 5 do
		part(model, {
			Name = "BarrierArm",
			Size = Vector3.new(0.5, 0.5, 2.2),
			CFrame = base * CFrame.new(-4.5, 3.1, -5.6 - i * 2.2),
			Color = if i % 2 == 0 then Color3.fromRGB(220, 52, 48) else Color3.fromRGB(240, 240, 240),
			CanCollide = false,
		})
	end
	local guard = guardAt(model, base * CFrame.new(-4, 0, 2) * CFrame.Angles(0, math.rad(90), 0))
	guard.Name = "GateGuard"
	guard:SetAttribute("HeistMark", "guard")
	return guard
end

-- A floodlight mast over the container, lit.
local function floodlight(model: Model, at: Vector3, lights: { Light })
	local base = CFrame.new(at)
	part(model, { Name = "Mast", Size = Vector3.new(0.8, 18, 0.8), CFrame = base * CFrame.new(0, 9, 0), Color = Color3.fromRGB(96, 102, 110), Material = Enum.Material.Metal })
	local lamp = part(model, {
		Name = "Lamp",
		Size = Vector3.new(3, 1.2, 1.6),
		CFrame = CFrame.lookAt(at + Vector3.new(0, 18, 0), DOCKS.Container),
		Color = LIGHT,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	local light = Instance.new("SpotLight")
	light.Range = 60
	light.Angle = 80
	light.Brightness = 3
	light.Color = LIGHT
	light.Face = Enum.NormalId.Front
	light.Parent = lamp
	table.insert(lights, light)
end

function DocksSite.build(parent: Instance): Site
	local model = Instance.new("Model")
	model.Name = "HeistSite"
	model.Parent = parent
	local crates: { BasePart } = {}
	local lights: { Light } = {}

	local doorway = container(model, crates)
	local takePrompt = prompt(doorway, "Take a crate", "Container", CFG.TakeSeconds, "TakePrompt")
	local gateGuard = gatePost(model)
	local talkPrompt = prompt(gateGuard.PrimaryPart or (gateGuard:FindFirstChild("HumanoidRootPart") :: BasePart), "Talk to the guard", "Gate", CFG.TalkSeconds, "TalkPrompt")

	local fuseBase = CFrame.new(DOCKS.FuseBox)
	part(model, { Name = "FusePost", Size = Vector3.new(0.5, 4, 0.5), CFrame = fuseBase * CFrame.new(0, 2, 0), Color = Color3.fromRGB(96, 102, 110) })
	local fuse = part(model, { Name = "FuseBox", Size = Vector3.new(2, 2.4, 0.8), CFrame = fuseBase * CFrame.new(0, 4, 0.5), Color = Color3.fromRGB(84, 120, 96), Material = Enum.Material.Metal })
	part(model, { Name = "Warning", Size = Vector3.new(1, 1, 0.1), CFrame = fuse.CFrame * CFrame.new(0, 0.3, 0.45), Color = Color3.fromRGB(255, 200, 40), CanCollide = false })
	fuse:SetAttribute("HeistMark", "fuse")
	local fusePrompt = prompt(fuse, "Cut the floodlights", "Fuse box", 2, "FusePrompt")

	floodlight(model, DOCKS.Container + Vector3.new(-14, 0, 9), lights)
	floodlight(model, DOCKS.Container + Vector3.new(6, 0, -10), lights)

	local guards: { Guard } = {}
	for _, beat in DOCKS.Beats do
		local look = (beat[2] - beat[1]).Unit
		local ground = CFrame.lookAt(beat[1], beat[1] + look)
		local guardModel, offset = guardAt(model, ground)
		local guard: Guard = { model = guardModel, offset = offset, beat = beat, toward = 2, ground = ground, walk = nil }
		local humanoid = guardModel:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if animator then
			local animation = Instance.new("Animation")
			animation.AnimationId = WALK_ANIMATION
			local ok, track = pcall(function()
				return animator:LoadAnimation(animation)
			end)
			if ok and track then
				track.Looped = true
				track:Play(0.2)
				guard.walk = track
			end
		end
		table.insert(guards, guard)
	end

	local cameras: { Model } = {}
	for i, spec in DOCKS.Cameras do
		local head = CameraService.addFixed(`H{i}`, spec.At, spec.Look, "the docks")
		head:SetAttribute("HeistMark", "camera")
		CollectionService:AddTag(head, "HeistCamera")
		table.insert(cameras, head)
	end

	return {
		model = model,
		doorway = doorway,
		takePrompt = takePrompt,
		talkPrompt = talkPrompt,
		fusePrompt = fusePrompt,
		gateGuard = gateGuard,
		guards = guards,
		cameras = cameras,
		crates = crates,
		lights = lights,
	}
end

-- Moves a guard `dt` along its beat (or toward `goTo` and stops there, facing `faceTo`).
function DocksSite.step(guard: Guard, dt: number, goTo: Vector3?, faceTo: Vector3?)
	local target = goTo or guard.beat[guard.toward]
	local here = guard.ground.Position
	local flat = Vector3.new(target.X - here.X, 0, target.Z - here.Z)
	local stride = CFG.GuardSpeed * dt
	local moving = flat.Magnitude > 0.5
	if flat.Magnitude <= stride then
		here = Vector3.new(target.X, here.Y, target.Z)
		if not goTo then
			guard.toward = if guard.toward == 1 then 2 else 1
		end
	elseif moving then
		here += flat.Unit * stride
	end
	local look = if goTo and not moving and faceTo
		then Vector3.new(faceTo.X - here.X, 0, faceTo.Z - here.Z)
		elseif moving then flat
		else guard.ground.LookVector
	if look.Magnitude < 0.01 then
		look = guard.ground.LookVector
	end
	guard.ground = CFrame.lookAt(here, here + look.Unit)
	guard.model:PivotTo(guard.ground * guard.offset)
	if guard.walk then
		if moving and not guard.walk.IsPlaying then
			guard.walk:Play(0.2)
		elseif not moving and guard.walk.IsPlaying then
			guard.walk:Stop(0.2)
		end
	end
end

-- Where a guard's eyes are, looking where it faces.
function DocksSite.eye(guard: Guard): CFrame
	return guard.ground * CFrame.new(0, 5, 0)
end

-- Lights on or off.
function DocksSite.setLights(site: Site, on: boolean)
	for _, light in site.lights do
		light.Enabled = on
		local lamp = light.Parent :: BasePart
		lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		lamp.Color = if on then LIGHT else Color3.fromRGB(90, 90, 86)
	end
end

function DocksSite.destroy(site: Site)
	for _, head in site.cameras do
		CameraService.remove(head)
	end
	site.model:Destroy()
end

return DocksSite
