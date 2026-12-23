--!strict
-- The Backlot's pool tables (rules and physics: Shared/Pool; client: PoolController). One player can
-- knock balls about on their own; when a second sits down it's a game: pot your three, then the
-- black. The server works every shot out and says who's won. Clients are told the shot and show it
-- themselves, and the balls are put where they ended up once it's over.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pool = require(ReplicatedStorage.Shared.Pool)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local BacklotProps = require(script.Parent.Parent.Vehicles.BacklotProps)
local FeatService = require(script.Parent.FeatService)

local CFG = Config.Backlot

local PoolService = {}

type Game = {
	index: number,
	table: BacklotProps.Table,
	players: { Player },
	balls: Pool.Balls,
	groups: { [Player]: Pool.Group },
	turn: number,
	-- the balls are rolling until then
	rolling: number,
	-- whoever's turn it is has till then
	clock: number,
	shots: number,
	note: string,
	over: boolean,
}

local games: { Game } = {}
local gameOf: { [Player]: Game } = {}
local poolEvent = Remotes.event("Pool")

local function place(game: Game)
	for i, part in game.table.balls do
		local b = game.balls[i]
		part.Transparency = if b then 0 else 1
		if b then
			part.CFrame = game.table.cloth * CFrame.new(b.x, Pool.Radius, b.z)
		end
	end
end

local function nameOf(player: Player): string
	return player.DisplayName
end

local function view(game: Game, player: Player): any
	local turn = game.players[game.turn]
	return {
		index = game.index,
		cloth = game.table.cloth,
		balls = game.balls,
		solo = #game.players == 1,
		mine = turn == player,
		turn = if turn then nameOf(turn) else "",
		group = game.groups[player],
		note = game.note,
		over = game.over,
		clock = game.clock - os.clock(),
	}
end

local function tell(game: Game)
	for _, player in game.players do
		poolEvent:FireClient(player, "state", view(game, player))
	end
	local a, b = game.players[1], game.players[2]
	game.table.board.Text = if not a then "" elseif not b then `{nameOf(a)} is warming up` else `{nameOf(a)} vs {nameOf(b)}`
	game.table.prompt.Enabled = #game.players < 2
end

