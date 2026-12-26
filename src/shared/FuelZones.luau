--!strict
-- Where a vehicle can fill up: anywhere inside a zone, without leaving the wheel (server:
-- VehicleService.fill; client: FuelController draws the glowing border and offers it). Cars have the
-- gas stations' whole forecourts, planes both airfields' lots, boats both moorings. Pure.

local Config = require(script.Parent.Config)

local FuelZones = {}

export type Zone = {
	name: string,
	-- what fills up here
	kind: "car" | "boat" | "plane",
	-- the middle, on the ground (or the water), and how far it goes either way
	at: Vector3,
	half: Vector2,
}

FuelZones.List = {
	{ name = "South Strip", kind = "car", at = Vector3.new(-330, 0.4, 238), half = Vector2.new(43, 28) },
	{ name = "Highway Rest Stop", kind = "car", at = Vector3.new(-1950, 0.4, 584), half = Vector2.new(42, 28) },
	{ name = "Pinehaven", kind = "car", at = Vector3.new(-2497, 1.4, 166), half = Vector2.new(38, 23) },
	{ name = "Joule Junction", kind = "car", at = Vector3.new(-2405, 0.4, 1586), half = Vector2.new(42, 28) },
	{ name = "Docks Road", kind = "car", at = Vector3.new(3115, 0.4, 312), half = Vector2.new(42, 28) },
	{ name = "Slackwater", kind = "car", at = Vector3.new(3030, 0.4, 1444), half = Vector2.new(42, 28) },
	{ name = "Westwind Airfield", kind = "plane", at = Vector3.new(-2986, 0.5, 803), half = Vector2.new(30, 24) },
	{ name = "Old Airstrip", kind = "plane", at = Vector3.new(2242, 0.5, 1415), half = Vector2.new(30, 24) },
	{ name = "Harbor Moorings", kind = "boat", at = Vector3.new(3512, -8, -332), half = Vector2.new(24, 28) },
	{ name = "Slackwater Moorings", kind = "boat", at = Vector3.new(3942, -8, 1150), half = Vector2.new(24, 28) },
	{ name = "Riverside Marina", kind = "boat", at = Vector3.new(1188, -8, 700), half = Vector2.new(22, 30) },
} :: { Zone }

function FuelZones.kindOf(vehicleType: string?): string
	return if vehicleType == "Boat" then "boat" elseif vehicleType == "Plane" then "plane" else "car"
end

-- What this vehicle pays for each percent of its tank.
function FuelZones.priceOf(vehicleType: string?): number
	local fuel = Config.Vehicles.Fuel
	return (fuel.Prices :: any)[vehicleType or ""] or fuel.PricePerPercent
end

-- How far outside a zone a place is, along the ground (0 inside it).
function FuelZones.gap(zone: Zone, at: Vector3): number
	local x = math.max(0, math.abs(at.X - zone.at.X) - zone.half.X)
	local z = math.max(0, math.abs(at.Z - zone.at.Z) - zone.half.Y)
	return math.sqrt(x * x + z * z)
end

-- The zone for this kind of vehicle nearest `at`, and how far off it is.
function FuelZones.nearest(kind: string, at: Vector3): (Zone?, number)
	local best: Zone? = nil
	local gap = math.huge
	for _, zone in FuelZones.List do
		if zone.kind == kind then
			local far = FuelZones.gap(zone, at)
			if far < gap then
				best, gap = zone, far
			end
		end
	end
	return best, gap
end

-- The zone this vehicle is in (not flying over it), or nil.
function FuelZones.inside(kind: string, at: Vector3): Zone?
	local zone, gap = FuelZones.nearest(kind, at)
	return if zone and gap <= 0 and math.abs(at.Y - zone.at.Y) < 14 then zone else nil
end

return FuelZones
