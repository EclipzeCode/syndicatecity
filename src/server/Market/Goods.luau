--!strict
-- Stolen goods: what jobs on "items" terms pay with, cargo units skimmed at a dropoff (v0.4), and
-- what the fence buys (pure, so ServerTests
-- can check it; numbers in Config.Fence). Goods sit in the player's save under `goods`, one count
-- per key:
--   "<id>"       clean
--   "<id>:hot"   the police are looking for it: while you hold any, your heat can't drop below a
--                floor (HeatService)
--   "<id>:fake"  a scam's payment. It looks clean until the fence appraises it, and is worth next
--                to nothing
-- Units skimmed off a job (Config.Skim) are worth a share of what it paid, so their keys end in it:
--   "<id>@<worth>", "<id>:hot@<worth>"   what the fence gives for one before its price drops
-- The black market never sells goods, and the player never sees which units are fake.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local FENCE = Config.Fence

export type Variant = "clean" | "hot" | "fake"

export type Good = {
	id: string,
	name: string,
	-- street value of one, before the fence's cut
	value: number,
	icon: string,
	color: Color3,
}

local Goods = {}

-- what jobs on "items" terms pay with (ids are saved in stashes: "jewellery" keeps its old id)
Goods.Payments = {
	{ id = "watch", name = "Gold watch", value = 900, icon = "W", color = Color3.fromRGB(240, 196, 64) },
	{ id = "laptops", name = "Laptops", value = 1600, icon = "L", color = Color3.fromRGB(150, 170, 200) },
	{ id = "jewellery", name = "Jewelry", value = 2200, icon = "J", color = Color3.fromRGB(110, 210, 220) },
	{ id = "painting", name = "Painting", value = 3500, icon = "P", color = Color3.fromRGB(220, 120, 90) },
	-- what's worth robbing a place for, and what the biggest jobs pay with
	{ id = "watch_tray", name = "Tray of watches", value = 4500, icon = "W", color = Color3.fromRGB(240, 196, 64) },
	{ id = "jewel_box", name = "Box of jewels", value = 11000, icon = "J", color = Color3.fromRGB(110, 210, 220) },
	{ id = "old_master", name = "Old master", value = 17500, icon = "P", color = Color3.fromRGB(220, 120, 90) },
	{ id = "gold_bars", name = "Gold bars", value = 36000, icon = "G", color = Color3.fromRGB(255, 208, 84) },
} :: { Good }

-- one kind per cargo in Config.Jobs.Tiers, for units skimmed off a job (Config.Skim.UnitValue)
local function slug(name: string): string
	return (string.gsub(string.lower(name), "[^%w]+", "_"))
end

Goods.Cargo = {} :: { Good }
local byCargo: { [string]: Good } = {}
for _, tier in Config.Jobs.Tiers do
	for _, cargo in tier.Cargo do
		local good = {
			id = slug(cargo),
			name = cargo,
			value = Config.Skim.UnitValue[tier.Name] or Config.Skim.UnitValue.Routine,
			icon = string.upper(string.sub(cargo, 1, 1)),
			color = Color3.fromRGB(196, 170, 120),
		}
		table.insert(Goods.Cargo, good)
		byCargo[cargo] = good
	end
end

-- every kind of goods there is, payments first (the fence lists them in this order)
Goods.List = table.clone(Goods.Payments)
for _, good in Goods.Cargo do
	table.insert(Goods.List, good)
end

local byId: { [string]: Good } = {}
for _, good in Goods.List do
	byId[good.id] = good
end

-- The goods kind for units of a job's cargo (`cargo` as in Config.Jobs.Tiers), or nil.
function Goods.forCargo(cargo: string?): Good?
	return if cargo then byCargo[cargo] else nil
end

function Goods.get(id: unknown): Good?
	return if typeof(id) == "string" then byId[id] else nil
end

function Goods.key(id: string, variant: Variant, worth: number?): string
	return (if variant == "clean" then id else `{id}:{variant}`) .. (if worth then `@{worth}` else "")
end

-- What the fence gives for one of `units` skimmed off a job that pays `pay`: Premium times its share.
-- Rounded, so units from much the same job go together.
function Goods.skimWorth(pay: number, units: number): number
	local each = pay / math.max(1, units) * Config.Skim.Premium
	local step = if each < 1000 then 10 elseif each < 10_000 then 50 else 250
	return math.max(step, math.floor(each / step + 0.5) * step)
end

-- The good and variant a save key stands for (and what one's worth to the fence, if it says), or nil
-- for a key that isn't goods.
function Goods.parse(key: string): (Good?, Variant, number?)
	local plain, worth = string.match(key, "^(.-)@(%d+)$")
	if plain then
		local good, variant = Goods.parse(plain)
		return good, variant, tonumber(worth)
	end
	local id, variant = string.match(key, "^([%w_]+):(%a+)$")
	if id and (variant == "hot" or variant == "fake") then
		return byId[id], variant :: Variant
	end
	return byId[key], "clean"
end

-- The goods a job pays with when it promises `value` worth: the kind and count (MaxUnits at most)
-- that come closest to the promise, fewer units on a tie.
function Goods.pickPayment(value: number): (Good, number)
	local best, bestCount, bestMiss = Goods.Payments[1], 1, math.huge
	for count = 1, FENCE.MaxUnits do
		for _, good in Goods.Payments do
			local miss = math.abs(good.value * count - value)
			if miss < bestMiss then
				best, bestCount, bestMiss = good, count, miss
			end
		end
	end
	return best, bestCount
end

-- How each of `count` units turns out: a scam's are fake (or, now and then, hot instead); an
-- honest job's are clean, each hot with `hotChance`.
function Goods.variants(rng: Random, count: number, scam: boolean, hotChance: number): { Variant }
	local out = table.create(count)
	for _ = 1, count do
		if scam then
			table.insert(out, if rng:NextNumber() < FENCE.ScamFakeChance then "fake" else "hot")
		else
			table.insert(out, if rng:NextNumber() < hotChance then "hot" else "clean")
		end
	end
	return out
end

-- What the fence pays for one unit: street value less the fence's cut, less again for hot goods
-- (riskier to move) and for what's been sold to it lately (`drift`, 0..MaxDrift); fakes are
-- worth almost nothing. `worth`: from the key of skimmed units, which has all but the drift in it.
function Goods.offer(good: Good, variant: Variant, drift: number, worth: number?): number
	if worth then
		return math.max(FENCE.RoundTo, math.floor(worth * (1 - math.clamp(drift, 0, FENCE.MaxDrift)) / FENCE.RoundTo + 0.5) * FENCE.RoundTo)
	end
	local scale = (1 - FENCE.Cut) * (1 - math.clamp(drift, 0, FENCE.MaxDrift))
	if variant == "hot" then
		scale *= FENCE.HotScale
	elseif variant == "fake" then
		scale *= FENCE.FakeScale
	end
	return math.max(FENCE.RoundTo, math.floor(good.value * scale / FENCE.RoundTo + 0.5) * FENCE.RoundTo)
end

-- The heat floor from holding `hotCount` hot units.
function Goods.heatFloor(hotCount: number): number
	return math.min(FENCE.HotHeatMax, math.max(0, hotCount) * FENCE.HotHeatPerUnit)
end

return Goods
