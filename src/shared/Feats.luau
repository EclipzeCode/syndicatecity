--!strict
-- Feats: things worth doing once, or a number of times, each with something to show for it. A title
-- to wear after your rank, or a look for your cars (Shared/Looks). They're never sold, there's no
-- time limit on any of them, and nothing is lost by not playing.
--
-- Kept in the save as Data.feats (server: FeatService, which counts them); the phone's Feats app
-- shows this list.

export type Reward = {
	-- a title, or a look (Shared/Looks id) with the name to show for it
	title: string?,
	look: string?,
	name: string,
}
export type Feat = {
	id: string,
	name: string,
	-- what to do, in the player's words
	text: string,
	goal: number,
	-- which part of the game, to group them by
	group: "Runs" | "Police" | "Friends" | "Money" | "Players" | "Street" | "Backlot" | "Story" | "Side Jobs",
	reward: Reward,
}
export type State = { progress: { [string]: number }, done: { [string]: number }, title: string, pinned: string }

local Feats = {}

local function title(name: string): Reward
	return { title = name, name = name }
end
local function look(id: string, name: string): Reward
	return { look = id, name = name }
end

Feats.Groups = { "Runs", "Police", "Friends", "Money", "Players", "Street", "Backlot", "Story", "Side Jobs" }

