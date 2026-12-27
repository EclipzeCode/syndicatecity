--!strict
-- The phone's Hideouts app (server: HideoutService): the places you own or could buy, how much
-- attention each is getting, the front business, and small stashes. The server decides
-- everything; this only shows what it says.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Routes = require(ReplicatedStorage.Shared.Routes)
local AppKit = require(script.Parent.AppKit)
local FrontCard = require(script.Parent.FrontCard)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local FRONT = Config.Hideouts.Front

local getHideouts = Remotes.func("GetHideouts")
local hideoutAction = Remotes.func("HideoutAction")
local getFront = Remotes.func("GetFront")
local getRoutes = Remotes.func("GetRoutes")
local sideAction = Remotes.func("SideAction")

local ABOUT: { [string]: string } = {
	cabin = "Out in the woods. Hard to notice, but now and then a hiker helps themselves.",
	warehouse = "Holds the most. Comings and goings get noticed, and a full one more so.",
	compound = "Walls, a gate that opens for you and whoever you're working with, and parking inside. South of Slackwater, where the police don't bother going.",
	office = "A front business. It turns dirty cash into clean, and its staff will swear you were there.",
}

local app: any

local function act(doing: string, ...: any): boolean
	local args = table.pack(...)
	return app.act(doing, function()
		return hideoutAction:InvokeServer(table.unpack(args, 1, args.n))
	end)
end

local function directions(parent: Instance, name: string, position: Vector3?, label: string?)
	if position then
		app.button(parent, label or "Directions", true, function()
			GpsApp.choosePlace({ name = name, kind = "hideout", position = position })
			app.status("Route on your GPS", C.Cash)
		end, true)
	end
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function paintPlace(order: number, place: any)
	local clean = (player:GetAttribute("CleanCash") :: number?) or 0
	local card = app.card(order, place.name)
	if not place.owned then
		app.text(card, ABOUT[place.id], 12, C.TextDim)
		app.text(card, `Holds {Theme.money(place.cash)} and {place.slots} things`, 12)
		if not app.locked(card, place.rank) then
			app.button(card, `Buy · {Theme.money(place.price)} from the bank`, clean >= place.price, function()
				act("Signing the papers…", "buy", place.id)
			end)
		end
		return
	end
	Theme.owned(card)
	app.text(card, place.where, 16, C.Text, F.Bold)
	if place.raidIn then
		app.text(card, `<font color="#{C.Danger:ToHex()}"><b>The police get there in {clock(place.raidIn)}.</b> Whatever is still inside goes.</font>`, 13)
	end
	app.text(card, `Stash: {Theme.money(place.dirty)} of {Theme.money(place.cash)} · {place.units}/{place.slots} things. Use it at the door.`, 12, C.TextDim)
	local s = math.clamp(place.suspicion / 100, 0, 1)
	app.text(card, `Suspicion {math.floor(place.suspicion + 0.5)}%`, 12, C.TextDim)
	app.meter(card, s, C.Cash:Lerp(C.HeatHigh, s))
	directions(card, place.where, place.position)
	app.button(card, if place.home then "You spawn here · use your crash pad instead" else "Spawn here", true, function()
		act("Moving in…", "home", if place.home then "" else place.id)
	end, true)
	for _, upgrade in place.upgrades do
		if upgrade.owned then
			app.owned(card, `<b>{upgrade.name}</b>  <font color="#{C.Cash:ToHex()}">{Theme.money(upgrade.price)}</font>`)
		else
			app.text(card, `<b>{upgrade.name}</b> · {upgrade.text}`, 12, C.TextDim)
			app.button(card, `Add a {string.lower(upgrade.name)} · {Theme.money(upgrade.price)}`, clean >= upgrade.price, function()
				act("Getting it fitted…", "upgrade", place.id, upgrade.id)
			end)
		end
	end
	local empty = place.dirty == 0 and place.units == 0 and (place.till or 0) == 0 and not place.raidIn
	app.confirm(card, "sell" .. place.id, `Sell for {Theme.money(place.sells)}{if empty then "" else " (empty it first)"}`, "Sure? Tap again to sell", empty, function()
		act("Handing over the keys…", "sell", place.id)
	end)
end

