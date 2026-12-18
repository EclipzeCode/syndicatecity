--!strict
-- Reputation rules, pure (no state), so ServerTests can check them directly. Each player has a
-- score with each syndicate (Config.Reputation): clean deliveries raise it, a job that goes wrong
-- lowers it (more with vengeful syndicates), and it decides which tiers that syndicate offers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local REP = Config.Reputation

export type Loss = "failed" | "busted" | "abandoned" | "skimmed" | "betrayed"

local Reputation = {}

function Reputation.clamp(score: number): number
	return math.clamp(math.round(score), REP.Min, REP.Max)
end

-- What a clean delivery of a `tierName` job earns.
function Reputation.gainFor(tierName: string?): number
	return REP.Gain[tierName or ""] or REP.Gain.Routine
end

-- What a job that went wrong costs (a negative number). Vengeful syndicates take it harder; a
-- bust costs less than losing the cargo yourself, since the police were the ones who took it.
function Reputation.lossFor(vengefulness: number, reason: Loss): number
	local base = REP.FailLoss * (REP.ReasonScale[reason] or 1)
	return -math.max(1, math.round(base * (0.5 + vengefulness)))
end

-- The reputation a tier needs, or 0 for unknown tiers.
function Reputation.needed(tierName: string?): number
	for _, tier in Config.Jobs.Tiers do
		if tier.Name == tierName then
			return tier.MinReputation
		end
	end
	return 0
end

-- Whether a syndicate gives a job of `tierName` to someone with `score`. Below Shunned, nothing.
function Reputation.canTake(score: number, tierName: string?): boolean
	return score > REP.Shunned and score >= Reputation.needed(tierName)
end

return Reputation
