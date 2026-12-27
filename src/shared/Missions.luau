--!strict
-- The story (server: StoryService runs it; client: StoryController shows it): who's in it, where, and
-- what each mission asks for, step by step. Mags gives out the work, three others can be hired along the
-- way, somebody isn't what they seem, and The Rooks are behind most of it.
--
-- A mission is a list of steps, each needing nothing from the ones before it, so it can be put down and
-- picked up again at any of them. Pure, so ServerTests can check it. Kinds of step:
--   talk    have a word with `who` (at their own place, or at `at`); `choice` ends it with one
--   go      get to `at`
--   fetch   pick up `item` at each of `spots`, with `guards` of The Rooks at each
--   fight   see off `count` at `at`, `waves` times over; `boss` is one more, tougher
--   drive   take `car` from `at` to `to`; `seconds` to do it in, `heat` for the police to be after it
--   tail    follow a car from near `at` to `to`, not too close and not too far
--   stop    make a car from near `at` pull over before it gets to `to`: shoot it, spike it, box it in
--   watch   keep an eye on `at` for `seconds`, from no nearer than `near` and no further than `far`
--   lose    get away from the police, who start out this keen (`heat`)
-- and the tales' own (Server/Story/TaleSteps), whose places can be spots: "cottage:Shore" (Server/Tales):
--   scene   a cutscene (`scene`, Shared/Scenes), once they're at `at`; `choice` ends it with one
--   search  the things in `look`, each { at, action, name, hold?, say?, clue?, prop?, times?, keep? }; `need`
--           of them, or all; `ordered` for one after another
--   shadow  follow `who` on foot along `path`, { at, wait?, say? } each, unseen
--   sneak   from `at` to `to` past `posts`, { from, to? } each; `wear` to pass for somebody who works there
--   listen  stand near each of `hear`, { at, says }, till it's all been said
--   ride    take `rider` from `at` to `to`, who has `says` to say; `boat` for over the water
--   protect a truck from `at` to `to`, with `count` of The Rooks waiting at each of `ambush`
--   chase   a boat from `at` by way of `course`; keep close for `seconds`
--   race    a truck (`car`) of theirs from `at` to `to`, before `who` gets there at `pace`
--   lap     round the old speedway in their `car`, ahead of a ghost doing `pace`
--   puzzle  `puzzle` ("ledger" or "adding"), `rounds` of it
-- `set`: it happens in a memory (Server/Story/TaleSets). `people`: who's standing about, { who, at }.
-- `by`: a reply given earlier in the tale; what's in `variants` under what they said goes instead.
-- `lend`: a boat or car of theirs for it, { car, at, color?, must? }. `take`: what to grab off a boat once it's
-- stopped. `sweep`: searchlights over the water, round each of these. `clue`: found by doing it. `after`:
-- where a scene leaves them. `foes`: who to fight, if it isn't The Rooks. `clock`, `weather`: the time and
-- sky while it lasts; `dark`: with the harbor light out.
-- `at = "car"`: wherever the last car stopped. `call`: what someone says over the phone as it starts.

local Missions = {}

export type Line = { string }
export type Choice = { key: string, label: string, reply: string }
export type Step = {
	kind: "talk" | "go" | "fetch" | "fight" | "drive" | "tail" | "stop" | "watch" | "lose" | "scene" | "search" | "shadow" | "sneak" | "listen" | "ride" | "protect" | "chase" | "puzzle" | "race" | "lap",
	-- what to do, for the line at the top of the screen
	text: string,
	call: { string }?,
	at: string?,
	to: string?,
	who: string?,
	lines: { Line }?,
	choice: { Choice }?,
	item: string?,
	spots: { string }?,
	guards: number?,
	count: number?,
	waves: number?,
	boss: string?,
	car: string?,
	seconds: number?,
	heat: number?,
	near: number?,
	far: number?,
	-- who's there to be watched (Avatars kinds; The Rooks unless it says)
	cast: { string }?,
	-- the tales' own
	scene: string?,
	set: string?,
	people: { { string } }?,
	title: { number: string, name: string, line: string, color: Color3 }?,
	within: number?,
	name: string?,
	look: { any }?,
	ordered: boolean?,
	need: number?,
	path: { any }?,
	pace: number?,
	posts: { any }?,
	guard: string?,
	wear: string?,
	hear: { any }?,
	rider: string?,
	says: { { string } }?,
	gap: number?,
	boat: boolean?,
	ambush: { string }?,
	color: Color3?,
	course: { string }?,
	puzzle: string?,
	rounds: number?,
	-- what a reply's kept as (none: it's how the tale ends)
	said: string?,
	by: string?,
	variants: { [string]: { [string]: any } }?,
	-- fewer to fight for whoever made this choice
	easier: string?,
	lend: { car: string, at: string, color: Color3?, must: boolean? }?,
	take: { prop: string, name: string }?,
	sweep: { string }?,
	clue: string?,
	after: string?,
	foes: { kind: string, name: string }?,
	clock: number?,
	weather: string?,
	dark: boolean?,
	-- somebody who isn't at their usual place meanwhile (whoever's riding or standing about in it isn't either)
	away: string?,
	-- a memory's mill on fire (Server/Story/TaleSets)
	burning: boolean?,
	-- something changed for good by doing it: { name, value }, the player's attribute Tale_<name> (what
	-- changes: Server/Story/Aftermath)
	leaves: { string }?,
	-- who's thinned out each of `ambush`, if a tale ended the way that'd have them: { "<tale>=<ending>", who, what
	-- they say about it }
	helps: { { string } }?,
	-- there's no marker for it: only what they've been told, and `map`
	quiet: boolean?,
}
export type Mission = {
	id: string,
	name: string,
	about: string,
	who: string,
	rank: string,
	pay: number,
	rep: number,
	-- a hired hand who joins at the end, or whose own story this is (at `level`)
	joins: string?,
	hand: string?,
	level: number?,
	intro: { Line },
	steps: { Step },
	-- not part of the story: groundwork for something else (StoryService.special)
	side: boolean?,
	-- a chapter of a tale (Shared/Tales), which gives it its name
	tale: string?,
	chapter: number?,
	-- one somebody drew for you (client: UI/HandMap)
	map: any?,
	-- what the giver says once it's done
	outro: string,
}

