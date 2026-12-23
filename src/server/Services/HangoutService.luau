--!strict
-- What the phone's Hangout app shows (HangoutApp): your bests at the Backlot, the best here today and
-- whether there's a car meet on. Also the Backlot's jukebox.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Radio = require(ReplicatedStorage.Shared.Radio)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BacklotProps = require(script.Parent.Parent.Vehicles.BacklotProps)
local ArcadeService = require(script.Parent.ArcadeService)
local MeetService = require(script.Parent.MeetService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local HangoutService = {}

function HangoutService.view(player: Player): any
	local data = PlayerDataService.get(player)
	return {
		bests = data and data.games or {},
		records = ArcadeService.records(),
		cars = MeetService.cars(),
	}
end

function HangoutService.init()
	Remotes.func("GetHangout").OnServerInvoke = function(player: Player)
		return HangoutService.view(player)
	end
	if not Config.Backlot.Enabled then
		return
	end
	local built = BacklotProps.build()
	built.jukebox:SetAttribute("Radio", "strut")
	built.jukePrompt.Triggered:Connect(function()
		local now = built.jukebox:GetAttribute("Radio") :: string
		built.jukebox:SetAttribute("Radio", Radio.after(now))
	end)
end

return HangoutService
