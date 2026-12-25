--!strict
-- The phone's Rivals app: everything to do with other players in one place. Who there is to go after,
-- a match in the arena, your syndicate's convoy, and who holds which district.
-- Server: RivalsService. HuntController hands it the hunts, which come to the client by themselves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConvoyText = require(ReplicatedStorage.Shared.ConvoyText)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local AppKit = require(script.Parent.AppKit)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local player = Players.LocalPlayer

local getRivals = Remotes.func("GetRivals")
local act = Remotes.func("RivalsAction")

local app
local hunts: { Types.HuntView } = {}
local chosen: string? = nil
local onHunt: (string?) -> () = function() end

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

local function paintHunts()
	local card = app.card(1, "Going after")
	local price = player:GetAttribute("Price") :: number?
	if price then
		app.text(card, `There's {Theme.money(price)} on your own head. Last it out and half of it's yours.`, 13, C.Danger, F.Bold)
	end
	if #hunts == 0 then
		app.text(card, "Nobody's worth going after right now. Rob a load, or win too many fights, and it could be you.", 12, C.TextDim)
	end
	for _, hunt in hunts do
		local on = chosen == hunt.id
		app.text(card, `{hunt.name} <font color="{hex(C.Cash)}">{Theme.money(hunt.amount or 0)}</font>`, 15, C.Text, F.Bold)
		app.text(card, if hunt.kind == "price" then "Knock them out, and the price is yours." else ConvoyText.line(hunt) .. ".", 12, C.TextDim)
		app.button(card, if on then "Call it off" else "Go after them", true, function()
			onHunt(if on then nil else hunt.id)
			app.repaint()
		end, on)
	end
end

local function paintArena(arena: any)
	local card = app.card(2, "Arena")
	app.text(card, "The same guns for everyone, and nothing to lose. You're put back where you were after.", 12, C.TextDim)
	if arena.inMatch then
		app.confirm(card, "forfeit", "Leave the match", "Sure? They win", true, function()
			app.act("Leaving…", function()
				return act:InvokeServer("leave")
			end, "You're out")
		end)
		return
	end
	for _, mode in arena.modes do
		if mode.queued then
			app.button(card, `{mode.name} · waiting ({mode.waiting} of {mode.need}) · Leave`, true, function()
				app.act("Leaving…", function()
					return act:InvokeServer("leave")
				end, "Not waiting any more")
			end, true)
		else
			app.button(card, if mode.waiting > 0 then `{mode.name} · {mode.waiting} waiting` else mode.name, true, function()
				app.act("Finding someone…", function()
					return act:InvokeServer("arena", mode.id)
				end, "You're in line. Carry on until it's ready")
			end)
		end
	end
end

local function paintConvoy(convoy: any)
	local card = app.card(3, "Convoy")
	if convoy.on then
		local on = convoy.on
		app.text(card, `{on.driver} is driving`, 15, C.Text, F.Bold)
		app.text(card, `{on.from} to {on.to}, worth {Theme.money(on.pay)}. {if on.loaded then "Everyone knows where it is." else "It isn't loaded yet."}`, 12, C.TextDim)
		return
	end
	app.text(card, `One big van load. Everyone else hears about it and can come for it, and members who ride along get {math.round(convoy.share * 100)}% of the pay on top.`, 12, C.TextDim)
	if convoy.can then
		app.confirm(card, "convoy", "Drive one", "Sure? You're driving", true, function()
			app.act("Setting it up…", function()
				return act:InvokeServer("convoy")
			end, "You're on. Get a van")
		end)
	else
		app.text(card, convoy.why or "", 12, C.HeatLow)
	end
end

local function paintTurf(view: any)
	local card = app.card(4, "Turf")
	app.text(
		card,
		if view.outfit
			then `Deliveries win your syndicate the districts they start and end in. Holding one pays {math.round(view.share * 100)}% more on jobs there. It starts over with each server.`
			else `Syndicates fight over these. Join one and holding a district pays {math.round(view.share * 100)}% more on jobs there.`,
		12,
		C.TextDim
	)
	for _, row in view.turf do
		local holder = if row.holder then `<font color="{hex(row.color)}">{row.holder}</font>` else `<font color="{hex(C.TextDim)}">Nobody's</font>`
		app.text(card, `{row.name} · {holder}`, 14, C.Text, F.Bold)
		if row.fighting then
			app.text(card, `They're fighting over it at {row.fighting}`, 12, C.Danger)
		elseif not row.mine and row.points > 0 then
			app.meter(card, row.points / row.need, C.Accent)
		end
	end
end

app = AppKit.new({
	title = "Rivals",
	idle = "Other players",
	seconds = 3,
	fetch = function()
		return getRivals:InvokeServer()
	end,
	paint = function(view: any)
		paintHunts()
		paintArena(view.arena)
		paintConvoy(view.convoy)
		paintTurf(view)
	end,
})

-- What there is to go after, and which of them the player is (HuntController).
function app.setHunts(list: { Types.HuntView }, on: string?)
	hunts, chosen = list, on
end

function app.onHunt(choose: (string?) -> ())
	onHunt = choose
end

return app
