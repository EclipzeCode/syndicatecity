--!strict
-- Personal bests (Config.Bests, rules in Shared/Bests): the best time on each route by kind of
-- job, the biggest payout, the longest streak and the fastest escape from a rival chase. They're
-- kept in the save (Data.bests) and told to JobService, which asks after every delivery how it
-- measured up (setBestsHook) and passes that on with the "delivered" update; SurpriseService
-- reports escapes. The Ranks app reads the card ("GetBests").
--
-- Friends: each best also goes in an ordered data store keyed by user id (one store per route,
-- one each for the rest), the shape Roblox's friends leaderboards use. A player's friends who
-- have played (Player:GetFriendsWhoPlayedAsync) are read with one BatchGetAsync per store, and
-- both are cached. Someone with Settings' "show my stats" switch off (Data.phone.listed) isn't
-- written. Studio playtests keep the stores in memory, like the saves.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Bests = require(ReplicatedStorage.Shared.Bests)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local CFG = Config.Bests

-- which kind of best a store holds: times are better lower, the rest higher
local LOWER = { route = true, escape = true, payout = false, streak = false }

type Backend = {
	-- keeps the better of what's there and `value`
	write: (store: string, userId: number, value: number, lowerIsBetter: boolean) -> (),
	-- what these users have in a store (missing: nothing)
	read: (store: string, userIds: { number }) -> { [number]: number },
}

local function memoryBackend(): Backend
	local stores: { [string]: { [number]: number } } = {}
	return {
		write = function(store, userId, value, lowerIsBetter)
			local values = stores[store] or {}
			stores[store] = values
			if Bests.beats(value, values[userId], lowerIsBetter) then
				values[userId] = value
			end
		end,
		read = function(store, userIds)
			local out = {}
			for _, userId in userIds do
				out[userId] = (stores[store] or {})[userId]
			end
			return out
		end,
	}
end

