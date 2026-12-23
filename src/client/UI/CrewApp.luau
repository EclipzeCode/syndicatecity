--!strict
-- The phone's Crew app (v0.4 M5, server: CrewService): your crash pad (rent it in clean or dirty
-- cash, see the stash and how likely a raid is), your perks and how close the next ones are, and
-- lieutenant positions syndicates offer you. The server decides everything; this only shows
-- what it says. The story, the hands you've hired and the ducks have cards here too (StoryCards). PhoneController builds it into a page and calls shown() / update().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.Parent.Controllers.HudController)
local StoryCards = require(script.Parent.StoryCards)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local getCrew = Remotes.func("GetCrew")
local crewAction = Remotes.func("CrewAction")

local CrewApp = {}

local REFRESH_SECONDS = 5

-- what each perk does, in a line
local PERK_TEXT: { [string]: string } = {
	trusted = "Syndicates cheat you half as often.",
	ghost = "The evidence on you fades faster.",
	neutral = "As a lieutenant, work for anyone without losing face.",
	fixer = "Broker board jobs to a crew for a cut (Contracts app).",
}

local list: ScrollingFrame
local statusLabel: TextLabel
local view: any = nil
local story: any = nil
local rows: { GuiObject } = {}
local busy = false
local sinceRefresh = 0
local statusToken = 0

local function setStatus(text: string, color: Color3?)
	statusToken += 1
	local token = statusToken
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.TextDim
	if color then
		task.delay(3.5, function()
			if statusToken == token then
				statusLabel.Text = "Your people, your place, your perks"
				statusLabel.TextColor3 = C.TextDim
			end
		end)
	end
end

-- A card in the list that grows to fit what's in it.
local function card(order: number): Frame
	local frame = Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = frame })
	table.insert(rows, frame)
	return frame
end

local function text(parent: Instance, order: number, value: string, size: number?, color: Color3?, font: Enum.Font?)
	return Theme.label({
		Text = value,
		Font = font or F.Body,
		TextSize = size or 12,
		TextColor3 = color or C.Text,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		RichText = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = order,
		Parent = parent,
	})
end

