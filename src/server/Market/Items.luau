--!strict
-- The black market's catalog (pure: no services, so ServerTests can check it). Prices and the
-- items' own numbers are in Config.Market.Items; this adds what each item is and how it's used.
--
-- Kinds:
--   "keep"     bought once and always working (police scanner)
--   "use"      a count of single uses, spent from the phone (fake plates, disguise, jerry can,
--              burner phone)
--   "upgrade"  fitted to the player's car when bought, always working (hidden compartment)
--   "gear"     carried in the backpack and used in hand (Shared/Weapons): a baton, smoke
--   "gadget"   let go from the wheel of a car (GadgetService): spikes, an EMP
--
-- Some need a rank before a vendor will sell them (`rank`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Kind = "keep" | "use" | "upgrade" | "gear" | "gadget"

export type Item = {
	id: string,
	name: string,
	-- one line for the phone
	blurb: string,
	kind: Kind,
	price: number,
	maxOwned: number,
	-- the phone card's icon glyph and color
	icon: string,
	color: Color3,
	-- Stolen goods the police look for (v0.2 M4: the fence). The market never sells hot items;
	-- an item that can be hot says so here, and the fence decides which units are.
	canBeHot: boolean,
	-- the rank it takes to buy one (a Config.Progression.Ranks id)
	rank: string?,
	-- "guns": sold in person at Dead Reckoning Arms (GunShopService), not on the phone
	shop: string?,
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
	{
		id = "vest",
		name = "Vest",
		blurb = `Stops {MARKET.vest.Armor} damage from other players, then it's done for.`,
		kind = "use",
		price = MARKET.vest.Price,
		maxOwned = MARKET.vest.MaxOwned,
		icon = "▼",
		color = Color3.fromRGB(120, 168, 255),
		canBeHot = false,
		rank = MARKET.vest.Rank,
	},
	{
		id = "baton",
		name = "Stun baton",
		blurb = "One touch slows them right down. You have to get close.",
		kind = "gear",
		price = MARKET.baton.Price,
		maxOwned = MARKET.baton.MaxOwned,
		icon = "ϟ",
		color = Color3.fromRGB(120, 210, 255),
		canBeHot = false,
		rank = MARKET.baton.Rank,
	},
	{
		id = "smoke",
		name = "Smoke",
		blurb = "Throw it and nobody can see in, patrols included.",
		kind = "gear",
		price = MARKET.smoke.Price,
		maxOwned = MARKET.smoke.MaxOwned,
		icon = "●",
		color = Color3.fromRGB(196, 202, 212),
		canBeHot = false,
		rank = MARKET.smoke.Rank,
	},
	{
		id = "shotgun",
		name = "Shotgun",
		blurb = "Nothing beats it up close. From across the street, anything does.",
		kind = "gear",
		price = MARKET.shotgun.Price,
		maxOwned = MARKET.shotgun.MaxOwned,
		icon = "≡",
		color = Color3.fromRGB(255, 150, 90),
		canBeHot = false,
		rank = MARKET.shotgun.Rank,
		shop = "guns",
	},
	{
		id = "rifle",
		name = "Burst rifle",
		blurb = "Three rounds a click. Good at any range, useless against a wall.",
		kind = "gear",
		price = MARKET.rifle.Price,
		maxOwned = MARKET.rifle.MaxOwned,
		icon = "≣",
		color = Color3.fromRGB(150, 200, 120),
		canBeHot = false,
		rank = MARKET.rifle.Rank,
		shop = "guns",
	},
	{
		id = "marksman",
		name = "Marksman rifle",
		blurb = "Hits from blocks away. Slow, heavy, and the scope's glint gives you away.",
		kind = "gear",
		price = MARKET.marksman.Price,
		maxOwned = MARKET.marksman.MaxOwned,
		icon = "⊕",
		color = Color3.fromRGB(214, 180, 120),
		canBeHot = false,
		rank = MARKET.marksman.Rank,
		shop = "guns",
	},
	{
		id = "revolver",
		name = "Revolver",
		blurb = "Six heavy rounds. Make them count.",
		kind = "gear",
		price = MARKET.revolver.Price,
		maxOwned = MARKET.revolver.MaxOwned,
		icon = "◉",
		color = Color3.fromRGB(214, 160, 110),
		canBeHot = false,
		rank = MARKET.revolver.Rank,
		shop = "guns",
	},
	{
		id = "smg",
		name = "Compact SMG",
		blurb = "Hold it down. Wild past the end of the street, and fires from a passenger seat.",
		kind = "gear",
		price = MARKET.smg.Price,
		maxOwned = MARKET.smg.MaxOwned,
		icon = "⁝",
		color = Color3.fromRGB(130, 176, 214),
		canBeHot = false,
		rank = MARKET.smg.Rank,
		shop = "guns",
	},
	{
		id = "double",
		name = "Double-barrel",
		blurb = "Two barrels, no manners. Then you're reloading.",
		kind = "gear",
		price = MARKET.double.Price,
		maxOwned = MARKET.double.MaxOwned,
		icon = "‖",
		color = Color3.fromRGB(206, 140, 96),
		canBeHot = false,
		rank = MARKET.double.Rank,
		shop = "guns",
	},
	{
		id = "lever",
		name = "Lever-action",
		blurb = "Hits hard a long way out, and only as fast as your hand.",
		kind = "gear",
		price = MARKET.lever.Price,
		maxOwned = MARKET.lever.MaxOwned,
		icon = "⌐",
		color = Color3.fromRGB(226, 178, 92),
		canBeHot = false,
		rank = MARKET.lever.Rank,
		shop = "guns",
	},
	{
		id = "spikes",
		name = "Spike strip",
		blurb = "Drop it behind you at the wheel: flat tires for whoever's chasing. Off-road tires shrug it off.",
		kind = "gadget",
		price = MARKET.spikes.Price,
		maxOwned = MARKET.spikes.MaxOwned,
		icon = "▲",
		color = Color3.fromRGB(255, 176, 60),
		canBeHot = false,
		rank = MARKET.spikes.Rank,
	},
	{
		id = "emp",
		name = "EMP",
		blurb = "Set it off at the wheel: cars close by stall. They get a moment to drive clear.",
		kind = "gadget",
		price = MARKET.emp.Price,
		maxOwned = MARKET.emp.MaxOwned,
		icon = "◎",
		color = Color3.fromRGB(120, 200, 255),
		canBeHot = false,
		rank = MARKET.emp.Rank,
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
