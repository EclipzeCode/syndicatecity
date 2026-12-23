--!strict
-- Black-market vendor trust (v0.4), pure (no state) so ServerTests can check it directly. Every
-- vendor (a VendorSpot, by name) has a hidden reliability: how often a collection goes exactly as
-- ordered. The rest of the time the order comes up short, hands over duds (usable items that do
-- nothing when used), or the vendor doesn't show. Players learn who to trust from street rumors
-- (mostly right) and their own history (Data.vendorTrust). Numbers in Config.VendorTrust; the
-- reliabilities are here, on the server, where clients can't read them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.VendorTrust

export type Outcome = "full" | "short" | "dud" | "noShow" | "scam"
export type Record = { orders: number, shorted: number, duds: number, noShows: number, scams: number?, at: number }

local Vendors = {}

-- how often each vendor delivers exactly what was ordered
local RELIABILITY: { [string]: number } = {
	["Alley off Sixth"] = 0.97,
	["Pinehaven backstreet"] = 0.95,
	["Scrapyard gate"] = 0.85,
	["Fish market"] = 0.7,
	["Old Mill turnout"] = 0.6,
}
local DEFAULT_RELIABILITY = 0.85
-- the outright scammer: mostly hands it over, but now and then takes the money and runs
-- (Config.VendorTrust.ScamChance)
local SCAMMERS: { [string]: boolean } = {
	["Fish market"] = true,
}

function Vendors.reliability(name: string): number
	return RELIABILITY[name] or DEFAULT_RELIABILITY
end

-- How often a vendor takes the money and runs on a pickup (0 for all but the scammer).
function Vendors.scamChance(name: string): number
	return if SCAMMERS[name] then CFG.ScamChance else 0
end

-- Whether a vendor is one players can trust (what an honest rumor says).
function Vendors.trusted(reliability: number): boolean
	return reliability >= 0.9
end

-- How one collection of `count` units of an item goes. `usable`: the item is used up when used
-- (only those can be duds; anything else that would be a dud comes up short instead). `rolls`
-- are two 0..1 random numbers. Returns the outcome and how many units the player gets.
function Vendors.roll(reliability: number, count: number, usable: boolean, roll1: number, roll2: number): (Outcome, number)
	if roll1 < reliability then
		return "full", count
	end
	local w = CFG.BadOutcomeWeights
	local total = w.short + w.dud + w.noShow
	local pick = roll2 * total
	local outcome: Outcome = if pick < w.short then "short" elseif pick < w.short + w.dud then "dud" else "noShow"
	if outcome == "dud" and not usable then
		outcome = "short"
	end
	if outcome == "short" then
		local handed = math.floor(count * CFG.ShortShare)
		if handed == count then
			handed = count - 1
		end
		return "short", math.max(0, handed)
	elseif outcome == "noShow" then
		return "noShow", 0
	end
	return "dud", count
end

-- What the street says about a vendor: the truth when `honest`, the opposite otherwise. `scams`:
-- they're the scammer (an honest rumor warns about that above all).
function Vendors.rumor(reliability: number, honest: boolean, scams: boolean?): string
	if scams then
		return if honest then "Careful. People pay there and never see them again." else "Solid. Never heard a complaint."
	end
	local good = Vendors.trusted(reliability) == honest
	if good then
		return if reliability >= 0.95 or not honest then "Solid. Never heard a complaint." else "Mostly straight, people say."
	end
	return if reliability < 0.65 and honest then "Word is they burn people. Often." else "People say boxes come up light here."
end

-- In person: whether the vendor looks jumpy. `bad`: this pickup is about to go wrong. `roll` is
-- 0..1. (Config.VendorTrust.Tell)
function Vendors.nervous(reliability: number, bad: boolean, roll: number): boolean
	if bad then
		return roll < CFG.Tell.Chance
	end
	return not Vendors.trusted(reliability) and roll < CFG.Tell.FalseAlarm
end

-- How confronting a vendor about a short pickup or a dud goes: "refund" (they pay it back),
-- "refuse" (they don't), or "scene" (they don't, loudly). `roll1`, `roll2` are 0..1.
-- (Config.VendorTrust.Refund)
function Vendors.refund(reliability: number, roll1: number, roll2: number): "refund" | "refuse" | "scene"
	if Vendors.trusted(reliability) or roll1 < reliability then
		return "refund"
	end
	return if roll2 < CFG.Refund.SceneChance then "scene" else "refuse"
end

-- what a vendor says as the player walks up: jumpy, at ease, or not dealing today (a no-show)
Vendors.Lines = {
	nervous = {
		"Quick. Take it and go.",
		"Don't open it here. Just go.",
		"Hurry up, I don't like this corner.",
		"You didn't get it from me, alright?",
		"Yeah, yeah, it's all there. Probably.",
	},
	calm = {
		"Your order's here. Count it if you like.",
		"All there, same as always.",
		"Take your time. It's all there.",
		"Here you go. Pleasure doing business.",
	},
	-- the scammer, as they take the money and go
	scam = {
		"Wait here. The rest is in the van.",
		"Hold on, I'll get the other box.",
	},
	-- confronted about a short pickup or a dud
	refund = {
		"My mistake. Here's your money.",
		"Fine, fine. Take it and keep your voice down.",
	},
	refuse = {
		"Prove it.",
		"Never seen you before.",
		"It was all there when it left me.",
	},
	scene = {
		"You calling me a cheat? Everybody, look at this one!",
		"Get lost before I start shouting about what you buy.",
	},
	away = {
		"Not today. Too many eyes. Come back later.",
		"I've got nothing for you right now. Later.",
	},
}

function Vendors.line(kind: "nervous" | "calm" | "away" | "scam" | "refund" | "refuse" | "scene", roll: number): string
	local lines = Vendors.Lines[kind]
	return lines[math.clamp(math.floor(roll * #lines) + 1, 1, #lines)]
end

-- The player's own record with a vendor, as the Market app shows it.
function Vendors.historyText(record: Record?): string
	if not record or record.orders + record.shorted + record.duds + record.noShows + (record.scams or 0) == 0 then
		return "You haven't bought here yet"
	end
	local bad = {}
	if record.shorted > 0 then
		table.insert(bad, `{record.shorted} short`)
	end
	if record.duds > 0 then
		table.insert(bad, `{record.duds} dud`)
	end
	if record.noShows > 0 then
		table.insert(bad, `{record.noShows} no-show`)
	end
	if (record.scams or 0) > 0 then
		table.insert(bad, `ran off with your money {if record.scams == 1 then "once" else `{record.scams} times`}`)
	end
	if record.orders == 0 then
		return `Never handed anything over: {table.concat(bad, ", ")}`
	end
	local orders = `{record.orders} {if record.orders == 1 then "pickup" else "pickups"}`
	return if #bad == 0 then `{orders}, all good` else `{orders}: {table.concat(bad, ", ")}`
end

-- Writes a collection's outcome into the player's record with that vendor.
function Vendors.note(record: Record, outcome: Outcome, now: number): Record
	if outcome ~= "noShow" and outcome ~= "scam" then
		record.orders += 1
	end
	if outcome == "short" then
		record.shorted += 1
	elseif outcome == "dud" then
		record.duds += 1
	elseif outcome == "noShow" then
		record.noShows += 1
	elseif outcome == "scam" then
		record.scams = (record.scams or 0) + 1
	end
	record.at = now
	return record
end

return Vendors