Feats.List = {
	{ id = "contracts", name = "Regular", text = "Deliver 12 contracts", goal = 12, group = "Runs", reward = look("horn.twotone", "Two-tone horn") },
	{ id = "smooth", name = "Not a Scratch", text = "Earn the smooth driving bonus 10 times", goal = 10, group = "Runs", reward = title("Clean Hands") },
	{ id = "unseen", name = "Who?", text = "Earn the never followed bonus 15 times", goal = 15, group = "Runs", reward = title("Nobody Special") },
	{ id = "fast", name = "Ahead of Schedule", text = "Earn the fast delivery bonus 25 times", goal = 25, group = "Runs", reward = look("wheels.turbine", "Turbine wheels") },
	{ id = "streak", name = "Can't Miss", text = "Get a hot streak of 10 deliveries", goal = 10, group = "Runs", reward = title("On Fire") },
	{ id = "fragile", name = "Handle with Care", text = "Deliver 10 fragile loads without a crash", goal = 10, group = "Runs", reward = title("White Glove") },
	{ id = "odd", name = "No Questions Asked", text = "Deliver 10 odd loads: goats, ice, pianos and things that tick", goal = 10, group = "Runs", reward = title("Goat Wrangler") },
	{ id = "boat", name = "Sea Legs", text = "Finish 10 boat jobs", goal = 10, group = "Runs", reward = title("Harbor Rat") },
	{ id = "nightflight", name = "Red-Eye", text = "Land a plane at night 5 times", goal = 5, group = "Runs", reward = title("Night Owl") },

	{ id = "evade", name = "They Went That Way", text = "Lose the police 10 times while wanted", goal = 10, group = "Police", reward = look("livery.Getaway", "Getaway livery") },
	{ id = "drain", name = "Down the Drain", text = "Break out of jail through the drain", goal = 1, group = "Police", reward = title("Slippery") },
	{ id = "tunnel", name = "Spoon and a Dream", text = "Dig your way out of jail", goal = 1, group = "Police", reward = title("The Mole") },
	{ id = "jailbreak", name = "Leave Nobody Behind", text = "Blow the jail wall and get 3 people out", goal = 3, group = "Friends", reward = title("Wrecking Ball") },
	{ id = "officer", name = "Other Side of the Law", text = "Make 15 arrests on patrol", goal = 15, group = "Police", reward = title("Double Agent") },
	{ id = "helicopter", name = "Off the Radar", text = "Lose the police helicopter 3 times", goal = 3, group = "Police", reward = title("Off the Radar") },
	{ id = "yard", name = "From Downtown", text = "Make 10 three-pointers in the jail yard", goal = 10, group = "Police", reward = title("Yard Legend") },
	{ id = "rivals", name = "Better Luck Next Time", text = "Beat rivals chasing your load 5 times", goal = 5, group = "Police", reward = title("Not Today") },
	{ id = "quiet", name = "In and Out", text = "Rob a place without setting off its alarm", goal = 1, group = "Police", reward = title("Soft Shoes") },

	{ id = "partner", name = "Better Together", text = "Finish 10 jobs with a friend along", goal = 10, group = "Friends", reward = look("horn.duet", "Duet horn") },
	{ id = "crew", name = "Full House", text = "Finish a job with a crew of four", goal = 1, group = "Friends", reward = look("livery.Squad", "Squad livery") },
	{ id = "heist", name = "The Big One", text = "Pull off a heist", goal = 1, group = "Friends", reward = look("wheels.vault", "Vault wheels") },
	{ id = "heists", name = "Old Hands", text = "Pull off 5 heists", goal = 5, group = "Friends", reward = title("Inside Job") },

	{ id = "supercars", name = "Full Garage", text = "Own all three supercars", goal = 3, group = "Money", reward = look("finish.pearl", "Pearl finish") },
	{ id = "hideouts", name = "Property Ladder", text = "Own all three hideouts", goal = 3, group = "Money", reward = title("Landlord") },
	{ id = "laundered", name = "Family Business", text = "Put $250,000 through a business of your own", goal = 250000, group = "Money", reward = title("Pillar of the Community") },
	{ id = "kingpin", name = "Top of the Tree", text = "Reach Kingpin", goal = 1, group = "Money", reward = look("wheels.crown", "Crown wheels") },

	{ id = "risky", name = "Worth the Trouble", text = "Deliver 10 high-risk loads", goal = 10, group = "Players", reward = title("Daredevil") },
	{ id = "robber", name = "Finders Keepers", text = "Deliver 5 loads taken off other players", goal = 5, group = "Players", reward = title("Highway Robber") },
	{ id = "takeback", name = "I'll Have That Back", text = "Take back a load somebody robbed from you", goal = 1, group = "Players", reward = title("Repo") },
	{ id = "knockouts", name = "Heavyweight", text = "Win 10 fair fights with other players", goal = 10, group = "Players", reward = title("Heavyweight") },
	{ id = "marked", name = "Still Standing", text = "Outlast a price on your head 3 times", goal = 3, group = "Players", reward = title("Untouchable") },
	{ id = "turf", name = "Local Authority", text = "Help your syndicate take 5 districts", goal = 5, group = "Players", reward = title("Block Captain") },
	{ id = "shakedown", name = "Light Fingers", text = "Get into 5 other players' tills", goal = 5, group = "Players", reward = title("Light Fingers") },
	{ id = "doorstep", name = "Get Off My Porch", text = "See off 5 raids on your business", goal = 5, group = "Players", reward = title("Doorkeeper") },
	{ id = "escort", name = "Coming Through", text = "Escort 5 convoys all the way", goal = 5, group = "Players", reward = title("Right of Way") },
	{ id = "arena", name = "Undisputed", text = "Win 10 arena matches", goal = 10, group = "Players", reward = title("Undisputed") },

	{ id = "racer", name = "First Across", text = "Win 10 street races", goal = 10, group = "Street", reward = title("Street Racer") },
	{ id = "midnight", name = "Midnight Run", text = "Win a street race at night", goal = 1, group = "Street", reward = title("Midnight") },
	{ id = "jumps", name = "Frequent Flyer", text = "Beat the target on every stunt jump", goal = 6, group = "Street", reward = title("Airborne") },
	{ id = "drifts", name = "Sideways", text = "Beat the target in every drift area", goal = 3, group = "Street", reward = title("Sideways") },
	{ id = "traps", name = "Say Cheese", text = "Beat the target at every speed trap", goal = 5, group = "Street", reward = title("Lead Foot") },

	{ id = "pool", name = "Corner Pocket", text = "Win 5 games of pool against someone", goal = 5, group = "Backlot", reward = title("The Shark") },
	{ id = "darts", name = "Steady Hands", text = "Score 200 with nine darts", goal = 200, group = "Backlot", reward = title("Steady Hands") },
	{ id = "getaway", name = "High Score", text = "Get 600 points on Getaway", goal = 600, group = "Backlot", reward = title("Button Masher") },
	{ id = "stack", name = "Stacked High", text = "Stack 25 crates on the arcade machine", goal = 25, group = "Backlot", reward = title("Crate Expectations") },
	{ id = "meet", name = "Best in Show", text = "Win a car meet at the Backlot", goal = 1, group = "Backlot", reward = title("Best in Show") },

	{ id = "storyhalf", name = "One of Us", text = "Finish 7 of Mags' missions", goal = 7, group = "Story", reward = title("One of Us") },
	{ id = "story", name = "Checkmate", text = "Finish the story", goal = 12, group = "Story", reward = look("horn.fanfare", "Fanfare horn") },
	{ id = "handstories", name = "Good Listener", text = "Help June, Benny and Tino with their own business", goal = 3, group = "Story", reward = look("glow.ember", "Ember underglow") },
	{ id = "hands", name = "Dream Team", text = "Get one of your hired crew to level 5", goal = 1, group = "Story", reward = title("The Boss") },
	{ id = "ducks5", name = "Odd Duck", text = "Find 5 lucky ducks", goal = 5, group = "Story", reward = title("Odd Duck") },
	{ id = "ducks10", name = "Squeaky Clean", text = "Find 10 lucky ducks", goal = 10, group = "Story", reward = look("horn.duck", "Duck horn") },
	{ id = "ducks20", name = "Duck Detective", text = "Find 20 lucky ducks", goal = 20, group = "Story", reward = title("Duck Detective") },
	{ id = "ducks30", name = "Bath Time", text = "Find 30 lucky ducks", goal = 30, group = "Story", reward = look("glow.gold", "Rubber duck underglow") },
	{ id = "ducks40", name = "Quack Dealer", text = "Find 40 lucky ducks", goal = 40, group = "Story", reward = title("Quack Dealer") },
	{ id = "ducks50", name = "All in a Row", text = "Find all 50 lucky ducks", goal = 50, group = "Story", reward = look("finish.chrome", "Chrome finish") },

	{ id = "tale_saltline", name = "Leave the Light On", text = "Finish Marina's tale", goal = 1, group = "Story", reward = look("livery.Marigold", "Marigold paint") },
	{ id = "tale_marlow", name = "With Cream", text = "Finish Nadia's tale", goal = 1, group = "Story", reward = look("livery.Halcyon", "Halcyon paint") },
	{ id = "tale_ridgeback", name = "Two Coffees", text = "Finish Boone's tale", goal = 1, group = "Story", reward = look("livery.Tully", "Tully & Briggs paint") },
	{ id = "tale_cards", name = "Many Happy Returns", text = "Finish June's tale", goal = 1, group = "Story", reward = look("livery.Sunset", "Sunset Motel paint") },
	{ id = "tale_chair", name = "Queen of Hearts", text = "Find out who cheated Ellis", goal = 1, group = "Story", reward = look("livery.Queen", "Queen of Hearts paint") },
	{ id = "tale_lap", name = "Lap 41", text = "Finish the last lap at Prairie Speedway", goal = 1, group = "Story", reward = look("livery.Prairie", "Prairie '74 paint") },
	{ id = "tale_bees", name = "Less Clove", text = "Find out who's sending the honey", goal = 1, group = "Story", reward = look("livery.Honey", "Honeycomb paint") },
	{ id = "tale_kettle", name = "Trusted with Hot Water", text = "Find Sabine's kettle", goal = 1, group = "Story", reward = title("Kettle Keeper") },

	{ id = "rider", name = "Free Ride", text = "Jump on the freight train", goal = 1, group = "Side Jobs", reward = title("Stowaway") },
	{ id = "train", name = "Uncoupled", text = "Take the load off the freight train", goal = 1, group = "Side Jobs", reward = title("Trainspotter") },
	{ id = "trains", name = "Off the Rails", text = "Take 5 loads off the freight train", goal = 5, group = "Side Jobs", reward = title("Off the Rails") },
	{ id = "vault", name = "House Money", text = "Empty the vault under the Golden Volt", goal = 1, group = "Side Jobs", reward = title("House Money") },
	{ id = "vaultquiet", name = "Nobody Heard a Thing", text = "Empty the vault without setting off the alarm", goal = 1, group = "Side Jobs", reward = title("The Ghost") },
	{ id = "routes", name = "The Back Way", text = "Pay for every smuggling route", goal = 1, group = "Side Jobs", reward = title("Pathfinder") },
	{ id = "backways", name = "Not on the Map", text = "Use a smuggling route 15 times", goal = 15, group = "Side Jobs", reward = title("Off the Map") },
	{ id = "lifts", name = "Room for One More", text = "Give 5 hitchhikers a lift", goal = 5, group = "Side Jobs", reward = title("Good Samaritan") },
	{ id = "roadside", name = "Stopped to Look", text = "Stop for 10 people or things at the roadside", goal = 10, group = "Side Jobs", reward = title("Sightseer") },
} :: { Feat }

