--!strict
-- Marlow's tale, "Nine Years of Coffee": Nadia Reyes, who works for the man who sent her mother to prison.
-- What she says is that it's housekeeping. (How a chapter works: Shared/Missions; scenes: Shared/Scenes.)

local GUARDS = { kind = "guard", name = "Crane's man" }
local RED = Color3.fromRGB(196, 78, 96)

return {
	{
		id = "marl1", about = "Vincent Crane's driver is about to have the worst day of his life.",
		who = "nadia", rank = "courier", pay = 12500, rep = 4,
		intro = {
			{ "Thank you for coming. I'm Mr. Crane's assistant. I keep his calendar, his coffee, and his temper.", "And what do you need from me?" },
			{ "His driver is at Parking Lot B. I'd like him to resign by lunchtime. Nobody's to be hurt. He should simply feel that the universe has made its position clear.", "Why?" },
			{ "Housekeeping.", "" },
		},
		steps = {
			{ kind = "search", text = "Make his morning difficult", at = "parking", look = {
				{ at = "lotKeys", action = "Swap", name = "His car keys", prop = "CarKeys", hold = 0.8, say = { "nadia", "Those are for a lawn mower. In another state." } },
				{ at = "lotShoes", action = "Tie together", name = "His spare shoes", hold = 1, say = { "nadia", "A classic. My compliments." } },
				{ at = "lotLunch", action = "Eat", name = "His sandwich", hold = 1.4, say = { "nadia", "Was it the egg salad? Oh, good. He waits all morning for that." } },
			}, call = { "nadia", "He's gone for a newspaper. You have about as long as it takes to be disappointed by one." } },
			{ kind = "stop", text = "Shoot his car until it stops, or box it in", at = "parking", to = "truckstop", car = "Sedan", call = { "nadia", "He's found the other set. Box him in, spike his tires, whatever you think is polite." } },
			{ kind = "talk", text = "Hear him out", who = "teddy", at = "car", lines = {
				{ "No! No. That's it. The keys, the shoes, my SANDWICH. I quit! You hear me? I quit!", "I didn't say anything." },
				{ "Eighteen years I've driven for that man. You tell him Theodore's gone to his sister's!", "I'll pass it on." },
			} },
			{ kind = "scene", text = "Go to Marlow House", at = "marlow:Porch", within = 34, scene = "marlCoffee", clue = "name" },
		},
		outro = "He's resigned. How sad. I'll send a card.",
	},
	{
		id = "marl2", about = "There's a party at Marlow House tonight, and nobody looks at the waiter.",
		who = "nadia", rank = "courier", pay = 15000, rep = 4,
		intro = {
			{ "Mr. Crane is giving a judge an envelope tonight. It's a tradition. I'd like the judge to open a different one.", "What's in yours?" },
			{ "His dry cleaning bill. There's a jacket for you in the kitchen garden. Carry the tray at chest height, walk slowly, and be nobody at all.", "" },
		},
		steps = {
			{ kind = "sneak", text = "Get into the party as a waiter", at = "marlow:Drive", to = "marlow:Hall", name = "The hall", clock = 21, wear = "WaiterJacket", posts = { { "marlow:Guard1" }, { "marlow:Guard3" } }, within = 8, call = { "nadia", "Slowly. Waiters are never in a hurry. It frightens people." } },
			{ kind = "listen", text = "Listen to the guests", clock = 21, people = { { "guestA", "marlow:Guest1" }, { "guestB", "marlow:Guest2" }, { "judge", "marlow:Guest3" }, { "guestA", "marlow:Guest5" }, { "guestB", "marlow:Guest6" } }, hear = {
				{ at = "marlow:Guest1", says = { { "guestA", "Vincent keeps that girl running. Nadia, is it? Never says a word about herself." }, { "guestB", "Nine years, and I couldn't tell you where she's from." } } },
				{ at = "marlow:Guest5", says = { { "guestB", "He leaves everything lying about. His cufflinks. His conscience." }, { "guestA", "The cufflinks are on the sideboard." } } },
				{ at = "marlow:Guest3", says = { { "judge", "Good man, Vincent. It'll be in the study, he says. In the desk." } } },
			} },
			{ kind = "search", text = "Leave him something to remember", clock = 21, people = { { "judge", "marlow:Guest3" }, { "guestA", "marlow:Guest5" }, { "guestB", "marlow:Guest6" } }, look = {
				{ at = "marlow:SideTable", action = "Take", name = "A cufflink", prop = "Cufflink", say = { "", "V.C. Gold. Just the one. He'll look for it for weeks." } },
				{ at = "marlow:Drawer", action = "Swap", name = "The judge's envelope", prop = "Envelope", hold = 1.2, say = { "nadia", "Pressed trousers, four. Starch, heavy. Lovely. ...Why has Vincent got a motel matchbook in here?" } },
			} },
			{ kind = "scene", text = "Stay for the toast", at = "marlow:Hall", within = 20, clock = 21, scene = "marlToast", clue = "list" },
		},
		outro = "Keep the jacket. It suits you, being nobody.",
	},
	{
		id = "marl3", about = "Two more names on Nadia's list. One of them's running, and one of them isn't.",
		who = "nadia", rank = "courier", pay = 17500, rep = 5,
		intro = {
			{ "Two more this week. Mr. Crispin sells paintings that were painted last Tuesday. He leaves the gallery at the same time every day.", "And the other one?" },
			{ "Sal Dunne. He used to work in our accounts. I'd rather be there for that one.", "" },
		},
		steps = {
			{ kind = "tail", text = "Follow Mr. Crispin", at = "gallery", to = "rest", car = "Kestrel", call = { "nadia", "He's a nervous driver. Give him room, or he'll drive to Canada." } },
			{ kind = "talk", text = "Have a word with Mr. Crispin", who = "crispin", at = "restBench", lines = {
				{ "I knew it! I knew somebody was behind me! Is this about the Dutch one? They're nearly all Dutch!", "It's about fifteen years ago." },
				{ "Oh. Oh, that. I only signed where Crane said to sign. Here. Take it. That's everything I was paid. I never spent it.", "Why not?" },
				{ "I kept meaning to. Every time I took it out, I put it back.", "" },
			} },
			{ kind = "scene", text = "Meet Nadia at the Rail Yard", at = "railyard", within = 30, scene = "marlSal", who = "nadia", said = "list", clue = "hand", choice = {
				{ key = "ask", label = "Whose list is this?", reply = "Good evening." },
				{ key = "quiet", label = "Give it back without a word.", reply = "...Thank you." },
			} },
		},
		outro = "One name left. It's been a long list.",
	},
	{
		id = "marl4", about = "Nadia has an errand, and she doesn't need you for it.",
		who = "nadia", rank = "courier", pay = 17500, rep = 5,
		intro = {
			{ "I won't need you today. I have an errand. The same one every month.", "Where do you go?" },
			{ "I'm sorry, I have a call.", "The phone isn't ringing." },
			{ "It's about to. Good afternoon.", "" },
		},
		steps = {
			{ kind = "tail", text = "Follow Nadia", away = "nadia", at = "gallery", to = "visitors:Lot", car = "Sedan", by = "list", variants = {
				ask = { call = { "sal", "It's Sal. You asked her whose list it was, didn't you? Don't ask. Just go where she goes." } },
				quiet = { call = { "nadia", "You gave it back, and you didn't ask. I'm going to see somebody. I never manage it. I don't know why I'm telling you." } },
			} },
			{ kind = "scene", text = "Keep out of sight and watch", away = "nadia", at = "visitors:Lot", within = 90, scene = "marlLot" },
			{ kind = "search", text = "Look around", ordered = true, look = {
				{ at = "visitors:Trash", action = "Look in", name = "The trash can", prop = "Flowers", keep = true, say = { "", "Yellow roses, still wet. Under them, last month's." } },
				{ at = "visitors:Counter", action = "Look at", name = "The visitors' book", prop = "VisitorSlips", keep = true, hold = 1, clue = "slips", say = { "", "N. Reyes. A hundred and eight slips. Every one of them signed out, and not one signed in." } },
			} },
			{ kind = "scene", text = "Sit down at the glass", at = "visitors:Visitor", within = 9, scene = "marlGlass" },
		},
		outro = "My errand went well, thank you. Why do you ask?",
	},
	{
		id = "marl5", about = "Nadia's at the gallery after closing, with the lights off.",
		who = "nadia", rank = "courier", pay = 15000, rep = 5,
		intro = {
			{ "You went inside.", "She asked if you were eating." },
			{ "...She taught me to add up. Did she tell you that? I had my own pencil.", "What happened, Nadia?" },
			{ "It was a Tuesday. I was setting the table.", "" },
		},
		steps = {
			{ kind = "search", text = "Set the table", set = "apartment", ordered = true, people = { { "rosaYoung", "set:Rosa" } }, title = { number = "Fifteen years ago", name = "The Bookkeeper", line = "Nadia Reyes, twelve.", color = RED }, look = {
				{ at = "set:Plates", action = "Fetch", name = "The plates", prop = "PlaceSetting", say = { "rosaYoung", "Two, mija. No, three. Mr. Crane said he might stop by. He likes my coffee." } },
				{ at = "set:Table", action = "Set", name = "The table", prop = "PlaceSetting", hold = 1.4, keep = true, say = { "rosaYoung", "Forks on the left. We're not animals." } },
				{ at = "set:Radio", action = "Turn up", name = "The radio", say = { "rosaYoung", "Oh, I love this one. Your father danced to this. Badly." } },
				{ at = "set:Homework", action = "Sit down to", name = "Your homework", prop = "Homework", keep = true, say = { "rosaYoung", "Do your sums next to mine. I'll race you." } },
			} },
			{ kind = "puzzle", text = "Do your sums", name = "Race you", set = "apartment", at = "set:Homework", puzzle = "adding", rounds = 4, people = { { "rosaYoung", "set:Rosa" } } },
			{ kind = "search", text = "Somebody's knocking", set = "apartment", people = { { "rosaYoung", "set:Rosa" } }, look = {
				{ at = "set:Door", action = "Open", name = "The door", hold = 0.6 },
			} },
			{ kind = "scene", text = "Open the door", set = "apartment", scene = "marlOfficers", clue = "forty" },
		},
		outro = "Page forty. I said it every night, like a prayer. I still don't know what's on it.",
	},
	{
		id = "marl6", about = "Page forty is in the ledger room under Marlow House. Nadia knows every lock.",
		who = "nadia", rank = "courier", pay = 25000, rep = 5,
		intro = {
			{ "There are two sets of ledgers under that house. The ones the court saw, and the ones my mother kept.", "And page forty's different." },
			{ "Mr. Crane sleeps from eleven. I've made his cocoa for nine years. Tonight I made it strong.", "" },
		},
		steps = {
			{ kind = "sneak", text = "Get down to the ledger room", at = "marlow:Terrace", to = "marlow:CellarFoot", name = "The cellar", clock = 23.5, within = 12, posts = { { "marlow:Guard4" }, { "marlow:Guard6" }, { "marlow:Guard2" } }, call = { "nadia", "The terrace door sticks. Lift, then push. I'm already downstairs." } },
			{ kind = "puzzle", text = "Find the page that doesn't match", name = "Page forty", at = "marlow:Ledgers", within = 18, clock = 23.5, puzzle = "ledger", rounds = 3, people = { { "nadia", "marlow:LedgerB" } }, call = { "nadia", "Hers on the left. His on the right. Read me the numbers." } },
			{ kind = "scene", text = "Show Nadia", at = "marlow:Ledgers", within = 24, clock = 23.5, scene = "marlForty", clue = "bird" },
			{ kind = "sneak", text = "Get out before the house wakes up", at = "marlow:CellarTop", to = "marlow:Garden", name = "The garden", clock = 23.5, within = 16, posts = { { "marlow:Guard2" }, { "marlow:Guard4" }, { "marlow:Guard1" } }, call = { "nadia", "A light's on upstairs. We're leaving. Not the way we came." } },
		},
		outro = "Nine years. He takes it with cream.",
	},
	{
		id = "marl7", about = "The family sits down to dinner at eight. This time Nadia won't be pouring.",
		who = "nadia", rank = "courier", pay = 50000, rep = 10,
		intro = {
			{ "I have page forty. I have the bird. And I have a second page forty, that I made myself, last night. It's very good. I learned from the best.", "What's the second one for?" },
			{ "I haven't decided. Dinner's at eight. He'll have men on the drive.", "And if I have an opinion?" },
			{ "Then I'd like to hear it when we get there.", "" },
		},
		steps = {
			{ kind = "fight", text = "Get past Vincent's men", at = "marlow:Fountain", clock = 20, count = 5, foes = GUARDS, call = { "nadia", "They're paid by the hour. I shouldn't think they'll stay long." } },
			{ kind = "scene", text = "Go in to dinner", at = "marlow:Porch", within = 34, clock = 20, after = "marlow:DiningDoor", scene = "marlDinner", choice = {
				{ key = "frame", label = "Put the forged page in his jacket.", reply = "" },
				{ key = "confess", label = "Lay out page forty. Make him talk.", reply = "" },
			} },
			{ kind = "scene", text = "See it through", clock = 20, scene = "marlFrame", after = "marlow:Porch", by = "ending", variants = { confess = { scene = "marlConfess" } } },
		},
		outro = "Thank you. I believe that's everything on the list.",
	},
}
