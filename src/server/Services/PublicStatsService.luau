--!strict
-- What anyone can look up about a player, whichever server they're in: the Ranks app's search (an
-- exact Roblox username) and its top 100 by contracts delivered.
--
-- Each player has a small public record of their own, apart from their save (data store
-- Config.PublicStats.StatsStore, key User_<id>: rank, Street Rep, contracts), and their contracts in an
-- ordered store (BoardStore, key <id>), which the top 100 is read from. The ordered store is in the
-- shape Roblox's own Friends and Global leaderboard tabs want, so it can be registered for them in
-- Creator Hub. Cash, bounty, evidence and stashes never go in either.
--
-- Someone with Settings' "show my stats" switch off (Data.phone.listed) is taken off the board,
-- and their record says only that they're private. Someone who hasn't played since there were
-- public records is read from their save instead.
--
-- Studio playtests keep both stores in memory, like the saves (PlayerDataService.isMock).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataService = require(script.Parent.PlayerDataService)

local CFG = Config.PublicStats

export type Record = { hidden: boolean, rank: string?, streetRep: number?, contracts: number? }

type Backend = {
	get: (userId: number) -> Record?,
	set: (userId: number, record: Record) -> (),
	-- the player's place on the board: their contracts, or nil to take them off it
	score: (userId: number, contracts: number?) -> (),
	-- the best of the board, best first
	top: () -> { { userId: number, contracts: number } },
	-- whether there's room to read more without starving the saves
	canRead: () -> boolean,
}

local PublicStatsService = {}

---------------------------------------------------------------------------------------------------
-- The stores
---------------------------------------------------------------------------------------------------

