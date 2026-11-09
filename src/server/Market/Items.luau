--!strict
-- The black market's catalog (pure: no services, so ServerTests can check it). Prices and the
-- items' own numbers are in Config.Market.Items; this adds what each item is and how it's used.
--
-- Kinds:
--   "keep"     bought once and always working (police scanner)
--   "use"      a count of single uses, spent from the phone (fake plates, disguise, jerry can,
--              burner phone)
--   "upgrade"  fitted to the player's car when bought, always working (hidden compartment)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Kind = "keep" | "use" | "upgrade"

export type Item = {
	id: string,
	name: string,
	-- one line for the phone
	blurb: string,
	kind: Kind,
	price: number,
	maxOwned: number,
	-- the phone card's icon glyph and colour
	icon: string,
	color: Color3,
	-- Stolen goods the police look for (v0.2 M4: the fence). The market never sells hot items;
	-- an item that can be hot says so here, and the fence decides which units are.
	canBeHot: boolean,
}

local MARKET = Config.Market.Items

local Items = {}

Items.List = {
	{
		id = "scanner",
		name = "Police scanner",
		blurb = "Patrol cars and what they're doing show on your GPS.",
		kind = "keep",
		price = MARKET.scanner.Price,
		maxOwned = MARKET.scanner.MaxOwned,
		icon = "◎",
		color = Color3.fromRGB(80, 140, 255),
		canBeHot = false,
	},
	{
		id = "plates",
		name = "Fake plates",
		blurb = "Swap plates to clear your heat. Not with a patrol on you.",
		kind = "use",
		price = MARKET.plates.Price,
		maxOwned = MARKET.plates.MaxOwned,
		icon = "#",
		color = Color3.fromRGB(255, 176, 60),
		canBeHot = false,
	},
	{
		id = "compartment",
		name = "Hidden compartment",
		blurb = "Fitted to your car. Cargo in it draws no police suspicion.",
		kind = "upgrade",
		price = MARKET.compartment.Price,
		maxOwned = MARKET.compartment.MaxOwned,
		icon = "▣",
		color = Color3.fromRGB(110, 220, 130),
		canBeHot = false,
	},
	{
		id = "disguise",
		name = "Disguise",
		blurb = `Heat drains {MARKET.disguise.DecayMultiplier}x as fast for {MARKET.disguise.Seconds // 60} minutes.`,
		kind = "use",
		price = MARKET.disguise.Price,
		maxOwned = MARKET.disguise.MaxOwned,
		icon = "◐",
		color = Color3.fromRGB(196, 140, 255),
		canBeHot = false,
	},
	{
		id = "jerrycan",
		name = "Jerry can",
		blurb = "Burn your car to wipe the evidence on it. Draws heat and eyes.",
		kind = "use",
		price = MARKET.jerrycan.Price,
		maxOwned = MARKET.jerrycan.MaxOwned,
		icon = "▲",
		color = Color3.fromRGB(255, 120, 70),
		canBeHot = false,
	},
	{
		id = "burner",
		name = "Burner phone",
		blurb = "A clean phone: wipes what witnesses and contacts can tie to you.",
		kind = "use",
		price = MARKET.burner.Price,
		maxOwned = MARKET.burner.MaxOwned,
		icon = "▯",
		color = Color3.fromRGB(150, 210, 230),
		canBeHot = false,
	},
} :: { Item }

local byId: { [string]: Item } = {}
for _, item in Items.List do
	byId[item.id] = item
end

-- The item with this id, or nil (also for anything that isn't a string).
function Items.get(id: unknown): Item?
	return if typeof(id) == "string" then byId[id] else nil
end

-- Whether a player can spend one from the phone.
function Items.isUsable(item: Item): boolean
	return item.kind == "use"
end

return Items