local function deal(game: Game, note: string)
	game.balls = Pool.rack()
	game.groups = {}
	game.turn = math.random(1, math.max(#game.players, 1))
	game.shots = 0
	game.over = false
	game.note = note
	game.rolling = 0
	game.clock = os.clock() + CFG.PoolClock
	place(game)
	tell(game)
end

local function finish(game: Game, winner: Player?, line: string)
	game.over = true
	game.note = line
	game.clock = os.clock() + 6
	if winner and #game.players == 2 then
		FeatService.count(winner, "pool")
		Analytics.event(winner, "PoolWin", game.shots)
	end
	tell(game)
	task.delay(6, function()
		if game.over and #game.players > 0 then
			deal(game, if #game.players == 1 then "Knock them about. Anyone can join in." else "New game.")
		end
	end)
end

function PoolService.leave(player: Player)
	local game = gameOf[player]
	if not game then
		return
	end
	gameOf[player] = nil
	player:SetAttribute("Playing", nil)
	local at = table.find(game.players, player)
	if at then
		table.remove(game.players, at)
	end
	poolEvent:FireClient(player, "state", nil)
	local other = game.players[1]
	if other then
		if not game.over and game.shots > 0 then
			game.turn = 1
			finish(game, nil, `{nameOf(player)} left the table.`)
		else
			deal(game, "Knock them about. Anyone can join in.")
		end
	else
		game.over = false
		game.balls = Pool.rack()
		place(game)
		tell(game)
	end
end

function PoolService.join(player: Player, index: number): boolean
	local game = games[index]
	local character = player.Character
	if not game or gameOf[player] or #game.players >= 2 or not character or player:GetAttribute("Jailed") or player:GetAttribute("Playing") then
		return false
	end
	table.insert(game.players, player)
	gameOf[player] = game
	player:SetAttribute("Playing", "pool")
	deal(game, if #game.players == 1 then "Knock them about. Anyone can join in." else `{nameOf(game.players[1])} vs {nameOf(player)}. Pot three of a color, then the black.`)
	return true
end

-- Someone takes a shot. Returns whether it counted.
function PoolService.shoot(player: Player, angle: unknown, power: unknown): boolean
	local game = gameOf[player]
	if not game or game.over or game.players[game.turn] ~= player or os.clock() < game.rolling then
		return false
	end
	if typeof(angle) ~= "number" or typeof(power) ~= "number" or angle ~= angle or power ~= power or math.abs(angle) > 100 then
		return false
	end
	local before = game.balls
	local shot = Pool.shoot(before, angle, power)
	local solo = #game.players == 1
	local verdict = Pool.judge(before, shot, if solo then nil else game.groups[player])
	game.shots += 1
	game.rolling = os.clock() + shot.seconds + 0.5
	game.clock = game.rolling + CFG.PoolClock
	-- (anyone close by sees it go, not only the two playing)
	for _, watcher in Players:GetPlayers() do
		local root = watcher.Character and watcher.Character.PrimaryPart
		if gameOf[watcher] == game or (root and (root.Position - game.table.cloth.Position).Magnitude < 90) then
			poolEvent:FireClient(watcher, "shot", { index = game.index, cloth = game.table.cloth, balls = before, angle = angle, power = math.clamp(power, 0.04, 1) })
		end
	end
	local after = Pool.copy(shot.frames[#shot.frames])
	task.delay(shot.seconds + 0.4, function()
		if games[game.index] ~= game or game.balls ~= before then
			return
		end
		if not after[1] then
			Pool.respot(after)
		end
		game.balls = after
		place(game)
		if solo and #game.players == 1 then
			local left = Pool.left(after, "gold") + Pool.left(after, "navy") + (if after[8] then 1 else 0)
			if left == 0 then
				finish(game, nil, `Cleared the table in {game.shots} shots.`)
			else
				game.note = verdict.foul or `{left} to go`
				tell(game)
			end
			return
		elseif #game.players < 2 then
			return
		end
		local other = game.players[3 - game.turn]
		if verdict.won ~= nil then
			local winner = if verdict.won then player else other
			finish(game, winner, if verdict.won then `{nameOf(player)} pots the black and wins!` else `{nameOf(player)} lost the black. {nameOf(other)} wins!`)
			return
		end
		if verdict.group and not game.groups[player] then
			game.groups[player] = verdict.group
			game.groups[other] = if verdict.group == "gold" then "navy" else "gold"
		end
		if not verdict.again then
			game.turn = 3 - game.turn
		end
		game.note = if verdict.foul then `{verdict.foul}.` elseif verdict.again then "Go again." else ""
		tell(game)
	end)
	return true
end

function PoolService.init()
	if not CFG.Enabled then
		return
	end
	for index, t in BacklotProps.build().tables do
		local game: Game = {
			index = index,
			table = t,
			players = {},
			balls = Pool.rack(),
			groups = {},
			turn = 1,
			rolling = 0,
			clock = math.huge,
			shots = 0,
			note = "",
			over = false,
		}
		games[index] = game
		place(game)
		tell(game)
		t.prompt.Triggered:Connect(function(player)
			PoolService.join(player, index)
		end)
	end
	poolEvent.OnServerEvent:Connect(function(player: Player, what: unknown, angle: unknown, power: unknown)
		if what == "shoot" then
			PoolService.shoot(player, angle, power)
		elseif what == "leave" then
			PoolService.leave(player)
		end
	end)
	Players.PlayerRemoving:Connect(PoolService.leave)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, game in games do
				for _, player in table.clone(game.players) do
					local root = player.Character and player.Character.PrimaryPart
					if not root or (root.Position - game.table.cloth.Position).Magnitude > 26 or player:GetAttribute("Jailed") then
						PoolService.leave(player)
					end
				end
				if #game.players == 2 and not game.over and os.clock() > game.clock then
					game.note = `{nameOf(game.players[game.turn])} took too long.`
					game.turn = 3 - game.turn
					game.clock = os.clock() + CFG.PoolClock
					tell(game)
				end
			end
		end
	end)
end

-- Studio test hooks
function PoolService.debugGame(index: number): Game
	return games[index]
end

return PoolService
