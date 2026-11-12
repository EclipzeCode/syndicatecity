--!strict
-- v0.4 M5 solo life, pure (no state) so ServerTests can check it directly: crash pad rent and
-- stash limits and the raid risk of dirty rent, perks earned from reputation across several
-- syndicates, and lieutenant positions (Config.Crew).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Progression = require(script.Parent.Progression)

local CFG = Config.Crew

export type Stash = { dirty: number, items: { [string]: number }, goods: { [string]: number } }
export type CrashPad = { place: string, paidUntil: number, dirtyRent: number, stash: Stash }
export type Perk = typeof(Config.Crew.Perks[1])

local Crew = {}

---------------------------------------------------------------------------------------------------
-- Crash pads
---------------------------------------------------------------------------------------------------

function Crew.place(id: string?): typeof(Config.Crew.CrashPads.motel)?
	return (CFG.CrashPads :: any)[id or ""]
end

-- Whether the pad's rent is paid up at `now` (os.time()).
function Crew.rented(pad: CrashPad, now: number): boolean
	return pad.place ~= "" and Crew.place(pad.place) ~= nil and pad.paidUntil > now
end

-- Pays a period of rent for `placeId` at `now`: the same place extends what's left, a new one
-- starts fresh. Dirty rent is remembered (the raid risk). Changes `pad`.
function Crew.payRent(pad: CrashPad, placeId: string, now: number, dirty: boolean)
	local place = Crew.place(placeId) :: any
	local from = if pad.place == placeId and pad.paidUntil > now then pad.paidUntil else now
	pad.place = placeId
	pad.paidUntil = from + CFG.RentSeconds
	if dirty then
		pad.dirtyRent += place.Rent
	end
end

-- How many units of goods and gear are in the stash.
function Crew.units(stash: Stash): number
	local n = 0
	for _, count in stash.goods do
		n += count
	end
	for _, count in stash.items do
		n += count
	end
	return n
end

-- How much more the stash at `placeId` takes: dirty cash, and units of goods and gear.
function Crew.room(stash: Stash, placeId: string): (number, number)
	local place = Crew.place(placeId) :: any
	if not place then
		return 0, 0
	end
	return math.max(0, place.StashCash - stash.dirty), math.max(0, place.StashSlots - Crew.units(stash))
end

-- The chance an arrest ends in a raid on the pad: the landlord remembers the dirty rent.
function Crew.raidChance(pad: CrashPad): number
	return math.clamp(pad.dirtyRent / 1000 * CFG.RaidChancePerThousand, 0, CFG.MaxRaidChance)
end

---------------------------------------------------------------------------------------------------
-- Perks
---------------------------------------------------------------------------------------------------

function Crew.perk(id: string): Perk?
	for _, perk in CFG.Perks do
		if perk.Id == id then
			return perk
		end
	end
	return nil
end

-- How many syndicates the player has at least `needed` reputation with.
function Crew.standing(reputation: { [string]: number }, needed: number): number
	local n = 0
	for _, score in reputation do
		if score >= needed then
			n += 1
		end
	end
	return n
end

-- Whether `reputation` (syndicate id -> score) has earned `perk`.
function Crew.earns(perk: Perk, reputation: { [string]: number }): boolean
	return Crew.standing(reputation, perk.Reputation) >= perk.Syndicates
end

-- The perks newly earned: in `reputation`'s reach and not in `owned` yet.
function Crew.newPerks(reputation: { [string]: number }, owned: { [string]: boolean }): { Perk }
	local new = {}
	for _, perk in CFG.Perks do
		if not owned[perk.Id] and Crew.earns(perk, reputation) then
			table.insert(new, perk)
		end
	end
	return new
end

---------------------------------------------------------------------------------------------------
-- Lieutenants
---------------------------------------------------------------------------------------------------

-- The syndicates offering the player a lieutenant position (none while they're sworn to one).
function Crew.offers(reputation: { [string]: number }, rank: string, sworn: string): { string }
	local list = {}
	if sworn ~= "" or not Progression.atLeast(rank, CFG.Lieutenant.Rank) then
		return list
	end
	for id, score in reputation do
		if score >= CFG.Lieutenant.Reputation then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

-- The reputation a delivery for `syndicateId` earns: a lieutenant gets only part of it from
-- other syndicates, unless they're on Neutral Ground.
function Crew.repGain(base: number, syndicateId: string, sworn: string, neutral: boolean): number
	if base <= 0 or sworn == "" or sworn == syndicateId or neutral then
		return base
	end
	return math.floor(base * CFG.Lieutenant.RivalRepFactor)
end

-- What a delivery for `syndicateId` pays a lieutenant sworn to `sworn`.
function Crew.pay(amount: number, syndicateId: string, sworn: string): number
	if sworn ~= "" and sworn == syndicateId then
		return math.floor(amount * (1 + CFG.Lieutenant.PayBonus))
	end
	return amount
end

-- A Fixer's cut of a brokered job worth `base`.
function Crew.brokerCut(base: number): number
	local fixer = Crew.perk("fixer") :: any
	return math.floor(base * fixer.Cut)
end

return Crew
