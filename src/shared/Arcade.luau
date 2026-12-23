--!strict
-- Darts and the arcade machines at the Backlot: the sums the server and the clients share
-- (ArcadeService, ArcadeController), so a score can be checked against how long it took.

local Arcade = {}

---------------------------------------------------------------------------------------------------
-- Darts. The board's middle is 0, 0 and its scoring edge is 1 away.
---------------------------------------------------------------------------------------------------

local SECTORS = { 20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5 }
Arcade.Sectors = SECTORS
-- where the rings are
Arcade.Rings = { Bull = 0.05, Outer = 0.105, TrebleIn = 0.57, TrebleOut = 0.65, DoubleIn = 0.92, DoubleOut = 1 }
Arcade.Darts = 9

function Arcade.dart(x: number, y: number): (number, string)
	local r = math.sqrt(x * x + y * y)
	local rings = Arcade.Rings
	if r <= rings.Bull then
		return 50, "Bullseye!"
	elseif r <= rings.Outer then
		return 25, "25"
	elseif r > rings.DoubleOut then
		return 0, "Off the board"
	end
	-- (clockwise from straight up)
	local turn = math.atan2(x, y) / (2 * math.pi) * 20
	local value = SECTORS[math.floor(turn + 0.5) % 20 + 1]
	if r >= rings.TrebleIn and r <= rings.TrebleOut then
		return value * 3, `Triple {value}`
	elseif r >= rings.DoubleIn then
		return value * 2, `Double {value}`
	end
	return value, tostring(value)
end

-- Where the hand's wandered to, `t` seconds in, after holding still for `held` of them: it settles
-- for a moment, then starts to shake.
function Arcade.wander(t: number, held: number): (number, number)
	local calm = if held <= 0 then 1 elseif held < 1.1 then 1 - held / 1.1 * 0.65 else math.min(1.2, 0.35 + (held - 1.1) * 0.55)
	return (math.sin(t * 1.9) * 0.24 + math.sin(t * 3.7 + 1) * 0.1) * calm, (math.cos(t * 1.6 + 0.4) * 0.24 + math.sin(t * 4.3) * 0.09) * calm
end

---------------------------------------------------------------------------------------------------
-- The machines
---------------------------------------------------------------------------------------------------

export type Game = { id: string, name: string, line: string, unit: string, most: (seconds: number) -> number }

Arcade.Games = {
	-- dodge down a four-lane road; quicker and quicker. A point a car length, and more for crates
	getaway = {
		id = "getaway",
		name = "Getaway",
		line = "Dodge the traffic. Grab the crates.",
		unit = "points",
		most = function(seconds: number)
			return 60 + seconds * 34
		end,
	},
	-- drop crates on a stack; whatever hangs over is lost
	stack = {
		id = "stack",
		name = "Stacked",
		line = "Drop each crate on the last one.",
		unit = "crates",
		most = function(seconds: number)
			return 3 + seconds * 2.6
		end,
	},
} :: { [string]: Game }

-- Getaway: how fast the road's coming (rows a second), and how far apart the traffic is, `t` seconds in.
function Arcade.roadSpeed(t: number): number
	return math.min(9 + t * 0.16, 24)
end
function Arcade.roadGap(t: number): number
	return math.max(4.6, 7.5 - t * 0.03)
end

-- Stacked: how fast the crate swings (widths a second) once `height` are down.
function Arcade.swing(height: number): number
	return math.min(0.55 + height * 0.022, 1.35)
end
-- A crate `width` wide dropped at `x` onto one `under` wide at `on` (middles): what's left of it.
function Arcade.drop(x: number, width: number, on: number, under: number): (number, number, boolean)
	local off = x - on
	-- (near enough is dead on)
	if math.abs(off) < 0.018 then
		return on, math.min(width, under), true
	end
	local left = math.max(x - width / 2, on - under / 2)
	local right = math.min(x + width / 2, on + under / 2)
	return (left + right) / 2, math.max(0, right - left), false
end

-- Whether a score could've been had in that time.
function Arcade.fair(game: string, score: unknown, seconds: number): boolean
	local g = Arcade.Games[game]
	return g ~= nil and typeof(score) == "number" and score == score and score >= 0 and score % 1 == 0 and score <= g.most(seconds)
end

return Arcade
