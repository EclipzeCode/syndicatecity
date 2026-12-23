--!strict
-- How a character handles the pistol, for every character this client can see: held low in both
-- hands when it's out, brought up at the target to fire with a kick that runs through the arms and
-- shoulders, the slide snapping back on each shot (and staying back on an empty magazine), and a
-- reload: the old magazine drops, the left hand fetches a new one and works the slide.
--
-- Poses are written to the joints each frame on top of the default animations (see
-- ActionController, which calls update), so the legs keep walking. The local player's own shots
-- are shown the moment they click (predict) instead of after the trip to the server and back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Rig = require(script.Parent.Rig)
local ShotEffects = require(script.Parent.ShotEffects)

local ShootingAnimation = {}

local rot, smooth = Rig.rot, Rig.smooth
local player = Players.LocalPlayer
local WEAPON = Config.Weapons.Pistol

-- the gun stays up this long after a shot, then comes back down
local AIM_SECONDS = 1.1
local AIM_OUT = 0.3
-- time to bring it up for the first shot (the kick shows meanwhile)
local AIM_IN = 0.07
-- the player's character keeps turning to the target this long
local FACE_SECONDS = 0.75
-- how far the slide travels (studs), and how long it takes to go back and come home
local SLIDE_TRAVEL = 0.42
local SLIDE_BACK = 0.03
local SLIDE_HOME = 0.08
-- a predicted shot the server never confirmed is forgotten after this long
local PREDICT_SECONDS = 1

type Gun = {
	character: Model,
	tool: Tool,
	motors: { [string]: Rig.Joint },
	slide: Weld?,
	slideHome: CFrame,
	mag: BasePart?,
	-- how far it's out of the holster, 0 to 1
	out: number,
	shotAt: number,
	target: Vector3?,
	-- when the gun last started coming up, and this shot's random sideways roll
	raisedAt: number,
	roll: number,
	reloadAt: number?,
	magDropped: boolean,
}

local guns: { [Model]: Gun } = {}
local predicted: { number } = {}

-- low, both hands on it, pointing at the ground ahead
local READY: Rig.Pose = {
	RightShoulder = rot(38, 16),
	RightElbow = rot(34),
	RightWrist = rot(-8),
	LeftShoulder = rot(46, -34),
	LeftElbow = rot(40),
	Waist = rot(-2, -4),
}

-- the reload, over Config's ReloadSeconds (times are fractions of it)
local RELOAD: { { at: number, pose: Rig.Pose } } = {
	-- gun in to the chest, tipped over to see the grip
	{
		at = 0.16,
		pose = {
			RightShoulder = rot(34, 24),
			RightElbow = rot(72),
			RightWrist = rot(0, 0, 28),
			LeftShoulder = rot(40, -34),
			LeftElbow = rot(62),
			Neck = rot(-18, -4),
			Waist = rot(-3, -4),
		},
	},
	-- left hand to the belt for a new magazine
	{
		at = 0.4,
		pose = {
			RightShoulder = rot(34, 24),
			RightElbow = rot(74),
			RightWrist = rot(0, 0, 30),
			LeftShoulder = rot(-22, 4, -10),
			LeftElbow = rot(46),
			Neck = rot(-20, 8),
			Waist = rot(-4, 8),
		},
	},
	-- up into the grip
	{
		at = 0.62,
		pose = {
			RightShoulder = rot(36, 24),
			RightElbow = rot(72),
			RightWrist = rot(0, 0, 24),
			LeftShoulder = rot(34, -40),
			LeftElbow = rot(58),
			Neck = rot(-18, -4),
			Waist = rot(-3, -4),
		},
	},
	-- over the top, and the slide pulled back
	{
		at = 0.76,
		pose = {
			RightShoulder = rot(44, 20),
			RightElbow = rot(56),
			RightWrist = rot(0, 0, 4),
			LeftShoulder = rot(52, -42),
			LeftElbow = rot(58),
			Neck = rot(-10, -4),
			Waist = rot(-1, -4),
		},
	},
	{
		at = 0.86,
		pose = {
			RightShoulder = rot(50, 18),
			RightElbow = rot(48),
			RightWrist = rot(0),
			LeftShoulder = rot(34, -30),
			LeftElbow = rot(78),
			Neck = rot(-6, -2),
			Waist = rot(1, -6),
		},
	},
}
local MAG_OUT, MAG_IN = 0.2, 0.62
local RACK_FROM, RACK_TO = 0.78, 0.88

