--!strict
-- The tales: one story for each of the syndicates, told in seven chapters, and what comes after. This is
-- their outline (names, clues, what's happened so far) and the rules for when a chapter opens. Each
-- tale's own steps and words are missions, in a module of its own under here; StoryService runs them
-- like Mags' (Shared/Missions). The Tales app and the corkboard show what's here.
--
-- Pure, so ServerTests can check it.

local Missions = require(script.Parent.Missions)

local Tales = {}

export type Clue = {
	id: string,
	name: string,
	text: string,
	-- the model on the corkboard (ReplicatedStorage.TaleProps)
	prop: string,
	-- the clues a string's drawn to
	links: { string }?,
}
export type Chapter = {
	name: string,
	-- under its name on the title card
	line: string,
	-- the story so far, once it's done
	recap: string,
	clue: Clue?,
}
export type Tale = {
	id: string,
	-- one of the city's: there for anybody who asks, and not in the app till they have
	legend: boolean?,
	name: string,
	-- who gives it out (Missions.People)
	lead: string,
	-- whose reputation opens it, and what they're called ("" for one that opens some other way)
	syndicate: string,
	crew: string,
	color: Color3,
	-- on the map and over their heads
	glyph: string,
	about: string,
	-- what they say when they ring about the first chapter, and about the ones after
	call: string,
	again: string,
	chapters: { Chapter },
	-- what each ending's called, by its choice
	endings: { [string]: string },
}
-- `open`: the furthest chapter their reputation has ever opened. `called`: the last one they were rung about.
export type Progress = {
	done: number,
	open: number,
	called: number,
	clues: { [string]: boolean },
	-- replies given on the way, by key, and how it ended
	said: { [string]: string },
	choice: string,
	-- jobs done for its syndicate since it ended
	jobs: number?,
	-- their quickest lap (the speedway's)
	best: number?,
}
export type State = {
	-- the tale they're following ("mags", a tale's id, or "")
	track: string,
	-- how many of Mags' missions she's rung about
	called: number,
	list: { [string]: Progress },
	-- scenes they've watched, by id
	seen: { [string]: boolean },
	-- the tale whose clothes they're wearing ("": their own)
	wear: string,
}

local rgb = Color3.fromRGB

-- What each chapter needs with that syndicate, and what finishing one gives.
Tales.Needs = { 5, 12, 20, 30, 42, 55, 70 }
Tales.Gives = 5

Tales.List = {
	{
		id = "saltline", name = "Leave the Light On", lead = "marina", syndicate = "saltline", crew = "Saltline Crew",
		color = rgb(72, 178, 196), glyph = "⚓",
		about = "Marina Halden says the harbor master owes her money.",
		call = "It's Marina, at Pier 4. You've been carrying for us, and you haven't sunk anything. Come and see me. It's about a debt.",
		again = "It's Marina. Voss is up to something. Come by the pier when you can.",
		chapters = {
			{
				name = "Small Debts", line = "A debt is a debt.",
				recap = "You took Voss's cash box off his own collection boat. Marina tipped the money into the sea.",
				clue = { id = "table", name = "An old tide table", text = "Wrapped around the money. One night is circled, twelve years ago.", prop = "TideTable", links = { "log" } },
			},
			{
				name = "Know the Tide", line = "Two sugars. Seven stirs.",
				recap = "You followed Voss through his morning and took his boat key. Marina knew every step before he took it.",
				clue = { id = "photo", name = "A cut photograph", text = "On Voss's office wall: a crew on a dock. One face has been cut out.", prop = "CutPhoto", links = { "nameplate" } },
			},
			{
				name = "Fresh Paint", line = "Red over something older.",
				recap = "Under the red paint, Voss's boat was the Marigold: the Haldens' own, never found, they'd said.",
				clue = { id = "nameplate", name = "The Marigold's nameplate", text = "He painted over it. He didn't take it off.", prop = "Nameplate", links = { "log" } },
			},
			{
				name = "His Side", line = "He pours two coffees.",
				recap = "Voss found the Marigold drifting, with nobody aboard, and told no one. Then he said: ask her where she was.",
				clue = { id = "log", name = "The harbor log", text = "Every night for thirty years, in ink. One page is torn out.", prop = "HarborLogOpen", links = { "envelope" } },
			},
			{
				name = "The Storm", line = "Twelve years ago.",
				recap = "Marina was seventeen, and minding the harbor light. Voss gave her fifty dollars to go home.",
				clue = { id = "envelope", name = "An envelope", text = "Fifty dollars, in tens. Her name on the front, spelled wrong.", prop = "Envelope", links = { "radio" } },
			},
			{
				name = "Fifty Dollars", line = "What it bought.",
				recap = "She spent the money on a radio, so she'd hear if they found Danny. She's never told anybody.",
				clue = { id = "radio", name = "The radio", text = "Still in its box, twelve years on. She never could switch it on.", prop = "RadioBox", links = { "table" } },
			},
			{ name = "Dark Water", line = "Somebody has to decide about the light.", recap = "Voss ran, and his engine died off the Skerry, in the dark." },
		},
		endings = { dark = "You left it dark.", light = "You turned on the light." },
		wear = { name = "Marina's raincoat", pieces = { "Raincoat" } }, keepsake = "BrassLamp",
	},
	{
		id = "marlow", name = "Nine Years of Coffee", lead = "nadia", syndicate = "marlow", crew = "Marlow Family",
		color = rgb(196, 78, 96), glyph = "◆",
		about = "Nadia Reyes would like Vincent Crane's day to go badly. She calls it housekeeping.",
		call = "Good afternoon. This is Nadia Reyes, for the Marlow family. You come recommended. I'm at the Halcyon Gallery. It's a small matter. Housekeeping.",
		again = "Nadia Reyes. There's another small matter, whenever it suits you.",
		chapters = {
			{
				name = "Housekeeping", line = "A small matter.",
				recap = "You gave Vincent's driver the worst day of his life, and he quit. Nadia poured the coffee.",
				clue = { id = "name", name = "The driver's old name", text = "She called him Teddy. He hasn't gone by that in fifteen years.", prop = "CarKeys", links = { "list" } },
			},
			{
				name = "A Good Suit", line = "Nobody looks at the waiter.",
				recap = "A judge opened Vincent's envelope and found a dry-cleaning bill. Nadia crossed a name off a list.",
				clue = { id = "list", name = "The list", text = "Folded and yellowed. It's far older than her job here.", prop = "RosaList", links = { "hand" } },
			},
			{
				name = "The List", line = "Two more names.",
				recap = "One of them paid. The other, Sal, said sorry before you'd said a word. \"She never told on me.\"",
				clue = { id = "hand", name = "The handwriting", text = "It slopes to the left. Nadia's doesn't.", prop = "RosaList", links = { "slips" } },
			},
			{
				name = "Visiting Hours", line = "She buys flowers first.",
				recap = "Nadia drives to Ironhold every month and never goes in. Her mother's in there. \"Is she eating?\"",
				clue = { id = "slips", name = "Visitor slips", text = "One a month for nine years. Every one signed out, and never in.", prop = "VisitorSlips", links = { "forty" } },
			},
			{
				name = "The Bookkeeper", line = "Fifteen years ago.",
				recap = "Two officers took Rosa away. Vincent patted Nadia's head and said he'd look after everything.",
				clue = { id = "forty", name = "Page forty", text = "Two words Rosa made her learn by heart before they took her.", prop = "Ledger", links = { "bird" } },
			},
			{
				name = "Page Forty", line = "She knows every lock.",
				recap = "The page that put Rosa away was forged. The real one's in Vincent's hand.",
				clue = { id = "bird", name = "The forger's mark", text = "A tiny bird in the corner, where nobody would look.", prop = "PageForty", links = { "name" } },
			},
			{ name = "The Old Man Knows", line = "Dinner is at eight.", recap = "Mr. Marlow had known who Nadia was since her first day." },
		},
		endings = { frame = "You framed him.", confess = "You made him confess." },
		wear = { name = "Nadia's suit", pieces = { "NadiaSuit" } }, keepsake = "LedgerDesk",
	},
	{
		id = "ridgeback", name = "What Cutter Did", lead = "boone", syndicate = "ridgeback", crew = "Ridgeback",
		color = rgb(222, 146, 66), glyph = "▲",
		about = "Boone Tully says Cutter Briggs stole his dog.",
		call = "Hey! Boone Tully. You drive good and you don't complain, so you're already my favorite. Come up to the cabin at Pine Ridge. Fella stole my dog.",
		again = "It's Boone! I've got a lead on Cutter. Come on up. There's pie. There might be pie.",
		chapters = {
			{
				name = "He Stole My Dog", line = "Every word of it true, he says.",
				recap = "You wrecked Cutter's camp and drove off in his truck. Boone couldn't remember the dog's name.",
				clue = { id = "dog", name = "No dog", text = "No bowl. No leash. No hair. There was never a dog.", prop = "TrailSign", links = { "wedding" } },
			},
			{
				name = "Cards, Then", line = "It was never about a dog.",
				recap = "Now it was a card game. His sister Jolene offered to pay you to be bad at this.",
				clue = { id = "wedding", name = "A wedding photo", text = "In Boone's cabin, turned to face the wall.", prop = "WeddingPhoto", links = { "cup" } },
			},
			{
				name = "Two Coffees", line = "One of them goes cold.",
				recap = "Boone sets out two cups every morning. Neither of you mentioned it.",
				clue = { id = "cup", name = "The second cup", text = "Full, cold, and on the porch rail. It says ADA.", prop = "AdaMug", links = { "hands" } },
			},
			{
				name = "Cutter's Hands", line = "He's not hiding from anybody.",
				recap = "Cutter held out his wrists. He's looked at the burned mill every day for six years.",
				clue = { id = "hands", name = "Cutter's gloves", text = "He wears them in summer. His hands are burned, both sides.", prop = "Glove", links = { "sleeves" } },
			},
			{
				name = "The Mill", line = "Six years ago.",
				recap = "The mill burned with Ada inside. The doors wouldn't open, and somebody dragged Boone away.",
				clue = { id = "sleeves", name = "Sleeves on fire", text = "Whoever pulled Boone out was burning too.", prop = "BrassLamp", links = { "tag" } },
			},
			{
				name = "What Jolene Hid", line = "Follow it back to where it starts.",
				recap = "It started in the generator Boone had promised to fix. Jolene read the report first, and burned it.",
				clue = { id = "tag", name = "The generator's tag", text = "FIX TOMORROW. It's Boone's writing.", prop = "GeneratorTag", links = { "dog" } },
			},
			{ name = "The Sawmill", line = "One wall left.", recap = "Boone had his truck chained to the last wall, and Cutter under it, not running." },
		},
		endings = { tell = "You gave him the tag.", keep = "You kept it in your pocket." },
		wear = { name = "Boone's plaid", pieces = { "PlaidShirt" } }, keepsake = "AdaMug",
	},
	{
		id = "cards", name = "Birthday Cards", lead = "mags", syndicate = "", crew = "",
		color = rgb(238, 120, 104), glyph = "✉",
		about = "Three people were ruined by three introductions. Somebody made them.",
		call = "It's June. I don't want to say this over the phone. Look at your corkboard. All three of them. Look at the phone number.",
		again = "It's June. We're not finished, are we?",
		chapters = {
			{ name = "Three Names", line = "One phone number.", recap = "Voss's buyer, Vincent's forger, Boone's two visitors: one phone number, and it rang at the Sunset Motel." },
			{ name = "Don't Look Inside", line = "Forty years of birthday cards.", recap = "The box was full of cards to the people Mags had hurt. The last had your name on it, and nothing inside." },
			{ name = "The Long Table", line = "Somebody has to sit at the end of it.", recap = "Marina, Nadia and Boone sat at one end, and Mags at the other." },
		},
		endings = { stand = "You stood with Mags.", hand = "You handed her over.", face = "You made her face them." }, keepsake = "BirthdayCardOpen",
	},
	{
		id = "chair", legend = true, name = "The Empty Chair", lead = "frankie", syndicate = "", crew = "",
		color = rgb(222, 176, 88), glyph = "♥",
		about = "A gambler's kept a seat for thirty years, for the man who cheated him.", call = "", again = "",
		chapters = { { name = "The Empty Chair", line = "Thirty years is a long time to save a seat.", recap = "Nobody cheated Ellis. The missing queen was in his own sleeve." } },
		endings = { done = "Ellis has put the chair away." }, wear = { name = "Ellis's hat", pieces = { "GamblerHat" } }, keepsake = "CardDeck",
	},
	{
		id = "lap", legend = true, name = "The Last Lap", lead = "rae", syndicate = "", crew = "",
		color = rgb(236, 146, 60), glyph = "⚑",
		about = "Two racers, one race, and a cut brake line. Each blames the other.", call = "", again = "",
		chapters = { { name = "The Last Lap", line = "Nobody ever went and looked.", recap = "The brake line wasn't cut. A goat called Champion ate it." } },
		endings = { done = "Dale and Hollis are speaking. Prairie Speedway's open again." }, keepsake = "BrakeLine",
	},
	{
		id = "bees", legend = true, name = "The Beekeeper", lead = "pell", syndicate = "", crew = "",
		color = rgb(244, 204, 96), glyph = "⬢",
		about = "Every year, somebody sends Mr. Pell a jar of honey.", call = "", again = "",
		chapters = { { name = "The Beekeeper", line = "Eleven jars of honey.", recap = "He stole her recipe. She's been sending him corrections." } },
		endings = { done = "Mr. Pell's honey cake has less clove in it now." }, wear = { name = "a beekeeper's hat", pieces = { "BeeHat" } }, keepsake = "Hive",
	},
	{
		id = "kettle", legend = true, name = "Day Twenty-Nine", lead = "hester", syndicate = "", crew = "",
		color = rgb(214, 126, 78), glyph = "♨",
		about = "Hester Finch says the Copperheads keep robbing her pawn shop.", call = "", again = "",
		chapters = {
			{ name = "Never the Good Stuff", line = "One brick, once a month.", recap = "Everything the Copperheads took was a copper kettle. Each had 'Not it' chalked on the bottom." },
			{ name = "Not It", line = "Four tons a week, and she turns every kettle over.", recap = "Sabine Cope is looking for her mother's kettle. She pawned it, and Hester told her it was stolen." },
			{ name = "Day Twenty-Nine", line = "Thirty days is thirty days.", recap = "Sabine had pawned it to pay Hester's rent, and Hester sold it a day early. It was holding the umbrellas at the Drowned Anchor." },
		},
		endings = { tell = "You told Sabine who sold it. She'd always known.", quiet = "You covered for Hester. Sabine let you." }, keepsake = "TeaKettle",
	},
} :: { Tale }

local byId: { [string]: Tale } = {}
for _, tale in Tales.List do
	byId[tale.id] = tale
end

function Tales.get(id: unknown): Tale?
	return if typeof(id) == "string" then byId[id] else nil
end

-- What's written in the card they're left at the end of it all, from what they did in the others. `ending`:
-- a tale's, by its id.
local WRITTEN = {
	{ "saltline", { dark = "You left a light off.", light = "You turned on a light." } },
	{ "marlow", { frame = "You gave her the chair she wanted.", confess = "You gave a mother her mornings back." } },
	{ "ridgeback", { tell = "You told a man the truth, and stayed.", keep = "You kept what you knew. I know how heavy that gets." } },
	{ "cards", { stand = "You stood by me when you shouldn't have.", hand = "You walked me out yourself, and you were right to.", face = "You made me read them out loud. Thank you." } },
} :: { { any } }
function Tales.card(ending: (id: string) -> any): string
	local lines = {}
	for _, one in WRITTEN do
		table.insert(lines, one[2][ending(one[1])])
	end
	table.insert(lines, "Happy birthday. - M.")
	return table.concat(lines, " ")
end

-- The chapters themselves, by tale: { [tale id]: { Missions.Mission } }. (Each names its tale and chapter.)
local missions: { [string]: { Missions.Mission } } = {}
for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		local list = (require :: any)(module) :: { Missions.Mission }
		for i, mission in list do
			mission.tale, mission.chapter = module.Name, i
			mission.name = byId[module.Name].chapters[i].name
			Missions.register(mission)
		end
		missions[module.Name] = list
	end
end

-- The mission a chapter is, if it's been written.
function Tales.mission(id: string, chapter: number): Missions.Mission?
	local list = missions[id]
	return list and list[chapter]
end

-- Whether there's a tale to play at all.
function Tales.isReady(id: string): boolean
	return missions[id] ~= nil
end

function Tales.new(): State
	return { track = "", called = 0, list = {}, seen = {}, wear = "" }
end

-- A player's place in a tale (made the first time it's asked for).
function Tales.progress(state: State, id: string): Progress
	local p = state.list[id]
	if not p then
		p = { done = 0, open = 0, called = 0, clues = {}, said = {}, choice = "" }
		state.list[id] = p
	end
	return p
end

-- How many chapters this much reputation opens.
function Tales.opens(reputation: number): number
	local n = 0
	for i, need in Tales.Needs do
		if reputation >= need then
			n = i
		end
	end
	return n
end

-- The next chapter's number, or nil when there are none left; and whether it's open.
function Tales.following(tale: Tale, p: Progress): (number?, boolean)
	local n = p.done + 1
	if n > #tale.chapters then
		return nil, false
	end
	return n, n <= p.open
end

-- Whether every other tale's finished, and all of Mags' work (what the last one waits for).
function Tales.allDone(state: State, magsDone: number): boolean
	for _, tale in Tales.List do
		if tale.syndicate ~= "" and (not state.list[tale.id] or state.list[tale.id].done < #tale.chapters) then
			return false
		end
	end
	return magsDone >= #Missions.Main
end

-- Every clue in a tale found.
function Tales.allClues(tale: Tale, p: Progress): boolean
	for _, chapter in tale.chapters do
		if chapter.clue and not p.clues[chapter.clue.id] then
			return false
		end
	end
	return true
end

return Tales
