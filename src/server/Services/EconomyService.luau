--!strict
-- Every change to a player's money goes through here: dirty cash (carried; payouts, fines) and
-- clean money (the bank). Each change carries a reason, is mirrored to the DirtyCash / CleanCash
-- player attributes for the HUD, kept in a short per-player ledger (tests, debugging, and later
-- bank suspicion) and logged to Roblox's economy analytics for balancing.
--
-- Amounts are whole numbers. Nothing here trusts the client: callers validate the request, this
-- validates the amount.

local AnalyticsService = game:GetService("AnalyticsService")

local PlayerDataService = require(script.Parent.PlayerDataService)

export type Currency = "dirty" | "clean"
export type Entry = { at: number, currency: Currency, amount: number, balance: number, reason: string }

local FIELD: { [Currency]: string } = { dirty = "dirtyCash", clean = "cleanCash" }
local ATTRIBUTE: { [Currency]: string } = { dirty = "DirtyCash", clean = "CleanCash" }
-- the analytics dashboard's currency names
local ANALYTICS_NAME: { [Currency]: string } = { dirty = "DirtyCash", clean = "CleanMoney" }
-- reasons that are purchases rather than gameplay, for analytics
local SHOP_REASONS: { [string]: boolean } = { market = true, dealership = true }
local LEDGER_SIZE = 50

local EconomyService = {}

local ledgers: { [Player]: { Entry } } = {}

local function validAmount(amount: number): boolean
	return typeof(amount) == "number" and amount == amount and amount > 0 and amount < math.huge and amount % 1 == 0
end

local function mirror(player: Player)
	local data = PlayerDataService.get(player)
	if data then
		player:SetAttribute("DirtyCash", data.dirtyCash)
		player:SetAttribute("CleanCash", data.cleanCash)
	end
end

local function record(player: Player, currency: Currency, delta: number, balance: number, reason: string)
	local ledger = ledgers[player]
	if not ledger then
		ledger = {}
		ledgers[player] = ledger
	end
	table.insert(ledger, { at = os.time(), currency = currency, amount = delta, balance = balance, reason = reason })
	if #ledger > LEDGER_SIZE then
		table.remove(ledger, 1)
	end
	player:SetAttribute(ATTRIBUTE[currency], balance)
	task.spawn(pcall, function()
		AnalyticsService:LogEconomyEvent(
			player,
			if delta > 0 then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
			ANALYTICS_NAME[currency],
			math.abs(delta),
			balance,
			if SHOP_REASONS[reason] then Enum.AnalyticsEconomyTransactionType.Shop.Name else Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
			reason
		)
	end)
end

local function change(player: Player, currency: Currency, delta: number, reason: string): boolean
	local data = PlayerDataService.get(player) :: any
	if not data then
		return false
	end
	local field = FIELD[currency]
	data[field] += delta
	record(player, currency, delta, data[field], reason)
	return true
end

function EconomyService.balance(player: Player, currency: Currency): number
	local data = PlayerDataService.get(player) :: any
	return if data then data[FIELD[currency]] else 0
end

-- Adds money. False if the amount is invalid or the save isn't loaded.
function EconomyService.grant(player: Player, currency: Currency, amount: number, reason: string): boolean
	if not validAmount(amount) then
		return false
	end
	return change(player, currency, amount, reason)
end

-- Takes money only if the player has all of it (purchases). False otherwise.
function EconomyService.spend(player: Player, currency: Currency, amount: number, reason: string): boolean
	if not validAmount(amount) or EconomyService.balance(player, currency) < amount then
		return false
	end
	return change(player, currency, -amount, reason)
end

-- Takes up to `amount` (fines, confiscation) and returns how much was taken.
function EconomyService.take(player: Player, currency: Currency, amount: number, reason: string): number
	if not validAmount(amount) then
		return 0
	end
	local taken = math.min(amount, EconomyService.balance(player, currency))
	if taken <= 0 or not change(player, currency, -taken, reason) then
		return 0
	end
	return taken
end

-- Moves money from one currency to the other in one step (bank deposits). False if the player
-- doesn't have it all.
function EconomyService.convert(player: Player, from: Currency, to: Currency, amount: number, reason: string): boolean
	if from == to or not validAmount(amount) or EconomyService.balance(player, from) < amount then
		return false
	end
	change(player, from, -amount, reason)
	change(player, to, amount, reason)
	return true
end

-- Moves money from one player to another in one step (wire transfers). False, and nothing moves, if
-- the sender doesn't have it all or either save isn't loaded.
function EconomyService.transfer(from: Player, to: Player, currency: Currency, amount: number, reason: string): boolean
	if from == to or not validAmount(amount) or EconomyService.balance(from, currency) < amount or not PlayerDataService.get(to) then
		return false
	end
	-- (nothing in between yields, so it's both or neither)
	change(from, currency, -amount, reason)
	change(to, currency, amount, reason)
	return true
end

-- The player's recent money changes this session, oldest first.
function EconomyService.ledger(player: Player): { Entry }
	return table.clone(ledgers[player] or {})
end

function EconomyService.init()
	PlayerDataService.onLoaded(function(player)
		mirror(player)
	end)
	PlayerDataService.onLeft(function(player)
		ledgers[player] = nil
	end)
end

return EconomyService
