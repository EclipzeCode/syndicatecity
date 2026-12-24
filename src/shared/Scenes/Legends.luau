--!strict
-- One scene for each of the city's legends (Shared/Tales: chair, lap, bees).

local LAMP = Color3.fromRGB(255, 208, 146)

return {
	{
		id = "legendChair", name = "Up his own sleeve", tale = "chair", look = "lamp", clock = 20.5,
		title = { "City legend", "The Empty Chair", "Thirty years is a long time to save a seat." },
		cast = {
			ellis = { kind = "ellis", at = { "chairSpot", 0, 0, -4.6, 180 }, pose = "behind", face = "cold", look = "you" },
			you = { kind = "you", at = { "chairSpot" }, pose = "sit", look = "ellis" },
		},
		props = { chair = { prop = "EmptyChair", at = { "chairSpot" } }, card = { prop = "PlayingCard", at = { "chairSpot", 0, 3, -1.4 }, hidden = true } },
		lights = { lamp = { at = { "chairSpot", 3, 8, -2 }, color = LAMP, range = 24, bright = 1.2 } },
		shots = {
			{ over = { "ellis", "you" }, push = 0.08, says = { { "ellis", "That seat's taken." } } },
			{ on = "card", dist = 2.2, up = 0.4, angle = 160, push = 0.12, seconds = 3.4, acts = { { 0, "card", show = true }, { 0, "you", hold = "card" }, { 0, "you", pose = "sittable" } } },
			{ close = "ellis", angle = 22, dist = 4, push = 0.2, seconds = 5, acts = { { 0, "ellis", look = "card", face = "shock" }, { 2.4, "ellis", face = "held" } }, says = { { "ellis", "Where was it?" } } },
			{ close = "you", angle = -20, says = { { "you", "He says it was in your sleeve. He said to tell you gently." } }, acts = { { 0, "you", face = "soft" } } },
			{ close = "ellis", angle = -18, push = 0.14, says = { { "ellis", "Green coat. It had a hole in the lining. I threw that coat in the river." }, { "ellis", "I've been so angry. I was good at it." } }, acts = { { 0, "ellis", face = "sad" } } },
			{ two = { "you", "ellis" }, dist = 10, up = 1.6, push = -0.12, fade = "out", says = { { "ellis", "Well. Do you play?" } }, acts = { { 0, "ellis", face = "smile", pose = "hips" } } },
		},
	},
	{
		id = "legendLap", name = "Teeth", tale = "lap", look = "dusk", clock = 18.2,
		title = { "City legend", "The Last Lap", "Nobody ever went and looked." },
		cast = {
			rae = { kind = "rae", at = { "speedway:Pits", 0, 0, -3, 180 }, pose = "hips", look = "line" },
			you = { kind = "you", at = { "speedway:Pits", 0.6, 0, 2 }, pose = "offer", look = "rae", hold = "line" },
		},
		props = { line = { prop = "BrakeLine", at = { "speedway:Pits", 0, 3, 0 } } },
		shots = {
			{ two = { "you", "rae" }, dist = 10, push = 0.1, seconds = 3.4, says = { { "rae", "Forty years. Let's see it, then." } } },
			{ on = "line", dist = 2.6, up = 0.7, angle = 14, push = 0.12, seconds = 3.6 },
			{ close = "rae", angle = 22, push = 0.12, says = { { "rae", "Those are teeth. That's not a cut, that's lunch." } }, acts = { { 0, "rae", face = "shock" }, { 0, "rae", pose = "hold" } } },
			{ over = { "rae", "you" }, says = { { "you", "Didn't the speedway have a goat?" } } },
			{ close = "rae", angle = -20, push = 0.14, seconds = 5, says = { { "rae", "...Champion. They called him Champion. He's on the POSTER." } }, acts = { { 0, "rae", face = "worry" }, { 2, "rae", face = "laugh", pose = "laugh" } } },
			{ two = { "you", "rae" }, side = -1, dist = 11, up = 1.8, push = -0.12, fade = "out", says = { { "rae", "I'm going to go and knock on two doors. You'd better come. I want somebody to see their faces." } }, acts = { { 0, "rae", face = "smile", pose = "hips", look = "you" } } },
		},
	},
	{
		id = "legendBees", name = "Less clove", tale = "bees", look = "dusk", clock = 17.6,
		title = { "City legend", "The Beekeeper", "Eleven jars of honey." },
		cast = {
			keeper = { kind = "keeper", at = { "hives:Keeper" }, pose = "hold", face = "smile", look = "you", hold = "jar" },
			you = { kind = "you", at = { "hives:Keeper", -1.6, 0, -5, 180 }, look = "keeper" },
		},
		props = { jar = { prop = "HoneyJar", at = { "hives:Keeper", 0, 3, -1 } } },
		shots = {
			{ wide = { { "hives:Keeper", -7, 7.5, -10 }, "keeper" }, fov = 42, push = 0.1, seconds = 3.6, says = { { "keeper", "Did he like it?" } } },
			{ over = { "keeper", "you" }, says = { { "you", "He thinks you're going to do something terrible to him." } } },
			{ close = "keeper", angle = 22, push = 0.12, says = { { "keeper", "To Pell? Oh, no. He stole my recipe, you know. Walked right out with it. I was furious for a year." } }, acts = { { 0, "keeper", face = "shock" }, { 2, "keeper", face = "soft" } } },
			{ close = "keeper", angle = -18, dist = 4, push = 0.14, says = { { "keeper", "Then I tasted his cake. He'd got it wrong. I couldn't leave it like that." } }, acts = { { 0, "keeper", face = "held" } } },
			{ over = { "keeper", "you" }, side = -1, says = { { "you", "So the jars are..." } } },
			{ two = { "you", "keeper" }, dist = 10, up = 1.6, push = -0.1, fade = "out", says = { { "keeper", "Corrections. Here, take him this one. Tell him: less clove." } }, acts = { { 0, "keeper", pose = "offer", face = "laugh" } } },
		},
	},
}
