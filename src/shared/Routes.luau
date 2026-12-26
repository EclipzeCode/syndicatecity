--!strict
-- Ways round the police that a player pays to keep open (server: RouteService): two tunnels, a raft over
-- the river and an old airstrip. Each has two ends; go in at one with whatever you're driving and come out at
-- the other, with nobody the wiser. Paying opens one for a number of trips. Trips never run out by
-- themselves, however long somebody's away.

local Routes = {}

export type End = { at: Vector3, look: Vector3, name: string }
export type Route = {
	id: string,
	name: string,
	about: string,
	rank: string,
	price: number,
	trips: number,
	-- how long it takes, and what's said on the way
	seconds: number,
	lines: { string },
	color: Color3,
	ends: { End },
}

-- close enough to use one, and what each trip takes off your heat
Routes.Reach = 30
Routes.Cooling = 20
-- as many trips as can be paid for at once
Routes.Most = 24

Routes.List = {
	{
		id = "raft", name = "The Raft", about = "Two brothers and a cable across the river, well away from the bridges.",
		rank = "runner", price = 1500, trips = 8, seconds = 5, color = Color3.fromRGB(92, 178, 214),
		lines = { "Lights off till we're over.", "Don't rock it. Really, don't.", "The fish have seen worse." },
		ends = {
			{ at = Vector3.new(1040, 0, -960), look = Vector3.new(-1, 0, 0), name = "west bank" },
			{ at = Vector3.new(1312, 0, -960), look = Vector3.new(1, 0, 0), name = "east bank" },
		},
	},
	{
		id = "tunnel", name = "The Old Mine Road", about = "Half a mile of tunnel nobody put on a map, from below Pinehaven to the edge of the city.",
		rank = "hauler", price = 4000, trips = 8, seconds = 6, color = Color3.fromRGB(240, 176, 72),
		lines = { "Mind the third bend. And the bats.", "It's holding up. Mostly.", "Somebody left the lamps on for you." },
		ends = {
			{ at = Vector3.new(-2454, 0, 1486), look = Vector3.new(0, 0, 1), name = "Pinehaven end" },
			{ at = Vector3.new(-300, 0, 548), look = Vector3.new(0, 0, -1), name = "city end" },
		},
	},
	{
		id = "strip", name = "Dusty's Airstrip", about = "Dusty has a cargo plane, no license and a field at each end of the map.",
		rank = "captain", price = 9000, trips = 6, seconds = 7, color = Color3.fromRGB(238, 120, 104),
		lines = { "Seat belts? I took those out. Weight.", "We don't do safety videos. Hold on.", "That light's always been on." },
		ends = {
			{ at = Vector3.new(-3704, 0, 308), look = Vector3.new(0, 0, 1), name = "west field" },
			{ at = Vector3.new(1800, 0, 1100), look = Vector3.new(-1, 0, 0), name = "east field" },
		},
	},
	{
		id = "undertow", name = "The Undertow", about = "An old storm drain, wide enough for a truck, from outside Slackwater to the east edge of the city.",
		rank = "hauler", price = 6000, trips = 8, seconds = 7, color = Color3.fromRGB(96, 206, 180),
		lines = { "If the tide's in, hold your breath.", "Follow the green lamps. Not the red one. There isn't meant to be a red one.", "Somebody drove a piano through here once." },
		ends = {
			{ at = Vector3.new(3180, 0, 1540), look = Vector3.new(0, 0, -1), name = "Slackwater end" },
			{ at = Vector3.new(850, 0, 506), look = Vector3.new(0, 0, -1), name = "city end" },
		},
	},
} :: { Route }

local byId: { [string]: Route } = {}
for _, route in Routes.List do
	byId[route.id] = route
end

function Routes.get(id: unknown): Route?
	return if typeof(id) == "string" then byId[id] else nil
end

return Routes
