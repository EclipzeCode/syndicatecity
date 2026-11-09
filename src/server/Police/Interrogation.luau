--!strict
-- The rules of an interrogation, as pure functions (InterrogationService runs them; the numbers
-- are Config.Interrogation). How long a sentence a case is worth, what each choice does to it,
-- the claims a detective puts to a player who plays dumb, and how that game is scored.

local Evidence = require(script.Parent.Evidence)

local Interrogation = {}

export type Config = {
	MinSeconds: number,
	MaxSeconds: number,
	MaxAt: number,
	ConfessFactor: number,
	Claims: number,
	LieFactor: number,
	DumbFactor: number,
	WalkBase: number,
	WalkPerPoint: number,
	WalkPerEvidence: number,
	WalkPerConviction: number,
	WalkMin: number,
	WalkMax: number,
	SilentReleaseBelow: number,
}

-- One claim the detective makes: what they say, and whether it's really in the file.
export type Claim = { text: string, real: boolean }

-- "deny" or "explain", per claim
export type Answer = string

-- The sentence (seconds) a case of this strength is worth: MinSeconds at `openAt` (the open-case
-- line), rising to MaxSeconds at cfg.MaxAt.
function Interrogation.sentence(strength: number, openAt: number, cfg: Config): number
	local t = math.clamp((strength - openAt) / math.max(cfg.MaxAt - openAt, 1), 0, 1)
	return math.floor(cfg.MinSeconds + (cfg.MaxSeconds - cfg.MinSeconds) * t + 0.5)
end

-- A sentence multiplied by `factor`, never past the maximum.
function Interrogation.scaled(seconds: number, factor: number, cfg: Config): number
	return math.min(math.floor(seconds * factor + 0.5), cfg.MaxSeconds)
end

-- Staying silent: nil (released) if the case is too weak to hold them, else the maximum.
function Interrogation.silent(strength: number, cfg: Config): number?
	if strength < cfg.SilentReleaseBelow then
		return nil
	end
	return cfg.MaxSeconds
end

-- Things a detective might pretend to have. Each is described the way a real piece would be
-- (Evidence.describe), so a bluff reads just like the real thing.
local BLUFFS: { Evidence.Piece } = {
	{ kind = "camera", strength = 0, createdAt = 0, place = "Island Savings Bank", car = "x" },
	{ kind = "camera", strength = 0, createdAt = 0, place = "Docks gate", car = "x" },
	{ kind = "camera", strength = 0, createdAt = 0, place = "Gas Station" },
	{ kind = "witness:shooting", strength = 0, createdAt = 0 },
	{ kind = "witness:crash", strength = 0, createdAt = 0, car = "x" },
	{ kind = "informant", strength = 0, createdAt = 0, place = "Pier 4" },
	{ kind = "informant", strength = 0, createdAt = 0, place = "Old Sawmill" },
	{ kind = "cargo", strength = 0, createdAt = 0 },
	{ kind = "car", strength = 0, createdAt = 0 },
	{ kind = "escape", strength = 0, createdAt = 0, car = "x" },
	{ kind = "deposit", strength = 0, createdAt = 0 },
}

-- The claims for a player who plays dumb: up to cfg.Claims, real ones picked from the strongest
-- pieces of the file and bluffs that don't match anything in it, at least one of each when
-- there's anything real, shuffled.
function Interrogation.claims(pieces: { Evidence.Piece }, rng: Random, cfg: Config): { Claim }
	local sorted = table.clone(pieces)
	table.sort(sorted, function(a, b)
		return a.strength > b.strength
	end)
	local realTexts: { [string]: boolean } = {}
	local reals: { string } = {}
	for _, piece in sorted do
		local text = Evidence.describe(piece)
		if not realTexts[text] then
			realTexts[text] = true
			table.insert(reals, text)
		end
	end
	local bluffs: { string } = {}
	for _, piece in BLUFFS do
		local text = Evidence.describe(piece)
		if not realTexts[text] and not table.find(bluffs, text) then
			table.insert(bluffs, text)
		end
	end
	-- how many of each: half real (rounded down, at least one), the rest bluffs
	local total = math.min(cfg.Claims, #reals + #bluffs)
	local realCount = math.clamp(math.floor(total / 2), if #reals > 0 then 1 else 0, #reals)
	local bluffCount = math.min(total - realCount, #bluffs)
	local claims: { Claim } = {}
	for i = 1, realCount do
		table.insert(claims, { text = reals[i], real = true })
	end
	for _ = 1, bluffCount do
		local text = table.remove(bluffs, rng:NextInteger(1, #bluffs)) :: string
		table.insert(claims, { text = text, real = false })
	end
	for i = #claims, 2, -1 do
		local j = rng:NextInteger(1, i)
		claims[i], claims[j] = claims[j], claims[i]
	end
	return claims
end

-- Scores one answer: a lie (denying a real claim) ends it; calling a bluff is +1, owning up to
-- a bluff -1, explaining a real one 0.
function Interrogation.score(claim: Claim, answer: Answer): (number, boolean)
	if answer == "deny" then
		if claim.real then
			return 0, true
		end
		return 1, false
	end
	return if claim.real then 0 else -1, false
end

-- The chance of walking free after playing dumb without being caught lying.
function Interrogation.walkChance(points: number, strength: number, openAt: number, convictions: number, cfg: Config): number
	local chance = cfg.WalkBase
		+ cfg.WalkPerPoint * points
		- cfg.WalkPerEvidence * math.max(0, strength - openAt)
		- cfg.WalkPerConviction * convictions
	return math.clamp(chance, cfg.WalkMin, cfg.WalkMax)
end

return Interrogation