local byId: { [string]: Feat } = {}
local byLook: { [string]: Feat } = {}
for _, feat in Feats.List do
	byId[feat.id] = feat
	if feat.reward.look then
		byLook[feat.reward.look] = feat
	end
end

function Feats.get(id: unknown): Feat?
	return if typeof(id) == "string" then byId[id] else nil
end

-- The feat that gives this look, if one does.
function Feats.forLook(look: string): Feat?
	return byLook[look]
end

function Feats.new(): State
	return { progress = {}, done = {}, title = "", pinned = "" }
end

function Feats.isDone(state: State, id: string): boolean
	return state.done[id] ~= nil
end

-- Moves a feat on to `value` (never back). Returns whether that finished it.
function Feats.reach(state: State, id: string, value: number, now: number): boolean
	local feat = byId[id]
	if not feat or state.done[id] then
		return false
	end
	local reached = math.min(feat.goal, math.max(state.progress[id] or 0, math.floor(value)))
	if reached <= 0 then
		return false
	end
	state.progress[id] = reached
	if reached < feat.goal then
		return false
	end
	state.done[id] = now
	state.progress[id] = nil
	if state.pinned == id then
		state.pinned = ""
	end
	return true
end

function Feats.progress(state: State, id: string): number
	local feat = byId[id]
	return if not feat then 0 elseif state.done[id] then feat.goal else state.progress[id] or 0
end

return Feats
