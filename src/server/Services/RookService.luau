--!strict
-- The Rooks (Config.Rooks): a computer-run crew that gives a quiet server somebody to go up against.
-- Now and then one of their vans crosses the map with a load in it. Anyone who could hunt a player's
-- convoy hears about it (HuntService) and can stop it: shoot it up, spike it, or box it in. Two of
-- them get out; with both down, whoever opens the back drives off with the load as a job of their
-- own (JobService.startStolen).
--
-- The districts they hold and fight for are TurfService's.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local CombatService = require(script.Parent.CombatService)
local EventService = require(script.Parent.EventService)
local GadgetService = require(script.Parent.GadgetService)
local HuntService = require(script.Parent.HuntService)
local JobService = require(script.Parent.JobService)
local VehicleService = require(script.Parent.VehicleService)
local WorldService = require(script.Parent.WorldService)

local CFG = Config.Rooks.Convoy
local ID = "convoy:rooks"

type Run = {
	car: Model,
	chassis: BasePart,
	driver: Driver.State,
	to: Vector3,
	place: string,
	-- the junctions it goes through
	path: { string },
	pay: number,
	health: number,
	endsAt: number,
	toldAt: number,
	boxed: number,
	stopped: boolean,
	crew: { Fighters.Fighter },
	prompt: ProximityPrompt?,
}

local RookService = {}

local notice = Remotes.event("Notice")
local rng = Random.new()
local run: Run? = nil
local paused = false
local nextAt = os.clock() + CFG.FirstSeconds

local function show(r: Run)
	r.toldAt = os.clock()
	HuntService.show(nil, {
		id = ID,
		kind = "convoy",
		name = Config.Rooks.Name,
		amount = r.pay,
		position = r.chassis.Position,
		color = Config.Rooks.Color,
		stopped = r.stopped,
	})
end

local function finish(text: string?, after: number?)
	local r = run
	if not r then
		return
	end
	run = nil
	nextAt = os.clock() + rng:NextNumber(CFG.Every[1], CFG.Every[2])
	HuntService.close(ID, text)
	if r.prompt then
		r.prompt:Destroy()
	end
	VehicleService.setAIInput(r.car, { throttle = 0, steer = 0, parked = true })
	task.delay(after or 1, function()
		Fighters.clear(r.crew)
		r.car:Destroy()
	end)
end

-- Somewhere far enough away to be worth the drive.
local function destination(from: Vector3): BasePart?
	local options = {}
	for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
		if part:IsA("BasePart") then
			local length = RoadGraph.routeLength(from, part.Position)
			if length >= CFG.Route[1] and length <= CFG.Route[2] then
				table.insert(options, part)
			end
		end
	end
	return if #options > 0 then options[rng:NextInteger(1, #options)] else nil
end

