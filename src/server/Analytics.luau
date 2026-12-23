--!strict
-- Custom analytics events, for balancing the police side of the game from real play (Roblox's
-- AnalyticsService custom events; money already goes to its economy events through
-- EconomyService). Each event has a name, a number and up to three text fields:
--   CaseBand          the file moved into another band: value = band (1 Quiet .. 4 Warrant), field = its name
--   Arrest            value 1; field = how it ended: "fine", "interview" or "recapture"
--   Interrogation     value = sentence in seconds (0 when they walk); fields = choice, "walked" / "sentenced"
--   Jailed            value = seconds to serve
--   JailEscape        value 1; field = "caught" or "out"
--   JailBreakout      value = what it cost; field = "fee" or "debt" (or "declined", value 0)
--   JailServed        value 1
--   InsiderHired      value = what it cost
--   LeadKilled        value = what it cost; field = "gone" or "caught"
--   ItemUsed          value 1; field = the item (fake plates, disguise, jerry can, burner)
--   RunEnded          value = seconds since the job was taken; fields = "delivered", "failed", "busted",
--                     "canceled" or "left", the job's size ("first": the guided one), its tier
--   NextJob           value = seconds from one run's end to taking the next job; fields = how that
--                     run ended, the next job's size
--   SessionJobs       on leaving: value = contracts delivered this session; fields = rank, "mid-run"
--                     or "between runs"
--   RunBonuses        on delivery: value = bonuses earned (0 to 3); fields = which ("fast+unseen"), the
--                     cargo's rule ("plain": none), the job's size
--   StreakEnded       value = what was in the hot streak's pot; fields = collected at the "bank" or
--                     "pad", or lost: "busted", "cargo", "skim" or "quit"; deliveries in a row
--   Surprise          value 1; fields = "reroute", "chase" or "offer"; how it went: "sent" (reroute);
--                     "escaped", "disabled", "safe", "caught", "missed", "police" or "gone" (chase);
--                     "sold", "declined" or "ignored" (offer)
--   PartnerJoined     value 1 (on the host); fields = the host's rank, the partner's
--   PartnerDeclined   value 1 (on the host); field = "declined" or "ignored"
--   PartnerPaid       value = the partner's pay; fields = "paid", or why not ("away", "ride", "limit"),
--                     the job's size, its tier
--   PartnerSplit      value = deliveries together (on the host); field = why: "host", "partner",
--                     "own job", "jailed", "idle" or "left"
--   HideoutBought, HideoutSold, HideoutUpgrade   value = the money; fields = the kind, the upgrade
--   HideoutRaid       value = cash lost; fields = the kind, "found" or "empty"
--   Sting             value = the thanks paid; fields = "sprung", "walked" or "dodged", its signs
--   StashFound        value = cash lost; fields = the kind of stash, "police" or "thief"
--   OutfitFounded     value = the fee (OutfitJoined and OutfitLeft: 1; field = how)
--   OutfitOp          value = loads signed up for; field = the size of the job
--   OutfitLoad        value = what its driver was promised; fields = "member" or "outside", "done" or "late"
--   OutfitConfession  value = what the police paid for it
--   FrontFilled       value = cash put in the till; field = its pace
--   PlayerKnockout    value = cash taken; fields = the winner's rank, the loser's
--   CargoRobbed       value = what it's worth now; fields = its tier ("back": its runner got it back), the size
--   LookBought        value = the price; field = the look (Shared/Looks)
--   CarBought         value = the price; field = the car, boat or plane
--   Feat              value 1; field = the feat finished (Shared/Feats)
--   Robbery           value = what was taken; fields = the kind of spot, where, "quiet" or "alarm"
-- Every event also goes on a short list kept here, so tests can see what was logged.

local AnalyticsService = game:GetService("AnalyticsService")

export type Event = { player: Player, name: string, value: number, fields: { string } }

local Analytics = {}

local RECENT_SIZE = 100
local recent: { Event } = {}

-- told about every event as it's logged (FeatService)
local listeners: { (player: Player, name: string, value: number, fields: { string }) -> () } = {}

local FIELD_KEYS = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
}

function Analytics.event(player: Player, name: string, value: number?, fields: { string }?)
	local event: Event = { player = player, name = name, value = value or 1, fields = fields or {} }
	table.insert(recent, event)
	if #recent > RECENT_SIZE then
		table.remove(recent, 1)
	end
	local custom: { [string]: string } = {}
	for i, field in event.fields do
		if FIELD_KEYS[i] then
			custom[FIELD_KEYS[i]] = field
		end
	end
	for _, listener in listeners do
		task.spawn(listener, player, name, event.value, event.fields)
	end
	-- never let analytics get in the way of the game
	task.spawn(pcall, function()
		AnalyticsService:LogCustomEvent(player, name, event.value, custom)
	end)
end

function Analytics.onEvent(listener: (player: Player, name: string, value: number, fields: { string }) -> ())
	table.insert(listeners, listener)
end

-- The events logged so far (the last RECENT_SIZE), newest last; only those named `name` if
-- given. Tests only.
function Analytics.debugRecent(name: string?): { Event }
	local out = {}
	for _, event in recent do
		if not name or event.name == name then
			table.insert(out, event)
		end
	end
	return out
end

return Analytics
