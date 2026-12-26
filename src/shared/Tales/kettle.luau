--!strict
-- A tale of Slackwater's, "Day Twenty-Nine": Hester Finch, Sabine Cope of the Copperheads, and a kettle.
-- What Hester says is that they've been robbing her. (How a chapter works: Shared/Missions.)

local HEADS = { kind = "collector", name = "Copperhead" }

return {
	{
		id = "kettle1", about = "The Copperheads take something from Hester's shop every month. Never the good stuff.",
		who = "hester", rank = "runner", pay = 12500, rep = 4,
		intro = {
			{ "You buy, you sell, or you're in my light. Which is it?", "I heard you've been robbed." },
			{ "Every month. The Copperheads. Same window, same brick. I've started leaving the brick out for them.", "What do they take?" },
			{ "Never the good stuff. They dump it round the back streets when they're done looking at it. Three pieces, this month. I want them back.", "" },
		},
		steps = {
			{ kind = "search", text = "Find what the Copperheads took", look = {
				{ at = "kettleA", action = "Pick up", name = "A copper kettle", prop = "TeaKettle", hold = 0.8, say = { "", "Somebody's turned it over and chalked two words on the bottom. 'Not it.'" } },
				{ at = "kettleB", action = "Pick up", name = "Another copper kettle", prop = "TeaKettle", hold = 0.8, say = { "", "'Not it.' There was a gold watch in the same bag. They left it." } },
				{ at = "kettleC", action = "Pick up", name = "A third copper kettle", prop = "TeaKettle", hold = 0.8, say = { "", "'Not it.' Underlined, this time." } },
			} },
			{ kind = "fight", text = "See off the Copperheads", at = "kettleLot", count = 3, foes = HEADS, call = { "hester", "I can see three of them from my window. They've come back for the brick." } },
			{ kind = "talk", text = "Take the kettles to Hester", who = "hester", lines = {
				{ "That's them. Not a scratch.", "They're all kettles." },
				{ "Are they? So they are.", "They left a gold watch, Hester." },
				{ "Well. There's no accounting for thieves.", "You looked at the floor when you said that." },
				{ "It's a very nice floor.", "All right." },
			} },
		},
		outro = "Come back sometime. I'd like to know where she takes them. They. Where they take them.",
	},
	{
		id = "kettle2", about = "Somebody drives round every scrapyard in the county, asking for kettles.",
		who = "hester", rank = "runner", pay = 15000, rep = 4,
		intro = {
			{ "There's a woman runs the Copperheads. Sabine Cope. Twice a week she drives out to the North Truck Stop, where the scrap men drink their coffee.", "And you want to know why." },
			{ "I want to know if she's found anything. Follow her. Hang back. She's got eyes like a landlord.", "" },
		},
		steps = {
			{ kind = "tail", text = "Follow Sabine Cope", at = "container", to = "truckstop", car = "Sedan", call = { "hester", "She'll be coming past the Container Yard about now. Long coat, bad mood." } },
			{ kind = "talk", text = "She's seen you", at = "car", who = "sabine", lines = {
				{ "You've been behind me since the docks. Did Hester send you, or are you just lonely?", "She wants to know what you're looking for." },
				{ "She knows what I'm looking for. I melt four tons of copper a week. I turn every kettle over first.", "What's on the bottom of the right one?" },
				{ "My mother's writing. I pawned it twenty-two years ago. Somebody broke in and stole it the night before I could buy it back. That's what Hester told me.", "And you believed her?" },
				{ "She was my best friend. Go home. And tell her she's got a very dirty window.", "" },
			} },
		},
		outro = "She said that? About the window? ...I see.",
	},
	{
		id = "kettle3", about = "Hester has shut the shop early. She never shuts early.",
		who = "hester", rank = "runner", pay = 30000, rep = 7,
		intro = {
			{ "I couldn't make the rent, that winter. Sabine walked in with her mother's kettle and asked for two hundred dollars. Then she gave me the two hundred dollars.", "She pawned it for you." },
			{ "Thirty days, it says on the ticket. A man offered me double on day twenty-nine. I was so frightened of being poor again.", "So nobody broke in." },
			{ "I broke the window myself. It's in the ledger, who bought it. I've never been able to look. You look.", "" },
		},
		steps = {
			{ kind = "search", text = "Look in Hester's ledger", look = {
				{ at = "ledgerSpot", action = "Read", name = "The ledger", prop = "HarborLogOpen", keep = true, hold = 1.2, say = { "", "'Day 29. One copper kettle, $400. G. Moss, the Drowned Anchor.' That's across the street." } },
			} },
			{ kind = "talk", text = "Ask Gil about a kettle", who = "gil", lines = {
				{ "Kettle? We don't do tea. We don't really do food.", "You bought one off Hester. Twenty-two years ago." },
				{ "Oh, THAT. Lovely thing. It's by the door. I keep the umbrellas in it.", "It's been there the whole time?" },
				{ "Sabine's in here every night. She's hung her coat over it for twenty years.", "" },
			} },
			{ kind = "search", text = "Look at the umbrella stand", look = {
				{ at = "kettleSpot", action = "Turn over", name = "The umbrella stand", hold = 1.4, say = { "", "Scratched on the bottom with a nail: 'For Sabine, when she can be trusted with hot water.'" } },
			} },
			{ kind = "scene", text = "Give Sabine the kettle", at = "barFloor", within = 22, scene = "kettleFound", choice = {
				{ key = "tell", label = "Hester sold it a day early.", reply = "" },
				{ key = "quiet", label = "It just turned up.", reply = "" },
			} },
			{ kind = "scene", text = "See it through", at = "barFloor", within = 60, scene = "kettleTell", by = "ending", variants = { quiet = { scene = "kettleQuiet" } } },
		},
		outro = "She's bringing it over at four. I've cleaned the window.",
	},
}
