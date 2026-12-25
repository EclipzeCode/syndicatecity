--!strict
-- The freight line south of the city and the train that runs along it (server: TrainService; client:
-- TrainController). Where the train is depends only on when it left and when its last car was let go, so
-- the server never moves anything: everyone works it out for themselves. Pure, so ServerTests can check it.

local Rail = {}

export type Car = { kind: string, ladder: boolean }

-- the top of the ballast, and how far along X it runs
Rail.Top = 1.1
Rail.From, Rail.To = -1940, 900
Rail.Length = Rail.To - Rail.From
Rail.Speed = 42
-- between runs, and before the first one
Rail.Every, Rail.First = 11 * 60, 3 * 60
-- cars are only there between half this from each end: deep in the tunnels
Rail.Mouth = 48
-- and the tunnels open this far in from each end
Rail.Portal = 84
Rail.CarLong, Rail.CarWide, Rail.CarHigh, Rail.Gap = 34, 9, 12.6, 3
-- the load's in the last one, which has no way up: get on further along and walk the roofs
Rail.Cars = {
	{ kind = "engine", ladder = false },
	{ kind = "tank", ladder = true },
	{ kind = "box", ladder = true },
	{ kind = "flat", ladder = true },
	{ kind = "cargo", ladder = false },
} :: { Car }
Rail.Cargo = #Rail.Cars
Rail.Slowing = 9

Rail.Rank = "hauler"
Rail.Pay = 31000
Rail.Heat = 45
Rail.Guards = 3
-- the load's there this long once it's stopped
Rail.WaitSeconds = 300

-- where it goes over a road: the middle of the road there, which way it runs, how wide and how high it is
export type Crossing = { x: number, look: Vector3, wide: number, y: number }
Rail.Crossings = {
	{ x = -1615, look = Vector3.new(0.1357, 0, 0.9907).Unit, wide = 36, y = 0.4 },
	{ x = 164.5, look = Vector3.new(0.0533, 0, 0.9986).Unit, wide = 28, y = 0.25 },
} :: { Crossing }
-- the lights come on with the train this far off
Rail.Warning = 340
-- it comes down this much for a road, over this far
local DIP, DIP_LONG = 0.6, 130

-- where the line bends: from x, to x, and how far over it is before and after
local BENDS = { { -1180, -770, 1140, 1060 }, { -230, -80, 1060, 1080 } }

local function sideways(x: number): (number, number)
	local z, slope = BENDS[1][3], 0
	for _, bend in BENDS do
		if x >= bend[2] then
			z = bend[4]
		elseif x > bend[1] then
			local long = bend[2] - bend[1]
			local t = (x - bend[1]) / long
			z = bend[3] + (bend[4] - bend[3]) * t * t * (3 - 2 * t)
			slope = (bend[4] - bend[3]) * 6 * t * (1 - t) / long
		end
	end
	return z, slope
end

local function height(x: number): (number, number)
	for _, crossing in Rail.Crossings do
		local off = x - crossing.x
		if math.abs(off) < DIP_LONG then
			local turn = math.pi * off / DIP_LONG
			return Rail.Top - DIP * (1 + math.cos(turn)) / 2, DIP * math.sin(turn) * math.pi / DIP_LONG / 2
		end
	end
	return Rail.Top, 0
end

-- The track `along` studs from its start, facing the way the train goes.
function Rail.at(along: number): CFrame
	local x = Rail.From + along
	local z, slope = sideways(x)
	local y, rise = height(x)
	return CFrame.lookAlong(Vector3.new(x, y, z), Vector3.new(1, rise, slope))
end

-- How far along the middle of car `index` is at `now`. `cut`: when the last car was let go (0: it wasn't).
function Rail.along(index: number, now: number, start: number, cut: number): number
	local back = (index - 0.5) * (Rail.CarLong + Rail.Gap)
	if index == Rail.Cargo and cut > 0 and now > cut then
		local rolling = math.min(now - cut, Rail.Speed / Rail.Slowing)
		return (cut - start) * Rail.Speed - back + Rail.Speed * rolling - Rail.Slowing * rolling * rolling / 2
	end
	return (now - start) * Rail.Speed - back
end

-- Whether a car there is out in the open (rather than in a tunnel).
function Rail.isOut(along: number): boolean
	return along > Rail.Mouth / 2 and along < Rail.Length - Rail.Mouth / 2
end

-- Whether a car there is clear of the tunnels altogether, so there's room to get on it.
function Rail.isClear(along: number): boolean
	local from = Rail.Portal + Rail.CarLong / 2
	return along > from and along < Rail.Length - from - 36
end

-- How long the whole of it takes to go by.
Rail.Seconds = (Rail.Length + #Rail.Cars * (Rail.CarLong + Rail.Gap)) / Rail.Speed

-- Whether the train's coming up to a crossing, or on it.
function Rail.isClosed(crossing: Crossing, now: number, start: number, cut: number): boolean
	if start == 0 then
		return false
	end
	local at = crossing.x - Rail.From
	for index = 1, #Rail.Cars do
		local along = Rail.along(index, now, start, cut)
		if at - along < Rail.Warning and along - at < Rail.CarLong / 2 + 14 and Rail.isOut(math.max(along, Rail.Mouth)) then
			return true
		end
	end
	return false
end

-- Whether there's still room to let the last car go and have it stop before the tunnel, and not across a road.
function Rail.canCut(now: number, start: number, cut: number): boolean
	local along = Rail.along(Rail.Cargo, now, start, 0)
	local stop = along + Rail.Speed * Rail.Speed / Rail.Slowing / 2
	for _, crossing in Rail.Crossings do
		if math.abs(stop - (crossing.x - Rail.From)) < Rail.CarLong / 2 + crossing.wide / 2 + 16 then
			return false
		end
	end
	return cut == 0 and Rail.isClear(along) and along < Rail.Length - 250
end

return Rail