local rgb = Color3.fromRGB

-- `place`: where they're always to be found. `does`: what they are, under their name.
Missions.People = {
	mags = { name = "Mags", does = "Fixer", color = rgb(238, 120, 104), place = "motel", idle = { "Busy day. Aren't they all.", "If I need you, you'll know.", "Sit down if you like. Don't touch the ledger." } },
	june = { name = "June", does = "Lookout", color = rgb(92, 178, 214), place = "outlook", idle = { "Two patrol cars and a goat. Quiet morning.", "I can see your house from here. Probably.", "Shh. I'm counting trucks." } },
	benny = { name = "Benny", does = "Mechanic", color = rgb(240, 176, 72), place = "garage", idle = { "Listen to that engine. No, listen.", "Everything's fixable. Except the coffee.", "Don't lean on that one. The door comes off." } },
	tino = { name = "Tino", does = "Driver", color = rgb(126, 196, 108), place = "pumps", idle = { "I'm never late. Everyone else is early.", "Speed limits are more of a suggestion box.", "She does a hundred and ten. Downhill. So I'm told." } },
	lou = { name = "Lou", does = "Old friend of Mags", color = rgb(178, 164, 142), place = "alley", idle = { "Me and Mags go way back.", "Nice night for a walk. Keep walking.", "You didn't see me. Ha. Kidding." } },
	marina = { name = "Marina", does = "Saltline Crew", color = rgb(72, 178, 196), place = "pier", idle = { "Tide's going out. It does that.", "If you see a red boat, you didn't.", "I'm not waiting for anything. I just like the view." } },
	pete = { name = "Old Pete", does = "Mends nets", color = rgb(150, 160, 170), place = "nets", idle = { "Every hole in this net's got a story. Most of them are 'rock'.", "Forty years I've sat here. The seagulls know my name.", "Mind that rope. It's older than you." } },
	voss = { name = "Harlan Voss", does = "Harbor master", color = rgb(110, 134, 180), place = nil :: string?, idle = {} :: { string } },
	danny = { name = "Danny", does = "Marina's brother", color = rgb(238, 190, 70), place = nil :: string?, idle = {} :: { string } },
	marinaYoung = { name = "Marina", does = "Lightkeeper", color = rgb(72, 178, 196), place = nil :: string?, idle = {} :: { string } },
	nadia = { name = "Nadia", does = "Marlow Family", color = rgb(196, 78, 96), place = "gallery", idle = { "Good afternoon. Is there something you need?", "I have nine minutes. You may have two of them.", "Please don't touch the art. It's drying." } },
	vincent = { name = "Vincent Crane", does = "Runs the family's books", color = rgb(150, 60, 74), place = nil :: string?, idle = {} :: { string } },
	marlowOld = { name = "Mr. Marlow", does = "Head of the family", color = rgb(120, 158, 116), place = nil :: string?, idle = {} :: { string } },
	rosa = { name = "Rosa Reyes", does = "Bookkeeper", color = rgb(226, 158, 106), place = nil :: string?, idle = {} :: { string } },
	rosaYoung = { name = "Mom", does = "Bookkeeper", color = rgb(226, 158, 106), place = nil :: string?, idle = {} :: { string } },
	nadiaYoung = { name = "Nadia", does = "Twelve", color = rgb(196, 78, 96), place = nil :: string?, idle = {} :: { string } },
	sal = { name = "Sal Dunne", does = "Used to do accounts", color = rgb(150, 150, 170), place = nil :: string?, idle = {} :: { string } },
	teddy = { name = "Theodore", does = "Driver", color = rgb(150, 150, 150), place = nil :: string?, idle = {} :: { string } },
	crispin = { name = "Mr. Crispin", does = "Sells art", color = rgb(178, 140, 200), place = nil :: string?, idle = {} :: { string } },
	judge = { name = "The judge", does = "Guest", color = rgb(130, 140, 170), place = nil :: string?, idle = {} :: { string } },
	guestA = { name = "A guest", does = "Guest", color = rgb(200, 170, 120), place = nil :: string?, idle = {} :: { string } },
	guestB = { name = "Another guest", does = "Guest", color = rgb(160, 180, 150), place = nil :: string?, idle = {} :: { string } },
	officer = { name = "Officer", does = "Police", color = rgb(96, 130, 190), place = nil :: string?, idle = {} :: { string } },
	boone = { name = "Boone", does = "Ridgeback", color = rgb(222, 146, 66), place = "cabinYard", idle = { "You ever try to pet a raccoon? Don't. I'm just saving you some time.", "I'm nearly sure that's not my best shirt.", "Mind the third step. Well, there isn't one. Mind where it was." } },
	jolene = { name = "Jolene", does = "Boone's sister", color = rgb(110, 142, 190), place = nil :: string?, idle = {} :: { string } },
	cutter = { name = "Cutter", does = "Boone's old partner", color = rgb(150, 160, 130), place = nil :: string?, idle = {} :: { string } },
	ada = { name = "Ada", does = "Boone's wife", color = rgb(244, 200, 92), place = nil :: string?, idle = {} :: { string } },
	gambler = { name = "Slim", does = "Races trucks", color = rgb(196, 150, 100), place = nil :: string?, idle = {} :: { string } },
	-- the legends'
	frankie = { name = "Frankie", does = "Tends bar at the Golden Volt", color = rgb(222, 176, 88), place = "frankieSpot", idle = { "Water's free. Ice is four dollars.", "I've heard every story there is. Some of them twice before lunch.", "House always wins. I just work here." } },
	ellis = { name = "Ellis", does = "Used to play cards", color = rgb(176, 120, 104), place = nil :: string?, idle = {} :: { string } },
	rae = { name = "Rae", does = "Fixes tractors", color = rgb(236, 146, 60), place = "raeSpot", idle = { "If it's got wheels, I can fix it. If it's got legs, I can try.", "That noise? That's normal. That other noise isn't.", "Corn's high this year." } },
	pell = { name = "Mr. Pell", does = "Sells honey cake", color = rgb(232, 184, 80), place = "pellSpot", idle = { "Was that a buzzing noise? Did you hear buzzing?", "Everybody loves the honey cake. Everybody. I can't look at it.", "Mind the step." } },
	-- Slackwater's (they do business too: SlackwaterService)
	hester = { name = "Hester Finch", does = "Last Chance Pawn", color = rgb(150, 176, 128), place = "pawnSpot", idle = { "Touch it, you've bought it." } },
	gil = { name = "Gil Moss", does = "The Drowned Anchor", color = rgb(110, 204, 178), place = "barSpot", idle = { "Mind the umbrellas." } },
	sabine = { name = "Sabine Cope", does = "Runs the Copperheads", color = rgb(214, 126, 78), place = nil :: string?, idle = {} :: { string } },
	keeper = { name = "The beekeeper", does = "Keeps bees", color = rgb(244, 204, 96), place = nil :: string?, idle = {} :: { string } },
	corvina = { name = "Corvina", does = "Boss of The Rooks", color = rgb(150, 112, 206), place = nil :: string?, idle = {} :: { string } },
}
Missions.Hands = { "june", "benny", "tino" }

