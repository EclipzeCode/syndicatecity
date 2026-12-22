--!strict
-- The rules for hideouts, small stashes and the front business (Config.Hideouts), pure (no state)
-- so ServerTests can check them directly. HideoutService keeps them in the save and runs them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Hideouts

export type Stash = { dirty: number, items: { [string]: number }, goods: { [string]: number } }
export type Hideout = { upgrades: { [string]: boolean }, stash: Stash, suspicion: number, raidAt: number, till: number, pace: string }

local Hideouts = {}

function Hideouts.kind(id: unknown): any
	return if typeof(id) == "string" then (CFG.Kinds :: any)[id] else nil
end

function Hideouts.new(): Hideout
	return { upgrades = {}, stash = { dirty = 0, items = {}, goods = {} }, suspicion = 0, raidAt = 0, till = 0, pace = "quiet" }
end

-- The dollars and units a place holds, with its upgrades.
function Hideouts.room(kindId: string, place: Hideout): (number, number)
	local kind = Hideouts.kind(kindId)
	local factor = if place.upgrades.vault then CFG.VaultRoom else 1
	return math.floor(kind.StashCash * factor), math.floor(kind.StashSlots * factor)
end

-- How much of `amount` of suspicion sticks to this place.
function Hideouts.noticed(kindId: string, place: Hideout, amount: number): number
	return amount * Hideouts.kind(kindId).Suspicion * (if place.upgrades.lookout then CFG.LookoutFactor else 1)
end

-- What using the stash looks like from outside, before the place's own factors.
function Hideouts.visit(heat: number, wanted: boolean, policeNear: boolean): number
	return heat * CFG.HeatFactor + (if wanted then CFG.WantedAdd else 0) + (if policeNear then CFG.PoliceAdd else 0)
end

-- The suspicion the place settles at: a fuller stash means more coming and going.
function Hideouts.floor(kindId: string, place: Hideout): number
	local kind = Hideouts.kind(kindId)
	local cash = Hideouts.room(kindId, place)
	return kind.Floor * math.clamp((place.stash.dirty + place.till) / cash, 0, 1)
end

-- Suspicion after `seconds`: it drifts to the floor, down or up, at FadePerHour.
function Hideouts.drift(kindId: string, place: Hideout, seconds: number): number
	local floor = Hideouts.floor(kindId, place)
	local step = CFG.FadePerHour * seconds / 3600
	if place.suspicion > floor then
		return math.max(floor, place.suspicion - step)
	end
	return math.min(floor, place.suspicion + step)
end

function Hideouts.warning(place: Hideout): number
	return if place.upgrades.lookout then CFG.LookoutWarning else CFG.Warning
end

-- The chance something with this chance an hour has happened in `seconds`.
function Hideouts.chance(perHour: number, seconds: number): number
	return 1 - (1 - perHour) ^ (math.max(seconds, 0) / 3600)
end

-- How many seconds in the game `seconds` away count for, when it comes to being found.
function Hideouts.awayRisk(seconds: number): number
	return math.min(math.max(seconds, 0) * CFG.OfflineRisk, CFG.OfflineMaxHours * 3600)
end

-- Takes `share` of everything out of the stash. Returns the cash and units gone.
function Hideouts.seize(stash: Stash, share: number): (number, number)
	local cash = math.floor(stash.dirty * share)
	stash.dirty -= cash
	local units = 0
	for _, list in { stash.goods, stash.items } do
		for key, count in table.clone(list) do
			local n = math.ceil(count * share)
			list[key] = if count - n > 0 then count - n else nil
			units += n
		end
	end
	return cash, units
end

-- Runs the till for `seconds` (`share` of its pace). Returns the clean money it makes and the
-- suspicion that causes, before the place's own factors. Changes `place.till`.
function Hideouts.launder(place: Hideout, seconds: number, share: number?): (number, number)
	local pace = (CFG.Front.Paces :: any)[place.pace] or CFG.Front.Paces.quiet
	local done = math.min(place.till, math.floor(pace.PerMinute * seconds / 60 * (share or 1)))
	if done <= 0 then
		return 0, 0
	end
	place.till -= done
	return math.floor(done * (1 - pace.Cut)), done / 1000 * pace.Suspicion
end

-- What selling the place brings in: a share of its price and its upgrades'.
function Hideouts.sellPrice(kindId: string, place: Hideout): number
	local kind = Hideouts.kind(kindId)
	local paid = kind.Price
	for id in place.upgrades do
		paid += kind.Upgrades[id] or 0
	end
	return math.floor(paid * CFG.SellShare)
end

return Hideouts