local function paintFront(order: number, place: any)
	local dirty = (player:GetAttribute("DirtyCash") :: number?) or 0
	local clean = (player:GetAttribute("CleanCash") :: number?) or 0
	local card = app.card(order, "Front business")
	local pace = (FRONT.Paces :: any)[place.pace]
	app.text(card, `{Theme.money(place.till)} in the till`, 16, C.Text, F.Bold)
	app.meter(card, place.till / FRONT.Till, C.Cash)
	if place.till > 0 then
		app.text(card, `All in the bank in about {math.ceil(place.till / pace.PerMinute)} minutes. It keeps going slowly while you're away.`, 12, C.TextDim)
	end
	for _, id in { "quiet", "busy" } do
		local option = (FRONT.Paces :: any)[id]
		local risk = if option.Suspicion > 0 then ", draws suspicion" else ", draws no attention"
		app.button(card, `{if place.pace == id then "✓ " else ""}{option.Name} · {Theme.money(option.PerMinute)} a minute, {math.floor(option.Cut * 100 + 0.5)}% cut{risk}`, place.pace ~= id, function()
			act("Changing the books…", "pace", id)
		end, true)
	end
	if place.near then
		for _, amount in FRONT.Amounts do
			app.button(card, `Put in {Theme.money(amount)}`, dirty >= amount and place.till < FRONT.Till, function()
				act("Ringing it up…", "till", amount)
			end)
		end
		local all = math.min(dirty, FRONT.Till - place.till)
		app.button(card, `Put in all you can · {Theme.money(all)}`, all >= FRONT.MinDrop, function()
			act("Ringing it up…", "till", all)
		end)
	else
		app.text(card, "Bring dirty cash to the office door to put it in the till.", 12, C.TextDim)
	end
	local ready = place.alibiIn <= 0
	app.text(card, "<b>Alibi</b> · the staff swear you were here. Drops the strongest sighting of you on file.", 12, C.TextDim)
	app.button(card, if ready then `Buy an alibi · {Theme.money(FRONT.AlibiPrice)}` else `Alibi again in {math.ceil(place.alibiIn / 60)} minutes`, ready and clean >= FRONT.AlibiPrice, function()
		act("Getting the story straight…", "alibi")
	end)
end

local function paintCaches(order: number, view: any)
	local dirty = (player:GetAttribute("DirtyCash") :: number?) or 0
	local card = app.card(order, `Small stashes {#view.caches}/{view.maxCaches}`)
	app.text(card, "Cheap, and an arrest won't touch them, but anyone could find one. Spread things out.", 12, C.TextDim)
	for _, cache in view.caches do
		app.text(card, `<b>{cache.name}</b> · {Theme.money(cache.dirty)} of {Theme.money(cache.cash)}, {cache.units}/{cache.slots} things`, 13)
		directions(card, cache.name, cache.position)
		if cache.dirty == 0 and cache.units == 0 then
			app.confirm(card, "drop" .. cache.id, "Give it up", "Sure? Tap again to give it up", true, function()
				act("Leaving it…", "dropSpot", cache.id)
			end)
		end
	end
	local spot = view.spot
	if spot and #view.caches < view.maxCaches then
		app.text(card, `{if spot.near then "Right here" else "Nearest"}: <b>{spot.name}</b> ({string.lower(spot.kind)}) · holds {Theme.money(spot.cash)} and {spot.slots} things`, 13)
		if spot.near then
			app.button(card, `Take it · {Theme.money(spot.price)} in cash`, dirty >= spot.price, function()
				act("Looking over your shoulder…", "rentSpot", spot.id)
			end)
		else
			directions(card, spot.name, spot.position)
		end
	end
end

-- Ways round the police, paid for by the trip.
local function paintRoutes(order: number, list: { any })
	local dirty = (player:GetAttribute("DirtyCash") :: number?) or 0
	local card = app.card(order, "Smuggling routes")
	app.text(card, "In at one end, out at the other, and nobody sees you in between. Trips never run out on their own.", 12, C.TextDim)
	for _, mine in list do
		local route = Routes.get(mine.id) :: Routes.Route
		app.text(card, `<b>{route.name}</b> · {if mine.locked then `{mine.locked} and up` elseif mine.trips == 1 then "1 trip left" else `{mine.trips} trips left`}`, 14)
		app.text(card, route.about, 12, C.TextDim)
		if not mine.locked then
			app.button(card, `{route.trips} trips · {Theme.money(route.price)} in cash`, dirty >= route.price and mine.trips + route.trips <= Routes.Most, function()
				app.act("Having a word…", function()
					return sideAction:InvokeServer("route", route.id)
				end)
			end)
			for _, spot in route.ends do
				directions(card, `{route.name}, {spot.name}`, spot.at, `Directions to the {spot.name}`)
			end
		end
	end
end

app = AppKit.new({
	title = "Hideouts",
	idle = "Somewhere to keep it",
	seconds = 5,
	fetch = function()
		local view = getHideouts:InvokeServer()
		if typeof(view) == "table" then
			view.front = getFront:InvokeServer()
			view.routes = getRoutes:InvokeServer()
		end
		return view
	end,
	paint = function(view)
		-- what's owned comes first
		for i, place in view.places do
			paintPlace(if place.owned then i * 10 else 200 + i * 10, place)
			if place.till then
				paintFront(i * 10 + 1, place)
			end
		end
		FrontCard.paint(app, view.front, 1)
		paintCaches(100, view)
		if typeof(view.routes) == "table" then
			paintRoutes(110, view.routes)
		end
	end,
})

return app
