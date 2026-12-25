--!strict
-- Going after other players (server: HuntService): somebody with a price on their head, or a convoy.
-- The phone asks once; say yes and they're on the map and the GPS (a price only roughly: a circle
-- they're somewhere in). Say no, or nothing, and that's the end of it, unless they change their mind
-- in the Rivals app. One at a time.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ConvoyText = require(ReplicatedStorage.Shared.ConvoyText)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local RivalsApp = require(script.Parent.Parent.UI.RivalsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local TargetController = require(script.Parent.TargetController)

local C = Theme.Colors
local ASK_SECONDS = 15

local HuntController = {}

local hunts: { [string]: Types.HuntView } = {}
local chosen: string? = nil

local function lineFor(hunt: Types.HuntView): string
	if hunt.kind == "price" then
		return `Find {hunt.name} · {Theme.money(hunt.amount or 0)} · {RunRules.clock(math.max(0, (hunt.endsAt or 0) - workspace:GetServerTimeNow()))}`
	end
	return ConvoyText.line(hunt)
end

local function refresh()
	local hunt = if chosen then hunts[chosen] else nil
	local list = {}
	for _, other in hunts do
		table.insert(list, other)
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	RivalsApp.setHunts(list, chosen)
	TargetController.setHunt(chosen)
	HudController.setEventLine(if hunt then lineFor(hunt) else nil, "hunt")
	if not hunt or not hunt.position then
		GpsApp.setMarks({}, "hunt")
		GpsApp.setZones({}, "hunt")
		GpsApp.setEventTarget(nil, nil, nil, "hunt")
		return
	end
	local color = hunt.color or C.Danger
	if hunt.radius then
		GpsApp.setZones({ { center = hunt.position, size = Vector2.new(hunt.radius * 2, hunt.radius * 2), color = color, round = true } }, "hunt")
	else
		GpsApp.setMarks({ { position = hunt.position, color = color, label = hunt.name or "", size = 24 } }, "hunt")
	end
	GpsApp.setEventTarget(hunt.position, if hunt.kind == "price" then `Near {hunt.name}` else "The convoy", color, "hunt")
end

-- Goes after that one, or with nil nobody.
function HuntController.choose(id: string?)
	if chosen ~= id then
		-- (the last one's circle or mark)
		GpsApp.setMarks({}, "hunt")
		GpsApp.setZones({}, "hunt")
	end
	chosen = id
	refresh()
end

-- The first time they're near the one they're after, how it's done.
local toldHow: string? = nil
local function tellHow(hunt: Types.HuntView)
	local character = Players.LocalPlayer.Character
	if hunt.kind ~= "convoy" or hunt.stopped or toldHow == hunt.id or not hunt.position or not character then
		return
	elseif (character:GetPivot().Position - hunt.position).Magnitude < 260 then
		toldHow = hunt.id
		HudController.notify("tip", ConvoyText.title(hunt), ConvoyText.How, 8)
	end
end

local function ask(hunt: Types.HuntView)
	local price = hunt.kind == "price"
	AskCard.show(hunt.id, {
		title = if price then "Price on a head" else "Convoy",
		color = hunt.color or C.Danger,
		body = if price
			then `{hunt.name} is worth {Theme.money(hunt.amount or 0)} to whoever knocks them out.`
			else ConvoyText.ask(hunt, Theme.money(hunt.amount or 0)),
		accept = "Go after them",
		decline = "Not now",
		expiresAt = workspace:GetServerTimeNow() + ASK_SECONDS,
		seconds = ASK_SECONDS,
		onAnswer = function(accept)
			AskCard.hide(hunt.id)
			if accept then
				HuntController.choose(hunt.id)
			end
		end,
	})
end

local function onUpdate(hunt: Types.HuntView)
	local before = hunts[hunt.id]
	if hunt.over then
		hunts[hunt.id] = nil
		if toldHow == hunt.id then
			toldHow = nil
		end
		AskCard.hide(hunt.id)
		if chosen == hunt.id then
			chosen = nil
			if hunt.text then
				HudController.notify("info", "It's over", hunt.text, 5)
			end
		end
	else
		hunts[hunt.id] = hunt
		if not before and not chosen then
			ask(hunt)
		end
	end
	refresh()
end

function HuntController.init()
	Remotes.event("HuntUpdate").OnClientEvent:Connect(onUpdate)
	RivalsApp.onHunt(HuntController.choose)
	task.spawn(function()
		while true do
			task.wait(1)
			local hunt = if chosen then hunts[chosen] else nil
			if hunt then
				HudController.setEventLine(lineFor(hunt), "hunt")
				tellHow(hunt)
			end
		end
	end)
end

return HuntController
