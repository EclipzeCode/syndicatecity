--!nocheck
-- Where contracts start and end (MapBuilder builds them; they live here because it's near Studio's
-- 200,000-character script limit). Names show to players and pair pickups with contracts, so keep
-- them unique. A pickup's syndicate is in server Jobs/Syndicates.
--
-- They're spread over the whole island on purpose: JobService only offers routes at least
-- Config.Jobs.MinRouteDistance long, so every part of the map needs somewhere far from it.

local JobSites = {}

-- the map's heights (as in MapBuilder): sidewalk, road and grass
local WALK, ROAD, GRASS = 1.2, 0.4, 0

-- By road. `layby`: in open country, so it gets a gravel pad, a lamp and cleared ground of its own.
JobSites.Road = {
	-- pickups: a contact waits at each one while a contract needs it (JobService spawns them)
	{ name = "Parking Lot B", tag = "Pickup", district = "Downtown", position = Vector3.new(80, WALK + 0.2, -400) },
	{ name = "Rail Yard", tag = "Pickup", district = "Industrial", position = Vector3.new(2200, ROAD + 0.1, 120) },
	{ name = "Cold Storage", tag = "Pickup", district = "Industrial", position = Vector3.new(3100, ROAD + 0.1, -860) },
	{ name = "Pier 4", tag = "Pickup", district = "Docks", position = Vector3.new(3640, WALK, -550) },
	{ name = "Old Sawmill", tag = "Pickup", district = "Outskirts", position = Vector3.new(-2250, GRASS, -1590) },
	{ name = "Pine Ridge Cabins", tag = "Pickup", district = "Outskirts", position = Vector3.new(-2900, GRASS, -660) },
	{ name = "Timber Cove Woodyard", tag = "Pickup", district = "Outskirts", position = Vector3.new(-868, GRASS + 0.2, -2345) },
	{ name = "Pinehaven Parking", tag = "Pickup", district = "Pinehaven", position = Vector3.new(-2650, WALK + 0.2, -40) },
	{ name = "Farm Stand", tag = "Pickup", district = "Outskirts", position = Vector3.new(240, GRASS, 1800), layby = true },
	{ name = "Coast Overlook", tag = "Pickup", district = "Outskirts", position = Vector3.new(-3450, GRASS, -150), layby = true },
	-- dropoffs
	{ name = "Sunset Motel", tag = "Dropoff", district = "Downtown", position = Vector3.new(110, ROAD, 250) },
	{ name = "Gas Station", tag = "Dropoff", district = "Downtown", position = Vector3.new(-330, ROAD, 220) },
	{ name = "Back Alley", tag = "Dropoff", district = "Downtown", position = Vector3.new(-400, WALK, 120) },
	{ name = "Warehouse 9", tag = "Dropoff", district = "Industrial", position = Vector3.new(2750, ROAD + 0.1, -840) },
	{ name = "Container Yard", tag = "Dropoff", district = "Docks", position = Vector3.new(3370, WALK, 120) },
	{ name = "Slackwater Quay", tag = "Dropoff", district = "Slackwater", position = Vector3.new(3684, WALK, 1262) },
	{ name = "Slackwater Fish Shed", tag = "Dropoff", district = "Slackwater", position = Vector3.new(3660, WALK, 1006) },
	{ name = "Highway Rest Stop", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-1950, ROAD, 590) },
	{ name = "Farmstead Barn", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-900, GRASS + 0.3, 1860) },
	{ name = "Old Airstrip", tag = "Dropoff", district = "Outskirts", position = Vector3.new(2100, ROAD + 0.1, 1330) },
	{ name = "Pinehaven Gas", tag = "Dropoff", district = "Pinehaven", position = Vector3.new(-2436, WALK + 0.2, 168) },
	{ name = "Highway Outlook", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-3130, GRASS, 392), layby = true },
	{ name = "Logging Camp", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-1432, GRASS, -2000), layby = true },
	{ name = "Timber Cove Lodge", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-1262, GRASS + 0.2, -2296) },
	{ name = "Ridge Road Turnout", tag = "Dropoff", district = "Outskirts", position = Vector3.new(470, GRASS, -1505), layby = true },
	{ name = "Harbor Road Turnout", tag = "Dropoff", district = "Outskirts", position = Vector3.new(1480, GRASS, -355), layby = true },
	{ name = "South Farm Road", tag = "Dropoff", district = "Outskirts", position = Vector3.new(960, GRASS, 1560), layby = true },
	{ name = "North Truck Stop", tag = "Dropoff", district = "Industrial", position = Vector3.new(1945, GRASS, -1080), layby = true },
}

