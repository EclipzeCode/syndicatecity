--!strict
-- Who may fight whom (pure: no services, so ServerTests can check it). PvpService gathers the facts
-- about both players and asks; the numbers are in Config.Pvp.
--
-- Nobody's a target just for being there. A player is fair game only while they carry high-risk
-- cargo, are wanted, or have attacked someone lately. New smugglers (Couriers) are left out of it
-- altogether, and so is anyone at a safe place (the motel, banks, shops, the jail), just back from a
-- knockout, or on the same side.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PvpRules = {}

export type Why = "cargo" | "wanted" | "attacker"

export type Side = {
	-- place in Config.Progression.Ranks, from 1
	rank: number,
	jailed: boolean,
	-- at a safe place
	safe: boolean,
	-- just woke up
	protected: boolean,
	-- why they're fair game, if they are
	fair: Why?,
}

local function rankIndex(id: string): number
	for i, rank in Config.Progression.Ranks do
		if rank.Id == id then
			return i
		end
	end
	return 1
end

PvpRules.rankIndex = rankIndex

function PvpRules.fair(highRisk: boolean, wanted: boolean, attacker: boolean): Why?
	return if highRisk then "cargo" elseif wanted then "wanted" elseif attacker then "attacker" else nil
end

-- Whether `attacker` can hurt `victim`, and if not, what to tell them.
function PvpRules.canHurt(attacker: Side, victim: Side, allies: boolean): (boolean, string?)
	local least = rankIndex(Config.Pvp.MinRank)
	if not Config.Pvp.Enabled then
		return false, nil
	elseif attacker.jailed or victim.jailed then
		return false, nil
	elseif allies then
		return false, "They're with you"
	elseif attacker.rank < least then
		return false, `You need to be a {Config.Progression.Ranks[least].Name} to fight other players`
	elseif victim.rank < least then
		return false, "Couriers are off limits"
	elseif attacker.safe or victim.safe then
		return false, "No fighting around here"
	elseif victim.protected then
		return false, "They've only just come round"
	elseif attacker.protected then
		return false, "Give yourself a moment first"
	elseif not victim.fair then
		return false, "They've got nothing worth taking, and nobody's after them"
	end
	return true, nil
end

-- Whether a knockout pays: not for picking on someone well below, nor the same person again and again.
function PvpRules.pays(attackerRank: number, victimRank: number, secondsSinceLast: number): boolean
	return attackerRank - victimRank < Config.Pvp.RankGap and secondsSinceLast >= Config.Pvp.RepeatSeconds
end

-- What a knockout takes from the dirty cash someone's carrying.
function PvpRules.taken(dirtyCash: number): number
	return math.floor(math.clamp(dirtyCash * Config.Pvp.CashShare, 0, Config.Pvp.CashMax))
end

-- What's left to get through once a vest has taken its part: the damage, and the vest.
function PvpRules.armor(damage: number, vest: number): (number, number)
	local stopped = math.min(damage, vest)
	return damage - stopped, vest - stopped
end

-- What robbing a load pays whoever delivers it, out of what the job was worth.
function PvpRules.stolenPay(base: number): number
	return math.round(base * Config.Pvp.StolenShare / 10) * 10
end

return PvpRules
