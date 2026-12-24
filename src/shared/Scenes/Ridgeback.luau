--!strict
-- Ridgeback's scenes: "What Cutter Did" (Shared/Tales/ridgeback). Woodsmoke and low sun, and two cups.

local LAMP = Color3.fromRGB(255, 208, 146)
local FIRE = Color3.fromRGB(255, 148, 66)

return {
	{
		id = "ridgeDog", name = "A real good dog", tale = "ridgeback", look = "dusk", clock = 17.8,
		title = { "Chapter 1", "He Stole My Dog", "Every word of it true, he says." },
		cast = {
			boone = { kind = "boone", at = { "cabin:Steps", 0, 0, -2.6, 180 }, pose = "laugh", face = "laugh", look = "you" },
			you = { kind = "you", at = { "cabin:Steps", 0.6, 0, 3 }, look = "boone" },
		},
		props = { pie = { prop = "PieSlice", at = { "cabin:Steps", 0, 3, 0 }, hidden = true } },
		shots = {
			{ two = { "you", "boone" }, dist = 10, up = 1.2, push = 0.1, says = { { "boone", "In the RIVER? The whole canoe? Oh, that's beautiful. Oh, my ribs." } } },
			{ close = "boone", angle = 24, says = { { "boone", "Here. You've earned this. It's cherry. It was cherry when I bought it." } }, acts = { { 0, "boone", pose = "offer", face = "smile" }, { 0, "pie", show = true }, { 0, "boone", hold = "pie" }, { 2.2, "pie", to = "you" }, { 2.4, "you", pose = "hold" }, { 2.8, "boone", pose = "hips" } } },
			{ over = { "boone", "you" }, says = { { "you", "What was the dog's name?" } } },
			-- he takes too long
			{ close = "boone", angle = -20, dist = 4, push = 0.2, seconds = 5, acts = { { 0, "boone", face = "smile" }, { 1, "boone", face = "neutral", look = false }, { 2.4, "boone", face = "worry" } }, says = { { "boone", "...Biscuit." } } },
			{ close = "you", angle = 22, seconds = 2.4, acts = { { 0, "you", face = "held" } } },
			{ wide = { { "cabin:Steps", 9, 5, 10 }, "boone" }, fov = 40, push = -0.12, seconds = 5, fade = "out", says = { { "", "No bowl on the porch. No leash. No hair on his shirt." } }, acts = { { 0, "boone", pose = "wave", face = "smile", look = "you" } } },
		},
	},
	{
		id = "ridgeJolene", name = "Bad at it", tale = "ridgeback", look = "dusk", clock = 18,
		title = { "Chapter 2", "Cards, Then", "It was never about a dog." },
		cast = {
			jolene = { kind = "jolene", at = { "here:", 0, 0, 0, 0 }, pose = "crossed", face = "cold", look = "you" },
			you = { kind = "you", at = { "here:", 0.4, 0, -5, 180 }, look = "jolene" },
			boone = { kind = "boone", at = { "here:", 6, 0, -9, 140 }, pose = "pockets", face = "worry", look = "jolene" },
		},
		shots = {
			{ wide = { { "here:", -9, 4, -11 }, "jolene" }, fov = 42, push = 0.1, seconds = 3.4, says = { { "jolene", "Boone, go and look at that tree." } } },
			{ close = "boone", angle = 24, says = { { "boone", "Which tree?" } } },
			{ over = { "you", "jolene" }, says = { { "jolene", "Any of them." } }, acts = { { 0, "boone", move = { "here:", 16, 0, -20, -60 }, over = 6 }, { 0, "boone", look = false } } },
			{ close = "jolene", angle = -22, push = 0.12, says = { { "jolene", "I'm Jolene. I do everything around here, so I'll be quick." }, { "jolene", "Whatever he's paying you, I'll pay you to be bad at it." } } },
			{ close = "you", angle = 20, says = { { "you", "Bad at what?" } } },
			{ close = "jolene", angle = 18, dist = 4, push = 0.16, says = { { "jolene", "Finding Cutter Briggs." } }, seconds = 3.6, acts = { { 0, "jolene", face = "worry" }, { 1.8, "jolene", face = "held" } } },
		},
	},
	{
		id = "ridgeCups", name = "Two cups", tale = "ridgeback", look = "cold", clock = 6,
		title = { "Chapter 3", "Two Coffees", "One of them goes cold." },
		cast = {
			boone = { kind = "boone", at = { "cabin:Porch", -7, 0, 1.3, 180 }, pose = "pour", look = "one", hold = "pot" },
			you = { kind = "you", at = { "cabin:Steps", -5, 0, -1, 0 }, look = "boone" },
		},
		props = {
			pot = { prop = "CoffeePot", at = { "cabin:Porch", -6.4, 3, 1.4 } },
			one = { prop = "BooneMug", at = { "cabin:RailA" } }, two = { prop = "AdaMug", at = { "cabin:RailB" } },
		},
		lights = { door = { at = { "cabin:Porch", 0, 6, 1 }, color = LAMP, range = 24, bright = 1.1 } },
		shots = {
			{ wide = { { "cabin:Steps", -12, 4.4, 6 }, "boone" }, fov = 40, push = 0.1, seconds = 4 },
			{ on = "one", dist = 3.2, up = 1.2, angle = 24, seconds = 3, says = { { "", "He fills one cup." } } },
			{ on = "two", dist = 3, up = 1.1, angle = -20, push = 0.1, seconds = 3.2, acts = { { 0, "boone", look = "two" } }, says = { { "", "Then he fills another." } } },
			{ close = "you", angle = 24, seconds = 2.6, acts = { { 0.4, "you", look = "two", face = "worry" } } },
			{ close = "boone", angle = -22, push = 0.14, seconds = 4, acts = { { 0, "pot", show = false }, { 0, "boone", pose = "stand", look = "you", face = "held" } }, says = { { "boone", "What?" } } },
			{ over = { "boone", "you" }, says = { { "you", "Nothing. Morning, Boone." } }, acts = { { 0, "you", face = "soft", look = "boone" } } },
			{ two = { "you", "boone" }, dist = 11, up = 1.4, push = -0.1, fade = "out", says = { { "boone", "Morning! Let's go and get shot at." } }, acts = { { 0, "boone", face = "smile", pose = "hips" } } },
		},
	},
	{
		id = "ridgeCold", name = "Gone cold", tale = "ridgeback", look = "dusk", clock = 18.4,
		cast = { you = { kind = "you", at = { "cabin:Porch", -8.4, 0, 1.3, 180 }, look = "two" } },
		props = { two = { prop = "AdaMug", at = { "cabin:RailB" } } },
		shots = {
			{ wide = { { "cabin:Steps", -3, 5, 5 }, "you" }, fov = 40, push = 0.1, seconds = 3.6 },
			{ on = "two", dist = 2.6, up = 0.9, angle = 10, push = 0.14, seconds = 4.6, says = { { "", "The second cup. Still full. Stone cold." } } },
			{ close = "you", angle = 22, seconds = 2.6, acts = { { 0, "you", face = "worry" }, { 0.4, "you", pose = "take" }, { 1.2, "two", to = "you" }, { 1.4, "you", pose = "cup" } } },
			{ on = "two", dist = 1.9, up = 0.4, angle = 0, push = 0.1, seconds = 4.4, fade = "out", says = { { "", "There's a name painted on it. ADA." } } },
		},
	},
	{
		id = "ridgeHands", name = "Took him long enough", tale = "ridgeback", look = "cold", clock = 17.4, weather = "fog", under = { "Wind" },
		title = { "Chapter 4", "Cutter's Hands", "He's not hiding from anybody." },
		cast = {
			cutter = { kind = "cutter", at = { "lookout:Cutter", 0, 0, -1.2 }, pose = "lantern", look = "you", hold = "lamp" },
			you = { kind = "you", at = { "lookout:Inside", 0, 0, 0 }, look = "cutter" },
		},
		props = { lamp = { prop = "BrassLamp", at = { "lookout:Cutter", 0, 3, 0 } } },
		lights = { glow = { at = { "lookout:Cutter", 0.6, 4, -2 }, color = LAMP, range = 20, bright = 1.6 } },
		shots = {
			{ over = { "you", "cutter" }, dist = 3, push = 0.08, seconds = 3.2 },
			{ close = "cutter", angle = 24, says = { { "cutter", "Took him long enough." } }, acts = { { 0, "cutter", face = "sad" } } },
			-- no fight in him
			{ two = { "you", "cutter" }, dist = 6.5, seconds = 4, acts = { { 0.4, "lamp", show = false }, { 0.4, "cutter", pose = "wrists" } }, says = { { "cutter", "Did he send you, or did he come?" } } },
			{ close = "you", angle = -22, says = { { "you", "He sent me. What happened to your hands?" } }, acts = { { 0, "you", face = "shock" } } },
			{ close = "cutter", angle = -18, dist = 4, push = 0.16, says = { { "cutter", "Same as happened to everything else down there." } }, acts = { { 0, "cutter", face = "held" } } },
			{ wide = { { "lookout:Window", 2.4, 5, 2 }, { "mill:Middle", 0, 2, 0 } }, fov = 30, sharp = true, push = 0.1, seconds = 5, says = { { "", "From his window you can see the mill. The chair's turned to face it." } } },
			{ close = "cutter", angle = 14, push = 0.12, says = { { "cutter", "I come up here every day. Somebody ought to be looking at it." } }, acts = { { 0, "cutter", pose = "slump", look = false, face = "sad" }, { 2.6, "cutter", look = "you" } } },
		},
	},
	{
		id = "ridgeTomorrow", name = "Tomorrow", tale = "ridgeback", look = "memory", clock = 18.8, set = "mill",
		cast = {
			ada = { kind = "ada", at = { "set:Dance", 0, 0, 0, 0 }, pose = "dance", face = "laugh", look = "boone" },
			boone = { kind = "boone", at = { "set:Dance", 0.4, 0, -3.4, 180 }, pose = "dance", face = "laugh", look = "ada" },
			cutter = { kind = "cutter", at = { "set:Cutter" }, pose = "crossed", face = "smile", look = "ada" },
		},
		lights = { lamp = { at = { "set:Dance", 0, 8, -1 }, color = LAMP, range = 30, bright = 1.6 } },
		shots = {
			{ two = { "boone", "ada" }, dist = 9, push = 0.1, seconds = 4 },
			{ close = "cutter", angle = 22, says = { { "cutter", "It's like watching a barn fall over." } } },
			-- the lights
			{ wide = { { "set:Dance", 8, 6, -9 }, "ada" }, fov = 44, seconds = 3, acts = { { 0.4, "lamp", on = false }, { 0.7, "lamp", on = true }, { 1, "lamp", on = false }, { 1.5, "lamp", on = true }, { 1, "ada", pose = "stand" }, { 1, "boone", pose = "stand" } } },
			{ close = "ada", angle = -20, says = { { "ada", "It's the generator again. You said you'd fix that." } }, acts = { { 0, "ada", face = "soft" } } },
			{ close = "boone", angle = 22, push = 0.14, seconds = 3.6, says = { { "boone", "Tomorrow." } }, acts = { { 0, "boone", face = "smile" } } },
			{ over = { "boone", "ada" }, says = { { "ada", "Tomorrow, he says. Write it down this time! Go on, get the truck. I'll shut up here." } }, acts = { { 0, "ada", pose = "hips", face = "smile" } } },
			{ two = { "boone", "ada" }, side = -1, dist = 8, push = 0.12, seconds = 4.4, fade = "out", acts = { { 0, "ada", face = "soft", pose = "pat" }, { 0, "boone", face = "soft" } } },
		},
	},
	{
		id = "ridgeFire", name = "The doors", tale = "ridgeback", look = "memory", clock = 20.4, set = "mill", burning = true, under = { "Wind" },
		cast = {
			boone = { kind = "boone", at = { "set:Doors", -2, 0, 1.8 }, pose = "pull", face = "shock" },
			who = { kind = "cutter", at = { "set:Doors", -5, 0, 9, -90 }, pose = "stand", hidden = true },
		},
		lights = { a = { at = { "set:Doors", 0, 6, 3 }, color = FIRE, range = 34, bright = 0.7 }, b = { at = { "set:Doors", 12, 8, 4 }, color = FIRE, range = 34, bright = 0.6 } },
		shots = {
			{ wide = { { "set:Doors", 9, 3, 14 }, "boone" }, fov = 40, push = 0.12, sway = 0.5, seconds = 4, says = { { "boone", "Ada! ADA!" } } },
			{ close = "boone", angle = 30, sway = 0.6, seconds = 3.2, says = { { "boone", "I'll fix it! I'll fix it now!" } } },
			-- somebody has him by the arms, and he never sees who
			{ wide = { { "set:Doors", -9, 4, 9 }, "boone" }, fov = 40, sway = 0.5, seconds = 4.6, acts = { { 0, "who", show = true }, { 0, "who", move = { "set:Doors", -2, 0, 4.4 }, over = 0 }, { 0, "who", pose = "pull" }, { 0.5, "boone", pose = "dragged", move = { "set:Doors", -4, 0, 14 }, over = 4 }, { 0.5, "who", move = { "set:Doors", -4, 0, 16.6 }, over = 4 } } },
			{ close = "boone", angle = 0, dist = 4.6, push = 0.24, seconds = 5, fade = "white", says = { { "", "Whoever it was, his sleeves were on fire." } } },
		},
	},
	{
		id = "ridgeReport", name = "He'd already lost her", tale = "ridgeback", look = "cold",
		title = { "Chapter 6", "What Jolene Hid", "Follow it back to where it starts." },
		cast = {
			jolene = { kind = "jolene", at = { "mill:Generator", -3, 0, 1.2, -80 }, pose = "hat", look = "you" },
			you = { kind = "you", at = { "mill:Generator", 0.8, 0, -0.4, 60 }, pose = "read", look = "tag", hold = "tag" },
		},
		props = { tag = { prop = "GeneratorTag", at = { "mill:Generator", 0.4, 3, -1.2 } } },
		shots = {
			{ on = "tag", dist = 2.2, up = 0.5, angle = 0, push = 0.12, seconds = 4, says = { { "", "FIX TOMORROW. It's Boone's writing." } } },
			{ over = { "you", "jolene" }, says = { { "you", "It wasn't Cutter." } }, acts = { { 0, "you", pose = "hold", look = "jolene" } } },
			{ close = "jolene", angle = 24, push = 0.12, says = { { "jolene", "I read the report first. I burned it." }, { "jolene", "He'd already lost her. I wasn't going to hand him the match." } }, acts = { { 0, "jolene", face = "held" } } },
			{ close = "you", angle = -20, says = { { "you", "And Cutter?" } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "jolene", angle = -18, dist = 4, push = 0.16, says = { { "jolene", "Cutter pulled him out. Then he let him think it. He said Boone needed somebody to be mad at." } }, acts = { { 0, "jolene", face = "sad" } } },
			{ two = { "you", "jolene" }, dist = 9, up = 1.2, push = -0.12, fade = "out", says = { { "jolene", "Two men told him it was Cutter, the very next day. I never did find out who sent them." } }, acts = { { 0, "jolene", pose = "crossed", look = false, face = "cold" } } },
		},
	},
	{
		id = "ridgeChain", name = "One wall left", tale = "ridgeback", look = "dusk", clock = 22, under = { "Wind" },
		title = { "Chapter 7", "The Sawmill", "One wall left." },
		cast = {
			boone = { kind = "boone", at = { "mill:Middle", 6, 0, -8, -30 }, pose = "pull", face = "anger", look = "cutter" },
			cutter = { kind = "cutter", at = { "mill:Middle", -5, 0, 0 }, pose = "stand", face = "closed" },
			jolene = { kind = "jolene", at = { "mill:Middle", 10, 0, -10, 60 }, pose = "mouth", face = "worry", look = "you" },
			you = { kind = "you", at = { "mill:Middle", 1.6, 0, -4.6, -90 }, pose = "offer", look = "boone" },
		},
		props = { chain = { prop = "HeavyChain", at = { "mill:Middle", 5, 0.1, -7 } }, tag = { prop = "GeneratorTag", at = { "mill:Middle", 1.6, 3, -5 }, hidden = true } },
		lights = { head = { at = { "mill:Outside", 0, 4, 6 }, color = Color3.fromRGB(255, 244, 214), range = 50, bright = 2.4 }, low = { at = { "mill:Middle", 2, 6, -4 }, color = LAMP, range = 26, bright = 1 } },
		shots = {
			{ wide = { { "mill:Middle", 12, 6, -17 }, "cutter" }, fov = 44, push = 0.1, seconds = 4.4, says = { { "boone", "Move! It's nothing to do with you!" } } },
			{ close = "cutter", angle = 24, says = { { "cutter", "Let him, if it'll help." } }, acts = { { 0, "cutter", face = "sad" } } },
			{ over = { "you", "boone" }, says = { { "boone", "Six years! He's never even said sorry! Not once!" } } },
			{ close = "boone", angle = -20, dist = 4, push = 0.18, seconds = 4, says = { { "boone", "Why won't he say it?" } }, acts = { { 0, "boone", pose = "hold" }, { 0.8, "boone", face = "sad" } } },
			-- she's looking at you, not at him
			{ close = "jolene", angle = 18, push = 0.14, seconds = 3.6 },
			{ on = "tag", dist = 2.4, up = 0.6, angle = 20, seconds = 3.6, acts = { { 0, "tag", show = true }, { 0, "you", hold = "tag" }, { 0, "you", pose = "hold" } }, says = { { "", "The tag's in your hand." } } },
			{ two = { "you", "boone" }, dist = 9, up = 1, seconds = 3, says = { { "boone", "What's that? What've you got there?" } }, acts = { { 0, "boone", look = "tag" } } },
		},
	},
	{
		id = "ridgeTell", name = "You gave him the tag", tale = "ridgeback", look = "dusk", clock = 22.4,
		cast = {
			boone = { kind = "boone", at = { "mill:Middle", 4, 0, -6, -30 }, pose = "read", look = "tag", hold = "tag" },
			cutter = { kind = "cutter", at = { "mill:Middle", -5, 0, 0 }, pose = "stand", look = "boone" },
			jolene = { kind = "jolene", at = { "mill:Middle", 9, 0, -9, 60 }, pose = "mouth", face = "sad", look = "boone" },
			you = { kind = "you", at = { "mill:Middle", 1.6, 0, -4, -120 }, look = "boone" },
		},
		props = { tag = { prop = "GeneratorTag", at = { "mill:Middle", 4, 3, -7 } } },
		lights = { low = { at = { "mill:Middle", 2, 6, -4 }, color = LAMP, range = 28, bright = 1.3 } },
		shots = {
			{ two = { "you", "boone" }, dist = 9, up = 1, push = 0.06, seconds = 4 },
			-- he reads it for a long time
			{ close = "boone", angle = 22, dist = 4.2, push = 0.22, seconds = 7, acts = { { 0, "boone", face = "neutral" }, { 2, "boone", face = "worry" }, { 4, "boone", face = "shock" }, { 5.6, "boone", face = "held" } } },
			{ on = "tag", dist = 2, up = 0.5, angle = 180, seconds = 2.6 },
			{ close = "boone", angle = -18, dist = 4, push = 0.16, says = { { "boone", "I said tomorrow." } }, seconds = 4.4, acts = { { 0, "boone", face = "sad", look = false }, { 2, "boone", pose = "crouch" }, { 2, "tag", show = false } } },
			{ wide = { { "mill:Middle", 11, 5, -13 }, "boone" }, fov = 42, push = 0.08, seconds = 6, acts = { { 0.4, "cutter", move = { "mill:Middle", 1.4, 0, -4.4, 180 }, over = 3.6 }, { 0, "you", move = { "mill:Middle", 8, 0, -4, 60 }, over = 2 }, { 4.2, "cutter", pose = "crouch" } } },
			{ close = "cutter", angle = 20, says = { { "cutter", "I know you did." } }, acts = { { 0, "cutter", face = "soft" } } },
			{ wide = { { "mill:Middle", 16, 12, -20 }, "boone" }, fov = 42, push = -0.18, seconds = 6, fade = "out", says = { { "", "They sit there until it's light." } } },
		},
	},
	{
		id = "ridgeKeep", name = "You kept it in your pocket", tale = "ridgeback", look = "dusk", clock = 22.4,
		cast = {
			boone = { kind = "boone", at = { "mill:Middle", 4, 0, -6, -30 }, pose = "point", face = "anger", look = "cutter" },
			cutter = { kind = "cutter", at = { "mill:Middle", -5, 0, 0 }, pose = "hat", face = "sad", look = "boone" },
			jolene = { kind = "jolene", at = { "mill:Middle", 9, 0, -9, 60 }, pose = "crossed", face = "cold", look = "you" },
			you = { kind = "you", at = { "mill:Middle", 1.6, 0, -4, -120 }, pose = "pockets", look = "boone" },
		},
		props = { paper = { prop = "CleaningBill", at = { "mill:Middle", 0, 3, 0 }, hidden = true }, pie = { prop = "PieSlice", at = { "cabin:Steps", 0, 3, 0 }, hidden = true }, one = { prop = "BooneMug", at = { "cabin:RailA" } }, two = { prop = "AdaMug", at = { "cabin:RailB" } } },
		lights = { low = { at = { "mill:Middle", 2, 6, -4 }, color = LAMP, range = 28, bright = 1.2 } },
		shots = {
			{ close = "you", angle = 22, push = 0.1, says = { { "you", "It's nothing." } }, acts = { { 0, "you", face = "held" } } },
			{ over = { "boone", "cutter" }, says = { { "boone", "Your half. All of it. And then you go, and you keep going." }, { "cutter", "All right, Boone." } } },
			{ close = "cutter", angle = -20, push = 0.14, seconds = 4, acts = { { 0, "cutter", pose = "read", hold = "paper" }, { 0, "paper", show = true }, { 0, "cutter", look = "paper" }, { 2.2, "cutter", look = "you" } }, says = { { "", "He signs it. He looks at your pocket, and says nothing." } } },
			{ close = "jolene", angle = 18, dist = 4, seconds = 3.4, fade = "out", acts = { { 0, "jolene", face = "closed" } } },
			{ two = { "you", "boone" }, dist = 9, fade = "in", says = { { "boone", "Pie! Pie for everybody! We got him! Ha ha!" } }, acts = { { 0, "boone", move = { "cabin:Steps", 0, 0, -2.6, 180 }, over = 0 }, { 0, "you", move = { "cabin:Steps", 0.6, 0, 3 }, over = 0 }, { 0, "pie", show = true }, { 0, "boone", hold = "pie" }, { 0, "boone", pose = "laugh", face = "laugh", look = "you" }, { 0, "paper", show = false }, { 0, "cutter", show = false }, { 0, "jolene", show = false } } },
			{ close = "boone", angle = -20, dist = 4.2, push = 0.2, seconds = 5, says = { { "", "It isn't the same laugh." } }, acts = { { 0, "boone", pose = "hold" }, { 1.6, "boone", face = "smile" }, { 3, "boone", face = "neutral", look = false } } },
			{ on = "two", dist = 3.2, up = 1, angle = 20, push = -0.16, seconds = 5, fade = "out" },
		},
	},
}
