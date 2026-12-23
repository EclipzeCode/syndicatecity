--!strict
-- The phone's Street app: the races and the stunts, your best at each, the best anyone's managed on
-- this server, and the way there. Server: RaceService and StuntService. PhoneController builds it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Street = require(ReplicatedStorage.Shared.Street)
local AppKit = require(script.Parent.AppKit)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local GOLD = Color3.fromRGB(255, 204, 51)

local getStreet = Remotes.func("GetStreet")
local GROUPS = {
	{ kind = "jump", caption = "Jumps", text = "Hit the ramp fast and straight." },
	{ kind = "drift", caption = "Drift areas", text = "Hold the handbrake and steer to let the back slide." },
	{ kind = "trap", caption = "Speed traps", text = "Go past the camera as fast as you can." },
}

local app: any
local openMap: () -> () = function() end

local function go(name: string, at: Vector3)
	GpsApp.ensureMap()
	GpsApp.choosePlace({ name = name, kind = "street", position = at } :: any)
	openMap()
end

local function row(card: Instance, name: string, line: string, best: string?, record: string?, at: Vector3, done: boolean?)
	app.text(card, name .. (if done then ` <font color="#{C.Cash:ToHex()}">· Beaten</font>` else ""), 14, C.Text, F.Bold)
	app.text(card, line, 12, C.TextDim)
	app.text(card, `You: {best or "not yet"}{if record then `  ·  Here today: {record}` else ""}`, 12, if best then GOLD else C.TextDim)
	app.button(card, "Take me there", true, function()
		go(name, at)
	end, true)
end

local function paint(view: any)
	local races = app.card(1, "Races")
	app.text(races, "Drive up to the sign at the start line. Race for a pot, or for nothing.", 12, C.TextDim)
	for _, race in view.races do
		local on = if race.on == "open" then " · Lining up now" elseif race.on then " · A race is on" else ""
		row(races, race.name, `{race.where} · {string.format("%.1f", race.miles)} mi{on}`, if race.best then Street.clock(race.best) else nil, if race.record then `{race.record.name}, {Street.clock(race.record.value)}` else nil, race.at)
	end
	for i, group in GROUPS do
		local card = app.card(i + 1, group.caption)
		app.text(card, group.text, 12, C.TextDim)
		for _, stunt in view.stunts do
			if stunt.kind == group.kind then
				row(card, stunt.name, `Beat {Street.score(stunt.kind, stunt.target)}`, if stunt.best then Street.score(stunt.kind, stunt.best) else nil, if stunt.record then `{stunt.record.name}, {Street.score(stunt.kind, stunt.record.value)}` else nil, stunt.at, stunt.beaten)
			end
		end
	end
end

app = AppKit.new({
	title = "Street",
	idle = "Races and stunts",
	seconds = 10,
	fetch = function()
		return getStreet:InvokeServer()
	end,
	paint = paint,
})

function app.onGo(callback: () -> ())
	openMap = callback
end

return app
