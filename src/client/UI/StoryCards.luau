--!strict
-- The Crew app's cards for the story, the hands you've hired and the lucky ducks (server: StoryService,
-- HandService, DuckService). CrewApp lends its own card, text and button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

type Kit = {
	card: (order: number) -> Frame,
	text: (parent: Instance, order: number, value: string, size: number?, color: Color3?, font: Enum.Font?) -> TextLabel,
	button: (parent: Instance, order: number, label: string, enabled: boolean, onClick: () -> ()) -> TextButton,
	act: (remote: string, doing: string, ...any) -> boolean,
	status: (text: string, color: Color3?) -> (),
}

local StoryCards = {}

local function caption(parent: Instance, text: string)
	Theme.caption(text, { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = parent })
end

local function hex(color: Color3): string
	return color:ToHex()
end

local function minutes(seconds: number): string
	return if seconds > 90 then `{math.ceil(seconds / 60)} min` else `{math.ceil(seconds)} s`
end

local function storyCard(kit: Kit, v: any)
	local card = kit.card(-3)
	caption(card, `The story · {v.done} of {v.of}`)
	local function offer(order: number, m: any)
		kit.text(card, order, m.name, 16, C.Text, F.Bold)
		if m.rank then
			kit.text(card, order + 1, `{m.who} will have this for you once you're a {m.rank}.`, 12, C.TextDim)
			return
		end
		kit.text(card, order + 1, `{m.about} Talk to {m.who} at {m.place}.`, 12, C.TextDim)
		kit.button(card, order + 2, "Set the GPS", true, function()
			GpsApp.choosePlace({ name = m.who, kind = "hangout", position = m.at } :: any)
			kit.status(`{m.who} is on your GPS`, C.Cash)
		end)
	end
	if v.on then
		kit.text(card, 2, v.on.name, 16, C.Text, F.Bold)
		kit.text(card, 3, v.on.line, 12, C.TextDim)
		kit.button(card, 4, "Put it on hold", true, function()
			kit.act("StoryAction", "Putting it down…", "pause")
		end)
	elseif v.held then
		kit.text(card, 2, v.held.name, 16, C.Text, F.Bold)
		kit.text(card, 3, `On hold. {v.held.about}`, 12, C.TextDim)
		kit.button(card, 4, "Pick it up again", true, function()
			kit.act("StoryAction", "Getting back to it…", "resume")
		end)
	elseif v.following then
		offer(2, v.following)
	else
		kit.text(card, 2, "All done. Mags saved you some cake.", 12, C.TextDim)
	end
	if not v.on and not v.held then
		for i, m in v.extra do
			offer(i * 5 + 5, m)
		end
	end
end

local function handsCard(kit: Kit, hands: { any })
	local card = kit.card(-2)
	caption(card, "Your crew")
	if #hands == 0 then
		kit.text(card, 2, "Nobody yet. People you meet in the story come and work with you.", 12, C.TextDim)
		return
	end
	for i, h in hands do
		local at = i * 10
		kit.text(card, at, `<font color="#{hex(h.color)}"><b>{h.name}</b></font> · {h.does} · level {h.level}`, 15)
		kit.text(card, at + 1, h.about .. (if h.need then ` Next level in {h.need - h.jobs} job{if h.need - h.jobs == 1 then "" else "s"} together.` else ""), 12, C.TextDim)
		if h.chat then
			kit.text(card, at + 2, `“{h.chat}”`, 12, C.Text)
		end
		if h.along then
			kit.button(card, at + 3, if h.left > 0 then `{h.call} · ready in {minutes(h.left)}` else `{h.call}  [J]`, h.left <= 0, function()
				kit.act("HandAction", "Calling…", "call")
			end)
		else
			kit.button(card, at + 3, `Bring {h.name} along`, true, function()
				kit.act("HandAction", "Calling…", "pick", h.id)
			end)
		end
	end
end

local function ducksCard(kit: Kit, d: any)
	local card = kit.card(9)
	caption(card, "Lucky ducks")
	kit.text(card, 2, `{d.found} of {d.of} found`, 16, C.Text, F.Bold)
	kit.text(card, 3, if d.near then `Somebody's been hiding rubber ducks all over. The nearest one's somewhere around <b>{d.near}</b>. Feats has what they're worth.` else "Every last one of them. Nobody knows who left them. Nobody's saying.", 12, C.TextDim)
end

function StoryCards.fetch(): any
	local ok, view = pcall(function()
		return Remotes.func("GetStory"):InvokeServer()
	end)
	return if ok then view else nil
end

function StoryCards.paint(kit: Kit, view: any)
	if view.story then
		storyCard(kit, view.story)
	end
	handsCard(kit, view.hands)
	ducksCard(kit, view.ducks)
end

return StoryCards
