--!strict
-- Bank suspicion, pure (no state), shared so the phone can show what a deposit will do before the
-- server makes it. Numbers live in Config.Bank.
--
-- The bank looks at a rolling window of the player's recent deposits. Suspicion is how close they
-- are to drawing attention: the bigger of the window's total over Threshold and its count over
-- MaxDeposits. A deposit is flagged when it pushes either past the limit, or is large on its own.
-- A flagged deposit adds heat now, and is kept on record (the v0.3 evidence system reads it).

local Config = require(script.Parent.Config)

local BANK = Config.Bank

export type Deposit = { at: number, amount: number, flagged: boolean }
export type Assessment = {
	flagged: boolean,
	-- suspicion after this deposit (0 = none, 1 = at the limit)
	suspicion: number,
	-- heat it adds, if flagged
	heat: number,
	-- why it was flagged, for the phone
	reason: string?,
}

local BankRules = {}

-- The deposits still inside the window: their total and how many.
function BankRules.window(deposits: { Deposit }, now: number): (number, number)
	local total, count = 0, 0
	for _, d in deposits do
		if now - d.at < BANK.WindowSeconds then
			total += d.amount
			count += 1
		end
	end
	return total, count
end

function BankRules.suspicion(total: number, count: number): number
	return math.max(total / BANK.Threshold, count / BANK.MaxDeposits)
end

function BankRules.current(deposits: { Deposit }, now: number): number
	return BankRules.suspicion(BankRules.window(deposits, now))
end

-- What depositing `amount` now would do.
function BankRules.assess(deposits: { Deposit }, now: number, amount: number): Assessment
	local total, count = BankRules.window(deposits, now)
	return BankRules.assessWindow(total, count, amount)
end

-- The same, from the window's total and count (what the phone knows).
function BankRules.assessWindow(total: number, count: number, amount: number): Assessment
	total += amount
	count += 1
	local suspicion = BankRules.suspicion(total, count)
	local reason = if amount >= BANK.LargeDeposit
		then "That's a lot of cash to walk in with"
		elseif total > BANK.Threshold then "Too much cash through this account lately"
		elseif count > BANK.MaxDeposits then "Too many deposits lately"
		else nil
	local heat = 0
	if reason then
		local over = math.max(0, total - BANK.Threshold, amount - BANK.LargeDeposit)
		heat = math.min(BANK.MaxFlagHeat, BANK.FlagHeat + over / 1000 * BANK.FlagHeatPerThousand)
	end
	return { flagged = reason ~= nil, suspicion = suspicion, heat = heat, reason = reason }
end

-- The deposits worth keeping: everything still in the window, and the most recent flagged ones
-- (they're evidence), oldest first.
function BankRules.prune(deposits: { Deposit }, now: number): { Deposit }
	local kept: { Deposit } = {}
	local flagged = 0
	for i = #deposits, 1, -1 do
		local d = deposits[i]
		if now - d.at < BANK.WindowSeconds then
			table.insert(kept, 1, d)
		elseif d.flagged and flagged < BANK.KeepFlagged then
			flagged += 1
			table.insert(kept, 1, d)
		end
	end
	return kept
end

return BankRules
