--!strict
-- The stolen goods a player holds (Market/Goods), kept in their save under `goods`. Jobs on
-- "items" terms add to it (JobService) and the fence takes from it (MarketService). Holding hot
-- goods keeps the player's heat up (a HeatService floor); the HotGoods player attribute says how
-- many hot units they hold, for the HUD.

local Goods = require(script.Parent.Parent.Market.Goods)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local GoodsService = {}

local function mirror(player: Player)
	player:SetAttribute("HotGoods", GoodsService.hotCount(player))
end

function GoodsService.count(player: Player, key: string): number
	local data = PlayerDataService.get(player)
	return if data then data.goods[key] or 0 else 0
end

-- Adds `n` units under `key` (a Market/Goods key). False if the save isn't loaded.
function GoodsService.add(player: Player, key: string, n: number): boolean
	local data = PlayerDataService.get(player)
	if not data or n <= 0 then
		return false
	end
	data.goods[key] = (data.goods[key] or 0) + n
	mirror(player)
	return true
end

-- Takes up to `n` units from `key` and returns how many were taken.
function GoodsService.take(player: Player, key: string, n: number): number
	local data = PlayerDataService.get(player)
	if not data then
		return 0
	end
	local have = data.goods[key] or 0
	local taken = math.clamp(n, 0, have)
	data.goods[key] = if have - taken > 0 then have - taken else nil
	mirror(player)
	return taken
end

function GoodsService.hotCount(player: Player): number
	local data = PlayerDataService.get(player)
	if not data then
		return 0
	end
	local hot = 0
	for key, n in data.goods do
		local good, variant = Goods.parse(key)
		if good and variant == "hot" then
			hot += n
		end
	end
	return hot
end

function GoodsService.init()
	HeatService.addFloor(function(player)
		return Goods.heatFloor(GoodsService.hotCount(player))
	end)
	PlayerDataService.onLoaded(function(player)
		mirror(player)
	end)
end

return GoodsService
