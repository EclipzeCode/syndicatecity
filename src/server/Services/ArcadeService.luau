--!strict
-- Darts and the arcade machines at the Backlot (sums: Shared/Arcade; client: ArcadeController). The
-- dart board's scored here, dart by dart, and the darts stand in it for everyone to see. The
-- machines' games run on the player's own screen; a score's only taken if it could have been had in
-- the time. The best so far on this server's on the board or the screen, and a player's own best is
-- saved (Data.games). There's no money in it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arcade = require(ReplicatedStorage.Shared.Arcade)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Analytics = require(script.Parent.Parent.Analytics)
local BacklotProps = require(script.Parent.Parent.Vehicles.BacklotProps)
local FeatService = require(script.Parent.FeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local CFG = Config.Backlot

local ArcadeService = {}

type Play = { kind: string, index: number, from: number, last: number, darts: number, score: number, stuck: { Instance } }

local arcade = Remotes.event("Arcade")
local playing: { [Player]: Play } = {}
-- game -> the best on this server
local records: { [string]: { name: string, score: number } } = {}

local function show(kind: string)
	local record = records[kind]
	local built = BacklotProps.build()
	if kind == "darts" then
		for _, board in built.boards do
			board.label.Text = if record then `{record.name} · {record.score}` else "DARTS"
		end
		return
	end
	for _, machine in built.machines do
		if machine.game == kind then
			machine.label.Text = if record then `BEST TODAY\n{record.name}\n{record.score}` else `{Arcade.Games[kind].name}\nPress to play`
		end
	end
end

-- Files a finished score: their own best, and the server's.
local function file(player: Player, kind: string, score: number): boolean
	local data = PlayerDataService.get(player)
	local best = false
	if data and score > (data.games[kind] or 0) then
		data.games[kind] = score
		best = true
	end
	local record = records[kind]
	if score > 0 and (not record or score > record.score) then
		records[kind] = { name = player.DisplayName, score = score }
		show(kind)
	end
	FeatService.reach(player, kind, score)
	Analytics.event(player, "Arcade", score, { kind })
	return best
end

function ArcadeService.stop(player: Player)
	local play = playing[player]
	if not play then
		return
	end
	playing[player] = nil
	player:SetAttribute("Playing", nil)
	for _, dart in play.stuck do
		dart:Destroy()
	end
	arcade:FireClient(player, "stop")
end

local function begin(player: Player, kind: string, index: number, info: any): boolean
	if playing[player] or player:GetAttribute("Jailed") or player:GetAttribute("Playing") or not player.Character then
		return false
	end
	playing[player] = { kind = kind, index = index, from = os.clock(), last = 0, darts = 0, score = 0, stuck = {} }
	player:SetAttribute("Playing", kind)
	local data = PlayerDataService.get(player)
	info.best = data and data.games[kind] or 0
	arcade:FireClient(player, kind, info)
	return true
end

function ArcadeService.darts(player: Player, index: number): boolean
	local board = BacklotProps.build().boards[index]
	if not board then
		return false
	end
	for _, play in playing do
		if play.kind == "darts" and play.index == index then
			return false
		end
	end
	return begin(player, "darts", index, { board = board.board, stand = board.stand })
end

function ArcadeService.machine(player: Player, index: number): boolean
	local machine = BacklotProps.build().machines[index]
	return machine ~= nil and begin(player, machine.game, index, { spot = machine.spot.Position })
end

local function stick(play: Play, board: CFrame, x: number, y: number)
	-- (a fresh three: the last ones come out)
	if play.darts % 3 == 1 then
		for _, dart in play.stuck do
			dart:Destroy()
		end
		table.clear(play.stuck)
	end
	-- the board faces the thrower, so its right is their left
	local at = board * CFrame.new(-x * CFG.DartRadius, y * CFG.DartRadius, -0.42) * CFrame.Angles(0, math.rad(90), 0)
	local dart = Instance.new("Part")
	dart.Name = "Dart"
	dart.Shape = Enum.PartType.Cylinder
	dart.Size = Vector3.new(0.7, 0.07, 0.07)
	dart.Color = Color3.fromRGB(230, 230, 236)
	dart.Material = Enum.Material.Metal
	dart.Anchored = true
	dart.CanCollide, dart.CanTouch, dart.CanQuery = false, false, false
	dart.CFrame = at
	local flight = Instance.new("Part")
	flight.Name = "Flight"
	flight.Size = Vector3.new(0.26, 0.24, 0.04)
	flight.Color = Color3.fromRGB(240, 104, 92)
	flight.Material = Enum.Material.SmoothPlastic
	flight.Anchored = true
	flight.CanCollide, flight.CanTouch, flight.CanQuery = false, false, false
	flight.CFrame = at * CFrame.new(0.34, 0, 0)
	flight.Parent = dart
	dart.Parent = BacklotProps.build().folder
	Sounds.play("BulletHitGlass", dart, 0.12, 2.4)
	table.insert(play.stuck, dart)
end

-- A dart lands at x, y on the board (Shared/Arcade). Returns what it scored.
function ArcadeService.throw(player: Player, x: unknown, y: unknown): number?
	local play = playing[player]
	if not play or play.kind ~= "darts" or play.darts >= Arcade.Darts or os.clock() - play.last < 0.35 then
		return nil
	end
	if typeof(x) ~= "number" or typeof(y) ~= "number" or x ~= x or y ~= y then
		return nil
	end
	play.last = os.clock()
	play.darts += 1
	local px, py = math.clamp(x, -1.6, 1.6), math.clamp(y, -1.6, 1.6)
	local score, line = Arcade.dart(px, py)
	play.score += score
	stick(play, BacklotProps.build().boards[play.index].board, px, py)
	arcade:FireClient(player, "dart", { score = score, line = line, total = play.score, left = Arcade.Darts - play.darts })
	if play.darts >= Arcade.Darts then
		local best = file(player, "darts", play.score)
		arcade:FireClient(player, "over", { score = play.score, best = best })
	end
	return score
end

-- What they say they got on a machine.
function ArcadeService.score(player: Player, value: unknown): boolean
	local play = playing[player]
	if not play or play.kind == "darts" or not Arcade.fair(play.kind, value, os.clock() - play.from) then
		return false
	end
	play.from = os.clock()
	local best = file(player, play.kind, value :: number)
	arcade:FireClient(player, "over", { score = value, best = best })
	return true
end

function ArcadeService.init()
	if not CFG.Enabled then
		return
	end
	local built = BacklotProps.build()
	for i, board in built.boards do
		board.prompt.Triggered:Connect(function(player)
			ArcadeService.darts(player, i)
		end)
	end
	for i, machine in built.machines do
		machine.prompt.Triggered:Connect(function(player)
			ArcadeService.machine(player, i)
		end)
	end
	for _, kind in { "darts", "getaway", "stack" } do
		show(kind)
	end
	arcade.OnServerEvent:Connect(function(player: Player, what: unknown, a: unknown, b: unknown)
		if what == "throw" then
			ArcadeService.throw(player, a, b)
		elseif what == "score" then
			ArcadeService.score(player, a)
		elseif what == "again" then
			local play = playing[player]
			if play then
				play.from, play.darts, play.score = os.clock(), 0, 0
			end
		elseif what == "stop" then
			ArcadeService.stop(player)
		end
	end)
	Players.PlayerRemoving:Connect(ArcadeService.stop)
	task.spawn(function()
		while true do
			task.wait(1)
			for player, play in table.clone(playing) do
				local root = player.Character and player.Character.PrimaryPart
				local home = if play.kind == "darts" then built.boards[play.index].spot else built.machines[play.index].spot
				if not root or (root.Position - home.Position).Magnitude > 22 or player:GetAttribute("Jailed") then
					ArcadeService.stop(player)
				end
			end
		end
	end)
end

function ArcadeService.records(): { [string]: { name: string, score: number } }
	return records
end

return ArcadeService