-- where it all happens: clear ground, and what to call it
Missions.Places = {
	motel = { at = Vector3.new(110, 0.4, 262), name = "the Sunset Motel" },
	outlook = { at = Vector3.new(-3130, 0.3, 392), name = "the Highway Outlook" },
	garage = { at = Vector3.new(-2450.1, 1.2, -77.7), name = "the back-lot garage" },
	pumps = { at = Vector3.new(-334.2, 0.4, 212.4), name = "the gas station" },
	alley = { at = Vector3.new(-400, 1.2, 120), name = "the back alley" },
	parking = { at = Vector3.new(75.4, 1.4, -396.1), name = "Parking Lot B" },
	truckstop = { at = Vector3.new(1938.1, 0.3, -1074.2), name = "the North Truck Stop" },
	layby = { at = Vector3.new(1475.4, 0.3, -351.1), name = "the Harbor Road turnout" },
	coldstore = { at = Vector3.new(3088.7, 0.5, -855.9), name = "Cold Storage" },
	warehouse = { at = Vector3.new(2750, 0.5, -840), name = "Warehouse 9" },
	railyard = { at = Vector3.new(2188.7, 0.5, 124.1), name = "the Rail Yard" },
	container = { at = Vector3.new(3370, 1.2, 120), name = "the Container Yard" },
	sawmill = { at = Vector3.new(-2261.3, 0, -1585.9), name = "the Old Sawmill" },
	woodyard = { at = Vector3.new(-900, 0.2, -2345), name = "the Timber Cove woodyard" },
	ridge = { at = Vector3.new(463.1, 0.3, -1499.2), name = "the Ridge Road turnout" },
	barn = { at = Vector3.new(-900, 0, 1860), name = "the farmstead barn" },
	farmstand = { at = Vector3.new(234.4, 0.3, 1802.1), name = "the farm stand" },
	orchard = { at = Vector3.new(-1150, 0, 950), name = "the orchard" },
	rest = { at = Vector3.new(-1957.3, 0, 548.6), name = "the highway rest stop" },
	meadow = { at = Vector3.new(700, 0, 1250), name = "River Meadow" },
	overlook = { at = Vector3.new(-3451.5, 0.3, -147.4), name = "the Coast Overlook" },
	cabins = { at = Vector3.new(-2908.5, 0, -656.9), name = "the Pine Ridge cabins" },
	heights = { at = Vector3.new(-2361, 1.5, 1963), name = "Joule Heights" },
	casino = { at = Vector3.new(-3446, 0.4, 1540), name = "the Golden Volt" },
	airstrip = { at = Vector3.new(2100, 0.5, 1330), name = "the Old Airstrip" },
	-- Saltline's
	pier = { at = Vector3.new(3672, 1.2, -553), name = "Pier 4" },
	nets = { at = Vector3.new(3690, 1.2, -545), name = "Pier 4" },
	pierWater = { at = Vector3.new(3664, -8, -584), name = "Pier 4" },
	harborMouth = { at = Vector3.new(3900, -8, -700), name = "the harbor mouth" },
	bendRoad = { at = Vector3.new(3420, 0, -1262), name = "the Docks" },
	quayStep = { at = Vector3.new(3404, 1.2, -1230), name = "the quay" },
	quayEnd = { at = Vector3.new(3382, 1.2, -1190), name = "the quay" },
	coffee = { at = Vector3.new(3372, 1.2, -1146), name = "the coffee cart" },
	sweep1 = { at = Vector3.new(3788, -8, -760), name = "" },
	sweep2 = { at = Vector3.new(3788, -8, -440), name = "" },
	sweep3 = { at = Vector3.new(3788, -8, -130), name = "" },
	sweep4 = { at = Vector3.new(3660, -8, 170), name = "" },
	-- Marlow's
	gallery = { at = Vector3.new(-3342, 1.2, 1437), name = "the Halcyon Gallery" },
	lotKeys = { at = Vector3.new(62, 1.4, -396), name = "Parking Lot B" },
	lotShoes = { at = Vector3.new(88, 1.4, -385), name = "Parking Lot B" },
	lotLunch = { at = Vector3.new(75, 1.4, -410), name = "Parking Lot B" },
	-- Ridgeback's
	cabinYard = { at = Vector3.new(-3184, 0.2, -458), name = "Boone's cabin" },
	cabinRoad = { at = Vector3.new(-3100, 0.4, -412), name = "Boone's cabin" },
	trailA = { at = Vector3.new(430, 0, -1540), name = "the north woods" },
	trailB = { at = Vector3.new(340, 0, -1690), name = "the north woods" },
	trailC = { at = Vector3.new(230, 0, -1810), name = "the north woods" },
	woodyardSide = { at = Vector3.new(-880, 0.2, -2345), name = "the Timber Cove woodyard" },
	millRoad = { at = Vector3.new(-2330, 0.4, -352), name = "the Mill Road" },
	haulA = { at = Vector3.new(-3100, 0.4, 55), name = "" },
	haulB = { at = Vector3.new(-2998, 0.4, 364), name = "" },
	haulC = { at = Vector3.new(-2440, 0.4, 474), name = "" },
	signA = { at = Vector3.new(-2352, 0, -1684), name = "the hill" },
	signB = { at = Vector3.new(-2446, 0, -1578), name = "the hill" },
	signC = { at = Vector3.new(-2546, 0, -1518), name = "the hill" },
	-- the last of it
	boardA = { at = Vector3.new(-3138, 0.3, 392), name = "June's boards" },
	boardB = { at = Vector3.new(-3138, 0.3, 399.5), name = "June's boards" },
	boardC = { at = Vector3.new(-3138, 0.3, 384.5), name = "June's boards" },
	motelLot = { at = Vector3.new(130, 0.4, 235), name = "the Sunset Motel" },
	tableA = { at = Vector3.new(-300, 0.4, 420), name = "" },
	tableB = { at = Vector3.new(-799.6, 0.4, 444.6), name = "" },
	tableC = { at = Vector3.new(-1240, 0.4, 480), name = "" },
	-- the legends'
	frankieSpot = { at = Vector3.new(-3484, 1.2, 1552), name = "the Golden Volt" },
	chairSpot = { at = Vector3.new(-3496, 1.2, 1553), name = "the Golden Volt" },
	ellisSpot = { at = Vector3.new(-3496, 1.2, 1558.4), name = "the Golden Volt" },
	photoSun = { at = Vector3.new(-2184, 0, 849), name = "the desert" },
	photoRock = { at = Vector3.new(-1791, 0, 1650), name = "the desert" },
	photoCactus = { at = Vector3.new(-2673, 2, 1274), name = "the desert" },
	raeSpot = { at = Vector3.new(228, 0.3, 1796), name = "the farm stand" },
	pellSpot = { at = Vector3.new(-2450, 1.2, 74.5), name = "the Pine Diner" },
	jarA = { at = Vector3.new(-2250, 0.2, -146), name = "the hives" },
	jarB = { at = Vector3.new(-2229, 0.2, -108), name = "the hives" },
	-- Slackwater's. (`look`: which way whoever's there faces; the nearest road, if it doesn't say. Indoors,
	-- `at` is under the floor, so it's looked for from below the ceiling)
	pawnSpot = { at = Vector3.new(3371.4, -4, 1232), name = "Last Chance Pawn", look = Vector3.new(1, 0, 0) },
	ledgerSpot = { at = Vector3.new(3380, -4, 1230), name = "Last Chance Pawn", look = Vector3.new(1, 0, 0) },
	barSpot = { at = Vector3.new(3465, -4, 1247.2), name = "the Drowned Anchor", look = Vector3.new(0, 0, 1) },
	barFloor = { at = Vector3.new(3457, -4, 1262), name = "the Drowned Anchor", look = Vector3.new(0, 0, -1) },
	kettleSpot = { at = Vector3.new(3447.6, -4, 1259), name = "the Drowned Anchor", look = Vector3.new(1, 0, 0) },
	kettleA = { at = Vector3.new(3346, 1.2, 1262), name = "the alley" },
	kettleB = { at = Vector3.new(3512, 1.2, 1240), name = "behind the body shop" },
	kettleC = { at = Vector3.new(3508, 1.2, 1040), name = "the back yards" },
	kettleLot = { at = Vector3.new(3508, 1.2, 1052), name = "the back yards" },
	restBench = { at = Vector3.new(-1950, 0.4, 556), name = "the highway rest stop" },
}

