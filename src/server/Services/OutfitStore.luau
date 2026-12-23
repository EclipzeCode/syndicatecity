--!strict
-- Where player syndicates are kept: one data store entry each, changed only through update() so two
-- servers never overwrite one another, and a message to the other servers when one changes. Studio
-- playtests keep them in memory, like the saves.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Outfits = require(script.Parent.Parent.Jobs.Outfits)
local PlayerDataService = require(script.Parent.PlayerDataService)

local TOPIC = "OutfitChanged"
-- at most one message per outfit in this long
local TELL_GAP = 4
-- the store takes only a handful of user ids per entry (they're for data removal requests)
local TAGGED = 4

local OutfitStore = {}

local mock = PlayerDataService.isMock()
-- (as text, the way the real store keeps them, so a playtest finds anything that can't be saved)
local memory: { [string]: string } = {}
local lastTold: { [string]: number } = {}

local function copy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local out = {}
	for key, inner in value do
		out[key] = copy(inner)
	end
	return out
end

local function store(): DataStore
	return DataStoreService:GetDataStore(Config.Outfits.StoreName)
end

-- The people responsible for an entry come first: the boss, then the underbosses.
local function userIds(outfit: Outfits.Outfit): { number }
	local ids = {}
	for _, role in { "boss", "under" } do
		for uid, member in outfit.members do
			local id = tonumber(uid)
			if member.role == role and id and id > 0 and #ids < TAGGED then
				table.insert(ids, id)
			end
		end
	end
	return ids
end

-- Reads one (nil if there's none). Errors if the store can't be reached.
function OutfitStore.read(id: string): Outfits.Outfit?
	local value
	if mock then
		value = if memory[id] then HttpService:JSONDecode(memory[id]) else nil
	else
		value = (store():GetAsync(id))
	end
	if value then
		value.hqUp, value.stats = value.hqUp or {}, value.stats or {}
	end
	return if value and not value.gone then value else nil
end

-- Changes one: `change` gets it (nil if there's none) and returns what to save, or nil to leave it
-- as it is. It may run more than once, and mustn't wait. Errors if the store can't be reached.
function OutfitStore.update(id: string, change: (Outfits.Outfit?) -> Outfits.Outfit?)
	if mock then
		local old = if memory[id] then HttpService:JSONDecode(memory[id]) else nil
		local new = change(if old and not old.gone then old else nil)
		if new then
			memory[id] = HttpService:JSONEncode(new)
		end
		return
	end
	store():UpdateAsync(id, function(old: any)
		local new = change(if old and not old.gone then copy(old) else nil)
		if not new then
			return nil
		end
		return new, userIds(new)
	end)
end

function OutfitStore.remove(id: string)
	if mock then
		memory[id] = nil
	else
		store():RemoveAsync(id)
	end
end

-- Lets the other servers know one changed (they check on their own every minute besides).
function OutfitStore.tell(id: string)
	local now = os.clock()
	if mock or now - (lastTold[id] or -math.huge) < TELL_GAP then
		return
	end
	lastTold[id] = now
	task.spawn(pcall, function()
		MessagingService:PublishAsync(TOPIC, { id = id, from = game.JobId })
	end)
end

function OutfitStore.onTold(callback: (string) -> ())
	if mock then
		return
	end
	task.spawn(pcall, function()
		MessagingService:SubscribeAsync(TOPIC, function(message: any)
			local data = message.Data
			if typeof(data) == "table" and typeof(data.id) == "string" and data.from ~= game.JobId then
				callback(data.id)
			end
		end)
	end)
end

return OutfitStore
