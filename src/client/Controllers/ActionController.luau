--!strict
-- Character animations played from code: loading and unloading cargo (handed over by the contact
-- and taken by the collector, who animate too), NPCs waving hello, being arrested, being knocked
-- down by a car, and firing the pistol. They pose the R15 joints directly (their Transform) instead of using uploaded
-- Animation assets, so they need nothing from the Roblox asset pipeline. The joints may be Motor6Ds
-- or AnimationConstraints depending on the avatar; both have a Transform.
--
-- Transform doesn't replicate, so every client plays them for every character it can see: the
-- server sends one CharacterAction event (or ShotFired) and each client runs the same timeline.
-- The client that owns the character also takes its controls away and walks it where it's going.
--
-- A pose only names the joints it cares about; every other joint keeps playing whatever the
-- default Animate script is doing, so the legs still walk while the arms carry a crate.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local MOVES = Config.Jobs.CargoMoves

local ActionController = {}

type Pose = { [string]: CFrame }
-- Motor6D or AnimationConstraint
type Joint = any
type Key = { time: number, pose: Pose? }
-- one stretch of the crate's journey: from `a` to `b` between two times, `arc` studs up at midway
type Leg = { from: number, to: number, a: () -> CFrame, b: () -> CFrame, arc: number }
type Clip = {
	character: Model,
	motors: { [string]: Joint },
	joints: { string },
	keys: { Key },
	duration: number,
	started: number,
	legs: { Leg },
	crate: BasePart?,
	-- how long the crate stays put after the clip, then fades
	crateRest: number,
	events: { { time: number, run: () -> () } },
}

type Aim = { started: number, target: Vector3, motors: { [string]: Joint } }

-- part that holds each R15 joint
local JOINT_PARTS: { [string]: string } = {
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	LeftShoulder = "LeftUpperArm",
	RightShoulder = "RightUpperArm",
	LeftElbow = "LeftLowerArm",
	RightElbow = "RightLowerArm",
	LeftHip = "LeftUpperLeg",
	RightHip = "RightUpperLeg",
	LeftKnee = "LeftLowerLeg",
	RightKnee = "RightLowerLeg",
}

