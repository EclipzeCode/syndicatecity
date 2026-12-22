--!strict
-- Moving what a player carries (dirty cash, goods and black-market gear) in and out of a stash:
-- a crash pad's (CrewService), a hideout's or a small one's (HideoutService). The caller checks
-- that the stash is theirs and that they're standing at it.

local EconomyService = require(script.Parent.EconomyService)
local GoodsService = require(script.Parent.GoodsService)
local PlayerDataService = require(script.Parent.PlayerDataService)

export type Stash = PlayerDataService.Stash

local StashMoves = {}

function StashMoves.empty(): Stash
	return { dirty = 0, items = {}, goods = {} }
end

-- How many units of goods and gear are in the stash.
function StashMoves.units(stash: Stash): number
	local n = 0
	for _, count in stash.goods do
		n += count
	end
	for _, count in stash.items do
		n += count
	end
	return n
end

local function summary(verb: string, cash: number, units: number): string
	return `{verb} {if cash > 0 then "$" .. cash else "no cash"} and {units} {if units == 1 then "thing" else "things"}.`
end

-- Everything the player carries that fits in (`cashCap` dollars, `slots` units in all). Returns
-- the cash moved and a line about it.
function StashMoves.put(player: Player, stash: Stash, cashCap: number, slots: number): (number, string)
	local data = PlayerDataService.get(player)
	if not data then
		return 0, "Still loading your save"
	end
	local cash = math.min(math.max(cashCap - stash.dirty, 0), EconomyService.balance(player, "dirty"))
	if cash > 0 then
		cash = EconomyService.take(player, "dirty", cash, "stash")
		stash.dirty += cash
	end
	local room = math.max(slots - StashMoves.units(stash), 0)
	local units = 0
	for key, count in table.clone(data.goods) do
		local n = GoodsService.take(player, key, math.min(count, room - units))
		if n > 0 then
			stash.goods[key] = (stash.goods[key] or 0) + n
			units += n
		end
	end
	for key, count in table.clone(data.inventory) do
		local n = math.min(count, room - units)
		if n > 0 then
			data.inventory[key] = if count - n > 0 then count - n else nil
			stash.items[key] = (stash.items[key] or 0) + n
			units += n
		end
	end
	return cash, summary("Stashed", cash, units)
end

-- Everything in the stash, back onto the player.
function StashMoves.take(player: Player, stash: Stash): (number, string)
	local data = PlayerDataService.get(player)
	if not data then
		return 0, "Still loading your save"
	end
	local cash = stash.dirty
	if cash > 0 then
		EconomyService.grant(player, "dirty", cash, "stash")
	end
	local units = 0
	for key, count in stash.goods do
		GoodsService.add(player, key, count)
		units += count
	end
	for key, count in stash.items do
		data.inventory[key] = (data.inventory[key] or 0) + count
		units += count
	end
	stash.dirty = 0
	table.clear(stash.goods)
	table.clear(stash.items)
	return cash, summary("Took", cash, units)
end

return StashMoves
