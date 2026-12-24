--!strict
-- Scenes in Mags' own missions (Shared/Missions).

return {
	{
		id = "magsLedger", name = "L., for the road", look = "dusk",
		cast = {
			mags = { kind = "mags", at = { "here:" }, pose = "hips", look = "you" },
			you = { kind = "you", at = { "here:", 0.3, 0, -5.4, 180 }, pose = "hold", look = "mags", hold = "book" },
		},
		props = { book = { prop = "Ledger", at = { "here:", 0, 3, -3 } } },
		shots = {
			{ two = { "you", "mags" }, dist = 11, up = 1.6, push = 0.12, seconds = 3, says = { { "mags", "Is that it? It's smaller than I thought." } }, acts = {
				{ 0, "you", hold = "book" }, { 0.8, "you", pose = "offer" }, { 1.9, "mags", pose = "take" }, { 2.4, "book", to = "mags" }, { 2.7, "you", pose = "stand" }, { 2.8, "mags", pose = "read" }, { 2.8, "mags", look = "book" },
			} },
			{ close = "mags", angle = 28, push = 0.14, says = { { "mags", "Page after page. 'L., for the road.' 'L., for the barn.'" }, { "mags", "Two years of it." } }, acts = { { 0, "mags", face = "cold" }, { 3.6, "mags", face = "worry" } } },
			{ over = { "mags", "you" }, says = { { "you", "L. for Lou." } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "mags", angle = -18, dist = 4, push = 0.2, says = { { "mags", "I was at his wedding." }, { "mags", "I made the cake." } }, acts = { { 0, "mags", face = "sad", look = false }, { 2.4, "mags", face = "held" } } },
			{ over = { "mags", "you" }, side = -1, says = { { "you", "I'm sorry, Mags." } } },
			{ two = { "you", "mags" }, side = -1, dist = 12, up = 2.4, push = -0.18, fade = "out", says = { { "mags", "Don't be sorry. Be certain. Find out where he goes." } }, acts = { { 0, "mags", pose = "crossed", face = "cold", look = "you" }, { 0, "book", show = false } } },
		},
	},
	{
		id = "magsFriends", name = "Forty years", look = "dusk",
		cast = {
			mags = { kind = "mags", at = { "here:", 0, 0, 0, 160 }, pose = "crossed" },
			you = { kind = "you", at = { "here:", 0.6, 0, -13, 180 }, look = "mags" },
		},
		shots = {
			{ over = { "you", "mags" }, dist = 5, fov = 34, seconds = 3.4, push = 0.05, acts = { { 0, "you", move = { "here:", 0.4, 0, -6, 180 }, over = 2.6 } } },
			{ close = "mags", angle = 40, push = 0.12, says = { { "mags", "Say it plainly." } }, acts = { { 0, "mags", face = "cold" } } },
			{ close = "you", angle = -24, says = { { "you", "It's him. He's with Corvina. They shook on it." } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "mags", angle = 30, dist = 3.8, push = 0.22, seconds = 3.6, acts = { { 0.4, "mags", face = "sad" }, { 2.4, "mags", face = "closed" } } },
			{ two = { "you", "mags" }, dist = 9, says = { { "mags", "Then there's one more thing to do, and I can't be the one who does it." } }, acts = { { 0, "mags", move = { "here:", 0, 0, 0, 0 }, over = 0.8 }, { 0, "mags", face = "held", look = "you" } } },
			{ over = { "mags", "you" }, fade = "out", says = { { "you", "I'll go." } }, acts = { { 0, "you", pose = "hips", face = "cold" } } },
		},
	},
}
