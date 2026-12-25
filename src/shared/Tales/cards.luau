--!strict
-- The last of it, "Birthday Cards": three people were ruined by three introductions, and somebody made
-- them. June works it out. (How a chapter works: Shared/Missions; scenes: Shared/Scenes.)

return {
	{
		id = "cards1", about = "Three ruined families. June has found the one thing they've got in common.",
		who = "june", rank = "captain", pay = 30000, rep = 6,
		intro = {
			{ "You came. Good. I've done something I'm not proud of. I've been watching our own side of the road.", "What did you see?" },
			{ "Three boards. One for each of them. Look at all three before you say anything. I want you to tell me I'm wrong.", "" },
		},
		steps = {
			{ kind = "search", text = "Look at June's boards", look = {
				{ at = "boardA", action = "Look at", name = "Saltline's board", prop = "CorkBoard", keep = true, say = { "june", "Voss wanted boats that would stop coming back. Somebody found him a buyer. He rang a number." } },
				{ at = "boardB", action = "Look at", name = "The Marlows' board", prop = "CorkBoard", keep = true, say = { "june", "Vincent needed a page forged. Somebody knew a man who did pages. He rang a number." } },
				{ at = "boardC", action = "Look at", name = "Ridgeback's board", prop = "CorkBoard", keep = true, say = { "june", "Two men told Boone it was Cutter. Somebody'd paid them to be helpful. They'd got a matchbook, with a number in it." } },
			} },
			{ kind = "talk", text = "Tell June what you see", who = "june", lines = {
				{ "It's the same number. Isn't it? All three times.", "It's the same number." },
				{ "I've had it pinned up there for two days. I know it by heart. I just didn't want to be the one who rang it.", "I'll go. Ring it when I get there." },
				{ "...I already know where you're going to be standing.", "" },
			} },
			{ kind = "go", text = "Drive to where the phone is", at = "motel", within = 40, away = "mags", call = { "june", "I'm dialing. Go in the back. It's never locked." } },
			{ kind = "scene", text = "Find the phone", set = "office", away = "mags", scene = "cardsPhone" },
		},
		outro = "She's never once let that phone ring out. She knows we know.",
	},
	{
		id = "cards2", about = "Mags always said not to look inside the box. It's time somebody did.",
		who = "june", rank = "captain", pay = 40000, rep = 8,
		intro = {
			{ "You carried a box for her, once. First thing she ever asked you to do.", "'Don't look inside.'" },
			{ "'Forty years of birthday cards.' I thought that was a joke. I don't think she makes jokes. Find it.", "" },
		},
		steps = {
			{ kind = "go", text = "Go back to the motel", at = "motel", within = 40, away = "mags" },
			{ kind = "search", text = "Find the strongbox", set = "office", away = "mags", ordered = true, look = {
				{ at = "set:Drawer", action = "Open", name = "Her desk drawer", hold = 0.8, say = { "", "Forty years of motel pens. And a key, taped underneath." } },
				{ at = "set:Closet", action = "Unlock", name = "The closet", hold = 1.2, say = { "", "Two coats and a strongbox. It's heavier than it was." } },
			} },
			{ kind = "search", text = "Read as many as you like", set = "office", away = "mags", look = {
				{ at = "set:Box", action = "Look under", name = "The lid", prop = "OpenStrongbox", keep = true, say = { "", "They really are birthday cards. One a year, for each of them. Not one was ever sent." } },
				{ at = "set:Card1", action = "Read", name = "The oldest", prop = "BirthdayCardA", keep = true, say = { "", "'To Arthur. Many happy returns. I heard about the shop.'" } },
				{ at = "set:Card2", action = "Read", name = "A blue one", prop = "BirthdayCardB", keep = true, say = { "", "'To the Hallorans. I only gave him the address. I never asked what for.'" } },
				{ at = "set:Card3", action = "Read", name = "One with a cake on it", prop = "BirthdayCardC", keep = true, say = { "", "'To Lou. You knew what we did. You just couldn't carry it.'" } },
				{ at = "set:Card4", action = "Read", name = "One with a boat on it", prop = "BirthdayCardA", keep = true, say = { "", "'To Marina. He'd have been thirty-one today. I found the man his buyer.'" } },
				{ at = "set:Card5", action = "Read", name = "One with roses on it", prop = "BirthdayCardB", keep = true, say = { "", "'To Nadia. Your mother has lovely handwriting. So did the man I sent him.'" } },
				{ at = "set:Card6", action = "Read", name = "One with a dog on it", prop = "BirthdayCardC", keep = true, say = { "", "'To Boone. They only wanted to know who'd believe them. I said you would.'" } },
				{ at = "set:Card7", action = "Open", name = "One with your name on it", prop = "BirthdayCardA", hold = 1.2, last = true, say = { "", "Your name, in her handwriting. There's nothing written inside." } },
			} },
			{ kind = "scene", text = "There's somebody at the door", set = "office", away = "mags", scene = "cardsDoor" },
		},
		outro = "She just stood there? She didn't even try to...? All right. All right. Then they should hear it from her.",
	},
	{
		id = "cards3", about = "Four people, one long table, and a box of cards.",
		who = "june", rank = "captain", pay = 100000, rep = 20,
		intro = {
			{ "I've rung all three. Marlow House, the long table. They said they'd come. They didn't say what they'd do.", "And Mags?" },
			{ "She's got her coat on. There's people out there who'd rather she never got to that table. She knows an awful lot of names.", "I'll drive her." },
			{ "I know you will. Whatever you do when you get there... do it so you can look at me after.", "" },
		},
		steps = {
			{ kind = "protect", text = "Get Mags to Marlow House", at = "motelLot", to = "marlow:Gate", car = "Van", rider = "mags", name = "The van", count = 4, ambush = { "tableA", "tableB", "tableC" }, helps = {
				{ "saltline=light", "marina", "The first lot have gone swimming. Don't thank me. I want her there in one piece." },
				{ "marlow=confess", "nadia", "I've had a word with the second group. They remembered somewhere they had to be." },
				{ "ridgeback=tell", "boone", "Me and Cutter parked a log truck on them last ones. Go on through." },
			}, says = {
				{ "mags", "You drive like you're carrying something that'll break." },
				{ "you", "Why did you keep them?" },
				{ "mags", "I buy one, and I sit down, and I write it. And then I think, who's this for? It isn't for them." },
				{ "mags", "I made introductions. A man needs a buyer. A man needs a forger. I was good at it. People said thank you." },
				{ "you", "And mine?" },
				{ "mags", "I bought it the day we met. I thought I'd better have it ready." },
			} },
			{ kind = "scene", text = "Take her in", at = "marlow:Gate", within = 60, clock = 21, away = "marina nadia boone mags", scene = "cardsTable", choice = {
				{ key = "stand", label = "Go and stand by Mags.", reply = "" },
				{ key = "hand", label = "Tell them she's theirs.", reply = "" },
				{ key = "face", label = "Hand her the first card.", reply = "" },
			} },
			{ kind = "scene", text = "See it through", at = "marlow:Gate", within = 400, clock = 21, away = "marina nadia boone mags", scene = "cardsStand", by = "ending", variants = { hand = { scene = "cardsHand" }, face = { scene = "cardsFace" } } },
		},
		outro = "It's done, then. There was a card for you, on the mat. No stamp on it. She must have walked it over.",
	},
}
