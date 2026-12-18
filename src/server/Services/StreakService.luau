--!strict
-- The hot streak (Config.Runs.Streak): from the second delivery in a row, each job adds a share of
-- its pay to a pot. The player collects it at the bank or at their own crash pad's door, with no
-- cargo on them and no police after them, and that starts a new streak. An arrest, lost cargo or a
-- caught skim empties it.
--
-- The streak is in the save (Data.streak), so it's still there next time, unless the player quits
-- while wanted or carrying cargo. A server shutting down never costs anyone their pot.
--
-- JobService reports deliveries and losses. The Streak and StreakPot player attributes mirror the
-- save for the screens (client: RunTrackerController, StreakController, BankApp).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Analytics = require(script.Parent.Parent.Analytics)
local Crew = require(script.Parent.Parent.Jobs.Crew)
local BankService = require(script.Parent.BankService)
local EconomyService = require(script.Parent.EconomyService)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)

export type Loss = "busted" | "cargo" | "skim" | "quit"

local WHY: { [Loss]: string } = {
	busted = "The arrest",
	cargo = "Losing the cargo",
	skim = "Getting caught skimming",
	quit = "Quitting",
}

local StreakService = {}

local notice = Remotes.event("Notice")
-- set once the server starts closing: players leave then through no fault of their own
local closing = false

local function mirror(player: Player)
	local data = PlayerDataService.get(player)
	if data then
		player:SetAttribute("Streak", data.streak.count)
		player:SetAttribute("StreakPot", data.streak.pot)
	end
end

-- Counts a delivery that went well, paying `pay`. Returns what it added to the pot.
function StreakService.delivered(player: Player, pay: number): number
	local data = PlayerDataService.get(player)
	if not data or not Config.Runs.Streak.Enabled then
		return 0
	end
	local streak = data.streak
	streak.count += 1
	local added = RunRules.streakPay(streak.count, pay)
	streak.pot += added
	mirror(player)
	return added
end

-- Ends the player's streak and empties the pot. Returns what was in it.
function StreakService.lose(player: Player, why: Loss): number
	local data = PlayerDataService.get(player)
	if not data then
		return 0
	end
	local streak = data.streak
	local count, pot = streak.count, streak.pot
	streak.count, streak.pot = 0, 0
	mirror(player)
	if pot > 0 then
		notice:FireClient(player, "streakLost", `{WHY[why]} cost you the ${pot} in your pot.`)
		Analytics.event(player, "StreakEnded", pot, { why, tostring(count) })
	end
	return pot
end

-- Where the player could collect now: "bank", "pad" (their own, with the rent paid), or nil.
local function collectPoint(player: Player): string?
	if BankService.isNearBank(player) then
		return "bank"
	end
	local data = PlayerDataService.get(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not data or not root or not root:IsA("BasePart") or not Crew.rented(data.crashPad, os.time()) then
		return nil
	end
	for _, door in CollectionService:GetTagged(Config.Tags.CrashPad) do
		if door:IsA("BasePart") and door.Name == data.crashPad.place and (door.Position - root.Position).Magnitude <= Config.Crew.StashReach then
			return "pad"
		end
	end
	return nil
end

-- Pays the pot out as dirty cash and starts a new streak. Returns ok and how much, or false and
-- why not.
function StreakService.collect(player: Player): (boolean, number | string)
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	local streak = data.streak
	if streak.pot <= 0 then
		return false, "There's nothing in your pot yet"
	end
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	local at = collectPoint(player)
	if not at then
		return false, "Collect at the bank or your crash pad"
	end
	if HeatService.isWanted(player) then
		return false, "Lose the police first"
	end
	if player:GetAttribute("HasCargo") then
		return false, "Drop off your cargo first"
	end
	local count, pot = streak.count, streak.pot
	streak.count, streak.pot = 0, 0
	EconomyService.grant(player, "dirty", pot, "streak")
	mirror(player)
	Analytics.event(player, "StreakEnded", pot, { at, tostring(count) })
	return true, pot
end

-- The player quit with something at stake: the pot's gone, unless the server is closing.
function StreakService.quit(player: Player)
	if not closing then
		StreakService.lose(player, "quit")
	end
end

-- The player is leaving: quitting on the police or with cargo aboard costs the pot.
-- (Read from the attributes: HeatService and JobService may have forgotten the player already.)
local function onLeaving(player: Player)
	if player:GetAttribute("Wanted") or player:GetAttribute("HasCargo") then
		StreakService.quit(player)
	end
end

function StreakService.init()
	PlayerDataService.onLoaded(function(player)
		mirror(player)
	end)
	PlayerDataService.onLeaving(onLeaving)
	game:BindToClose(function()
		closing = true
	end)
	Remotes.func("CollectStreak").OnServerInvoke = function(player: Player)
		return StreakService.collect(player)
	end
end

-- Studio test hooks (see Tools.ServerTestsRuns).
function StreakService.debugSet(player: Player, count: number, pot: number)
	local data = PlayerDataService.get(player)
	if data then
		data.streak.count, data.streak.pot = count, pot
		mirror(player)
	end
end

-- As if the player had left, with the server shutting down or not.
function StreakService.debugLeave(player: Player, shutdown: boolean)
	local was = closing
	closing = shutdown
	onLeaving(player)
	closing = was
end

return StreakService