Missions.List = {

	{
		id = "favor", name = "A Favor for Mags", about = "A box of hers got left somewhere it shouldn't have.",
		who = "mags", rank = "courier", pay = 7500, rep = 4,
		intro = {
			{ "So you're the new courier. You drive like you've got somewhere to be. I like that.", "Who's asking?" },
			{ "Mags. I find work for people, and people for work. I lost a strongbox over at Parking Lot B. Bring it back and don't look inside.", "" },
		},
		steps = {
			{ kind = "fetch", text = "Get Mags' strongbox", item = "strongbox", spots = { "parking" } },
			{ kind = "talk", text = "Take the box to Mags", who = "mags", lines = {
				{ "Still locked. Good. You'd be amazed how many people can't manage that.", "What's in it?" },
				{ "Forty years of birthday cards. What did you think it was?", "...Birthday cards." },
			} },
		},
		outro = "I've got more where that came from. Come and see me.",
	},
	{
		id = "van", name = "Somebody Else's Van", about = "The Rooks took a van off a friend of hers. Take it back.",
		who = "mags", rank = "courier", pay = 12500, rep = 5,
		intro = {
			{ "Heard of The Rooks? Purple jackets, no manners. They helped themselves to a friend's van.", "And you want it back." },
			{ "It's sitting at the North Truck Stop with a few of them round it. Ask nicely. Then don't.", "" },
		},
		steps = {
			{ kind = "fight", text = "See off The Rooks", at = "truckstop", count = 3 },
			{ kind = "drive", text = "Drive the van to the Harbor Road turnout", at = "truckstop", to = "layby", car = "Van", call = { "mags", "Keys are always in the visor. Nobody in this town has any imagination." } },
			{ kind = "talk", text = "Tell Mags it's done", who = "mags", lines = {
				{ "He cried when he saw it. Grown man. There were nine hundred lemons in the back.", "Why do The Rooks want lemons?" },
				{ "They don't. They want the road it was on. That's what worries me.", "Say when you need me." },
			} },
		},
		outro = "Corvina runs that lot. Remember the name.",
	},
	{
		id = "eyes", name = "Eyes Open", about = "June sees everything. She'd like you to see it too.",
		who = "june", rank = "courier", pay = 15000, rep = 6, joins = "june",
		intro = {
			{ "Don't wave. There's a man by the vending machine who's been buying the same soda for an hour.", "Mags sent me." },
			{ "I know. I watched you leave. The Rooks are loading something at Cold Storage. Get close enough to see, not so close they see you.", "" },
		},
		steps = {
			{ kind = "watch", text = "Watch Cold Storage from a distance", at = "coldstore", seconds = 35, near = 45, far = 150, call = { "june", "Anything past fifty feet and you're scenery. Be scenery." } },
			{ kind = "lose", text = "Lose the police", heat = 60, call = { "june", "Bad news. Somebody phoned you in. Go, go, go!" } },
			{ kind = "talk", text = "Tell June what you saw", who = "june", lines = {
				{ "Crates with no labels, and a phone call to the police the second you got there.", "They knew I was coming." },
				{ "Somebody did. I'll come and work with you. It's a better view.", "Glad to have you." },
			} },
		},
		outro = "Pick me in the Crew app and I'll watch your back.",
	},
	{
		id = "leak", name = "Slow Leak", about = "Benny can fix anything, if somebody gets his parts back.",
		who = "benny", rank = "runner", pay = 20000, rep = 6, joins = "benny",
		intro = {
			{ "You're the one with the car that sounds like a kettle.", "It does not." },
			{ "It does. I'd sort it, but The Rooks cleaned out my deliveries. Three crates. The yard, the turnout, the trains. Fetch them and I'll owe you.", "" },
		},
		steps = {
			{ kind = "fetch", text = "Find Benny's parts", item = "parts", spots = { "railyard", "container", "layby" }, guards = 2 },
			{ kind = "talk", text = "Take the parts to Benny", who = "benny", lines = {
				{ "Look at that. All there. Even the good gasket.", "There's a good gasket?" },
				{ "There's only one good gasket. I'm coming with you. That kettle's keeping me up at night.", "Deal." },
			} },
		},
		outro = "I'll have you running like new. Newer.",
	},
	{
		id = "tail", name = "Tail Lights", about = "Follow a Rook home and see who they answer to.",
		who = "june", rank = "runner", pay = 25000, rep = 7,
		intro = {
			{ "Same grey sedan leaves the truck stop every day. Never carries a thing.", "So what's it for?" },
			{ "Messages. Follow it. Hang back, but don't lose the lights.", "" },
		},
		steps = {
			{ kind = "tail", text = "Follow the grey sedan", at = "truckstop", to = "sawmill", car = "Sedan" },
			{ kind = "watch", text = "See who they're meeting", at = "sawmill", seconds = 22, near = 40, far = 140, cast = { "marlow", "lou" } },
			{ kind = "talk", text = "Tell Mags", who = "mags", lines = {
				{ "A man in a brown coat, you say. Talks with his hands.", "You know him?" },
				{ "...No. Could be anyone. Leave it with me.", "If you say so." },
			} },
		},
		outro = "She knows. Did you see her face?",
	},
	{
		id = "loud", name = "Loud Neighbors", about = "The Rooks want the Ridge Road. Mags says no.",
		who = "mags", rank = "runner", pay = 30000, rep = 8,
		intro = {
			{ "They're setting up a toll at the Ridge Road turnout. A toll. On my road.", "It's a public road." },
			{ "It's a public road I'm fond of. There'll be more than one carload. Take a friend if you have one.", "" },
		},
		steps = {
			{ kind = "fight", text = "Hold the turnout", at = "ridge", count = 3, waves = 3 },
			{ kind = "fetch", text = "Take their toll money", item = "case", spots = { "ridge" } },
			{ kind = "talk", text = "Take it to Mags", who = "mags", lines = {
				{ "Four hundred in quarters. I'll be doing laundry until I'm ninety.", "They'll be back." },
				{ "Then we'd better have somebody who can drive. Go and see Tino at the gas station.", "On my way." },
			} },
		},
		outro = "Tino. Gas station. Bring snacks.",
	},
	{
		id = "getaway", name = "The Getaway", about = "Tino wants to see you drive before he'll drive for you.",
		who = "tino", rank = "runner", pay = 40000, rep = 8, joins = "tino",
		intro = {
			{ "Mags says you're good. Mags says that about toast.", "Try me." },
			{ "My car's at the rest stop. The police would like a word with it. Get it to the Coast Overlook, and get there alone.", "" },
		},
		steps = {
			{ kind = "drive", text = "Get Tino's car to the Coast Overlook", at = "rest", to = "overlook", car = "Kestrel", heat = 75, call = { "tino", "Second gear sticks. Third gear's a rumor." } },
			{ kind = "lose", text = "Make sure nobody's behind you", heat = 0 },
			{ kind = "talk", text = "Get back to Tino", who = "tino", lines = {
				{ "Not a mark on her. All right. You're better than toast.", "High praise." },
				{ "Call me when you want a car brought round. I'm never late.", "I'll hold you to that." },
			} },
		},
		outro = "Wherever you are, I'm two minutes out.",
	},
	{
		id = "nobody", name = "Nobody Knew", about = "A quiet pickup, that only four people were told about.",
		who = "mags", rank = "runner", pay = 45000, rep = 9,
		intro = {
			{ "Something small, at the farmstead barn. I've told you, June, Benny and Lou. Nobody else.", "Who's Lou?" },
			{ "My oldest friend. We started this together. In and out, now.", "" },
		},
		steps = {
			{ kind = "go", text = "Go to the farmstead barn", at = "barn" },
			{ kind = "fight", text = "It's a trap! Fight your way out", at = "barn", count = 4, call = { "june", "There's nothing there but Rooks. They were waiting for you!" } },
			{ kind = "fetch", text = "Take the phone one of them dropped", item = "phone", spots = { "barn" } },
			{ kind = "talk", text = "Show Benny the phone", who = "benny", lines = {
				{ "Give it here. Hmm. One number in it, forty calls, and no name.", "Whose is it?" },
				{ "It's a pay phone. In an alley, behind the bank. Who hangs around in an alley?", "I've got an idea." },
			} },
		},
		outro = "I didn't tell a soul. And June only talks to birds.",
	},
	{
		id = "ledger", name = "The Ledger", about = "If The Rooks are paying somebody, it's written down.",
		who = "june", rank = "hauler", pay = 50000, rep = 10,
		intro = {
			{ "Corvina writes everything down. Purple book. It lives in Warehouse 9.", "With guards." },
			{ "With guards. Be quick. She counts them every hour. The guards, not the pages.", "" },
		},
		steps = {
			{ kind = "fetch", text = "Get Corvina's ledger", item = "ledger", spots = { "warehouse" }, guards = 5 },
			{ kind = "lose", text = "Lose the police", heat = 80, call = { "june", "Alarm! That's half the precinct. Go!" } },
			{ kind = "scene", text = "Read it with Mags", who = "mags", at = "motel", scene = "magsLedger", within = 16 },
		},
		outro = "Not a word to him. Not yet.",
	},
	{
		id = "friends", name = "Old Friends", about = "Follow Lou, and hope you're wrong.",
		who = "tino", rank = "hauler", pay = 60000, rep = 10,
		intro = {
			{ "Lou's car's out front of the truck stop. He never goes that far. He gets carsick.", "Then let's see where he's going." },
			{ "Stay well back. He taught me to drive. He'll know a tail.", "" },
		},
		steps = {
			{ kind = "tail", text = "Follow Lou", at = "truckstop", to = "airstrip", car = "Sedan" },
			{ kind = "watch", text = "Watch the meeting at the airstrip", at = "airstrip", seconds = 25, near = 35, far = 160, cast = { "corvina", "lou" }, call = { "tino", "That's her. That's Corvina. And he's shaking her hand." } },
			{ kind = "scene", text = "Tell Mags", who = "mags", at = "motel", scene = "magsFriends", within = 16 },
		},
		outro = "Forty years. You think you know a person.",
	},
	{
		id = "face", name = "Say It to My Face", about = "Lou's leaving town. Catch him before he does.",
		who = "mags", rank = "hauler", pay = 60000, rep = 12,
		intro = {
			{ "He's packed the car. June has him near the turnout, heading for the sawmill road.", "What do you want me to do?" },
			{ "Stop him. Hear him out. Then it's up to you. I mean that.", "" },
		},
		steps = {
			{ kind = "stop", text = "Shoot Lou's car until it breaks down, or box it in", at = "layby", to = "sawmill", car = "Sedan", call = { "june", "Brown sedan, one suitcase on the roof. Box him in or stop his engine. Don't let him reach the sawmill." } },
			{ kind = "talk", text = "Hear Lou out", who = "lou", at = "car", lines = {
				{ "All right! All right. I'm too old to run and this car's too old to try.", "Why, Lou?" },
				{ "I owed Corvina money. Then I owed her favors. You know how it goes. It never stops at one.", "Mags trusted you." },
				{ "I know. Whatever you do, tell her I kept the cake topper. ...So. What now?", "" },
			}, choice = {
				{ key = "go", label = "Get out of here, Lou.", reply = "You won't regret it. Her guards at the airstrip? They still think I'm on their side. I'll thin them out for you." },
				{ key = "hand", label = "You're going back to Mags.", reply = "Fair. That's fair. Better her than them. There's cash in the suitcase. Take it, it was never mine." },
			} },
		},
		outro = "It's done, then. Thank you. Get some rest. Tomorrow's Corvina.",
	},
	{
		id = "rooks", name = "Rook Takes Nothing", about = "Corvina's at the Old Airstrip with a bag and a plane.",
		who = "mags", rank = "captain", pay = 125000, rep = 20,
		intro = {
			{ "She's lost her road, her book and her man on the inside. She'll fly out tonight and start again somewhere else.", "Not if we get there first." },
			{ "June's on the roof, Benny's under a truck and Tino's got the engine running. Go and finish it.", "" },
		},
		steps = {
			{ kind = "go", text = "Get to the Old Airstrip", at = "airstrip", call = { "june", "I count a lot of purple. She's in the middle of it." } },
			{ kind = "fight", text = "Get through Corvina's guards", at = "airstrip", count = 4, waves = 2, easier = "go" },
			{ kind = "fight", text = "Take down Corvina", at = "airstrip", count = 2, boss = "corvina", call = { "corvina", "Do you know how long it took me to build this? Do you know what purple dye costs?" } },
			{ kind = "fetch", text = "Take her case", item = "case", spots = { "airstrip" } },
			{ kind = "talk", text = "Go home to Mags", who = "mags", lines = {
				{ "Look at you. Not a new courier any more, are you?", "What happens to The Rooks?" },
				{ "Oh, there'll always be Rooks. But they'll take the long way round from now on.", "And us?" },
				{ "Us? We've got work in the morning. Sit down. There's cake.", "Cake sounds good." },
			} },
		},
		outro = "Any time you want feeding, you know where I am.",
	},

	-- the hands' own stories, once they've been along for a while
	{
		id = "june2", name = "The Long Look", about = "There's something June's been watching for years.",
		who = "june", hand = "june", level = 3, rank = "courier", pay = 40000, rep = 8,
		intro = {
			{ "I didn't always do this. I took photographs. One of them got my brother out of trouble, and me into it.", "What happened?" },
			{ "The casino has the only print. I'd like it back. Watch the doors first. I'll tell you when.", "" },
		},
		steps = {
			{ kind = "watch", text = "Watch the Golden Volt", at = "casino", seconds = 40, near = 35, far = 140 },
			{ kind = "fetch", text = "Collect June's photograph", item = "photo", spots = { "casino" }, call = { "june", "Now. Side of the building, by the wall. You've got it to yourself." } },
			{ kind = "talk", text = "Take it to June", who = "june", lines = {
				{ "There he is. Look at that awful haircut.", "He looks happy." },
				{ "He is. He sells boats now. Thank you. I mean it.", "Any time, June." },
			} },
		},
		outro = "I'll hang it where I can see it. Which is everywhere.",
	},
	{
		id = "benny2", name = "Barn Find", about = "Benny's father built one car. Benny's been looking for it ever since.",
		who = "benny", hand = "benny", level = 3, rank = "courier", pay = 40000, rep = 8,
		intro = {
			{ "My dad built a car, start to finish. Sold it the week I was born, to pay for me.", "And you want it back." },
			{ "I've found it. In bits. Three bits. The Rooks have two of them and don't know what they've got.", "" },
		},
		steps = {
			{ kind = "fetch", text = "Find the parts of the old car", item = "parts", spots = { "orchard", "meadow", "woodyard" }, guards = 2 },
			{ kind = "talk", text = "Take them to Benny", who = "benny", lines = {
				{ "That's his weld. See that? He always went twice round.", "Will it run?" },
				{ "Give me a year and it'll sing. Give me two and it won't smell of goat.", "I'll come to the first drive." },
			} },
		},
		outro = "Front seat's yours. Once there's a front seat.",
	},
	{
		id = "tino2", name = "One Last Lap", about = "Tino never finished one race. He'd like to.",
		who = "tino", hand = "tino", level = 3, rank = "courier", pay = 40000, rep = 8,
		intro = {
			{ "Nine years ago I was winning the coast race. I pulled over to help somebody change a tire.", "You were winning?" },
			{ "By a mile. Never went back. Farm stand to Joule Heights. I kept the car. I'd like to know if I'd have made it.", "" },
		},
		steps = {
			{ kind = "drive", text = "Finish Tino's race", at = "farmstand", to = "heights", car = "Kestrel", seconds = 110, call = { "tino", "Clock starts when you do. Mind the corner by the orchard." } },
			{ kind = "talk", text = "Tell Tino", who = "tino", lines = {
				{ "You beat it. You beat my time.", "It was your car." },
				{ "Ha! It was, wasn't it? You know, I'd still have stopped for that tire.", "I know you would." },
			} },
		},
		outro = "Now I can finally throw out that stopwatch.",
	},
} :: { Mission }

