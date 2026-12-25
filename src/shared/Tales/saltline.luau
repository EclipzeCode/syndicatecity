--!strict
-- Saltline's tale, "Leave the Light On": Marina Halden, the harbor master, and a light that went out.
-- What she says is that he owes her money. (How a chapter works: Shared/Missions; scenes: Shared/Scenes.)

local CREW = { kind = "guard", name = "Voss's man" }
local NIGHT = 22

return {
	{
		id = "salt1", about = "Voss owes Marina money. His collection boat goes round the harbor every day.",
		who = "marina", rank = "courier", pay = 12500, rep = 4,
		intro = {
			{ "You're the one who's been carrying for us. You didn't sink anything. That puts you ahead of most.", "You said it was about a debt." },
			{ "Harlan Voss. Harbor master. He owes me money, and he's not a man who pays.", "So we collect." },
			{ "He sends a boat round the moorings for his fees. There's a cash box on it. I've left you something quicker, just off the pier.", "" },
		},
		steps = {
			{ kind = "chase", text = "Catch Voss's collection boat", at = "harborMouth", course = { "cottage:Boat", "skerry:Boat" }, seconds = 12, who = "guard", lend = { car = "Boat", at = "pierWater" }, take = { prop = "CashBox", name = "The cash box" }, call = { "marina", "Red boat, white cap at the wheel. Get alongside and stay there. He'll stop. They always stop." } },
			{ kind = "lose", text = "Lose the harbor patrol", heat = 45, call = { "marina", "He's radioed it in. Don't bring them to my pier." } },
			{ kind = "scene", text = "Take the box to Marina", at = "pier", within = 34, after = "pier", scene = "saltDebts", clue = "table" },
		},
		outro = "He'll be up at his boathouse, counting what's missing. Let him.",
	},
	{
		id = "salt2", about = "Marina wants the key to Voss's boat. He keeps it in his office, and he keeps to his hours.",
		who = "marina", rank = "courier", pay = 15000, rep = 4,
		intro = {
			{ "He's got a red boat at the boathouse, down the far end of the Docks. I want the key to it.", "Is that another debt?" },
			{ "Same one. He walks to the coffee cart at the same time every day. Stay behind him, stay out of his eye. I'll be on the phone.", "" },
		},
		steps = {
			{ kind = "shadow", text = "Follow Voss on his morning walk", who = "voss", at = "boathouse:Front", pace = 7, path = {
				{ at = "boathouse:Front", say = { "marina", "He'll check the door twice. Then he'll look at the sky, like it owes him something." }, wait = 4 },
				{ at = "bendRoad" },
				{ at = "quayStep", say = { "marina", "Now he stops and straightens his cap. There's nobody to see it. He does it anyway." }, wait = 4 },
				{ at = "quayEnd" },
				{ at = "coffee", say = { "marina", "Coffee cart. Two sugars. He'll stir it seven times." }, wait = 2 },
			} },
			{ kind = "scene", text = "Watch him", scene = "saltStirs", at = "coffee", within = 100 },
			{ kind = "sneak", text = "Get into his office while he drinks it", at = "boathouse:Front", to = "boathouse:OfficeDesk", name = "Voss's office", within = 12, posts = { { "boathouse:Inside", "boathouse:Paint" }, { "boathouse:Post1", "boathouse:Post3" } }, call = { "marina", "Upstairs, at the back. You've got till the bottom of the cup." } },
			{ kind = "search", text = "Find the boat key", look = {
				{ at = "boathouse:OfficeDesk", action = "Take", name = "The boat key", prop = "BoatKey", say = { "", "A brass float on the ring. The tag's been scratched out. It was under a birthday card nobody signed." } },
				{ at = "boathouse:Wall", action = "Look at", name = "A photograph", say = { "", "A crew on a dock, all smiles. One face has been cut out with a knife." }, clue = "photo", hold = 0.8 },
			} },
			{ kind = "talk", text = "Take the key to Marina", who = "marina", lines = {
				{ "That's it. That's the one.", "You knew every step he'd take." },
				{ "He's a man of habit.", "How long have you been watching him?" },
				{ "...Long enough. Go home. Come back when it's dark.", "Marina." },
				{ "I said when it's dark.", "All right." },
			} },
		},
		outro = "Seven times. Every day. You could set a clock by him.",
	},
	{
		id = "salt3", about = "Voss's red boat, tonight, to the dock at Halden Cottage. Marina will be waiting.",
		who = "marina", rank = "courier", pay = 17500, rep = 5,
		intro = {
			{ "You've got the key, and he's gone home. Take the red boat out and bring it round to our dock. Halden Cottage.", "What's so special about it?" },
			{ "Maybe nothing. I want to look at it with my own two hands. He runs searchlights over the water at night. Go round them.", "" },
		},
		steps = {
			{ kind = "ride", text = "Take Voss's boat to Halden Cottage", boat = true, clock = NIGHT, at = "boathouse:BoatA", to = "cottage:Boat", lend = { car = "Boat", at = "boathouse:BoatA", color = Color3.fromRGB(176, 62, 56), must = true }, sweep = { "sweep1", "sweep2", "sweep3", "sweep4" }, call = { "marina", "Lights off, and keep out of the beams. If they see that boat move, so will he." }, says = {
				{ "marina", "She'll pull to the left. She always... I mean, they do, that kind." },
			} },
			{ kind = "scene", text = "Find Marina on the float", at = "cottage:Float", within = 62, after = "cottage:Middle", scene = "saltMarigold", clock = NIGHT, clue = "nameplate" },
		},
		outro = "Twelve years. He's been tying her up under his own window.",
	},
	{
		id = "salt4", about = "Every boat that's ever come in is in Voss's log. So is the one he said he never found.",
		who = "marina", rank = "courier", pay = 20000, rep = 5,
		intro = {
			{ "He writes it all down. Every boat, every night, thirty years. There's a page for the night they told us she was gone.", "And you want it." },
			{ "I want to read it to him. It's on his desk. He'll have somebody there, after the boat.", "" },
		},
		steps = {
			{ kind = "go", text = "Go back to the boathouse", at = "boathouse:Front" },
			{ kind = "search", text = "Find the harbor log in his office", look = {
				{ at = "boathouse:OfficeDesk", action = "Open", name = "The harbor log", prop = "HarborLog", hold = 1, clue = "log", say = { "", "Every night for thirty years. The one you want is torn out. And there are boots on the stairs." } },
			} },
			{ kind = "fight", text = "See off Voss's crew", at = "boathouse:Inside", count = 4, foes = CREW },
			{ kind = "scene", text = "Somebody's still up in the office", at = "boathouse:Office", within = 13, scene = "saltVoss", who = "voss", said = "voss", choice = {
				{ key = "ask", label = "I will.", reply = "" },
				{ key = "liar", label = "You're lying.", reply = "" },
			} },
			{ kind = "talk", text = "Tell Marina what he said", who = "marina", lines = {
				{ "Well? What did it say?", "The page was gone. He was there, though." },
				{ "And?", "He said to ask you where you were that night." },
				{ "...", "Marina?" },
				{ "I'm busy. The tide's turning.", "Marina." },
			} },
		},
		outro = "Leave it. Just leave it.",
	},
	{
		id = "salt5", about = "Marina's sitting on the pier with her hood up. It isn't raining.",
		who = "marina", rank = "courier", pay = 15000, rep = 5,
		intro = {
			{ "You came back. I thought you might not.", "He said to ask you." },
			{ "I know what he said. I was seventeen. I had a job, that year. My first one. Fifteen dollars a night.", "Doing what?" },
			{ "Minding the harbor light.", "" },
		},
		steps = {
			{ kind = "search", text = "Mind the light", set = "storm", ordered = true, title = { number = "Twelve years ago", name = "The Storm", line = "Marina Halden, seventeen.", color = Color3.fromRGB(72, 178, 196) }, look = {
				{ at = "set:Oil", action = "Fill the lamp", name = "Oil can", prop = "OilCan", hold = 1.6, say = { "danny", "Oi! Lightkeeper! You going to light that thing, or do I have to swim home?" } },
				{ at = "set:LampSide", action = "Light", name = "The lamp", hold = 1.2, flag = "Lamp", keep = true, say = { "danny", "There she is! Brightest thing in the county. The lamp's not bad either." } },
				{ at = "set:Sea", action = "Wave", name = "Danny's boat", say = { "danny", "Back by midnight! Keep it lit, Mari. Save me some supper!" } },
				{ at = "set:Desk", action = "Write", name = "The log", hold = 1.4, prop = "HarborLogOpen", keep = true, say = { "", "'9:40. Marigold out. Wind rising. All well.' She draws a small fish next to it." } },
				{ at = "set:LampSide", action = "Trim", name = "The wick", hold = 1.4, keep = true, say = { "", "The windows rattle. The beam goes round. It's the most important she's ever felt." } },
			} },
			{ kind = "scene", text = "Somebody's coming up the stairs", set = "storm", scene = "saltEnvelope", said = "money", choice = { { key = "took", label = "Take the money.", reply = "" } } },
			{ kind = "go", text = "Go home", set = "storm", at = "set:Path", within = 14, clue = "envelope" },
			{ kind = "scene", text = "Go home", set = "storm", scene = "saltDark" },
		},
		outro = "I've never said that out loud. Now you know what you've been collecting for.",
	},
	{
		id = "salt6", about = "Danny's room is still locked. So is most of what Marina knows.",
		who = "marina", rank = "courier", pay = 22500, rep = 5,
		intro = {
			{ "There's a room at the cottage nobody goes into. Mum kept it. Then I did. I need something out of it, and I can't.", "What am I looking for?" },
			{ "You'll know. Then there's a place I need to be, and I'd rather not go on my own.", "" },
		},
		steps = {
			{ kind = "search", text = "Search Danny's room", clue = "radio", look = {
				{ at = "cottage:DannyDoor", action = "Unlock", name = "Danny's door", hold = 1.2, say = { "", "It opens like it was oiled yesterday." } },
				{ at = "cottage:Bed", action = "Look at", name = "The bed", say = { "", "Made. The corners are sharp. Somebody still does this every week." } },
				{ at = "cottage:Shelf", action = "Look at", name = "The shelf", say = { "", "A row of small trophies: Fastest Bail. Loudest Whistle. Best Brother, in crayon." } },
				{ at = "cottage:Radio", action = "Open", name = "A box", prop = "RadioBox", hold = 1, keep = true, say = { "", "A marine radio, still in its wrapping. The receipt says forty-nine dollars and ninety cents. The date is two days after." } },
			} },
			{ kind = "ride", text = "Take Marina out to the Skerry", rider = "marina", boat = true, at = "cottage:End", to = "skerry:Boat", lend = { car = "Boat", at = "cottage:Boat" }, says = {
				{ "marina", "It's the rocks past the light. You'll see a mast." },
				{ "marina", "They searched for three days. Voss ran it. He told us there was nothing out here to find." },
				{ "marina", "There was a lamp on the Marigold. Brass. Dad's. Danny polished it more than he washed." },
				{ "marina", "If it's down there, then she struck here. In the dark. That's all I want to know." },
			} },
			{ kind = "search", text = "Dive for what's left of the Marigold", people = { { "marina", "skerry:Sit" } }, look = {
				{ at = "skerry:DiveA", action = "Search", name = "Broken planks", hold = 1, say = { "marina", "Yellow paint. That's her." } },
				{ at = "skerry:DiveB", action = "Search", name = "The keel", hold = 1, say = { "marina", "Anything?" } },
				{ at = "skerry:Lamp", action = "Pull free", name = "Something brass", prop = "DrownedLamp", hold = 1.4, say = { "marina", "...Bring it up. Please." } },
			} },
			{ kind = "scene", text = "Take the lamp up to Marina", at = "skerry:Sit", within = 14, scene = "saltRadio" },
			{ kind = "talk", text = "Old Pete's asking for you on the pier", who = "pete", lines = {
				{ "You've been out to the rocks. Wet boots and a long face. I know the look.", "She told me about the light." },
				{ "I know about the light. I was mending nets, right here. I saw it go out.", "You never said?" },
				{ "Voss gave me this mooring for life the next week. I told myself it was a kindness. I've been telling myself for twelve years.", "She thinks it was all her." },
				{ "She was seventeen. The rest of us were old enough to know better.", "You should tell her that." },
			} },
		},
		outro = "I'll tell her. I will. When the weather's better.",
	},
	{
		id = "salt7", about = "There's a storm coming in, and Voss is running.",
		who = "marina", rank = "courier", pay = 45000, rep = 10,
		intro = {
			{ "Pete told me. And somebody told Voss that Pete told me. He's loading a boat.", "He's running? In this?" },
			{ "He knows the channel better than anyone. As long as there's a light to steer by.", "What did you do, Marina?" },
			{ "Just stay behind him.", "" },
		},
		steps = {
			{ kind = "chase", text = "Chase Voss through the storm", clock = NIGHT, weather = "rain", dark = true, at = "harborMouth", course = { "skerry:Boat", "cottage:Boat", "skerry:Boat" }, seconds = 20, who = "voss", color = Color3.fromRGB(56, 78, 118), lend = { car = "Boat", at = "pierWater" }, by = "voss", variants = {
				ask = { call = { "voss", "So you asked her. Then you know what we are, she and I. Turn round. There's no more to it." } },
				liar = { call = { "voss", "You called me a liar. Ask her now, why the light's out. Go on. Ask her who the liar is." } },
			} },
			{ kind = "scene", text = "Get to the harbor light", clock = NIGHT, weather = "rain", dark = true, at = "light:Outside", within = 44, after = "light:Outside", scene = "saltFoot", choice = {
				{ key = "dark", label = "Leave it dark.", reply = "" },
				{ key = "light", label = "Turn on the light.", reply = "" },
			} },
			{ kind = "scene", text = "See it through", clock = NIGHT, weather = "rain", dark = true, scene = "saltDarkEnd", at = "light:Outside", within = 80, by = "ending", variants = { light = { scene = "saltLightEnd" } } },
		},
		outro = "Come by the pier sometime. You don't need a reason.",
	},
}
