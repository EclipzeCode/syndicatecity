--!strict
-- The phone's Hangout app: dances and signals, photo mode, the car radio, and what's going on at the
-- Backlot (server: HangoutService). PhoneController builds it and says what the buttons open.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arcade = require(ReplicatedStorage.Shared.Arcade)
local Config = require(ReplicatedStorage.Shared.Config)
local Radio = require(ReplicatedStorage.Shared.Radio)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehicleController = require(script.Parent.Parent.Controllers.VehicleController)
local AppKit = require(script.Parent.AppKit)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local getHangout = Remotes.func("GetHangout")
local radioEvent = Remotes.event("Radio")

local app: any
local actions: { emotes: () -> (), photo: () -> (), map: () -> () } = {
	emotes = function() end,
	photo = function() end,
	map = function() end,
}

local function paint(view: any)
	local here = app.card(1, "Right here")
	app.button(here, "Dances and signals", true, function()
		actions.emotes()
	end)
	app.button(here, "Photo mode", true, function()
		actions.photo()
	end)

	local radio = app.card(2, "Car radio")
	local state = VehicleController.getState()
	if not state then
		app.text(radio, "Get in a car to put the radio on. Everyone in it hears the same song.", 12, C.TextDim)
	else
		local on = state.car:GetAttribute("Radio")
		for _, station in Radio.Stations do
			local playing = station.id == on
			local track = Radio.now(station, workspace:GetServerTimeNow())
			app.button(radio, `{station.name} · {if playing then track.name else station.tag}`, true, function()
				radioEvent:FireServer(if playing then "" else station.id)
				task.wait(0.35)
				app.repaint()
			end, not playing)
		end
	end

	if not Config.Backlot.Enabled then
		return
	end
	local lot = app.card(3, "The Backlot")
	app.text(lot, "Pool, darts, arcade machines and car meets.", 12, C.TextDim)
	app.text(lot, if view.cars == 0 then "No cars lined up. Bring yours." elseif view.cars == 1 then "One car's waiting for a rival." else `Car meet on now: {view.cars} cars.`, 13, if view.cars > 0 then C.Cash else C.Text, F.Bold)
	for _, id in { "darts", "getaway", "stack" } do
		local game = Arcade.Games[id]
		local record = view.records[id]
		app.text(lot, `{if game then game.name else "Darts"}: {view.bests[id] or "not played"}{if record then `  ·  Here today: {record.name}, {record.score}` else ""}`, 12, C.TextDim)
	end
	app.button(lot, "Take me there", true, function()
		GpsApp.ensureMap()
		GpsApp.choosePlace({ name = "The Backlot", kind = "hangout", position = Config.Backlot.At.Position } :: any)
		actions.map()
	end)
end

app = AppKit.new({
	title = "Hangout",
	idle = "Things to do between jobs",
	seconds = 10,
	fetch = function()
		return getHangout:InvokeServer()
	end,
	paint = paint,
})

function app.onOpen(open: { emotes: () -> (), photo: () -> (), map: () -> () })
	actions = open
end

return app
