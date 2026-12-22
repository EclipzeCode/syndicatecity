--!strict
-- What the heists' sets have in common (Heists/DocksSite, Heists/AirfieldSite): the guards and their
-- beats, the gate, the prompts and the cameras. A set is put up when a crew takes the job and taken
-- down after, built from code like the cars, so it needs nothing in the place file.
--
-- HeistService runs it: the prompts here only say what was asked for, the service decides. A prompt
-- is on for everyone on the server; each client hides the ones that aren't for its crew
-- (HeistController). Guards and cameras carry the HeistMark attribute, for the crew's outlines.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local CameraService = require(script.Parent.Parent.Services.CameraService)

local CFG = Config.Heist
local WALK_ANIMATION = "rbxassetid://507777826"
local VEST = Color3.fromRGB(255, 196, 40)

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
	-- the way in to the goods: where crates are taken from, and what its prompt is on
	doorway: BasePart,
	takePrompt: ProximityPrompt,
	talkPrompt: ProximityPrompt,
	-- what cuts the guards' attention: the floodlights' fuse box, the fuel pump
	switchPrompt: ProximityPrompt,
	gateGuard: Model,
	guards: { Guard },
	cameras: { Model },
	crates: { BasePart },
	-- throws the switch: false when it's been cut, true when it's back
	power: (on: boolean) -> (),
	-- what guards and cameras can see through: themselves, and whatever the set doesn't hide behind
	seeThrough: { Instance },
}

-- Where a site's things are (Config.Heist.Docks, Config.Heist.Airfield).
export type Layout = typeof(CFG.Docks)

local SiteKit = {}

function SiteKit.part(parent: Instance, props: { [string]: any }): Part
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

local part = SiteKit.part

function SiteKit.prompt(parent: BasePart, action: string, object: string, hold: number, name: string): ProximityPrompt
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

-- The guard post: a booth with its barrier arm, the guard beside it looking at the road (to -X, turned
-- by the layout's GateTurn degrees).
function SiteKit.gatePost(model: Model, layout: Layout): Model
	local base = CFrame.new(layout.GatePost) * CFrame.Angles(0, math.rad(layout.GateTurn), 0)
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

-- The guards on their beats, walking.
function SiteKit.guards(model: Model, layout: Layout): { Guard }
	local guards: { Guard } = {}
	for _, beat in layout.Beats do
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
	return guards
end

-- The cameras on their poles.
function SiteKit.cameras(layout: Layout): { Model }
	local cameras: { Model } = {}
	for i, spec in layout.Cameras do
		local head = CameraService.addFixed(`H{i}`, spec.At, spec.Look, layout.Place)
		head:SetAttribute("HeistMark", "camera")
		CollectionService:AddTag(head, "HeistCamera")
		table.insert(cameras, head)
	end
	return cameras
end

-- Moves a guard `dt` along its beat (or toward `goTo` and stops there, facing `faceTo`).
function SiteKit.step(guard: Guard, dt: number, goTo: Vector3?, faceTo: Vector3?)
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
function SiteKit.eye(guard: Guard): CFrame
	return guard.ground * CFrame.new(0, 5, 0)
end

function SiteKit.destroy(site: Site)
	for _, head in site.cameras do
		CameraService.remove(head)
	end
	site.model:Destroy()
end

return SiteKit
