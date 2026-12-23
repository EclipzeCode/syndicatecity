--!strict
-- Server events (Config.Events): now and then, with enough players on, something happens that
-- everyone's phone hears about. This decides when and which, tells everyone who has events
-- switched on (SettingsService "events"; not while the guided first job is on), and runs it. What
-- each one does is in server/Events.
--
-- Remote: EventUpdate (server -> client): the event's view whenever it changes and every second,
-- and once more with stage "over" when it ends, or when a player switches events off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Crackdown = require(script.Parent.Parent.Events.Crackdown)
local HotDrop = require(script.Parent.Parent.Events.HotDrop)
local GuideService = require(script.Parent.GuideService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local SettingsService = require(script.Parent.SettingsService)

local CFG = Config.Events
local TICK = 0.2
local TELL_SECONDS = 1

local KINDS: { [string]: any } = {
	hotdrop = HotDrop,
	crackdown = Crackdown,
}
local ORDER = { "hotdrop", "crackdown" }

local EventService = {}

local eventUpdate = Remotes.event("EventUpdate")
local rng = Random.new()

local active: any = nil
local lastKind = ""
local tellTimer = 0
-- who has heard about the event that's on
local told: { [Player]: boolean } = {}
local paused = false

local function gap(): number
	return rng:NextNumber(CFG.Every[1], CFG.Every[2])
end
local nextAt = os.clock() + gap()

-- Whether the player is in on server events.
function EventService.joins(player: Player): boolean
	return player.Parent == Players and PlayerDataService.get(player) ~= nil and SettingsService.enabled(player, "events") and not GuideService.isActive(player)
end

-- The district there's a crackdown in, if there is one.
function EventService.crackdownAt(): string?
	return if active and active.id == "crackdown" then KINDS.crackdown.view(active).place else nil
end

local function audience(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if EventService.joins(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function tell()
	if not active then
		return
	end
	tellTimer = 0
	local view: Types.EventView = KINDS[active.id].view(active)
	local listening = {}
	for _, player in audience() do
		listening[player] = true
		told[player] = true
		eventUpdate:FireClient(player, view)
	end
	-- switched off since: it goes from their map
	for player in told do
		if not listening[player] then
			told[player] = nil
			if player.Parent == Players then
				eventUpdate:FireClient(player, { event = active.id, stage = "over" })
			end
		end
	end
end

local function finish()
	local over = active
	if not over then
		return
	end
	active = nil
	KINDS[over.id].stop(over)
	for player in told do
		if player.Parent == Players then
			eventUpdate:FireClient(player, { event = over.id, stage = "over", text = over.result })
		end
	end
	table.clear(told)
	nextAt = os.clock() + gap()
end

local function begin(kind: string, where: string?): boolean
	if active then
		return false
	end
	active = KINDS[kind].start(EventService.joins, tell, where)
	if active then
		lastKind = kind
		tell()
	end
	return active ~= nil
end

local function step(dt: number)
	if active then
		if KINDS[active.id].step(active, dt) then
			finish()
			return
		end
		tellTimer += dt
		if tellTimer >= TELL_SECONDS then
			tell()
		end
		return
	end
	if paused or not CFG.Enabled then
		return
	end
	local now = os.clock()
	if #audience() < CFG.MinPlayers then
		nextAt = math.max(nextAt, now + CFG.ShortSeconds)
	elseif now >= nextAt then
		-- never the same one twice running, while there's a choice
		local options = {}
		for _, kind in ORDER do
			if kind ~= lastKind or #ORDER == 1 then
				table.insert(options, kind)
			end
		end
		if not begin(options[rng:NextInteger(1, #options)]) then
			nextAt = now + CFG.ShortSeconds
		end
	end
end

function EventService.init()
	JobService.setCrackdownBonus(Crackdown.bonus)
	PoliceService.setExempt(function(player)
		return not EventService.joins(player)
	end)
	PlayerDataService.onLeft(function(player)
		told[player] = nil
	end)
	task.spawn(function()
		while true do
			local ok, err = pcall(step, task.wait(TICK))
			if not ok then
				warn("[EventService]", err)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsEvents)
---------------------------------------------------------------------------------------------------

function EventService.debugStart(kind: string, where: string?): any
	begin(kind, where)
	return active
end

function EventService.debugEnd()
	finish()
end

function EventService.debugActive(): any
	return active
end

-- While paused no event starts by itself.
function EventService.debugPause(on: boolean)
	paused = on
end

-- Makes the next event due now, and runs one check. Returns what's on.
function EventService.debugDue(due: boolean): any
	if due then
		nextAt = 0
	end
	step(0)
	return active
end

function EventService.debugNextIn(): number
	return nextAt - os.clock()
end

return EventService