-- By boat: low docks just above the water (the boat pulls up alongside). The dock's center and
-- size, and where on it the contact or collector stands.
JobSites.Water = {
	{ name = "Mill Creek Landing", tag = "Pickup", district = "Outskirts", dock = Vector3.new(1112, 0, -2000), size = Vector2.new(24, 24), stand = Vector3.new(1120, 0, -2000) },
	{ name = "Freighter Buoy", tag = "Pickup", district = "Docks", dock = Vector3.new(4300, 0, -1600), size = Vector2.new(14, 26), stand = Vector3.new(4304, 0, -1600) },
	{ name = "Boathouse Pier", tag = "Dropoff", district = "Docks", dock = Vector3.new(3772, 0, -100), size = Vector2.new(12, 26), stand = Vector3.new(3775, 0, -100) },
	{ name = "Riverside Wharf", tag = "Dropoff", district = "Industrial", dock = Vector3.new(1248, 0, 900), size = Vector2.new(24, 24), stand = Vector3.new(1240, 0, 900) },
	{ name = "Southern Buoy", tag = "Dropoff", district = "Outskirts", dock = Vector3.new(2000, 0, 2850), size = Vector2.new(26, 14), stand = Vector3.new(2000, 0, 2846) },
	{ name = "West Cove Buoy", tag = "Dropoff", district = "Outskirts", dock = Vector3.new(-4400, 0, -800), size = Vector2.new(14, 26), stand = Vector3.new(-4396, 0, -800) },
	{ name = "North Reach Buoy", tag = "Dropoff", district = "Outskirts", dock = Vector3.new(-1500, 0, -3080), size = Vector2.new(26, 14), stand = Vector3.new(-1500, 0, -3076) },
	{ name = "Farmland Buoy", tag = "Dropoff", district = "Outskirts", dock = Vector3.new(-1300, 0, 2850), size = Vector2.new(26, 14), stand = Vector3.new(-1300, 0, 2846) },
	{ name = "Airstrip Buoy", tag = "Dropoff", district = "Outskirts", dock = Vector3.new(4250, 0, 1300), size = Vector2.new(14, 26), stand = Vector3.new(4246, 0, 1300) },
}

-- By air: an apron beside each runway, and drop zones in open country (the pilot sees a beacon over
-- theirs while flying). Only drops a proper flight from the apron are paired with it
-- (Config.Jobs.MinOpenDistance).
JobSites.Air = {
	-- (at the Old Airstrip's east end, so a plane loaded there has the whole runway ahead of it)
	{ name = "Airstrip Apron", tag = "Pickup", district = "Outskirts", position = Vector3.new(2335, ROAD + 0.1, 1395) },
	{ name = "Westwind Apron", tag = "Pickup", district = "Outskirts", position = Vector3.new(-3320, ROAD + 0.1, 698) },
	{ name = "Pine Ridge Clearing", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-2000, GRASS, -1300) },
	{ name = "Farmland Field", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-1500, GRASS, 1500) },
	{ name = "Southwest Dunes", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-2640, GRASS, 1640) },
	{ name = "Western Pasture", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-2340, GRASS, 1000) },
	{ name = "Coast Road Meadow", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-3450, GRASS, -950) },
	{ name = "Northwest Point", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-3350, GRASS, -2050) },
	{ name = "North Shore", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-2230, GRASS, -2380) },
	{ name = "Cove Meadow", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-150, GRASS, -2150) },
	{ name = "Mill Road Meadow", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-1350, GRASS, -600) },
	{ name = "River Bend", tag = "Dropoff", district = "Outskirts", position = Vector3.new(880, GRASS, -1225) },
	{ name = "Orchard Field", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-1150, GRASS, 950) },
	-- (on the hill there: the ground is 24 studs up)
	{ name = "Harbor Headland", tag = "Dropoff", district = "Outskirts", position = Vector3.new(3000, GRASS + 24.2, 1750) },
	{ name = "River Meadow", tag = "Dropoff", district = "Outskirts", position = Vector3.new(700, GRASS, 1250) },
	{ name = "Ridge Foot", tag = "Dropoff", district = "Outskirts", position = Vector3.new(1600, GRASS, -700) },
	{ name = "Southern Headland", tag = "Dropoff", district = "Outskirts", position = Vector3.new(-2010, GRASS, 2150) },
}

return JobSites
