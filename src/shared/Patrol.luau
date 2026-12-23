--!strict
-- The rules of a shift with the police (Config.Patrol), pure: PatrolService runs them.

local Config = require(script.Parent.Config)

local CFG = Config.Patrol

local Patrol = {}

-- How many officers there's room for with this many players on: one to begin with, never more than a
-- few, so most of the server's always on the other side.
function Patrol.places(players: number): number
	return math.clamp(math.floor(players / CFG.PlayersEach) + 1, 1, CFG.Most)
end

-- What an arrest pays, by how badly they were wanted.
function Patrol.arrestPay(heat: number): number
	return math.floor((CFG.ArrestPay + CFG.ArrestPayPerHeat * math.clamp(heat, 0, 100)) / 10 + 0.5) * 10
end

-- How near a suspect is to pulling over (0 to 1), after `dt` with the officer `gap` studs behind.
function Patrol.pressure(now: number, gap: number, dt: number): number
	if gap <= CFG.TailStuds then
		return math.min(1, now + dt / CFG.TailSeconds)
	end
	return math.max(0, now - dt / (CFG.TailSeconds * 3))
end

function Patrol.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

return Patrol
