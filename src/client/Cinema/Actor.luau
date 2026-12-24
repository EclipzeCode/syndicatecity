--!strict
-- Somebody in a cutscene: a copy, on this client only, of one of the tales' people (ReplicatedStorage's
-- TaleCast) or of a player. They stand and breathe, take up poses (Poses), look at each other, walk from
-- one place to another, hold things, and talk (Face).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Face = require(script.Parent.Face)
local Poses = require(script.Parent.Poses)
local Rig = require(script.Parent.Parent.Controllers.Rig)

local rot, smooth = Rig.rot, Rig.smooth

local Actor = {}
Actor.__index = Actor

local BLEND = 0.45
local STEP = 5.2 -- studs a full stride covers

type Arm = { shoulder: Vector3, elbow: Vector3, hand: Vector3 }
export type Actor = typeof(setmetatable({} :: {
	model: Model,
	root: BasePart,
	head: BasePart,
	-- how far the root is above the ground they're on
	lift: number,
	-- their feet
	at: CFrame,
	motors: { [string]: any },
	arms: { [string]: Arm },
	face: any,
	pose: Poses.Pose,
	before: { [string]: CFrame },
	last: { [string]: CFrame },
	since: number,
	seed: number,
	lookAt: (() -> Vector3?)?,
	turn: Vector2,
	path: { from: CFrame, to: CFrame, over: number, t: number, turn: CFrame? }?,
	walked: number,
	held: { [string]: Model },
}, Actor))

local function attach(joint: any): (CFrame, CFrame)
	if joint:IsA("Motor6D") then
		return joint.C0, joint.C1
	end
	local a, b = joint.Attachment0 :: Attachment?, joint.Attachment1 :: Attachment?
	return if a then a.CFrame else CFrame.identity, if b then b.CFrame else CFrame.identity
end

local function measure(motors: { [string]: any }, model: Model, side: string): Arm?
	local s, e, w = motors[side .. "Shoulder"], motors[side .. "Elbow"], motors[side .. "Wrist"]
	if not s or not e or not w then
		return nil
	end
	local s0, s1 = attach(s)
	local e0, e1 = attach(e)
	local w0, w1 = attach(w)
	return { shoulder = s0.Position, elbow = e0.Position - s1.Position, hand = (w0.Position - e1.Position) - w1.Position }
end

-- The shoulder's and elbow's turns that put the hand at `target` (from the middle of the chest), with the
-- elbow out toward `pole`.
local function reach(arm: Arm, target: Vector3, pole: Vector3): (CFrame, CFrame)
	local to = target - arm.shoulder
	local a, b = arm.elbow.Magnitude, arm.hand.Magnitude
	local d = math.clamp(to.Magnitude, math.abs(a - b) + 0.05, a + b - 0.02)
	-- how far the elbow has to bend for the hand to be that far off
	local inside = math.acos(math.clamp((a * a + b * b - d * d) / (2 * a * b), -1, 1))
	local elbow = CFrame.Angles(math.pi - inside, 0, 0)
	local v = arm.elbow + elbow:VectorToWorldSpace(arm.hand)
	local function frame(along: Vector3, out: Vector3): CFrame
		local x = along.Unit
		local y = out - x * out:Dot(x)
		y = if y.Magnitude > 1e-3 then y.Unit else (Vector3.yAxis - x * x.Y).Unit
		return CFrame.fromMatrix(Vector3.zero, x, y, x:Cross(y))
	end
	local now = frame(v, arm.elbow)
	local want = frame(to, pole)
	return want * now:Inverse(), elbow
end

function Actor.source(kind: string): Model?
	local cast = ReplicatedStorage:FindFirstChild("TaleCast")
	local model = cast and cast:FindFirstChild(kind)
	return if model and model:IsA("Model") then model else nil
end

-- A copy of a player as they look now.
function Actor.copyOf(character: Model): Model?
	local was = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = was
	for _, d in copy:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Tool") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("ForceField") or d:IsA("ProximityPrompt") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
			-- (whatever the camera or a car seat was hiding)
		end
	end
	return copy
end

function Actor.new(model: Model, at: CFrame, parent: Instance): Actor?
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = model:FindFirstChild("Head") :: BasePart?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not root or not head then
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = d == root
			d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
			d.AssemblyLinearVelocity = Vector3.zero
		end
	end
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.EvaluateStateMachine = false
	end
	local lift = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	local motors = Rig.motorsOf(model)
	local arms: { [string]: Arm } = {}
	for _, side in { "Left", "Right" } do
		local arm = measure(motors, model, side)
		if arm then
			arms[side] = arm
		end
	end
	local self = setmetatable({
		model = model, root = root, head = head, lift = lift, at = at, motors = motors, arms = arms, face = nil :: any,
		pose = Poses.stand, before = {}, last = {}, since = BLEND, seed = math.random() * 100,
		lookAt = nil, turn = Vector2.zero, path = nil, walked = 0, held = {},
	}, Actor) :: any
	model:PivotTo(at * CFrame.new(0, lift, 0))
	model.Parent = parent
	self.face = Face.of(model)
	return self
