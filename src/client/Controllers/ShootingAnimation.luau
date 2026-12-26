--!strict
-- How a character handles their weapon, for every character this client can see. A gun: held low in both
-- hands when it's out, brought up at the target to fire with a kick that runs through the arms and
-- shoulders, the slide snapping back on each shot (and staying back on an empty magazine), and a
-- reload: the old magazine drops, the left hand fetches a new one and works the slide. A shotgun has
-- the left hand on its pump, and is loaded a shell at a time. A baton is swung, smoke is thrown.
--
-- Poses are written to the joints each frame on top of the default animations (see
-- ActionController, which calls update), so the legs keep walking. The local player's own shots
-- are shown the moment they click (predict) instead of after the trip to the server and back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Rig = require(script.Parent.Rig)
local ScopeController = require(script.Parent.ScopeController)
local ShotEffects = require(script.Parent.ShotEffects)

local ShootingAnimation = {}

local rot, smooth = Rig.rot, Rig.smooth
local player = Players.LocalPlayer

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
-- a shotgun's pump: when it starts back, when it's home, and how far it goes
local PUMP_FROM, PUMP_TO, PUMP_TRAVEL = 0.22, 0.6, 0.55
-- a swing or a throw, start to finish
local SWING_SECONDS = 0.42
-- how hard each kicks, where that isn't the usual 1 (or 1.5 for a long one)
local KICK: { [string]: number } = { Revolver = 1.6, DoubleBarrel = 2, Smg = 0.55 }
-- a lever's swing, how far barrels drop open, and how a cylinder turns with each shot
local LEVER_SWING, BREAK_OPEN = math.rad(56), math.rad(-32)
local CYLINDER_TURN, CYLINDER_SECONDS = math.rad(60), 0.14
local SLIDE_HOME = 0.08
-- a predicted shot the server never confirmed is forgotten after this long
local PREDICT_SECONDS = 1

