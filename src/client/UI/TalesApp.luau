--!strict
-- The phone's Tales app: every story in one place. What to do next in each, one button to follow it
-- (it's marked on the map, and K leads the way), what's happened so far, and the corkboard of clues.
-- Server: TaleBook, by way of StoryService's GetStory. PhoneController builds it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Scenes = require(ReplicatedStorage.Shared.Scenes)
local AppKit = require(script.Parent.AppKit)
local Corkboard = require(script.Parent.Corkboard)
local HandMap = require(script.Parent.HandMap)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

local getStory = Remotes.func("GetStory")
local storyAction = Remotes.func("StoryAction")

local app: any
-- the tales whose story so far is open
local unfolded: { [string]: boolean } = {}
-- follows a tale (TalesController)
local follow: (id: string, target: any) -> () = function() end

local function act(doing: string, done: string, ...: any)
	local args = { ... }
	app.act(doing, function()
		return storyAction:InvokeServer(table.unpack(args))
	end, done)
end

-- What's next in it, and the button for that.
local function nextStep(card: Frame, id: string, state: string, doing: string?, next: any, track: string?)
	if state == "on" then
		app.text(card, next.name, 15, C.Text, F.Bold)
		app.text(card, doing or "", 12, C.TextDim)
		app.button(card, "Put it on hold", true, function()
			act("Putting it down…", "On hold", "pause")
		end, true)
		return
	end
	app.text(card, next.name, 15, C.Text, F.Bold)
	if state == "waiting" then
		app.text(card, `<i>{next.line}</i>`, 12, C.TextDim)
		app.text(card, next.need or "", 12, C.TextDim)
		return
	end
	app.text(card, if state == "held" then "On hold, right where you left it." else `<i>{next.line}</i>`, 12, C.TextDim)
	app.text(card, `See {next.who} at {next.place}.`, 12, C.TextDim)
	if state == "held" then
		app.button(card, "Pick it up again", true, function()
			act("Getting back to it…", "Back to it", "resume", next.id)
		end)
	end
	if track then
		local on = track == id
		app.button(card, if on then "Stop following" else "Follow this tale", true, function()
			follow(if on then "" else id, next)
			act("One moment…", if on then "Not following it" else "Following it. K shows the way", "track", if on then "" else id)
		end, on or state == "held")
	else
		app.button(card, "Set the GPS", true, function()
			follow("", next)
			app.status(`{next.who} is on your GPS`, C.Cash)
		end, state == "held")
	end
end

local function paint(view: any)
	local book = view.book
	if not book then
		return
	end
	for i, tale in book.tales do
		local card = app.card(if tale.state == "on" then 0 elseif tale.state == "done" then 20 + i else i)
		app.text(card, `<font color="#{tale.color:ToHex()}">{tale.glyph}  {tale.name}</font>`, 17, C.Text, F.Bold)
		app.text(card, `{tale.lead} · {if tale.state == "done" then "finished" else `{tale.done} of {#tale.chapters}`}`, 12, C.TextDim)
		app.meter(card, tale.done / #tale.chapters, tale.color)
		if tale.next then
			if tale.done == 0 and tale.state ~= "on" then
				app.text(card, tale.about, 12, C.Text)
			end
			nextStep(card, tale.id, tale.state, tale.doing, tale.next, book.track)
		elseif tale.ending then
			app.text(card, tale.ending, 13, C.Text)
		end
		if tale.wear then
			app.button(card, if tale.wear.on then `Take off {tale.wear.name}` else `Wear {tale.wear.name}`, true, function()
				act("One moment…", if tale.wear.on then "Back in your own clothes" else "Looks good on you", "wear", if tale.wear.on then "" else tale.id)
			end)
		end
		if tale.done > 0 then
			app.button(card, if unfolded[tale.id] then "Hide the story so far" else "The story so far", true, function()
				unfolded[tale.id] = not unfolded[tale.id]
				app.repaint()
			end, true)
			if unfolded[tale.id] then
				for n, chapter in tale.chapters do
					if chapter.recap then
						app.text(card, `<b>{n}. {chapter.name}</b>`, 12, C.Text)
						app.text(card, chapter.recap, 12, C.TextDim)
					end
				end
				-- the scenes they've seen, to watch again
				for _, scene in Scenes.List do
					if (scene.tale or "mags") == tale.id and book.seen[scene.id] then
						app.button(card, `▶  {scene.name}`, true, function()
							act("Rolling…", "", "rewatch", scene.id)
						end, true)
					end
				end
			end
		end
		if tale.map then
			app.button(card, "Look at the map", true, function()
				HandMap.show(tale.map)
			end)
		end
		if #tale.clues > 0 then
			app.button(card, `Corkboard · {#tale.clues} clue{if #tale.clues == 1 then "" else "s"}`, true, function()
				Corkboard.open(tale.id, tale.clues)
			end, true)
		end
	end
	for i, other in book.others do
		local card = app.card(10 + i, "On the side")
		nextStep(card, other.next.id, other.state, nil, other.next, nil)
	end
end

app = AppKit.new({
	title = "Tales",
	idle = "Everyone's got a story",
	seconds = 5,
	fetch = function()
		return getStory:InvokeServer()
	end,
	paint = paint,
})

function app.onFollow(fn: (id: string, target: any) -> ())
	follow = fn
end

return app