local function storeBackend(): Backend
	return {
		write = function(store, userId, value, lowerIsBetter)
			DataStoreService:GetOrderedDataStore(store):UpdateAsync(tostring(userId), function(old: number?)
				-- (another server may have written a better one: keep it)
				return if Bests.beats(value, old, lowerIsBetter) then value else nil
			end)
		end,
		read = function(store, userIds)
			local keys = {}
			for i = 1, math.min(#userIds, 100) do
				table.insert(keys, tostring(userIds[i]))
			end
			local out = {}
			if #keys == 0 then
				return out
			end
			for key, entry in DataStoreService:GetOrderedDataStore(store):BatchGetAsync(keys) do
				local userId = tonumber(key)
				if userId and typeof(entry) == "table" and typeof(entry.value) == "number" then
					out[userId] = entry.value
				end
			end
			return out
		end,
	}
end

local backend: Backend = if PlayerDataService.isMock() then memoryBackend() else storeBackend()

local BestsService = {}

---------------------------------------------------------------------------------------------------
-- Friends
---------------------------------------------------------------------------------------------------

local friendIds: { [Player]: { ids: { number }, at: number } } = {}
-- Studio tests set who a player's friends are
local friendOverride: { [Player]: { number } } = {}
-- what's been read from a store for a player's friends: store -> the best of them
type Found = { userId: number, value: number }
local found: { [Player]: { [string]: { best: Found?, at: number } } } = {}
local names: { [number]: string } = {}

local function friendsOf(player: Player): { number }
	if friendOverride[player] then
		return friendOverride[player]
	end
	local known = friendIds[player]
	if known and os.clock() - known.at < CFG.FriendsSeconds then
		return known.ids
	end
	local ok, ids = pcall(function()
		return (player :: any):GetFriendsWhoPlayedAsync()
	end)
	local list: { number } = {}
	if ok and typeof(ids) == "table" then
		for _, id in ids do
			if typeof(id) == "number" then
				table.insert(list, id)
			end
		end
	end
	-- (a failure is remembered too, briefly: no use asking again every delivery)
	friendIds[player] = { ids = list, at = if ok then os.clock() else os.clock() - CFG.FriendsSeconds + 60 }
	return list
end

local function nameOf(userId: number): string
	local here = Players:GetPlayerByUserId(userId)
	if here then
		return here.DisplayName
	end
	if not names[userId] then
		local ok, infos = pcall(function()
			return UserService:GetUserInfosByUserIdsAsync({ userId })
		end)
		names[userId] = if ok and infos[1] then infos[1].DisplayName else "A friend"
	end
	return names[userId]
end

-- The best of the player's friends in `store`, or nil (read again after CacheSeconds).
local function bestFriend(player: Player, store: string, lowerIsBetter: boolean): Found?
	local mine = found[player] or {}
	found[player] = mine
	local known = mine[store]
	if known and os.clock() - known.at < CFG.CacheSeconds then
		return known.best
	end
	local ids = friendsOf(player)
	local best: Found? = nil
	if #ids > 0 then
		local ok, values = pcall(backend.read, store, ids)
		if ok then
			for userId, value in values do
				if userId ~= player.UserId and value > 0 and Bests.beats(value, best and best.value, lowerIsBetter) then
					best = { userId = userId, value = value }
				end
			end
		else
			warn("[BestsService] couldn't read friends' bests:", values)
		end
	end
	mine[store] = { best = best, at = os.clock() }
	return best
end

---------------------------------------------------------------------------------------------------
-- Keeping bests
---------------------------------------------------------------------------------------------------

local function listed(data: PlayerDataService.Data): boolean
	return (data.phone :: any).listed ~= false
end

-- Puts a new best where friends can see it (unless the player keeps their stats private).
local function share(player: Player, data: PlayerDataService.Data, store: string, value: number, lowerIsBetter: boolean)
	if not listed(data) or (player.UserId <= 0 and not PlayerDataService.isMock()) then
		return
	end
	task.spawn(function()
		local ok, err = pcall(backend.write, store, player.UserId, value, lowerIsBetter)
		if not ok then
			warn("[BestsService] couldn't save a best:", err)
		end
	end)
end

-- How a delivery measured up (JobService's hook).
local function delivered(player: Player, run: JobService.BestRun): Types.BestView?
	local data = PlayerDataService.get(player)
	if not data or not CFG.Enabled then
		return nil
	end
	local bests = data.bests
	local view: Types.BestView = {}
	local key = Bests.routeKey(run.kind, run.pickup, run.dropoff)
	local store = Bests.storeName(key, CFG.StorePrefix)
	if run.seconds and run.seconds > 0 then
		local time = Bests.tenths(run.seconds)
		local old = bests.routes[key]
		view.time = time
		if Bests.beats(time, old, true) then
			view.newBest, view.was = true, old
			bests.routes[key] = time
			share(player, data, store, time, true)
			Analytics.event(player, "NewBest", time, { run.kind })
		end
		bests.recent = Bests.remember(bests.recent, key, CFG.Recent)
		-- a friend who's been faster, if anyone has (read when the cargo was loaded: see init)
		local friend = bestFriend(player, store, true)
		if friend and friend.value < time then
			view.friend, view.friendTime = nameOf(friend.userId), friend.value
		end
	end
	if Bests.beats(run.paid, bests.payout, false) then
		-- (the first payout ever is a best by default, and not worth a word)
		view.payout = bests.payout > 0 or nil
		bests.payout = run.paid
		share(player, data, CFG.PayoutStore, run.paid, false)
	end
	if run.streak > 1 and Bests.beats(run.streak, bests.streak, false) then
		view.streak = run.streak
		bests.streak = run.streak
		share(player, data, CFG.StreakStore, run.streak, false)
	end
	return if next(view) then view else nil
end

-- Shook off or stopped a rival chasing the cargo, `seconds` after it started.
function BestsService.escaped(player: Player, seconds: number)
	local data = PlayerDataService.get(player)
	if not data or not CFG.Enabled then
		return
	end
	local time = Bests.tenths(seconds)
	if Bests.beats(time, data.bests.escape, true) then
		data.bests.escape = time
		share(player, data, CFG.EscapeStore, time, true)
	end
end

-- The Ranks app's card: the player's bests, and the best of their friends next to each.
function BestsService.card(player: Player): Types.BestsCard?
	local data = PlayerDataService.get(player)
	if not data then
		return nil
	end
	local bests = data.bests
	local function friendLine(store: string, lowerIsBetter: boolean): { name: string, value: number }?
		local friend = bestFriend(player, store, lowerIsBetter)
		return if friend then { name = nameOf(friend.userId), value = friend.value } else nil
	end
	local routes = {}
	for _, key in bests.recent do
		local kind, pickup, dropoff = Bests.parse(key)
		local time = bests.routes[key]
		if kind and time then
			local friend = bestFriend(player, Bests.storeName(key, CFG.StorePrefix), true)
			table.insert(routes, {
				label = `{pickup} → {dropoff}`,
				kind = kind,
				time = time,
				friend = if friend then nameOf(friend.userId) else nil,
				friendTime = if friend then friend.value else nil,
			})
		end
	end
	return {
		payout = bests.payout,
		streak = bests.streak,
		escape = bests.escape,
		friendPayout = friendLine(CFG.PayoutStore, false),
		friendStreak = friendLine(CFG.StreakStore, false),
		friendEscape = friendLine(CFG.EscapeStore, true),
		routes = routes,
	}
end

function BestsService.init()
	JobService.setBestsHook(delivered)
	-- the friends' times for a route are read as the cargo's loaded, so they're there on delivery
	JobService.onStatus(function(player, status, contract)
		if status == "pickedUp" and contract and CFG.Enabled then
			local data = PlayerDataService.get(player)
			local kind = JobKinds.of(contract.kind).Id
			if data then
				task.spawn(bestFriend, player, Bests.storeName(Bests.routeKey(kind, contract.pickupName, contract.dropoffName), CFG.StorePrefix), true)
			end
		end
	end)
	local lastCard: { [Player]: number } = {}
	Remotes.func("GetBests").OnServerInvoke = function(player: Player)
		-- (at most every couple of seconds: it can read the stores)
		if os.clock() - (lastCard[player] or -math.huge) < 2 then
			task.wait(2)
		end
		lastCard[player] = os.clock()
		return BestsService.card(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		friendIds[player] = nil
		friendOverride[player] = nil
		found[player] = nil
		lastCard[player] = nil
	end)
end

---------------------------------------------------------------------------------------------------
-- Tests
---------------------------------------------------------------------------------------------------

-- Sets who the player's friends are, and forgets what was read for them. Tests only.
function BestsService.debugFriends(player: Player, userIds: { number }?)
	friendOverride[player] = userIds
	found[player] = nil
end

-- Puts a friend's best in a store (Studio's are in memory). Tests only.
function BestsService.debugSeed(userId: number, name: string, store: string, value: number, lowerIsBetter: boolean)
	assert(PlayerDataService.isMock(), "only with Studio's in-memory stores")
	names[userId] = name
	backend.write(store, userId, value, lowerIsBetter)
end

-- What the player has in a store. Tests only.
function BestsService.debugStored(player: Player, store: string): number?
	return backend.read(store, { player.UserId })[player.UserId]
end

-- Fills in a few bests, and a friend (Studio's stores) faster on one of them. Studio only.
function BestsService.debugSample(player: Player)
	assert(PlayerDataService.isMock(), "only with Studio's in-memory stores")
	local samples = {
		{ "car", "Pier 4", "Back Alley", 102.3 },
		{ "van", "Scrapyard Gate", "Highway Rest Stop", 148.9 },
		{ "backpack", "Old Mill", "Fish Market", 61.4 },
	}
	for _, s in samples do
		delivered(player, { kind = s[1], pickup = s[2], dropoff = s[3], seconds = s[4], paid = 0, streak = 0 })
	end
	delivered(player, { kind = "car", pickup = "Pier 4", dropoff = "Back Alley", seconds = 200, paid = 2350, streak = 6 })
	BestsService.escaped(player, 38.5)
	local friend = 990000002
	BestsService.debugSeed(friend, "Speedy", Bests.storeName(Bests.routeKey("car", "Pier 4", "Back Alley"), CFG.StorePrefix), 958, true)
	BestsService.debugSeed(friend, "Speedy", CFG.PayoutStore, 4100, false)
	friendOverride[player] = { friend }
	found[player] = nil
end

function BestsService.debugDelivered(player: Player, run: JobService.BestRun): Types.BestView?
	return delivered(player, run)
end

return BestsService
