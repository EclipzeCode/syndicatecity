--!strict
-- The game owner's controls (the phone's Admin app): set the smuggler rank of anyone in the server,
-- and give them money. Who counts as an admin is Config.Admin.UserIds, checked here on every
-- call; the app only appears for them, but hiding it isn't what keeps anyone out.
--
-- What's done is printed to the server's log, and money goes through EconomyService as "admin".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Progression = require(script.Parent.Parent.Jobs.Progression)
local EconomyService = require(script.Parent.EconomyService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)

local CFG = Config.Admin

export type AdminRow = { userId: number, name: string, displayName: string, rank: string, streetRep: number, dirty: number, clean: number }

local AdminService = {}

local notice = Remotes.event("Notice")

function AdminService.isAdmin(userId: number): boolean
	return table.find(CFG.UserIds, userId) ~= nil
end

local function money(amount: number): string
	local text = string.reverse(string.format("%d", amount))
	return "$" .. (string.gsub(string.reverse((string.gsub(text, "(%d%d%d)", "%1,"))), "^,", ""))
end

local function setRank(target: Player, rankId: unknown): (boolean, string?)
	local rank = if typeof(rankId) == "string" then Progression.get(rankId) else nil
	if not rank then
		return false, "There's no such rank"
	end
	-- (the Street Rep goes with it: a rank is worked out from that as well, so too much of it
	-- would promote them again)
	if not ProgressionService.setRank(target, rank.Id) then
		return false, "Their save is still loading"
	end
	notice:FireClient(target, "admin", `Your rank is now {rank.Name}.`)
	return true, nil
end

local function give(target: Player, amount: unknown, currency: unknown): (boolean, string?)
	if currency ~= "clean" and currency ~= "dirty" then
		return false, "Bank or cash?"
	end
	if typeof(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < 1 or amount > CFG.MaxGive then
		return false, `Between $1 and {money(CFG.MaxGive)}`
	end
	if not EconomyService.grant(target, currency, amount, "admin") then
		return false, "Their save is still loading"
	end
	notice:FireClient(target, "admin", `You've been given {money(amount)} {if currency == "clean" then "in the bank" else "in cash"}.`)
	return true, nil
end

-- Does `action` to the player with `userId`: ("rank", rank id) or ("money", amount, "clean" | "dirty").
function AdminService.act(admin: Player, action: unknown, userId: unknown, value: unknown, extra: unknown): (boolean, string?)
	if not AdminService.isAdmin(admin.UserId) then
		return false, "Not allowed"
	end
	local target = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if not target then
		return false, "They've left"
	end
	local ok, err = false, "Unknown action" :: string?
	if action == "rank" then
		ok, err = setRank(target, value)
	elseif action == "money" then
		ok, err = give(target, value, extra)
	end
	if ok then
		print(`[Admin] {admin.Name}: {action} {value} {extra or ""} -> {target.Name} ({target.UserId})`)
	end
	return ok, err
end

-- Everyone in the server, for the app; nil for anyone who isn't an admin.
function AdminService.view(admin: Player): { players: { AdminRow } }?
	if not AdminService.isAdmin(admin.UserId) then
		return nil
	end
	local rows: { AdminRow } = {}
	for _, player in Players:GetPlayers() do
		if PlayerDataService.get(player) then
			table.insert(rows, {
				userId = player.UserId,
				name = player.Name,
				displayName = player.DisplayName,
				rank = ProgressionService.rank(player).Id,
				streetRep = ProgressionService.streetRep(player),
				dirty = EconomyService.balance(player, "dirty"),
				clean = EconomyService.balance(player, "clean"),
			})
		end
	end
	table.sort(rows, function(a, b)
		return string.lower(a.name) < string.lower(b.name)
	end)
	return { players = rows }
end

function AdminService.init()
	Remotes.func("GetAdmin").OnServerInvoke = function(player: Player)
		return AdminService.view(player)
	end
	Remotes.func("AdminAction").OnServerInvoke = function(player: Player, action: unknown, userId: unknown, value: unknown, extra: unknown)
		return AdminService.act(player, action, userId, value, extra)
	end
end

return AdminService
