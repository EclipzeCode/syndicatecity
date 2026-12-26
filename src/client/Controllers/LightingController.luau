--!strict
-- Time-of-day lighting, on each client: blends the LightingPresets (day, golden hour, twilight,
-- night, dawn, and the weather over them) as the server's day/night cycle moves Lighting.ClockTime. Lighting changes made
-- here are local, so nothing replicates.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LightingPresets = require(ReplicatedStorage.Shared.LightingPresets)
local Mood = require(ReplicatedStorage.Shared.Mood)
local Weather = require(ReplicatedStorage.Shared.Weather)
local WeatherController = require(script.Parent.WeatherController)

local LightingController = {}

-- the clock moves a minute of game time in well under a second; a few updates a second is smooth
local UPDATE_EVERY = 0.2

-- Times of day held for a while, whatever the server's clock says: by a cutscene ("scene"), or a memory's
-- own set ("set"). A scene's comes first; nil lets go.
local held: { [string]: number? } = {}
function LightingController.hold(by: string, clock: number?)
	held[by] = clock
end

function LightingController.init()
	local timer = math.huge
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		local clock = held.scene or held.set
		if clock and math.abs(Lighting.ClockTime - clock) > 0.001 then
			Lighting.ClockTime = clock
		end
		if timer < UPDATE_EVERY then
			return
		end
		timer = 0
		local preset = LightingPresets.at(Lighting.ClockTime)
		local camera = workspace.CurrentCamera
		if camera then
			-- (the gloom that hangs over a place first, and the weather over that)
			preset = Weather.grade(preset, Mood.amounts(camera.CFrame.Position))
		end
		LightingPresets.apply(Lighting, Weather.grade(preset, WeatherController.amounts))
	end)
end

return LightingController
