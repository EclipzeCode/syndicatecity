--!strict
-- What a gun is like, as a buyer would want it put: each stat's figure and how it rates from 1 to 5
-- (more is always better), worked out from Shared/Weapons. The gun shop shows them the way the car
-- showroom shows VehicleStats'.

local Config = require(script.Parent.Config)
local VehicleStats = require(script.Parent.VehicleStats)
local Weapons = require(script.Parent.Weapons)

local GunStats = {}

-- a stud is about this many feet
local FEET_PER_STUD = Config.Vehicles.MphPerStud * 5280 / 3600

-- the figure that rates 1, and the one that rates 5
local SCALE: { [string]: { number } } = {
	damage = { 5, 55 },
	head = { 10, 100 },
	dps = { 28, 75 },
	rate = { 30, 420 },
	range = { 40, 480 },
	magazine = { 2, 24 },
	reload = { -3, -1.6 },
	steady = { -6.5, 0 },
}
local STEADY_WORDS = { "Wild", "Loose", "Fair", "Steady", "Dead on" }

local function rate(id: string, value: number): number
	local scale = SCALE[id]
	return math.clamp(math.round(1 + 4 * (value - scale[1]) / (scale[2] - scale[1])), 1, 5)
end

-- How many rounds it gets off in a minute, reloading aside.
function GunStats.perMinute(weapon: Weapons.Def): number
	return math.floor(60 / weapon.FireInterval * weapon.Burst + 0.5)
end

-- What it does in a second up close, if every round (or pellet) hits: reloading aside, like the rate.
function GunStats.dps(weapon: Weapons.Def): number
	return math.floor(weapon.Damage * weapon.Pellets * weapon.Burst / weapon.FireInterval + 0.5)
end

-- The rate as it's shown: to a tenth of a round, "13 per sec" or "1.8 per sec".
local function perSecond(weapon: Weapons.Def): string
	return `{math.floor(weapon.Burst / weapon.FireInterval * 10 + 0.5) / 10} per sec`
end

-- The stats of a gun, in the order they're shown.
function GunStats.of(id: string): { VehicleStats.Stat }
	local weapon = Weapons.get(id)
	if not weapon or weapon.Kind ~= "gun" then
		return {}
	end
	local stats: { VehicleStats.Stat } = {}
	local function add(key: string, name: string, value: number, text: string)
		table.insert(stats, { id = key, name = name, bars = rate(key, value), value = value, text = text })
	end
	local once = weapon.Damage * weapon.Pellets * weapon.Burst
	add("damage", "Damage", once, if weapon.Pellets > 1 then `{once} up close` elseif weapon.Burst > 1 then `{weapon.Burst} x {weapon.Damage}` else `{once} per shot`)
	-- (to the head: the same shot, every pellet or round of it)
	local head = math.floor(once * weapon.Head + 0.5)
	add("head", "Headshot", head, if weapon.Burst > 1 then `{weapon.Burst} x {math.floor(weapon.Damage * weapon.Head + 0.5)}` elseif weapon.Pellets > 1 then `{head} up close` else `{head} per shot`)
	add("rate", "Fire rate", GunStats.perMinute(weapon), perSecond(weapon))
	add("dps", "DPS", GunStats.dps(weapon), tostring(GunStats.dps(weapon)))
	-- (one that loses its bite on the way counts from halfway through losing it)
	local reach = (weapon.Near + weapon.Range) / 2
	add("range", "Range", reach, `{math.floor(reach * FEET_PER_STUD / 10 + 0.5) * 10} ft`)
	-- (a scoped one, through its scope)
	local off = weapon.Spread
	add("steady", "Accuracy", -off, STEADY_WORDS[rate("steady", -off)])
	add("magazine", "Magazine", weapon.MagazineSize, `{weapon.MagazineSize} rounds`)
	add("reload", "Reload", -weapon.ReloadSeconds, string.format("%.1f sec", weapon.ReloadSeconds))
	return stats
end

return GunStats
