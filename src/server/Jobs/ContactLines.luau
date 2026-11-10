--!strict
-- What pickup contacts say. Server-only (it lives in ServerScriptService), so clients never see
-- the answer pools. Add lines or whole questions here; the dialogue UI renders whatever the
-- server sends.
--
-- Each question names the contract fact it checks (`answer`):
--   "passcode"  the code word the player got on their phone when they accepted the contract
--   "syndicate" who the contract is for (shown on every contract card)
-- `decoys` are the wrong options; two are drawn at random, never equal to the right answer.

export type Question = {
	id: string,
	weight: number,
	answer: "passcode" | "syndicate",
	lines: { string },
	decoys: { string },
}

local CODES = {
	"Blue Lantern",
	"Midnight Run",
	"Cold Harbor",
	"Silver Fox",
	"Red Ledger",
	"Paper Moon",
	"Iron Gate",
	"Quiet Tide",
	"Black Orchid",
	"North Star",
	"Glass Key",
	"Copper Kettle",
	"Velvet Road",
	"Last Ferry",
	"Grey Heron",
	"Salt Line",
}

return {
	-- the pool passcodes are drawn from
	Codes = CODES,

	-- shown over the contact's head
	Names = { "Vinnie", "Marlo", "Dee", "Sal", "Kit", "Rook", "Nico", "June" },

	Questions = {
		{
			id = "code",
			weight = 3,
			answer = "passcode",
			lines = {
				"You're here for the pickup? What's the code?",
				"Quiet. Give me the word before we talk.",
				"Took your time. Code?",
				"Don't look at the crates. Look at me. Password?",
			},
			decoys = CODES,
		},
		{
			id = "sender",
			weight = 1,
			answer = "syndicate",
			lines = {
				"Who sent you?",
				"Who are you running for?",
			},
			decoys = { "Southside Kings", "The Dock Rats", "Lucky Seven Crew", "The Orchard Boys", "Night Market Union" },
		},
	} :: { Question },

	-- the contact's opening line when they're jumpy (the "nervous" warning sign), by question
	Nervous = {
		passcode = {
			"Hey, hey. Quick, before anyone sees. Code?",
			"You weren't followed, right? Right. What's the word?",
			"Ok ok ok. Code. Then we never met.",
		},
		syndicate = {
			"Who sent you? And don't lie, I'm not in the mood.",
			"Wait. Who are you working for? Say it quiet.",
		},
	},

	-- notes on the contract card. Honest jobs sometimes carry an ordinary one; the "note" warning
	-- sign is a shady one
	Notes = {
		honest = {
			"Usual drop. Usual rate.",
			"Handle with care.",
			"No detours.",
			"Be on time and we'll be good.",
		},
		shady = {
			"Money's good, trust us. Don't ask where it comes from.",
			"Payment at the drop. Probably.",
			"Don't count it in front of anyone.",
			"Bonus if you don't ask questions.",
			"Come alone. Leave the phone in the car.",
		},
	},

	Correct = {
		"That's the one. Crate's in your trunk. Don't scratch it.",
		"Good. Load up and get moving.",
		"Right answer. Now forget my face.",
	},

	Wrong = {
		"That's not it. Think, then try again.",
		"Wrong word, friend. One more go.",
		"Nope. You sure you're the driver?",
	},

	-- the dropoff collector (v0.4 skimming: Jobs/Skim). `open` and `wary` greet the player at the
	-- handover (wary: the collector counts every unit, a warning sign); the rest are the beats of
	-- their reaction once the cargo is down
	Collector = {
		open = {
			"Set it down there. That all of it?",
			"Right on time. Let's see what you brought.",
			"Put it there and step back.",
		},
		wary = {
			"I count every unit. Every single one.",
			"Set it down. Slowly. I'll be counting.",
			"Last driver came up short. Don't be the last driver.",
		},
		count = {
			"One, two, three...",
			"Let's see here...",
		},
		pause = {
			"...",
			"Hm.",
			"Wait.",
		},
		recount = {
			"Hold on. Let me count that again.",
			"That's not right. Again, from the top.",
			"Funny. I make it less than it should be.",
		},
		fine = {
			"Count's good. Pleasure doing business.",
			"All there. Off you go.",
			"That's the lot. Don't hang around.",
		},
		letGo = {
			"...Fine. Get out of here.",
			"Must be tired. It's fine. Go.",
		},
		caught = {
			"This is light. They'll hear about it.",
			"You think we can't count? You'll be hearing from us.",
			"Short. Big mistake, friend. Big mistake.",
		},
	},
}
