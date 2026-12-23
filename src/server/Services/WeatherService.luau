--!strict
-- The weather (Config.Weather): mostly clear, and now and then a few minutes of rain, fog or a dust
-- storm. What's on is the workspace's Weather attribute; everyone's own game shows it and drives
-- by it (WeatherController). Here it shortens how far the police can see.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Weather = require(ReplicatedStorage.Shared.Weather)
local EventService = require(script.Parent.EventService)
local PoliceService = require(script.Parent.PoliceService)

local CFG = Config.Weather
local LINES = {
	rain = "Rain's coming in. Take the corners slower: the roads will be slick.",
	fog = "Fog's coming in. The police won't see as far.",
	dust = "There's a dust storm blowing up in the desert. It's a good place to disappear.",
}

local WeatherService = {}

local rng = Random.new()
local now: Weather.Kind = "clear"
local last: Weather.Kind = "clear"
local changesAt = 0
local paused = false

local function between(range: { number }): number
	return rng:NextNumber(range[1], range[2])
end

function WeatherService.current(): Weather.Kind
	return now
end

function WeatherService.at(position: Vector3): Weather.Kind
	return Weather.at(now, position)
end

function WeatherService.set(kind: Weather.Kind, seconds: number?)
	now = kind
	workspace:SetAttribute("Weather", kind)
	changesAt = os.clock() + (seconds or between(if kind == "clear" then CFG.Clear else CFG.Lasts))
	if kind ~= "clear" then
		last = kind
		for _, player in Players:GetPlayers() do
			-- (not in anyone's way in their first job)
			if EventService.joins(player) then
				Remotes.event("Notice"):FireClient(player, "weather", LINES[kind])
			end
		end
	end
end

local function someoneInDesert(): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and Weather.inDesert(character:GetPivot().Position) then
			return true
		end
	end
	return false
end

local function step()
	if paused or os.clock() < changesAt then
		return
	end
	WeatherService.set(if now == "clear" then Weather.pick(rng:NextNumber(), last, someoneInDesert()) else "clear")
end

function WeatherService.init()
	workspace:SetAttribute("Weather", "clear")
	changesAt = os.clock() + between(CFG.Clear)
	PoliceService.setSight(function(position)
		return Weather.sight(WeatherService.at(position))
	end)
	if not CFG.Enabled then
		return
	end
	task.spawn(function()
		while true do
			task.wait(1)
			step()
		end
	end)
end

-- Studio test hooks: while paused it stays as it is; `debugDue` has the change that's coming now.
function WeatherService.debugPause(on: boolean)
	paused = on
end

function WeatherService.debugDue(): Weather.Kind
	changesAt = 0
	local was = paused
	paused = false
	step()
	paused = was
	return now
end

return WeatherService