-- Degrees. Arms hang down at 0: x = 90 points them forward. Positive x on the waist or neck leans
-- back, negative bends forward. Y turns a raised limb across the body.
local function rot(x: number, y: number?, z: number?): CFrame
	return CFrame.fromEulerAnglesYXZ(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end

local POSES: { [string]: Pose } = {
	-- down on the haunches, reaching for something on the ground
	Crouch = {
		Root = CFrame.new(0, -1.1, 0),
		Waist = rot(-32),
		Neck = rot(10),
		LeftHip = rot(68),
		RightHip = rot(68),
		LeftKnee = rot(-78),
		RightKnee = rot(-78),
		LeftShoulder = rot(62, -6),
		RightShoulder = rot(62, 6),
		LeftElbow = rot(12),
		RightElbow = rot(12),
	},
	-- a crate held against the chest; only the arms, so the legs can walk
	Carry = {
		Waist = rot(5),
		LeftShoulder = rot(58, -6),
		RightShoulder = rot(58, 6),
		LeftElbow = rot(38),
		RightElbow = rot(38),
	},
	-- leaning in over the boot, arms out
	Stow = {
		Waist = rot(-26),
		Neck = rot(12),
		LeftShoulder = rot(84, -6),
		RightShoulder = rot(84, 6),
		LeftElbow = rot(8),
		RightElbow = rot(8),
	},
	-- arms out in front, holding something out to someone (or ready to take it)
	Offer = {
		Waist = rot(-8),
		Neck = rot(-6),
		LeftShoulder = rot(78, -8),
		RightShoulder = rot(78, 8),
		LeftElbow = rot(14),
		RightElbow = rot(14),
	},
	-- the right hand up, forearm swung one way and then the other
	WaveA = {
		RightShoulder = rot(155, 0, 8),
		RightElbow = rot(28),
		Neck = rot(4),
	},
	WaveB = {
		RightShoulder = rot(150, 0, 36),
		RightElbow = rot(22),
		Neck = rot(4),
	},
	HandsUp = {
		LeftShoulder = rot(168, 0, -12),
		RightShoulder = rot(168, 0, 12),
		LeftElbow = rot(18),
		RightElbow = rot(18),
		Neck = rot(6),
	},
	-- on both knees, fingers laced behind the head
	Kneel = {
		Root = CFrame.new(0, -1.45, 0),
		Waist = rot(-6),
		Neck = rot(-22),
		LeftHip = rot(6),
		RightHip = rot(6),
		LeftKnee = rot(-98),
		RightKnee = rot(-98),
		LeftShoulder = rot(150, 0, -38),
		RightShoulder = rot(150, 0, 38),
		LeftElbow = rot(128),
		RightElbow = rot(128),
	},
}

local AIM_SECONDS = 0.75
local BLEND_OUT = 0.18

local clips: { [Model]: Clip } = {}
-- NPCs turning to face someone: their root (anchored) eases round to `to` over `seconds`
type Turn = { root: BasePart, from: CFrame, to: CFrame, started: number, seconds: number }
local turns: { [Model]: Turn } = {}
local aims: { [Model]: Aim } = {}
local folder: Folder

-- the local player's character turns toward this while it's set
local faceTarget: Vector3? = nil
local controlsLockedUntil = 0
local LOCKED_INPUTS = {
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Up,
	Enum.KeyCode.Down,
	Enum.KeyCode.Left,
	Enum.KeyCode.Right,
	Enum.KeyCode.Space,
	Enum.KeyCode.Thumbstick1,
	Enum.KeyCode.ButtonA,
}

local function motorsOf(character: Model): { [string]: Joint }
	local motors: { [string]: Joint } = {}
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return motors
	end
	for joint, partName in JOINT_PARTS do
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(joint)
		if motor and (motor:IsA("Motor6D") or motor:IsA("AnimationConstraint")) then
			motors[joint] = motor
		end
	end
	return motors
end

local function smooth(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

---------------------------------------------------------------------------------------------------
-- Local player: controls, walking, facing
---------------------------------------------------------------------------------------------------

-- Swallows movement input for a while; Humanoid:MoveTo still walks the character.
local function lockControls(seconds: number)
	if controlsLockedUntil == 0 then
		ContextActionService:BindActionAtPriority("ActionLock", function()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 10, table.unpack(LOCKED_INPUTS))
	end
	controlsLockedUntil = math.max(controlsLockedUntil, os.clock() + seconds)
end

local function isMine(character: Model): boolean
	return character == player.Character
end

local function walkTo(character: Model, target: Vector3)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and not humanoid.SeatPart then
		faceTarget = nil
		humanoid:MoveTo(target)
	end
end

local function updateLocal(dt: number)
	if controlsLockedUntil > 0 and os.clock() >= controlsLockedUntil then
		controlsLockedUntil = 0
		faceTarget = nil
		ContextActionService:UnbindAction("ActionLock")
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not character or not humanoid or not root then
		return
	end
	local aim = aims[character]
	local target = if aim then aim.target else faceTarget
	local turning = target ~= nil and humanoid.SeatPart == nil
	humanoid.AutoRotate = not turning
	if turning and target then
		local flat = Vector3.new(target.X, root.Position.Y, target.Z)
		if (flat - root.Position).Magnitude > 0.5 then
			root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, flat), math.min(1, dt * 16))
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Clips
---------------------------------------------------------------------------------------------------

local function stopClip(clip: Clip)
	if clips[clip.character] == clip then
		clips[clip.character] = nil
	end
	local crate = clip.crate
	if crate then
		clip.crate = nil
		crate:Destroy()
	end
end

local function startClip(character: Model, keys: { Key }, duration: number): Clip
	local previous = clips[character]
	if previous then
		stopClip(previous)
	end
	local seen: { [string]: boolean } = {}
	local joints = {}
	for _, key in keys do
		for joint in key.pose or {} do
			if not seen[joint] then
				seen[joint] = true
				table.insert(joints, joint)
			end
		end
	end
	local clip: Clip = {
		character = character,
		motors = motorsOf(character),
		joints = joints,
		keys = keys,
		duration = duration,
		started = os.clock(),
		legs = {},
		crate = nil,
		crateRest = 0,
		events = {},
	}
	clips[character] = clip
	return clip
end

