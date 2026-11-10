--!strict
-- Police bribes (v0.4), pure (no state) so ServerTests can check them directly. A patrol that's
-- tailing or chasing the player can be offered money in person (PoliceService). Each patrol is
-- bent or straight, and shows it: a bent cop looks bored, a straight one alert. Numbers in
-- Config.Bribe.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Bribe

local Bribe = {}

-- What a patrol wants to look the other way from a player with `heat`, in a chase or not.
function Bribe.price(heat: number, pursuing: boolean): number
	local price = (CFG.Base + CFG.PerHeat * math.max(0, heat)) * (if pursuing then CFG.PursuitScale else 1)
	return math.max(CFG.RoundTo, math.floor(price / CFG.RoundTo + 0.5) * CFG.RoundTo)
end

-- The chance a patrol takes the money.
function Bribe.acceptChance(bent: boolean, pursuing: boolean): number
	local chance = if bent then CFG.BentAccept else CFG.StraightAccept
	if pursuing then
		chance -= CFG.PursuitPenalty
	end
	return math.clamp(chance, 0, 1)
end

-- How the patrol comes across (the prompt shows it): the tell for a bent cop.
function Bribe.demeanor(bent: boolean): string
	return if bent then "Officer · looks bored" else "Officer · looks alert"
end

return Bribe
