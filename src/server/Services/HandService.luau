--!strict
-- The hands a player's hired in the story (Shared/Missions): a lookout, a mechanic and a driver. One at
-- a time comes along, and gets better the more jobs they've been on. Each does one thing when they're
-- called (the Crew app, or J), then needs a while before they'll do it again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local DealershipService = require(script.Parent.DealershipService)
local FeatService = require(script.Parent.FeatService)
local GadgetService = require(script.Parent.GadgetService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local VehicleService = require(script.Parent.VehicleService)

-- how near the driver has to get you, and how long they'll try for
local HANDOVER, TRY_SECONDS = 30, 45

local HandService = {}

type Delivery = { car: Model, chassis: BasePart, driver: Driver.State, speed: number, untilTime: number }
local deliveries: { [Player]: Delivery } = {}
local notice = Remotes.event("Notice")
local sayEvent = Remotes.event("NpcSay")
local rng = Random.new()

local function stateOf(player: Player): Missions.State?
	local data = PlayerDataService.get(player)
	return if data then data.story else nil
end

local function person(who: string): any
	return (Missions.People :: any)[who]
end

local function say(player: Player, who: string, line: string)
	sayEvent:FireClient(player, nil, line, person(who).name)
end

-- Who's along, for the client's key and button.
local function mirror(player: Player)
	local state = stateOf(player)
	local hand = state and state.hands[state.along]
	player:SetAttribute("Hand", if hand then (state :: Missions.State).along else nil)
	player:SetAttribute("HandReady", if hand then hand.usedAt else nil)
end

function HandService.hire(player: Player, who: string)
	local state = stateOf(player)
	if not state or state.hands[who] then
		return
	end
	state.hands[who] = { jobs = 0, usedAt = 0 }
	if state.along == "" then
		state.along = who
	end
	mirror(player)
	Analytics.event(player, "HandHired", 1, { who })
	notice:FireClient(player, "hand", `{person(who).name} works with you now. See the Crew app.`)
end

-- Another job done with whoever's along.
function HandService.worked(player: Player)
	local state = stateOf(player)
	local hand = state and state.hands[state.along]
	if not state or not hand then
		return
	end
	local before = Missions.level(hand.jobs)
	hand.jobs += 1
	local level = Missions.level(hand.jobs)
	if level > before then
		local who = state.along
		notice:FireClient(player, "hand", `{person(who).name} is level {level} now.`)
		say(player, who, Missions.Chats[who][level - 1])
		if level == #Missions.Levels then
			FeatService.reach(player, "hands", 1)
		end
	end
end

function HandService.pick(player: Player, who: unknown): (boolean, string?)
	local state = stateOf(player)
	if not state or typeof(who) ~= "string" or (who ~= "" and not state.hands[who]) then
		return false, "Bad request"
	end
	state.along = who
	mirror(player)
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- What they do
---------------------------------------------------------------------------------------------------

-- The car to bring: the one that's out, or the dearest they own.
local function whichCar(player: Player): string
	local out = VehicleService.getPlayerCar(player)
	local kind = out and not out:GetAttribute("Loaner") and out:GetAttribute("VehicleType")
	if typeof(kind) == "string" and DealershipService.owns(player, kind) then
		return kind
	end
	local best, price = "Sedan", -1
	for _, car in Config.Dealership.Cars do
		if car.Price > price and DealershipService.owns(player, car.Type) then
			best, price = car.Type, car.Price
		end
	end
	return best
end

local does: { [string]: (Player, number) -> (boolean, string) } = {}

function does.june(player, level)
	local job = Missions.Jobs.june
	if HeatService.getDecayMultiplier(player) > 1 then
		return false, "You're already covered"
	elseif HeatService.getHeat(player) <= 0 then
		return false, "Nobody's looking for you"
	end
	HeatService.boostDecay(player, job.times[level], job.seconds[level])
	return true, "I'll give them something else to look at. Move!"
end

function does.benny(player, level)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local car = VehicleService.getOccupiedCar(player) or (root and VehicleService.nearestOwnVehicle(player, root.Position, 24))
	if not car then
		return false, "Get in your car, or stand by it"
	end
	local flat = GadgetService.mend(car)
	if not flat and VehicleService.getFuel(car) > 97 then
		return false, "There's nothing wrong with it"
	end
	VehicleService.topUp(car, Missions.Jobs.benny.fuel[level])
	return true, if flat then "Four new tires, and don't ask where from." else "That'll get you a bit further."
end

function does.tino(player, level)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or VehicleService.getOccupiedCar(player) then
		return false, "You're already in a car"
	elseif player:GetAttribute("HasCargo") and VehicleService.getPlayerCar(player) then
		return false, "Your load's in the other car"
	elseif player:GetAttribute("InHq") then
		return false, "Go outside first"
	end
	local spot: Driver.Spawn?, shortest = nil, math.huge
	for _ = 1, 8 do
		local try = Driver.findSpawn(rng, { around = root.Position, near = NumberRange.new(60, 420), nearOnly = true, inSight = true } :: any)
		local length = if try then RoadGraph.routeLength(root.Position, try.cframe.Position) else math.huge
		if try and length < shortest then
			spot, shortest = try, length
		end
	end
	if not spot then
		return false, "There's no road near you"
	end
	local car, why = VehicleService.takeOutAt(player, whichCar(player), spot.cframe)
	if not car then
		return false, why or "Not right now"
	end
	deliveries[player] = {
		car = car, chassis = car.PrimaryPart :: BasePart, driver = Driver.new(car, spot.from, spot.to),
		speed = Missions.Jobs.tino.speed[level], untilTime = os.clock() + TRY_SECONDS,
	}
	return true, "On my way. Look busy."
end

function HandService.call(player: Player): (boolean, string?)
	local state = stateOf(player)
	local who = if state then state.along else ""
	local hand = state and state.hands[who]
	if not state or not hand then
		return false, "Nobody's along with you"
	elseif player:GetAttribute("Jailed") or player:GetAttribute("OnDuty") or player:GetAttribute("Arena") or player:GetAttribute("Racing") or player:GetAttribute("Heist") then
		return false, "Not right now"
	end
	local level = Missions.level(hand.jobs)
	local rest = (Missions.Jobs :: any)[who].rest[level]
	local left = hand.usedAt + rest - os.time()
	if left > 0 then
		return false, `{person(who).name} needs {if left > 90 then `{math.ceil(left / 60)} more minutes` else `{left} more seconds`}`
	end
	local ok, line = does[who](player, level)
	if not ok then
		return false, line
	end
	hand.usedAt = os.time()
	mirror(player)
	say(player, who, line)
	Analytics.event(player, "HandCalled", level, { who })
	return true, nil
end

local function bring(player: Player, d: Delivery, dt: number)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local now = os.clock()
	local taken = VehicleService.getDriver(d.car) ~= nil
	local gap = if root and d.car.Parent then (d.chassis.Position - root.Position).Magnitude else 0
	if not d.car.Parent or taken or not root then
		deliveries[player] = nil
		VehicleService.setAIInput(d.car, nil)
		return
	end
	-- (as near as the road goes, too: they might be up a hill)
	local ends = RoadGraph.nodes[RoadGraph.nearest(root.Position)].position
	if gap < HANDOVER or now > d.untilTime or d.driver.needsRespawn or ((d.chassis.Position - ends) * Vector3.new(1, 0, 1)).Magnitude < 14 and gap < 140 then
		deliveries[player] = nil
		VehicleService.setAIInput(d.car, { throttle = 0, steer = 0, parked = true })
		task.delay(2, function()
			VehicleService.setAIInput(d.car, nil)
		end)
		say(player, "tino", if gap < 60 then "There you go. Keys are in it." else "That's as close as I can get. It's parked up for you.")
		return
	end
	Driver.followRoads(d.driver, root.Position, d.speed, dt, now)
end

---------------------------------------------------------------------------------------------------

function HandService.view(player: Player): any
	local state = stateOf(player)
	local list = {}
	for _, who in Missions.Hands do
		local hand = state and state.hands[who]
		if hand then
			local level = Missions.level(hand.jobs)
			local job = (Missions.Jobs :: any)[who]
			local info = person(who)
			table.insert(list, {
				id = who, name = info.name, does = info.does, color = info.color,
				level = level, jobs = hand.jobs, need = Missions.Levels[level + 1],
				along = (state :: Missions.State).along == who,
				call = job.call, about = job.about,
				left = math.max(0, hand.usedAt + job.rest[level] - os.time()),
				chat = if level > 1 then Missions.Chats[who][level - 1] else nil,
			})
		end
	end
	return list
end

function HandService.init()
	Remotes.func("HandAction").OnServerInvoke = function(player: Player, action: unknown, who: unknown)
		if action == "call" then
			return HandService.call(player)
		elseif action == "pick" then
			return HandService.pick(player, who)
		end
		return false, "Bad request"
	end
	JobService.onStatus(function(player, status)
		if status == "delivered" then
			HandService.worked(player)
		end
	end)
	PlayerDataService.onLoaded(mirror)
	PlayerDataService.onLeft(function(player)
		deliveries[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		mirror(player)
	end
	RunService.Heartbeat:Connect(function(dt)
		for player, d in table.clone(deliveries) do
			bring(player, d, dt)
		end
	end)
end

function HandService.debugDelivery(player: Player): any
	return deliveries[player]
end

return HandService
