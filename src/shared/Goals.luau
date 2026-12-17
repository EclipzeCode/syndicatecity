--!strict
-- What a player is working toward, for the phone's Ranks app (client: UI.RanksApp): what each rank
-- unlocks, how many more jobs the next one takes, the next contracts milestone, and what to
-- suggest they do now. Also the order the Ranks app lists players in. Pure (no state), so
-- ServerTests can check it directly; the numbers are all Config's.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local RANKS = Config.Progression.Ranks

local Goals = {}

-- past the top rank there's always a next round number of contracts to reach
local MILESTONES = { 10, 25, 50, 100, 250, 500, 1000 }
-- carrying this much dirty cash is worth a word about the bank
Goals.CarryingALot = 5000

-- The rank's place in Config.Progression.Ranks (1, the lowest, for ids it doesn't know).
function Goals.index(rankId: unknown): number
	for i, rank in RANKS do
		if rank.Id == rankId then
			return i
		end
	end
	return 1
end

-- The kind of job a rank brings with it (Config.Jobs.Kinds).
local function kindFor(rankId: string): any
	for _, kind in Config.Jobs.Kinds :: any do
		if kind.Rank == rankId then
			return kind
		end
	end
	return nil
end

local function thousands(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (text:gsub("^,", ""))
end

-- What reaching the rank lets a player do, in a line.
function Goals.unlocks(rankId: string): string
	local kind = kindFor(rankId)
	if not kind then
		return ""
	end
	if Goals.index(rankId) == 1 then
		return "Backpack jobs: small loads, low risk"
	end
	local name = if kind.Id == "plane" then "Plane drops" else `{kind.Name} jobs`
	local craft = (Config.Dealership.Craft :: any)[kind.Vehicle or ""]
	if craft then
		return `{name}: {kind.PayScale}x a car job's pay. You buy the {string.lower(kind.Vehicle)} (${thousands(craft.Price)})`
	end
	return if kind.Id == "car" then "Car jobs: bigger loads, better pay" else `{name}: {kind.PayScale}x a car job's pay`
end

-- How many more clean deliveries of the player's own rank's jobs reach the next rank: the fewest
-- (all its best-paid tier) and the most (all its smallest). Nil at the top rank.
function Goals.jobsLeft(rankId: unknown, streetRep: number): (number?, number?)
	local at = Goals.index(rankId)
	local following, kind = RANKS[at + 1], kindFor(RANKS[at].Id)
	if not following or not kind then
		return nil, nil
	end
	local need = math.max(0, following.StreetRep - streetRep)
	local least, most = math.huge, 0
	for tier, gain in Config.Progression.Gain :: any do
		if not kind.Tiers or table.find(kind.Tiers, tier) then
			-- (as Jobs/JobKinds.streetRep counts it)
			local rep = math.max(1, math.floor(gain * kind.RepScale + 0.5))
			least = math.min(least, rep)
			most = math.max(most, rep)
		end
	end
	return math.ceil(need / most), math.ceil(need / least)
end

-- How far through their rank the player is, 0 to 1 (1 at the top).
function Goals.progress(rankId: unknown, streetRep: number): number
	local at = Goals.index(rankId)
	local following = RANKS[at + 1]
	if not following then
		return 1
	end
	local from = RANKS[at].StreetRep
	return math.clamp((streetRep - from) / math.max(1, following.StreetRep - from), 0, 1)
end

-- The next round number of contracts after `done`.
function Goals.milestone(done: number): number
	for _, count in MILESTONES do
		if done < count then
			return count
		end
	end
	return (done // 1000 + 1) * 1000
end

-- How things stand with the player: `stage` is the job they're on ("accepted" or "pickedUp").
export type State = {
	rank: string?,
	streetRep: number,
	contracts: number,
	dirtyCash: number,
	stage: string?,
	guided: boolean,
	jailed: boolean,
	escaped: boolean,
}
-- `app` is the phone app that helps ("" for none), `button` what its button says.
export type Suggestion = { title: string, body: string, app: string, button: string }

-- What the player should do next.
function Goals.suggest(state: State): Suggestion
	if state.jailed then
		return { title = "Serve your time", body = "You can take jobs again once you're out.", app = "", button = "" }
	elseif state.escaped then
		return { title = "Lie low", body = "The police are searching for you. Stay out of sight until they give up.", app = "gps", button = "Open GPS" }
	elseif state.stage == "accepted" then
		return { title = "Pick up your cargo", body = "Your contact is waiting. The GPS knows the way.", app = "gps", button = "Open GPS" }
	elseif state.stage then
		return { title = "Finish your delivery", body = "Get the cargo to the dropoff without drawing the police.", app = "gps", button = "Open GPS" }
	elseif state.guided then
		return { title = "Do your first job", body = "There's a small package waiting for you in Contracts.", app = "contracts", button = "Open Contracts" }
	elseif state.dirtyCash >= Goals.CarryingALot then
		local share = math.floor(Config.Police.BustFinePercent * 100 + 0.5)
		return {
			title = "Bank your dirty cash",
			body = `You're carrying ${thousands(state.dirtyCash)}. An arrest costs you {share}% of it. The bank can clean it.`,
			app = "bank",
			button = "Open Bank",
		}
	end
	local following = RANKS[Goals.index(state.rank) + 1]
	local fewest, most = Goals.jobsLeft(state.rank, state.streetRep)
	if following and fewest and most then
		local jobs = if most <= 1 then "One more job" elseif fewest == most then `{most} more jobs` else `{fewest} to {most} more jobs`
		return { title = `Become a {following.Name}`, body = `{jobs} should do it.`, app = "contracts", button = "Find a job" }
	end
	local target = Goals.milestone(state.contracts)
	return {
		title = `Deliver {thousands(target)} contracts`,
		body = `You've done {thousands(state.contracts)}. {thousands(target - state.contracts)} to go.`,
		app = "contracts",
		button = "Find a job",
	}
end

export type Standing = { rank: unknown, streetRep: number, contracts: number, name: string }

-- Whether `a` is listed above `b`: by rank, then Street Rep, then contracts, then name.
function Goals.above(a: Standing, b: Standing): boolean
	local ia, ib = Goals.index(a.rank), Goals.index(b.rank)
	if ia ~= ib then
		return ia > ib
	elseif a.streetRep ~= b.streetRep then
		return a.streetRep > b.streetRep
	elseif a.contracts ~= b.contracts then
		return a.contracts > b.contracts
	end
	return string.lower(a.name) < string.lower(b.name)
end

-- A big number in a few letters: 950, "12.5K", "3M", "2.1B" (rounded down).
function Goals.short(n: number): string
	for _, step in { { size = 1e12, letter = "T" }, { size = 1e9, letter = "B" }, { size = 1e6, letter = "M" }, { size = 1e3, letter = "K" } } do
		if n >= step.size then
			local tenths = math.floor(n / step.size * 10) / 10
			return `{if tenths >= 100 then math.floor(tenths) else tenths}{step.letter}`
		end
	end
	return tostring(math.floor(n))
end

return Goals
