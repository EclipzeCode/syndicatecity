--!strict
-- Car meets on the Backlot's lot: drive in and show your car. With two or more in the line-up it's put to
-- the vote: everyone there picks the one they like best (never their own), and the winner's owner
-- gets the crown and a little prize. Client: MeetController; the phone's Hangout app says when one's on.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local BacklotProps = require(script.Parent.Parent.Vehicles.BacklotProps)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local VehicleService = require(script.Parent.VehicleService)

local CFG = Config.Backlot

local MeetService = {}

type Entry = { player: Player, car: Model, votes: number }

local entries: { Entry } = {}
local stage: "open" | "vote" | "over" = "open"
local stageEnds = 0
local votes: { [Player]: Player } = {}
local paidAt: { [Player]: number } = {}
local meet = Remotes.event("Meet")
local notice = Remotes.event("Notice")
local built: BacklotProps.Built

local function onLot(position: Vector3, extra: number?): boolean
	local rel = built.lot:PointToObjectSpace(position)
	local e = extra or 0
	return math.abs(rel.X) < CFG.LotSize.X / 2 + e and math.abs(rel.Z) < CFG.LotSize.Z / 2 + e and math.abs(rel.Y) < 30
end

local function nearby(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character.PrimaryPart
		if root and onLot(root.Position, 70) then
			table.insert(list, player)
		end
	end
	return list
end

local function nameOf(car: Model): string
	local kind = car:GetAttribute("VehicleType") :: string
	local tuning = Config.Vehicles.Types[kind] :: any
	return tuning and tuning.DisplayName or kind
end

local function sign()
	local label = built.meetLabel
	if stage == "vote" then
		label.Text = "Vote for your favorite!"
	elseif #entries == 0 then
		label.Text = "Park here and show your car"
	elseif #entries == 1 then
		label.Text = `{entries[1].player.DisplayName} is waiting for another car`
	elseif stage == "open" then
		label.Text = `{#entries} cars. Voting starts soon`
	end
end

local function tell()
	sign()
	if stage ~= "vote" then
		return
	end
	local cars = {}
	for _, entry in entries do
		table.insert(cars, { userId = entry.player.UserId, name = entry.player.DisplayName, car = nameOf(entry.car), position = entry.car:GetPivot().Position })
	end
	for _, player in nearby() do
		meet:FireClient(player, { cars = cars, ends = workspace:GetServerTimeNow() + stageEnds - os.clock(), voted = votes[player] and votes[player].UserId })
	end
end

-- Puts whatever they drove here in the line-up. Returns whether it's in, and why not.
function MeetService.enter(player: Player): (boolean, string?)
	if stage == "vote" then
		return false, "They're voting. Wait for the next one"
	end
	for _, entry in entries do
		if entry.player == player then
			return false, "Yours is already in the line-up"
		end
	end
	for _, car in VehicleService.getPlayerVehicles(player) do
		if car.PrimaryPart and onLot(car.PrimaryPart.Position) and not car:GetAttribute("Loaner") then
			table.insert(entries, { player = player, car = car, votes = 0 })
			stage = "open"
			if #entries >= 2 then
				stageEnds = os.clock() + CFG.MeetWait
			end
			tell()
			return true, nil
		end
	end
	return false, "Park a car of your own on the lot first"
end

function MeetService.vote(player: Player, userId: unknown): boolean
	if stage ~= "vote" or votes[player] or userId == player.UserId then
		return false
	end
	local root = player.Character and player.Character.PrimaryPart
	if not root or not onLot(root.Position, 90) then
		return false
	end
	for _, entry in entries do
		if entry.player.UserId == userId then
			entry.votes += 1
			votes[player] = entry.player
			tell()
			return true
		end
	end
	return false
end

local function crown()
	table.sort(entries, function(a, b)
		return a.votes > b.votes
	end)
	local first, second = entries[1], entries[2]
	stage = "over"
	stageEnds = os.clock() + 12
	local line
	if not first or first.votes == 0 then
		line = "Nobody voted. Call it a draw."
	elseif second and second.votes == first.votes then
		line = `{first.player.DisplayName} and {second.player.DisplayName} tie!`
	else
		local winner = first.player
		line = `{winner.DisplayName}'s {nameOf(first.car)} wins the meet!`
		FeatService.count(winner, "meet")
		Analytics.event(winner, "MeetWin", first.votes)
		if os.clock() - (paidAt[winner] or -math.huge) > CFG.MeetPrizeEvery then
			paidAt[winner] = os.clock()
			EconomyService.grant(winner, "clean", CFG.MeetPrize, "meet")
			line ..= ` ${CFG.MeetPrize} for the winner.`
		end
	end
	built.meetLabel.Text = line
	for _, player in nearby() do
		notice:FireClient(player, "meet", line)
		meet:FireClient(player, nil)
	end
	table.clear(entries)
	table.clear(votes)
end

local function step()
	for i = #entries, 1, -1 do
		local entry = entries[i]
		local chassis = entry.car.PrimaryPart
		if entry.player.Parent ~= Players or not entry.car.Parent or not chassis or not onLot(chassis.Position, 6) then
			table.remove(entries, i)
			if stage == "vote" then
				for voter, choice in table.clone(votes) do
					if choice == entry.player then
						votes[voter] = nil
					end
				end
			end
			tell()
		end
	end
	local now = os.clock()
	if stage == "over" then
		if now > stageEnds then
			stage = "open"
			sign()
		end
	elseif #entries < 2 then
		if stage == "vote" then
			for _, player in nearby() do
				meet:FireClient(player, nil)
			end
			stage = "open"
			sign()
		end
	elseif now > stageEnds then
		if stage == "open" then
			stage = "vote"
			stageEnds = now + CFG.MeetVote
			table.clear(votes)
			tell()
		else
			crown()
		end
	end
end

-- For the Hangout app: how many cars are lined up.
function MeetService.cars(): number
	return #entries
end

function MeetService.init()
	if not CFG.Enabled then
		return
	end
	built = BacklotProps.build()
	sign()
	built.meetPrompt.Triggered:Connect(function(player)
		local ok, why = MeetService.enter(player)
		notice:FireClient(player, "meet", if ok then (if #entries == 1 then "You're in. It starts once there's another car." else "You're in the line-up. Voting starts soon.") else why :: string)
	end)
	meet.OnServerEvent:Connect(function(player: Player, userId: unknown)
		MeetService.vote(player, userId)
	end)
	Players.PlayerRemoving:Connect(function(player)
		votes[player], paidAt[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			step()
		end
	end)
end

function MeetService.debug(): any
	return {
		stage = stage,
		entries = entries,
		add = function(player: Player, car: Model)
			table.insert(entries, { player = player, car = car, votes = 0 })
		end,
		hurry = function()
			stageEnds = 0
		end,
		clear = function()
			table.clear(entries)
			table.clear(votes)
			stage, stageEnds = "open", 0
			sign()
		end,
	}
end

return MeetService