type Gun = {
	character: Model,
	tool: Tool,
	weapon: Weapons.Def,
	motors: { [string]: Rig.Joint },
	slide: Weld?,
	slideHome: CFrame,
	mag: BasePart?,
	-- how far it's out of the holster, 0 to 1
	out: number,
	shotAt: number,
	target: Vector3?,
	-- how far it's up because they're aiming down it, 0 to 1
	aimed: number,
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

-- a long gun: across the body, the left hand out on the pump
local READY_LONG: Rig.Pose = {
	RightShoulder = rot(6, 8),
	RightElbow = rot(64),
	RightWrist = rot(-4),
	LeftShoulder = rot(42, -50),
	LeftElbow = rot(26),
	Waist = rot(-2, -10),
}
-- a baton or a smoke can: up by the shoulder, in one hand
local READY_ONE: Rig.Pose = {
	RightShoulder = rot(22, 6),
	RightElbow = rot(72),
	RightWrist = rot(-6),
}
-- a swing: back over the shoulder, across and down, and home (seconds as fractions of SWING_SECONDS)
local SWING: { { at: number, pose: Rig.Pose } } = {
	{ at = 0.2, pose = { RightShoulder = rot(150, -24), RightElbow = rot(62), RightWrist = rot(-20), Waist = rot(4, -26), Neck = rot(-4, 18) } },
	{ at = 0.5, pose = { RightShoulder = rot(62, 38), RightElbow = rot(12), RightWrist = rot(14), Waist = rot(-10, 26), Neck = rot(4, -18) } },
}
local THROW: { { at: number, pose: Rig.Pose } } = {
	{ at = 0.25, pose = { RightShoulder = rot(168, -10), RightElbow = rot(74), LeftShoulder = rot(60, -10), Waist = rot(10, -22), Neck = rot(-6, 16) } },
	{ at = 0.55, pose = { RightShoulder = rot(70, 14), RightElbow = rot(8), LeftShoulder = rot(10), Waist = rot(-14, 18), Neck = rot(6, -12) } },
}

-- the reload, over its ReloadSeconds (times are fractions of it)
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
	local tool, weapon = Weapons.held(character)
	local known = guns[character]
	if not tool or not weapon then
		guns[character] = nil
		return nil
	end
	if known and known.tool == tool and known.motors.RightShoulder then
		return known
	end
	local handle = tool:FindFirstChild("Handle")
	local slidePart = tool:FindFirstChild("Slide")
	local slide = slidePart and slidePart:FindFirstChildOfClass("Weld")
	-- (the mesh's own, once it has one: the part-built one under it stays unseen)
	local mag = tool:FindFirstChild("MeshMag") or tool:FindFirstChild("Mag")
	if not handle then
		return nil
	end
	local gun: Gun = {
		character = character,
		tool = tool,
		weapon = weapon,
		motors = Rig.motorsOf(character),
		slide = slide,
		slideHome = if slide then slide.C0 else CFrame.identity,
		mag = if mag and mag:IsA("BasePart") then mag else nil,
		out = 0,
		shotAt = -math.huge,
		target = nil,
		raisedAt = -math.huge,
		aimed = 0,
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
	if gun.weapon.Kind == "gun" then
		ShotEffects.muzzle(gun.tool)
	else
		ShotEffects.swing(gun.tool)
	end
end

-- The local player pulled the trigger: shows it at once, if the server's going to allow it.
-- Returns whether it did.
function ShootingAnimation.predict(target: Vector3): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local tool, weapon = Weapons.held(character)
	if not character or not humanoid or humanoid.Health <= 0 or not tool or not weapon or (humanoid.SeatPart and not SeatShooting.seatOf(player)) then
		return false
	end
	if player:GetAttribute("Jailed") then
		return false
	end
	if weapon.Kind ~= "gun" then
		fire(character, target)
		return true
	end
	if player:GetAttribute("Reloading") == true or ((tool:GetAttribute("Ammo") :: number?) or 0) <= 0 then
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

-- A swing or a throw the server sent out (Swung). The local player's own is already shown.
function ShootingAnimation.swung(who: Model?)
	if who and who.Parent and who ~= player.Character then
		local root = who:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			fire(who, root.Position + root.CFrame.LookVector * 8)
		end
	end
end

-- What this character is turning to shoot at, if it just has.
function ShootingAnimation.facing(character: Model): Vector3?
	local gun = guns[character]
	if gun and character == player.Character and ScopeController.aiming() then
		return ScopeController.aim() or gun.target
	end
	return if gun and os.clock() - gun.shotAt < FACE_SECONDS then gun.target else nil
end

-- Whether the character is still up from a shot (leaning out, from a car).
function ShootingAnimation.isShooting(character: Model): boolean
	local gun = guns[character]
	return gun ~= nil and (gun.aimed > 0 or os.clock() - gun.shotAt < AIM_SECONDS + AIM_OUT)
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

-- How far back the pump is, 0 to 1, this long after a shot.
local function pumpAt(age: number): number
	if age < PUMP_FROM or age > PUMP_TO then
		return 0
	end
	return math.sin((age - PUMP_FROM) / (PUMP_TO - PUMP_FROM) * math.pi)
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
	k *= KICK[gun.weapon.Id] or (if gun.weapon.Sidearm then 1 else 1.5)
	if not gun.weapon.Sidearm then
		local worked = if gun.weapon.Pump then pumpAt(age) else 0
		-- (a lever's worked by the hand on the trigger, the rest by the one out front)
		local swung = if gun.weapon.Action == "lever" then worked else 0
		local pump = worked - swung
		return {
			-- the stock in the shoulder: the elbow back, the other arm out along the barrel
			RightShoulder = rot(34 + pitch - k * 7, 10 - k * 2),
			RightElbow = rot(56 + k * 16 - swung * 16),
			RightWrist = rot(k * 6 - swung * 30, 0, gun.roll * k * 4),
			LeftShoulder = rot(76 + pitch + k * 6 - pump * 14, -44),
			LeftElbow = rot(14 + k * 8 + pump * 34),
			Waist = rot(-4 + k * 8, yaw - 12 - k * 4),
			Neck = rot(pitch * 0.5 + 2 - k * 4, 8),
		}
	end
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

-- `t` of the way (0 to 1) through `keys`, from the `rest` pose and back to it.
local function along(keys: { { at: number, pose: Rig.Pose } }, rest: Rig.Pose, t: number): Rig.Pose
	local from, to = { at = 0, pose = rest }, keys[1]
	for i, key in keys do
		if t < key.at then
			to = key
			break
		end
		from = key
		to = keys[i + 1] or { at = 1, pose = rest }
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

-- Shells from the belt into the shotgun, one at a time, then the pump.
local SHELLS = 4
local function shellPose(t: number): Rig.Pose
	if t > RACK_FROM then
		local pose = table.clone(READY_LONG)
		local pull = math.sin(math.clamp((t - RACK_FROM) / (RACK_TO - RACK_FROM), 0, 1) * math.pi)
		pose.LeftShoulder = rot(44 - pull * 14, -40)
		pose.LeftElbow = rot(26 + pull * 34)
		return pose
	end
	-- the hand between the belt (0) and the loading port (1)
	local up = 0.5 - 0.5 * math.cos(t / RACK_FROM * SHELLS * 2 * math.pi)
	return {
		RightShoulder = rot(16, 22),
		RightElbow = rot(66),
		RightWrist = rot(-6, 0, 30),
		LeftShoulder = rot(-14, 0):Lerp(rot(34, -44), up),
		LeftElbow = rot(40):Lerp(rot(52), up),
		Neck = rot(-16, -2),
		Waist = rot(-4, -6),
	}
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
	elseif age < SLIDE_BACK and not gun.weapon.Pump then
		return age / SLIDE_BACK
	end
	if gun.weapon.Pump then
		return pumpAt(age)
	end
	if gun.tool:GetAttribute("Ammo") == 0 then
		return 1
	end
	return if age < SLIDE_BACK + SLIDE_HOME then 1 - (age - SLIDE_BACK) / SLIDE_HOME else 0
end

-- How far the moving part is from where it sits, by what it does (Shared/Weapons' Action).
local function moved(gun: Gun, age: number, reload: number?): CFrame
	local action = gun.weapon.Action
	if action == "lever" then
		return CFrame.Angles(LEVER_SWING * slideAt(gun, age, reload), 0, 0)
	elseif action == "spin" then
		if reload then
			return CFrame.Angles(0, 0, smooth(reload) * math.pi * 2)
		end
		return CFrame.Angles(0, 0, -CYLINDER_TURN * (1 - smooth(math.clamp(age / CYLINDER_SECONDS, 0, 1))))
	elseif action == "break" then
		local open = if reload then math.min(math.clamp(reload / 0.14, 0, 1), math.clamp((0.86 - reload) / 0.1, 0, 1)) else 0
		return CFrame.Angles(BREAK_OPEN * smooth(open), 0, 0)
	end
	return CFrame.new(0, 0, (if gun.weapon.Pump then PUMP_TRAVEL else SLIDE_TRAVEL) * slideAt(gun, age, reload))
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
		reload = math.min(1, (now - (started :: number)) / gun.weapon.ReloadSeconds)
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
		gun.slide.C0 = gun.slideHome * moved(gun, age, reload)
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
	if gun.weapon.Kind ~= "gun" then
		if held then
			if age < SWING_SECONDS then
				blend(gun, along(if gun.weapon.Kind == "throw" then THROW else SWING, READY_ONE, age / SWING_SECONDS), out)
			else
				blend(gun, READY_ONE, out)
			end
		end
		return
	end
	-- held up for as long as they aim: at what's in the middle of their own view, or straight ahead of
	-- anyone else (who turn to face it)
	local aiming = held and (if owner == player then ScopeController.aiming() else owner:GetAttribute("Aiming") == true)
	gun.aimed = math.clamp(gun.aimed + (if aiming then dt else -dt) / 0.14, 0, 1)
	if aiming then
		if owner == player then
			gun.target = ScopeController.aim() or gun.target
		elseif age > FACE_SECONDS then
			gun.target = root.Position + root.CFrame.LookVector * 60
		end
	end
	local long = not gun.weapon.Sidearm
	if reload then
		blend(gun, if gun.weapon.Shells then shellPose(reload) else along(RELOAD, if long then READY_LONG else READY, reload), out)
		return
	end
	blend(gun, if long then READY_LONG else READY, out)
	if gun.aimed > 0 or age < AIM_SECONDS + AIM_OUT then
		local shot = if age < AIM_SECONDS + AIM_OUT
			then math.clamp(0.45 + (now - gun.raisedAt) / AIM_IN, 0, 1) * (1 - smooth(math.clamp((age - AIM_SECONDS) / AIM_OUT, 0, 1)))
			else 0
		local up = math.max(shot, smooth(gun.aimed))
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
	if gun and gun.weapon.Kind == "gun" then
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
