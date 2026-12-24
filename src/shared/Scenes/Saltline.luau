--!strict
-- Saltline's scenes: "Leave the Light On" (Shared/Tales/saltline). Cold blues, and water under everything.

local BLUE = Color3.fromRGB(150, 190, 230)
local WARM = Color3.fromRGB(255, 206, 140)

return {
	{
		id = "saltDebts", name = "Small debts", tale = "saltline", look = "cold", under = { "Waves" },
		title = { "Chapter 1", "Small Debts", "A debt is a debt." },
		cast = {
			marina = { kind = "marina", at = { "here:" }, pose = "crossed", look = "you" },
			you = { kind = "you", at = { "here:", 0.4, 0, -5.2, 180 }, pose = "carry", look = "marina" },
		},
		props = { box = { prop = "CashBox", at = { "here:", 0, 2.4, -3 } }, lid = { prop = "CashBoxLid", at = { "here:" }, hidden = true }, table = { prop = "TideTable", at = { "here:" }, hidden = true } },
		shots = {
			{ two = { "you", "marina" }, dist = 11, up = 1.4, push = 0.1, seconds = 4.6, acts = {
				{ 0, "you", hold = "box" }, { 1.2, "you", pose = "offer" }, { 2.1, "marina", pose = "take" }, { 2.6, "box", to = "marina" }, { 2.9, "you", pose = "stand" }, { 2.9, "marina", pose = "carry" }, { 3.2, "marina", look = "box" },
			} },
			{ close = "marina", angle = 30, push = 0.14, seconds = 3.6, acts = { { 0, "marina", face = "cold" }, { 1.8, "marina", face = "sad" } } },
			{ over = { "marina", "you" }, says = { { "you", "It's all there. I counted." } } },
			{ two = { "marina", "you" }, side = -1, dist = 9, up = 1.2, seconds = 4, acts = {
				{ 0, "marina", move = { "here:", 2.4, 0, 0, -90 }, over = 1.1, look = false }, { 1.2, "marina", pose = "pour" }, { 1.8, "box", turn = 0, over = 0 }, { 1.8, "marina", hold = "box" }, { 2.4, "sound", play = "Waves", loud = 1.6 }, { 3.2, "box", show = false }, { 3.4, "marina", pose = "stand" },
			} },
			{ close = "you", angle = -22, says = { { "you", "That's not how you collect a debt." } }, acts = { { 0, "you", face = "shock" }, { 0, "marina", look = "you" } } },
			{ close = "marina", angle = -30, dist = 4, push = 0.16, says = { { "marina", "It isn't, is it?" } }, acts = { { 0, "marina", face = "held" } } },
			{ over = { "you", "marina" }, seconds = 3.4, fade = "out", acts = { { 0, "table", show = true }, { 0, "you", hold = "table" }, { 0, "you", pose = "read" }, { 0, "marina", look = false }, { 0, "marina", move = { "here:", 1.8, 0, 0.8, 60 }, over = 2.4 } }, says = { { "", "An old tide table, wrapped around the money. One night is circled." } } },
		},
	},
	{
		id = "saltStirs", name = "Seven times", tale = "saltline", look = "cold", under = { "Waves" },
		title = { "Chapter 2", "Know the Tide", "Two sugars. Seven stirs." },
		cast = {
			voss = { kind = "voss", at = { "here:" }, pose = "stir", hold = "cup", hand = "Left" },
			you = { kind = "you", at = { "here:", 9, 0, 13, 40 }, pose = "phone", look = "voss" },
		},
		props = { cup = { prop = "WhiteCup", at = { "here:", 0, 3, -1 } }, spoon = { prop = "Spoon", at = { "here:", 0.3, 3.3, -1 } } },
		shots = {
			{ wide = { { "here:", 11, 5, 17 }, "voss" }, fov = 34, push = 0.06, seconds = 3.2, acts = { { 0, "voss", hold = "cup", hand = "Left" }, { 0, "voss", hold = "spoon" } } },
			{ on = "cup", dist = 2.6, up = 1.1, angle = 20, fov = 34, push = 0.1, says = { { "you", "Three. Four." }, { "you", "Five. Six..." } } },
			{ close = "voss", angle = 34, push = 0.1, seconds = 2.6, acts = { { 0.4, "voss", pose = "cup" }, { 0.6, "voss", face = "soft" }, { 1.4, "voss", pose = "drink" } } },
			{ close = "you", angle = 20, says = { { "you", "Seven." }, { "you", "How long have you been watching him?" } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "you", angle = 14, dist = 3.8, push = 0.12, fade = "out", seconds = 3.2, says = { { "", "She hangs up." } }, acts = { { 0.8, "you", pose = "stand" } } },
		},
	},
	{
		id = "saltMarigold", name = "Marigold", tale = "saltline", look = "cold", clock = 22.4, under = { "Waves" },
		title = { "Chapter 3", "Fresh Paint", "Red over something older." },
		cast = {
			marina = { kind = "marina", at = { "cottage:Float", 0, 0, -1.6 }, pose = "scrape", look = "plate" },
			you = { kind = "you", at = { "cottage:Float", -4.2, 0, 1.2, -30 }, pose = "lantern", look = "marina" },
		},
		props = {
			boat = { prop = "Marigold", at = { "cottage:Float", 7, 0.7, -8, 90 } },
			knife = { prop = "KitchenKnife", at = { "cottage:Float", 0, 2, -2 } },
			plate = { prop = "Nameplate", at = { "cottage:Float", 0, 2.55, -4.05, 180 }, scale = 1.4 },
			lamp = { prop = "BrassLamp", at = { "cottage:Float" } },
		},
		lights = { torch = { at = { "cottage:Float", -2.4, 3.6, -1.4 }, color = WARM, range = 15, bright = 2.2 } },
		shots = {
			{ on = "plate", dist = 2.6, up = 0.5, angle = 24, push = 0.14, seconds = 4.2, sharp = true, acts = { { 0, "marina", hold = "knife" }, { 0, "you", hold = "lamp" }, { 0.8, "plate", letters = { "Words", "M", 1.2, 0.36 } } } },
			{ over = { "you", "marina" }, dist = 3.2, says = { { "you", "What am I looking at?" } }, acts = { { 0, "plate", letters = { "Words", "MAR", 1.2, 0.36 } } } },
			{ on = "plate", dist = 2.4, up = 0.3, angle = -14, seconds = 3.4, sharp = true, acts = { { 0.4, "plate", letters = { "Words", "MARIGO", 1.2, 0.36 } } } },
			{ close = "marina", angle = 32, dist = 3.6, push = 0.24, seconds = 4.4, acts = { { 0, "marina", pose = "stand", face = "worry" }, { 1.4, "marina", face = "shock" }, { 2.8, "marina", pose = "mouth", face = "sad" } } },
			{ on = "plate", dist = 4.2, up = 0.8, angle = 0, push = -0.22, seconds = 3.6, sharp = true, acts = { { 0, "plate", letters = { "Words", "MARIGOLD", 1.2, 0.36 } } } },
			{ two = { "you", "marina" }, dist = 9, up = 1.4, says = { { "marina", "That's my family's boat." }, { "marina", "We were told it was never found." } }, acts = { { 0, "marina", pose = "sit", face = "sad" }, { 0, "you", pose = "stand", face = "worry" }, { 0, "lamp", show = false } } },
			{ close = "marina", angle = -26, push = 0.12, fade = "out", says = { { "marina", "He painted over her. He tied her up under his own window, and he painted over her." } }, acts = { { 1.6, "marina", face = "anger" } } },
		},
	},
	{
		id = "saltVoss", name = "His side", tale = "saltline", look = "cold",
		title = { "Chapter 4", "His Side", "He pours two coffees." },
		cast = {
			voss = { kind = "voss", at = { "boathouse:Office", 5.4, 0, -1.4, 60 }, pose = "pour", look = "you", hold = "pot" },
			you = { kind = "you", at = { "boathouse:Office", 0.6, 0, 1.4, -110 }, look = "voss" },
		},
		props = { pot = { prop = "CoffeePot", at = { "boathouse:Office", 4, 3, -2 } }, one = { prop = "WhiteCup", at = { "boathouse:Office", 4, 3, -2 } }, two = { prop = "CreamCup", at = { "boathouse:Office", 0, 3, 0 }, hidden = true } },
		lights = { lamp = { at = { "boathouse:Office", 3, 7, 0 }, color = WARM, range = 22, bright = 0.9 } },
		shots = {
			{ over = { "you", "voss" }, push = 0.08, says = { { "voss", "They'll have headaches. You could have knocked." } }, acts = { { 0, "voss", hold = "pot" }, { 0, "voss", hold = "one", hand = "Left" } } },
			{ on = "one", dist = 2.4, up = 1, angle = 40, seconds = 2.4 },
			{ close = "voss", angle = 26, says = { { "voss", "Sugar? No. You don't look like a man of habit. Nor a woman of one." } }, acts = { { 0, "pot", show = false }, { 0, "voss", pose = "cup" } } },
			{ two = { "you", "voss" }, dist = 8, up = 1, says = { { "voss", "I found that boat drifting, with nobody aboard." }, { "voss", "I should have said so. I've had twelve years to say so." } }, acts = { { 0, "voss", face = "sad" } } },
			{ close = "you", angle = -22, says = { { "you", "Why didn't you?" } }, acts = { { 0, "you", face = "cold" } } },
			{ close = "voss", angle = -20, dist = 4, push = 0.14, says = { { "voss", "Because then somebody asks who was minding the light." } }, acts = { { 0, "voss", face = "cold" } } },
			{ wide = { { "boathouse:Office", -3.4, 5, 3.4 }, "voss" }, fov = 48, seconds = 3, acts = { { 0, "voss", move = { "boathouse:Office", 8.6, 0, 1.6, -20 }, over = 2.6, look = false }, { 0, "voss", pose = "stand" }, { 0, "one", show = false } } },
			{ close = "voss", angle = 40, dist = 5, push = 0.12, says = { { "voss", "Ask her where she was that night." } }, acts = { { 0, "voss", look = "you" } } },
		},
	},
	{
		id = "saltEnvelope", name = "The envelope", tale = "saltline", look = "memory", clock = 23, weather = "rain", set = "storm", under = { "Rain", "Wind" },
		cast = {
			mari = { kind = "marinaYoung", at = { "set:LampSide", 0, 0, 1.2 }, pose = "stand", look = "voss" },
			voss = { kind = "voss", at = { "set:LampSide", -2.5, 0, -1.7, -60 }, pose = "behind", look = "mari" },
		},
		props = { envelope = { prop = "Envelope", at = { "set:LampSide" }, hidden = true, words = { Words = { "Marrina", 0.9, 0.3 } } } },
		lights = { lamp = { at = { "set:Lamp" }, color = WARM, range = 26, bright = 1.8 } },
		shots = {
			{ close = "mari", angle = 24, push = 0.08, seconds = 2.8, acts = { { 0, "mari", face = "shock" }, { 1.4, "mari", face = "soft" } } },
			{ over = { "mari", "voss" }, says = { { "voss", "Still at it? Good girl." }, { "voss", "Go home, kid. The storm's passed. I'll see to the light." } }, acts = { { 0, "voss", face = "charm" } } },
			{ close = "mari", angle = -22, says = { { "mari", "My brother's still out." } }, acts = { { 0, "mari", face = "worry" } } },
			{ close = "voss", angle = 22, push = 0.1, says = { { "voss", "Then he's tied up somewhere dry. I'd know. It's my harbor." } }, acts = { { 0, "voss", face = "soft" } } },
			{ two = { "mari", "voss" }, dist = 7, up = 0.8, seconds = 3.4, says = { { "voss", "Here. For your trouble. That's three nights' pay." } }, acts = { { 0, "envelope", show = true }, { 0, "voss", hold = "envelope" }, { 0.3, "voss", pose = "offer" } } },
			{ on = "envelope", dist = 2.2, up = 0.7, angle = 150, push = 0.12, seconds = 3.2, says = { { "", "Fifty dollars. He's spelled her name wrong." } } },
		},
	},
	{
		id = "saltDark", name = "The light goes out", tale = "saltline", look = "memory", clock = 23.4, weather = "rain", set = "storm", under = { "Rain" },
		cast = { mari = { kind = "marinaYoung", at = { "set:Path", 0, 0, 0 }, pose = "pockets" } },
		shots = {
			-- behind her, walking home, the beam going over
			{ wide = { { "set:Path", 1.6, 5.4, 11 }, "mari" }, fov = 44, drift = 0, seconds = 7, acts = { { 0, "mari", move = { "set:Path", 0, 0, -30 }, over = 9 }, { 0, "beam", on = true } } },
			{ close = "mari", angle = 18, dist = 5.4, seconds = 6.6, says = { { "mari", "...six, seven, eight, nine." }, { "mari", "...six, seven, eight." } }, acts = { { 0, "mari", face = "soft" } } },
			-- and it doesn't come back
			{ close = "mari", angle = 10, dist = 4.4, push = 0.12, seconds = 6.5, acts = { { 0.2, "beam", on = false }, { 0.2, "mari", move = { "set:Path", 0, 0, -31 }, over = 0.6 }, { 1.4, "mari", pose = "slump" }, { 2.2, "mari", face = "worry" } }, says = { { "mari", "...nine." }, { "mari", "...ten." } } },
			-- she doesn't turn round
			{ wide = { { "set:Path", 0, 4.6, -22 }, "mari" }, fov = 30, seconds = 4.5, push = 0.04, acts = { { 0, "mari", face = "closed" } } },
			{ wide = { { "set:Path", 34, 46, 20 }, "mari" }, fov = 40, push = -0.16, seconds = 7, fade = "out", sway = 0.1 },
		},
	},
	{
		id = "saltRadio", name = "What it bought", tale = "saltline", look = "cold", under = { "Waves", "Wind" },
		title = { "Chapter 6", "Fifty Dollars", "What it bought." },
		cast = {
			marina = { kind = "marina", at = { "skerry:Sit" }, pose = "sit", look = "lamp" },
			you = { kind = "you", at = { "skerry:Sit", 3.4, 0, -3.6, 130 }, look = "marina" },
		},
		props = { lamp = { prop = "DrownedLamp", at = { "skerry:Sit", 0.6, 0.1, -3 } } },
		shots = {
			{ wide = { { "skerry:Sit", 9, 6, -15 }, "marina" }, fov = 38, push = 0.1, seconds = 3.6 },
			{ on = "lamp", dist = 3.4, up = 1.2, angle = 30, push = 0.12, says = { { "marina", "He polished that every Sunday. He never polished anything else in his life." } } },
			{ close = "marina", angle = 28, says = { { "marina", "I put it out. The light. That's where I was." } }, acts = { { 0, "marina", look = false, face = "sad" } } },
			{ over = { "marina", "you" }, says = { { "you", "Voss told you it was over." } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "marina", angle = -24, dist = 4, push = 0.16, says = { { "marina", "Voss gave me fifty dollars. I had a brother out there, and I took fifty dollars." } }, acts = { { 0, "marina", face = "anger" } } },
			{ close = "you", angle = 20, says = { { "you", "What did you do with it?" } } },
			{ close = "marina", angle = 10, dist = 3.8, push = 0.24, says = { { "marina", "I spent it on a radio." }, { "marina", "So I could hear if they found him." } }, acts = { { 0, "marina", face = "held", look = "you" }, { 2.4, "marina", face = "sad", look = false } } },
			{ wide = { { "skerry:Sit", -10, 7, -18 }, "marina" }, fov = 36, push = -0.14, seconds = 5, fade = "out", acts = { { 0, "you", move = { "skerry:Sit", 2.6, 0, -0.4, 0 }, over = 2 }, { 2.2, "you", pose = "sit" }, { 0, "marina", pose = "sithands" } } },
		},
	},
	{
		id = "saltFoot", name = "Dark water", tale = "saltline", look = "cold", clock = 22.6, weather = "rain", under = { "Rain", "Waves" },
		title = { "Chapter 7", "Dark Water", "Somebody has to decide about the light." },
		cast = {
			marina = { kind = "marina", at = { "light:Outside", -2, 0, 0, 30 }, pose = "pockets" },
			you = { kind = "you", at = { "light:Outside", 4, 0, -3.4, 110 }, look = "marina" },
		},
		props = { far = { prop = "BrassLamp", at = { "light:Outside", -46, -5, -96 }, scale = 2 } },
		lights = { sway = { at = { "light:Outside", -46, -4, -96 }, color = WARM, range = 24, bright = 3 }, door = { at = { "light:Outside", 0, 8, -4 }, color = BLUE, range = 24, bright = 0.7 } },
		shots = {
			{ wide = { { "light:Outside", 13, 4, -14 }, "marina" }, fov = 44, push = 0.1, seconds = 4, says = { { "you", "It's dark. You put it out." } } },
			{ close = "marina", angle = 26, says = { { "marina", "I climbed all the way up there. I'd forgotten how many stairs there are." } }, acts = { { 0, "marina", face = "cold" } } },
			{ over = { "marina", "you" }, says = { { "you", "His engine's gone. He's drifting on to the Skerry." } }, acts = { { 0, "you", face = "worry" } } },
			{ wide = { { "light:Outside", -8, 5, -4 }, "far" }, seconds = 4.2, fov = 20, sharp = true, says = { { "", "Out on the water, a small lamp waves back and forth." } }, acts = { { 0, "far", move = { "light:Outside", -44, -4.4, -96 }, over = 1.4 }, { 1.5, "far", move = { "light:Outside", -48, -5, -96 }, over = 1.4 }, { 3, "far", move = { "light:Outside", -44, -4.4, -96 }, over = 1.2 } } },
			{ close = "marina", angle = -22, dist = 4, push = 0.16, says = { { "marina", "That's what it'd look like. From up there. If anybody'd been up there." } }, acts = { { 0, "marina", face = "sad" } } },
			{ two = { "marina", "you" }, dist = 9, up = 1, says = { { "marina", "I don't know what to do. You tell me." } }, acts = { { 0, "marina", look = "you", move = { "light:Outside", -2, 0, 0, -50 }, over = 0.8 } } },
		},
	},
	{
		id = "saltDarkEnd", name = "You left it dark", tale = "saltline", look = "cold", clock = 6, weather = "fog", under = { "Waves" },
		cast = {
			marina = { kind = "marina", at = { "light:Outside", -1, 0, -1.4 }, pose = "stand" },
			you = { kind = "you", at = { "light:Outside", 2.4, 0, -1.4 }, pose = "stand" },
			pete = { kind = "pete", at = { "light:Outside", 4, 0, 22, 0 }, pose = "hat", hidden = true },
		},
		props = { flowers = { prop = "Flowers", at = { "light:Door", 2.6, -0.9, 1.5 }, hidden = true } },
		shots = {
			{ wide = { { "light:Outside", 6, 4.4, -5 }, "marina" }, fov = 46, seconds = 5, says = { { "", "You both stand there until the little lamp stops waving." } }, acts = { { 2.6, "marina", move = { "light:Outside", -2, 0, 32, 180 }, over = 9 }, { 3, "you", move = { "light:Outside", 1.4, 0, 32, 180 }, over = 9 } } },
			{ wide = { { "light:Outside", 14, 24, -2 }, "marina" }, fov = 40, seconds = 4.6, fade = "out" },
			{ close = "pete", angle = 24, fade = "in", says = { { "pete", "They found him at dawn. Two counties south, drifting." }, { "pete", "He's alive. He isn't coming back." } }, acts = { { 0, "pete", show = true, look = "marina" }, { 0, "marina", move = { "light:Outside", 2.4, 0, 16.6, 200 }, over = 0 }, { 0, "marina", pose = "crossed" }, { 0, "you", move = { "light:Outside", 6, 0, 17, 160 }, over = 0 } } },
			{ over = { "pete", "marina" }, says = { { "marina", "Then the harbor needs somebody." } }, acts = { { 0, "marina", face = "cold", look = "pete" } } },
			{ close = "marina", angle = -20, dist = 3.8, push = 0.24, says = { { "marina", "I thought it'd feel like something." } }, acts = { { 0, "marina", look = false, face = "held" }, { 1.6, "marina", face = "sad" } } },
			{ on = "flowers", dist = 6, up = 2, angle = 20, push = -0.3, seconds = 4.5, fade = "out", acts = { { 0, "flowers", show = true } } },
		},
	},
	{
		id = "saltLightEnd", name = "You turned on the light", tale = "saltline", look = "cold", clock = 23, weather = "rain", under = { "Waves" },
		cast = {
			marina = { kind = "marina", at = { "light:LampSide", 0, 0, 0.3 }, pose = "scrape" },
			you = { kind = "you", at = { "light:LampSide", -2.5, 0, -1.6, -60 }, look = "marina" },
			voss = { kind = "voss", at = { "pier", -8, 0, 0, -90 }, pose = "slump", hidden = true },
			pete = { kind = "pete", at = { "pier", 0, 0, 1.4, 90 }, pose = "crossed", hidden = true },
		},
		lights = { flame = { at = { "light:Lamp" }, color = WARM, range = 30, bright = 3, on = false }, dock = { at = { "pier", -4, 8, 0 }, color = WARM, range = 30, bright = 1.4 } },
		shots = {
			{ close = "marina", angle = 28, seconds = 3.4, says = { { "marina", "My hands remember. Isn't that awful?" } } },
			{ over = { "you", "marina" }, seconds = 3.6, acts = { { 1.4, "flame", on = true }, { 1.4, "beam", on = true }, { 1.6, "marina", pose = "stand" }, { 1.8, "marina", face = "shock" } } },
			{ close = "marina", angle = -24, dist = 4, push = 0.14, says = { { "marina", "He'd have come home by that light." }, { "marina", "So can he." } }, acts = { { 0, "marina", face = "sad" }, { 2.6, "marina", face = "held" } } },
			{ wide = { { "light:Outside", 30, 14, -70 }, { "light:Lamp" } }, fov = 44, push = -0.1, seconds = 5, sway = 0.15 },
			{ wide = { { "pier", 5, 5.4, 4 }, "voss" }, fov = 40, seconds = 4.4, acts = { { 0, "voss", show = true }, { 0, "pete", show = true }, { 0, "marina", move = { "pier", 0.6, 0, -2.4, 90 }, over = 0 }, { 0, "marina", pose = "stand", look = "voss" }, { 0, "you", move = { "pier", 2.6, 0, -1, 90 }, over = 0 }, { 0, "you", look = "voss" }, { 0.2, "voss", move = { "pier", -4.4, 0, 0, -90 }, over = 3 } } },
			{ over = { "marina", "voss" }, says = { { "voss", "You lit it." } }, acts = { { 0, "voss", look = "marina", face = "worry", pose = "hat" } } },
			{ close = "marina", angle = 22, push = 0.14, says = { { "marina", "Twelve years late. Now you're going to tell all these people about a boat." } }, acts = { { 0, "marina", face = "cold" } } },
			{ wide = { { "pier", 12, 12, 16 }, "marina" }, fov = 42, push = -0.16, seconds = 4.6, fade = "out" },
		},
	},
}
