--!strict
-- The scenes of "Day Twenty-Nine" (Shared/Tales/kettle), all in the Drowned Anchor. Low lamps and copper.

local LAMP = Color3.fromRGB(255, 200, 132)

return {
	{
		id = "kettleFound", name = "Hot water", tale = "kettle", look = "lamp", clock = 20.5,
		title = { "Chapter 3", "Day Twenty-Nine", "Thirty days is thirty days." },
		cast = {
			sabine = { kind = "sabine", at = { "barFloor", 0, 0, -3, 180 }, pose = "crossed", face = "cold", look = "you" },
			you = { kind = "you", at = { "barFloor", 0.6, 0, 2.4 }, pose = "hold", look = "sabine", hold = "kettle" },
		},
		props = { kettle = { prop = "TeaKettle", at = { "barFloor", 0, 3, 0 } } },
		lights = { lamp = { at = { "barFloor", 2, 8, 0 }, color = LAMP, range = 24, bright = 0.75 } },
		hides = { "UmbrellaKettle" },
		shots = {
			{ two = { "you", "sabine" }, dist = 9, up = 1.2, push = 0.1, says = { { "sabine", "If that's another toaster, I'm going home." } } },
			{ on = "kettle", dist = 3, up = 0.8, angle = 20, push = 0.12, seconds = 3.2 },
			{ close = "sabine", angle = 22, push = 0.18, seconds = 4.6, acts = { { 0, "sabine", look = "kettle", face = "shock", pose = "stand" }, { 0.8, "you", pose = "offer" }, { 2, "kettle", to = "sabine" }, { 2.1, "sabine", pose = "hold" }, { 2.4, "you", pose = "stand" } } },
			{ close = "sabine", angle = -18, dist = 4, push = 0.1, acts = { { 0, "sabine", face = "sad" } }, says = { { "sabine", "'When she can be trusted with hot water.' I was nine. I'd flooded the kitchen." } } },
			{ over = { "sabine", "you" }, says = { { "sabine", "Where was it?" } }, acts = { { 0, "sabine", look = "you", face = "held" } } },
			{ close = "you", angle = 20, seconds = 2.4, says = { { "you", "Holding your umbrella." } } },
			{ close = "sabine", angle = 20, push = 0.14, acts = { { 0, "sabine", face = "soft" } }, says = { { "sabine", "And before that? Who had it, the night it was stolen?" } } },
		},
	},
	{
		id = "kettleTell", name = "From the inside", tale = "kettle", look = "lamp", clock = 20.6,
		cast = {
			sabine = { kind = "sabine", at = { "barFloor", 0, 0, -3, 180 }, pose = "hold", face = "held", look = "you", hold = "kettle" },
			you = { kind = "you", at = { "barFloor", 0.6, 0, 2.4 }, look = "sabine" },
		},
		props = { kettle = { prop = "TeaKettle", at = { "barFloor", 0, 3, 0 } } },
		lights = { lamp = { at = { "barFloor", 2, 8, 0 }, color = LAMP, range = 24, bright = 0.75 } },
		hides = { "UmbrellaKettle" },
		shots = {
			{ close = "sabine", angle = -20, push = 0.12, seconds = 3.4, says = { { "sabine", "Day twenty-nine. Huh." } } },
			{ over = { "sabine", "you" }, says = { { "you", "You don't look surprised." } } },
			{ close = "sabine", angle = 22, push = 0.16, says = { { "sabine", "All the glass was in the street. You break a window from outside, the glass goes in." }, { "sabine", "I've known for twenty-two years. I wanted her to say it." } }, acts = { { 3, "sabine", face = "sad" } } },
			{ close = "you", angle = -20, says = { { "you", "She said it. She just said it to me." } }, acts = { { 0, "you", face = "soft" } } },
			{ two = { "you", "sabine" }, side = -1, dist = 9, up = 1.6, push = -0.1, fade = "out", says = { { "sabine", "Then it's a start. Tell her four o'clock. She's supplying the milk." } }, acts = { { 0, "sabine", face = "smile" } } },
		},
	},
	{
		id = "kettleQuiet", name = "A kind liar", tale = "kettle", look = "lamp", clock = 20.6,
		cast = {
			sabine = { kind = "sabine", at = { "barFloor", 0, 0, -3, 180 }, pose = "hold", face = "held", look = "you", hold = "kettle" },
			you = { kind = "you", at = { "barFloor", 0.6, 0, 2.4 }, look = "sabine" },
		},
		props = { kettle = { prop = "TeaKettle", at = { "barFloor", 0, 3, 0 } } },
		lights = { lamp = { at = { "barFloor", 2, 8, 0 }, color = LAMP, range = 24, bright = 0.75 } },
		hides = { "UmbrellaKettle" },
		shots = {
			{ close = "sabine", angle = -20, push = 0.12, seconds = 4, says = { { "sabine", "It turned up. After twenty-two years. On its own." } } },
			{ over = { "sabine", "you" }, says = { { "you", "Kettles do that." } }, acts = { { 0, "you", face = "worry" } } },
			{ close = "sabine", angle = 22, push = 0.16, says = { { "sabine", "You're a terrible liar. A kind one, though. She's lucky." }, { "sabine", "I always knew about the window. All the glass was in the street." } }, acts = { { 0, "sabine", face = "smile" }, { 3.4, "sabine", face = "sad" } } },
			{ two = { "you", "sabine" }, side = -1, dist = 9, up = 1.6, push = -0.1, fade = "out", says = { { "sabine", "Don't tell her I know. Tell her the kettle's on at four." } }, acts = { { 0, "sabine", face = "soft" } } },
		},
	},
}
