--!strict
-- Fifty rubber ducks in sunglasses, hidden around the map (server: DuckService; client: DuckController draws
-- the ones you haven't found). Nobody knows who leaves them. What finding them is worth is in Shared/Feats.
-- Each is somewhere that can be walked to from a road (Studio survey, 2026-12-23), and `near` is the hint.

export type Duck = { at: Vector3, near: string }

local Ducks = {}

-- how close to be to pick one up
Ducks.Reach = 7

Ducks.List = {
	{ at = Vector3.new(2736.2, 0.5, 183.7), near = "Rail Yard" },
	{ at = Vector3.new(2951.6, 0.5, -797.4), near = "Cold Storage" },
	{ at = Vector3.new(761.8, 1.2, 80.0), near = "Alley off Sixth" },
	{ at = Vector3.new(37.4, 1.3, -586.7), near = "Parking Lot B" },
	{ at = Vector3.new(3149.6, 0.5, -306.5), near = "Fish market" },
	{ at = Vector3.new(2275.3, 0.5, -316.1), near = "Scrapyard gate" },
	{ at = Vector3.new(3437.1, 1.2, 225.8), near = "Container Yard" },
	{ at = Vector3.new(-705.0, 1.3, -267.1), near = "Island Savings Bank" },
	{ at = Vector3.new(1086.1, -2.7, -1502.6), near = "River Bend" },
	{ at = Vector3.new(3494.8, -3.2, -1125.9), near = "Cold Storage" },
	{ at = Vector3.new(-3354.4, 1.6, 1993.5), near = "Joule Exotics" },
	{ at = Vector3.new(359.7, 1.3, -1066.9), near = "Ridge Road Turnout" },
	{ at = Vector3.new(74.8, 0.5, 1409.0), near = "The Backlot" },
	{ at = Vector3.new(1082.3, -2.7, -742.6), near = "Ridge Foot" },
	{ at = Vector3.new(1270.7, -3.4, 1933.7), near = "South Farm Road" },
	{ at = Vector3.new(1269.5, -3.4, 970.7), near = "Riverside Wharf" },
	{ at = Vector3.new(-2242.5, 1.4, 2025.3), near = "Joule Heights" },
	{ at = Vector3.new(-222.9, 1.2, 43.9), near = "Downtown apartment" },
	{ at = Vector3.new(-3704.6, 1.2, 1597.7), near = "Joule Jewelers" },
	{ at = Vector3.new(-872.5, 0.0, 1937.7), near = "Farmstead Barn" },
	{ at = Vector3.new(-2921.9, 0.5, 927.8), near = "Westwind Airfield" },
	{ at = Vector3.new(2031.6, 7.9, -1646.0), near = "North Truck Stop" },
	{ at = Vector3.new(1264.4, -3.5, -2401.0), near = "Mill Creek Landing" },
	{ at = Vector3.new(-1607.8, 0.0, -2223.0), near = "Logging Camp" },
	{ at = Vector3.new(-564.0, 0.0, -2311.7), near = "Timber Cove Woodyard" },
	{ at = Vector3.new(-3107.3, 1.6, 1427.5), near = "Joule Tower" },
	{ at = Vector3.new(-2979.2, 1.2, 151.7), near = "Pinehaven backstreet" },
	{ at = Vector3.new(1499.4, 4.5, -1882.7), near = "Mill Creek Landing" },
	{ at = Vector3.new(-2176.5, 0.0, 766.7), near = "Western Pasture" },
	{ at = Vector3.new(-2609.6, 1.2, -231.7), near = "Pinehaven Motors" },
	{ at = Vector3.new(2693.9, 6.1, -1452.6), near = "Warehouse 9" },
	{ at = Vector3.new(-2303.9, 0.0, -2151.8), near = "North Shore" },
	{ at = Vector3.new(-2272.3, 0.0, -1628.2), near = "Old Sawmill" },
	{ at = Vector3.new(2175.0, 0.5, -1005.4), near = "North Truck Stop" },
	{ at = Vector3.new(-1127.2, 7.6, -1652.3), near = "Logging Camp" },
	{ at = Vector3.new(2193.9, 0.5, 1368.7), near = "Old Airstrip" },
	{ at = Vector3.new(260.4, 1.6, 272.7), near = "Sunset Motel" },
	{ at = Vector3.new(175.8, 0.0, 2022.1), near = "Farm Stand" },
	{ at = Vector3.new(1280.0, 0.4, -260.4), near = "Harbor Road Turnout" },
	{ at = Vector3.new(-2465.8, 0.0, 1210.1), near = "Western Pasture" },
	{ at = Vector3.new(-763.2, 10.7, 754.5), near = "Orchard Field" },
	{ at = Vector3.new(-1711.8, 3.5, 1485.0), near = "Farmland Field" },
	{ at = Vector3.new(-1309.0, 0.0, -853.2), near = "Mill Road Meadow" },
	{ at = Vector3.new(-3670.9, 0.0, 772.6), near = "Westwind Apron" },
	{ at = Vector3.new(1135.2, 0.5, 453.8), near = "Riverside Marina" },
	{ at = Vector3.new(606.1, 0.0, 1197.2), near = "River Meadow" },
	{ at = Vector3.new(3651.9, 1.2, -545.3), near = "Pier 4" },
	{ at = Vector3.new(-1386.5, 0.0, 423.2), near = "Central Precinct" },
	{ at = Vector3.new(1918.6, 0.0, 798.9), near = "Old Airstrip" },
	{ at = Vector3.new(540.7, 0.0, -2062.0), near = "Ridge Road Turnout" },
} :: { Duck }

-- The nearest one not found yet, and how far off it is.
function Ducks.nearest(found: { [string]: boolean }, from: Vector3): (number?, number)
	local best, gap = nil, math.huge
	for i, duck in Ducks.List do
		local distance = (duck.at - from).Magnitude
		if not found[tostring(i)] and distance < gap then
			best, gap = i, distance
		end
	end
	return best, gap
end

function Ducks.count(found: { [string]: boolean }): number
	local n = 0
	for i in Ducks.List do
		n += if found[tostring(i)] then 1 else 0
	end
	return n
end

return Ducks
