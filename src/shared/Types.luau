--!strict

export type Contract = {
	id: string,
	-- who the job is for: display name, id and color (server: Jobs/Syndicates)
	syndicate: string,
	syndicateId: string?,
	syndicateColor: Color3?,
	pickupName: string,
	dropoffName: string,
	-- what the card promises (0 for undisclosed terms)
	payout: number,
	-- "upfront" | "disclosed" | "undisclosed" (server: Jobs/Payments)
	terms: string?,
	-- the syndicate's message on the card, if any
	note: string?,
	-- on "items" terms: what the job pays with (Market/Goods; payout is their street value)
	goodsName: string?,
	goodsCount: number?,
	-- what kind of job it is (Config.Jobs.Tiers): "Routine", "Standard" or "High-value"
	tier: string?,
	-- what's in the crate; flavor text
	cargo: string?,
	-- how much police attention the cargo draws (Config.Police.Detection scales by this)
	risk: number?,
	-- estimated drive from pickup to dropoff, in seconds
	routeSeconds: number?,
	-- reputation with the syndicate needed to take it (Config.Jobs.Tiers MinReputation)
	minReputation: number?,
	-- how many units the cargo is (v0.4: some can be kept back at the dropoff)
	units: number?,
	-- v0.4 job size (Config.Jobs.Kinds Id: "backpack", "car", "van", "boat", "plane") and the
	-- rank it needs (a Config.Progression.Ranks Id)
	kind: string?,
	rank: string?,
	-- set only in the copy sent to one player: they don't hold the rank for it yet
	needsRank: boolean?,
	-- set only in the copy sent to one player: they don't have the reputation for it yet
	locked: boolean?,
	-- with `locked`: the syndicate won't work with them at all ("banned"), or not until their
	-- bounty is paid ("bounty") (v0.4)
	blocked: string?,
	-- a new player's guided first job (server: GuideService): theirs alone, and nothing can go wrong
	starter: boolean?,
	-- the cargo's rule (a Config.Runs.Traits Id), and the time to beat from the pickup
	trait: string?,
	targetSeconds: number?,
	-- set only in the copy sent to one player: what a police crackdown on the way adds, as a share
	-- of the pay (Events/Crackdown)
	crackdown: number?,
	-- the getaway from a heist (HeistService): the crew splits the pay evenly
	heist: boolean?,
	-- a load for a player syndicate (OutfitService): theirs ("member") or for hire ("outside"), and
	-- what its outside drivers say about it
	outfit: string?,
	rating: string?,
	-- other players can rob this load, and it pays more for it (Config.Pvp); and one that's been
	-- robbed, on its way to somebody else
	highRisk: boolean?,
	stolen: boolean?,
	-- a player syndicate's convoy (ConvoyService): everyone's been told about it
	convoy: boolean?,
}

-- How the player's run is going (server -> client "RunUpdated"), from loading the cargo to the
-- dropoff; times are workspace:GetServerTimeNow().
export type RunView = {
	kind: string?,
	trait: string?,
	startedAt: number,
	target: number,
	arrivedAt: number?,
	crashes: number,
	-- what's happened to an odd load
	harm: number?,
	spotted: boolean,
}

-- How a delivery measured up (BestsService). Times in tenths of a second (Shared/Bests).
--   time        this run's time, when it counts
--   was         the best it beat (nil: there wasn't one; with time only when it's a new best)
--   newBest     it's the player's best on this route
--   friend      a friend who has done this route faster, and their time
--   payout      the biggest payout they've had; streak: the longest streak, when it's a new one
export type BestView = {
	time: number?,
	was: number?,
	newBest: boolean?,
	friend: string?,
	friendTime: number?,
	payout: boolean?,
	streak: number?,
}

-- The Ranks app's bests card: the player's own, and their friends' best where there is one.
export type BestRow = { label: string, kind: string, time: number, friend: string?, friendTime: number? }
export type BestsCard = {
	payout: number,
	streak: number,
	escape: number,
	friendPayout: { name: string, value: number }?,
	friendStreak: { name: string, value: number }?,
	friendEscape: { name: string, value: number }?,
	routes: { BestRow },
}

