--!strict
-- The three NPC syndicates. Server-only (it lives in ServerScriptService): players learn each one's
-- traits by working for it, so only the name, color and home turf ever reach a client.
--
-- Traits, 0..1 unless noted:
--   honesty         how often they pay as promised (v0.2 M2: scam odds)
--   generosity      multiplier on the tier's payout range
--   vengefulness    how hard reputation drops when a job for them goes wrong
--   policePriority  multiplier on the tier's cargo risk (how much police notice the crate)
-- `rivals` are the syndicates it's at odds with: they like hearing it was skimmed (v0.4).
-- Each pickup point belongs to one syndicate, so where a job starts says who it's for.

export type Voice = {
	-- the contact's line when the player gets the answer right / wrong
	correct: { string },
	wrong: { string },
}

export type Syndicate = {
	id: string,
	name: string,
	color: Color3,
	home: string,
	pickups: { string },
	honesty: number,
	generosity: number,
	vengefulness: number,
	policePriority: number,
	rivals: { string },
	contactNames: { string },
	-- the contact's clothes
	jacket: Color3,
	voice: Voice,
}

local LIST: { Syndicate } = {
	{
		-- straight dealers from the docks: modest pay, easy cargo, forgiving. Where new drivers start.
		id = "saltline",
		name = "Saltline Crew",
		color = Color3.fromRGB(64, 170, 180),
		home = "Docks",
		pickups = { "Pier 4", "Cold Storage", "Freighter Buoy", "Golden Volt Casino", "Farm Stand" },
		honesty = 0.95,
		generosity = 0.85,
		vengefulness = 0.2,
		policePriority = 0.85,
		rivals = { "ridgeback" },
		contactNames = { "Gus", "Marina", "Old Pete", "Shelly" },
		jacket = Color3.fromRGB(40, 78, 96),
		voice = {
			correct = {
				"Good. Crate's loaded. Easy on the bumps.",
				"That's it. Off you go, and mind the tide.",
				"Right word. We'll call again if it goes smooth.",
			},
			wrong = {
				"Not quite. Think it over and try again.",
				"That's not what the harbor master said. Try again.",
			},
		},
	},
	{
		-- old money downtown: pays well, mostly keeps its word, never forgets a mess
		id = "marlow",
		name = "Marlow Family",
		color = Color3.fromRGB(176, 64, 78),
		home = "Downtown",
		pickups = { "Parking Lot B", "Rail Yard", "Airstrip Apron", "Westwind Apron", "Halcyon Gallery", "Pinehaven Parking" },
		honesty = 0.85,
		generosity = 1.15,
		vengefulness = 0.9,
		policePriority = 1,
		rivals = { "ridgeback" },
		contactNames = { "Vincent", "Nadia", "Sal", "Teresa" },
		jacket = Color3.fromRGB(70, 30, 38),
		voice = {
			correct = {
				"Correct. The family appreciates punctuality.",
				"Good. Don't disappoint Mr. Marlow.",
				"That's right. Drive careful, and drive quiet.",
			},
			wrong = {
				"Wrong. I'd think very carefully before the next one.",
				"No. Mr. Marlow doesn't like guessing games.",
			},
		},
	},
	{
		-- backwoods operators: big money, hot cargo, and their word isn't worth much
		id = "ridgeback",
		name = "Ridgeback Outfit",
		color = Color3.fromRGB(196, 140, 52),
		home = "Outskirts",
		pickups = { "Old Sawmill", "Pine Ridge Cabins", "Timber Cove Woodyard", "Mill Creek Landing", "Coast Overlook" },
		honesty = 0.65,
		generosity = 1.4,
		vengefulness = 0.5,
		policePriority = 1.3,
		rivals = { "marlow", "saltline" },
		contactNames = { "Dusty", "Jolene", "Cutter", "Boone" },
		jacket = Color3.fromRGB(86, 74, 44),
		voice = {
			correct = {
				"Yep. Load's in. Don't go stoppin' for nobody.",
				"That'll do. Floor it, city slicker.",
				"Alright then. Money's waitin' if you make it.",
			},
			wrong = {
				"Huh. That ain't it. You a cop?",
				"Nope. Try again before I get twitchy.",
			},
		},
	},
}

local byId: { [string]: Syndicate } = {}
local byPickup: { [string]: Syndicate } = {}
for _, s in LIST do
	byId[s.id] = s
	for _, pickup in s.pickups do
		byPickup[pickup] = s
	end
end

local Syndicates = {}

Syndicates.List = LIST

function Syndicates.get(id: string): Syndicate?
	return byId[id]
end

-- Who runs jobs out of a pickup point; nil for points no syndicate claims.
function Syndicates.forPickup(pickupName: string): Syndicate?
	return byPickup[pickupName]
end

-- The ones who are somebody (the tales': Jobs/Avatars), by the name they give.
Syndicates.Faces = {
	Marina = "marina", ["Old Pete"] = "pete", Vincent = "vincent", Nadia = "nadia", Sal = "sal",
	Jolene = "jolene", Cutter = "cutter", Boone = "boone",
} :: { [string]: string }

-- Who a syndicate could send to meet `player`: not Cutter till Boone's done looking for him (or ever, if
-- he's been sent away), nor Vincent once he's been caught.
function Syndicates.contactsFor(player: Player, syndicate: Syndicate): { string }
	local list = {}
	for _, name in syndicate.contactNames do
		if name == "Cutter" and player:GetAttribute("Ending_ridgeback") ~= "tell" then
			continue
		elseif name == "Jolene" and player:GetAttribute("Ending_ridgeback") == "keep" then
			continue
		elseif name == "Vincent" and player:GetAttribute("Ending_marlow") ~= nil then
			continue
		end
		table.insert(list, name)
	end
	return list
end

return Syndicates
