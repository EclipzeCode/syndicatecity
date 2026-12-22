--!strict
-- Heists (server: HeistService): the call card for the host, news for the crew, the objective line
-- with the clock while they're there, the guards and cameras on the map once they've looked
-- around (outlined in the world too), and the site's prompts shown only to the crew. Once the van's
-- away the job takes over the objective (PhoneController), like any delivery.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local HeistPlan = require(script.Parent.Parent.UI.HeistPlan)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local C = Theme.Colors
local player = Players.LocalPlayer

local MARK_COLORS: { [string]: Color3 } = {
	guard = C.Danger,
	camera = C.HeatLow,
	switch = C.Police,
	plane = C.Pickup,
	site = C.Pickup,
}

local HeistController = {}

-- What a site's things are called (Config.Heist.Docks or .Airfield).
local function wordsFor(where: string?): typeof(Config.Heist.Docks)
	return (Config.Heist :: any)[where or "Docks"] or Config.Heist.Docks
end

local state: Types.HeistUpdate? = nil
local lastText = ""
-- the back roads' point the GPS is taking them past, once they're away
local viaShown: Vector3? = nil
local highlights: { Highlight } = {}

local function clearHighlights()
	for _, h in highlights do
		h:Destroy()
	end
	table.clear(highlights)
end

-- Whether the set that's up is this player's crew's.
local function mine(site: Instance): boolean
	local hostId = site:GetAttribute("HostId")
	return hostId ~= nil and (hostId == player.UserId or hostId == player:GetAttribute("PartnerId"))
end

-- Its prompts: only for the crew, and only once they've looked around. Guards and cameras
-- outlined for them too.
local function refreshSite()
	local site = workspace:FindFirstChild("HeistSite")
	clearHighlights()
	if not site then
		return
	end
	local ours = mine(site)
	local scouted = site:GetAttribute("Scouted") == true
	for _, prompt in site:GetDescendants() do
		if prompt:IsA("ProximityPrompt") then
			prompt.Enabled = ours and scouted and state ~= nil and state.stage == "take"
			if prompt.Name == "TakePrompt" then
				prompt.HoldDuration = if player:GetAttribute("HeistRole") == "muscle" then Config.Heist.Roles.MuscleSeconds else Config.Heist.TakeSeconds
			end
		end
	end
	if not ours or not scouted then
		return
	end
	local function outline(target: Instance, color: Color3)
		local h = Instance.new("Highlight")
		h.FillTransparency = 1
		h.OutlineColor = color
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Adornee = target
		h.Parent = target
		table.insert(highlights, h)
	end
	for _, d in site:GetChildren() do
		if d:IsA("Model") and d:GetAttribute("HeistMark") == "guard" then
			outline(d, C.Danger)
		end
	end
	local cameras = workspace:FindFirstChild("SecurityCameras")
	for _, head in if cameras then cameras:GetChildren() else {} do
		if head:GetAttribute("HeistMark") == "camera" and head:GetAttribute("Broken") ~= true then
			outline(head, C.HeatLow)
		end
	end
end

-- The objective line, while it's not a delivery yet.
local function objectiveFor(heist: Types.HeistUpdate): string
	if heist.stage == "scout" then
		return `Look around {wordsFor(heist.where).Place}`
	end
	local left = if heist.clockEndsAt then heist.clockEndsAt - workspace:GetServerTimeNow() else nil
	local ride = if heist.plan then heist.plan.vehicle else "van"
	local crates = `{heist.loaded or 0}/{heist.crates or 0} crates in the {ride}`
	if heist.alarm then
		return `Alarm! Get out with what you've got · {crates}`
	elseif left and left <= 0 then
		return `Time's up: drive the {ride} out · {crates}`
	end
	local clock = if left then ` · {RunRules.clock(left)}` else ""
	local cover = if heist.cover == "talk" then " · guard distracted" elseif heist.cover == "distract" then ` · {wordsFor(heist.where).CutCover}` else ""
	return `Load the {ride}{clock} · {crates}{cover}`
end