-- Sent only to the player who accepted the contract, with the "accepted" update.
export type ContractDetails = {
	-- what a police crackdown on the way adds to the pay (with "pickedUp")
	crackdown: number?,
	-- the code word the pickup contact asks for (with "accepted")
	passcode: string?,
	-- how the player's reputation with the syndicate changed (with "delivered", "failed", "busted")
	reputation: number?,
	-- money paid to the player now: upfront with "pickedUp", on delivery with "delivered"
	paid: number?,
	-- what went to paying off a debt to the syndicate instead (with "delivered")
	repaid: number?,
	-- set with "delivered" when the syndicate paid less than it promised
	scammed: boolean?,
	-- what the player now owes the syndicate (with "failed" and "busted" after upfront pay)
	debt: number?,
	-- v0.4 code words: with "pickedUp", who to hand the cargo to (and the word again); with
	-- "failed", set when it was handed to an impostor
	collector: string?,
	impostor: boolean?,
	-- a police sting: "sprung" with "failed" (the cargo was handed to a cop); with "canceled",
	-- "walked" (turned down with the cargo loaded: `paid` is the syndicate's thanks) or "dodged"
	-- (dropped before the pickup)
	sting: ("sprung" | "walked" | "dodged")?,
	-- on "items" terms, with "delivered": how many units of goodsName were handed over, and how
	-- many of them are hot
	goods: number?,
	hot: number?,
	-- v0.4 skimming, with "delivered": units of the cargo the player kept back, and whether the
	-- collector noticed (then only the units handed over were paid for)
	skimmed: number?,
	caught: boolean?,
	-- v0.4 ranks, with "delivered": Street Rep earned, and the rank's name if it reached a new one
	streetRep: number?,
	promoted: string?,
	-- with "delivered": the bonuses earned ("fast", "smooth", "unseen") and what they came to, and
	-- what the cargo lost on the way (both already in `paid`)
	bonuses: { string }?,
	bonusPaid: number?,
	cargoLost: number?,
	-- with "delivered": what the job added to the hot streak's pot
	streakAdded: number?,
	-- with "delivered": extra pay for a surprise on the way (already in `paid`)
	surprisePaid: number?,
	-- with "delivered": what the player's rank added (already in `paid`)
	rankPaid: number?,
	-- a heist's Talker did the handover: the buyer's extra
	talkPaid: number?,
	-- with "failed": the rival syndicate that took the cargo
	robbedBy: string?,
	-- picked up: the load was taken off this player
	robbedFrom: string?,
	-- with "rerouted" (the contract has the new dropoff): what the new address pays on top, or who
	-- the load was sold to, and which syndicate that let down (`reputation` and `debt` are theirs)
	extra: number?,
	buyer: string?,
	betrayed: string?,
	-- v0.4 plane drops, with "failed": the crate missed the drop zone
	missed: boolean?,
	-- on every update about a job the player is only riding along on: the host's name. With
	-- "delivered", `paid` and `streetRep` are the partner's own, and `unpaid` is why they got
	-- nothing: not there at the end, not along for enough of it, or over the hour's limit
	host: string?,
	unpaid: ("away" | "ride" | "limit")?,
	-- with "delivered": the host's extra for bringing a partner (already in `paid`)
	partnerBonus: number?,
	-- with "delivered": how the run measured up to the player's bests (BestsService)
	best: BestView?,
	-- with "delivered": what being a good team added to both parts (0.1: 10%)
	teamShare: number?,
	-- the host was arrested, and this is who has the cargo now: with "busted", they're trying to
	-- finish the job; with "delivered" and "failed", how that went
	finishedBy: string?,
	-- with "pickedUp": the player has taken over the job of this (arrested) host
	finishing: string?,
}

-- Jobs with a friend, for the card and notices (PartnerController):
--   "invite": `name` asks the player along on their job: the cargo, where to, and roughly the pay
--   "rider": `name` (`userId`) got in the host's car; ask them along?
--   "clear": the invite's off the table
--   "note": just something to say
-- A heist, for the crew's screens (server: HeistService; client: HeistController).
--   kind "call": the host is offered one (pay is about each one's share); "clear": the call's gone;
--   "note": news; "state": how it's going (nil fields: not yet, or no longer); "over": it's done
export type HeistMark = { position: Vector3, kind: "guard" | "camera" | "site" | "switch" | "plane", label: string }
-- the plan (Config.Heist.Plan): roles are who has each one ("driver", "muscle", "lookout",
-- "talker"); `via` is the back roads' point, if there's a way round to this buyer
export type HeistPlan = {
	vehicle: "van" | "car" | "plane",
	route: "straight" | "back",
	cop: boolean,
	lookout: boolean,
	locked: boolean,
	-- the crew's few enough for the car or plane
	smallAllowed: boolean,
	via: Vector3?,
	roles: { [string]: string },
	spikes: number,
}
export type HeistUpdate = {
	plan: HeistPlan?,
	kind: "call" | "clear" | "note" | "state" | "over",
	title: string?,
	text: string?,
	syndicate: string?,
	pay: number?,
	seconds: number?,
	-- "scout" | "take" | "getaway"
	stage: string?,
	-- which one (Config.Heist's "Docks" or "Airfield"), and where it is
	where: string?,
	site: Vector3?,
	scouted: boolean?,
	marks: { HeistMark }?,
	crates: number?,
	loaded: number?,
	-- server time the clock runs out, and what's keeping the guards busy ("talk" | "distract")
	clockEndsAt: number?,
	cover: string?,
	alarm: boolean?,
	-- the van, once it's left the docks with the goods
	buyer: string?,
}

-- Someone other players can go after (HuntService), for those who could.
export type HuntView = {
	id: string,
	kind: "price" | "convoy",
	-- gone: with what became of it
	over: boolean?,
	text: string?,
	name: string?,
	userId: number?,
	amount: number?,
	-- where they are, or with a radius, a circle they're somewhere in
	position: Vector3?,
	radius: number?,
	color: Color3?,
	-- server time it runs out
	endsAt: number?,
	-- a convoy: what it's driving, and whether a second car's guarding it
	ride: string?,
	escort: boolean?,
	-- a convoy that isn't going anywhere: its crew are out (how many are still standing), and the
	-- load's there for the taking
	stopped: boolean?,
	left: number?,
}
-- A district somebody holds, for the map; and a fight over one, for the two sides.
export type TurfZone = { center: Vector3, size: Vector2, color: Color3, name: string, holder: string }
export type TurfFight = {
	district: string,
	place: string,
	position: Vector3,
	radius: number,
	stage: "gather" | "fight" | "over",
	defending: boolean,
	rival: string,
	mine: number,
	theirs: number,
	of: number,
	endsAt: number,
	text: string?,
}
export type ArenaView = {
	stage: "count" | "fight" | "break" | "over",
	mode: string,
	side: number,
	mine: number,
	theirs: number,
	of: number,
	endsAt: number,
	mates: { string },
	foes: { string },
	text: string?,
	won: boolean?,
}

-- What a server event is up to (EventService), for everyone who has events on.
export type EventView = {
	event: string,
	-- a hot drop: "falling" | "down" | "carried"; a crackdown: "on"; any event: "over"
	stage: string,
	title: string?,
	text: string?,
	place: string?,
	position: Vector3?,
	carrier: string?,
	carrierId: number?,
	buyers: { { name: string, position: Vector3 } }?,
	pay: number?,
	-- a crackdown: how big the district is, its checkpoints and what jobs through it pay on top
	zone: Vector2?,
	checkpoints: { Vector3 }?,
	share: number?,
	-- server time it lands, and it's over
	landsAt: number?,
	endsAt: number?,
}

export type PartnerUpdate = {
	kind: "invite" | "rider" | "clear" | "note",
	name: string?,
	userId: number?,
	cargo: string?,
	place: string?,
	pay: number?,
	seconds: number?,
	title: string?,
	text: string?,
}

-- What a syndicate holds against the player (v0.4 retaliation), for the phone: how far up the
-- ladder they are ("warning" | "fine" | "squad" | "bounty" | "banned"), any bounty, and whether
-- their car is out hunting the player right now
export type GrudgeView = {
	syndicateId: string,
	syndicate: string,
	color: Color3,
	level: number,
	stage: string,
	bounty: number,
	banned: boolean,
	hunting: boolean,
}

-- What the dropoff handover shows (v0.4 skimming): the collector, the cargo and its units, what
-- the fence pays for one kept unit and whether kept units are hot, and the collector's opening
-- line (`wary`: they've said they count every unit, a warning sign)
export type HandoverView = {
	-- the syndicate's color, for the name plate
	color: Color3?,
	collector: string,
	syndicate: string,
	cargo: string,
	units: number,
	minHanded: number,
	unitOffer: number,
	hot: boolean,
	line: string,
	wary: boolean,
	-- whose job it is, when the player is only standing in for them: no keeping anything back
	owner: string?,
	-- who's talking (the collector, or an impostor): their lines show over their head
	npc: Model?,
}

-- A rival's offer for the load (server -> client "BuyerOffer"; SurpriseService).
export type BuyerOffer = {
	buyer: string,
	color: Color3,
	cargo: string,
	price: number,
	place: string,
	-- who the job is for, and what they've already paid upfront (it would be owed back)
	syndicate: string,
	owed: number,
	-- workspace:GetServerTimeNow() when it's off the table
	expiresAt: number,
}

-- "accepted" | "pickedUp" | "rerouted" | "delivered" | "failed" | "busted" | "canceled"
export type JobStatus = string

export type VehicleTuning = {
	Size: Vector3,
	CabinHeight: number,
	RideHeight: number,
	SpringTravel: number,
	WheelRadius: number,
	MaxSpeed: number,
	ReverseSpeed: number,
	Acceleration: number,
	Brake: number,
	TurnRate: number,
	Grip: number,
	-- v0.4: "boat" or "plane" (nil: a car), the rank needed to take one out, and the boat's and
	-- plane's own numbers (Config.Vehicles.Types)
	Kind: string?,
	-- "supercar" or "bike"
	Class: string?,
	Rank: string?,
	Draft: number?,
	TaxiTurnRate: number?,
	TakeoffSpeed: number?,
	StallSpeed: number?,
	ClimbRate: number?,
	SinkRate: number?,
	MaxAltitude: number?,
	CrashSpeedLoss: number?,
	-- v0.6 the plane's landing help: below FlareHeight studs over the ground it levels its
	-- wings and nose and comes down no faster than TouchdownSink studs/s
	FlareHeight: number?,
	TouchdownSink: number?,
	-- v0.6 garage parts (VehiclePhysics.withParts): on grass and sand, these replace
	-- Config.Vehicles.Offroad's speed and acceleration factors
	OffroadSpeedFactor: number?,
	OffroadAccelFactor: number?,
}

-- A player's public stats, as the Ranks app's search and top 100 show them (PublicStatsService).
-- `hidden` only ever comes back to the player themselves.
export type PublicProfile = {
	userId: number,
	name: string,
	displayName: string,
	rank: string,
	streetRep: number,
	contracts: number,
	hidden: boolean,
}
-- `message` says why there's no profile.
export type PlayerLookup = { ok: boolean, message: string?, profile: PublicProfile? }
export type BoardEntry = { userId: number, name: string, displayName: string, contracts: number }
-- The top 100, best first. `ok` is false when it couldn't be read; `hidden`, whether the player
-- asking keeps their own stats off it.
export type BoardView = { ok: boolean, entries: { BoardEntry }, hidden: boolean }

return {}
