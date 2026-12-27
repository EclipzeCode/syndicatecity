--!strict
-- What to do next: a short list of good things for a player to do right now, best first, given their
-- rank, their money, who's on and what's going on (server: IdeasService works out the State; client:
-- WhatNowController shows them one at a time). Pure, so ServerTests can check it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConvoyText = require(script.Parent.ConvoyText)
local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)

local Ideas = {}

export type Hunt = { id: string, name: string, amount: number, kind: string }
export type State = {
	rank: string,
	streetRep: number,
	contracts: number,
	dirtyCash: number,
	cleanCash: number,
	-- how many others are on
	others: number,
	pot: number,
	outfit: boolean,
	-- a district their syndicate could go and take, if any
	turf: string?,
	convoy: boolean,
	hunts: { Hunt },
	crackdown: string?,
	-- the next car and hideout up from what they have, and what each costs
	car: { name: string, price: number, shop: string }?,
	hideout: { name: string, price: number }?,
	-- the cheapest business they could buy, if they haven't one
	front: { name: string, price: number }?,
	-- a street race they haven't won yet
	race: string?,
	-- there's a place on a police shift
	patrol: boolean?,
	-- they have never been to the Backlot
	hangout: boolean?,
	-- a mission on hold, or one they could start
	story: { name: string, who: string, held: boolean }?,
	-- the vault under the casino: "plan" (there's groundwork to do) or "ready"
	casino: string?,
	-- the freight train's out there now
	train: boolean?,
}
export type Idea = {
	id: string,
	title: string,
	body: string,
	button: string,
	-- where the button goes: a phone app, the nearest place of a kind on the map, or a hunt
	app: string?,
	place: string?,
	hunt: string?,
	weight: number,
}

local MANY = 5

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. (text:gsub("^,", ""))
end

function Ideas.list(state: State): { Idea }
	local list: { Idea } = {}
	local function add(idea: Idea)
		table.insert(list, idea)
	end
	local rank = Goals.index(state.rank)
	local runner = rank >= Goals.index(Config.Pvp.MinRank)

	if state.dirtyCash >= Goals.CarryingALot then
		add({
			id = "bank",
			title = "Bank your cash",
			body = `You've got {money(state.dirtyCash)} on you. An arrest or a knockout costs you some of it.`,
			button = "Take me there",
			place = "bank",
			weight = 100,
		})
	end
	for _, hunt in state.hunts do
		add({
			id = hunt.id,
			title = if hunt.kind == "price" then `Go after {hunt.name}` else ConvoyText.title(hunt :: any),
			body = if hunt.kind == "price"
				then `There's {money(hunt.amount)} on their head.`
				else `Break it down, knock out the crew, and the load's worth {money(hunt.amount)} to you. Bring a car to put it in.`,
			button = "Go after them",
			hunt = hunt.id,
			weight = 90 + hunt.amount / 10000,
		})
	end
	local following = Config.Progression.Ranks[rank + 1]
	local fewest, most = Goals.jobsLeft(state.rank, state.streetRep)
	if following and fewest and most and fewest <= 3 then
		add({
			id = "rank",
			title = `Become a {following.Name}`,
			body = `{if most <= 1 then "One more job" elseif fewest == most then `{most} more jobs` else `{fewest} to {most} more jobs`} should do it. {Goals.unlocks(following.Id)}.`,
			button = "Find a job",
			app = "contracts",
			weight = 85,
		})
	end
	if state.pot > 0 then
		add({
			id = "streak",
			title = "Collect your streak",
			body = `There's {money(state.pot)} in your hot streak's pot, and a lost load would lose it. The bank pays it out. Or push your luck.`,
			button = "Take me there",
			place = "bank",
			weight = 40 + math.min(35, state.pot / 100),
		})
	end
	if state.convoy then
		add({
			id = "convoy",
			title = "Run a convoy",
			body = "Your syndicate can send out a big van load. Everyone will want it, so bring an escort.",
			button = "Open Rivals",
			app = "rivals",
			weight = 72,
		})
	end
	if state.turf then
		add({
			id = "turf",
			title = `Take {state.turf}`,
			body = `Deliver there to win your syndicate a foothold. Holding it pays {math.round(Config.Pvp.Turf.PayShare * 100)}% more.`,
			button = "Open Rivals",
			app = "rivals",
			weight = 55,
		})
	end
	if state.car and state.cleanCash >= state.car.price then
		add({
			id = "car",
			title = `Buy yourself a {state.car.name}`,
			body = `You can afford it: {money(state.car.price)} at {state.car.shop}.`,
			button = "Take me there",
			place = "dealer",
			weight = 68,
		})
	end
	if state.hideout and state.cleanCash >= state.hideout.price then
		add({
			id = "hideout",
			title = `Get a {string.lower(state.hideout.name)}`,
			body = `Somewhere to keep cash the police can't take off you. It's {money(state.hideout.price)}.`,
			button = "Open Hideouts",
			app = "hideouts",
			weight = 62,
		})
	end
	if state.front and state.cleanCash >= state.front.price then
		add({
			id = "front",
			title = `Open a {string.lower(state.front.name)}`,
			body = `A business of your own cleans your cash and brings in customers. It's {money(state.front.price)}.`,
			button = "Open Hideouts",
			app = "hideouts",
			weight = 61,
		})
	end
	if state.crackdown and runner then
		add({
			id = "crackdown",
			title = `Run {state.crackdown}`,
			body = "The police are all over it, so jobs through there pay more.",
			button = "Find a job",
			app = "contracts",
			weight = 60,
		})
	end
	if runner then
		add({
			id = "risky",
			title = "Take a high-risk job",
			body = `They pay {math.round((Config.Pvp.HighRisk.PayScale - 1) * 100)}% more, and anyone can try to take the load off you.`,
			button = "Find a job",
			app = "contracts",
			weight = if state.others > 0 then 48 else 38,
		})
	end
	if state.others > 0 then
		add({
			id = "partner",
			title = "Bring someone along",
			body = "Take a job, then walk up to another player and invite them. They ride shotgun, and you're both paid.",
			button = "Find a job",
			app = "contracts",
			weight = 45,
		})
		if runner then
			add({
				id = "arena",
				title = "Fight in the arena",
				body = "Same guns for everyone, and nothing to lose.",
				button = "Open Rivals",
				app = "rivals",
				weight = 35,
			})
		end
		if not state.outfit and Goals.index(state.rank) >= Goals.index(Config.Outfits.Rank) and state.cleanCash >= Config.Outfits.Fee then
			add({
				id = "outfit",
				title = "Start a syndicate",
				body = `You can afford it: {money(Config.Outfits.Fee)}. Hold turf, run convoys and share a safe.`,
				button = "Open Syndicate",
				app = "outfit",
				weight = 58,
			})
		end
	end
	if state.story then
		add({
			id = "story",
			title = if state.story.held then `Get back to {state.story.name}` else `See {state.story.who}`,
			body = if state.story.held then "It's on hold, right where you left it." else `There's work going: {state.story.name}.`,
			button = "Open Tales",
			app = "tales",
			weight = 64,
		})
	end
	if state.train then
		add({
			id = "train",
			title = "Catch the freight train",
			body = "It's crossing the south of the map right now. Jump on and let the last car go.",
			button = "Open Street",
			app = "street",
			weight = 72,
		})
	end
	if state.casino then
		add({
			id = "casino",
			title = if state.casino == "ready" then "Hit the Golden Volt" else "Plan the casino job",
			body = if state.casino == "ready" then "The groundwork's done. Bring a friend to the staff lift." else "There's a vault under the casino. A few small jobs first, then the big one.",
			button = "Open Street",
			app = "street",
			weight = if state.casino == "ready" then 70 else 46,
		})
	end
	if state.patrol then
		add({
			id = "patrol",
			title = "See the other side",
			body = "Take a shift with the city police. You get a patrol car, and you're paid for every arrest.",
			button = "Take me there",
			place = "police",
			weight = 24,
		})
	end
	if state.hangout then
		add({
			id = "hangout",
			title = "Take a break",
			body = "Pool, darts, arcade machines and car meets at the Backlot, just off the south road.",
			button = "Take me there",
			place = "hangout",
			weight = 18,
		})
	end
	if state.race then
		add({
			id = "race",
			title = "Win a street race",
			body = `The {state.race} is a good one to start with. Race for a pot, or for nothing.`,
			button = "Open Street",
			app = "street",
			weight = 46,
		})
	end
	add({
		id = "feat",
		title = "Go for a feat",
		body = "Each one pays out, and some come with a title to wear.",
		button = "Open Feats",
		app = "feats",
		weight = 30,
	})
	local target = Goals.milestone(state.contracts)
	add({
		id = "job",
		title = if following and fewest and fewest > 3 then `Work toward {following.Name}` else `Deliver {target} contracts`,
		body = if following and fewest and most and fewest > 3 then `{fewest} to {most} more jobs. {Goals.unlocks(following.Id)}.` else `You've done {state.contracts}. {target - state.contracts} to go.`,
		button = "Find a job",
		app = "contracts",
		weight = 50,
	})

	table.sort(list, function(a, b)
		return if a.weight ~= b.weight then a.weight > b.weight else a.id < b.id
	end)
	while #list > MANY do
		table.remove(list)
	end
	return list
end

return Ideas