---------------------------------------------------------------------------------------------------
-- Hired hands
---------------------------------------------------------------------------------------------------

-- Finished jobs with them along before each level.
Missions.Levels = { 0, 4, 12, 25, 45 }
export type Hand = { jobs: number, usedAt: number }

-- `call`: what the button says. By level: how long they need between calls, and how much of it they do.
Missions.Jobs = {
	june = {
		call = "Cover me", about = "The police lose interest in you much faster for a while.",
		rest = { 300, 270, 240, 210, 180 }, seconds = { 20, 25, 30, 35, 45 }, times = { 2, 2.3, 2.6, 3, 3.5 },
	},
	benny = {
		call = "Patch me up", about = "New tires if they're flat, and some gas in the tank. Be in your car, or next to it.",
		rest = { 360, 320, 280, 230, 180 }, fuel = { 25, 40, 55, 75, 100 },
	},
	tino = {
		call = "Bring my car", about = "Drives your car to the road nearest you. The better Tino knows you, the quicker.",
		rest = { 240, 210, 180, 150, 90 }, speed = { 52, 60, 68, 76, 88 },
	},
}

-- Groundwork for the vault under the Golden Volt (Shared/Casino).
Missions.Side = {
	-- the old speedway, once it's open again: against whoever's best it is, theirs or Dale's
	{
		id = "speedwayLap", side = true, name = "Prairie Speedway", about = "One lap, against your own best.",
		who = "rae", rank = "courier", pay = 0, rep = 0, intro = {},
		steps = { { kind = "lap", text = "Beat your best lap", at = "speedway:Gate1", car = "Kestrel", pace = 46, color = rgb(236, 146, 60) } },
		outro = "Not bad! Dale wants to know if you'd like to be shouted at about your cornering.",
	},
	{
		id = "casinoCase", side = true, name = "Look It Over", about = "See how the Golden Volt changes its guards.",
		who = "mags", rank = "captain", pay = 5000, rep = 3, intro = {},
		steps = {
			{ kind = "watch", text = "Watch the Golden Volt from a distance", at = "casino", seconds = 30, near = 26, far = 120, call = { "mags", "Find a bench. Look bored. Count how many go in with keys." } },
		},
		outro = "Two on the floor, two below, and nobody looks up. Good.",
	},
	{
		id = "casinoUniforms", side = true, name = "Dry Cleaning", about = "The Golden Volt sends its uniforms out to be cleaned.",
		who = "mags", rank = "captain", pay = 7500, rep = 3, intro = {},
		steps = {
			{ kind = "drive", text = "Bring the laundry van to the back-lot garage", at = "rest", to = "garage", car = "Van", call = { "mags", "The laundry van stops at the highway rest stop. Every day. The driver likes the pie." } },
		},
		outro = "Pressed and folded. You'll look like you belong there.",
	},
	{
		id = "casinoKeycard", side = true, name = "Pit Boss", about = "The floor manager never goes anywhere without his keycard.",
		who = "mags", rank = "captain", pay = 10000, rep = 4, intro = {},
		steps = {
			{ kind = "stop", text = "Shoot the manager's car until it stops, or box it in", at = "casino", to = "motel", car = "Sedan", call = { "mags", "He's leaving now, and he drives like he owns the road. Have a word." } },
			{ kind = "lose", text = "Lose the police", heat = 55 },
		},
		outro = "He's telling everyone he left it in his other jacket.",
	},
	{
		id = "casinoDrill", side = true, name = "Heavy Machinery", about = "The Rooks have a drill that goes through anything.",
		who = "mags", rank = "captain", pay = 10000, rep = 4, intro = {},
		steps = {
			{ kind = "fetch", text = "Take the drill off The Rooks", item = "drill", spots = { "container" }, guards = 4, call = { "mags", "It's at the Container Yard. They're not using it for anything clever. We will." } },
		},
		outro = "Keep it dry. And away from Benny.",
	},
} :: { Mission }