local function button(parent: Instance, order: number, label: string, enabled: boolean, onClick: () -> ()): TextButton
	local b = Theme.button({
		Text = label,
		TextSize = 13,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = if enabled then P.Accent else P.Hairline,
		TextColor3 = if enabled then P.OnAccent else C.TextDim,
		AutoButtonColor = enabled,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.new("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), Parent = b })
	b.Activated:Connect(function()
		if enabled and not busy then
			onClick()
		end
	end)
	return b
end

local refresh: () -> ()

local function actOn(remote: RemoteFunction, doing: string, ...: any)
	busy = true
	setStatus(doing)
	local args = table.pack(...)
	local ok, result, err = pcall(function()
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	busy = false
	if ok and result then
		setStatus("Done", C.Cash)
	else
		setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
	return ok and result
end

local function act(doing: string, ...: any)
	return actOn(crewAction, doing, ...)
end

local function hours(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%dh %02dm", seconds // 3600, (seconds % 3600) // 60)
end

local function paint()
	for _, row in rows do
		row:Destroy()
	end
	table.clear(rows)
	local v = view
	if not v then
		return
	end

	if story then
		StoryCards.paint({
			card = card,
			text = text,
			button = button,
			act = function(remote: string, doing: string, ...: any)
				return actOn(Remotes.func(remote), doing, ...)
			end,
			status = setStatus,
		} :: any, story)
	end

	-- the crash pad
	local pad = card(1)
	Theme.caption("Crash pad", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = pad })
	if v.pad then
		text(pad, 2, v.pad.name, 16, C.Text, F.Bold)
		text(pad, 3, `Rent paid for {hours(v.pad.left)} · you spawn at the door`, 12, C.TextDim)
		text(pad, 4, `Stash: {Theme.money(v.pad.dirty)} of {Theme.money(v.pad.cash)} · {v.pad.units}/{v.pad.slots} things. Use it at the door; an arrest won't touch it.`, 12, C.TextDim)
		if v.pad.raid > 0 then
			text(pad, 5, `<font color="#{C.Danger:ToHex()}">Your landlord remembers the cash you paid. If you're arrested there's a {math.floor(v.pad.raid * 100 + 0.5)}% chance of a raid.</font>`, 12)
		end
	else
		text(pad, 2, "Nowhere to call home. Rent a place to spawn at its door and keep a stash an arrest can't touch.", 12, C.TextDim)
	end
	local clean = (player:GetAttribute("CleanCash") :: number?) or 0
	local dirty = (player:GetAttribute("DirtyCash") :: number?) or 0
	for i, place in v.places do
		local verb = if v.pad and v.pad.place == place.id then "Extend" else "Rent"
		text(pad, 10 + i * 3, `<b>{place.name}</b> · {Theme.money(place.rent)} a day · stash {Theme.money(place.cash)}, {place.slots} things`, 13)
		button(pad, 11 + i * 3, `{verb} · {Theme.money(place.rent)} from the bank`, clean >= place.rent, function()
			act("Paying the landlord…", "rent", place.id, "clean")
		end)
		button(pad, 12 + i * 3, `{verb} · {Theme.money(place.rent)} in cash (leaves a trail)`, dirty >= place.rent, function()
			act("Counting out the cash…", "rent", place.id, "dirty")
		end)
	end

	-- perks
	local perks = card(2)
	Theme.caption("Perks", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = perks })
	for i, perk in v.perks do
		local status = if perk.earned
			then `<font color="#{C.Cash:ToHex()}">Earned</font>`
			else `<font color="#{C.TextDim:ToHex()}">{perk.need} · {perk.have}/{perk.of}</font>`
		text(perks, i * 2, `<b>{perk.name}</b>  {status}`, 13)
		text(perks, i * 2 + 1, PERK_TEXT[perk.id] or "", 12, C.TextDim)
	end

	-- lieutenant
	local lt = card(3)
	Theme.caption("Lieutenant", { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 1, Parent = lt })
	if v.sworn then
		text(lt, 2, `Sworn to <font color="#{(v.sworn.color :: Color3):ToHex()}"><b>{v.sworn.name}</b></font>. Their jobs pay 20% more and never cheat you; everyone else's earn half the reputation.`, 12)
		button(lt, 3, `Quit (−15 rep with {v.sworn.name})`, true, function()
			act("Handing back the keys…", "quit")
		end)
	elseif #v.offers > 0 then
		for i, offer in v.offers do
			text(lt, i * 3, `<font color="#{(offer.color :: Color3):ToHex()}"><b>{offer.name}</b></font> want you as a lieutenant: 20% more on their jobs and no cheating, but half the reputation from anyone else.`, 12)
			button(lt, i * 3 + 1, `Swear to {offer.name}`, true, function()
				if act("Shaking on it…", "accept", offer.id) then
					HudController.notify("cash", "Lieutenant", `You're with {offer.name} now.`, 5, true)
				end
			end)
			button(lt, i * 3 + 2, "Not now", true, function()
				act("Maybe later…", "decline", offer.id)
			end)
		end
	else
		text(lt, 2, `Nobody's offering yet. Reach {v.lieutenantRep} rep with a syndicate as a {string.upper(string.sub(v.lieutenantRank, 1, 1)) .. string.sub(v.lieutenantRank, 2)} or above.`, 12, C.TextDim)
	end
end

local refreshing = false

refresh = function()
	if refreshing then
		return
	end
	refreshing = true
	sinceRefresh = 0
	local ok, result = pcall(function()
		return getCrew:InvokeServer()
	end)
	story = StoryCards.fetch() or story
	refreshing = false
	if ok and typeof(result) == "table" then
		view = result
		paint()
	else
		setStatus("No signal. Try again.", C.Danger)
	end
end

function CrewApp.build(page: Frame)
	local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
	Theme.label({ Text = "Crew", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, 0, 0, 28), Parent = header })
	statusLabel = Theme.label({ Text = "Your people, your place, your perks", TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })
	list = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -20, 1, -62),
		Position = UDim2.fromOffset(14, 62),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.TextDim,
		Parent = page,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = list })
	Theme.new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = list })
end

function CrewApp.shown()
	task.spawn(refresh)
end

function CrewApp.update(dt: number)
	sinceRefresh += dt
	if sinceRefresh >= REFRESH_SECONDS and not busy then
		task.spawn(refresh)
	end
end

return CrewApp