-- By the back roads: the GPS goes past the point first (the job's dropoff is next, as after any
-- waypoint). Put away if the heist ends before they get there.
local function showVia(point: Vector3?)
	if point then
		viaShown = point
		GpsApp.chooseWaypoint(point)
	elseif viaShown then
		local at = GpsApp.destination()
		if at and (at - viaShown).Magnitude < 1 then
			GpsApp.chooseWaypoint(nil)
		end
		viaShown = nil
	end
end

local function onUpdate(update: Types.HeistUpdate)
	if update.kind == "call" then
		local pay = if update.pay then ` About {Theme.money(update.pay)} each.` else ""
		local words = wordsFor(update.where)
		AskCard.show("heist", {
			title = words.Offer,
			color = C.Accent,
			body = `{update.syndicate or "Someone"} wants {words.Wants}.{pay} Bring your crew.`,
			accept = "We're in",
			decline = "Not now",
			expiresAt = workspace:GetServerTimeNow() + (update.seconds or 45),
			seconds = update.seconds or 45,
			onAnswer = function(accept)
				AskCard.hide("heist")
				local ok, done, err = pcall(function()
					return Remotes.func("AnswerHeist"):InvokeServer(accept)
				end)
				if ok and not done and typeof(err) == "string" then
					HudController.notify("info", "Not now", `{err}.`, 5)
				end
			end,
		})
	elseif update.kind == "clear" then
		AskCard.hide("heist")
	elseif update.kind == "note" then
		HudController.notify("info", update.title or "", update.text, 6)
	elseif update.kind == "state" then
		local first = state == nil
		state = update
		local marks: { GpsApp.Mark } = {}
		for _, mark in update.marks or {} do
			table.insert(marks, { position = mark.position, color = MARK_COLORS[mark.kind] or C.Text, label = mark.label })
		end
		if update.stage == "getaway" then
			GpsApp.setMarks({})
			lastText = ""
			local plan = update.plan
			if plan and plan.route == "back" and plan.via and not viaShown then
				showVia(plan.via)
			end
		else
			GpsApp.setMarks(marks)
			if first and update.site then
				local place = wordsFor(update.where).Place
				GpsApp.setDestination(update.site, string.upper(string.sub(place, 1, 1)) .. string.sub(place, 2), C.Pickup)
			end
		end
		HeistPlan.set(update)
		refreshSite()
	elseif update.kind == "over" then
		local was = state
		state = nil
		HeistPlan.set(nil)
		showVia(nil)
		GpsApp.setMarks({})
		clearHighlights()
		refreshSite()
		if was and was.stage ~= "getaway" then
			HudController.setObjective("", nil)
			GpsApp.setDestination(nil)
		end
		lastText = ""
		HudController.notify("info", update.title or "", update.text, 7)
	end
end

function HeistController.init()
	HeistPlan.init()
	Remotes.event("HeistUpdate").OnClientEvent:Connect(onUpdate)
	-- the set comes and goes, and says when it's been looked around
	workspace.ChildAdded:Connect(function(child)
		if child.Name == "HeistSite" then
			child:GetAttributeChangedSignal("Scouted"):Connect(refreshSite)
			child:GetAttributeChangedSignal("HostId"):Connect(refreshSite)
			-- (its parts may stream in after it)
			child.DescendantAdded:Connect(function(d)
				if d:IsA("ProximityPrompt") or d:IsA("Model") then
					task.defer(refreshSite)
				end
			end)
			task.defer(refreshSite)
		end
	end)
	player:GetAttributeChangedSignal("PartnerId"):Connect(refreshSite)
	player:GetAttributeChangedSignal("HeistRole"):Connect(refreshSite)
	local tick = 0
	RunService.Heartbeat:Connect(function(dt)
		tick += dt
		if tick < 0.25 then
			return
		end
		tick = 0
		local heist = state
		if heist and heist.stage ~= "getaway" then
			local text = objectiveFor(heist)
			if text ~= lastText then
				lastText = text
				HudController.setObjective(text, "pickup")
			end
		end
	end)
end

return HeistController
