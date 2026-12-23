--!strict
-- What the phone's Rivals app shows and does: the turf (TurfService), convoys (ConvoyService), the arena
-- (ArenaService) and the price on the player's own head (PriceService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ArenaService = require(script.Parent.ArenaService)
local ConvoyService = require(script.Parent.ConvoyService)
local OutfitService = require(script.Parent.OutfitService)
local TurfService = require(script.Parent.TurfService)

local RivalsService = {}

local GAP = 0.4
local lastAct: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

function RivalsService.view(player: Player): any
	local outfit = OutfitService.of(player)
	local can, why = ConvoyService.mayStart(player)
	local convoy = ConvoyService.of(player)
	return {
		outfit = if outfit then outfit.name else nil,
		turf = TurfService.view(player),
		share = Config.Pvp.Turf.PayShare,
		convoy = {
			can = can,
			why = why,
			on = if convoy then { driver = convoy.driver.DisplayName, from = convoy.contract.pickupName, to = convoy.contract.dropoffName, pay = convoy.contract.payout, loaded = convoy.loaded } else nil,
			share = Config.Pvp.Convoy.EscortShare,
		},
		arena = ArenaService.view(player),
	}
end

function RivalsService.act(player: Player, action: unknown, value: unknown): (boolean, string?)
	local now = os.clock()
	if now - (lastAct[player] or -math.huge) < GAP then
		return false, "One thing at a time"
	end
	lastAct[player] = now
	if action == "convoy" then
		return ConvoyService.start(player)
	elseif action == "arena" then
		return ArenaService.join(player, value)
	elseif action == "leave" then
		return ArenaService.leave(player), nil
	end
	return false, "Bad request"
end

function RivalsService.init()
	Remotes.func("GetRivals").OnServerInvoke = RivalsService.view
	Remotes.func("RivalsAction").OnServerInvoke = RivalsService.act
end

return RivalsService
