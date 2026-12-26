--!strict
-- Street races and stunts, the parts that are only rules: who gets what of a race's pot, what a
-- computer-run racer does with its foot, how a drift scores, and how results are written. Server:
-- RaceService, StuntService; client: RaceController, StuntController and the phone's Street app.

local Config = require(script.Parent.Config)

local RACES = Config.Races
local DRIFT = Config.Stunts.Drift
local FEET_PER_STUD = Config.Vehicles.MphPerStud * 5280 / 3600

local Street = {}

export type Route = { Id: string, Name: string, Where: string, Loop: boolean, Points: { Vector3 } }
export type Kind = "jump" | "drift" | "trap"
export type Stunt = { id: string, key: string, kind: Kind, name: string, at: Vector3, target: number }

function Street.route(id: unknown): Route?
	for _, route in RACES.Routes do
		if route.Id == id then
			return route :: any
		end
	end
	return nil
end

-- What's in the pot: every player's buy-in, a share from each computer-run racer (unless they've
-- been cleaned out), a bit more at night, and all of it times PrizeScale.
function Street.pot(buyIn: number, players: number, racers: number, night: boolean): number
	local house = 0
	for rank, each in RACES.BuyIn :: any do
		if each == buyIn then
			house = (RACES.HouseShare :: any)[rank]
		end
	end
	local pot = (buyIn * players + buyIn * house * racers) * RACES.PrizeScale
	return math.floor(pot * (if night then 1 + RACES.NightBonus else 1) / 10 + 0.5) * 10
end

-- What finishing in `place` of `count` pays.
function Street.prize(pot: number, place: number, count: number): number
	local second = if count >= RACES.Split then math.floor(pot * RACES.Second / 10) * 10 else 0
	return if place == 1 then pot - second elseif place == 2 then second else 0
end

-- How fast a computer-run racer goes: what it likes, `lead` studs ahead of the players' best (less
-- if it's behind), `corner` studs from its next junction, which turns `angle` radians.
function Street.pace(speed: number, lead: number, corner: number, angle: number): number
	local eased = speed * (1 - RACES.Racers.Slack * math.clamp(lead / RACES.Racers.SlackDistance, -1, 1))
	if angle < 0.35 then
		return eased
	end
	local slow = RACES.Racers.Corner * (1 + math.clamp((math.pi / 2 - angle) / (math.pi / 2), 0, 1))
	return math.min(eased, math.sqrt(slow * slow + 2 * 62 * math.max(0, corner - 26)))
end

-- What a moment of drifting is worth: `angle` in degrees off the way the car points, `speed` in
-- studs/s, `going` how long this one has lasted.
function Street.driftScore(angle: number, speed: number, going: number, dt: number): number
	if angle < DRIFT.Angle or angle > 120 or speed < DRIFT.Speed then
		return 0
	end
	local times = math.min(DRIFT.MostTimes, 1 + going * DRIFT.Grow)
	return DRIFT.Rate * speed * math.clamp(angle / 35, 0.4, 1.5) * times * dt
end

local stunts: { Stunt } = {}
local byKey: { [string]: Stunt } = {}
local function add(kind: Kind, list: { any })
	for _, entry in list do
		local stunt: Stunt = { id = entry.Id, key = `{kind}:{entry.Id}`, kind = kind, name = entry.Name, at = entry.At, target = entry.Target }
		table.insert(stunts, stunt)
		byKey[stunt.key] = stunt
	end
end
add("jump", Config.Stunts.Jumps)
add("drift", Config.Stunts.Drifts)
add("trap", Config.Stunts.Traps)
Street.Stunts = stunts

function Street.stunt(key: string): Stunt?
	return byKey[key]
end

function Street.feet(studs: number): number
	return math.floor(studs * FEET_PER_STUD + 0.5)
end

function Street.mph(studsPerSecond: number): number
	return math.floor(studsPerSecond * Config.Vehicles.MphPerStud + 0.5)
end

function Street.score(kind: Kind, value: number): string
	return if kind == "jump" then `{value} ft` elseif kind == "trap" then `{value} mph` else `{value} points`
end

-- "1:04.3", from tenths of a second.
function Street.clock(tenths: number): string
	return string.format("%d:%04.1f", tenths // 600, (tenths % 600) / 10)
end

function Street.place(n: number): string
	return if n == 1 then "1st" elseif n == 2 then "2nd" elseif n == 3 then "3rd" else `{n}th`
end

return Street
