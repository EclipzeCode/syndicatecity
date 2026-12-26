--!strict
-- The bounty on each player's head: their net worth, shown on the leaderboard next to the contracts
-- they've delivered (leaderstats; ProgressionService makes the folder). Everything they could lose
-- or sell counts: cash carried, the bank, the stash, goods, black-market gear, and the vehicles and
-- mods they've bought, less what they owe the syndicates. Display only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Goods = require(script.Parent.Parent.Market.Goods)
local PlayerDataService = require(script.Parent.PlayerDataService)

-- how often it's worked out again: so much feeds into it that it's simpler than watching it all
local REFRESH_SECONDS = 2

local BountyService = {}

local function goodsWorth(goods: { [string]: number }): number
	local total = 0
	for key, count in goods do
		-- (at face value whatever their condition: this is public, and fakes are a secret)
		local good, _, worth = Goods.parse(key)
		total += if good then (worth or good.value) * count else 0
	end
	return total
end

local function gearWorth(items: { [string]: number }): number
	local total = 0
	for id, count in items do
		local item = (Config.Market.Items :: any)[id]
		total += if item then item.Price * count else 0
	end
	return total
end

function BountyService.netWorth(data: PlayerDataService.Data): number
	local stash = data.crashPad.stash
	local total = data.dirtyCash + data.cleanCash + stash.dirty
	total += goodsWorth(data.goods) + goodsWorth(stash.goods)
	total += gearWorth(data.inventory) + gearWorth(stash.items)
	for _, car in Config.Dealership.Cars do
		total += if data.cars[car.Type] then car.Price else 0
	end
	for craft, sale in Config.Dealership.Craft :: any do
		total += if data.cars[craft] then sale.Price else 0
	end
	for _, fitted in data.mods do
		for mod, on in fitted do
			local part = if mod == "boost" then Config.Dealership.Boost else (Config.Dealership.Parts :: any)[mod]
			total += if on and part then part.Price else 0
		end
	end
	for _, owed in data.debts do
		total -= owed
	end
	return math.max(0, math.floor(total))
end

-- Shows the player's bounty as it is now.
function BountyService.refresh(player: Player)
	local data = PlayerDataService.get(player)
	local stats = player:FindFirstChild("leaderstats")
	local bounty = stats and stats:FindFirstChild("Bounty")
	if data and bounty and bounty:IsA("IntValue") then
		bounty.Value = BountyService.netWorth(data)
	end
end

function BountyService.init()
	PlayerDataService.onLoaded(function(player)
		BountyService.refresh(player)
	end)
	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			for _, player in Players:GetPlayers() do
				BountyService.refresh(player)
			end
		end
	end)
end

return BountyService
