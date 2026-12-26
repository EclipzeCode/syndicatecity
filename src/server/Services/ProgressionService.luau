--!strict
-- Each player's Street Rep and smuggler rank (v0.4), kept in their save (PlayerDataService) and
-- mirrored to the StreetRep and Rank player attributes for the phone. The rules are in
-- Jobs/Progression; Config.Progression has the numbers.
--
-- Also the leaderboard: each player's leaderstats show how many contracts they've delivered
-- (Data.contractsDone), their bounty (BountyService fills it in) and their rank. Ranks show in text
-- chat too (client: ChatRankController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerDataService = require(script.Parent.PlayerDataService)
local Progression = require(script.Parent.Parent.Jobs.Progression)

local ProgressionService = {}

-- the tests switch the testers' rank off while they reload saves
local testerRankPaused = false

local function contractsStat(player: Player): IntValue
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local contracts = Instance.new("IntValue")
		contracts.Name = "Contracts"
		contracts.Parent = stats
		local bounty = Instance.new("IntValue")
		bounty.Name = "Bounty"
		bounty.Parent = stats
		local rank = Instance.new("StringValue")
		rank.Name = "Rank"
		rank.Parent = stats
		stats.Parent = player
	end
	return (stats :: Instance):FindFirstChild("Contracts") :: IntValue
end

local function mirror(player: Player, streetRep: number, rank: string)
	player:SetAttribute("StreetRep", streetRep)
	player:SetAttribute("Rank", rank)
	contractsStat(player)
	local stat = (player:FindFirstChild("leaderstats") :: Instance):FindFirstChild("Rank") :: StringValue?
	local held = Progression.get(rank)
	if stat then
		stat.Value = if held then held.Name else rank
	end
end

-- Counts a delivered contract (the leaderboard). Returns the new total.
function ProgressionService.contractDone(player: Player): number
	local data = PlayerDataService.get(player)
	if not data then
		return 0
	end
	data.contractsDone += 1
	contractsStat(player).Value = data.contractsDone
	return data.contractsDone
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

-- What their rank adds to a contract's pay (0.1: 10%).
function ProgressionService.payBonus(player: Player): number
	return (Config.Progression.PayBonus :: any)[ProgressionService.rank(player).Id] or 0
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

-- Puts the player at `rankId`, up or down, with the Street Rep it starts at (AdminService). False if
-- there's no such rank or their save isn't loaded.
function ProgressionService.setRank(player: Player, rankId: string): boolean
	local data = PlayerDataService.get(player)
	local rank = Progression.get(rankId)
	if not data or not rank then
		return false
	end
	data.streetRep, data.rank = rank.StreetRep, rank.Id
	mirror(player, data.streetRep, data.rank)
	return true
end

-- Switches the testers' rank (Config.Debug.TesterRank) off or back on. Tests only.
function ProgressionService.debugPauseTesterRank(paused: boolean)
	testerRankPaused = paused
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
		-- testers start high enough to try every job size (Config.Debug.TesterRank)
		local testers = Config.Debug.TestBankroll.UserIds
		if Config.Debug.TesterRank and not testerRankPaused and table.find(testers, player.UserId) then
			data.rank = Progression.higher(data.rank, Config.Debug.TesterRank)
		end
		mirror(player, data.streetRep, data.rank)
		contractsStat(player).Value = data.contractsDone
	end)
end

return ProgressionService
