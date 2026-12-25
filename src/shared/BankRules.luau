--!strict
-- Bank suspicion, pure (no state), shared so the phone can show what a deposit will do before the
-- server makes it. Numbers live in Config.Bank.
--
-- The bank looks at a rolling window of the player's recent deposits. Suspicion is how close they
-- are to drawing attention: the bigger of the window's total over Threshold and its count over
-- MaxDeposits, which go by the player's rank (Config.Bank.Limits). A deposit is flagged when it pushes either past the limit, or is large on its own.
-- A flagged deposit adds heat now, and is kept on record (the v0.3 evidence system reads it).

local Config = require(script.Parent.Config)

local BANK = Config.Bank

export type Deposit = { at: number, amount: number, flagged: boolean }
export type Limits = { Threshold: number, LargeDeposit: number, MaxDeposits: number, Amounts: { number } }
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

-- What the bank puts up with from someone of that rank.
function BankRules.limits(rank: string?): Limits
	return (BANK.Limits :: any)[rank or "courier"] or BANK.Limits.courier
end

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

function BankRules.suspicion(total: number, count: number, limits: Limits): number
	return math.max(total / limits.Threshold, count / limits.MaxDeposits)
end

function BankRules.current(deposits: { Deposit }, now: number, limits: Limits): number
	local total, count = BankRules.window(deposits, now)
	return BankRules.suspicion(total, count, limits)
end

-- What depositing `amount` now would do.
function BankRules.assess(deposits: { Deposit }, now: number, amount: number, limits: Limits): Assessment
	local total, count = BankRules.window(deposits, now)
	return BankRules.assessWindow(total, count, amount, limits)
end

-- The same, from the window's total and count (what the phone knows).
function BankRules.assessWindow(total: number, count: number, amount: number, limits: Limits): Assessment
	total += amount
	count += 1
	local suspicion = BankRules.suspicion(total, count, limits)
	local reason = if amount >= limits.LargeDeposit
		then "That's a lot of cash to walk in with"
		elseif total > limits.Threshold then "Too much cash through this account lately"
		elseif count > limits.MaxDeposits then "Too many deposits lately"
		else nil
	local heat = 0
	if reason then
		local over = math.max(0, total - limits.Threshold, amount - limits.LargeDeposit)
		heat = math.min(BANK.MaxFlagHeat, BANK.FlagHeat + over / limits.Threshold * BANK.FlagHeatPerLimit)
	end
	return { flagged = reason ~= nil, suspicion = suspicion, heat = heat, reason = reason }
end

-- How much a deposit counts for on the police file: what it is beside the player's own limit.
function BankRules.evidence(amount: number, limits: Limits): number
	return amount * BANK.EvidenceLimit / limits.Threshold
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