local function memoryBackend(): Backend
	local records: { [number]: Record } = {}
	local scores: { [number]: number } = {}
	return {
		get = function(userId)
			return records[userId]
		end,
		set = function(userId, record)
			records[userId] = record
		end,
		score = function(userId, contracts)
			scores[userId] = contracts :: number
		end,
		top = function()
			local list = {}
			for userId, contracts in scores do
				if contracts > 0 then
					table.insert(list, { userId = userId, contracts = contracts })
				end
			end
			table.sort(list, function(a, b)
				return if a.contracts ~= b.contracts then a.contracts > b.contracts else a.userId < b.userId
			end)
			return table.move(list, 1, math.min(#list, CFG.BoardSize), 1, {})
		end,
		canRead = function()
			return true
		end,
	}
end

local function storeBackend(): Backend
	local stats = DataStoreService:GetDataStore(CFG.StatsStore)
	local board = DataStoreService:GetOrderedDataStore(CFG.BoardStore)
	return {
		get = function(userId)
			return (stats:GetAsync(`User_{userId}`)) :: any
		end,
		set = function(userId, record)
			stats:SetAsync(`User_{userId}`, record, { userId })
		end,
		score = function(userId, contracts)
			if contracts then
				board:SetAsync(tostring(userId), contracts)
			else
				board:RemoveAsync(tostring(userId))
			end
		end,
		top = function()
			local list = {}
			-- (players who have never delivered are in the store for Roblox's tabs, not for this)
			for _, entry in board:GetSortedAsync(false, CFG.BoardSize, 1):GetCurrentPage() do
				local userId = tonumber(entry.key)
				if userId then
					table.insert(list, { userId = userId, contracts = entry.value })
				end
			end
			return list
		end,
		canRead = function()
			return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetAsync) > CFG.BudgetReserve
		end,
	}
end

local backend: Backend = if PlayerDataService.isMock() then memoryBackend() else storeBackend()

---------------------------------------------------------------------------------------------------
-- Publishing
---------------------------------------------------------------------------------------------------

type Published = { at: number, stats: string, score: number?, listed: boolean }

-- what was last written for each player here (at = -math.huge: nothing yet)
local published: { [Player]: Published } = {}
-- writes on their way, so a closing server can wait for them
local writing = 0

-- The public side of a save.
local function recordOf(data: PlayerDataService.Data): Record
	if (data.phone :: any).listed == false then
		return { hidden = true }
	end
	return { hidden = false, rank = data.rank, streetRep = data.streetRep, contracts = data.contractsDone }
end

-- Writes the player's record and board score if they've changed.
local function publish(player: Player)
	local data = PlayerDataService.get(player)
	-- (test players in Studio have negative ids)
	if not data or player.UserId <= 0 then
		return
	end
	local record = recordOf(data)
	local before = published[player]
	local stats = `{record.hidden}|{record.rank}|{record.streetRep}|{record.contracts}`
	local score = record.contracts
	local now: Published = { at = os.clock(), stats = stats, score = score, listed = not record.hidden }
	published[player] = now
	local userId = player.UserId
	local function write(what: () -> ())
		writing += 1
		task.spawn(function()
			local ok, err = pcall(what)
			writing -= 1
			if not ok then
				warn("[PublicStatsService] couldn't save public stats:", err)
				-- (whatever was written is in doubt: the next round writes it all again)
				now.stats, now.score = "", -1
			end
		end)
	end
	if not before or before.stats ~= stats then
		write(function()
			backend.set(userId, record)
		end)
	end
	if not before or before.score ~= score then
		write(function()
			backend.score(userId, score)
		end)
	end
end

---------------------------------------------------------------------------------------------------
-- Looking up
---------------------------------------------------------------------------------------------------

type Name = { name: string, displayName: string }

local names: { [number]: Name } = {}
local ids: { [string]: { id: number?, at: number } } = {}
local records: { [number]: { record: Record?, at: number } } = {}
local lastSearch: { [Player]: number } = {}

-- Keeps a cache from growing for as long as the server runs.
local function trim(cache: { [any]: any })
	local size = 0
	for _ in cache do
		size += 1
	end
	if size > 1000 then
		table.clear(cache)
	end
end

-- Fills in `names` for these users. Errors if Roblox can't be reached.
local function learnNames(userIds: { number })
	local unknown = {}
	for _, userId in userIds do
		local here = Players:GetPlayerByUserId(userId)
		if here then
			names[userId] = { name = here.Name, displayName = here.DisplayName }
		elseif not names[userId] then
			table.insert(unknown, userId)
		end
	end
	if #unknown > 0 then
		for _, info in UserService:GetUserInfosByUserIdsAsync(unknown) do
			names[info.Id] = { name = info.Username, displayName = info.DisplayName }
		end
	end
end

-- The user id behind a username, or nil if there's no such account. Errors if Roblox can't be
-- reached.
local function idOf(name: string): number?
	local key = string.lower(name)
	for _, player in Players:GetPlayers() do
		if string.lower(player.Name) == key then
			return player.UserId
		end
	end
	local known = ids[key]
	if known and os.clock() - known.at < CFG.NameSeconds then
		return known.id
	end
	local ok, result = pcall(function()
		return Players:GetUserIdFromNameAsync(name)
	end)
	if not ok and not string.find(string.lower(tostring(result)), "unknown user", 1, true) then
		error(result, 0)
	end
	trim(ids)
	ids[key] = { id = if ok then result else nil, at = os.clock() }
	return if ok then result else nil
end

-- The player's public record, or nil if they've never played. Errors if it can't be read.
local function read(userId: number): Record?
	local here = Players:GetPlayerByUserId(userId)
	local data = here and PlayerDataService.get(here)
	if data then
		return recordOf(data)
	end
	local known = records[userId]
	if known and os.clock() - known.at < CFG.CacheSeconds then
		return known.record
	end
	if not backend.canRead() then
		error("busy", 0)
	end
	local record = backend.get(userId)
	if not record then
		local save = PlayerDataService.peek(userId)
		record = if save then recordOf(save) else nil
	end
	trim(records)
	records[userId] = { record = record, at = os.clock() }
	return record
end

local function fail(message: string): Types.PlayerLookup
	return { ok = false, message = message }
end

-- Looks someone up for `player`: by exact username, or by user id (from the top 100).
function PublicStatsService.find(player: Player, query: unknown): Types.PlayerLookup
	local now = os.clock()
	if now - (lastSearch[player] or -math.huge) < CFG.Cooldown then
		return fail("Slow down a little, then try again.")
	end
	local name: string? = nil
	if typeof(query) == "string" and #query <= 60 then
		name = string.match(query, "^%s*@?([%w_]+)%s*$")
	end
	local byId = typeof(query) == "number" and query % 1 == 0 and query > 0 and query < 2 ^ 53
	if not byId and (not name or #name < 3 or #name > 20) then
		return fail("Type an exact Roblox username, not a display name.")
	end
	lastSearch[player] = now
	local ok, result = pcall(function(): Types.PlayerLookup
		local userId = if name then idOf(name) else query :: number
		if not userId then
			return fail(`There's no Roblox account called {name}.`)
		end
		local record = read(userId)
		learnNames({ userId })
		local who = names[userId]
		if not who then
			return fail("That account isn't there any more.")
		elseif not record then
			return fail(`{who.name} hasn't played Syndicate City yet.`)
		elseif record.hidden and userId ~= player.UserId then
			return fail(`{who.name} keeps their stats private.`)
		end
		local data = if record.hidden then PlayerDataService.get(player) else nil
		return {
			ok = true,
			profile = {
				userId = userId,
				name = who.name,
				displayName = who.displayName,
				-- (your own, when you're hidden: from your save, for your eyes only)
				rank = if data then data.rank else record.rank or "courier",
				streetRep = if data then data.streetRep else record.streetRep or 0,
				contracts = if data then data.contractsDone else record.contracts or 0,
				hidden = record.hidden,
			},
		}
	end)
	if not ok then
		return fail("No signal. Try again in a moment.")
	end
	return result
end

---------------------------------------------------------------------------------------------------
-- The top 100
---------------------------------------------------------------------------------------------------

local board: { Types.BoardEntry } = {}
local boardAt = -math.huge
local boardLoaded = false
local refreshing = false

local function refreshBoard()
	refreshing = true
	local ok, err = pcall(function()
		local top = backend.top()
		local userIds = {}
		for _, entry in top do
			if entry.contracts > 0 then
				table.insert(userIds, entry.userId)
			end
		end
		learnNames(userIds)
		local list: { Types.BoardEntry } = {}
		for _, entry in top do
			local who = names[entry.userId]
			if entry.contracts > 0 and who then
				table.insert(list, { userId = entry.userId, name = who.name, displayName = who.displayName, contracts = entry.contracts })
			end
		end
		board, boardLoaded = list, true
	end)
	if not ok then
		warn("[PublicStatsService] couldn't read the top 100:", err)
	end
	-- (after a failure too: the list that's there stays up, and it's tried again next time round)
	boardAt = os.clock()
	refreshing = false
end

-- The top 100 as `player` sees it. Read again at most every Config.PublicStats.BoardSeconds.
function PublicStatsService.top(player: Player): Types.BoardView
	if os.clock() - boardAt >= (if boardLoaded then CFG.BoardSeconds else 15) and not refreshing then
		refreshBoard()
	end
	local waited = os.clock()
	while refreshing and os.clock() - waited < 10 do
		task.wait(0.1)
	end
	-- someone here who has just hidden their stats comes off at once
	local entries = {}
	for _, entry in board do
		local here = Players:GetPlayerByUserId(entry.userId)
		local data = here and PlayerDataService.get(here)
		if not data or not recordOf(data).hidden then
			table.insert(entries, entry)
		end
	end
	local own = PlayerDataService.get(player)
	return { ok = boardLoaded, entries = entries, hidden = own ~= nil and recordOf(own).hidden }
end

---------------------------------------------------------------------------------------------------
-- Tests
---------------------------------------------------------------------------------------------------

-- Puts someone in the stores (Studio's are in memory). Tests only.
function PublicStatsService.debugSeed(userId: number, name: string, record: Record?)
	assert(PlayerDataService.isMock(), "only with Studio's in-memory stores")
	names[userId] = { name = name, displayName = name }
	ids[string.lower(name)] = { id = userId, at = math.huge }
	records[userId] = nil
	backend.set(userId, record :: Record)
	backend.score(userId, if record then record.contracts else nil)
end

-- Publishes the player now, and reads what's stored for them. Tests only.
function PublicStatsService.debugPublish(player: Player): (Record?, number?)
	publish(player)
	local score = nil
	for _, entry in backend.top() do
		if entry.userId == player.UserId then
			score = entry.contracts
		end
	end
	return backend.get(player.UserId), score
end

-- Forgets the search cooldown and the board that's been read. Tests only.
function PublicStatsService.debugRefresh(player: Player)
	lastSearch[player] = nil
	boardAt = -math.huge
end

function PublicStatsService.init()
	PlayerDataService.onLoaded(function(player)
		-- (after the other services have brought the save's rank up to date)
		task.wait(1)
		publish(player)
	end)
	PlayerDataService.onLeaving(function(player)
		publish(player)
		published[player], lastSearch[player] = nil, nil
	end)
	Remotes.func("FindPlayer").OnServerInvoke = PublicStatsService.find
	Remotes.func("GetTopPlayers").OnServerInvoke = PublicStatsService.top

	task.spawn(function()
		while true do
			task.wait(2)
			for player, last in published do
				local data = PlayerDataService.get(player)
				local age = os.clock() - last.at
				-- hiding or showing your stats shouldn't wait for the next round (but the store
				-- takes a write to the same key only every six seconds)
				local switched = data ~= nil and recordOf(data).hidden == last.listed
				if age >= CFG.PublishSeconds or (switched and age >= 7) then
					publish(player)
				end
			end
		end
	end)
	if not PlayerDataService.isMock() then
		game:BindToClose(function()
			local started = os.clock()
			task.wait(1)
			while writing > 0 and os.clock() - started < 20 do
				task.wait(0.2)
			end
		end)
	end
end

return PublicStatsService