local function gunOf(character: Model): Gun?
	local tool = character:FindFirstChild("Pistol")
	local known = guns[character]
	if not tool or not tool:IsA("Tool") then
		guns[character] = nil
		return nil
	end
	if known and known.tool == tool and known.motors.RightShoulder then
		return known
	end
	local handle = tool:FindFirstChild("Handle")
	local slidePart = tool:FindFirstChild("Slide")
	local slide = slidePart and slidePart:FindFirstChildOfClass("Weld")
	local mag = tool:FindFirstChild("Mag")
	if not handle then
		return nil
	end
	local gun: Gun = {
		character = character,
		tool = tool,
		motors = Rig.motorsOf(character),
		slide = slide,
		slideHome = if slide then slide.C0 else CFrame.identity,
		mag = if mag and mag:IsA("BasePart") then mag else nil,
		out = 0,
		shotAt = -math.huge,
		target = nil,
		raisedAt = -math.huge,
		roll = 0,
		reloadAt = nil,
		magDropped = false,
	}
	guns[character] = gun
	return gun
end

-- The kick, `age` seconds after a shot: up hard within a couple of frames, then down past where it
-- started and settled, all in about a quarter of a second.
local function kickAt(age: number): number
	if age < 0 or age > 0.5 then
		return 0
	end
	return 2.25 * math.exp(-14 * age) * math.sin(22 * age)
end

local function fire(character: Model, target: Vector3)
	local gun = gunOf(character)
	if not gun then
		return
	end
	local now = os.clock()
	if now - gun.shotAt > AIM_SECONDS then
		gun.raisedAt = now
	end
	gun.shotAt = now
	gun.target = target
	gun.roll = (math.random() - 0.5) * 2
	gun.out = 1
	ShotEffects.muzzle(gun.tool)
end

-- The local player pulled the trigger: shows it at once, if the server's going to allow it.
-- Returns whether it did.
function ShootingAnimation.predict(target: Vector3): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local tool = character and character:FindFirstChild("Pistol")
	if not character or not humanoid or humanoid.Health <= 0 or not tool or (humanoid.SeatPart and not SeatShooting.seatOf(player)) then
		return false
	end
	if player:GetAttribute("Reloading") == true or player:GetAttribute("Jailed") or ((tool:GetAttribute("Ammo") :: number?) or 0) <= 0 then
		return false
	end
	table.insert(predicted, os.clock())
	fire(character, target)
	return true
end

-- A shot the server sent out (ShotFired). `shooter` is nil for the police.
function ShootingAnimation.shot(shooter: Model?, origin: Vector3, hit: Vector3)
	if not shooter or not shooter.Parent then
		ShotEffects.muzzleAt(origin, hit)
		return
	end
	if shooter == player.Character then
		local now = os.clock()
		while predicted[1] and now - predicted[1] > PREDICT_SECONDS do
			table.remove(predicted, 1)
		end
		if predicted[1] then
			-- already shown; just the exact spot it hit
			table.remove(predicted, 1)
			local gun = guns[shooter]
			if gun then
				gun.target = hit
			end
			return
		end
	end
	if gunOf(shooter) then
		fire(shooter, hit)
	else
		ShotEffects.muzzleAt(origin, hit)
	end
end

