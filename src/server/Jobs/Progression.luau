--!strict
-- Street Rep and smuggler ranks (v0.4), pure (no state) so ServerTests can check them directly.
-- Street Rep is one score from every completed job, whoever it was for (Config.Progression); the
-- ranks it reaches unlock bigger job sizes. A rank, once reached, stays: the save keeps the
-- highest one (Data.rank), so retuning the thresholds never demotes anyone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Progression

export type Rank = { Id: string, Name: string, StreetRep: number, Vehicle: string, Color: Color3, Shout: boolean }

local Progression = {}

-- The rank's place in Config.Progression.Ranks (1 = Courier), or 0 for unknown ids.
function Progression.index(rankId: string?): number
	for i, rank in CFG.Ranks do
		if rank.Id == rankId then
			return i
		end
	end
	return 0
end

function Progression.get(rankId: string?): Rank?
	local i = Progression.index(rankId)
	return if i > 0 then CFG.Ranks[i] else nil
end

-- The highest rank `streetRep` reaches.
function Progression.rankFor(streetRep: number): Rank
	local best = CFG.Ranks[1]
	for _, rank in CFG.Ranks do
		if streetRep >= rank.StreetRep then
			best = rank
		end
	end
	return best
end

-- The higher of two ranks (by id); unknown ids lose to known ones, and Courier is the floor.
function Progression.higher(a: string?, b: string?): string
	local ia, ib = Progression.index(a), Progression.index(b)
	local i = math.max(ia, ib, 1)
	return CFG.Ranks[i].Id
end

-- The rank a player holds: the higher of what their Street Rep reaches and the best rank they
-- have ever reached (`kept`).
function Progression.current(streetRep: number, kept: string?): Rank
	return CFG.Ranks[Progression.index(Progression.higher(Progression.rankFor(streetRep).Id, kept))]
end

-- The rank after `rankId`, or nil at the top.
function Progression.nextRank(rankId: string?): Rank?
	local i = Progression.index(rankId)
	return CFG.Ranks[i + 1]
end

-- Whether someone holding `held` may do work that needs `needed` (unknown `needed`: anyone).
function Progression.atLeast(held: string?, needed: string?): boolean
	return Progression.index(held) >= Progression.index(needed)
end

-- What a completed job of `tierName` earns.
function Progression.gainFor(tierName: string?): number
	return CFG.Gain[tierName or ""] or CFG.Gain.Routine
end

function Progression.clamp(streetRep: number): number
	return math.clamp(math.round(streetRep), 0, CFG.Max)
end

-- Street Rep for a save from before v0.4: the sum of its positive reputation with each syndicate.
function Progression.seed(reputation: { [string]: number }): number
	local total = 0
	for _, score in reputation do
		total += math.max(0, score)
	end
	return Progression.clamp(total)
end

return Progression
