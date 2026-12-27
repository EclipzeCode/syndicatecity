--!strict
-- How far each player is through the tales (Shared/Tales): which chapters their reputation has opened,
-- the clues they've found, what they've said and how each one ended, which tale they're following, and
-- who rings them when there's something new. StoryService runs the chapters themselves and tells this
-- when one's done.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Tales = require(ReplicatedStorage.Shared.Tales)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local FeatService = require(script.Parent.FeatService)
local GuideService = require(script.Parent.GuideService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local ReputationService = require(script.Parent.ReputationService)

local TaleBook = {}

-- how long after anything's finished before somebody rings about the next, and between two calls
local QUIET, BETWEEN = 45, 150

export type Next = { id: string, name: string, line: string, who: string, whoId: string, place: string, at: Vector3, need: string? }
export type Entry = {
	id: string,
	name: string,
	about: string,
	lead: string,
	color: Color3,
	glyph: string,
	done: number,
	-- each chapter's name, and what happened (once it's done)
	chapters: { { name: string, recap: string? } },
	next: Next?,
	-- "on" (being played), "held", "ready", "waiting" (for reputation or a rank) or "done"
	state: string,
	doing: string?,
	clues: { string },
	ending: string?,
	map: any?,
	-- its clothes, once it's done, and whether they've got them on
	wear: { name: string, on: boolean }?,
}

local callEvent = Remotes.event("TaleCall")
local changedEvent = Remotes.event("TalesChanged")
local clueEvent = Remotes.event("TaleClue")
local quietUntil: { [Player]: number } = {}
local MAGS = { color = Color3.fromRGB(238, 120, 104), glyph = "✉" }

local function stateOf(player: Player): (Tales.State?, Missions.State?)
	local data = PlayerDataService.get(player)
	if not data then
		return nil, nil
	end
	return data.tales, data.story
end

-- Opens whatever their reputation has come to. Once open, a chapter stays open.
local function refresh(player: Player, tale: Tales.Tale, state: Tales.State, story: Missions.State): Tales.Progress
	local p = Tales.progress(state, tale.id)
	local open = if tale.legend then 1 elseif tale.syndicate ~= ""
		then Tales.opens(ReputationService.get(player, tale.syndicate))
		elseif Tales.allDone(state, story.done) then #tale.chapters
		else 0
	p.open = math.max(p.open, open)
	return p
end

function TaleBook.progress(player: Player, id: string): Tales.Progress?
	local state, story = stateOf(player)
	local tale = Tales.get(id)
	return if state and story and tale then refresh(player, tale, state, story) else nil
end

-- The rank a tale's waiting for them to reach, if it is. One they've begun stays open to them.
local function lockedBy(player: Player, tale: Tales.Tale, p: Tales.Progress, story: Missions.State): string?
	local first = Tales.mission(tale.id, 1)
	if not first or p.done > 0 or story.holds[first.id] or story.mission == first.id then
		return nil
	end
	local rank = ProgressionService.rank(player).Id
	return if Unlocks.allows(rank, first.rank) then nil else first.rank
end

-- The chapters they could start now.
function TaleBook.open(player: Player): { Missions.Mission }
	local list = {}
	local state, story = stateOf(player)
	if state and story then
		for _, tale in Tales.List do
			local p = refresh(player, tale, state, story)
			local n, ready = Tales.following(tale, p)
			local mission = n and Tales.mission(tale.id, n)
			if mission and ready and not lockedBy(player, tale, p, story) then
				table.insert(list, mission)
			end
		end
	end
	return list
end

function TaleBook.changed(player: Player)
	if player.Parent then
		changedEvent:FireClient(player)
	end
end

