--!strict
-- The arena (Config.Pvp.Arena): 1 on 1 or 2 on 2, joined from the Rivals app wherever you are. Everyone
-- has the same gear, nobody's really knocked out, and there's nothing to win or lose but the match.
-- You're put back exactly where you were afterwards.
--
-- Not with a job on, wanted, or with a price on your head: it's no place to hide.
--
-- For everyone else, a player in here has the attribute Arena (the match's id), and ArenaSide.
-- Remote: ArenaUpdate (server -> client): the match, whenever it moves on (nil: it's over).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local ArenaRoom = require(script.Parent.Parent.Combat.ArenaRoom)
local CombatService = require(script.Parent.CombatService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PvpService = require(script.Parent.PvpService)

local CFG = Config.Pvp.Arena
-- a car slower than this can be left where it is
local STOPPED = 6

type Mode = { Id: string, Name: string, Side: number }
type Fighter = { player: Player, side: number, place: number, back: CFrame, health: number, out: boolean }
type Match = {
	id: string,
	mode: Mode,
	room: ArenaRoom.Room,
	fighters: { Fighter },
	scores: { number },
	stage: "count" | "fight" | "break" | "over",
	endsAt: number,
	-- tests: seconds are shorter
	quick: number,
}

local ArenaService = {}

local update = Remotes.event("ArenaUpdate")
local notice = Remotes.event("Notice")
local rooms: { { room: ArenaRoom.Room, busy: boolean } } = {}
local waiting: { [string]: { Player } } = {}
local told: { [Player]: boolean } = {}
local matches: { [string]: Match } = {}
local count = 0

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function matchOf(player: Player): (Match?, Fighter?)
	local match = matches[(player:GetAttribute("Arena") :: string?) or ""]
	for _, fighter in if match then match.fighters else {} do
		if fighter.player == player then
			return match, fighter
		end
	end
	return nil, nil
end

-- Why the player can't go in right now (nil: they can).
local function busy(player: Player): string?
	if not PlayerDataService.get(player) then
		return "Still loading your save"
	elseif player:GetAttribute("Arena") then
		return "You're in a match"
	elseif player:GetAttribute("Jailed") then
		return "Not from a jail cell"
	elseif HeatService.isWanted(player) then
		return "Lose the police first"
	elseif player:GetAttribute("Price") then
		return "Not with a price on your head"
	elseif JobService.isOnJob(player) or player:GetAttribute("HasCargo") or player:GetAttribute("HotCrate") or player:GetAttribute("HeistRole") then
		return "Finish what you're doing first"
	end
	local host = PartnerService.hostOf(player)
	if host and JobService.isOnJob(host) then
		return `You're on {host.DisplayName}'s job`
	end
	local humanoid, root = humanoidOf(player), rootOf(player)
	if not humanoid or not root or humanoid.Health <= 0 or root.Anchored then
		return "Give it a moment"
	end
	return nil
end

local function moving(player: Player): boolean
	local humanoid, root = humanoidOf(player), rootOf(player)
	return humanoid ~= nil and root ~= nil and (humanoid.SeatPart ~= nil or humanoid.FloorMaterial == Enum.Material.Air) and root.AssemblyLinearVelocity.Magnitude > STOPPED
end

local function leaveQueue(player: Player): boolean
	local was = false
	for _, list in waiting do
		local at = table.find(list, player)
		if at then
			table.remove(list, at)
			was = true
		end
	end
	told[player] = nil
	return was
end

---------------------------------------------------------------------------------------------------
-- A match
---------------------------------------------------------------------------------------------------

local function names(match: Match, side: number, except: Player?): { string }
	local list = {}
	for _, fighter in match.fighters do
		if fighter.side == side and fighter.player ~= except then
			table.insert(list, fighter.player.DisplayName)
		end
	end
	return list
end

local function send(match: Match, textFor: ((side: number) -> string)?, winner: number?)
	for _, fighter in match.fighters do
		if fighter.player.Parent ~= Players then
			continue
		end
		local view: Types.ArenaView = {
			stage = match.stage,
			mode = match.mode.Name,
			side = fighter.side,
			mine = match.scores[fighter.side],
			theirs = match.scores[3 - fighter.side],
			of = CFG.WinRounds,
			endsAt = match.endsAt,
			mates = names(match, fighter.side, fighter.player),
			foes = names(match, 3 - fighter.side),
			text = if textFor then textFor(fighter.side) else nil,
			won = if winner then winner == fighter.side else nil,
		}
		update:FireClient(fighter.player, view)
	end
end

local function put(player: Player, at: CFrame, held: boolean)
	local character, root, humanoid = player.Character, rootOf(player), humanoidOf(player)
	if not character or not root or not humanoid then
		return
	end
	if humanoid.SeatPart then
		humanoid.Sit = false
		task.wait(0.1)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = held
	character:PivotTo(at)
end

-- How many of a side are still in the round, and their health all together.
local function standing(match: Match, side: number): (number, number)
	local left, health = 0, 0
	for _, fighter in match.fighters do
		local humanoid = humanoidOf(fighter.player)
		if fighter.side == side and not fighter.out and humanoid then
			left += 1
			health += humanoid.Health
		end
	end
	return left, health
end

local function present(match: Match, side: number): number
	local left = 0
	for _, fighter in match.fighters do
		left += if fighter.side == side then 1 else 0
	end
	return left
end

local function goOut(match: Match, fighter: Fighter)
	if fighter.out then
		return
	end
	fighter.out = true
	local humanoid = humanoidOf(fighter.player)
	if humanoid then
		humanoid:UnequipTools()
		humanoid.Health = humanoid.MaxHealth
	end
	put(fighter.player, match.room.booth[(fighter.side - 1) * 2 + fighter.place], false)
end

local function sendBack(fighter: Fighter)
	local player = fighter.player
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("Arena", nil)
	player:SetAttribute("ArenaSide", nil)
	update:FireClient(player, nil)
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		humanoid:UnequipTools()
		humanoid.Health = fighter.health
		PvpService.protect(player)
		put(player, fighter.back, true)
		task.spawn(function()
			pcall(player.RequestStreamAroundAsync, player, fighter.back.Position, 4)
			local root = rootOf(player)
			if root then
				root.Anchored = false
			end
		end)
	end
	CombatService.refill(player)
end

local function waitUntil(match: Match, seconds: number, done: (() -> boolean)?)
	local untilTime = os.clock() + seconds * match.quick
	match.endsAt = workspace:GetServerTimeNow() + seconds * match.quick
	return function()
		while os.clock() < untilTime and present(match, 1) > 0 and present(match, 2) > 0 do
			if done and done() then
				return
			end
			task.wait(0.1)
		end
	end
end

local function run(match: Match)
	local rounds = 0
	while math.max(match.scores[1], match.scores[2]) < CFG.WinRounds and rounds < CFG.WinRounds * 2 + 1 do
		rounds += 1
		for _, fighter in match.fighters do
			fighter.out = false
			local humanoid = humanoidOf(fighter.player)
			if humanoid then
				humanoid.Health = humanoid.MaxHealth
			end
			put(fighter.player, match.room.starts[fighter.side][fighter.place], true)
			CombatService.refill(fighter.player)
		end
		match.stage = "count"
		local count = waitUntil(match, CFG.CountSeconds)
		send(match)
		count()
		match.stage = "fight"
		for _, fighter in match.fighters do
			local root = rootOf(fighter.player)
			if root then
				root.Anchored = false
			end
		end
		local fight = waitUntil(match, CFG.RoundSeconds, function()
			return standing(match, 1) == 0 or standing(match, 2) == 0
		end)
		send(match)
		fight()
		if present(match, 1) == 0 or present(match, 2) == 0 then
			break
		end
		-- more of them standing takes it, then more health
		local a, healthA = standing(match, 1)
		local b, healthB = standing(match, 2)
		local winner = if a ~= b then (if a > b then 1 else 2) elseif math.abs(healthA - healthB) > 1 then (if healthA > healthB then 1 else 2) else nil
		if winner then
			match.scores[winner] += 1
		end
		match.stage = "break"
		local rest = waitUntil(match, CFG.BreakSeconds)
		send(match, function(side)
			return if not winner then "Nobody takes that one" elseif winner == side then "Your round" else "Their round"
		end)
		rest()
	end
	-- (whoever's still here, if the others have gone)
	local winner = if present(match, 1) == 0
		then 2
		elseif present(match, 2) == 0 then 1
		elseif match.scores[1] ~= match.scores[2] then (if match.scores[1] > match.scores[2] then 1 else 2)
		else nil
	match.stage = "over"
	match.endsAt = workspace:GetServerTimeNow() + CFG.BreakSeconds * match.quick
	send(match, function(side)
		return if not winner then "A draw" elseif winner == side then "You win" else "They win"
	end, winner)
	for _, fighter in match.fighters do
		Analytics.event(fighter.player, "ArenaMatch", match.scores[fighter.side], { match.mode.Id, if not winner then "draw" elseif winner == fighter.side then "won" else "lost" })
	end
	-- (a moment to take it in, whoever's here)
	local untilTime = os.clock() + CFG.BreakSeconds * match.quick
	while os.clock() < untilTime do
		task.wait(0.1)
	end
end

local function close(match: Match)
	matches[match.id] = nil
	for _, fighter in match.fighters do
		sendBack(fighter)
	end
	for _, entry in rooms do
		if entry.room == match.room then
			entry.busy = false
		end
	end
end

-- Puts players on sides: people who know each other together, where that works out.
local function sides(players: { Player }, size: number): { { Player } }
	if size == 1 then
		return { { players[1] }, { players[2] } }
	end
	for other = 2, #players do
		if PvpService.allies(players[1], players[other]) then
			local a, b = { players[1], players[other] }, {}
			for i, player in players do
				if i ~= 1 and i ~= other then
					table.insert(b, player)
				end
			end
			return { a, b }
		end
	end
	if PvpService.allies(players[2], players[3]) then
		return { { players[1], players[4] }, { players[2], players[3] } }
	elseif PvpService.allies(players[2], players[4]) then
		return { { players[1], players[3] }, { players[2], players[4] } }
	end
	return { { players[1], players[2] }, { players[3], players[4] } }
end

local function begin(mode: Mode, players: { Player }, quick: number): Match?
	local free = nil
	for _, entry in rooms do
		if not entry.busy then
			free = entry
			break
		end
	end
	if not free then
		return nil
	end
	free.busy = true
	count += 1
	local match: Match = { id = `match{count}`, mode = mode, room = free.room, fighters = {}, scores = { 0, 0 }, stage = "count", endsAt = 0, quick = quick }
	matches[match.id] = match
	for side, members in sides(players, mode.Side) do
		for place, player in members do
			leaveQueue(player)
			local root, humanoid = rootOf(player), humanoidOf(player)
			table.insert(match.fighters, {
				player = player,
				side = side,
				place = place,
				back = if root then root.CFrame else CFrame.new(0, 10, 0),
				health = if humanoid then humanoid.Health else 100,
				out = false,
			})
			player:SetAttribute("ArenaSide", side)
			player:SetAttribute("Arena", match.id)
			task.spawn(function()
				pcall(player.RequestStreamAroundAsync, player, match.room.starts[side][place].Position, 4)
			end)
		end
	end
	task.spawn(function()
		local ok, err = pcall(run, match)
		if not ok then
			warn("[ArenaService]", err)
		end
		close(match)
	end)
	return match
end

local function fill(quick: number?)
	for _, mode in CFG.Modes do
		local list = waiting[mode.Id]
		local ready = {}
		for _, player in table.clone(list) do
			local why = busy(player)
			if player.Parent ~= Players then
				leaveQueue(player)
			elseif not why and not moving(player) and #ready < mode.Side * 2 then
				table.insert(ready, player)
			end
		end
		if #ready == mode.Side * 2 then
			begin(mode, ready, quick or 1)
		elseif #list >= mode.Side * 2 then
			-- (somebody's holding it up)
			for _, player in list do
				if not table.find(ready, player) and not told[player] then
					told[player] = true
					notice:FireClient(player, "arena", `Your match is ready. {busy(player) or "Stop somewhere first"}.`)
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------

function ArenaService.join(player: Player, modeId: unknown): (boolean, string?)
	for _, mode in CFG.Modes do
		if mode.Id == modeId then
			local why = busy(player)
			if why then
				return false, why
			end
			leaveQueue(player)
			table.insert(waiting[mode.Id], player)
			-- (after they've had their answer)
			task.defer(fill)
			return true, nil
		end
	end
	return false, "Bad request"
end

-- Out of the queue, or out of the match (the other side has it).
function ArenaService.leave(player: Player): boolean
	if leaveQueue(player) then
		return true
	end
	local match, fighter = matchOf(player)
	if not match or not fighter then
		return false
	end
	table.remove(match.fighters, table.find(match.fighters, fighter) :: number)
	sendBack(fighter)
	return true
end

function ArenaService.view(player: Player): any
	local modes = {}
	for _, mode in CFG.Modes do
		table.insert(modes, { id = mode.Id, name = mode.Name, waiting = #waiting[mode.Id], need = mode.Side * 2, queued = table.find(waiting[mode.Id], player) ~= nil })
	end
	return { modes = modes, inMatch = matchOf(player) ~= nil }
end

function ArenaService.init()
	local folder = Instance.new("Folder")
	folder.Name = "Arena"
	for i = 1, CFG.Rooms do
		local room = ArenaRoom.build(Vector3.new((i - 1) * 400, CFG.Height, 0), `Room{i}`)
		room.model.Parent = folder
		rooms[i] = { room = room, busy = false }
	end
	folder.Parent = workspace
	for _, mode in CFG.Modes do
		waiting[mode.Id] = {}
	end
	PvpService.addGround({
		friendly = true,
		allow = function(attacker, victim)
			local a, one = matchOf(attacker)
			local b, two = matchOf(victim)
			if not a and not b then
				return nil
			end
			return a == b and one ~= nil and two ~= nil and one.side ~= two.side and not one.out and not two.out and (a :: Match).stage == "fight"
		end,
		down = function(_, victim)
			local match, fighter = matchOf(victim)
			if match and fighter then
				goOut(match, fighter)
			end
		end,
		count = function(player, item)
			return if player:GetAttribute("Arena") then (CFG.Loadout :: any)[item] or 0 else nil
		end,
	})
	local function onPlayer(player: Player)
		-- reset their character in there: they're out of it altogether
		player.CharacterAdded:Connect(function()
			local match, fighter = matchOf(player)
			if match and fighter then
				table.remove(match.fighters, table.find(match.fighters, fighter) :: number)
				player:SetAttribute("Arena", nil)
				player:SetAttribute("ArenaSide", nil)
				update:FireClient(player, nil)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		leaveQueue(player)
		local match, fighter = matchOf(player)
		if match and fighter then
			table.remove(match.fighters, table.find(match.fighters, fighter) :: number)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			fill()
			-- anyone who's got out of the room somehow goes back in
			for _, match in matches do
				for _, fighter in match.fighters do
					local root = rootOf(fighter.player)
					local at = if root then root.Position else match.room.low
					if at ~= at:Max(match.room.low) or at ~= at:Min(match.room.high) then
						put(fighter.player, match.room.starts[fighter.side][fighter.place], match.stage == "count")
					end
				end
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsRivals)
---------------------------------------------------------------------------------------------------

-- A match between these players, with everything but the fighting `quick` times as long.
function ArenaService.debugStart(modeId: string, players: { Player }, quick: number): any
	for _, mode in CFG.Modes do
		if mode.Id == modeId then
			return begin(mode, players, quick)
		end
	end
	return nil
end

function ArenaService.debugSides(players: { Player }): { { Player } }
	return sides(players, #players / 2)
end

function ArenaService.debugRoom(): ArenaRoom.Room
	return rooms[1].room
end

return ArenaService
