--!strict
-- Police stings, pure (randomness comes in as a Random), so ServerTests can check the rules
-- directly. Numbers live in Config.Stings.
--
-- Now and then a job on the board isn't the syndicate's at all: the police wrote it, the contact is
-- a cop and so is the collector. Handing the cargo over brings the cars out. It's always readable:
-- one sign on the card, usually another at the pickup, and the collector gives it away every time,
-- which is the last chance to walk off.
--   pay      the promised pay is far above what the job is worth
--   note     the message on the card reads like a police report
--   contact  the contact at the pickup is far too polite
-- Only road jobs that promise cash, and only sizes a new Courier can't take yet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local STINGS = Config.Stings

export type Sign = "pay" | "note" | "contact"

local Stings = {}

-- Whether a job of this kind and on these terms could be one.
function Stings.possible(kindId: string, terms: string): boolean
	return terms == "disclosed" and table.find(STINGS.Kinds, kindId) ~= nil
end

function Stings.roll(rng: Random, kindId: string, terms: string): boolean
	return Stings.possible(kindId, terms) and rng:NextNumber() < STINGS.Chance
end

-- The signs a sting shows before the handover: always one on the card, and often another.
function Stings.signs(rng: Random): { Sign }
	local signs: { Sign } = { if rng:NextNumber() < 0.5 then "pay" else "note" }
	if rng:NextNumber() < STINGS.SecondSignChance then
		table.insert(signs, "contact")
	end
	return signs
end

-- What the card promises for a job worth `base`.
function Stings.promise(rng: Random, base: number): number
	return math.round(base * rng:NextNumber(STINGS.PayScale[1], STINGS.PayScale[2]) / 10) * 10
end

-- The syndicate's thanks for walking away from one with the cargo loaded.
function Stings.thanks(base: number): number
	return math.max(0, math.round(base * STINGS.ThanksShare / 10) * 10)
end

return Stings
