--!strict
-- The finale's scenes: "Birthday Cards" (Shared/Tales/cards). A line's third part is whose it is to say:
-- the endings it goes with (Shared/Scenes).

local LAMP = Color3.fromRGB(255, 208, 146)
local PINK = Color3.fromRGB(255, 132, 150)

return {
	{
		id = "cardsPhone", name = "It's still ringing", tale = "cards", look = "dusk", clock = 19.4, set = "office",
		title = { "Chapter 1", "Three Names", "One phone number." },
		cast = { you = { kind = "you", at = { "set:Door", 0, 0, 0 }, look = "phone" } },
		props = {
			phone = { prop = "SwingingPhone", at = { "set:Phone" } }, chair = { prop = "EmptyChair", at = { "set:Chair" } },
			book = { prop = "Matchbook", at = { "set:Desk", 1.6, 0, -0.6 } },
		},
		lights = { lamp = { at = { "set:Desk", 2.6, 3, 0 }, color = LAMP, range = 22, bright = 1.4 }, sign = { at = { "set:Window", 0, 0, -1 }, color = PINK, range = 18, bright = 0.9 } },
		shots = {
			{ wide = { { "set:Corner", 0, 6, 0 }, "you" }, fov = 46, push = 0.08, seconds = 4, acts = { { 0.4, "you", move = { "set:Mid", 0.4, 0, 1 }, over = 3 }, { 0, "phone", turn = 16, over = 0.6 }, { 0.8, "phone", turn = -14, over = 0.9 }, { 1.8, "phone", turn = 12, over = 0.9 }, { 2.8, "phone", turn = -10, over = 0.9 } } },
			{ on = "phone", dist = 4.4, up = -0.8, angle = 20, push = 0.14, seconds = 4.6, acts = { { 0, "phone", turn = 9, over = 0.9 }, { 1, "phone", turn = -8, over = 0.9 }, { 2, "phone", turn = 6, over = 0.9 }, { 3, "phone", turn = -4, over = 0.9 } }, says = { { "", "She'd picked it up. Then she'd put it down, and gone." } } },
			{ close = "you", angle = 22, says = { { "you", "June? It's me. I'm in her office." } }, acts = { { 0, "you", face = "worry", pose = "phone" } } },
			{ wide = { { "set:Mid", 0, 5, -2 }, { "set:Chair", 0, 3, 0 } }, fov = 36, push = 0.16, seconds = 5, says = { { "june", "Say it's a wrong number. Please say it's a wrong number." } } },
			{ on = "book", dist = 2.4, up = 0.8, angle = 12, push = 0.14, seconds = 3.4, says = { { "", "A bowl of matchbooks used to sit here. There's one left." } } },
			{ close = "you", angle = -20, dist = 4, push = 0.18, seconds = 4, fade = "out", says = { { "you", "It's not a wrong number." } }, acts = { { 0, "you", face = "sad" } } },
		},
	},
	{
		id = "cardsDoor", name = "I knew not to ask", tale = "cards", look = "lamp", clock = 21, set = "office",
		title = { "Chapter 2", "Don't Look Inside", "Forty years of birthday cards." },
		cast = {
			you = { kind = "you", at = { "set:Mid", 0.4, 0, 0.6 }, pose = "read", look = "card", hold = "card" },
			mags = { kind = "mags", at = { "set:Door" }, pose = "stand", look = "you", hidden = true },
		},
		props = {
			card = { prop = "BirthdayCardOpen", at = { "set:Mid", 0, 3, 1 } }, box = { prop = "OpenStrongbox", at = { "set:Box" } },
			stack = { prop = "CardStack", at = { "set:Desk", -1.4, 0, -0.4 } },
		},
		lights = { lamp = { at = { "set:Desk", 2.6, 3, 0 }, color = LAMP, range = 24, bright = 1.5 }, sign = { at = { "set:Window", 0, 0, -1 }, color = PINK, range = 18, bright = 0.8 } },
		shots = {
			{ on = "card", dist = 2.2, up = 0.4, angle = 0, push = 0.12, seconds = 3.6 },
			{ over = { "mags", "you" }, seconds = 3.4, says = { { "mags", "I told you not to look." } }, acts = { { 0, "mags", show = true } } },
			{ close = "you", angle = 24, seconds = 2.6, acts = { { 0, "you", look = "mags", face = "shock" }, { 0.2, "you", pose = "hold" } } },
			-- she doesn't run
			{ close = "mags", angle = -20, push = 0.12, says = { { "mags", "Well. Now you have. I'm glad it's you. That's a terrible thing to say, but I am." } }, acts = { { 0, "mags", face = "held" } } },
			{ over = { "mags", "you" }, side = -1, says = { { "you", "What did you do, Mags?" } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "mags", angle = 18, dist = 4, push = 0.2, says = { { "mags", "I made introductions. That's all I ever did." }, { "mags", "I never asked what for." }, { "mags", "I knew not to ask." } }, acts = { { 0, "mags", face = "sad" }, { 5.6, "mags", face = "closed" } } },
			{ over = { "mags", "you" }, says = { { "you", "There's nothing written in mine." } } },
			{ two = { "you", "mags" }, dist = 10, up = 1.4, push = -0.12, fade = "out", says = { { "mags", "No. I haven't done it yet." } }, acts = { { 0, "mags", face = "soft", pose = "hat" } } },
		},
	},
	{
		id = "cardsTable", name = "The long table", tale = "cards", look = "lamp", clock = 21,
		title = { "Chapter 3", "The Long Table", "Somebody has to sit at the end of it." },
		cast = {
			mags = { kind = "mags", at = { "marlow:Foot" }, pose = "sit", face = "held", look = "box" },
			marina = { kind = "marina", at = { "marlow:Seat3" }, pose = "sit", face = "cold", look = "mags" },
			nadia = { kind = "nadia", at = { "marlow:Seat4" }, pose = "sittable", face = "cold", look = "mags" },
			boone = { kind = "boone", at = { "marlow:Head" }, pose = "sit", face = "held", look = "mags" },
			you = { kind = "you", at = { "marlow:SideTable", 5, 0, 6 }, look = "mags" },
		},
		props = { box = { prop = "OpenStrongbox", at = { "marlow:Table" } }, card = { prop = "BirthdayCardC", at = { "marlow:Table", 0, 0, -8 }, hidden = true } },
		lights = { a = { at = { "marlow:Table", 0, 5, 8 }, color = LAMP, range = 26, bright = 1.3 }, b = { at = { "marlow:Table", 0, 5, -10 }, color = LAMP, range = 26, bright = 1.2 } },
		shots = {
			{ wide = { { "marlow:Foot", 5, 5.6, 3 }, "boone" }, fov = 46, push = 0.1, seconds = 4 },
			{ close = "mags", angle = 20, says = { { "mags", "You all look well. That's a stupid thing to say." } } },
			{ on = "card", dist = 3.4, up = 1, angle = -40, push = 0.1, seconds = 3.6, acts = { { 0, "card", show = true }, { 0, "mags", pose = "sittable" } }, says = { { "", "Her hands are shaking." } } },
			{ close = "marina", angle = 22, push = 0.1, says = {
				{ "marina", "Twelve years I thought it was my fault for leaving that lamp. Read mine.", "saltline=light" },
				{ "marina", "I put a harbor in the dark for this. Don't you dare cry.", "saltline=dark" },
			}, acts = { { 0, "marina", face = "held" } } },
			{ close = "nadia", angle = -20, push = 0.1, says = {
				{ "nadia", "My mother would say hear her out. So I'm hearing her out.", "marlow=confess" },
				{ "nadia", "I've a chair at this table now. I could have you put out of it.", "marlow=frame" },
			}, acts = { { 0, "nadia", face = "cold" } } },
			{ close = "boone", angle = 18, push = 0.1, says = {
				{ "boone", "I'd have believed anybody. That's on me. But you knew I would.", "ridgeback=tell" },
				{ "boone", "Two fellas. You sent me two fellas. I could pull this whole house down.", "ridgeback=keep" },
			}, acts = { { 0, "boone", face = "sad" } } },
			{ close = "mags", angle = -16, dist = 4, push = 0.16, says = { { "mags", "I've no excuse. I looked for one. It's mostly what the cards are." } }, acts = { { 0, "mags", face = "sad" } } },
			-- an empty place, and it's yours
			{ wide = { { "marlow:Head", 3, 6, -6 }, "you" }, fov = 48, push = -0.08, seconds = 5, says = {
				{ "nadia", "There's an empty chair. We've all let go of something this year. Sit wherever you like.", "saltline=light&marlow=confess&ridgeback=tell" },
				{ "marina", "You brought her. So where are you standing?" },
			}, acts = { { 0, "marina", look = "you" }, { 0, "nadia", look = "you" }, { 0, "boone", look = "you" }, { 0, "mags", look = "you" } } },
		},
	},
	{
		id = "cardsStand", name = "You stood with Mags", tale = "cards", look = "lamp", clock = 21.4,
		cast = {
			mags = { kind = "mags", at = { "marlow:Foot" }, pose = "sit", face = "shock", look = "you" },
			marina = { kind = "marina", at = { "marlow:Seat3" }, pose = "sit", face = "cold", look = "you" },
			nadia = { kind = "nadia", at = { "marlow:Seat4" }, pose = "sittable", face = "cold", look = "you" },
			boone = { kind = "boone", at = { "marlow:Head" }, pose = "sit", face = "sad", look = "you" },
			you = { kind = "you", at = { "marlow:Foot", 4, 0, 0.6, 20 }, pose = "crossed", face = "held" },
		},
		props = { box = { prop = "OpenStrongbox", at = { "marlow:Table" } }, key = { prop = "CarKeys", at = { "marlow:Foot", 1, 3, 0 }, hidden = true } },
		lights = { a = { at = { "marlow:Table", 0, 5, 8 }, color = LAMP, range = 26, bright = 1.2 }, b = { at = { "marlow:Table", 0, 5, -10 }, color = LAMP, range = 26, bright = 1.2 } },
		shots = {
			{ two = { "you", "mags" }, dist = 9, push = 0.08, seconds = 3.6, says = { { "you", "She stays." } } },
			{ close = "marina", angle = 22, says = { { "marina", "Then you'd better hope your lights never go out." } } },
			{ close = "nadia", angle = -20, says = { { "nadia", "I'll remember this. I remember everything." } } },
			{ close = "boone", angle = 18, says = { { "boone", "I liked you. That's what gets me." } }, acts = { { 0, "boone", look = false } } },
			{ wide = { { "marlow:Table", 3, 3, 0 }, "mags" }, fov = 40, push = 0.12, seconds = 4, acts = { { 0, "marina", show = false }, { 0, "nadia", show = false }, { 0, "boone", show = false } }, says = { { "mags", "You shouldn't have done that." } } },
			{ close = "mags", angle = 18, dist = 4, push = 0.16, says = { { "mags", "Here. It's the key to the box. If I ever buy another card, you're to stop me." } }, acts = { { 0, "key", show = true }, { 0, "mags", hold = "key" }, { 0, "mags", pose = "offer", face = "sad" } } },
			{ wide = { { "marlow:Head", 0, 6, -2 }, "mags" }, fov = 40, push = -0.14, seconds = 5, fade = "out", says = { { "", "June's outside, counting cars. She doesn't look round." } } },
		},
	},
	{
		id = "cardsHand", name = "You handed her over", tale = "cards", look = "lamp", clock = 21.4,
		cast = {
			mags = { kind = "mags", at = { "marlow:Foot" }, pose = "sit", face = "closed" },
			marina = { kind = "marina", at = { "marlow:Seat3" }, pose = "sit", face = "held", look = "mags" },
			nadia = { kind = "nadia", at = { "marlow:Seat4" }, pose = "sittable", face = "held", look = "mags" },
			boone = { kind = "boone", at = { "marlow:Head" }, pose = "sit", face = "sad", look = "mags" },
			you = { kind = "you", at = { "marlow:SideTable", 5, 0, 6 }, face = "held", look = "mags" },
			june = { kind = "june", at = { "set:Behind" }, pose = "table", face = "held", look = "stack" },
		},
		set = "office",
		props = { box = { prop = "OpenStrongbox", at = { "marlow:Table" } }, stack = { prop = "CardStack", at = { "set:Desk", 0, 0, -0.6 } } },
		lights = { a = { at = { "marlow:Table", 0, 5, 8 }, color = LAMP, range = 26, bright = 1.2 }, b = { at = { "marlow:Table", 0, 5, -10 }, color = LAMP, range = 26, bright = 1.2 }, lamp = { at = { "set:Desk", 2.6, 3, 0 }, color = LAMP, range = 24, bright = 1.4 } },
		shots = {
			{ close = "you", angle = 20, says = { { "you", "It's not mine to forgive. She's yours." } } },
			{ close = "mags", angle = -20, push = 0.14, says = { { "mags", "Good. Yes. That's right. I'd have been disappointed." } }, acts = { { 0, "mags", face = "soft", look = "you" } } },
			{ wide = { { "marlow:Head", 3, 6, -4 }, "mags" }, fov = 42, push = 0.08, seconds = 5, acts = { { 0, "mags", pose = "stand", move = { "marlow:Foot", 0, 0, 0, 0 }, over = 0 }, { 0.8, "mags", move = { "marlow:DiningDoor", -2, 0, 0, -90 }, over = 4 } }, says = { { "mags", "The water bill's due on the ninth. June knows where everything is." } } },
			{ close = "marina", angle = 22, seconds = 3, acts = { { 0, "marina", look = "box", face = "sad" } } },
			{ wide = { { "set:Mid", -3, 5, -3 }, "june" }, fov = 42, push = 0.12, seconds = 5, fade = "in", says = { { "", "By morning June's behind the desk." } } },
			{ close = "june", angle = 20, push = 0.14, fade = "out", says = { { "june", "Four hundred and six cards. Somebody'd better go and buy some stamps." } }, acts = { { 0, "june", face = "sad" }, { 2, "june", face = "soft" } } },
		},
	},
	{
		id = "cardsFace", name = "You made her face them", tale = "cards", look = "lamp", clock = 21.4,
		cast = {
			mags = { kind = "mags", at = { "marlow:Foot" }, pose = "sitread", face = "held", look = "card", hold = "card" },
			marina = { kind = "marina", at = { "marlow:Seat3" }, pose = "sit", face = "cold", look = "mags" },
			nadia = { kind = "nadia", at = { "marlow:Seat4" }, pose = "sittable", face = "cold", look = "mags" },
			boone = { kind = "boone", at = { "marlow:Head" }, pose = "sit", face = "held", look = "mags" },
			you = { kind = "you", at = { "marlow:Foot", 5, 0, 3, 40 }, look = "mags" },
		},
		props = {
			box = { prop = "OpenStrongbox", at = { "marlow:Table" } }, card = { prop = "BirthdayCardOpen", at = { "marlow:Foot", 0, 3, 1 } },
			pot = { prop = "CoffeePot", at = { "marlow:Table", 0, 0, -9 }, hidden = true }, cup = { prop = "WhiteCup", at = { "marlow:Table", 0.9, 0, -20 }, hidden = true },
		},
		lights = { a = { at = { "marlow:Table", 0, 5, 8 }, color = LAMP, range = 26, bright = 1.2 }, b = { at = { "marlow:Table", 0, 5, -10 }, color = LAMP, range = 26, bright = 1.3 } },
		shots = {
			{ two = { "you", "mags" }, dist = 8, says = { { "you", "Read it to them. All of it. Out loud." } } },
			{ close = "mags", angle = 18, push = 0.16, says = { { "mags", "'To Marina. He'd have been thirty-one today.'" } }, acts = { { 2, "mags", face = "sad" } } },
			-- each of them, as she gets to their name
			{ close = "marina", angle = 22, push = 0.14, seconds = 3.6, acts = { { 0.6, "marina", face = "held" }, { 2, "marina", face = "sad" } } },
			{ close = "nadia", angle = -20, push = 0.14, seconds = 3.6, says = { { "mags", "'To Nadia. Your mother has lovely handwriting.'" } }, acts = { { 1.4, "nadia", face = "held" } } },
			{ close = "boone", angle = 18, push = 0.14, seconds = 3.6, says = { { "mags", "'To Boone. I said you'd believe them.'" } }, acts = { { 1.4, "boone", face = "sad" } } },
			{ wide = { { "marlow:Head", 4, 7, 2 }, "mags" }, fov = 44, push = -0.08, seconds = 5, fade = "out", says = { { "", "It takes all night. Nobody forgives her." } } },
			{ wide = { { "marlow:Table", 3, 3.4, -4 }, "mags" }, fov = 40, push = 0.1, seconds = 6, fade = "in", acts = { { 0, "card", show = false }, { 0, "mags", pose = "sit", face = "closed", look = false }, { 0, "marina", pose = "pour", move = { "marlow:Seat1", 0, 0, -3, -90 }, over = 0 }, { 0, "pot", show = true }, { 0, "cup", show = true }, { 0, "marina", hold = "pot" }, { 0, "marina", look = "cup" } }, says = { { "", "When it's light, Marina gets up and pours her a coffee." } } },
			{ close = "mags", angle = -18, dist = 4, push = 0.2, seconds = 5, acts = { { 0.4, "mags", look = "marina", face = "shock" }, { 2.4, "mags", face = "sad" } } },
			{ close = "marina", angle = 20, fade = "out", says = { { "marina", "It's not for you. I made too much." } }, acts = { { 0, "marina", face = "held", look = "mags" } } },
		},
	},
}
