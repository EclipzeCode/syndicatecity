--!strict
-- The first-time tips: one short explanation the first time each part of the game comes up (police
-- heat, being wanted, an arrest, jail, dirty cash, the black market). Pure (no state), so
-- ServerTests can check the rules directly; Services/TipService watches players and shows them.
-- The numbers in the texts come from Config, so retuning the game keeps them true.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Tips

-- How things stand with a player.
export type State = {
	heat: number,
	wanted: boolean,
	jailed: boolean,
	-- arrested and fined a moment ago
	busted: boolean,
	dirtyCash: number,
	contracts: number,
	-- what's in the hot streak's pot
	streakPot: number?,
}

export type Tip = {
	id: string,
	-- how many seconds it has to stay true first, so it doesn't land on top of the moment itself
	-- (the WANTED banner, the payout)
	after: number,
	when: (State) -> boolean,
	title: string,
	body: string,
	-- the phone app that helps, if one does: tapping the tip opens it
	app: string?,
	appName: string?,
}

local Tips = {}

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. text:gsub("^,", "")
end

local fine = `{math.floor(Config.Police.BustFinePercent * 100 + 0.5)}%`

-- Most urgent first: when two are due, the earlier one is shown.
Tips.List = {
	{
		id = "wanted",
		after = 2,
		when = function(s)
			return s.wanted and not s.jailed
		end,
		title = "How to lose the police",
		body = "Get out of their sight and stay out until your heat drops. Don't stop next to them: that's how they arrest you.",
	},
	{
		id = "heat",
		after = 1,
		when = function(s)
			return s.heat >= CFG.Heat and not s.wanted and not s.jailed
		end,
		title = "You're getting noticed",
		body = `The Heat bar is how much the police want you. At {Config.Heat.WantedThreshold}% they chase you. Keep to the speed limit and out of their sight, and it drops.`,
	},
	{
		id = "jail",
		after = 4,
		when = function(s)
			return s.jailed
		end,
		title = "Doing time",
		body = "Your sentence counts down while you play. The loose grate in the back corner of the yard is a faster way out, but get caught and you serve longer.",
	},
	{
		id = "arrest",
		after = 6,
		when = function(s)
			return s.busted and not s.jailed and not s.wanted
		end,
		title = "What an arrest costs",
		body = `Usually {fine} of your dirty cash, and any car you have out. The police also keep evidence on you. Once there's enough for a case, it can mean jail and losing all the cash you carry.`,
	},
	{
		id = "cash",
		after = 5,
		when = function(s)
			return s.dirtyCash >= CFG.Cash and not s.wanted and not s.jailed
		end,
		title = "Your cash is dirty",
		body = `An arrest takes {fine} of what you carry. Money in the bank is safe. Deposit it in person, less than {money(Config.Bank.Limits.courier.LargeDeposit)} at a time, or the bank gets suspicious.`,
		app = "bank",
		appName = "Bank",
	},
	{
		id = "market",
		after = 5,
		when = function(s)
			return s.contracts >= CFG.MarketContracts and s.dirtyCash >= Config.Market.Items.disguise.Price and not s.wanted and not s.jailed
		end,
		title = "The black market",
		body = "Dirty cash buys gear that keeps the police off you, like a disguise or fake plates. Order in the Market app, then pick it up from the vendor.",
		app = "market",
		appName = "Market",
	},
	{
		id = "streak",
		after = 6,
		when = function(s)
			return (s.streakPot or 0) > 0 and not s.wanted and not s.jailed
		end,
		title = "You're on a streak",
		body = "Every job in a row adds more to your pot. Collect it at the bank or your crash pad, or keep going. An arrest, lost cargo or a caught skim empties it.",
		app = "bank",
		appName = "Bank",
	},
} :: { Tip }

function Tips.get(id: string): Tip?
	for _, tip in Tips.List do
		if tip.id == id then
			return tip
		end
	end
	return nil
end

-- Whether a save from before there were tips belongs to someone who knows all this already.
function Tips.isVeteran(contracts: number, streetRep: number, convictions: number): boolean
	return contracts >= CFG.VeteranContracts or streetRep >= Config.Progression.Ranks[2].StreetRep or convictions > 0
end

return Tips
