--!strict
-- Skimming at the dropoff (v0.4), pure (no state) so ServerTests can check it directly. The
-- player hands the collector some of the cargo's units and keeps the rest; whether the collector
-- notices depends on how much is missing, how vengeful the syndicate is, how often the player
-- has skimmed from them lately, and how much they trust the player (Config.Skim).
--
-- A noticed skim is paid only for what was handed over, costs reputation, and raises that
-- syndicate's grudge (the save's Data.grudges; v0.4 M2 turns grudge levels into retaliation).
-- The collector always reacts before the outcome lands: a count, a pause, a recount, a look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Skim

export type Skim = { at: number, units: number, value: number, caught: boolean }
export type Grudge = {
	level: number,
	score: number,
	at: number,
	skims: { Skim },
	bounty: number,
	banned: boolean,
}
-- one moment of the collector's reaction: what they do and for how long. "count" and "pause"
-- come first; "fine" and "letGo" end a handover that went unnoticed, "caught" one that didn't
export type BeatKind = "count" | "pause" | "recount" | "fine" | "letGo" | "caught"
export type Beat = { kind: BeatKind, seconds: number }

local Skim = {}

function Skim.newGrudge(): Grudge
	return { level = 0, score = 0, at = 0, skims = {}, bounty = 0, banned = false }
end

-- How many of `skims` happened in the last `window` seconds before `now`.
function Skim.recent(skims: { Skim }?, now: number, window: number): number
	local n = 0
	for _, skim in skims or {} do
		if now - skim.at <= window then
			n += 1
		end
	end
	return n
end

-- The chance a collector notices `kept` of `units` missing, for a syndicate this vengeful (0..1),
-- after `recent` recent skims from them, from a player with `reputation` with them. 0 when
-- nothing was kept.
function Skim.noticeChance(kept: number, units: number, vengefulness: number, recent: number, reputation: number): number
	if kept <= 0 or units <= 0 then
		return 0
	end
	local share = math.clamp(kept / units, 0, 1)
	local trust = math.clamp(reputation / Config.Reputation.Max, 0, 1)
	local chance = (CFG.Base + CFG.PerFraction * share)
		* (0.5 + vengefulness)
		* (1 + CFG.PerRecent * math.max(0, recent))
		* (1 - CFG.TrustRelief * trust)
	return math.clamp(chance, 0, CFG.MaxChance)
end

-- Whether the collector keeps a close eye on the count (a warning the player sees at the handover).
function Skim.isWary(vengefulness: number, recent: number): boolean
	return vengefulness >= CFG.WaryVengefulness or recent > 0
end

-- Whether units kept from cargo this risky are hot.
function Skim.isHot(risk: number?): boolean
	return (risk or 0) >= CFG.HotRisk
end

-- How many units can be handed over, at least MinHanded and at most `units`; nil for a bad request.
function Skim.handed(request: unknown, units: number): number?
	if typeof(request) ~= "number" or request ~= request or request % 1 ~= 0 then
		return nil
	end
	if request < math.min(CFG.MinHanded, units) or request > units then
		return nil
	end
	return request
end

-- What part of `amount` is paid when `handed` of `units` reach the collector: all of it if the
-- skim went unnoticed, only the share handed over if it was caught.
function Skim.payFor(amount: number, handed: number, units: number, noticed: boolean): number
	if not noticed or units <= 0 then
		return amount
	end
	return math.floor(amount * math.clamp(handed / units, 0, 1))
end

-- Writes a skim into the syndicate's grudge record (a caught one raises the grudge), keeping the
-- last KeepSkims. Returns the record.
function Skim.record(grudge: Grudge, skim: Skim, units: number): Grudge
	table.insert(grudge.skims, skim)
	while #grudge.skims > CFG.KeepSkims do
		table.remove(grudge.skims, 1)
	end
	if skim.caught then
		local share = if units > 0 then math.clamp(skim.units / units, 0, 1) else 1
		grudge.level = math.min(grudge.level + 1, CFG.MaxLevel)
		grudge.score += CFG.GrudgeScore + CFG.GrudgePerFraction * share
		grudge.at = skim.at
	end
	return grudge
end

-- The collector's reaction. A full handover is a quick count. A skim always shows something: an
-- unnoticed one gets a plain count, or now and then (more often the likelier it was to be
-- noticed) a nervy pause before they wave it through; a noticed one gets a pause, a recount and
-- a long look before the outcome lands. `roll` is a 0..1 random number.
function Skim.beats(kept: number, noticed: boolean, chance: number, roll: number): { Beat }
	if kept <= 0 then
		return { { kind = "fine", seconds = CFG.CountSeconds } }
	end
	if noticed then
		return {
			{ kind = "pause", seconds = CFG.PauseSeconds },
			{ kind = "recount", seconds = CFG.RecountSeconds },
			{ kind = "caught", seconds = CFG.LookSeconds },
		}
	end
	if roll < chance * CFG.FalsePauseScale then
		return {
			{ kind = "pause", seconds = CFG.PauseSeconds },
			{ kind = "letGo", seconds = CFG.CountSeconds },
		}
	end
	return {
		{ kind = "count", seconds = CFG.CountSeconds },
		{ kind = "fine", seconds = CFG.CountSeconds },
	}
end

-- How long a reaction takes, in seconds.
function Skim.duration(beats: { Beat }): number
	local total = 0
	for _, beat in beats do
		total += beat.seconds
	end
	return total
end

return Skim
