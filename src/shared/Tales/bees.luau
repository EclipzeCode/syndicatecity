--!strict
-- A city legend, "The Beekeeper". (How a chapter works: Shared/Missions. `quiet`: no marker, only the map.)

return {
	{
		id = "bees1", about = "Every year, somebody sends Mr. Pell a jar of honey. He's terrified of it.",
		who = "pell", rank = "courier", pay = 25000, rep = 5,
		map = {
			title = "Mr. Pell's map", note = "I followed them once, as far as the gate. I did not go in.",
			lines = { { { 0.06, 0.3 }, { 0.3, 0.32 }, { 0.5, 0.42 }, { 0.6, 0.6 }, { 0.78, 0.7 } } },
			marks = { { 0.12, 0.18, "house", "the diner" }, { 0.52, 0.16, "jar", "first jar, where the track starts" }, { 0.74, 0.42, "jar", "another" }, { 0.84, 0.82, "hive", "THE BEES" } },
		},
		intro = {
			{ "You're not from the bees, are you? No. No, of course not. Forgive me. It came this morning.", "What came?" },
			{ "A jar of honey. Every year, the same day, for eleven years. No note. I know a man who once... borrowed a recipe. It made him a lot of money. I think it may be about that.", "You know a man." },
			{ "I know him quite well. Would you find out what she wants? What they want. I've drawn where they leave them. I can't sleep.", "" },
		},
		steps = {
			{ kind = "search", text = "Follow the jars on Mr. Pell's map", quiet = true, look = {
				{ at = "jarA", action = "Read", name = "A jar of honey", prop = "HoneyJar", keep = true, say = { "", "The label's written by hand. 'YEAR ONE. A bit thin.'" } },
				{ at = "jarB", action = "Read", name = "A jar of honey", prop = "HoneyJar", keep = true, say = { "", "'YEAR SIX. Better. Less clove.'" } },
				{ at = "hives:Recipe", action = "Read", name = "A recipe", hold = 1, say = { "", "'Pell's Famous Honey Cake.' Somebody's crossed out 'Pell's.' Then they've crossed out half the rest, and fixed it." } },
			} },
			{ kind = "scene", text = "Speak to whoever lives here", at = "hives:Keeper", within = 60, scene = "legendBees" },
		},
		outro = "It's better than mine. It's so much better than mine. I've eaten the whole jar.",
	},
}
