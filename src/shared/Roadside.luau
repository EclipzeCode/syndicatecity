--!strict
-- People and things at the side of the road (server: RoadsideService): now and then, on an ordinary drive,
-- somebody's there with something to say. Driving past costs nothing, ever. Pure, so ServerTests can check it.

local Roadside = {}

export type Scene = {
	id: string,
	name: string,
	does: string,
	kind: string,
	color: Color3,
	weight: number,
	line: string,
	options: { string },
}

local rgb = Color3.fromRGB

-- between one and the next for the same player, in seconds; how far ahead it is, and when it's given up on
Roadside.Every = { 5 * 60, 9 * 60 }
Roadside.Ahead = NumberRange.new(230, 420)
Roadside.GiveUp = 700
Roadside.Seconds = 120

Roadside.List = {
	{ id = "lift", name = "Hitchhiker", does = "Going your way", kind = "collector", color = rgb(126, 196, 108), weight = 4, line = "Any chance of a lift? I'm trying to get to {place}. I don't snore.", options = { "Hop in", "Sorry, can't" } },
	{ id = "breakdown", name = "Stranded driver", does = "Not going anywhere", kind = "collector", color = rgb(240, 176, 72), weight = 3, line = "It just stopped. Went bang, then stopped. Do you know anything about cars?", options = { "Let me take a look", "Help myself to the tools" } },
	{ id = "bet", name = "Fast Freddy", does = "Bets on anything", kind = "collector", color = rgb(238, 120, 104), weight = 2, line = "Nice car. Five hundred says you can't be at {place} in {seconds} seconds.", options = { "You're on", "Not today" } },
	{ id = "crate", name = "A dropped crate", does = "Fell off a truck", kind = "", color = rgb(92, 178, 214), weight = 3, line = "It's still sealed. There's a phone number on the side.", options = { "Keep it", "Phone the number" } },
} :: { Scene }

Roadside.Lift = {
	Pay = 0.84, -- a stud
	Near = 900,
	Far = 2800,
	-- who they turn out to be, and how likely
	Kinds = {
		{ id = "kind", weight = 5, scale = 1, line = "That's me. Here, for the gas. You're a good one." },
		{ id = "band", weight = 2, scale = 1.6, line = "We're on tonight. Tell them you're with the band. And take this." },
		{ id = "wanted", weight = 2, scale = 3, line = "Sorry about all that. Here. It isn't mine anyway." },
		{ id = "officer", weight = 1, scale = 0.6, line = "I'm off duty. So I didn't see anything. Drive safe." },
	},
}
Roadside.Breakdown = { Fixed = 1400, Tools = 1800, Heat = 18 }
Roadside.Crate = { Keep = 2600, Tracked = 0.3, Heat = 40, Reward = 1000 }
Roadside.Bet = { Stake = 500, Win = 2500, Speed = 74, Near = 1100, Far = 2600 }

-- One of `list` by weight; `roll` is from 0 to 1.
function Roadside.pick(list: { any }, roll: number): any
	local all = 0
	for _, one in list do
		all += one.weight
	end
	local left = roll * all
	for _, one in list do
		left -= one.weight
		if left <= 0 then
			return one
		end
	end
	return list[#list]
end

function Roadside.get(id: string): Scene?
	for _, scene in Roadside.List do
		if scene.id == id then
			return scene
		end
	end
	return nil
end

-- What a lift that long is worth.
function Roadside.fare(studs: number, scale: number): number
	return math.floor(studs * Roadside.Lift.Pay * scale / 50 + 0.5) * 50
end

function Roadside.betSeconds(studs: number): number
	return math.ceil(studs / Roadside.Bet.Speed / 5) * 5 + 5
end

return Roadside
