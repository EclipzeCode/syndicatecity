--!strict
-- Ironhold's yard, as pure functions the server and the client share (server: YardService, client:
-- YardController; numbers in Config.Yard): how forgiving a shot is, how the ball flies, what a
-- basket's worth, and where the workout marker is.

local YardRules = {}

-- How far off the sweet spot a release still goes in, from `distance` studs out.
function YardRules.tolerance(distance: number, cfg): number
	return math.clamp(cfg.EasyTolerance - distance * cfg.TolerancePerStud, cfg.HardTolerance, cfg.EasyTolerance)
end

-- The power meter after holding for `held` seconds: up to 1 and back down, over and over.
function YardRules.power(held: number, cfg): number
	local t = (held / cfg.ChargeSeconds) % 2
	return if t <= 1 then t else 2 - t
end

function YardRules.points(distance: number, cfg): number
	return if distance >= cfg.ThreeFrom then 3 else 2
end

-- How far past the rim (studs; short is negative) a release at `power` lands: 0 when it's good.
function YardRules.miss(power: number, distance: number, cfg): number
	local off = power - cfg.Sweet
	local over = math.abs(off) - YardRules.tolerance(distance, cfg)
	if over <= 0 then
		return 0
	end
	return math.sign(off) * (cfg.MissFrom + over * cfg.MissPerPower)
end

-- The speed that takes a ball from `from` down onto `to`, over an arc that clears it.
function YardRules.launch(from: Vector3, to: Vector3, gravity: number, cfg): Vector3
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local peak = math.max(from.Y, to.Y) + cfg.ArcOver + flat.Magnitude * cfg.ArcPerStud
	local up = math.sqrt(2 * gravity * (peak - from.Y))
	local seconds = up / gravity + math.sqrt(2 * (peak - to.Y) / gravity)
	return flat / seconds + Vector3.new(0, up, 0)
end

-- Whether a ball that went from `a` to `b` dropped through a ring at `rim`.
function YardRules.through(a: Vector3, b: Vector3, rim: Vector3, radius: number): boolean
	if a.Y < rim.Y or b.Y >= rim.Y then
		return false
	end
	local at = a:Lerp(b, (a.Y - rim.Y) / (a.Y - b.Y))
	return Vector3.new(at.X - rim.X, 0, at.Z - rim.Z).Magnitude <= radius
end

-- The workout's marker, 0 to 1 and back, `seconds` in; it speeds up with every rep.
function YardRules.marker(seconds: number, reps: number, work): number
	local t = (seconds / math.max(work.Beat - reps * work.Quicker, work.Beat * 0.5)) % 2
	return if t <= 1 then t else 2 - t
end

function YardRules.onBeat(marker: number, work): boolean
	return math.abs(marker - 0.5) <= work.Zone / 2
end

return YardRules
