--!strict
-- Each player's Street Rep and smuggler rank (v0.4), kept in their save (PlayerDataService) and
-- mirrored to the StreetRep and Rank player attributes for the phone. The rules are in
-- Jobs/Progression; Config.Progression has the numbers.

local PlayerDataService = require(script.Parent.PlayerDataService)
local Progression = require(script.Parent.Parent.Jobs.Progression)

local ProgressionService = {}

local function mirror(player: Player, streetRep: number, rank: string)
	player:SetAttribute("StreetRep", streetRep)
	player:SetAttribute("Rank", rank)
end

function ProgressionService.streetRep(player: Player): number
	local data = PlayerDataService.get(player)
	return if data then data.streetRep else 0
end

-- The rank the player holds (Courier until their save loads).
function ProgressionService.rank(player: Player): Progression.Rank
	local data = PlayerDataService.get(player)
	return Progression.current(if data then data.streetRep else 0, if data then data.rank else nil)
end

-- Whether the player holds `rankId` or better.
function ProgressionService.hasRank(player: Player, rankId: string): boolean
	return Progression.atLeast(ProgressionService.rank(player).Id, rankId)
end

-- Adds Street Rep (negative takes it away, never below 0; the rank reached stays). Returns the
-- change actually made and the new rank if this reached one, else nil.
function ProgressionService.add(player: Player, delta: number): (number, Progression.Rank?)
	local data = PlayerDataService.get(player)
	if not data then
		return 0, nil
	end
	local before = data.streetRep
	local was = data.rank
	data.streetRep = Progression.clamp(before + delta)
	data.rank = Progression.current(data.streetRep, data.rank).Id
	mirror(player, data.streetRep, data.rank)
	local promoted = if data.rank ~= was then Progression.get(data.rank) else nil
	return data.streetRep - before, promoted
end

-- Puts the player back to `streetRep` and `rank` exactly, demotions included. Tests only.
function ProgressionService.debugSet(player: Player, streetRep: number, rank: string)
	local data = PlayerDataService.get(player)
	if data then
		data.streetRep = streetRep
		data.rank = rank
		mirror(player, streetRep, rank)
	end
end

function ProgressionService.init()
	PlayerDataService.onLoaded(function(player, data)
		data.rank = Progression.current(data.streetRep, data.rank).Id
		mirror(player, data.streetRep, data.rank)
	end)
end

return ProgressionService
