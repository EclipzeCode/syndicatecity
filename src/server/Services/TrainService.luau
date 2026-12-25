--!strict
-- The freight train (Shared/Rail has the line, the timetable and where every car is). Drive alongside,
-- jump on, walk the roofs to the last car and let it go: it rolls to a stop with its guards, and whoever
-- breaks it open first takes the load away in their car.
--
-- The train itself is only ever drawn by clients (TrainController): the server keeps when it left and
-- when its last car was let go, as attributes on ReplicatedStorage.Train, and checks what they ask for
-- against where that puts it. Once the last car's stopped it's put down for real.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Rail = require(ReplicatedStorage.Shared.Rail)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local SideProps = require(script.Parent.Parent.Vehicles.SideProps)
local StreetProps = require(script.Parent.Parent.Vehicles.StreetProps)
local FeatService = require(script.Parent.FeatService)
local GuideService = require(script.Parent.GuideService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PartnerService = require(script.Parent.PartnerService)
local ProgressionService = require(script.Parent.ProgressionService)
local SideService = require(script.Parent.SideService)

local GROUP = "train"
local COLOR = Color3.fromRGB(240, 186, 76)
-- (what a client sees is a moment behind)
local JUMP_REACH, CUT_REACH = 75, 60

local TrainService = {}

type Load = { model: Model, at: Vector3, crew: { Fighters.Fighter }, by: Player, endsAt: number }

local notice = Remotes.event("Notice")
local rng = Random.new()
local folder: Folder
local home: Folder
-- server time the train left (0: it isn't running), and when its last car was let go
local start, cut = 0, 0
local nextAt = 0
local cutter: Player? = nil
local load: Load? = nil
local aboard: { [Player]: boolean } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if character and humanoid and humanoid.Health > 0 then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

function TrainService.qualifies(player: Player): boolean
	return Goals.index(ProgressionService.rank(player).Id) >= Goals.index(Rail.Rank)
end

local function setState()
	folder:SetAttribute("Start", start)
	folder:SetAttribute("Cut", cut)
end

function TrainService.isRunning(): boolean
	return start > 0
end

local function clearLoad()
	local old = load
	if not old then
		return
	end
	load = nil
	Fighters.clear(old.crew)
	old.model:Destroy()
	for _, player in Players:GetPlayers() do
		SideService.show(player, GROUP, nil)
	end
end

local function depart()
	clearLoad()
	start, cut, cutter = now(), 0, nil
	nextAt = start + Rail.Every
	table.clear(aboard)
	setState()
	for _, player in Players:GetPlayers() do
		if TrainService.qualifies(player) and not SideService.busy(player) and not GuideService.isActive(player) and not JobService.hasJob(player) then
			notice:FireClient(player, "train", "The freight's just left Joule Junction, heading east past the farms. Drive alongside and jump on.")
		end
	end
end

-- Whoever's near the load and on their feet, for its guards.
local function near(at: Vector3): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if root and humanoid and not humanoid.SeatPart and (root.Position - at).Magnitude < 90 and not player:GetAttribute("OnDuty") then
			table.insert(list, player)
		end
	end
	return list
end

function TrainService.open(player: Player): (boolean, string?)
	local it = load
	local root = rootOf(player)
	if not it or not root or (root.Position - it.at).Magnitude > 40 then
		return false, "Get to the car"
	elseif not TrainService.qualifies(player) then
		return false, "That's a hauler's job"
	elseif Fighters.standing(it.crew) > 0 then
		return false, "Deal with the guards first"
	end
	local ok, why = JobService.startStolen(player, Rail.Pay)
	if not ok then
		return false, why
	end
	HeatService.raiseTo(player, Rail.Heat)
	FeatService.count(player, "train")
	FeatService.count(player, "trains")
	Analytics.event(player, "TrainLoad", Rail.Pay)
	notice:FireClient(player, "trainLoad", "It's in your car. Get it to the buyer.")
	clearLoad()
	return true, nil
end

-- The last car, standing where it rolled to.
local function settle()
	local by = cutter
	if not by then
		return
	end
	local at = Rail.at(Rail.along(Rail.Cargo, now() + 60, start, cut))
	local model = SideProps.car(home, "cargo", at)
	model.Name = "TrainLoad"
	local handle = PropKit.hidden(model, "Handle", Vector3.one, at * CFrame.new(0, 3.5, 0))
	local prompt = PropKit.prompt(handle, "TrainOpen", "Break it open", "Freight car", { hold = 2.5, reach = 13 })
	prompt.Triggered:Connect(function(player)
		local ok, why = TrainService.open(player)
		if not ok then
			notice:FireClient(player, "info", why or "Not right now")
		end
	end)
	local crew = {}
	for i = 1, Rail.Guards do
		local side = if i % 2 == 0 then 1 else -1
		local spot = StreetProps.ground((at * CFrame.new(side * 13, 0, -10 + i * 6)).Position)
		table.insert(crew, Fighters.make(spot, 9, { kind = "collector", name = "Rail guard", health = 90, parent = home, accuracy = 0.3, damage = 11 }))
	end
	load = { model = model, at = at.Position, crew = crew, by = by, endsAt = now() + Rail.WaitSeconds }
	local side = PartnerService.membersOf(by)
	table.insert(side, by)
	for _, player in side do
		SideService.show(player, GROUP, { line = "Break open the freight car", target = at.Position, name = "Freight car", color = COLOR, endsAt = (load :: Load).endsAt })
	end
end

-- Asked for by a client that thinks it's close enough: `what` is "jump" (on to car `index`) or "cut".
function TrainService.act(player: Player, what: unknown, index: unknown): (boolean, string?)
	local root = rootOf(player)
	if not root or start == 0 or player:GetAttribute("Jailed") or player:GetAttribute("OnDuty") or player:GetAttribute("Arena") then
		return false, "Not right now"
	end
	local clock = now()
	if what == "jump" then
		local car = if typeof(index) == "number" then Rail.Cars[index] else nil
		if not car or not car.ladder then
			return false, "There's no way up there"
		end
		local along = Rail.along(index :: number, clock, start, cut)
		if not Rail.isClear(along) or (Rail.at(along).Position - root.Position).Magnitude > JUMP_REACH then
			return false, "Get alongside it"
		elseif player:GetAttribute("HasCargo") then
			return false, "Not with a load to look after"
		end
		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.Sit = false
		if not aboard[player] then
			aboard[player] = true
			FeatService.count(player, "rider")
			Analytics.event(player, "TrainBoard", 1)
		end
		return true, nil
	elseif what == "cut" then
		if not TrainService.qualifies(player) then
			return false, "That's a hauler's job"
		elseif JobService.hasJob(player) then
			return false, "Finish the job you're on first"
		elseif cut > 0 then
			return false, "It's gone already"
		elseif not Rail.canCut(clock, start, cut) then
			return false, "Not here. Wait for a clear stretch"
		end
		local coupling = Rail.at(Rail.along(Rail.Cargo, clock, start, 0) + Rail.CarLong / 2)
		if (coupling.Position - root.Position).Magnitude > CUT_REACH then
			return false, "Get to the coupling"
		end
		cut, cutter = clock, player
		setState()
		HeatService.raiseTo(player, Rail.Heat)
		notice:FireClient(player, "trainCut", "She's loose! Jump off and bring your car round to it.")
		task.delay(Rail.Speed / Rail.Slowing + 0.3, function()
			if cut == clock then
				settle()
			end
		end)
		return true, nil
	end
	return false, "Bad request"
end

-- For the Street app.
function TrainService.view(): { on: boolean, inSeconds: number, at: Vector3 }
	local clock = now()
	return { on = start > 0, inSeconds = math.max(0, nextAt - clock), at = Rail.at(Rail.Crossings[1].x - Rail.From).Position }
end

function TrainService.init()
	home = Instance.new("Folder")
	home.Name = "Railway"
	home.Parent = workspace
	folder = SideProps.publishTrain()
	setState()
	SideProps.railway(home)
	local crossings = {}
	for _, crossing in Rail.Crossings do
		local set, waits = SideProps.crossing(home, crossing)
		table.insert(crossings, { crossing = crossing, set = set, waits = waits, shut = false })
	end
	-- (drivers wait at one that's shut)
	Driver.setGates(function()
		local list = {}
		for _, one in crossings do
			for _, wait in if one.shut then one.waits else {} do
				table.insert(list, { instance = wait.post, position = wait.at, velocity = Vector3.zero, radius = 1, gate = true })
			end
		end
		return list
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, one in crossings do
				one.shut = Rail.isClosed(one.crossing, now(), start, cut)
				one.set(one.shut)
			end
		end
	end)
	nextAt = now() + Rail.First
	Remotes.func("TrainAct").OnServerInvoke = TrainService.act

	RunService.Heartbeat:Connect(function(dt)
		local it = load
		if it and Fighters.standing(it.crew) > 0 then
			local targets = near(it.at)
			for _, guard in it.crew do
				Fighters.step(guard, dt, targets)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local clock = now()
			if start > 0 and clock > start + Rail.Seconds then
				start = 0
				setState()
			end
			if load and clock > load.endsAt then
				clearLoad()
			end
			if clock >= nextAt then
				-- (nothing to see it go by: it waits for somebody)
				if #Players:GetPlayers() > 0 then
					depart()
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		aboard[player] = nil
	end)
end

-- Studio test hooks (Tools.ServerTestsSide)

-- Sends one off that left `ago` seconds back.
function TrainService.debugGo(ago: number?)
	depart()
	start = now() - (ago or 0)
	setState()
end

function TrainService.debugState(): (number, number, any)
	return start, cut, load
end

function TrainService.debugStop()
	clearLoad()
	start, cut = 0, 0
	nextAt = now() + Rail.Every
	setState()
end

return TrainService
