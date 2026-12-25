--!strict
-- Ridgeback's tale, "What Cutter Did": Boone Tully, who says his old partner stole his dog. Then that it
-- was cards. Then he doesn't say. (How a chapter works: Shared/Missions; scenes: Shared/Scenes.)

local FRIENDS = { kind = "ridgeback", name = "Boone's friend" }
local FIRE = Color3.fromRGB(222, 146, 66)

return {
	{
		id = "ridge1", about = "Fella called Cutter stole Boone's dog. Boone would like his whole camp stolen back.",
		who = "boone", rank = "courier", pay = 12500, rep = 4,
		intro = {
			{ "There they are! Sit down. Don't sit there, that's the broken one. Cutter Briggs. Quiet fella, wears gloves in July. He stole my dog.", "That's terrible." },
			{ "It's the worst thing one man can do to another. He's camped up in the north woods. I want his tent flat, his canoe in the river, and his truck in my yard.", "That seems like a lot." },
			{ "It was a real good dog.", "" },
		},
		steps = {
			{ kind = "search", text = "Follow the tire marks", ordered = true, look = {
				{ at = "trailA", action = "Look at", name = "Tire marks", tracks = true, say = { "boone", "Leaving the road there? Bald on the left, that's his. Keep going." } },
				{ at = "trailB", action = "Look at", name = "Tire marks", tracks = true, say = { "", "They bend toward the river. There's smoke over the trees." } },
				{ at = "trailC", action = "Look at", name = "Tire marks", tracks = true, say = { "", "A campfire, still going. Nobody home." } },
			}, call = { "boone", "Start at the Ridge Road turnout. He drives like he's carrying eggs, so look for straight lines." } },
			{ kind = "search", text = "Wreck Cutter's camp", leaves = { "Camp", "wrecked" }, look = {
				{ at = "camp:Tent", action = "Flatten", name = "His tent", hold = 1, times = 2, say = { "", "It folds up neatly. Even his tent's tidy." } },
				{ at = "camp:Canoe", action = "Roll into the river", name = "His canoe", hold = 1.4, say = { "boone", "Did it float? Aw. I was hoping it wouldn't float." } },
				{ at = "camp:Crate", action = "Look in", name = "A crate", hold = 0.8, say = { "", "Tins, matches, clean gloves. No dog food. No leash." } },
			} },
			{ kind = "drive", text = "Drive Cutter's truck to Boone's cabin", at = "camp:Truck", to = "cabinRoad", car = "Van", call = { "boone", "Key's in the ashtray. He's never locked anything in his life." } },
			{ kind = "scene", text = "Tell Boone all about it", at = "cabin:Steps", within = 60, scene = "ridgeDog", clue = "dog" },
		},
		outro = "Best day I've had in years. Come by any time. There's nearly always pie.",
	},
	{
		id = "ridge2", about = "Somebody at the races knows where Cutter went. They'll say, if you beat them.",
		who = "boone", rank = "courier", pay = 15000, rep = 4,
		intro = {
			{ "Cutter's moved on. But there's a fella called Slim, races trucks up the Ridge Road. He knows where everybody is.", "And he'll just tell me?" },
			{ "If you beat him he will! I'd do it myself, but I'm not allowed. It's a long story. It's mostly a fence.", "" },
		},
		steps = {
			{ kind = "race", text = "Beat Slim to the Timber Cove woodyard", at = "ridge", to = "woodyard", car = "Van", pace = 50, call = { "gambler", "First one to the woodyard. Loser buys the winner a hat." } },
			{ kind = "talk", text = "Ask Slim about Cutter", who = "gambler", at = "woodyardSide", lines = {
				{ "Well, I'll be. You drive like something's on fire.", "Where's Cutter Briggs?" },
				{ "Up the hill over the old mill, same as always. Funny place to hide. You can see it from everywhere.", "Boone says he owes him a dog." },
				{ "Boone never had a dog. He's allergic.", "" },
			} },
			{ kind = "ride", text = "Give Boone a lift home", rider = "boone", at = "woodyardSide", to = "millRoad", says = {
				{ "boone", "You beat him! Did you see his face? I saw his face. I'm going to have it framed." },
				{ "you", "Slim says you never had a dog." },
				{ "boone", "Ha! Slim. Well. It wasn't so much a dog. It was cards. He cheated me at cards." },
				{ "you", "What game?" },
				{ "boone", "...All of them." },
				{ "boone", "And there was a truck! I lent him a truck, and he... brought it back. Late. It's the principle." },
				{ "boone", "Hey, slow down a second. Is that my sister in the road?" },
			} },
			{ kind = "scene", text = "Hear Jolene out", at = "millRoad", within = 60, scene = "ridgeJolene", who = "jolene", said = "jolene", choice = {
				{ key = "ask", label = "What did Cutter do?", reply = "Not what he thinks. Ask me again when you're sure you want to know." },
				{ key = "paid", label = "He's paying me well.", reply = "I'll bet he is. He's never paid a bill on time in his life, but he'll pay for this." },
			} },
			{ kind = "search", text = "Look around Boone's cabin", look = {
				{ at = "cabin:Photo", action = "Turn over", name = "A picture, facing the wall", prop = "WeddingPhoto", keep = true, hold = 1, clue = "wedding", say = { "", "Boone, laughing so hard he's blurred. A woman in a yellow scarf, holding him up." } },
			} },
		},
		outro = "Don't mind Jolene. She worries for a living. See you tomorrow? Early. I do breakfast.",
	},
	{
		id = "ridge3", about = "An early delivery for Boone, with company on the road.",
		who = "boone", rank = "courier", pay = 20000, rep = 5,
		intro = {
			{ "Got a load of timber that needs to be at the rest stop, and some folks who'd rather it wasn't. Be here before the sun is.", "I'll bring coffee." },
			{ "No! No, I do the coffee. I always do the coffee.", "" },
		},
		steps = {
			{ kind = "scene", text = "Be at the cabin before sunrise", at = "cabin:Steps", within = 60, clock = 6, scene = "ridgeCups" },
			{ kind = "protect", text = "Get Boone's load to the rest stop", at = "cabinRoad", to = "rest", car = "Van", rider = "boone", clock = 7, count = 2, ambush = { "haulA", "haulB", "haulC" }, says = {
				{ "boone", "So this fella walks into a sawmill and says, 'Do you have any boards?' And the other fella says, 'Only when the TV's off.'" },
				{ "boone", "Bored! It's... all right. It's better when there's two of you telling it." },
				{ "boone", "You're married to a joke like that. You can't just stop." },
				{ "boone", "I used to have somebody who laughed at that one. Every time. It isn't even good." },
				{ "you", "Who?" },
				{ "boone", "Look at that, we're nearly there! Didn't I tell you? Quick as anything." },
			} },
			{ kind = "scene", text = "Go back to the cabin", at = "cabin:Steps", within = 60, scene = "ridgeCold", clue = "cup" },
		},
		outro = "Same time next week? I'll do the coffee.",
	},
	{
		id = "ridge4", about = "Cutter's up at the old fire lookout. Boone would like him brought down.",
		who = "boone", rank = "courier", pay = 20000, rep = 5,
		intro = {
			{ "The lookout. Over the mill. That's where he's been this whole time, sitting up there, looking at it.", "Looking at what, Boone?" },
			{ "...Just go and find him. Follow the signs. And be careful. He's a dangerous man. He's got a real mean stare.", "" },
		},
		steps = {
			{ kind = "search", text = "Follow the old signs up the hill", ordered = true, weather = "fog", clock = 17, look = {
				{ at = "signA", action = "Read", name = "An old sign", prop = "TrailSign", keep = true, say = { "", "FIRE LOOKOUT, 1 MILE. Somebody's kept it painted." } },
				{ at = "signB", action = "Read", name = "An old sign", prop = "TrailSign", keep = true, say = { "", "FIRE LOOKOUT. There's a fresh bootprint under it, and only going up." } },
				{ at = "signC", action = "Read", name = "An old sign", prop = "TrailSign", keep = true, say = { "", "Under the arrow, very small: MIND THE THIRD STEP. - A.T." } },
				{ at = "lookout:Deck", action = "Knock at", name = "The lookout's door", hold = 0.8, say = { "cutter", "It's open. It's always open." } },
			} },
			{ kind = "scene", text = "Go in", at = "lookout:Inside", within = 24, weather = "fog", clock = 17.4, after = "lookout:Foot", scene = "ridgeHands", clue = "hands", who = "cutter", said = "told", choice = {
				{ key = "tell", label = "I'll have to tell Boone I found you.", reply = "I know. I'd take it kindly if you told him I didn't run." },
				{ key = "hush", label = "I never saw you.", reply = "He'll find out. He always does, about a week late." },
			} },
			{ kind = "lose", text = "Walk back down", heat = 0, by = "told", variants = {
				tell = { call = { "boone", "You found him? You FOUND him. And he just... held his hands out. No. No, that's a trick. That's what he does." } },
				hush = { call = { "boone", "Nobody there, huh? Funny. There's a light on. I can see it from here. There's always a light on." } },
			} },
		},
		outro = "You did good. I've just got to think. I'm not much of a thinker. Give me a day or two.",
	},
	{
		id = "ridge5", about = "Boone's out on his porch with nothing funny to say.",
		who = "boone", rank = "courier", pay = 17500, rep = 5,
		intro = {
			{ "It wasn't a dog.", "I know." },
			{ "It was a good day, is the thing. That's what gets me. It was such a good day.", "Tell me about it." },
			{ "We'd had this one big order. Me and Cutter, and Ada.", "" },
		},
		steps = {
			{ kind = "search", text = "Finish the day's work", set = "mill", ordered = true, people = { { "ada", "set:Ada" }, { "cutter", "set:Cutter" } }, title = { number = "Six years ago", name = "The Mill", line = "Boone Tully, on a good day.", color = FIRE }, look = {
				{ at = "set:Saw", action = "Push the log through", name = "The saw", hold = 0.7, times = 3, say = { "ada", "That's the last of it! Boone Tully, you've finished something!" } },
				{ at = "set:Log", action = "Stack", name = "The last log", hold = 1.2, say = { "cutter", "Straight, for once. I'm going to tell people about this." } },
				{ at = "set:Radio", action = "Turn up", name = "The radio", say = { "ada", "Oh no. Oh no, he's going to dance." } },
				{ at = "set:Dance", action = "Dance badly", name = "The dance floor", hold = 1.6, times = 2, say = { "ada", "You're standing on my foot. No, don't stop." } },
			} },
			{ kind = "scene", text = "The lights are flickering", set = "mill", scene = "ridgeTomorrow" },
			{ kind = "go", text = "Go and get the truck", set = "mill", at = "set:Truck", name = "The truck", within = 14, people = { { "ada", "set:Ada" }, { "cutter", "set:Cutter" } } },
			{ kind = "search", text = "Get the doors open", set = "mill", burning = true, look = {
				{ at = "set:Handle", action = "Pull", name = "The doors", hold = 0.25, times = 9 },
			}, call = { "ada", "Boone! The doors won't... Boone, it's all right! It's all right!" } },
			{ kind = "scene", text = "Keep pulling", set = "mill", burning = true, scene = "ridgeFire", clue = "sleeves" },
		},
		outro = "Two fellas came by the next day. Said it was Cutter. Said they saw him. I never even asked who they were.",
	},
	{
		id = "ridge6", about = "Jolene wants to walk through the mill with you, before Boone does something.",
		who = "boone", rank = "courier", pay = 22500, rep = 5,
		intro = {
			{ "Jolene's asking for you. She's down at the mill. She never goes down to the mill.", "What does she want?" },
			{ "Wouldn't say. She had that voice on. The one from when I was nine and I broke the window.", "" },
		},
		steps = {
			{ kind = "search", text = "Follow the scorch marks", ordered = true, people = { { "jolene", "mill:Jolene" } }, by = "jolene", variants = {
				ask = { call = { "jolene", "You asked me once what Cutter did. So I'm going to show you. Start at the door, and go where it's blackest." } },
				paid = { call = { "jolene", "I don't know that I trust you. But you're all there is. Start at the door, and go where it's blackest." } },
			}, look = {
				{ at = "mill:Lock", action = "Look at", name = "The doorway", say = { "jolene", "This is where they said they saw him. It's hardly burned at all." } },
				{ at = "mill:Middle", action = "Dig out", name = "Something in the ashes", prop = "Matchbook", hold = 1, say = { "", "A matchbook. The Sunset Motel. Who'd bring that all the way out here?" } },
				{ at = "mill:Mark4", action = "Look at", name = "A scorch mark", say = { "", "Darker here. It came from that side." } },
				{ at = "mill:Mark2", action = "Look at", name = "A scorch mark", say = { "", "Right through the floor. It started outside." } },
				{ at = "mill:Tag", action = "Read", name = "The generator's tag", prop = "GeneratorTag", keep = true, hold = 1, clue = "tag", say = { "jolene", "You've found it, then." } },
			} },
			{ kind = "scene", text = "Ask Jolene", at = "mill:Generator", within = 24, scene = "ridgeReport" },
		},
		outro = "She tell you? She won't tell me. I'll go and ask Cutter, then. I'm done waiting.",
	},
	{
		id = "ridge7", about = "Boone's truck is at the mill. So is Cutter, and he isn't running.",
		who = "boone", rank = "courier", pay = 50000, rep = 10,
		intro = {
			{ "There's one wall left standing down there. Did you know that? One wall. I've got a truck, and a chain.", "Boone, don't." },
			{ "He'll be under it. I told him to come, and he said all right. He just said, 'All right.' Who says that?", "" },
		},
		steps = {
			{ kind = "go", text = "Get to the mill", at = "mill:Outside", within = 150, clock = 22, by = "told", variants = {
				tell = { call = { "jolene", "You told him where Cutter was, and now he's gone down there. Drive!" } },
				hush = { call = { "jolene", "He saw the light up there and went to look. He's got Cutter down at the mill. Drive!" } },
			} },
			{ kind = "fight", text = "Get through Boone's friends", at = "mill:Outside", clock = 22, count = 5, foes = FRIENDS },
			{ kind = "scene", text = "Get between them", at = "mill:Outside", within = 60, clock = 22, scene = "ridgeChain", choice = {
				{ key = "tell", label = "Give him the tag.", reply = "" },
				{ key = "keep", label = "Keep it in your pocket.", reply = "" },
			} },
			{ kind = "scene", text = "See it through", clock = 22, scene = "ridgeTell", by = "ending", variants = { keep = { scene = "ridgeKeep" } } },
		},
		outro = "Come by for breakfast. I'll do the coffee.",
	},
}
