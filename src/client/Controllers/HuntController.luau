--!strict
-- Going after other players (server: HuntService): somebody with a price on their head, or a convoy.
-- The phone asks once; say yes and they're on the map and the GPS (a price only roughly: a circle
-- they're somewhere in). Say no, or nothing, and that's the end of it, unless they change their mind
-- in the Rivals app. One at a time.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local RivalsApp = require(script.Parent.Parent.UI.RivalsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local C = Theme.Colors
local ASK_SECONDS = 15

local HuntController = {}

local hunts: { [string]: Types.HuntView } = {}
local chosen: string? = nil

local function lineFor(hunt: Types.HuntView): string
	if hunt.kind == "price" then
		return `Find {hunt.name} · {Theme.money(hunt.amount or 0)} · {RunRules.clock(math.max(0, (hunt.endsAt or 0) - workspace:GetServerTimeNow()))}`
	end
	return if hunt.stopped then `Knock out {hunt.name}' crew and take the load from the van` else `Stop {if hunt.name and string.sub(hunt.name, -1) == "s" then hunt.name .. "'" else `{hunt.name}'s`} convoy and take the load`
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

local function ask(hunt: Types.HuntView)
	local price = hunt.kind == "price"
	AskCard.show(hunt.id, {
		title = if price then "Price on a head" else "Convoy",
		color = hunt.color or C.Danger,
		body = if price
			then `{hunt.name} is worth {Theme.money(hunt.amount or 0)} to whoever knocks them out.`
			else `{hunt.name} {if hunt.name and string.sub(hunt.name, 1, 4) == "The " and string.sub(hunt.name, -1) == "s" then "are" else "is"} moving a big load. Take it, and it's worth {Theme.money(hunt.amount or 0)} to you.`,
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
			end
		end
	end)
end

return HuntController
