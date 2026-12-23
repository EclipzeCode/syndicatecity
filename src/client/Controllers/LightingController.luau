--!strict
-- Time-of-day lighting, on each client: blends the LightingPresets (day, golden hour, twilight,
-- night, dawn, and the weather over them) as the server's day/night cycle moves Lighting.ClockTime. Lighting changes made
-- here are local, so nothing replicates.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LightingPresets = require(ReplicatedStorage.Shared.LightingPresets)
local Weather = require(ReplicatedStorage.Shared.Weather)
local WeatherController = require(script.Parent.WeatherController)

local LightingController = {}

-- the clock moves a minute of game time in well under a second; a few updates a second is smooth
local UPDATE_EVERY = 0.2

function LightingController.init()
	local timer = math.huge
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer < UPDATE_EVERY then
			return
		end
		timer = 0
		LightingPresets.apply(Lighting, Weather.grade(LightingPresets.at(Lighting.ClockTime), WeatherController.amounts))
	end)
end

return LightingController
