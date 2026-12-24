--!strict
-- Faces that act: expressions, blinking, eyes that follow, and a mouth that moves with the words. Works on
-- anything with a head that has FaceControls (players' own heads too, if theirs has).

local Face = {}
Face.__index = Face

type Set = { [string]: number }
-- what each expression does (FaceControls' own names, both sides at once where there are two)
local function both(list: Set): Set
	local out: Set = {}
	for name, value in list do
		if string.sub(name, 1, 1) == "_" then
			out["Left" .. string.sub(name, 2)] = value
			out["Right" .. string.sub(name, 2)] = value
		else
			out[name] = value
		end
	end
	return out
end
Face.Looks = {
	neutral = {},
	soft = both({ _LipCornerPuller = 0.18, _InnerBrowRaiser = 0.12 }),
	smile = both({ _LipCornerPuller = 0.65, _CheekRaiser = 0.45 }),
	held = both({ _LipCornerPuller = 0.32, LipPresser = 0.7, _CheekRaiser = 0.2 }),
	laugh = both({ _LipCornerPuller = 0.9, _CheekRaiser = 0.8, JawDrop = 0.35, _EyeClosed = 0.35 }),
	worry = both({ _InnerBrowRaiser = 0.8, Corrugator = 0.5, _LipCornerDown = 0.3 }),
	sad = both({ _InnerBrowRaiser = 0.9, Corrugator = 0.35, _LipCornerDown = 0.7, _EyeClosed = 0.22, ChinRaiser = 0.3 }),
	anger = both({ _BrowLowerer = 0.85, Corrugator = 0.6, LipPresser = 0.6 }),
	cold = both({ _BrowLowerer = 0.35, _EyeClosed = 0.14, LipPresser = 0.35 }),
	shock = both({ _InnerBrowRaiser = 0.8, _OuterBrowRaiser = 0.8, _EyeUpperLidRaiser = 0.7, JawDrop = 0.3 }),
	closed = both({ _EyeClosed = 1, _InnerBrowRaiser = 0.2 }),
	charm = both({ _LipCornerPuller = 0.5, _OuterBrowRaiser = 0.35, _Dimpler = 0.4 }),
} :: { [string]: Set }

export type Face = typeof(setmetatable({} :: {
	controls: any,
	look: Set,
	now: Set,
	names: { [string]: boolean },
	blinkAt: number,
	talkUntil: number,
	eyes: Vector2,
	seed: number,
}, Face))

function Face.of(model: Model): Face?
	local head = model:FindFirstChild("Head")
	local controls = head and head:FindFirstChildOfClass("FaceControls")
	if not controls then
		return nil
	end
	return setmetatable({ controls = controls, look = {}, now = {}, names = {}, blinkAt = os.clock() + math.random() * 3, talkUntil = 0, eyes = Vector2.zero, seed = math.random() * 100 }, Face)
end

function Face.set(self: Face, look: string?)
	self.look = Face.Looks[look or "neutral"] or {}
	for name in self.look do
		self.names[name] = true
	end
end

function Face.talk(self: Face, seconds: number)
	self.talkUntil = os.clock() + seconds
end

-- `eyes`: how far right and up they're looking, -1 to 1.
function Face.step(self: Face, dt: number)
	local clock = os.clock()
	local blink = 0
	if clock > self.blinkAt then
		local t = (clock - self.blinkAt) / 0.16
		if t >= 1 then
			self.blinkAt = clock + 1.6 + math.random() * 3.4
		else
			blink = 1 - math.abs(t * 2 - 1)
		end
	end
	local talking = clock < self.talkUntil
	local wag = if talking then math.max(0, math.noise(clock * 7.5, self.seed) * 1.1 + 0.28) else 0
	local round = if talking then math.max(0, math.noise(self.seed, clock * 5) * 1.2) else 0
	local extra: Set = {
		JawDrop = wag * 0.75,
		Funneler = round * 0.5,
		LeftEyeClosed = blink,
		RightEyeClosed = blink,
		EyesLookLeft = math.max(0, -self.eyes.X),
		EyesLookRight = math.max(0, self.eyes.X),
		EyesLookUp = math.max(0, self.eyes.Y),
		EyesLookDown = math.max(0, -self.eyes.Y),
	}
	for name in extra do
		self.names[name] = true
	end
	local ease = math.min(1, dt * 7)
	for name in self.names do
		local goal = self.look[name] or 0
		local held = self.now[name] or 0
		held += (goal - held) * ease
		self.now[name] = held
		self.controls[name] = math.clamp(held + (extra[name] or 0), 0, 1)
	end
end

function Face.clear(self: Face)
	for name in self.names do
		self.controls[name] = 0
	end
end

return Face
