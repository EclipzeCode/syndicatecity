--!strict
-- A city legend, "The Last Lap". (How a chapter works: Shared/Missions. `quiet`: no marker, only the map.)

return {
	{
		id = "lap1", about = "Two racers, one race, and a brake line. Neither of them ever drove again.",
		who = "rae", rank = "courier", pay = 35000, rep = 5,
		map = {
			title = "Rae's map", note = "It's all still out there. Nobody's touched it. Nobody's wanted to.",
			lines = {
				{ { 0.26, 0.5 }, { 0.32, 0.32 }, { 0.5, 0.26 }, { 0.68, 0.32 }, { 0.74, 0.5 }, { 0.68, 0.68 }, { 0.5, 0.74 }, { 0.32, 0.68 }, { 0.26, 0.5 } },
				{ { 0.04, 0.9 }, { 0.2, 0.86 }, { 0.3, 0.7 } },
			},
			marks = { { 0.08, 0.8, "arrow", "dirt track, off the farm road" }, { 0.5, 0.12, "stand", "grandstand" }, { 0.56, 0.4, "wrench", "the pits" }, { 0.4, 0.58, "flag", "scoreboard. Still says lap 40" } },
		},
		intro = {
			{ "That car up on the blocks? That's Dale Pruitt's. Last lap of the last race at Prairie Speedway. His brakes went. He's fine! He's just never forgiven anybody.", "Who'd he blame?" },
			{ "Hollis Vane. Hollis blamed Dale. Said he cut his own line to get him thrown out. They live across the road from each other. They haven't spoken since.", "What do you think?" },
			{ "I think nobody ever went and looked. Here. I'll draw you where it is.", "" },
		},
		steps = {
			{ kind = "search", text = "Search the old speedway", quiet = true, look = {
				{ at = "speedway:Stand", action = "Look at", name = "The grandstand", say = { "", "Two names scratched into the same seat. DALE. HOLLIS. They must have been about ten." } },
				{ at = "speedway:Bench", action = "Search", name = "The workbench", hold = 1, say = { "", "No cutters. A half-eaten sandwich, forty years old, with a very odd bite out of it." } },
				{ at = "speedway:BrakeLine", action = "Pick up", name = "Something in the grass", prop = "BrakeLine", hold = 1, say = { "", "The brake line. It isn't cut. It's been chewed." } },
			} },
			{ kind = "lap", text = "Beat Dale's last lap", at = "speedway:Gate1", car = "Kestrel", pace = 46, color = Color3.fromRGB(236, 146, 60), call = { "rae", "Chewed? CHEWED? ...Hold on. I've got Dale's car running. Finish the lap for him, would you? Follow the ghost." } },
			{ kind = "scene", text = "Pull into the pits", at = "speedway:Pits", within = 220, after = "speedway:Pits", scene = "legendLap" },
		},
		outro = "Track's open again, by the way. Any time you like. Watch for the goat.",
	},
}
