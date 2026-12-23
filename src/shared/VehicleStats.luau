--!strict
-- What a vehicle is like, in words a buyer can use: each stat's figure and how it rates from 1 to 5
-- (more is always better). Worked out from Config.Vehicles and the garage's parts, so it changes
-- with them. The showroom (client: DealerController) shows them.

local Config = require(script.Parent.Config)

local VehicleStats = {}

export type Stat = { id: string, name: string, bars: number, value: number, text: string }
export type Mods = { [string]: boolean }

-- a stud is about this many feet (Config.Vehicles.MphPerStud, in feet a second)
local FEET_PER_STUD = Config.Vehicles.MphPerStud * 5280 / 3600
local PARTS: any = Config.Dealership.Parts

-- the figure that rates 1 and the one that rates 5, for cars, and for the boat and the plane among
-- their own kind
local SCALE: any = {
	speed = { 85, 145 },
	accel = { 26, 72 },
	grip = { 12, 32 },
	brakes = { 45, 145 },
	fuel = { 30000, 46000 },
	offroad = { 0.25, 0.75 },
}
local CRAFT_SCALE: any = {
	boat = { speed = { 55, 108 }, accel = { 14, 42 }, grip = { 2, 8 }, brakes = { 20, 60 }, fuel = { 30000, 50000 } },
	plane = { speed = { 90, 195 }, accel = { 10, 32 }, grip = { 2, 7 }, brakes = { 20, 55 }, fuel = { 50000, 100000 } },
}
local GRIP_WORDS = { "Loose", "Fair", "Good", "Sharp", "Glued" }
local HANDLING_WORDS = { "Heavy", "Steady", "Good", "Nimble", "Darting" }
local OFFROAD_WORDS = { "Stuck", "Poor", "Fair", "Good", "Great" }

local function rate(id: string, value: number, kind: string?): number
	local scale = (if kind then CRAFT_SCALE[kind] else SCALE)[id]
	return math.clamp(math.round(1 + 4 * (value - scale[1]) / (scale[2] - scale[1])), 1, 5)
end

-- The stats of a `vehicleType` with `mods` fitted (the parts' ids, and "boost"), in the order
-- they're shown.
function VehicleStats.of(vehicleType: string, mods: Mods?): { Stat }
	local tuning: any = (Config.Vehicles.Types :: any)[vehicleType]
	if not tuning then
		return {}
	end
	local fitted: Mods = mods or {}
	local speed, accel, brake, turn, grip = tuning.MaxSpeed, tuning.Acceleration, tuning.Brake, tuning.TurnRate, tuning.Grip
	local offroad = Config.Vehicles.Offroad.SpeedFactor
	local offroadScale, burn = 1, 1
	for id in fitted do
		local part = if fitted[id] then PARTS[id] else nil
		if part then
			speed *= (part.MaxSpeed or 1) * (part.RoadSpeed or 1)
			accel *= part.Acceleration or 1
			brake *= part.Brake or 1
			turn *= part.TurnRate or 1
			grip *= part.Grip or 1
			offroad = part.OffroadSpeed or offroad
			offroadScale *= part.OffroadScale or 1
			burn *= part.Fuel or 1
		end
	end
	if offroadScale ~= 1 then
		offroad = math.min(0.9, offroad * offroadScale)
	end
	local range = (Config.Vehicles.Fuel.TankStuds :: any)[vehicleType] or Config.Vehicles.Fuel.TankStuds.Sedan
	range /= burn

	local stats: { Stat } = {}
	local function add(id: string, name: string, value: number, text: string)
		table.insert(stats, { id = id, name = name, bars = rate(id, value, tuning.Kind), value = value, text = text })
	end
	local mph = math.floor(speed * Config.Vehicles.MphPerStud + 0.5)
	add("speed", "Top speed", speed, `{mph} mph`)
	-- (to 50 rather than 60, which the boat and van are a long time getting to)
	add("accel", "Acceleration", accel, string.format("0-50 in %.1fs", 50 / Config.Vehicles.MphPerStud / accel))
	local hold = turn * grip
	add("grip", if tuning.Kind then "Handling" else "Grip", hold, (if tuning.Kind then HANDLING_WORDS else GRIP_WORDS)[rate("grip", hold, tuning.Kind)])
	local from = 50 / Config.Vehicles.MphPerStud
	add("brakes", "Brakes", brake, `{math.floor(from * from / (2 * brake) * FEET_PER_STUD + 0.5)} ft to stop`)
	add("fuel", "Fuel economy", range, string.format("%.1f mi a tank", range * FEET_PER_STUD / 5280))
	if not tuning.Kind then
		add("offroad", "Off-road", offroad, OFFROAD_WORDS[rate("offroad", offroad)])
	end
	return stats
end

-- The parts that can't be on a car along with `mod` (they go in the same place).
function VehicleStats.rivals(mod: string): { string }
	for _, slot in Config.Dealership.Slots do
		if slot.Id ~= "extras" and table.find(slot.Parts, mod) then
			local others = table.clone(slot.Parts)
			table.remove(others, table.find(others, mod))
			return others
		end
	end
	return {}
end

-- What fitting `mod` would leave on a car that has `mods` (or taking it off, if it's on). A part
-- that's owned but not on the car is false.
function VehicleStats.with(mods: Mods?, mod: string): Mods
	local after = table.clone(mods or {})
	if after[mod] then
		after[mod] = false
		return after
	end
	for _, other in VehicleStats.rivals(mod) do
		if after[other] then
			after[other] = false
		end
	end
	after[mod] = true
	return after
end

return VehicleStats
