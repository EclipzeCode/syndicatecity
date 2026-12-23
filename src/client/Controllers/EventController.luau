--!strict
-- Server events (server: EventService): the phone's ping when one starts, with a card to go or not,
-- its marks on the map, and for players who are in on it, a line in the objective pill and the GPS.
-- Someone who says no, or nothing, only has the marks.
--
-- Hot drop: go, and the GPS follows the crate, whoever has it. With the crate on your back it's the
-- nearest buyer.
--
-- Crackdown: the district tinted on the map with its checkpoints marked, and what it adds on the
-- job cards (PhoneController). Nothing else on screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local C = Theme.Colors
local ASK_SECONDS = 20
local player = Players.LocalPlayer

local EventController = {}

local view: Types.EventView? = nil
-- the player said they'd go
local going = false
-- the crackdown's district is on the map
local zoned = false

local function mine(v: Types.EventView): boolean
	return v.carrierId == player.UserId
end

local function myPosition(): Vector3?
	local character = player.Character
	return if character and character.PrimaryPart then character.PrimaryPart.Position else nil
end

local function nearestBuyer(v: Types.EventView): { name: string, position: Vector3 }?
	local here = myPosition()
	local best, bestAway = nil, math.huge
	for _, buyer in v.buyers or {} do
		local away = if here then (buyer.position - here).Magnitude else 0
		if away < bestAway then
			best, bestAway = buyer, away
		end
	end
	return best
end

local function clock(at: number?): string
	return RunRules.clock(math.max(0, (at or 0) - workspace:GetServerTimeNow()))
end

local function percent(attribute: string): number?
	local share = player:GetAttribute(attribute)
	return if typeof(share) == "number" then math.floor(share * 100) else nil
end

-- The pill's line, or nil when the player's not in on it.
local function lineFor(v: Types.EventView): string?
	if v.event ~= "hotdrop" then
		return nil
	end
	local taking, losing = percent("CrateTaking"), percent("CrateLosing")
	if losing then
		return `They're taking the crate! Drive! {losing}%`
	elseif taking then
		return `Stay beside them · {taking}%`
	elseif mine(v) then
		local buyer = nearestBuyer(v)
		return if player:GetAttribute("Wanted") == true
			then `Lose the police, then sell the crate · {clock(v.endsAt)}`
			else `Take the crate to {if buyer then buyer.name else "a buyer"} · {clock(v.endsAt)}`
	elseif not going then
		return nil
	elseif v.stage == "falling" then
		return `Crate lands at {v.place} · {clock(v.landsAt)}`
	elseif v.stage == "down" then
		return `Get to the crate first · {clock(v.endsAt)}`
	end
	return `{v.carrier} has the crate. Stop your car beside them`
end

local function refresh()
	local v = view
	if not v then
		zoned = false
		HudController.setEventLine(nil)
		GpsApp.setMarks({}, "event")
		GpsApp.setZones({}, "event")
		GpsApp.setEventTarget(nil)
		return
	end
	local marks: { GpsApp.Mark } = {}
	if v.event == "crackdown" and v.position and v.zone then
		for _, at in v.checkpoints or {} do
			table.insert(marks, { position = at, color = C.Danger, label = "Checkpoint", size = 20 })
		end
		if not zoned then
			zoned = true
			GpsApp.setZones({ { center = v.position, size = v.zone, color = C.Police } }, "event")
		end
	end
	if v.event == "hotdrop" and v.position then
		if v.stage == "carried" then
			for _, buyer in v.buyers or {} do
				table.insert(marks, { position = buyer.position, color = C.Cash, label = buyer.name, size = 18 })
			end
		end
		if not mine(v) then
			table.insert(marks, { position = v.position, color = C.Pickup, label = "Crate", size = 26 })
		end
		if mine(v) then
			local buyer = nearestBuyer(v)
			GpsApp.setEventTarget(if buyer then buyer.position else nil, if buyer then buyer.name else nil, C.Cash)
		elseif going then
			GpsApp.setEventTarget(v.position, "The crate", C.Pickup)
		else
			GpsApp.setEventTarget(nil)
		end
	end
	GpsApp.setMarks(marks, "event")
	HudController.setEventLine(lineFor(v))
end

local function warnCrackdown(v: Types.EventView)
	local minutes = math.max(1, math.round(((v.endsAt or 0) - workspace:GetServerTimeNow()) / 60))
	HudController.notify(
		"police",
		"Police crackdown",
		`{v.place}, for {minutes} minutes: more patrols and two checkpoints. Jobs through there pay {math.round((v.share or 0) * 100)}% more.`,
		9
	)
end

local function ask(v: Types.EventView)
	HudController.notify("pickup", "Hot drop", `A crate worth {Theme.money(v.pay or 0)} is coming down at {v.place}.`, 7)
	AskCard.show("event", {
		title = "Hot drop",
		color = C.Pickup,
		body = `First one to {v.place} gets the crate, then a buyer pays {Theme.money(v.pay or 0)}. Others can take it off you.`,
		accept = "I'm in",
		decline = "Not now",
		expiresAt = workspace:GetServerTimeNow() + ASK_SECONDS,
		seconds = ASK_SECONDS,
		onAnswer = function(accept)
			AskCard.hide("event")
			going = accept
			refresh()
		end,
	})
end

local function onUpdate(update: Types.EventView)
	local before = view
	if update.stage == "over" then
		AskCard.hide("event")
		local involved = going or (before ~= nil and mine(before))
		view = nil
		going = false
		refresh()
		if update.text and update.event == "crackdown" then
			HudController.notify("police", "Crackdown over", update.text, 5)
		elseif involved and update.text then
			HudController.notify("info", "Hot drop over", update.text, 6)
		end
		return
	end
	view = update
	if not before then
		if update.event == "crackdown" then
			warnCrackdown(update)
		elseif update.stage ~= "carried" then
			ask(update)
		end
	elseif update.carrierId ~= before.carrierId then
		if mine(update) then
			going = true
			AskCard.hide("event")
			HudController.notify("pickup", "You've got the crate", "Take it to any buyer on the map. Don't let anyone stop beside you.", 6)
		elseif going and update.carrier then
			HudController.notify("info", "Hot drop", `{update.carrier} has the crate.`, 5)
		elseif going then
			HudController.notify("info", "Hot drop", "The crate's on the ground again.", 5)
		end
	end
	refresh()
end

function EventController.init()
	Remotes.event("EventUpdate").OnClientEvent:Connect(onUpdate)
	-- the line's clock and shares move between updates
	local tick = 0
	RunService.Heartbeat:Connect(function(dt)
		tick += dt
		if tick >= 0.2 and view then
			tick = 0
			HudController.setEventLine(lineFor(view :: Types.EventView))
		end
	end)
end

return EventController
