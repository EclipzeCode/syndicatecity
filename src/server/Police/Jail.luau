--!strict
-- The jail's rules, as pure functions (JailService runs them; numbers in Config.Jail): what a
-- recapture adds up to, and what a syndicate asks to break someone out.

local Jail = {}

export type Config = {
	RecaptureMinSeconds: number,
	RecaptureMaxSeconds: number,
	BreakoutRep: number,
	BreakoutFeePerSecond: number,
	BreakoutMinFee: number,
	BreakoutDebtFactor: number,
}

export type Offer = {
	syndicate: string,
	-- paid from the bank (clean cash), or owed to the syndicate instead
	fee: number,
	debt: number,
}

-- An escapee caught again: what they still owed, doubled, within bounds.
function Jail.recapture(owed: number, cfg: Config): number
	return math.clamp(math.floor(owed * 2 + 0.5), cfg.RecaptureMinSeconds, cfg.RecaptureMaxSeconds)
end

-- The syndicate the player stands best with, if any of them thinks enough of them to get them
-- out, and what it asks with `seconds` of the sentence left. `reputation`: syndicate id -> rep.
-- Ties go to the id that sorts first, so the same standing always gets the same call.
function Jail.offer(reputation: { [string]: number }, seconds: number, cfg: Config): Offer?
	local best, bestRep = nil, -math.huge
	for id, rep in reputation do
		if rep > bestRep or (rep == bestRep and best and id < best) then
			best, bestRep = id, rep
		end
	end
	if not best or bestRep < cfg.BreakoutRep or seconds <= 0 then
		return nil
	end
	-- rounded to the nearest $50
	local fee = math.max(cfg.BreakoutMinFee, math.floor(seconds * cfg.BreakoutFeePerSecond / 50 + 0.5) * 50)
	return {
		syndicate = best,
		fee = fee,
		debt = math.floor(fee * cfg.BreakoutDebtFactor / 50 + 0.5) * 50,
	}
end

-- What it costs someone else to get a player out with `seconds` left: to the nearest $50.
function Jail.bail(seconds: number, cfg: { PerSecond: number, Min: number }): number
	return math.max(cfg.Min, math.floor(seconds * cfg.PerSecond / 50 + 0.5) * 50)
end

-- "3:05"
function Jail.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

return Jail
