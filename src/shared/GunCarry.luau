--!strict
-- Which of a player's guns they have on them. A rank carries so many at once (Config.GunShop.Carry);
-- the rest are put away, and can be swapped at the gun shop or on the phone (server: GunShopService).
-- Batons and smoke don't count. Pure (no state).

local Config = require(script.Parent.Config)
local Weapons = require(script.Parent.Weapons)

local GunCarry = {}

local function price(weapon: Weapons.Def): number
	return if weapon.Item then (Config.Market.Items :: any)[weapon.Item].Price else 0
end

-- The guns they own, by weapon id. `inventory`: how many they have of each market item.
function GunCarry.owned(inventory: { [string]: number }): { [string]: boolean }
	local owned = {}
	for _, weapon in Weapons.List do
		if weapon.Kind == "gun" and (not weapon.Item or (inventory[weapon.Item] or 0) > 0) then
			owned[weapon.Id] = true
		end
	end
	return owned
end

-- What they carry: what they picked (`saved`), as far as it's theirs and there's room. Someone who has
-- never picked carries the best they own.
function GunCarry.of(saved: { string }?, owned: { [string]: boolean }, limit: number): { string }
	local list: { string } = {}
	if saved then
		for _, id in saved do
			if owned[id] and #list < limit and not table.find(list, id) then
				table.insert(list, id)
			end
		end
		return list
	end
	local all: { Weapons.Def } = {}
	for _, weapon in Weapons.List do
		if owned[weapon.Id] then
			table.insert(all, weapon)
		end
	end
	table.sort(all, function(a, b)
		return price(a) > price(b)
	end)
	for i = 1, math.min(limit, #all) do
		table.insert(list, all[i].Id)
	end
	return list
end

return GunCarry
