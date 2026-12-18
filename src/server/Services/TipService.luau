--!strict
-- Shows each first-time tip (server/Tips: what they say and when they're due) once per player, ever:
-- the ones a player has had are in their save (Data.tips). A tip arrives as a phone notification
-- (the "Tip" event; client: PhoneController). Tips wait while the guided first job is on
-- (GuideService) or the player is in the interview room, and keep Config.Tips.GapSeconds apart.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Tips = require(script.Parent.Parent.Tips)
local GuideService = require(script.Parent.GuideService)
local HeatService = require(script.Parent.HeatService)
local InterrogationService = require(script.Parent.InterrogationService)
local JailService = require(script.Parent.JailService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)

local CFG = Config.Tips
local CHECK_SECONDS = 0.5

local tipEvent = Remotes.event("Tip")

local TipService = {}

-- when each player was last arrested and last shown a tip, and since when each tip has been due
-- (all os.clock())
local bustedAt: { [Player]: number } = {}
local shownAt: { [Player]: number } = {}
local dueSince: { [Player]: { [string]: number } } = {}
local paused = false

local function stateOf(player: Player, data: PlayerDataService.Data, now: number): Tips.State
	return {
		heat = HeatService.getHeat(player),
		wanted = HeatService.isWanted(player),
		jailed = JailService.isJailed(player),
		busted = bustedAt[player] ~= nil and now - bustedAt[player] < CFG.ArrestSeconds,
		dirtyCash = data.dirtyCash,
		contracts = data.contractsDone,
		streakPot = data.streak.pot,
	}
end

-- Shows the player the next tip that's due, if any. Returns its id.
local function check(player: Player, now: number): string?
	local data = PlayerDataService.get(player)
	if not data or GuideService.isActive(player) or InterrogationService.isInterrogating(player) then
		dueSince[player] = nil
		return nil
	end
	local since = dueSince[player] or {}
	dueSince[player] = since
	local state = stateOf(player, data, now)
	local ready: Tips.Tip? = nil
	for _, tip in Tips.List do
		if data.tips[tip.id] or not tip.when(state) then
			since[tip.id] = nil
			continue
		end
		since[tip.id] = since[tip.id] or now
		if not ready and now - since[tip.id] >= tip.after then
			ready = tip
		end
	end
	if not ready or now - (shownAt[player] or -math.huge) < CFG.GapSeconds then
		return nil
	end
	data.tips[ready.id] = true
	shownAt[player] = now
	tipEvent:FireClient(player, { title = ready.title, body = ready.body, app = ready.app, appName = ready.appName })
	return ready.id
end

-- Checks the player as if it were `now`. Tests only.
function TipService.debugCheck(player: Player, now: number): string?
	return check(player, now)
end

-- Forgets the tips the player has had. Tests only.
function TipService.debugReset(player: Player)
	local data = PlayerDataService.get(player)
	if data then
		data.tips = {}
	end
	bustedAt[player], shownAt[player], dueSince[player] = nil, nil, nil
end

-- Stops (or restarts) tips showing on their own. Tests only.
function TipService.debugPause(on: boolean)
	paused = on
end

function TipService.init()
	PoliceService.onBust(function(player)
		bustedAt[player] = os.clock()
	end)
	PlayerDataService.onLeft(function(player)
		bustedAt[player], shownAt[player], dueSince[player] = nil, nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			if not paused then
				for _, player in Players:GetPlayers() do
					check(player, os.clock())
				end
			end
		end
	end)
end

return TipService
