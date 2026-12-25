--!strict
-- A city legend, "The Empty Chair". (How a chapter works: Shared/Missions. `quiet`: no marker, only the map.)

return {
	{
		id = "chair1", about = "There's a chair outside the Golden Volt nobody's allowed to sit in.",
		who = "frankie", rank = "courier", pay = 30000, rep = 5,
		map = {
			title = "Frankie's map", note = "Three photos. He took them the week it happened, and left them where he took them.",
			lines = { { { 0.06, 0.3 }, { 0.3, 0.34 }, { 0.56, 0.24 }, { 0.92, 0.3 } }, { { 0.2, 0.34 }, { 0.22, 0.6 }, { 0.2, 0.9 } } },
			marks = {
				{ 0.12, 0.72, "chair", "the chair" }, { 0.7, 0.13, "sun", "under the painted sun" },
				{ 0.48, 0.5, "cactus", "the one with flowers on top" }, { 0.84, 0.76, "rock", "big rock, foot of it, north side" },
			},
		},
		intro = {
			{ "Don't. Don't sit there. That's Ellis's chair. Well, it's not Ellis's. It's the other fella's.", "What other fella?" },
			{ "Thirty years back, Ellis lost everything he had on one hand. Says the man cheated him. Queen of hearts went missing off the table.", "And he keeps him a seat?" },
			{ "Every night. In case he comes back to say so. There's three photos out in the desert, if you like that sort of thing. Here, I'll draw it.", "" },
		},
		steps = {
			{ kind = "search", text = "Find the three photos on Frankie's map", quiet = true, look = {
				{ at = "photoSun", action = "Take", name = "An old photo", prop = "DesertPhoto", say = { "", "Two young men and a card table, squinting. On the back: 'He'll say I took it.'" } },
				{ at = "photoRock", action = "Take", name = "An old photo", prop = "DesertPhoto", say = { "", "One of them, laughing, with his coat off. On the back: 'I never took it.'" } },
				{ at = "photoCactus", action = "Take", name = "An old photo", prop = "DesertPhoto", say = { "", "Something's tucked behind it. The queen of hearts. On the back: 'It was in his own sleeve. Tell him gently.'" } },
			} },
			{ kind = "search", text = "Take the queen back to the empty chair", quiet = true, people = { { "ellis", "ellisSpot" } }, look = {
				{ at = "chairSpot", action = "Sit in", name = "The empty chair", prop = "EmptyChair", hold = 1.2 },
			} },
			{ kind = "scene", text = "Show him the card", at = "chairSpot", within = 60, scene = "legendChair" },
		},
		outro = "He's folded the chair up. I didn't even know it folded.",
	},
}