-- What they tell you as you get to know them (levels 2 to 5).
Missions.Chats = {
	june = { "I've got nine pairs of binoculars. I only need the one. It's a comfort thing.", "Come and see me when you have a minute. There's something I'd like to ask.", "I sleep fine these days. You're easy to keep an eye on.", "If you ever leave, I'll see it coming. Don't leave." },
	benny = { "I named the wrench. Don't tell the other wrenches.", "Drop by the garage sometime. I've got a story, and it has a car in it.", "Your brakes used to scare me. Now it's just your driving.", "My dad would've liked you. He'd have charged you, mind." },
	tino = { "I once drove an hour to return a pen.", "Come by the pumps some time. There's a race I never told you about.", "I've stopped keeping score. I'm winning, though.", "There's nobody I'd rather be two minutes away from." },
} :: { [string]: { string } }

function Missions.level(jobs: number): number
	local level = 1
	for i, need in Missions.Levels do
		if jobs >= need then
			level = i
		end
	end
	return level
end

---------------------------------------------------------------------------------------------------
-- Where a player is with it
---------------------------------------------------------------------------------------------------

export type State = {
	-- how many of the main missions are done, and which of the hands' own
	done: number,
	extra: { [string]: boolean },
	-- the one they're on, and which step ("" for none)
	mission: string,
	step: number,
	-- every one that's been put down partway, and at which step
	holds: { [string]: number },
	-- what they told Lou
	choice: string,
	hands: { [string]: Hand },
	along: string,
	-- which ducks they've found (Shared/Ducks), by number as text
	ducks: { [string]: boolean },
}

