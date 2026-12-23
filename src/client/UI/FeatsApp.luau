--!strict
-- The phone's Feats app: what there is to do, how far along each is, and what it gives. A finished
-- title can be worn (it shows after your rank); an unfinished one can be pinned, to keep it on
-- screen between jobs. Server: FeatService; the list is Shared/Feats. PhoneController builds it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Feats = require(ReplicatedStorage.Shared.Feats)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AppKit = require(script.Parent.AppKit)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

local getFeats = Remotes.func("GetFeats")
local wearTitle = Remotes.func("WearTitle")
local pinFeat = Remotes.func("PinFeat")

local GROUP_NAMES = { Runs = "Runs", Police = "The police and trouble", Friends = "With friends", Money = "Moving up", Players = "Other players", Street = "On the street" }
-- what a card has in it before anything's put there: its corner, padding, list and caption
local FURNITURE = 4
local GOLD = Color3.fromRGB(255, 200, 80)

local app: any

local function wear(id: string)
	app.act("One moment…", function()
		return wearTitle:InvokeServer(id)
	end, if id == "" then "Title off" else "Wearing it")
end

local function pin(id: string)
	app.act("One moment…", function()
		return pinFeat:InvokeServer(id)
	end, if id == "" then "Unpinned" else "Pinned")
end

local function paint(view: any)
	local finished = 0
	for _, feat in Feats.List do
		finished += if view.done[feat.id] then 1 else 0
	end
	local top = app.card(1, "Your title")
	app.text(top, if view.title ~= "" then view.title else "None yet", 18, if view.title ~= "" then GOLD else C.TextDim, F.Bold)
	app.text(top, `{finished} of {#Feats.List} feats done. They're never sold, and there's no rush.`, 12, C.TextDim)
	app.meter(top, finished / #Feats.List, GOLD)
	if view.title ~= "" then
		app.button(top, "Take it off", true, function()
			wear("")
		end, true)
	end
	local order = 1
	for _, group in Feats.Groups do
		order += 1
		local card = app.card(order, GROUP_NAMES[group])
		for _, feat in Feats.List do
			if feat.group ~= group then
				continue
			end
			local done = view.done[feat.id]
			local have = view.progress[feat.id] or 0
			local pinned = view.pinned == feat.id
			if #card:GetChildren() > FURNITURE then
				Theme.new("Frame", { BackgroundColor3 = Theme.Phone.Hairline, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), LayoutOrder = #card:GetChildren(), Parent = card })
			end
			app.text(card, feat.name .. (if done then ` <font color="#{C.Cash:ToHex()}">· Done</font>` else ""), 14, C.Text, F.Bold)
			app.text(card, `{feat.text}{if done or feat.goal == 1 then "" else (if feat.goal >= 10000 then ` · {Theme.money(have)} of {Theme.money(feat.goal)}` else ` · {have}/{feat.goal}`)}`, 12, C.TextDim)
			app.text(card, `{if feat.reward.title then "Title" else "Look"}: {feat.reward.name}`, 12, GOLD)
			if done then
				if feat.reward.title and view.title ~= feat.reward.title then
					app.button(card, "Wear", true, function()
						wear(feat.id)
					end)
				elseif feat.reward.look then
					app.text(card, "Put it on at a car showroom", 11, C.TextDim)
				end
			else
				app.meter(card, have / feat.goal, GOLD)
				app.button(card, if pinned then "Unpin" else "Pin", true, function()
					pin(if pinned then "" else feat.id)
				end, true)
			end
		end
	end
end

app = AppKit.new({
	title = "Feats",
	idle = "Things worth doing",
	seconds = 15,
	fetch = function()
		return getFeats:InvokeServer()
	end,
	paint = paint,
})

return app
