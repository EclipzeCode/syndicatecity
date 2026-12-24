--!strict
-- What the way a tale ended goes on doing: how a syndicate pays the player, and how hard the police look
-- at its cargo. TaleBook writes each finished tale's ending on the player as Ending_<tale id>.

-- `loss`: how much reputation a job gone wrong costs, against the usual. `scam`: how often they cheat (0:
-- never).
export type Effect = { pay: number?, risk: number?, loss: number?, scam: number? }

local Endings = {}

-- tale id (a syndicate's own) -> choice
Endings.Effects = {
	saltline = {
		-- Marina runs the harbor, and runs it hard
		dark = { pay = 1.15, risk = 1.2 },
		-- the crew closes ranks
		light = { risk = 0.8 },
	},
	marlow = {
		-- Nadia runs the family, and doesn't like mistakes
		frame = { pay = 1.15, loss = 2 },
		-- the family keeps its word
		confess = { scam = 0, loss = 0.5 },
	},
	ridgeback = {
		-- Boone keeps every promise he makes
		tell = { pay = 0.9, scam = 0.1 },
		-- and with Jolene gone, there's nobody left to say no
		keep = { pay = 1.18, scam = 1.6, risk = 1.2 },
	},
} :: { [string]: { [string]: Effect } }

function Endings.effect(player: Player, syndicateId: string?): Effect?
	local effects = Endings.Effects[syndicateId or ""]
	return effects and effects[player:GetAttribute(`Ending_{syndicateId}`) :: string]
end

function Endings.pay(player: Player, syndicateId: string?, amount: number): number
	local effect = Endings.effect(player, syndicateId)
	return if effect and effect.pay then math.floor(amount * effect.pay + 0.5) else amount
end

function Endings.risk(player: Player, syndicateId: string?, risk: number): number
	local effect = Endings.effect(player, syndicateId)
	return risk * (effect and effect.risk or 1)
end

-- What a job gone wrong costs in reputation (`change` is negative).
function Endings.loss(player: Player, syndicateId: string?, change: number): number
	local effect = Endings.effect(player, syndicateId)
	return if effect and effect.loss then math.min(-1, math.floor(change * effect.loss + 0.5)) else change
end

-- Whether a job's a scam after all: `scam` is what was rolled, `odds` the usual chance of one.
function Endings.scam(player: Player, syndicateId: string?, scam: boolean, odds: number, rng: Random): boolean
	local effect = Endings.effect(player, syndicateId)
	local times = effect and effect.scam
	if not times or times == 1 then
		return scam
	elseif times < 1 then
		return scam and rng:NextNumber() < times
	end
	return scam or rng:NextNumber() < odds * (times - 1)
end

return Endings