function Missions.new(): State
	return { done = 0, extra = {}, mission = "", step = 0, holds = {}, choice = "", hands = {}, along = "", ducks = {} }
end

local byId: { [string]: Mission } = {}
local main: { Mission } = {}
for _, mission in Missions.List do
	byId[mission.id] = mission
	if not mission.hand then
		table.insert(main, mission)
	end
end
Missions.Main = main
for _, mission in Missions.Side do
	byId[mission.id] = mission
end

function Missions.get(id: unknown): Mission?
	return if typeof(id) == "string" then byId[id] else nil
end

-- Another mission, from somewhere else (Shared/Tales).
function Missions.register(mission: Mission)
	byId[mission.id] = mission
end

-- The next main mission, whatever their rank.
function Missions.nextMain(state: State): Mission?
	return main[state.done + 1]
end

-- What could be started now. `rankIndex`: the player's, and `indexOf` gives a rank's.
function Missions.open(state: State, rankIndex: number, indexOf: (string) -> number): { Mission }
	local list = {}
	local following = Missions.nextMain(state)
	if following and rankIndex >= indexOf(following.rank) then
		table.insert(list, following)
	end
	for _, mission in Missions.List do
		local hand = mission.hand and state.hands[mission.hand]
		if hand and not state.extra[mission.id] and Missions.level(hand.jobs) >= (mission.level or 1) then
			table.insert(list, mission)
		end
	end
	return list
end

-- How many to fight, for what they told Lou.
function Missions.count(step: Step, choice: string): number
	return math.max(1, (step.count or 0) - (if step.easier and step.easier == choice then 2 else 0))
end

-- Following a car: how suspicious they are and how lost you are after `dt` more at `gap` (0 to 1 each).
Missions.Tail = { Close = 30, Far = 230, CloseSeconds = 4, FarSeconds = 10 }
function Missions.tail(suspicion: number, lost: number, gap: number, dt: number): (number, number)
	local T = Missions.Tail
	suspicion += if gap < T.Close then dt / T.CloseSeconds else -dt / 8
	lost += if gap > T.Far then dt / T.FarSeconds else -dt / 4
	return math.clamp(suspicion, 0, 1), math.clamp(lost, 0, 1)
end

return Missions
