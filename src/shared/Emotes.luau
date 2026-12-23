--!strict
-- Dances and hand signals (server: EmoteService, client: EmoteController): each is a loop of poses
-- written straight to an R15 character's joints, so nothing's needed from the asset pipeline.
-- Angles in degrees, as in Controllers/Rig: arms hang at 0, x = 90 points them forward, 180 up;
-- negative x on the waist bends forward.

local Emotes = {}

export type Pose = { [string]: CFrame }
export type Key = { at: number, pose: Pose }
export type Emote = {
	id: string,
	name: string,
	kind: "signal" | "dance",
	-- one time round, and the poses it goes through (the last runs back into the first)
	seconds: number,
	keys: { Key },
	-- a signal ends by itself after this long; without it it holds till they move
	lasts: number?,
	-- only the arms and head, so it works sitting in a car or walking along
	upper: boolean?,
}

local function rot(x: number, y: number?, z: number?): CFrame
	return CFrame.fromEulerAnglesYXZ(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end
local function root(y: number, turn: number?, x: number?, lean: number?): CFrame
	return CFrame.new(x or 0, y, 0) * CFrame.fromEulerAnglesYXZ(math.rad(lean or 0), math.rad(turn or 0), 0)
end

local function wave(side: number): Pose
	return { RightShoulder = rot(160, 0, 14 + side * 16), RightElbow = rot(24), Neck = rot(4, 0, side * 3) }
end
local function clap(open: number): Pose
	return {
		LeftShoulder = rot(68, -8 + open * 26),
		RightShoulder = rot(68, 8 - open * 26),
		LeftElbow = rot(48),
		RightElbow = rot(48),
		Neck = rot(3),
	}
end
-- a bounce at the knees, by how far down
local function dip(depth: number, turn: number?, x: number?): Pose
	local bend = depth * 46
	return {
		Root = root(-depth * 0.55, turn, x),
		LeftHip = rot(bend),
		RightHip = rot(bend),
		LeftKnee = rot(-bend * 2),
		RightKnee = rot(-bend * 2),
	}
end
local function with(a: Pose, b: Pose): Pose
	local out = table.clone(a)
	for joint, cf in b do
		out[joint] = cf
	end
	return out
end

local LAUGH_A: Pose = { Waist = rot(-14), Neck = rot(16), LeftShoulder = rot(38, -20), RightShoulder = rot(38, 20), LeftElbow = rot(88), RightElbow = rot(88) }

Emotes.List = {
	{ id = "wave", name = "Wave", kind = "signal", seconds = 0.7, lasts = 2.8, upper = true, keys = { { at = 0, pose = wave(-1) }, { at = 0.35, pose = wave(1) } } },
	{ id = "point", name = "Over there", kind = "signal", seconds = 1, lasts = 3, upper = true, keys = {
		{ at = 0, pose = { RightShoulder = rot(90), RightElbow = rot(0), Neck = rot(2) } },
		{ at = 0.5, pose = { RightShoulder = rot(94), RightElbow = rot(0), Neck = rot(4) } },
	} },
	{ id = "come", name = "Come here", kind = "signal", seconds = 0.8, lasts = 3.2, upper = true, keys = {
		{ at = 0, pose = { RightShoulder = rot(80), RightElbow = rot(20), Neck = rot(4) } },
		{ at = 0.4, pose = { RightShoulder = rot(74), RightElbow = rot(110), Neck = rot(-4) } },
	} },
	{ id = "stop", name = "Hold it", kind = "signal", seconds = 1, lasts = 3, upper = true, keys = {
		{ at = 0, pose = { RightShoulder = rot(88), RightElbow = rot(4), RightWrist = rot(80), Neck = rot(2) } },
	} },
	{ id = "thumbs", name = "Nice one", kind = "signal", seconds = 0.9, lasts = 2.7, upper = true, keys = {
		{ at = 0, pose = { RightShoulder = rot(58, 6), RightElbow = rot(52), Neck = rot(-4) } },
		{ at = 0.45, pose = { RightShoulder = rot(68, 6), RightElbow = rot(46), Neck = rot(8) } },
	} },
	{ id = "salute", name = "Salute", kind = "signal", seconds = 1, lasts = 2.4, upper = true, keys = {
		{ at = 0, pose = { RightShoulder = rot(96, 0, 58), RightElbow = rot(132), Neck = rot(4) } },
	} },
	{ id = "shrug", name = "No idea", kind = "signal", seconds = 1.2, lasts = 2.4, upper = true, keys = {
		{ at = 0, pose = { LeftShoulder = rot(26, -34, -18), RightShoulder = rot(26, 34, 18), LeftElbow = rot(78), RightElbow = rot(78), Neck = rot(4, 0, 10) } },
		{ at = 0.6, pose = { LeftShoulder = rot(34, -38, -26), RightShoulder = rot(34, 38, 26), LeftElbow = rot(84), RightElbow = rot(84), Neck = rot(8, 0, 14) } },
	} },
	{ id = "facepalm", name = "Oh no", kind = "signal", seconds = 1.4, lasts = 3, upper = true, keys = {
		{ at = 0, pose = { RightShoulder = rot(92, -22), RightElbow = rot(126), Neck = rot(-24) } },
		{ at = 0.7, pose = { RightShoulder = rot(92, -22), RightElbow = rot(126), Neck = rot(-24, 10) } },
	} },
	{ id = "clap", name = "Clap", kind = "signal", seconds = 0.44, lasts = 3.6, upper = true, keys = { { at = 0, pose = clap(1) }, { at = 0.2, pose = clap(0) } } },
	{ id = "laugh", name = "Laugh", kind = "signal", seconds = 0.4, lasts = 3.2, upper = true, keys = {
		{ at = 0, pose = LAUGH_A },
		{ at = 0.2, pose = with(LAUGH_A, { Waist = rot(-20), Neck = rot(22) }) },
	} },
	{ id = "arms", name = "Arms folded", kind = "signal", seconds = 2.4, keys = {
		{ at = 0, pose = { LeftShoulder = rot(52, -30), RightShoulder = rot(46, 30), LeftElbow = rot(98), RightElbow = rot(98), Neck = rot(2), Waist = rot(3) } },
		{ at = 1.2, pose = { LeftShoulder = rot(54, -30), RightShoulder = rot(48, 30), LeftElbow = rot(98), RightElbow = rot(98), Neck = rot(2, 14), Waist = rot(4) } },
	} },
	{ id = "sit", name = "Sit down", kind = "signal", seconds = 3, keys = {
		{ at = 0, pose = { Root = root(-1.75), LeftHip = rot(84, 8), RightHip = rot(84, -8), LeftKnee = rot(-30), RightKnee = rot(-30), Waist = rot(8), LeftShoulder = rot(-34, 0, -12), RightShoulder = rot(-34, 0, 12) } },
		{ at = 1.5, pose = { Root = root(-1.75), LeftHip = rot(84, 8), RightHip = rot(84, -8), LeftKnee = rot(-30), RightKnee = rot(-30), Waist = rot(10), Neck = rot(4, 10), LeftShoulder = rot(-34, 0, -12), RightShoulder = rot(-34, 0, 12) } },
	} },

	{ id = "bounce", name = "Bounce", kind = "dance", seconds = 1, keys = {
		{ at = 0, pose = with(dip(0.1), { LeftShoulder = rot(80, -10), RightShoulder = rot(40, 10), LeftElbow = rot(70), RightElbow = rot(80), Waist = rot(-4, 8) }) },
		{ at = 0.25, pose = with(dip(0.6), { LeftShoulder = rot(56, -10), RightShoulder = rot(60, 10), LeftElbow = rot(80), RightElbow = rot(80), Waist = rot(-10) }) },
		{ at = 0.5, pose = with(dip(0.1), { LeftShoulder = rot(40, -10), RightShoulder = rot(80, 10), LeftElbow = rot(80), RightElbow = rot(70), Waist = rot(-4, -8) }) },
		{ at = 0.75, pose = with(dip(0.6), { LeftShoulder = rot(60, -10), RightShoulder = rot(56, 10), LeftElbow = rot(80), RightElbow = rot(80), Waist = rot(-10) }) },
	} },
	{ id = "sway", name = "Two-step", kind = "dance", seconds = 1.6, keys = {
		{ at = 0, pose = { Root = root(0, 12, -0.45), LeftHip = rot(0, 0, -8), RightHip = rot(4, 0, -14), LeftShoulder = rot(34, -10), RightShoulder = rot(64, 10), LeftElbow = rot(84), RightElbow = rot(84), Neck = rot(0, 0, -8) } },
		{ at = 0.4, pose = with(dip(0.35), { LeftShoulder = rot(50, -10), RightShoulder = rot(50, 10), LeftElbow = rot(84), RightElbow = rot(84), Neck = rot(-6) }) },
		{ at = 0.8, pose = { Root = root(0, -12, 0.45), LeftHip = rot(4, 0, 14), RightHip = rot(0, 0, 8), LeftShoulder = rot(64, -10), RightShoulder = rot(34, 10), LeftElbow = rot(84), RightElbow = rot(84), Neck = rot(0, 0, 8) } },
		{ at = 1.2, pose = with(dip(0.35), { LeftShoulder = rot(50, -10), RightShoulder = rot(50, 10), LeftElbow = rot(84), RightElbow = rot(84), Neck = rot(-6) }) },
	} },
	{ id = "robot", name = "Robot", kind = "dance", seconds = 2.4, keys = {
		{ at = 0, pose = { LeftShoulder = rot(0, 0, -8), LeftElbow = rot(90), RightShoulder = rot(90), RightElbow = rot(0), Waist = rot(0, 24), Neck = rot(0, -30) } },
		{ at = 0.5, pose = { LeftShoulder = rot(0, 0, -8), LeftElbow = rot(90), RightShoulder = rot(90), RightElbow = rot(0), Waist = rot(0, 24), Neck = rot(0, -30) } },
		{ at = 0.62, pose = { LeftShoulder = rot(90), LeftElbow = rot(90), RightShoulder = rot(0, 0, 8), RightElbow = rot(90), Waist = rot(0, -4), Neck = rot(0, 10) } },
		{ at = 1.12, pose = { LeftShoulder = rot(90), LeftElbow = rot(90), RightShoulder = rot(0, 0, 8), RightElbow = rot(90), Waist = rot(0, -4), Neck = rot(0, 10) } },
		{ at = 1.24, pose = { LeftShoulder = rot(90), LeftElbow = rot(0), RightShoulder = rot(0, 0, 8), RightElbow = rot(90), Waist = rot(0, -24), Neck = rot(0, 30) } },
		{ at = 1.74, pose = { LeftShoulder = rot(90), LeftElbow = rot(0), RightShoulder = rot(0, 0, 8), RightElbow = rot(90), Waist = rot(0, -24), Neck = rot(0, 30) } },
		{ at = 1.86, pose = { LeftShoulder = rot(0, 0, -80), LeftElbow = rot(90), RightShoulder = rot(0, 0, 80), RightElbow = rot(90), Waist = rot(0, 4), Neck = rot(0) } },
		{ at = 2.28, pose = { LeftShoulder = rot(0, 0, -80), LeftElbow = rot(90), RightShoulder = rot(0, 0, 80), RightElbow = rot(90), Waist = rot(0, 4), Neck = rot(0) } },
	} },
	{ id = "disco", name = "Night fever", kind = "dance", seconds = 1.2, keys = {
		{ at = 0, pose = with(dip(0.15, 14), { RightShoulder = rot(165, 0, 26), RightElbow = rot(0), LeftShoulder = rot(-10, 0, -30), LeftElbow = rot(80), Neck = rot(12, -16) }) },
		{ at = 0.6, pose = with(dip(0.45, -14), { RightShoulder = rot(46, -34), RightElbow = rot(10), LeftShoulder = rot(-10, 0, -30), LeftElbow = rot(80), Neck = rot(-14, 16) }) },
	} },
	{ id = "spin", name = "Spin", kind = "dance", seconds = 1.8, keys = {
		{ at = 0, pose = with(dip(0.4, 0), { LeftShoulder = rot(30, 0, -40), RightShoulder = rot(30, 0, 40), LeftElbow = rot(30), RightElbow = rot(30) }) },
		{ at = 0.45, pose = with(dip(0, 120), { LeftShoulder = rot(60, -30), RightShoulder = rot(60, 30), LeftElbow = rot(100), RightElbow = rot(100), LeftHip = rot(50), LeftKnee = rot(-100) }) },
		{ at = 0.8, pose = with(dip(0, 240), { LeftShoulder = rot(60, -30), RightShoulder = rot(60, 30), LeftElbow = rot(100), RightElbow = rot(100), LeftHip = rot(50), LeftKnee = rot(-100) }) },
		{ at = 1.15, pose = with(dip(0.35, 359), { LeftShoulder = rot(150, 0, -30), RightShoulder = rot(150, 0, 30), LeftElbow = rot(10), RightElbow = rot(10) }) },
		{ at = 1.79, pose = with(dip(0.1, 360), { LeftShoulder = rot(160, 0, -24), RightShoulder = rot(160, 0, 24), LeftElbow = rot(10), RightElbow = rot(10) }) },
	} },
	{ id = "chicken", name = "Chicken", kind = "dance", seconds = 0.8, keys = {
		{ at = 0, pose = with(dip(0.5), { LeftShoulder = rot(0, 0, -20), RightShoulder = rot(0, 0, 20), LeftElbow = rot(130), RightElbow = rot(130), Neck = rot(-16) }) },
		{ at = 0.2, pose = with(dip(0.35), { LeftShoulder = rot(0, 0, -70), RightShoulder = rot(0, 0, 70), LeftElbow = rot(130), RightElbow = rot(130), Neck = rot(10) }) },
		{ at = 0.4, pose = with(dip(0.7), { LeftShoulder = rot(0, 0, -20), RightShoulder = rot(0, 0, 20), LeftElbow = rot(130), RightElbow = rot(130), Neck = rot(-16) }) },
		{ at = 0.6, pose = with(dip(0.35), { LeftShoulder = rot(0, 0, -70), RightShoulder = rot(0, 0, 70), LeftElbow = rot(130), RightElbow = rot(130), Neck = rot(10) }) },
	} },
	{ id = "groove", name = "Rolling", kind = "dance", seconds = 0.9, keys = {
		{ at = 0, pose = with(dip(0.3, 10), { LeftShoulder = rot(70, -30), RightShoulder = rot(44, 30), LeftElbow = rot(90), RightElbow = rot(90), Waist = rot(-6) }) },
		{ at = 0.22, pose = with(dip(0.1, 4), { LeftShoulder = rot(56, -34), RightShoulder = rot(70, 34), LeftElbow = rot(98), RightElbow = rot(80), Waist = rot(-2) }) },
		{ at = 0.45, pose = with(dip(0.3, -10), { LeftShoulder = rot(44, -30), RightShoulder = rot(70, 30), LeftElbow = rot(90), RightElbow = rot(90), Waist = rot(-6) }) },
		{ at = 0.67, pose = with(dip(0.1, -4), { LeftShoulder = rot(70, -34), RightShoulder = rot(56, 34), LeftElbow = rot(80), RightElbow = rot(98), Waist = rot(-2) }) },
	} },
	{ id = "jacks", name = "Warm-up", kind = "dance", seconds = 0.9, keys = {
		{ at = 0, pose = { Root = root(0), LeftShoulder = rot(4, 0, -6), RightShoulder = rot(4, 0, 6) } },
		{ at = 0.45, pose = { Root = root(0.55), LeftShoulder = rot(0, 0, -160), RightShoulder = rot(0, 0, 160), LeftHip = rot(0, 0, -24), RightHip = rot(0, 0, 24) } },
	} },
} :: { Emote }

local byId: { [string]: Emote } = {}
for _, emote in Emotes.List do
	byId[emote.id] = emote
end

function Emotes.get(id: unknown): Emote?
	return if typeof(id) == "string" then byId[id] else nil
end

-- The poses either side of `t` seconds in, and how far between them (0 to 1, eased).
function Emotes.at(emote: Emote, t: number): (Pose, Pose, number)
	local keys = emote.keys
	local now = t % emote.seconds
	for i = #keys, 1, -1 do
		if now >= keys[i].at then
			local after = keys[i + 1]
			local to = if after then after.at else emote.seconds + keys[1].at
			local alpha = (now - keys[i].at) / math.max(to - keys[i].at, 0.001)
			return keys[i].pose, (after or keys[1]).pose, alpha * alpha * (3 - 2 * alpha)
		end
	end
	return keys[1].pose, keys[1].pose, 0
end

return Emotes