local function start(): boolean
	local spot = Driver.findSpawn(rng)
	local to = spot and destination(spot.cframe.Position)
	if run or not spot or not to then
		return false
	end
	local car = VehicleService.spawn("Van", Config.Rooks.Color, spot.cframe)
	car.Name = "RookVan"
	WorldService.autoHeadlights(car)
	local r: Run = {
		car = car,
		chassis = car.PrimaryPart :: BasePart,
		driver = Driver.new(car, spot.from, spot.to),
		to = to.Position,
		place = to.Name,
		path = RoadGraph.findPath(spot.to, RoadGraph.nearest(to.Position)),
		pay = rng:NextInteger(CFG.Pay[1] // 50, CFG.Pay[2] // 50) * 50,
		health = CFG.Health,
		endsAt = os.clock() + CFG.Seconds,
		toldAt = 0,
		boxed = 0,
		stopped = false,
		crew = {},
	}
	run = r
	show(r)
	return true
end

local function able(player: Player): boolean
	return EventService.joins(player) and not player:GetAttribute("Jailed") and not player:GetAttribute("Arena")
end

-- The hunters close enough to be shot at (on foot only, like the police do).
local function near(position: Vector3, reach: number, onFoot: boolean?): { Player }
	local list = {}
	for _, player in HuntService.hunters(nil) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 and (not onFoot or not humanoid.SeatPart) and (character:GetPivot().Position - position).Magnitude <= reach then
			table.insert(list, player)
		end
	end
	return list
end

local function take(r: Run, player: Player)
	if run ~= r or not able(player) then
		return
	elseif Fighters.standing(r.crew) > 0 then
		notice:FireClient(player, "info", "Deal with their crew first")
		return
	end
	local ok, why = JobService.startStolen(player, r.pay)
	if not ok then
		notice:FireClient(player, "info", why or "Not right now")
		return
	end
	Analytics.event(player, "RookConvoyTaken", r.pay)
	-- (whoever took it knows; the rest hear)
	finish(`{player.DisplayName} has The Rooks' load.`, 12)
end

local function stop(r: Run)
	if r.stopped then
		return
	end
	r.stopped = true
	r.endsAt = os.clock() + CFG.StoppedSeconds
	r.car:SetAttribute("BrokenDown", true)
	r.car:SetAttribute("ShotDamage", 1)
	VehicleService.setAIInput(r.car, { throttle = 0, steer = 0, parked = true })
	task.delay(1.2, function()
		if run ~= r or not r.car.Parent then
			return
		end
		local at = r.chassis.CFrame
		for i = 1, CFG.Crew do
			local side = if i % 2 == 0 then 1 else -1
			table.insert(r.crew, Fighters.make((at * CFrame.new(side * 8, 1, -4 + i * 3)).Position, 14, {
				kind = Config.Rooks.Look,
				name = "Rook",
				health = Config.Rooks.Health,
				parent = workspace,
				accuracy = Config.Rooks.Accuracy,
				damage = Config.Rooks.Damage,
			}))
		end
		local handle = Instance.new("Attachment")
		handle.Name = "Load"
		handle.CFrame = CFrame.new(0, 1, r.chassis.Size.Z / 2 + 1)
		handle.Parent = r.chassis
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TakeLoad"
		prompt.ActionText = "Take the load"
		prompt.ObjectText = "The Rooks' van"
		prompt.HoldDuration = 2
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Triggered:Connect(function(player)
			take(r, player)
		end)
		prompt.Parent = handle
		r.prompt = prompt
		show(r)
	end)
end

local function step(dt: number)
	local r = run
	local now = os.clock()
	if not r then
		return
	end
	if not r.car.Parent or r.chassis.Position.Y < -60 then
		finish("The Rooks lost their van.")
		return
	elseif now >= r.endsAt then
		finish(if r.stopped then "The Rooks got their load out." else "The Rooks' convoy got through.")
		return
	end
	if now - r.toldAt >= CFG.TellSeconds then
		show(r)
	end
	if r.stopped then
		local targets = near(r.chassis.Position, 80, true)
		for _, fighter in r.crew do
			Fighters.step(fighter, dt, targets)
		end
		return
	end
	if r.health <= 0 then
		stop(r)
		return
	end
	local position = r.chassis.Position
	if r.driver.needsRespawn or ((position - r.to) * Vector3.new(1, 0, 1)).Magnitude < 60 or r.driver.to == r.path[#r.path] and ((position - RoadGraph.nodes[r.driver.to].position) * Vector3.new(1, 0, 1)).Magnitude < 40 then
		finish("The Rooks' convoy got through.")
		return
	end
	-- boxed in: somebody close, and it's hardly moving
	if r.chassis.AssemblyLinearVelocity.Magnitude < 5 and #near(position, 26) > 0 then
		r.boxed += dt
		if r.boxed >= CFG.BoxSeconds then
			stop(r)
			return
		end
	else
		r.boxed = math.max(0, r.boxed - dt)
	end
	-- (from junction to junction in its lane, like the traffic)
	Driver.advance(r.driver, function(state)
		local index = table.find(r.path, state.to)
		return (index and r.path[index + 1]) or Driver.randomNext(state, rng)
	end)
	Driver.cruise(r.driver, CFG.Speed, dt, now)
end

function RookService.init()
	CombatService.onCarHit(function(car)
		local r = run
		if r and r.car == car and not r.stopped then
			r.health -= 1
			car:SetAttribute("ShotDamage", 1 - math.max(0, r.health) / CFG.Health)
		end
	end)
	GadgetService.onCaught(function(_player, position, reach)
		local r = run
		if r and not r.stopped and (r.chassis.Position - position).Magnitude <= reach then
			r.health = 0
			return true
		end
		return false
	end)
	RunService.Heartbeat:Connect(function(dt)
		step(dt)
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			if paused or run or not Config.Rooks.Enabled or os.clock() < nextAt then
				continue
			end
			-- (with enough people about, they have each other)
			if #Players:GetPlayers() > Config.Rooks.QuietPlayers or #HuntService.hunters(nil) == 0 or not start() then
				nextAt = os.clock() + 60
			end
		end
	end)
end

-- Whether one's on (GetIdeas).
function RookService.isOut(): boolean
	return run ~= nil
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsRivals)
---------------------------------------------------------------------------------------------------

function RookService.debugStart(): any
	finish()
	start()
	return run
end

function RookService.debugRun(): any
	return run
end

function RookService.debugStop()
	if run then
		stop(run)
	end
end

function RookService.debugEnd()
	finish()
end

function RookService.debugPause(on: boolean)
	paused = on
	if on then
		finish()
	end
end

return RookService