-- Writes how a finished tale ended on the player, for whatever it goes on changing (Jobs/Endings, and the
-- client: HarborController).
function TaleBook.mark(player: Player)
	local state, story = stateOf(player)
	for _, tale in Tales.List do
		local p = state and state.list[tale.id]
		local over = p ~= nil and p.done >= #tale.chapters
		player:SetAttribute(`Ending_{tale.id}`, if p and over then p.choice else nil)
		if tale.id == "cards" then
			-- (June has Mags' desk, once she's nothing left to ask for up at the overlook)
			player:SetAttribute("Tale_desk", if p and over and p.choice == "hand" then (if story and story.extra.june2 then "june" else "empty") else nil)
		end
		player:SetAttribute(`Done_{tale.id}`, if p then p.done else 0)
		-- (what's being built goes up as they work for them: Server/Story/Aftermath)
		local jobs = p and p.jobs or 0
		player:SetAttribute(`Stage_{tale.id}`, if not over then nil elseif jobs >= 8 then 3 elseif jobs >= 3 then 2 else 1)
	end
end

-- A chapter's done.
function TaleBook.finished(player: Player, mission: Missions.Mission)
	quietUntil[player] = os.clock() + QUIET
	local state, story = stateOf(player)
	local tale = Tales.get(mission.tale)
	if not state or not story or not tale then
		return
	end
	local p = Tales.progress(state, tale.id)
	p.done = math.max(p.done, mission.chapter or 0)
	if tale.legend and tale.endings.done then
		p.choice = "done"
	end
	if tale.syndicate ~= "" then
		ReputationService.add(player, tale.syndicate, Tales.Gives)
	end
	TaleBook.mark(player)
	if p.done >= #tale.chapters then
		FeatService.reach(player, `tale_{tale.id}`, 1)
	end
end

-- The speedway: their best lap, and a new one if it's quicker.
function TaleBook.lap(player: Player, seconds: number?): number?
	local p = TaleBook.progress(player, "lap")
	if p and seconds then
		p.best = math.min(p.best or math.huge, seconds)
	end
	return p and p.best
end

-- Finds a clue. Returns whether it's new to them.
function TaleBook.find(player: Player, taleId: string, clueId: string): boolean
	local p = TaleBook.progress(player, taleId)
	local tale = Tales.get(taleId)
	if not p or not tale or p.clues[clueId] then
		return false
	end
	for _, chapter in tale.chapters do
		if chapter.clue and chapter.clue.id == clueId then
			p.clues[clueId] = true
			clueEvent:FireClient(player, { tale = taleId, clue = clueId })
			TaleBook.changed(player)
			return true
		end
	end
	return false
end

function TaleBook.track(player: Player, id: unknown): (boolean, string?)
	local state = stateOf(player)
	if not state or (id ~= "" and id ~= "mags" and not Tales.get(id)) then
		return false, "Bad request"
	end
	state.track = id :: string
	TaleBook.changed(player)
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- The Tales app
---------------------------------------------------------------------------------------------------

local function rankIndex(player: Player): number
	return Goals.index(ProgressionService.rank(player).Id)
end

local function nextOf(mission: Missions.Mission, name: string, line: string, need: string?): Next
	local person = (Missions.People :: any)[mission.who]
	local place = (Missions.Places :: any)[person.place]
	return { id = mission.id, name = name, line = line, who = person.name, whoId = mission.who, place = place.name, at = place.at, need = need }
end

local function status(story: Missions.State, id: string, running: string?, open: boolean): string
	return if running == id then "on" elseif story.holds[id] then "held" elseif open then "ready" else "waiting"
end

-- Every tale they know about. `running`: the mission they're on, and what it wants (`doing`).
function TaleBook.view(player: Player, running: string?, doing: string?): any
	local state, story = stateOf(player)
	if not state or not story then
		return nil
	end
	local entries: { Entry } = {}
	do
		local chapters = {}
		for i, mission in Missions.Main do
			table.insert(chapters, { name = mission.name, recap = if i <= story.done then mission.about else nil })
		end
		local mission = Missions.nextMain(story)
		local open = mission ~= nil and rankIndex(player) >= Goals.index(mission.rank)
		local now = if mission then status(story, mission.id, running, open) else "done"
		table.insert(entries, {
			id = "mags", name = "Work for Mags", about = "She finds work for people, and people for work.", lead = "Mags",
			color = MAGS.color, glyph = MAGS.glyph, done = story.done, chapters = chapters,
			next = if mission then nextOf(mission, mission.name, mission.about, if open then nil else `Opens when you're a {(Config.Progression.Ranks :: any)[Goals.index(mission.rank)].Name}.`) else nil,
			state = now, doing = if now == "on" then doing else nil, clues = {},
		})
	end
	for _, tale in Tales.List do
		if not Tales.isReady(tale.id) then
			continue
		end
		local p = refresh(player, tale, state, story)
		-- (the last one's nobody's business till the others are done)
		if tale.syndicate == "" and p.open == 0 then
			continue
		end
		local first = Tales.mission(tale.id, 1)
		local begun = first ~= nil and (running == first.id or story.holds[first.id] ~= nil)
		if tale.legend and p.done == 0 and not begun then
			continue
		end
		local chapters = {}
		for i, chapter in tale.chapters do
			-- (the ones ahead are only a name once they're next)
			table.insert(chapters, { name = if i <= p.done + 1 then chapter.name else "?", recap = if i <= p.done then chapter.recap else nil })
		end
		local n, open = Tales.following(tale, p)
		local mission = n and Tales.mission(tale.id, n)
		local rank = lockedBy(player, tale, p, story)
		open = open and not rank
		local now = if mission then status(story, mission.id, running, open) else "done"
		local clues = {}
		for id in p.clues do
			table.insert(clues, id)
		end
		table.insert(entries, {
			id = tale.id, name = tale.name, about = tale.about, lead = (Missions.People :: any)[tale.lead].name,
			color = tale.color, glyph = tale.glyph, done = p.done, chapters = chapters,
			next = if mission and n then nextOf(mission, tale.chapters[n].name, tale.chapters[n].line, if open then nil elseif rank then `Opens when you're a {Unlocks.name(rank)}. You're a {ProgressionService.rank(player).Name}.` else `Opens at {Tales.Needs[n]} reputation with {tale.crew}. You have {ReputationService.get(player, tale.syndicate)}.`) else nil,
			state = now, doing = if now == "on" then doing else nil, clues = clues,
			map = if tale.legend and begun and first then first.map else nil,
			ending = if now == "done" then tale.endings[p.choice] else nil,
			wear = if now == "done" and tale.wear then { name = tale.wear.name, on = state.wear == tale.id } else nil,
		})
	end
	-- the hands' own, and anything else that was put down halfway
	local others = {}
	for _, mission in Missions.open(story, rankIndex(player), Goals.index) do
		if mission.hand then
			table.insert(others, { next = nextOf(mission, mission.name, mission.about), state = status(story, mission.id, running, true) })
		end
	end
	for id in story.holds do
		local mission = Missions.get(id)
		if mission and mission.side and id ~= running then
			table.insert(others, { next = nextOf(mission, mission.name, mission.about), state = "held" })
		end
	end
	return { track = state.track, tales = entries, others = others, running = running, seen = state.seen }
end

---------------------------------------------------------------------------------------------------
-- They ring you
---------------------------------------------------------------------------------------------------

-- Rings about the next thing they haven't been told of, if it's a good moment. Returns whose it was.
function TaleBook.ring(player: Player, busy: boolean): string?
	local state, story = stateOf(player)
	if not state or not story or busy or os.clock() < (quietUntil[player] or 0) then
		return nil
	elseif GuideService.isActive(player) or JobService.hasJob(player) or player:GetAttribute("Jailed") or player:GetAttribute("OnDuty") or player:GetAttribute("Arena") or player:GetAttribute("Heist") or player:GetAttribute("Racing") then
		return nil
	end
	local function call(id: string, name: string, color: Color3, line: string, mission: Missions.Mission)
		quietUntil[player] = os.clock() + BETWEEN
		local person = (Missions.People :: any)[mission.who]
		callEvent:FireClient(player, { tale = id, name = name, color = color, line = line, at = (Missions.Places :: any)[person.place].at, who = person.name })
	end
	for _, tale in Tales.List do
		local p = if Tales.isReady(tale.id) and not tale.legend then refresh(player, tale, state, story) else nil
		if p then
			local n, open = Tales.following(tale, p)
			local mission = n and Tales.mission(tale.id, n)
			if n and mission and open and p.called < n and not lockedBy(player, tale, p, story) then
				p.called = n
				call(tale.id, if tale.syndicate == "" then "June" else (Missions.People :: any)[tale.lead].name, tale.color, if n == 1 then tale.call else tale.again, mission)
				return tale.id
			end
		end
	end
	local mission = Missions.nextMain(story)
	if mission and state.called <= story.done and rankIndex(player) >= Goals.index(mission.rank) then
		state.called = story.done + 1
		call("mags", (Missions.People :: any)[mission.who].name, MAGS.color, if story.done == 0 then "You're the new courier, aren't you? Mags, at the Sunset Motel. I've got something for you, if you can keep your nose out of it." else `{mission.about} Come and see me.`, mission)
		return "mags"
	end
	return nil
end

function TaleBook.init(isBusy: (Player) -> boolean)
	PlayerDataService.onLoaded(function(player)
		TaleBook.mark(player)
	end)
	JobService.onStatus(function(player, status, contract)
		local state = stateOf(player)
		local p = state and contract and contract.syndicateId and state.list[contract.syndicateId]
		if status == "delivered" and p and player:GetAttribute(`Ending_{contract.syndicateId}`) then
			p.jobs = (p.jobs or 0) + 1
			TaleBook.mark(player)
		end
	end)
	PlayerDataService.onLeft(function(player)
		quietUntil[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in Players:GetPlayers() do
				if not quietUntil[player] then
					quietUntil[player] = os.clock() + QUIET
				end
				if player:GetAttribute("ClientReady") then
					TaleBook.ring(player, isBusy(player))
				end
			end
		end
	end)
end

-- Studio test hook: as if nobody had rung for a while.
function TaleBook.debugQuiet(player: Player, seconds: number)
	quietUntil[player] = os.clock() + seconds
end

return TaleBook