-- What this character is turning to shoot at, if it just has.
function ShootingAnimation.facing(character: Model): Vector3?
	local gun = guns[character]
	return if gun and os.clock() - gun.shotAt < FACE_SECONDS then gun.target else nil
end

-- Whether the character is still up from a shot (leaning out, from a car).
function ShootingAnimation.isShooting(character: Model): boolean
	local gun = guns[character]
	return gun ~= nil and os.clock() - gun.shotAt < AIM_SECONDS + AIM_OUT
end

-- Out of the window to shoot, turned to the target as a whole (the waist and arms do the rest on
-- foot, where the feet turn too).
local function leanPose(gun: Gun, root: BasePart, seat: BasePart, car: Model): CFrame
	local yaw = 0
	if gun.target then
		local flat = root.CFrame:VectorToObjectSpace(gun.target - root.Position)
		yaw = math.atan2(-flat.X, -flat.Z)
	end
	local chassis = car.PrimaryPart :: BasePart
	local out = root.CFrame:VectorToObjectSpace(chassis.CFrame:VectorToWorldSpace(SeatShooting.lean(seat, car)))
	return CFrame.new(out) * CFrame.Angles(0, yaw, 0)
end

local function aimPose(gun: Gun, root: BasePart, torso: BasePart, age: number, turned: boolean): Rig.Pose
	local pitch, yaw = 0, 0
	local target = gun.target
	if target then
		local toTarget = target - torso.Position
		if toTarget.Magnitude > 1 then
			pitch = math.clamp(math.deg(math.asin(toTarget.Unit.Y)), -50, 55)
			local flat = root.CFrame:VectorToObjectSpace(toTarget)
			-- (leaning out of a car, the whole body's turned already: leanPose)
			yaw = if turned then 0 else math.clamp(math.deg(math.atan2(-flat.X, -flat.Z)), -50, 50)
		end
	end
	local k = kickAt(age)
	return {
		-- arms nearly straight with a little give in the elbows, which is where the kick goes
		RightShoulder = rot(80 + pitch + k * 9, 12 - k * 2),
		RightElbow = rot(10 + k * 20),
		RightWrist = rot(k * 16, 0, gun.roll * k * 7),
		LeftShoulder = rot(74 + pitch + k * 8, -36),
		LeftElbow = rot(24 + k * 14),
		LeftWrist = rot(k * 6),
		-- shoulders rocked back, the right one most
		Waist = rot(-4 + k * 6, yaw - k * 4),
		Neck = rot(pitch * 0.5 + 2 - k * 4, -2),
	}
end

local function reloadPose(t: number): Rig.Pose
	local from, to = { at = 0, pose = READY }, RELOAD[1]
	for i, key in RELOAD do
		if t < key.at then
			to = key
			break
		end
		from = key
		to = RELOAD[i + 1] or { at = 1, pose = READY }
	end
	local alpha = smooth(math.clamp((t - from.at) / (to.at - from.at), 0, 1))
	local pose: Rig.Pose = {}
	for joint, a in from.pose do
		pose[joint] = a:Lerp(to.pose[joint] or CFrame.identity, alpha)
	end
	for joint, b in to.pose do
		if not pose[joint] then
			pose[joint] = CFrame.identity:Lerp(b, alpha)
		end
	end
	return pose
end

local function setMag(gun: Gun, shown: boolean)
	if gun.mag then
		gun.mag.Transparency = if shown then 0 else 1
	end
end

-- Where the slide is, 0 (home) to 1 (all the way back).
local function slideAt(gun: Gun, age: number, reload: number?): number
	if reload then
		if reload >= RACK_FROM then
			local pull = (reload - RACK_FROM) / (RACK_TO - RACK_FROM)
			return if pull < 0.75 then smooth(math.min(1, pull / 0.75)) elseif pull < 1 then 1 - (pull - 0.75) / 0.25 else 0
		end
	elseif age < SLIDE_BACK then
		return age / SLIDE_BACK
	end
	if gun.tool:GetAttribute("Ammo") == 0 then
		return 1
	end
	return if age < SLIDE_BACK + SLIDE_HOME then 1 - (age - SLIDE_BACK) / SLIDE_HOME else 0
end

local function blend(gun: Gun, pose: Rig.Pose, weight: number)
	for joint, target in pose do
		local motor = gun.motors[joint]
		if motor then
			motor.Transform = motor.Transform:Lerp(target, weight)
		end
	end
end

local function updateGun(gun: Gun, owner: Player, dt: number)
	local character = gun.character
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local torso = character:FindFirstChild("UpperTorso") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root or not torso then
		return
	end
	local now = os.clock()
	local age = now - gun.shotAt

	-- reloading
	local reload: number? = nil
	if owner:GetAttribute("Reloading") == true then
		local started = gun.reloadAt
		if not started then
			started = now
			gun.reloadAt = now
			gun.magDropped = false
			ShotEffects.reload(gun.tool)
		end
		reload = math.min(1, (now - (started :: number)) / WEAPON.ReloadSeconds)
		if (reload :: number) >= MAG_OUT and not gun.magDropped then
			gun.magDropped = true
			if gun.mag then
				ShotEffects.dropMag(gun.mag)
			end
		end
		setMag(gun, (reload :: number) < MAG_OUT or (reload :: number) >= MAG_IN)
	elseif gun.reloadAt then
		gun.reloadAt = nil
		setMag(gun, true)
	end

	if gun.slide then
		gun.slide.C0 = gun.slideHome * CFrame.new(0, 0, SLIDE_TRAVEL * slideAt(gun, age, reload))
	end

	-- sitting down, the hands are for the wheel; a partner in the passenger seat can lean out of the
	-- window and shoot
	local seat, car = SeatShooting.seatOf(owner)
	local held = (humanoid.SeatPart == nil or seat ~= nil) and humanoid:GetState() ~= Enum.HumanoidStateType.Swimming
	gun.out = math.clamp(gun.out + (if held then dt else -dt) / 0.18, 0, 1)
	local out = smooth(gun.out)
	if out <= 0 then
		return
	end
	if reload then
		blend(gun, reloadPose(reload), out)
		return
	end
	blend(gun, READY, out)
	if age < AIM_SECONDS + AIM_OUT then
		local up = math.clamp(0.45 + (now - gun.raisedAt) / AIM_IN, 0, 1) * (1 - smooth(math.clamp((age - AIM_SECONDS) / AIM_OUT, 0, 1)))
		blend(gun, aimPose(gun, root, torso, age, seat ~= nil), up * out)
		if seat and car then
			local motor = gun.motors.Root
			if motor then
				motor.Transform = motor.Transform:Lerp(leanPose(gun, root, seat, car), up * out)
			end
		end
	end
end

-- The local player's view gets a nudge from each shot.
local function updateView(gun: Gun?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local offset = Vector3.zero
	if gun then
		local k = kickAt(os.clock() - gun.shotAt)
		offset = Vector3.new(gun.roll * k * 0.06, k * 0.1, k * 0.22)
	end
	if humanoid.CameraOffset ~= offset then
		humanoid.CameraOffset = offset
	end
end

-- Every frame, after the Animator has posed everyone (ActionController, PreSimulation). `busy`
-- says which characters are doing something else with their hands (carrying, being arrested).
function ShootingAnimation.update(dt: number, busy: (Model) -> boolean)
	for character in guns do
		if not character.Parent then
			guns[character] = nil
		end
	end
	for _, owner in Players:GetPlayers() do
		local character = owner.Character
		local gun = if character then gunOf(character) else nil
		if gun and not busy(gun.character) then
			updateGun(gun, owner, dt)
		end
		if owner == player then
			updateView(gun)
		end
	end
end

return ShootingAnimation
