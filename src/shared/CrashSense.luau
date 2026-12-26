--!strict
-- Tells a car hitting something from a car being driven hard. At speed a sharp turn or the brakes change
-- a car's velocity as much, for a moment, as a light crash does, so the change alone says nothing: there
-- has to be something upright on the side the car was pushed back from, and the car has to have been
-- going into it at some speed. Curbs, banking, bumps and ground are never a crash.

local CrashSense = {}

-- slower into something than this (studs/s, about 54 mph) is a nudge or a scrape: no crash
CrashSense.MIN_CLOSING = 87
-- how far off a thing can be by now, having thrown the car back
local REACH = 2.5
local BACK = 1.5
-- how upright what's hit has to be (its normal's Y)
local UPRIGHT = 0.5

local FLAT = Vector3.new(1, 0, 1)

-- The upper half of the car's body, which clears whatever it can drive over.
local function body(chassis: BasePart): (CFrame, Vector3)
	local size = chassis.Size
	return chassis.CFrame * CFrame.new(0, size.Y * 0.25, 0), Vector3.new(size.X * 0.96, size.Y * 0.45, size.Z * 0.96)
end

-- Whether what a sweep of the body found stands up in the way at body height. (Where a sweep meets the
-- edge between two pieces of a slope it can call that upright, so a ray has to agree.)
local function stands(hit: RaycastResult, chassis: BasePart, way: Vector3, params: RaycastParams): boolean
	if math.abs(hit.Normal.Y) > UPRIGHT or not hit.Instance:IsA("BasePart") then
		return false
	end
	local cf = chassis.CFrame
	local rel = cf:PointToObjectSpace(hit.Position)
	local half = chassis.Size / 2
	-- (from inside the body, a little in from the corner)
	local from = cf:PointToWorldSpace(Vector3.new(math.clamp(rel.X, -half.X * 0.9, half.X * 0.9), half.Y * 0.5, math.clamp(rel.Z, -half.Z * 0.9, half.Z * 0.9)))
	for _, aim in { way, -(hit.Normal * FLAT) } do
		if aim.Magnitude > 0.1 then
			local seen = workspace:Raycast(from - aim.Unit * 2, aim.Unit * 14, params)
			if seen and math.abs(seen.Normal.Y) <= UPRIGHT then
				return true
			end
		end
	end
	return false
end

local function speedOf(part: BasePart): Vector3
	return if part.Anchored then Vector3.zero else part.AssemblyLinearVelocity * FLAT
end

-- What a car just struck, and how hard (studs/s), or nil if nothing. `before`: its level velocity a
-- moment ago; `change`: how that's changed since. `params` leave out the car itself.
function CrashSense.struck(chassis: BasePart, before: Vector3, change: Vector3, params: RaycastParams): (RaycastResult?, number)
	if change.Magnitude < 1 then
		return nil, 0
	end
	local way = -change.Unit
	local cf, size = body(chassis)
	local hit = workspace:Blockcast(cf - way * BACK, size, way * (BACK + REACH), params)
	if not hit or hit.Normal:Dot(way) > -0.4 or not stands(hit, chassis, way, params) then
		return nil, 0
	end
	-- (another car's been knocked on already, so how hard this one was stopped counts too)
	local into = -(before - speedOf(hit.Instance :: BasePart)):Dot(hit.Normal)
	local hard = math.max(into, change:Dot(hit.Normal))
	if hard < CrashSense.MIN_CLOSING then
		return nil, 0
	end
	return hit, hard
end

-- What a car's about to strike within `seconds`, and how fast it's going into it.
function CrashSense.ahead(chassis: BasePart, velocity: Vector3, seconds: number, params: RaycastParams): (RaycastResult?, number)
	local cf, size = body(chassis)
	local hit = workspace:Blockcast(cf, size, velocity * seconds, params)
	if not hit then
		return nil, 0
	end
	local flat = velocity * FLAT
	if flat.Magnitude < 1 or not stands(hit, chassis, flat.Unit, params) then
		return nil, 0
	end
	return hit, -(flat - speedOf(hit.Instance :: BasePart)):Dot(hit.Normal)
end

return CrashSense
