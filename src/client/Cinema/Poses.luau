--!strict
-- How people in cutscenes hold themselves. Hands are put where they should be (studs from the middle of
-- the chest: x to their right, y up, -z ahead) and the arms are worked out from that (Actor), so a pose
-- fits anybody. The rest is angles, as in Controllers/Rig.

local Rig = require(script.Parent.Parent.Controllers.Rig)

local rot = Rig.rot

export type Pose = {
	-- the hands, and which way the elbows point
	right: Vector3,
	left: Vector3,
	rightPole: Vector3?,
	leftPole: Vector3?,
	waist: CFrame?,
	neck: CFrame?,
	-- the hips: moved, and turned
	root: CFrame?,
	legs: { [string]: CFrame }?,
	-- what keeps moving in it: "wave", "scrape", "dance", "shake", "pull", "stir"
	move: string?,
	-- what's in their hands is turned to face them
	reads: boolean?,
}

local v = Vector3.new
local SIT = {
	LeftHip = rot(88, 6), RightHip = rot(88, -6), LeftKnee = rot(-86), RightKnee = rot(-86),
}

-- (the same both sides)
local function pair(x: number, y: number, z: number, rest: { [string]: any }?): Pose
	local pose = { right = v(x, y, z), left = v(-x, y, z) } :: any
	for key, value in rest or {} do
		pose[key] = value
	end
	return pose
end

local Poses: { [string]: Pose } = {
	stand = pair(1.22, -1.3, -0.12),
	proud = pair(1.25, -1.25, 0.05, { waist = rot(3), neck = rot(2) }),
	slump = pair(1.12, -1.38, -0.35, { waist = rot(-10), neck = rot(-16) }),
	crossed = { right = v(-0.5, 0.02, -0.9), left = v(0.5, -0.12, -0.78), rightPole = v(0.7, -1, -0.1), leftPole = v(-0.7, -1, -0.1) },
	hips = pair(1.02, -0.85, -0.1, { rightPole = v(1, 0, 0.5), leftPole = v(-1, 0, 0.5) }),
	behind = pair(0.25, -0.95, 0.75, { rightPole = v(1, 0, 0.6), leftPole = v(-1, 0, 0.6), waist = rot(2) }),
	pockets = pair(0.98, -0.95, -0.3, { rightPole = v(0.7, 0, 1), leftPole = v(-0.7, 0, 1) }),
	offer = { right = v(0.35, 0.1, -1.75), left = v(-1.2, -1.3, -0.1) },
	take = { right = v(0.2, 0.05, -1.65), left = v(-1.2, -1.3, -0.1), waist = rot(-4) },
	carry = pair(0.5, -0.35, -1.2),
	cup = { right = v(0.3, 0.12, -1.0), left = v(-1.2, -1.3, -0.1) },
	twocup = pair(0.24, 0.05, -1.0),
	drink = { right = v(0.08, 0.98, -0.95), left = v(-1.2, -1.3, -0.1), neck = rot(6) },
	pour = { right = v(0.35, 0.05, -1.35), left = v(-0.55, -0.2, -1.2), neck = rot(-16) },
	stir = { right = v(0.25, 0.1, -1.05), left = v(-0.2, -0.1, -1.1), neck = rot(-14), move = "stir" },
	read = pair(0.35, 0.05, -1.05, { neck = rot(-17), reads = true }),
	think = { right = v(0.12, 0.92, -0.78), left = v(0.35, -0.15, -0.82), neck = rot(-4) },
	point = { right = v(0.75, 0.62, -2.1), left = v(-1.2, -1.3, -0.1) },
	wave = { right = v(1.35, 1.75, -0.35), left = v(-1.2, -1.3, -0.1), move = "wave" },
	shrug = pair(1.5, -0.15, -0.8),
	hands = pair(0.32, 1.42, -0.85, { neck = rot(-22), waist = rot(-14) }),
	wrists = pair(0.3, -0.05, -1.6, { neck = rot(-8) }),
	hat = pair(0.24, -0.5, -0.92, { neck = rot(-10) }),
	table = pair(0.75, -0.65, -1.35, { waist = rot(-20), neck = rot(10) }),
	scrape = { right = v(0.35, -0.1, -1.55), left = v(-0.55, -0.25, -1.45), neck = rot(-12), waist = rot(-8), move = "scrape" },
	pull = pair(0.35, 0.1, -1.6, { waist = rot(12), neck = rot(4), move = "pull" }),
	dragged = pair(0.55, 0.45, -1.85, { waist = rot(14), neck = rot(6), move = "shake" }),
	cane = { right = v(0.72, -0.72, -0.85), left = v(-1.18, -1.32, -0.2), waist = rot(-6) },
	phone = { right = v(0.62, 1.1, -0.3), left = v(-1.2, -1.3, -0.1), rightPole = v(1, -0.6, 0.2) },
	hold = { right = v(0.55, -0.3, -1.15), left = v(-1.2, -1.3, -0.1) },
	lantern = { right = v(0.95, 0.35, -1.5), left = v(-1.2, -1.3, -0.1) },
	mouth = { right = v(0.1, 0.98, -0.82), left = v(-1.1, -1.2, -0.3), neck = rot(-8) },
	pat = { right = v(0.5, -0.35, -1.75), left = v(-0.7, -0.9, -0.7), waist = rot(-10) },
	laugh = pair(0.4, -0.45, -0.8, { waist = rot(8), neck = rot(14), move = "shake" }),
	dance = pair(0.95, 0.25, -0.75, { move = "dance" }),
	sit = pair(0.5, -0.82, -0.95, { root = CFrame.new(0, -0.87, 0), legs = SIT }),
	sitcup = pair(0.24, 0, -1.0, { root = CFrame.new(0, -0.87, 0), legs = SIT }),
	sittable = pair(0.6, -0.35, -1.3, { root = CFrame.new(0, -0.87, 0), legs = SIT, waist = rot(-7) }),
	sitread = pair(0.36, -0.1, -1.1, { reads = true, root = CFrame.new(0, -0.87, 0), legs = SIT, neck = rot(-18) }),
	sithands = pair(0.32, 1.38, -0.85, { root = CFrame.new(0, -0.87, 0), legs = SIT, neck = rot(-22), waist = rot(-16) }),
	-- on one knee, to a child's height
	crouch = { right = v(0.6, -0.55, -1.15), left = v(-0.75, -0.75, -0.7), root = CFrame.new(0, -1, 0), legs = {
		LeftHip = rot(96, 4), LeftKnee = rot(-92), RightHip = rot(4), RightKnee = rot(-96), RightAnkle = rot(-40),
	} },
	kneel = pair(0.45, -0.7, -0.9, { root = CFrame.new(0, -1.15, 0), neck = rot(-12), legs = {
		LeftHip = rot(8), RightHip = rot(8), LeftKnee = rot(-98), RightKnee = rot(-98), LeftAnkle = rot(-40), RightAnkle = rot(-40),
	} }),
}

return Poses
