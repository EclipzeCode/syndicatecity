--!strict
-- Retaliation for caught skims (v0.4), pure (no state) so ServerTests can check it directly. A
-- syndicate's grudge against a player (Data.grudges) is a score that caught skims raise and time
-- wears down; the score's level on Config.Retaliation's ladder says what the syndicate does:
--   1 "warning"  a phone call
--   2 "fine"     a fine, owed like any debt and taken from later payouts
--   3 "squad"    an armed hit-squad car (again every SquadCooldown while the grudge is that high)
--   4 "bounty"   a bounty: hunters come for it until it's paid off or collected
--   5 "banned"   no more work from them, ever
-- Vengeful syndicates climb faster (a caught skim adds more) and forgive more slowly (their
-- score fades more slowly). RetaliationService carries the ladder out.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Retaliation
local SKIM = Config.Skim

export type Grudge = {
	level: number,
	score: number,
	at: number,
	skims: { { at: number, units: number, value: number, caught: boolean } },
	bounty: number,
	banned: boolean,
	-- os.time() the last hit squad (or bounty hunters) went out; nil: never
	squadAt: number?,
}

local Retaliation = {}

Retaliation.WARNING = 1
Retaliation.FINE = 2
Retaliation.SQUAD = 3
Retaliation.BOUNTY = 4
Retaliation.BANNED = 5
Retaliation.Names = { "warning", "fine", "squad", "bounty", "banned" }

-- The ladder level a grudge score reaches (0: no grudge).
function Retaliation.levelFor(score: number): number
	local level = 0
	for i, threshold in CFG.Levels do
		if score >= threshold then
			level = i
		end
	end
	return level
end

-- The highest score that stays below `level` (for dropping a grudge back down the ladder).
function Retaliation.below(level: number): number
	local threshold = CFG.Levels[level]
	return if threshold then threshold - 1 else 0
end

-- How long, in seconds, a syndicate this vengeful (0..1) takes to forget half a grudge.
function Retaliation.halfLife(vengefulness: number): number
	return CFG.HalfLifeHours * 3600 * (0.4 + vengefulness)
end

-- A grudge score `seconds` later.
function Retaliation.fade(score: number, seconds: number, vengefulness: number): number
	if seconds <= 0 then
		return score
	end
	local faded = score * 0.5 ^ (seconds / Retaliation.halfLife(vengefulness))
	return if faded < 0.5 then 0 else faded
end

-- What a caught skim of `share` (0..1) of the cargo adds to the grudge.
function Retaliation.caughtScore(share: number, vengefulness: number): number
	return (SKIM.GrudgeScore + SKIM.GrudgePerFraction * math.clamp(share, 0, 1)) * (0.5 + vengefulness)
end

local function round10(amount: number): number
	return math.floor(amount / 10 + 0.5) * 10
end

-- The fine for skimming goods worth `value`.
function Retaliation.fine(value: number): number
	return math.max(CFG.FineMin, round10(value * CFG.FineMultiplier))
end

-- The bounty for skimming goods worth `value`.
function Retaliation.bounty(value: number): number
	return math.max(CFG.BountyMin, round10(value * CFG.BountyMultiplier))
end

-- What a rival pays for hearing about a skim worth `value`.
function Retaliation.rivalBonus(value: number): number
	return math.max(10, round10(value * CFG.RivalShare))
end

-- Brings `grudge` up to `now`: fades its score for the time since it was last touched. Returns
-- the level the score is at now.
function Retaliation.update(grudge: Grudge, now: number, vengefulness: number): number
	if grudge.at > 0 then
		grudge.score = Retaliation.fade(grudge.score, now - grudge.at, vengefulness)
	end
	grudge.at = now
	return Retaliation.levelFor(grudge.score)
end

-- The ladder steps a grudge climbs going from `from` to `to` (nothing when it isn't climbing).
function Retaliation.steps(from: number, to: number): { number }
	local out = {}
	for level = math.max(from, 0) + 1, math.min(to, #CFG.Levels) do
		table.insert(out, level)
	end
	return out
end

-- Whether a hit squad (or bounty hunters) should go after the player for this grudge now, and
-- which: "bounty" while one is unpaid, "squad" while the grudge score is at the squad level or
-- above (a ban alone sends nobody once the anger has faded).
function Retaliation.squadDue(grudge: Grudge, now: number): string?
	local kind = if grudge.bounty > 0
		then "bounty"
		elseif Retaliation.levelFor(grudge.score) >= Retaliation.SQUAD then "squad"
		else nil
	if kind and now - (grudge.squadAt or 0) >= CFG.SquadCooldown then
		return kind
	end
	return nil
end

-- Whether a syndicate refuses the player work: banned, or a bounty on their head.
function Retaliation.blocks(grudge: Grudge?): boolean
	return grudge ~= nil and (grudge.banned or grudge.bounty > 0)
end

return Retaliation
