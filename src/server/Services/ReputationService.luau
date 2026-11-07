--!strict
-- Each player's reputation with each syndicate, kept in their save (PlayerDataService) and
-- mirrored to Rep_<syndicate id> player attributes so the phone can show it. The rules for how
-- much a job earns or costs are in Jobs/Reputation.

local PlayerDataService = require(script.Parent.PlayerDataService)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local Reputation = require(script.Parent.Parent.Jobs.Reputation)

local ReputationService = {}

local function attribute(syndicateId: string): string
	return `Rep_{syndicateId}`
end

function ReputationService.get(player: Player, syndicateId: string): number
	local data = PlayerDataService.get(player)
	return if data then data.reputation[syndicateId] or 0 else 0
end

-- Changes a player's reputation with a syndicate and returns the change actually made (the
-- score stays within Config.Reputation's Min and Max). 0 if the save isn't loaded.
function ReputationService.add(player: Player, syndicateId: string, delta: number): number
	local data = PlayerDataService.get(player)
	if not data or not Syndicates.get(syndicateId) then
		return 0
	end
	local before = data.reputation[syndicateId] or 0
	local after = Reputation.clamp(before + delta)
	data.reputation[syndicateId] = after
	player:SetAttribute(attribute(syndicateId), after)
	return after - before
end

function ReputationService.init()
	PlayerDataService.onLoaded(function(player, data)
		for _, syndicate in Syndicates.List do
			player:SetAttribute(attribute(syndicate.id), data.reputation[syndicate.id] or 0)
		end
	end)
end

return ReputationService