end

function Actor.setPose(self: Actor, name: string)
	local pose = Poses[name]
	assert(pose, `no pose called {name}`)
	self.pose = pose
	self.before = table.clone(self.last)
	self.since = 0
end

-- Walks (or, sitting down or being pulled, slides) to `to` over that many seconds.
function Actor.move(self: Actor, to: CFrame, over: number)
	if over <= 0 then
		self.at = to
		self.path = nil
		return
	end
	self.path = { from = self.at, to = to, over = over, t = 0, turn = nil }
end

function Actor.talk(self: Actor, seconds: number)
	if self.face then
		self.face:talk(seconds)
	end
end

function Actor.setFace(self: Actor, look: string)
	if self.face then
		self.face:set(look)
	end
end

-- Puts a prop in their hand ("Right" or "Left"); in front of both when they're carrying something.
function Actor.hold(self: Actor, prop: Model, side: string?)
	local hand = self.model:FindFirstChild(`{side or "Right"}Hand`) :: BasePart?
	local handle = prop.PrimaryPart
	if not hand or not handle then
		return
	end
	local weld = Instance.new("Weld")
	weld.Name = "Held"
	weld.Part0, weld.Part1 = hand, handle
	-- (upright in the palm, whichever way the arm's bent, is up to `step`)
	weld.Parent = handle
	handle.Anchored = false
	self.held[prop.Name] = prop
end

function Actor.letGo(self: Actor, prop: Model)
	local handle = prop.PrimaryPart
	local weld = handle and handle:FindFirstChild("Held")
	if weld and handle then
		handle.Anchored = true
		weld:Destroy()
	end
	self.held[prop.Name] = nil
end

function Actor.eyes(self: Actor): Vector3
	return self.head.Position + Vector3.new(0, 0.12, 0)
end

function Actor.step(self: Actor, dt: number)
	local clock = os.clock()
	local moving = 0
	local path = self.path
	if path then
		path.t += dt
		local k = math.min(1, path.t / path.over)
		local along = path.to.Position - path.from.Position
		local flat = Vector3.new(along.X, 0, along.Z)
		local far = flat.Magnitude
		local position = path.from.Position:Lerp(path.to.Position, k)
		if far > 0.6 and not self.pose.legs then
			-- faces where they're going, and at the end the way they'll stand
			local facing = CFrame.lookAlong(Vector3.zero, flat.Unit)
			local turned = path.from.Rotation:Lerp(facing, math.min(1, path.t / 0.35))
			local left = path.over - path.t
			if left < 0.4 then
				turned = facing:Lerp(path.to.Rotation, 1 - math.max(0, left) / 0.4)
			end
			self.at = CFrame.new(position) * turned
			moving = math.min(1, path.t / 0.2, math.max(0, left) / 0.2)
			self.walked += far / path.over * dt
		else
			self.at = CFrame.new(position) * path.from.Rotation:Lerp(path.to.Rotation, smooth(k))
		end
		if k >= 1 then
			self.path = nil
			self.at = path.to
		end
	end

	self.since += dt
	local mix = smooth(math.min(1, self.since / BLEND))
	local pose = self.pose
	local breath = math.sin(clock * 1.7 + self.seed)
	local shift = math.noise(clock * 0.22, self.seed)
	local joints: { [string]: CFrame } = {}

	-- what keeps moving in the pose
	local right, left = pose.right, pose.left
	local root = pose.root or CFrame.identity
	local waist, neck = pose.waist or CFrame.identity, pose.neck or CFrame.identity
	if pose.move == "wave" then
		right += Vector3.new(math.sin(clock * 9) * 0.45, 0, 0)
	elseif pose.move == "scrape" then
		right += Vector3.new(0, math.sin(clock * 5) * 0.22, math.sin(clock * 5) * -0.12)
	elseif pose.move == "stir" then
		right += Vector3.new(math.cos(clock * 6) * 0.1, 0, math.sin(clock * 6) * 0.1)
	elseif pose.move == "pull" then
		local heave = math.max(0, math.sin(clock * 3.2))
		root *= CFrame.new(0, 0, heave * 0.35)
		waist *= rot(heave * 10)
	elseif pose.move == "shake" then
		waist *= rot(math.sin(clock * 11) * 2.4)
	elseif pose.move == "dance" then
		local beat = math.sin(clock * 6.4)
		root *= CFrame.new(beat * 0.25, -math.abs(beat) * 0.12, 0) * rot(0, beat * 14)
		waist *= rot(0, -beat * 10, beat * 6)
		right += Vector3.new(0, beat * 0.45, 0)
		left += Vector3.new(0, -beat * 0.45, 0)
	end
	right += Vector3.new(0, breath * 0.02, 0)
	left += Vector3.new(0, breath * 0.02, 0)

	-- walking swings the legs, and the arms if they've nothing better to do
	if moving > 0 then
		local swing = math.sin(self.walked / STEP * math.pi * 2)
		local lifted = math.cos(self.walked / STEP * math.pi * 2)
		joints.LeftHip = rot(swing * 32 * moving)
		joints.RightHip = rot(-swing * 32 * moving)
		joints.LeftKnee = rot(-(8 + math.max(0, lifted) * 46) * moving)
		joints.RightKnee = rot(-(8 + math.max(0, -lifted) * 46) * moving)
		root *= CFrame.new(0, math.abs(swing) * -0.1 * moving, 0)
		if pose == Poses.stand then
			right += Vector3.new(0, math.abs(swing) * 0.12, swing * -0.6) * moving
			left += Vector3.new(0, math.abs(swing) * 0.12, swing * 0.6) * moving
		end
	else
		for name, turn in pose.legs or {} do
			joints[name] = turn
		end
		if not pose.legs then
			-- weight from one foot to the other
			root *= CFrame.new(shift * 0.09, 0, 0) * rot(0, 0, shift * 1.4)
			joints.LeftHip = rot(0, 0, -shift * 2.2 - 2)
			joints.RightHip = rot(0, 0, -shift * 2.2 + 2)
		end
	end
	joints.Root = root
	joints.Waist = waist * rot(breath * 0.9, shift * 3)

	-- looking at somebody: the eyes first, then the head, then a little of the chest
	local yaw, pitch = 0, 0
	local target = self.lookAt and self.lookAt()
	if target then
		local from = self.at * CFrame.new(0, self.lift + 1.6 + root.Position.Y, 0)
		local way = from:PointToObjectSpace(target)
		yaw = math.clamp(math.deg(math.atan2(-way.X, -way.Z)), -82, 82)
		pitch = math.clamp(math.deg(math.atan2(way.Y, Vector3.new(way.X, 0, way.Z).Magnitude)), -30, 34)
	end
	local ease = math.min(1, dt * 5)
	self.turn += (Vector2.new(yaw, pitch) - self.turn) * ease
	joints.Waist *= rot(0, self.turn.X * 0.2)
	joints.Neck = neck:Lerp(CFrame.identity, if target then 0.55 else 0) * rot(self.turn.Y * 0.85, self.turn.X * 0.68, shift * 1.5)
	if self.face then
		self.face.eyes = Vector2.new(math.clamp(-(yaw - self.turn.X) / 40 - self.turn.X * 0.004, -0.9, 0.9), math.clamp((pitch - self.turn.Y) / 30, -0.8, 0.8))
		self.face:step(dt)
	end

	for side, hand in { Right = right, Left = left } do
		local arm = self.arms[side]
		if arm then
			local out = if side == "Right" then 1 else -1
			local pole = (if side == "Right" then pose.rightPole else pose.leftPole) or Vector3.new(out * 0.45, -0.7, 0.75)
			joints[side .. "Shoulder"], joints[side .. "Elbow"] = reach(arm, hand, pole)
			joints[side .. "Wrist"] = CFrame.identity
		end
	end

	for name, motor in self.motors do
		local goal = joints[name] or CFrame.identity
		local from = self.before[name]
		if from and mix < 1 then
			goal = from:Lerp(goal, mix)
		end
		self.last[name] = goal
		motor.Transform = goal
	end
	self.root.CFrame = self.at * CFrame.new(0, self.lift, 0)

	-- things in hand stay upright, facing the way they do
	for _, prop in self.held do
		local handle = prop.PrimaryPart
		local weld = handle and handle:FindFirstChild("Held") :: Weld?
		local hand = weld and weld.Part0
		if weld and hand then
			local up = CFrame.new(hand.Position) * self.at.Rotation
			weld.C0 = hand.CFrame:ToObjectSpace(up * (if self.pose.reads then CFrame.new(-0.3, 0.15, -0.2) * rot(-28) * CFrame.Angles(0, math.pi, 0) else CFrame.new(0, 0.05, -0.28)))
		end
	end
end

function Actor.destroy(self: Actor)
	self.model:Destroy()
end

return Actor
