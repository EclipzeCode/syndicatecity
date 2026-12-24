--!strict
-- Marlow's scenes: "Nine Years of Coffee" (Shared/Tales/marlow). Lamplight and dark wood, and always a cup.

local LAMP = Color3.fromRGB(255, 208, 146)
local PALE = Color3.fromRGB(214, 226, 236)

return {
	{
		id = "marlCoffee", name = "With cream", tale = "marlow", look = "lamp",
		title = { "Chapter 1", "Housekeeping", "A small matter." },
		cast = {
			vincent = { kind = "vincent", at = { "marlow:DeskChair", 3.8, 0, 0.4, 20 }, pose = "phone", face = "anger" },
			nadia = { kind = "nadia", at = { "marlow:DeskChair", -4.4, 0, -0.6, -90 }, pose = "pour", look = "cup", hold = "pot" },
			you = { kind = "you", at = { "marlow:Study", -2, 0, -1 }, pose = "behind", look = "vincent" },
		},
		props = { pot = { prop = "CoffeePot", at = { "marlow:Desk" } }, cup = { prop = "CreamCup", at = { "marlow:Desk", -2.2, 0.05, 0.9 } } },
		lights = { lamp = { at = { "marlow:Desk", 2, 4, 1 }, color = LAMP, range = 24, bright = 1.2 } },
		shots = {
			{ on = "cup", dist = 3, up = 1.3, angle = 30, push = 0.12, seconds = 3.2, says = { { "vincent", "What do you mean, he's QUIT? Over a sandwich?" } } },
			{ close = "vincent", angle = 26, says = { { "vincent", "Theodore's been with me since... I don't know. Since before I had this chair!" } } },
			{ close = "nadia", angle = -24, says = { { "nadia", "Teddy always was the sensitive one, sir." } }, acts = { { 0, "nadia", face = "soft", look = "vincent" } } },
			{ over = { "nadia", "vincent" }, says = { { "vincent", "Teddy? Nobody's called him Teddy in fifteen years." }, { "vincent", "Where's my cream?" } }, acts = { { 0, "vincent", look = "nadia", pose = "crossed", face = "worry" }, { 3.4, "vincent", face = "cold" } } },
			{ two = { "nadia", "vincent" }, side = -1, dist = 8, seconds = 3, acts = { { 0, "nadia", pose = "offer" }, { 0.8, "cup", to = "vincent" }, { 1, "vincent", pose = "cup" }, { 0, "pot", show = false }, { 1.8, "nadia", pose = "behind" } } },
			-- over the cup, at you
			{ close = "nadia", angle = 12, dist = 4, push = 0.2, seconds = 4.6, fade = "out", acts = { { 0.3, "nadia", look = "you", face = "neutral" } }, says = { { "", "She catches your eye over the cup. She doesn't smile." } } },
		},
	},
	{
		id = "marlToast", name = "Pressed trousers, four", tale = "marlow", look = "lamp", clock = 21.2,
		title = { "Chapter 2", "A Good Suit", "Nobody looks at the waiter." },
		cast = {
			judge = { kind = "judge", at = { "marlow:Hall", 2, 0, -3, -40 }, pose = "read", look = "envelope" },
			vincent = { kind = "vincent", at = { "marlow:Hall", -2, 0, -4.4, 60 }, pose = "cup", face = "charm", look = "judge", hold = "cup" },
			guest = { kind = "guestB", at = { "marlow:Hall", 5.4, 0, -7, 20 }, pose = "cup", look = "judge" },
			nadia = { kind = "nadia", at = { "marlow:HallLeft" }, pose = "read", look = "list", hold = "list" },
			you = { kind = "you", at = { "marlow:HallLeft", 0.4, 0, -6, 180 }, pose = "carry", look = "nadia", hold = "tray" },
		},
		props = {
			envelope = { prop = "EnvelopeOpen", at = { "marlow:Hall", 1, 3, -4 } }, bill = { prop = "CleaningBill", at = { "marlow:Hall", 1, 3, -4 }, hidden = true },
			cup = { prop = "CreamCup", at = { "marlow:Hall", 0, 3, 0 } }, list = { prop = "RosaList", at = { "marlow:HallLeft", 0, 3, -1 } }, tray = { prop = "ServingTray", at = { "marlow:HallLeft", 0, 3, -5 } },
		},
		shots = {
			{ two = { "vincent", "judge" }, dist = 9, up = 1, push = 0.08, seconds = 3.4, says = { { "vincent", "A small token, Your Honor. For the library fund." } }, acts = { { 0, "judge", hold = "envelope" } } },
			{ close = "judge", angle = 24, says = { { "judge", "'Trousers, pressed. Four. Starch... heavy.'" } }, acts = { { 0, "envelope", show = false }, { 0, "bill", show = true }, { 0, "judge", hold = "bill" }, { 1.2, "judge", face = "shock" } } },
			{ close = "vincent", angle = -20, push = 0.14, seconds = 3, acts = { { 0.3, "vincent", face = "shock" }, { 1.8, "vincent", face = "held" } }, says = { { "vincent", "Ha. Ha ha. Nadia!" } } },
			-- and out in the hallway
			{ wide = { { "marlow:HallLeft", 5, 5, -9 }, "nadia" }, fov = 38, push = 0.1, seconds = 3 },
			{ on = "list", dist = 2.4, up = 1, angle = 160, push = 0.1, seconds = 3.4, says = { { "", "Yellowed, soft at the folds. Eleven names. She crosses one off." } } },
			{ over = { "nadia", "you" }, says = { { "you", "How old is that list?" } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "nadia", angle = 22, push = 0.12, fade = "out", says = { { "nadia", "Your tray's tilting." } }, acts = { { 0, "nadia", look = "you", face = "neutral" }, { 1, "nadia", pose = "behind" }, { 1, "list", show = false } } },
		},
	},
	{
		id = "marlSal", name = "I had kids", tale = "marlow", look = "dusk", clock = 18.6,
		title = { "Chapter 3", "The List", "Two more names." },
		cast = {
			sal = { kind = "sal", at = { "here:", -1, 0, -6.4, 180 }, pose = "hat", face = "sad", look = "nadia" },
			nadia = { kind = "nadia", at = { "here:", 0, 0, 0 }, pose = "behind", look = "sal" },
			you = { kind = "you", at = { "here:", 3.4, 0, 0.8, 20 }, look = "sal" },
		},
		props = { list = { prop = "RosaList", at = { "here:", 0.6, 0.06, -1.6 }, hidden = true } },
		lights = { lamp = { at = { "here:", -4, 8, -3 }, color = LAMP, range = 26, bright = 1 } },
		shots = {
			{ wide = { { "here:", 9, 4, 7 }, "sal" }, fov = 40, push = 0.1, seconds = 3.2 },
			{ close = "sal", angle = 24, says = { { "sal", "I'm sorry." } } },
			{ close = "nadia", angle = -20, says = { { "nadia", "I haven't said anything yet, Mr. Dunne." } }, acts = { { 0, "nadia", face = "cold" } } },
			{ over = { "nadia", "sal" }, push = 0.1, says = { { "sal", "You don't need to. You've got her way of standing." }, { "sal", "She never told on me, you know. She knew I'd seen him do it. I had kids." } } },
			{ close = "nadia", angle = 18, dist = 3.9, push = 0.2, seconds = 4, acts = { { 0.6, "nadia", face = "held" }, { 2, "nadia", face = "sad" } } },
			{ two = { "nadia", "sal" }, dist = 9, says = { { "nadia", "Go home, Mr. Dunne." } }, acts = { { 0, "sal", pose = "slump" }, { 1.4, "sal", move = { "here:", -6, 0, -20, 0 }, over = 7 }, { 1.4, "sal", look = false } } },
			{ on = "list", dist = 3, up = 2.2, angle = 20, seconds = 3.6, acts = { { 0, "list", show = true } }, says = { { "", "She drops the list. The writing slopes to the left. Nadia's doesn't." } } },
			{ over = { "you", "nadia" }, side = -1, says = { { "nadia", "I seem to have dropped something." } }, acts = { { 0, "list", show = false }, { 0, "nadia", look = "you", face = "neutral" }, { 0, "you", look = "nadia", pose = "offer" } } },
		},
	},
	{
		id = "marlLot", name = "Yellow roses", tale = "marlow", look = "cold", under = { "Wind" },
		title = { "Chapter 4", "Visiting Hours", "She buys flowers first." },
		cast = { nadia = { kind = "nadia", at = { "visitors:ParkA", 0, 0, 3, 180 }, pose = "carry", hold = "flowers" } },
		props = { flowers = { prop = "Flowers", at = { "visitors:ParkA", 0, 3, 2 } } },
		shots = {
			{ wide = { { "visitors:ParkA", -13, 4, -11 }, "nadia" }, fov = 34, push = 0.08, seconds = 5.5, says = { { "", "She stands there. A minute. Then another." } } },
			{ close = "nadia", angle = 26, dist = 5, push = 0.18, seconds = 6, acts = { { 0, "nadia", face = "held" }, { 2.4, "nadia", face = "worry" }, { 4.6, "nadia", face = "closed" } } },
			{ on = "flowers", dist = 3, up = 0.8, angle = 170, seconds = 2.8 },
			{ wide = { { "visitors:Trash", -12, 4.4, -10 }, "nadia" }, fov = 36, seconds = 6.5, acts = { { 0, "nadia", move = { "visitors:Trash", -1.4, -3.3, -2.8, 180 }, over = 4.6 }, { 4.9, "nadia", pose = "offer" }, { 5.5, "flowers", show = false }, { 5.8, "nadia", pose = "stand" } } },
			{ close = "nadia", angle = -24, seconds = 3.6, fade = "out", acts = { { 0, "nadia", face = "held" }, { 1.4, "nadia", pose = "behind" }, { 1.8, "nadia", face = "neutral" } } },
		},
	},
	{
		id = "marlGlass", name = "Is she eating?", tale = "marlow", look = "cold",
		cast = {
			rosa = { kind = "rosa", at = { "visitors:Inmate" }, pose = "sittable", look = "you" },
			you = { kind = "you", at = { "visitors:Visitor" }, pose = "sittable", look = "rosa" },
		},
		lights = { tube = { at = { "visitors:Visitor", 0, 8, -3 }, color = PALE, range = 22, bright = 0.9 } },
		shots = {
			{ over = { "you", "rosa" }, dist = 3.2, push = 0.08, says = { { "rosa", "You're not the lawyer." } } },
			{ close = "you", angle = 22, says = { { "you", "No. I know your daughter." } } },
			{ close = "rosa", angle = -22, push = 0.16, seconds = 5, says = { { "rosa", "You know Nadia?" }, { "rosa", "Is she eating?" } }, acts = { { 0, "rosa", face = "shock" }, { 2, "rosa", face = "sad" } } },
			{ over = { "rosa", "you" }, says = { { "you", "She comes here. Every month. She doesn't come in." } } },
			{ close = "rosa", angle = 16, dist = 4, push = 0.12, says = { { "rosa", "I know. That window looks at the parking lot." }, { "rosa", "I wear my good cardigan on Tuesdays." } }, acts = { { 0, "rosa", face = "soft" }, { 3.4, "rosa", face = "held" } } },
			{ two = { "you", "rosa" }, dist = 9, up = 1.2, push = -0.14, fade = "out", says = { { "rosa", "Tell her it wasn't... no. Tell her to eat." } }, acts = { { 0, "rosa", face = "sad" } } },
		},
	},
	{
		id = "marlOfficers", name = "Tuesday", tale = "marlow", look = "memory", clock = 18.4, set = "apartment",
		cast = {
			nadia = { kind = "nadiaYoung", at = { "set:Door", -1, 0, 5, 0 }, look = "vincent" },
			rosa = { kind = "rosaYoung", at = { "set:Door", -4.4, 0, 6.4, -20 }, pose = "hat", look = "vincent" },
			vincent = { kind = "vincent", at = { "set:Vincent", 0, 0, 1, 180 }, pose = "hat", face = "sad", look = "rosa", hold = "cup" },
			one = { kind = "officer", at = { "set:OfficerA" }, pose = "hips", look = "rosa" },
			two = { kind = "officer", at = { "set:OfficerB" }, pose = "behind", look = "rosa" },
		},
		props = { cup = { prop = "CreamCup", at = { "set:Vincent", 0, 3, 0 } } },
		lights = { warm = { at = { "set:Door", -3, 8, 5 }, color = LAMP, range = 28, bright = 1.4 } },
		shots = {
			{ over = { "nadia", "vincent" }, dist = 3.4, up = 0.8, push = 0.06, seconds = 3.6, says = { { "vincent", "Rosa. I'm so sorry. I tried to talk to them." } } },
			{ close = "rosa", angle = -22, says = { { "rosa", "Vincent? What is this?" } }, acts = { { 0, "rosa", face = "worry" } } },
			{ close = "one", angle = 20, says = { { "one", "Rosa Reyes? It's about some money, ma'am. You'll need to come with us." } } },
			{ two = { "nadia", "rosa" }, dist = 6.4, up = 0.4, says = { { "rosa", "Nadia. Listen to me. Page forty. Say it." }, { "nadia", "Page forty." }, { "rosa", "Again." }, { "nadia", "Page forty." } }, acts = { { 0, "rosa", move = { "set:Door", -3, 0, 5.2, -90 }, over = 0.6 }, { 0.5, "rosa", pose = "crouch", look = "nadia" }, { 0, "nadia", look = "rosa", face = "worry" } } },
			{ wide = { { "set:Door", -9, 6, 11 }, "rosa" }, fov = 44, seconds = 4.6, acts = { { 0, "rosa", pose = "stand", look = false, face = "sad" }, { 0.4, "rosa", move = { "set:OfficerA", 1, 0, -6, 0 }, over = 4.4 }, { 0.4, "nadia", look = "rosa" }, { 0, "vincent", move = { "set:Door", 1.6, 0, 1.6, 180 }, over = 1.4 } } },
			-- down to her height, with the cup
			{ over = { "nadia", "vincent" }, side = -1, says = { { "vincent", "Your mom made a mistake, sweetheart. I'll look after everything." } }, acts = { { 0, "vincent", move = { "set:Door", -0.8, 0, 2.2, 180 }, over = 0 }, { 0, "vincent", pose = "pat", face = "charm", look = "nadia" }, { 0, "nadia", look = "vincent", face = "held" } } },
			{ on = "cup", dist = 1.9, up = 0.7, angle = 30, push = 0.2, seconds = 6, fade = "out", says = { { "", "He never puts it down. He takes it with cream." } } },
		},
	},
	{
		id = "marlForty", name = "Nine years", tale = "marlow", look = "lamp", clock = 23.6,
		title = { "Chapter 6", "Page Forty", "She knows every lock." },
		cast = {
			nadia = { kind = "nadia", at = { "marlow:Ledgers", 0, 0, 1.6 }, pose = "read", look = "page", hold = "page" },
			you = { kind = "you", at = { "marlow:Ledgers", 3.4, 0, -0.6, 90 }, look = "nadia" },
		},
		props = { page = { prop = "PageForty", at = { "marlow:Ledgers", 0, 3, 0 } } },
		lights = { lamp = { at = { "marlow:Ledgers", 1.6, 6, -1 }, color = LAMP, range = 22, bright = 1.4 } },
		shots = {
			{ on = "page", dist = 2.4, up = 0.9, angle = 160, push = 0.12, seconds = 4, says = { { "", "The figures are Rosa's. The writing isn't. In the corner, very small, there's a bird." } } },
			{ over = { "you", "nadia" }, says = { { "you", "That's Vincent's hand." } } },
			{ close = "nadia", angle = 24, push = 0.14, seconds = 5, says = { { "nadia", "Ha. Oh, it's so neat. He even kept to the lines." } }, acts = { { 0, "nadia", face = "smile" }, { 1.4, "nadia", pose = "laugh", face = "laugh" } } },
			{ close = "you", angle = -20, says = { { "you", "Nadia." } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "nadia", angle = 10, dist = 4, push = 0.22, seconds = 6, acts = { { 0, "nadia", pose = "laugh" }, { 1.8, "nadia", pose = "mouth", face = "held" }, { 3.4, "nadia", face = "sad" } } },
			{ wide = { { "marlow:Ledgers", 5, 5.4, -7 }, "nadia" }, fov = 40, push = -0.12, seconds = 7, fade = "out", says = { { "nadia", "Nine years. Every morning. I warm the cup first." }, { "nadia", "He takes it with cream." } }, acts = { { 0, "nadia", pose = "slump" }, { 0, "page", show = false } } },
		},
	},
	{
		id = "marlDinner", name = "Rosa's eyes", tale = "marlow", look = "lamp", clock = 20.2,
		title = { "Chapter 7", "The Old Man Knows", "Dinner is at eight." },
		cast = {
			old = { kind = "marlowOld", at = { "marlow:Head", 0, 0, 0, 180 }, pose = "sit", look = false },
			vincent = { kind = "vincent", at = { "marlow:Seat4" }, pose = "sittable", face = "charm", look = "nadia" },
			nadia = { kind = "nadia", at = { "marlow:Foot", 0.6, 0, -1.4 }, pose = "behind", look = "old" },
			you = { kind = "you", at = { "marlow:Foot", 3.8, 0, 0.6, 10 }, look = "vincent" },
		},
		props = { page = { prop = "PageForty", at = { "marlow:Foot", 0, 3, -3 }, hidden = true } },
		lights = { a = { at = { "marlow:Table", 0, 5, 8 }, color = LAMP, range = 26, bright = 1.3 }, b = { at = { "marlow:Table", 0, 5, -10 }, color = LAMP, range = 26, bright = 1.2 } },
		shots = {
			{ wide = { { "marlow:Foot", 5, 5.4, 3 }, "old" }, fov = 44, push = 0.1, seconds = 4, says = { { "vincent", "Nadia! You're late with the coffee. And who's this?" } } },
			{ close = "nadia", angle = 22, says = { { "nadia", "I'm not here about the coffee, Mr. Crane." } }, acts = { { 0, "nadia", face = "cold", look = "vincent" } } },
			{ close = "vincent", angle = -24, seconds = 3, acts = { { 0.6, "vincent", face = "worry" } }, says = { { "vincent", "Sir, I don't know what this girl's been..." } } },
			-- the chair turns round, for the first time
			{ wide = { { "marlow:Head", 2.6, 4.6, -9 }, "old" }, fov = 34, push = 0.16, seconds = 5.6, acts = { { 0.6, "old", move = { "marlow:Head", 0, 0, 0, 0 }, over = 3 }, { 3, "old", look = "nadia" }, { 3.4, "old", face = "soft" } }, says = { { "old", "Sit down, Vincent." } } },
			{ close = "old", angle = 18, push = 0.12, says = { { "old", "You have Rosa's eyes. I noticed your first day." } } },
			{ close = "nadia", angle = -20, dist = 4, push = 0.18, says = { { "nadia", "You knew. Nine years, and you knew." } }, acts = { { 0, "nadia", face = "shock", look = "old" }, { 2.2, "nadia", face = "anger" } } },
			{ over = { "nadia", "old" }, dist = 3.2, says = { { "old", "I couldn't prove it. I thought you might. It was useful to let you try." } }, acts = { { 0, "old", face = "neutral" } } },
			{ close = "nadia", angle = 24, says = { { "nadia", "So I've been working for you after all." } }, acts = { { 0, "nadia", face = "held" } } },
			{ two = { "nadia", "you" }, dist = 7, says = { { "nadia", "I have two page forties in my hand. One's true." }, { "nadia", "You said you'd have an opinion." } }, acts = { { 0, "page", show = true }, { 0, "nadia", hold = "page" }, { 0, "nadia", pose = "read", look = "you" }, { 0, "you", look = "nadia" } } },
		},
	},
	{
		id = "marlFrame", name = "You framed him", tale = "marlow", look = "lamp", clock = 20.6,
		cast = {
			vincent = { kind = "vincent", at = { "marlow:Hall", 0, 0, 2 }, pose = "wrists", face = "shock", look = "nadia" },
			one = { kind = "officer", at = { "marlow:Hall", 2.4, 0, 3 }, pose = "hips" },
			two = { kind = "officer", at = { "marlow:Hall", -2.4, 0, 3 }, pose = "hold", look = "page", hold = "page" },
			nadia = { kind = "nadia", at = { "marlow:Hall", 1, 0, -6, 180 }, pose = "behind", look = "vincent" },
		},
		props = { page = { prop = "PageForty", at = { "marlow:Hall", -2, 3, 2 } }, cup = { prop = "WhiteCup", at = { "marlow:Desk", 0, 0.05, 0.9 } }, pot = { prop = "CoffeePot", at = { "marlow:Desk", 1, 0.05, 1 }, hidden = true } },
		lights = { lamp = { at = { "marlow:Hall", 0, 8, -2 }, color = LAMP, range = 28, bright = 1.2 }, desk = { at = { "marlow:Desk", 2, 4, 1 }, color = LAMP, range = 24, bright = 1.2 } },
		shots = {
			{ two = { "vincent", "nadia" }, dist = 10, up = 1, push = 0.06, says = { { "vincent", "It was in my jacket! I've never seen that page in my life! Somebody put it there!" } } },
			{ close = "nadia", angle = 22, says = { { "nadia", "You made a mistake, Mr. Crane. I'll look after everything." } }, acts = { { 0, "nadia", face = "soft" } } },
			{ close = "vincent", angle = -20, dist = 4, push = 0.2, seconds = 4.4, acts = { { 0.6, "vincent", face = "neutral" }, { 1.8, "vincent", face = "shock" } }, says = { { "vincent", "...Rosa's girl." } } },
			{ wide = { { "marlow:Hall", 6, 5, -9 }, "vincent" }, fov = 42, seconds = 4, fade = "out", acts = { { 0, "vincent", move = { "marlow:Hall", 0, 0, 14, 180 }, over = 5 }, { 0, "one", move = { "marlow:Hall", 2, 0, 15, 180 }, over = 5 }, { 0, "two", move = { "marlow:Hall", -2, 0, 15, 180 }, over = 5 } } },
			-- his study, and his chair
			{ on = "cup", dist = 3, up = 1.2, angle = 24, fade = "in", seconds = 3.4, acts = { { 0, "nadia", move = { "marlow:DeskChair", 3.4, 0, 0, 20 }, over = 0 }, { 0, "pot", show = true }, { 0, "nadia", hold = "pot" }, { 0, "nadia", pose = "pour", look = "cup" } } },
			{ wide = { { "marlow:Study", 1.6, 5, -1 }, "nadia" }, fov = 40, push = 0.14, seconds = 5, acts = { { 0, "pot", show = false }, { 0, "nadia", move = { "marlow:DeskChair", 0, 0, 0, 0 }, over = 0 }, { 0, "nadia", pose = "sittable", look = false }, { 1, "nadia", hold = "cup" }, { 1.2, "nadia", pose = "sitcup" } } },
			{ close = "nadia", angle = 14, dist = 4, push = 0.18, seconds = 6, fade = "out", acts = { { 0, "nadia", face = "neutral" }, { 2, "nadia", pose = "drink" }, { 3.6, "nadia", pose = "sitcup", face = "held" } }, says = { { "nadia", "Black. I never liked it with cream." } } },
		},
	},
	{
		id = "marlConfess", name = "You made him confess", tale = "marlow", look = "lamp", clock = 20.6,
		cast = {
			vincent = { kind = "vincent", at = { "marlow:Seat4" }, pose = "sittable", face = "sad" },
			old = { kind = "marlowOld", at = { "marlow:Head" }, pose = "sit", look = "vincent" },
			nadia = { kind = "nadia", at = { "marlow:Seat4", 0, 0, -13, 180 }, pose = "hold", look = "vincent", hold = "page" },
			rosa = { kind = "rosa", at = { "visitors:Inmate" }, pose = "sittable", hidden = true },
		},
		props = { page = { prop = "PageForty", at = { "marlow:Table" } } },
		lights = { a = { at = { "marlow:Table", 0, 5, 10 }, color = LAMP, range = 26, bright = 1.3 }, tube = { at = { "visitors:Visitor", 0, 8, -3 }, color = PALE, range = 22, bright = 1 } },
		shots = {
			{ close = "nadia", angle = 24, says = { { "nadia", "Page forty. The real one. That's your handwriting, and that's your little bird." } }, acts = { { 0, "nadia", face = "cold" } } },
			{ close = "vincent", angle = -22, push = 0.14, says = { { "vincent", "It was one page. I was going to put it back." }, { "vincent", "Then she was gone, and it was so easy to just... look sorry." } } },
			{ over = { "vincent", "old" }, says = { { "old", "You'll say that again tomorrow, Vincent. To a judge. A different judge." } } },
			{ close = "nadia", angle = -18, dist = 4, push = 0.16, seconds = 4, fade = "out", acts = { { 0, "nadia", face = "held" }, { 2, "nadia", face = "closed" } } },
			-- and this time she goes in
			{ wide = { { "visitors:Visitor", 4, 5, -9 }, "nadia" }, fov = 40, fade = "in", seconds = 5, acts = { { 0, "page", show = false }, { 0, "rosa", show = true }, { 0, "nadia", move = { "visitors:Visitor", 0, 0, 8, 0 }, over = 0 }, { 0, "nadia", pose = "stand", look = "rosa" }, { 0.2, "nadia", move = { "visitors:Visitor", 0, 0, 0, 0 }, over = 3.4 }, { 3.8, "nadia", pose = "sittable" } } },
			{ close = "rosa", angle = 20, push = 0.16, seconds = 4, says = { { "rosa", "You're so thin." } }, acts = { { 0, "rosa", look = "nadia", face = "shock" }, { 1.4, "rosa", face = "soft" } } },
			{ close = "nadia", angle = -16, dist = 4, push = 0.22, says = { { "nadia", "Hi, Mama." } }, seconds = 5, acts = { { 0, "nadia", face = "held" }, { 2.2, "nadia", face = "sad" } } },
			{ two = { "nadia", "rosa" }, dist = 9, up = 1.2, push = -0.2, seconds = 5.5, fade = "out", acts = { { 0, "nadia", pose = "offer" }, { 0.4, "rosa", pose = "offer" }, { 0, "rosa", face = "smile" } } },
		},
	},
}
