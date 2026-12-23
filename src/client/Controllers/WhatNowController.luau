--!strict
-- "What now?": the button beside the goal at the top of the screen between jobs (HudController). It
-- asks the server for a few good things to do (IdeasService) and offers them one at a time: go and
-- do it, see another, or carry on.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ideas = require(ReplicatedStorage.Shared.Ideas)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local HuntController = require(script.Parent.HuntController)
local PhoneController = require(script.Parent.PhoneController)

local SECONDS = 25
local ID = "whatnow"

local WhatNowController = {}

local getIdeas = Remotes.func("GetIdeas")
local ideas: { Ideas.Idea } = {}
local at = 0
local asking = false

local function nearest(kind: string): any
	local character = Players.LocalPlayer.Character
	local here = if character then character:GetPivot().Position else Vector3.zero
	local best, bestDistance = nil, math.huge
	for _, place in GpsApp.places() do
		local distance = (place.position - here).Magnitude
		if place.kind == kind and distance < bestDistance then
			best, bestDistance = place, distance
		end
	end
	return best
end

local function go(idea: Ideas.Idea)
	if idea.hunt then
		HuntController.choose(idea.hunt)
	elseif idea.place then
		GpsApp.ensureMap()
		local place = nearest(idea.place)
		if place then
			GpsApp.choosePlace(place)
			PhoneController.open("gps")
		end
	elseif idea.app then
		PhoneController.open(idea.app)
	end
end

local function show()
	local idea = ideas[at]
	if not idea then
		AskCard.hide(ID)
		return
	end
	AskCard.show(ID, {
		title = idea.title,
		color = Theme.Colors.Accent,
		body = idea.body,
		accept = idea.button,
		decline = "Close",
		alt = if #ideas > 1 then "Something else" else nil,
		expiresAt = workspace:GetServerTimeNow() + SECONDS,
		seconds = SECONDS,
		onAnswer = function(accept, alt)
			if alt then
				at = at % #ideas + 1
				show()
				return
			end
			AskCard.hide(ID)
			if accept then
				go(idea)
			end
		end,
	})
end

function WhatNowController.ask()
	if asking then
		return
	end
	asking = true
	local ok, list = pcall(function()
		return getIdeas:InvokeServer()
	end)
	asking = false
	if ok and type(list) == "table" then
		ideas, at = list, 1
		show()
	end
end

function WhatNowController.init()
	HudController.onWhatNow(function()
		task.spawn(WhatNowController.ask)
	end)
	-- (a job's come along: it's served its purpose)
	Remotes.event("ContractUpdated").OnClientEvent:Connect(function(status: string)
		if status == "accepted" then
			AskCard.hide(ID)
		end
	end)
end

return WhatNowController
