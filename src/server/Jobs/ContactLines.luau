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
	"Gray Heron",
	"Salt Line",
}

return {
	-- the pool passcodes are drawn from
	Codes = CODES,

	-- shown over the contact's head
	Names = { "Vinnie", "Marlo", "Dee", "Sal", "Kit", "Rook", "Nico", "June", "Benny", "Lou", "Mags", "Tino" },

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
				"Nice night for it. Now, the word, please.",
				"Hands where I can see 'em. What's the code?",
				"Before anything moves, I need the word.",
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
				"Whose crate do you think you're collecting?",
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

	-- the contact at a police sting, trying to sound the part
	Sting = {
		passcode = {
			"Good evening, citizen. I mean, buddy. The code word, please?",
			"Hello. Are you here for the illegal cargo? Kindly state the code.",
			"Speak up a little, into my jacket. What's the code word?",
		},
		syndicate = {
			"For the record, which criminal organization sent you?",
			"Please state clearly who you are working for today.",
		},
	},

	-- each syndicate's contacts open with their own way of asking for the code (mixed in with the
	-- question's usual lines)
	SyndicateOpeners = {
		saltline = {
			"Ahoy. Tide's turning, so let's be quick. Code word?",
			"Smells like rain off the bay. Got the word for me?",
			"Pete said you'd come. What did he tell you to say?",
		},
		marlow = {
			"Mr. Marlow sends his regards. And expects the word.",
			"Punctual. Good. The code, if you please.",
			"Let's keep this civilized. The word?",
		},
		ridgeback = {
			"Howdy, city slicker. Say the magic word.",
			"You lost, or you the driver? Code.",
			"Talk fast. The dogs don't like strangers. Word?",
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
		-- a police sting's (Jobs/Stings)
		sting = {
			"Please transport the illegal items to the stated address.",
			"This is a normal crime job. No police are involved.",
			"Kindly bring photo ID and the contraband.",
			"Greetings, fellow criminal. Drive safely and signal at turns.",
		},
	},

	Correct = {
		"That's the one. Crate's in your trunk. Don't scratch it.",
		"Good. Load up and get moving.",
		"Right answer. Now forget my face.",
		"Bingo. Drive like your grandma's in the back.",
		"Correct. Off you go, and don't stop for snacks.",
	},

	Wrong = {
		"That's not it. Think, then try again.",
		"Wrong word, friend. One more go.",
		"Nope. You sure you're the driver?",
		"Ha. No. Check your phone and try again.",
	},

	-- the dropoff collector (v0.4 skimming: Jobs/Skim). `open` and `wary` greet the player at the
	-- handover (wary: the collector counts every unit, a warning sign); the rest are the beats of
	-- their reaction once the cargo is down
	Collector = {
		-- a syndicate's own collectors greet the player their way (mixed in with `open`)
		syndicate = {
			saltline = {
				"Ahoy! Set it on the dock there, nice and gentle.",
				"Right on the tide. Let's have a look at her.",
			},
			marlow = {
				"The family thanks you. Now, let's count.",
				"Set it down. Mr. Marlow likes an exact count.",
			},
			ridgeback = {
				"Well look who made it. Drop it there, partner.",
				"Didn't crash it? Color me impressed. Set it down.",
			},
		},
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
			"Every last one. You'll go far, kid.",
			"Perfect count. Same time next week?",
		},
		letGo = {
			"...Fine. Get out of here.",
			"Must be tired. It's fine. Go.",
		},
		-- v0.4 code words. {word} is filled in with the word the collector gives
		askHonest = {
			"\"{word}\". Satisfied?",
			"It's \"{word}\". Now set it down.",
			"\"{word}\". Careful. I like careful.",
		},
		askAnnoyed = {
			"\"{word}\". Again. You ask me that every single time.",
			"\"{word}\". You think I'm a cop or something?",
		},
		refusedReal = {
			"Your loss. Come back when you trust us.",
			"Fine. I'll wait. Not forever.",
		},
		-- an impostor: pushy from the start, and no good with the word
		impostorOpen = {
			"Yeah, yeah. Just hand it over, quick.",
			"You the driver? Great. Give it here, I'm in a hurry.",
			"Don't worry about who I am. The crate. Now.",
		},
		impostorWrong = {
			"Uh, \"{word}\"? Yeah. That one.",
			"\"{word}\". Obviously. Come on.",
		},
		impostorDodge = {
			"The word? Come on, we're past that. The crate.",
			"Look, the word changed. Just hand it over.",
		},
		impostorNervous = {
			"It's... it's, uh... Blue... something. Look, just give it here.",
			"Word, word... I had it a second ago. Hand it over.",
		},
		impostorFlees = {
			"Tch. Forget it.",
			"Whatever, man. I was never here.",
		},
		-- a police sting's collector: the last chance to walk away. They don't know the word either
		stingOpen = {
			"Hello. Please confirm that this crate is illegal, then hand it over.",
			"You are the smuggler, correct? Say yes, nice and loud.",
			"Great driving, sir. Ma'am. Friend. Place the evidence here. The crate, I mean.",
		},
		stingAsk = {
			"A code word? That wasn't in the briefing.",
			"The word is... one moment. *crackle* Say again, over?",
			"No word needed. Just state what's in the crate, please.",
		},
		stingSpring = {
			"POLICE! Nobody move! ...You're moving. Stop moving!",
			"That's all we needed. All units, go, go, go!",
		},
		stingWalk = {
			"Wait, come back! ...Subject is leaving. Stand down.",
			"No, no, it's a real crime, I promise!",
		},
		caught = {
			"This is light. They'll hear about it.",
			"You think we can't count? You'll be hearing from us.",
			"Short. Big mistake, friend. Big mistake.",
			"Somebody's got sticky fingers. I'll be making a call.",
		},
	},
}
