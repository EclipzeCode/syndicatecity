--!strict
-- Where the camera goes to see somebody well: their face, past one person at another, two of them from the
-- side. Works from where their heads are, so it's right for anyone, anywhere, and it never ends up
-- behind a wall.

local Framing = {}

-- `wide`: how far out from the middle their hair or hat goes, if that's known
export type Head = { eyes: Vector3, facing: Vector3, wide: number? }
export type View = { from: Vector3, at: Vector3, fov: number, focus: number, blur: number }

local FLAT = Vector3.new(1, 0, 1)

local function flat(v: Vector3): Vector3
	local f = v * FLAT
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.zAxis
end

-- Their face. `angle`: degrees round from the front.
function Framing.close(who: Head, angle: number?, dist: number?, up: number?, fov: number?): View
	local way = CFrame.Angles(0, math.rad(angle or 24), 0):VectorToWorldSpace(flat(who.facing))
	local far = dist or 4.6
	local at = who.eyes + Vector3.new(0, -0.22, 0)
	local from = at + way * far + Vector3.new(0, up or 0.1, 0)
	-- off the middle, leaving room on the side they're looking to
	local side = (at - from).Unit:Cross(Vector3.yAxis)
	local toward = if side:Dot(flat(who.facing)) > 0 then 1 else -1
	at += side * toward * far * 0.07
	return { from = from, at = at, fov = fov or 28, focus = (who.eyes - from).Magnitude, blur = 1 }
end

-- The least room (radians) left between the edge of the near one's hair and the middle of the far one's face.
local CLEAR = math.rad(8)

-- Past `a`'s shoulder at `b`. `side`: 1 for the right one. Further round the bigger `a`'s hair is.
function Framing.over(a: Head, b: Head, side: number?, dist: number?, up: number?, fov: number?): View
	local way = flat(b.eyes - a.eyes)
	local right = way:Cross(Vector3.yAxis)
	local s = side or 1
	local back, out = dist or 2.7, 1.45
	local wide = a.wide
	if wide then
		back = dist or 4.2
		local apart = ((b.eyes - a.eyes) * FLAT).Magnitude
		while out < 6 and math.atan2(out, back) - math.atan2(out, back + apart) - math.asin(math.min(1, wide / math.sqrt(out * out + back * back))) < CLEAR do
			out += 0.2
		end
	end
	local from = a.eyes - way * back + right * s * out + Vector3.new(0, up or 0.35, 0)
	local at = b.eyes + Vector3.new(0, -0.3, 0) - right * s * 0.35
	return { from = from, at = at, fov = fov or 36, focus = (b.eyes - from).Magnitude, blur = 0.7 }
end

-- Both of them, from the side.
function Framing.two(a: Head, b: Head, side: number?, dist: number?, up: number?, fov: number?): View
	local middle = (a.eyes + b.eyes) / 2 + Vector3.new(0, -0.7, 0)
	local apart = ((a.eyes - b.eyes) * FLAT).Magnitude
	local way = flat(b.eyes - a.eyes):Cross(Vector3.yAxis) * (side or 1)
	local from = middle + way * (dist or math.max(8, apart * 1.35)) + Vector3.new(0, up or 0.9, 0)
	return { from = from, at = middle, fov = fov or 40, focus = (middle - from).Magnitude, blur = 0.25 }
end

-- Something small.
-- (`middle` and `size`: of what it looks like, so it's in the middle of the picture and all in it)
function Framing.thing(at: CFrame, middle: Vector3, size: Vector3, angle: number?, dist: number?, up: number?, fov: number?): View
	local way = (at * CFrame.Angles(0, math.rad(angle or 0), 0)).LookVector
	local big = math.max(size.Y, math.max(size.X, size.Z) * 0.6)
	local fits = big / (2 * math.tan(math.rad((fov or 30) / 2)) * 0.62)
	local far = math.max(dist or 3, fits)
	local from = middle + flat(way) * far + Vector3.new(0, up or far * 0.5, 0)
	return { from = from, at = middle, fov = fov or 30, focus = (middle - from).Magnitude, blur = 1 }
end

-- Something they're reading, as they see it.
function Framing.reading(who: Head, middle: Vector3, size: Vector3): View
	local far = 0.98
	local from = middle + (Vector3.new(0, 0.55, 0) - flat(who.facing)).Unit * far
	local fov = math.deg(2 * math.atan(math.max(size.Y, size.X * 0.6) / (far * 2 * 0.6)))
	return { from = from, at = middle, fov = math.clamp(fov, 24, 74), focus = far, blur = 0.5 }
end

-- How much of the way out to the camera is open (0 to 1).
local function room(at: Vector3, way: Vector3, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	for _ = 1, 7 do
		local hit = workspace:Raycast(at, way, params)
		if not hit then
			return 1
		end
		local thing = hit.Instance
		if thing:IsA("BasePart") and (thing.Transparency > 0.7 or not thing.CanCollide) then
			params:AddToFilter(thing)
		else
			return hit.Distance / way.Magnitude
		end
	end
	return 1
end

local TURNS = { 0, 22, -22, 45, -45, 70, -70, 100, -100, 135, -135, 180 }

-- How far round (degrees) the camera has to go for nothing to be in the way: a wall, or one of `heads`
-- (or the body under it). 0 if it's fine where it is; the most open way if none's clear.
function Framing.turn(view: View, ignore: { Instance }, heads: { Vector3 }): number
	local best, most = 0, -1
	for _, turn in TURNS do
		local way = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(view.from - view.at)
		local open = room(view.at, way, ignore)
		for _, head in heads do
			for _, down in { 0, 1.7 } do
				local body = head - Vector3.new(0, down, 0)
				local along = math.clamp((body - view.at):Dot(way) / way:Dot(way), 0, 1)
				if (view.at + way * along - body).Magnitude < 1.15 and along > 0.12 then
					open = math.min(open, along * 0.8)
				end
			end
		end
		if open >= 0.92 then
			return turn
		elseif open > most + 0.05 then
			best, most = turn, open
		end
	end
	return best
end

function Framing.turned(view: View, turn: number): View
	if turn ~= 0 then
		view.from = view.at + CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(view.from - view.at)
	end
	return view
end

-- Pulls the camera in if something's between it and what it's looking at.
function Framing.clear(view: View, ignore: { Instance }): View
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local way = view.from - view.at
	local hit = workspace:Raycast(view.at, way, params)
	local tries = 0
	while hit and tries < 6 and hit.Instance:IsA("BasePart") and ((hit.Instance :: BasePart).Transparency > 0.7 or not (hit.Instance :: BasePart).CanCollide) do
		table.insert(ignore, hit.Instance)
		params.FilterDescendantsInstances = ignore
		hit = workspace:Raycast(view.at, way, params)
		tries += 1
	end
	if hit then
		local near = math.max(1.4, hit.Distance - 0.5)
		local before = way.Magnitude
		view.from = view.at + way.Unit * near
		-- as big in the picture as it would have been
		view.fov = math.clamp(view.fov * math.min(1.8, before / near), 20, 70)
		view.focus *= near / before
	end
	return view
end

return Framing