local function poseClip(clip: Clip, t: number)
	local keys = clip.keys
	-- the two keys either side of now
	local a, b = keys[1], keys[#keys]
	for i = 1, #keys - 1 do
		if t >= keys[i].time and t <= keys[i + 1].time then
			a, b = keys[i], keys[i + 1]
			break
		end
	end
	local span = b.time - a.time
	local alpha = if span > 0 then smooth(math.clamp((t - a.time) / span, 0, 1)) else 1
	for _, joint in clip.joints do
		local motor = clip.motors[joint]
		if motor then
			-- a key that doesn't name this joint leaves it to the default animation
			local base = motor.Transform
			local from = if a.pose and a.pose[joint] then a.pose[joint] else base
			local to = if b.pose and b.pose[joint] then b.pose[joint] else base
			motor.Transform = from:Lerp(to, alpha)
		end
	end
end

local function updateClips()
	local now = os.clock()
	for character, clip in clips do
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local t = now - clip.started
		if not character.Parent or not humanoid or humanoid.Health <= 0 then
			stopClip(clip)
			continue
		end
		while #clip.events > 0 and clip.events[1].time <= t do
			table.remove(clip.events, 1).run()
		end
		if t <= clip.duration then
			poseClip(clip, t)
		elseif t > clip.duration + clip.crateRest then
			stopClip(clip)
		end
	end
end

-- The crate rides the torso, so it follows the arms and the walk.
local function heldSpot(character: Model): CFrame
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso.CFrame * CFrame.new(0, -0.45, -1.8)
	end
	return character:GetPivot()
end

local function updateCrates()
	local now = os.clock()
	for _, clip in clips do
		local crate = clip.crate
		if not crate then
			continue
		end
		local t = now - clip.started
		local leg: Leg? = nil
		for _, candidate in clip.legs do
			leg = candidate
			if t <= candidate.to then
				break
			end
		end
		if leg then
			local span = leg.to - leg.from
			local alpha = if span > 0 then smooth(math.clamp((t - leg.from) / span, 0, 1)) else 1
			local lift = Vector3.new(0, leg.arc * math.sin(alpha * math.pi), 0)
			crate.CFrame = leg.a():Lerp(leg.b(), alpha) + lift
		end
		local rest = t - clip.duration
		if rest > 0 and clip.crateRest > 0 then
			local fade = math.clamp((rest - clip.crateRest + 0.4) / 0.4, 0, 1)
			for _, part in crate.Parent and (crate.Parent :: Instance):GetChildren() or {} do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = fade
				end
			end
		end
	end
end

-- A wooden crate like the one in the boot, with two darker straps: a local prop, moved by setting
-- the anchored body's CFrame.
local function makeCrate(): BasePart
	local model = Instance.new("Model")
	model.Name = "CargoProp"
	local function part(name: string, size: Vector3, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.Parent = model
		return p
	end
	local size = MOVES.CrateSize
	local body = part("Body", size, Palette.Wood)
	body.Anchored = true
	local strap = Palette.Wood:Lerp(Color3.new(0, 0, 0), 0.35)
	for _, x in { -0.3, 0.3 } do
		local band = part("Strap", Vector3.new(0.22, size.Y + 0.06, size.Z + 0.06), strap)
		band.CFrame = body.CFrame * CFrame.new(x * size.X, 0, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = band
		weld.Parent = band
	end
	model.PrimaryPart = body
	model.Parent = folder
	return body
end

local function addCrate(clip: Clip, legs: { Leg }, rest: number)
	local body = makeCrate()
	clip.crate = body
	clip.legs = legs
	clip.crateRest = rest
	-- destroying the body alone would leave the straps
	body.Destroying:Once(function()
		local model = body.Parent
		if model then
			model:Destroy()
		end
	end)
end

local function fixed(cf: CFrame): () -> CFrame
	return function()
		return cf
	end
end

local function event(clip: Clip, time: number, run: () -> ())
	table.insert(clip.events, { time = time, run = run })
	table.sort(clip.events, function(a, b)
		return a.time < b.time
	end)
end

export type CargoInfo = {
	duration: number,
	seated: boolean,
	ground: CFrame, -- where the crate sits on the ground: by the contact, or at the dropoff
	boot: CFrame?, -- the crate's place in the player's car, when it's close enough
	bootStand: Vector3?, -- where to stand to reach the boot
	groundStand: Vector3?, -- where to stand to set the crate down (or hand it to the collector)
	walk: number, -- seconds between the ground spot and the boot
	approach: number?, -- unloading: seconds to walk to the boot first
	npc: Model?, -- the contact handing it over, or the collector taking it (nil if not streamed in)
}

-- Where a character holds a crate out to someone.
local function offerSpot(character: Model): CFrame
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso.CFrame * CFrame.new(0, -0.3, -2.6)
	end
	return character:GetPivot()
end

-- Eases an NPC round to face `target` (only on this client; the server turns them for real when
-- it matters).
local function turnNpc(npc: Model, target: Vector3, seconds: number)
	local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local from = root.CFrame
	local look = Vector3.new(target.X, from.Position.Y, target.Z)
	if (look - from.Position).Magnitude < 0.5 then
		return
	end
	turns[npc] = { root = root, from = from, to = CFrame.lookAt(from.Position, look), started = os.clock(), seconds = seconds }
end

local function updateTurns()
	local now = os.clock()
	for npc, turn in turns do
		local alpha = math.clamp((now - turn.started) / turn.seconds, 0, 1)
		if not npc.Parent then
			turns[npc] = nil
			continue
		end
		-- (an NPC's other parts hang off the root by their joints, so moving it moves them all)
		turn.root.CFrame = turn.from:Lerp(turn.to, smooth(alpha))
		if alpha >= 1 then
			turns[npc] = nil
		end
	end
end

-- The contact lifts the crate from beside them and holds it out; the player takes it, carries it
-- to the car and puts it in the boot. Sitting in the car, the contact swings it into the back.
local function loadWithContact(character: Model, npc: Model, info: CargoInfo)
	local boot = info.boot
	local ground = info.ground
	local function npcHands()
		return heldSpot(npc)
	end
	local function npcOffer()
		return offerSpot(npc)
	end
	if info.seated then
		local lifted = MOVES.NpcLiftSeconds
		local done = info.duration
		startClip(npc, {
			{ time = 0 },
			{ time = lifted * 0.45, pose = POSES.Crouch },
			{ time = lifted, pose = POSES.Carry },
			{ time = lifted + (done - lifted) * 0.35, pose = POSES.Offer },
			{ time = done + 0.3 },
		}, done + 0.3)
		if boot then
			local clip = startClip(character, { { time = 0 }, { time = done } }, done)
			addCrate(clip, {
				{ from = 0, to = lifted * 0.45, a = fixed(ground), b = fixed(ground), arc = 0 },
				{ from = lifted * 0.45, to = lifted, a = fixed(ground), b = npcHands, arc = 0 },
				{ from = lifted, to = done, a = npcHands, b = fixed(boot), arc = 3 },
			}, 0)
		end
		return
	end
	-- the contact: crouch, lift, hold it out, let go
	local hand = MOVES.HandSeconds
	local lifted = hand * 0.5
	local offered = hand * 0.8
	startClip(npc, {
		{ time = 0 },
		{ time = lifted * 0.5, pose = POSES.Crouch },
		{ time = lifted, pose = POSES.Carry },
		{ time = offered, pose = POSES.Offer },
		{ time = hand, pose = POSES.Offer },
		{ time = hand + 0.45 },
	}, hand + 0.45)
	-- the player: reach out, take it, carry it to the boot, put it in
	local arrived = hand + info.walk
	local done = info.duration
	local function hands()
		return heldSpot(character)
	end
	local clip = startClip(character, {
		{ time = 0 },
		{ time = offered * 0.8 },
		{ time = offered, pose = POSES.Offer },
		{ time = hand, pose = POSES.Carry },
		{ time = arrived, pose = POSES.Carry },
		{ time = arrived + (done - arrived) * 0.5, pose = if boot then POSES.Stow else POSES.Carry },
		{ time = done },
	}, done)
	addCrate(clip, {
		{ from = 0, to = lifted * 0.5, a = fixed(ground), b = fixed(ground), arc = 0 },
		{ from = lifted * 0.5, to = lifted, a = fixed(ground), b = npcHands, arc = 0 },
		{ from = lifted, to = offered, a = npcHands, b = npcOffer, arc = 0 },
		{ from = offered, to = hand, a = npcOffer, b = hands, arc = 0 },
		{ from = hand, to = arrived, a = hands, b = hands, arc = 0 },
		{ from = arrived, to = done, a = hands, b = if boot then fixed(boot) else hands, arc = 0.6 },
	}, 0)
	if isMine(character) then
		lockControls(done)
		faceTarget = npc:GetPivot().Position
		local stand = info.bootStand
		if stand and boot then
			event(clip, hand, function()
				walkTo(character, stand)
			end)
			event(clip, arrived, function()
				faceTarget = boot.Position
			end)
		end
	end
end

-- Lifted off the ground by the contact, carried to the car and put in the boot.
local function loadCargo(character: Model, info: CargoInfo)
	local npc = info.npc
	if npc and npc.Parent then
		loadWithContact(character, npc, info)
		return
	end
	local boot = info.boot
	if info.seated then
		-- the contact swings it into the back of the car while the driver waits
		if boot then
			local clip = startClip(character, { { time = 0 }, { time = info.duration } }, info.duration)
			addCrate(clip, { { from = 0, to = info.duration, a = fixed(info.ground), b = fixed(boot), arc = 3 } }, 0)
		end
		return
	end
	local lifted = MOVES.LiftSeconds
	local arrived = lifted + info.walk
	local done = info.duration
	local function hands()
		return heldSpot(character)
	end
	local clip = startClip(character, {
		{ time = 0 },
		{ time = lifted * 0.45, pose = POSES.Crouch },
		{ time = lifted, pose = POSES.Carry },
		{ time = arrived, pose = POSES.Carry },
		{ time = arrived + (done - arrived) * 0.5, pose = if boot then POSES.Stow else POSES.Carry },
		{ time = done },
	}, done)
	addCrate(clip, {
		{ from = 0, to = lifted * 0.45, a = fixed(info.ground), b = fixed(info.ground), arc = 0 },
		{ from = lifted * 0.45, to = lifted, a = fixed(info.ground), b = hands, arc = 0 },
		{ from = lifted, to = arrived, a = hands, b = hands, arc = 0 },
		{ from = arrived, to = done, a = hands, b = if boot then fixed(boot) else hands, arc = 0.6 },
	}, 0)
	if isMine(character) then
		lockControls(done)
		faceTarget = info.ground.Position
		local stand = info.bootStand
		if stand and boot then
			event(clip, lifted, function()
				walkTo(character, stand)
			end)
			event(clip, arrived, function()
				faceTarget = boot.Position
			end)
		end
	end
end

-- The collector's part of a delivery from `start` (seconds into the clip): arms out to take the
-- crate, hold it, then crouch and set it down beside them. Returns when it's down.
local function collectorTakes(npc: Model, start: number): number
	local took = start + MOVES.HandOverSeconds
	local down = took + MOVES.NpcPutDownSeconds * 0.7
	startClip(npc, {
		{ time = 0 },
		{ time = math.max(0, start - 0.35) },
		{ time = start + MOVES.HandOverSeconds * 0.6, pose = POSES.Offer },
		{ time = took, pose = POSES.Carry },
		{ time = down, pose = POSES.Crouch },
		{ time = took + MOVES.NpcPutDownSeconds },
	}, took + MOVES.NpcPutDownSeconds)
	return down
end

-- Out of the boot, carried over to the collector and handed over; they set it down beside them,
-- where it stays a moment. Sitting in the car, it goes straight from the back to the collector.
local function unloadWithCollector(character: Model, npc: Model, info: CargoInfo)
	local boot = info.boot
	local rest = MOVES.RestSeconds
	local ground = info.ground
	local function npcHands()
		return heldSpot(npc)
	end
	if info.seated or not boot or not info.bootStand then
		-- tossed from the car (or handed from where the player stands) into the collector's arms
		local toss = MOVES.TossSeconds
		local down = collectorTakes(npc, toss - MOVES.HandOverSeconds)
		local done = info.duration
		local start = if boot then boot else heldSpot(character)
		local clip = startClip(character, { { time = 0 }, { time = done } }, done)
		addCrate(clip, {
			{ from = 0, to = toss, a = fixed(start), b = npcHands, arc = if boot then 3 else 0.5 },
			{ from = toss, to = down, a = npcHands, b = fixed(ground), arc = 0 },
			{ from = down, to = done, a = fixed(ground), b = fixed(ground), arc = 0 },
		}, rest)
		return
	end
	local approach = info.approach or 0
	local lifted = approach + MOVES.LiftSeconds
	local arrived = lifted + info.walk
	local handed = arrived + MOVES.HandOverSeconds
	local down = collectorTakes(npc, arrived)
	local done = info.duration
	local function hands()
		return heldSpot(character)
	end
	local function offer()
		return offerSpot(character)
	end
	local clip = startClip(character, {
		{ time = 0 },
		{ time = approach },
		{ time = approach + MOVES.LiftSeconds * 0.5, pose = POSES.Stow },
		{ time = lifted, pose = POSES.Carry },
		{ time = arrived, pose = POSES.Carry },
		{ time = arrived + MOVES.HandOverSeconds * 0.6, pose = POSES.Offer },
		{ time = handed + 0.35 },
	}, done)
	event(clip, approach, function()
		addCrate(clip, {
			{ from = approach, to = lifted, a = fixed(boot), b = hands, arc = 0.6 },
			{ from = lifted, to = arrived, a = hands, b = hands, arc = 0 },
			{ from = arrived, to = arrived + MOVES.HandOverSeconds * 0.6, a = hands, b = offer, arc = 0 },
			{ from = arrived + MOVES.HandOverSeconds * 0.6, to = handed, a = offer, b = npcHands, arc = 0 },
			{ from = handed, to = down, a = npcHands, b = fixed(ground), arc = 0 },
			{ from = down, to = done, a = fixed(ground), b = fixed(ground), arc = 0 },
		}, rest)
	end)
	-- the collector watches the player come over
	event(clip, lifted, function()
		turnNpc(npc, info.groundStand or character:GetPivot().Position, 0.5)
	end)
	if isMine(character) then
		lockControls(handed + 0.2)
		local bootStand = info.bootStand
		if bootStand then
			walkTo(character, bootStand)
		end
		event(clip, approach, function()
			faceTarget = boot.Position
		end)
		local groundStand = info.groundStand
		if groundStand then
			event(clip, lifted, function()
				walkTo(character, groundStand)
			end)
		end
		event(clip, arrived, function()
			faceTarget = npc:GetPivot().Position
		end)
	end
end

-- Out of the boot, carried over and set down at the dropoff, where it stays a moment.
local function unloadCargo(character: Model, info: CargoInfo)
	local npc = info.npc
	if npc and npc.Parent then
		unloadWithCollector(character, npc, info)
		return
	end
	local boot = info.boot
	local rest = MOVES.RestSeconds
	if info.seated or not boot then
		-- from the car (or with no car around) the crate just goes down at the dropoff
		local start = if boot then boot else info.ground + Vector3.new(0, 2.5, 0)
		local clip = startClip(character, { { time = 0 }, { time = info.duration } }, info.duration)
		addCrate(clip, { { from = 0, to = info.duration, a = fixed(start), b = fixed(info.ground), arc = 3 } }, rest)
		return
	end
	local approach = info.approach or 0
	local lifted = approach + MOVES.LiftSeconds
	local arrived = lifted + info.walk
	local done = info.duration
	local function hands()
		return heldSpot(character)
	end
	local clip = startClip(character, {
		{ time = 0 },
		{ time = approach },
		{ time = approach + MOVES.LiftSeconds * 0.5, pose = POSES.Stow },
		{ time = lifted, pose = POSES.Carry },
		{ time = arrived, pose = POSES.Carry },
		{ time = arrived + (done - arrived) * 0.6, pose = POSES.Crouch },
		{ time = done },
	}, done)
	event(clip, approach, function()
		addCrate(clip, {
			{ from = approach, to = lifted, a = fixed(boot), b = hands, arc = 0.6 },
			{ from = lifted, to = arrived, a = hands, b = hands, arc = 0 },
			{ from = arrived, to = arrived + (done - arrived) * 0.6, a = hands, b = fixed(info.ground), arc = 0 },
			{ from = arrived + (done - arrived) * 0.6, to = done, a = fixed(info.ground), b = fixed(info.ground), arc = 0 },
		}, rest)
	end)
	if isMine(character) then
		lockControls(done)
		local bootStand = info.bootStand
		if bootStand then
			walkTo(character, bootStand)
		end
		event(clip, approach, function()
			faceTarget = boot.Position
		end)
		local groundStand = info.groundStand
		if groundStand then
			event(clip, lifted, function()
				walkTo(character, groundStand)
			end)
		end
		event(clip, arrived, function()
			faceTarget = info.ground.Position
		end)
	end
end

-- An NPC turns to `target` and waves (the contact or collector greeting the player on the way in).
function ActionController.greet(npc: Model, target: Vector3)
	if clips[npc] then
		return
	end
	turnNpc(npc, target, 0.45)
	startClip(npc, {
		{ time = 0 },
		{ time = 0.35, pose = POSES.WaveA },
		{ time = 0.6, pose = POSES.WaveB },
		{ time = 0.85, pose = POSES.WaveA },
		{ time = 1.1, pose = POSES.WaveB },
		{ time = 1.35, pose = POSES.WaveA },
		{ time = 1.75 },
	}, 1.75)
end

-- Hands up, then down on the knees with them behind the head until the police take over.
local function arrest(character: Model, info: { duration: number })
	local done = info.duration
	startClip(character, {
		{ time = 0 },
		{ time = 0.3, pose = POSES.HandsUp },
		{ time = 0.8, pose = POSES.HandsUp },
		{ time = 1.35, pose = POSES.Kneel },
		{ time = done, pose = POSES.Kneel },
	}, done)
	if isMine(character) then
		lockControls(done)
	end
end

-- Hit by a car (ImpactService): the player's own client throws the character (it owns its
-- physics), lets it tumble with the controls off, then stands it back up.
local function knockdown(character: Model, info: any)
	if not isMine(character) then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		return
	end
	local duration = if typeof(info) == "table" and typeof(info.duration) == "number" then info.duration else 1.8
	humanoid.PlatformStand = true
	if typeof(info) == "table" and typeof(info.velocity) == "Vector3" then
		root.AssemblyLinearVelocity = info.velocity
		root.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-4, 4), math.random(-8, 8))
	end
	lockControls(duration)
	task.delay(duration, function()
		if humanoid.Parent and humanoid.Health > 0 then
			humanoid.PlatformStand = false
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local function onAction(character: Model?, action: string, info: any)
	if not character or not character.Parent then
		return
	end
	if action == "LoadCargo" then
		loadCargo(character, info)
	elseif action == "UnloadCargo" then
		unloadCargo(character, info)
	elseif action == "Arrest" then
		arrest(character, info)
	elseif action == "Knockdown" then
		knockdown(character, info)
	end
end

---------------------------------------------------------------------------------------------------
-- Shooting
---------------------------------------------------------------------------------------------------

local function onShot(_origin: Vector3, hit: Vector3, _hitCharacter: boolean, shooter: Model?)
	if not shooter or not shooter.Parent then
		return
	end
	local aim = aims[shooter]
	if aim then
		aim.started = os.clock()
		aim.target = hit
	else
		aims[shooter] = { started = os.clock(), target = hit, motors = motorsOf(shooter) }
	end
end

-- Arm straight out at the target, the other hand steadying it, and a sharp kick up on every shot
-- that dies away in a fraction of a second. Runs after the clips, on top of the tool hold pose.
local function updateAims()
	local now = os.clock()
	for character, aim in aims do
		local age = now - aim.started
		local torso = character:FindFirstChild("UpperTorso") :: BasePart?
		if age > AIM_SECONDS or not character.Parent or not torso then
			aims[character] = nil
			continue
		end
		local toTarget = aim.target - torso.Position
		local pitch = 0
		if toTarget.Magnitude > 1 then
			pitch = math.clamp(math.deg(math.asin(toTarget.Unit.Y)), -45, 45)
		end
		local kick = math.exp(-age * 15)
		local weight = math.min(1, age / 0.05 + 0.4) * math.clamp((AIM_SECONDS - age) / BLEND_OUT, 0, 1)
		local pose: Pose = {
			RightShoulder = rot(90 + pitch + kick * 17, 8),
			RightElbow = rot(kick * 20),
			LeftShoulder = rot(78 + pitch, -34),
			LeftElbow = rot(34),
			Waist = rot(kick * 5, 6),
			Neck = rot(pitch * 0.6, -6),
		}
		for joint, target in pose do
			local motor = aim.motors[joint]
			if motor then
				motor.Transform = motor.Transform:Lerp(target, weight)
			end
		end
	end
end

function ActionController.init()
	folder = Instance.new("Folder")
	folder.Name = "ActionProps"
	folder.Parent = workspace

	Remotes.event("CharacterAction").OnClientEvent:Connect(onAction)
	Remotes.event("ShotFired").OnClientEvent:Connect(onShot)

	-- after the Animator has written this frame's pose, before the character is drawn
	RunService.PreSimulation:Connect(function(dt)
		updateLocal(dt)
		updateTurns()
		updateClips()
		updateAims()
	end)
	RunService.RenderStepped:Connect(updateCrates)
end

-- Studio check: what's playing right now.
function ActionController.debugPlaying(): { [string]: boolean }
	local playing: { [string]: boolean } = {}
	for character in clips do
		playing[character.Name] = true
	end
	return playing
end

return ActionController
