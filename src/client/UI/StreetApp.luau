--!strict
-- The phone's Street app: the vault under the casino, the freight train, the races and the stunts, your best at each, the best anyone's managed on
-- this server, and the way there. Server: RaceService and StuntService. PhoneController builds it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Casino = require(ReplicatedStorage.Shared.Casino)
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

local sideAction = Remotes.func("SideAction")

local function paintCasino(order: number, view: any)
	local card = app.card(order, "The Golden Volt")
	if view.locked then
		app.text(card, "There's a vault under the casino.", 12, C.TextDim)
		app.locked(card, Casino.Rank)
		return
	end
	if view.rest > 0 then
		app.text(card, `They're still jumpy after last time. Give it {math.ceil(view.rest / 60)} minutes.`, 12, C.TextDim)
		return
	end
	app.text(card, "A vault under the casino, for two to four of you. Lay the groundwork, then meet at the staff lift behind the cashiers.", 12, C.TextDim)
	for _, prep in view.prep do
		app.text(card, `<b>{prep.name}</b> · {if prep.done then `<font color="#{C.Cash:ToHex()}">Done</font>` else prep.needs}`, 13)
		if not prep.done then
			app.text(card, prep.about, 12, C.TextDim)
			app.button(card, "Start", true, function()
				app.act("Making some calls…", function()
					return sideAction:InvokeServer("prep", prep.id)
				end)
			end, true)
		end
	end
	if view.quiet or view.loud then
		app.text(card, `Ready to go in {if view.quiet and view.loud then "quietly or loud" elseif view.quiet then "quietly" else "loud"}.`, 13, GOLD, F.Bold)
		app.button(card, "Take me there", true, function()
			go("The Golden Volt", view.at)
		end)
	end
end

local function paintTrain(order: number, view: any)
	local card = app.card(order, "The freight train")
	app.text(card, "It crosses the south of the map. Drive alongside, jump on, and uncouple the last car. For haulers and up.", 12, C.TextDim)
	app.text(card, if view.on then "It's out there now" else `Next one in about {math.max(1, math.ceil(view.inSeconds / 60))} min`, 14, if view.on then GOLD else C.Text, F.Bold)
	app.button(card, "Take me to the line", true, function()
		go("The railway", view.at)
	end, true)
end

local function paint(view: any)
	if view.casino then
		paintCasino(20, view.casino)
	end
	if view.train then
		paintTrain(21, view.train)
	end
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
	idle = "Races, stunts and bigger things",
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
