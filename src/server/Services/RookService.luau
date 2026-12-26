--!strict
-- Computer-run crews' convoys (Config.Rooks.Convoy), which give a quiet server somebody to go up
-- against. Now and then The Rooks or some other syndicate move a load across the map: in a van, an
-- armored one, a quick car, or a van with a second car guarding it. Anyone who could hunt a player's
-- convoy hears about it (HuntService) and can stop it: shoot it up, spike it, or box it in. The crew
-- get out; with all of them down, whoever opens the back drives off with the load as a job of their
-- own (JobService.startStolen).
--
-- The car carries what clients show over it (TargetController): Hunt, the hunt it's part of, and Ride.
-- The districts The Rooks hold and fight for are TurfService's.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Shared.Config)
local ConvoyText = require(ReplicatedStorage.Shared.ConvoyText)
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
local ID = "convoy:crew"

type Crew = typeof(CFG.Crews[1]) & { Health: number?, Accuracy: number?, Damage: number? }
type Ride = typeof(CFG.Rides[1]) & { Dark: boolean?, Escort: { Vehicle: string, Health: number, Crew: number }? }
-- the second car, while it's still with them
type Escort = { car: Model, chassis: BasePart, driver: Driver.State, health: number, out: boolean }

type Run = {
	who: Crew,
	ride: Ride,
	escort: Escort?,
	car: Model,
	chassis: BasePart,
	driver: Driver.State,
	to: Vector3,
	place: string,
	-- the junction it's making for
	goal: string,
	pay: number,
	health: number,
	-- shot up, rather than spiked or boxed in
	wrecked: boolean,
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

-- one of `list`, by Weight, that isn't `but`
local function pick(list: { any }, but: string?): any
	local total = 0
	for _, one in list do
		total += if one.Id == but then 0 else one.Weight
	end
	local at = rng:NextNumber(0, total)
	for _, one in list do
		if one.Id ~= but then
			at -= one.Weight
			if at <= 0 then
				return one
			end
		end
	end
	return list[1]
end
local lastCrew: string? = nil

local function show(r: Run)
	r.toldAt = os.clock()
	HuntService.show(nil, {
		id = ID,
		kind = "convoy",
		name = r.who.Name,
		amount = r.pay,
		position = r.chassis.Position,
		color = r.who.Color,
		ride = r.ride.Name,
		escort = r.escort ~= nil and not r.escort.out,
		stopped = r.stopped,
		left = if r.stopped then (if #r.crew > 0 then Fighters.standing(r.crew) else r.ride.Crew) else nil,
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
		if r.escort then
			r.escort.car:Destroy()
		end
	end)
	if r.escort then
		VehicleService.setAIInput(r.escort.car, { throttle = 0, steer = 0, parked = true })
	end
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

local function start(crewId: string?, rideId: string?): boolean
	local spot = Driver.findSpawn(rng)
	local to = spot and destination(spot.cframe.Position)
	if run or not spot or not to then
		return false
	end
	local who: Crew, ride: Ride = pick(CFG.Crews, lastCrew), pick(CFG.Rides)
	for _, one in CFG.Crews do
		who = if one.Id == crewId then one :: any else who
	end
	for _, one in CFG.Rides do
		ride = if one.Id == rideId then one :: any else ride
	end
	lastCrew = who.Id
	local color = if ride.Dark then who.Color:Lerp(Color3.fromRGB(34, 36, 42), 0.72) else who.Color
	local car = VehicleService.spawn(ride.Vehicle, color, spot.cframe)
	car.Name = "ConvoyCar"
	car:SetAttribute("Hunt", ID)
	car:SetAttribute("Ride", ride.Name)
	WorldService.autoHeadlights(car)
	local escort: Escort? = nil
	local behind = spot.cframe * CFrame.new(0, 0, 32)
	if ride.Escort then
		local second = VehicleService.spawn(ride.Escort.Vehicle, who.Color:Lerp(Color3.fromRGB(34, 36, 42), 0.35), behind)
		second.Name = "ConvoyEscort"
		WorldService.autoHeadlights(second)
		escort = { car = second, chassis = second.PrimaryPart :: BasePart, driver = Driver.new(second, spot.from, spot.to), health = ride.Escort.Health, out = false }
	end
	local r: Run = {
		who = who,
		ride = ride,
		escort = escort,
		wrecked = false,
		car = car,
		chassis = car.PrimaryPart :: BasePart,
		driver = Driver.new(car, spot.from, spot.to),
		to = to.Position,
		place = to.Name,
		goal = RoadGraph.nearest(to.Position),
		pay = math.round(rng:NextInteger(CFG.Pay[1] // 50, CFG.Pay[2] // 50) * ride.Pay) * 50,
		health = ride.Health,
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
	finish(`{player.DisplayName} has {ConvoyText.their(r.who.Name)} load.`, 12)
end

-- That many of them out of a car, either side of it.
local function getOut(r: Run, chassis: BasePart, count: number)
	for i = 1, count do
		local side = if i % 2 == 0 then 1 else -1
		table.insert(r.crew, Fighters.make((chassis.CFrame * CFrame.new(side * 8, 1, -4 + i * 3)).Position, 14, {
			kind = r.who.Look,
			name = r.who.Member,
			color = r.who.Color,
			health = r.who.Health or Config.Rooks.Health,
			parent = workspace,
			accuracy = r.who.Accuracy or Config.Rooks.Accuracy,
			damage = r.who.Damage or Config.Rooks.Damage,
		}))
	end
end

local function stop(r: Run)
	if r.stopped then
		return
	end
	r.stopped = true
	r.endsAt = os.clock() + CFG.StoppedSeconds
	-- (shot up, it's a wreck: ShotEffects. Otherwise it's only stuck)
	if r.wrecked then
		r.car:SetAttribute("ShotDamage", 1)
	end
	r.car:SetAttribute("BrokenDown", true)
	show(r)
	VehicleService.setAIInput(r.car, { throttle = 0, steer = 0, parked = true })
	task.delay(1.2, function()
		if run ~= r or not r.car.Parent then
			return
		end
		getOut(r, r.chassis, r.ride.Crew)
		local escort = r.escort
		if escort and not escort.out and r.ride.Escort then
			VehicleService.setAIInput(escort.car, { throttle = 0, steer = 0, parked = true })
			if (escort.chassis.Position - r.chassis.Position).Magnitude < 140 then
				getOut(r, escort.chassis, r.ride.Escort.Crew)
			end
		end
		local handle = Instance.new("Attachment")
		handle.Name = "Load"
		handle.CFrame = CFrame.new(0, 1, r.chassis.Size.Z / 2 + 1)
		handle.Parent = r.chassis
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TakeLoad"
		prompt.ActionText = "Take the load"
		prompt.ObjectText = `{ConvoyText.their(r.who.Name)} {r.ride.Name}`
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
		finish(`{r.who.Name} lost their load.`)
		return
	elseif now >= r.endsAt then
		finish(if r.stopped then `{r.who.Name} got their load out.` else `{ConvoyText.their(r.who.Name)} convoy got through.`)
		return
	end
	if now - r.toldAt >= CFG.TellSeconds then
		show(r)
	end
	if r.stopped then
		local targets = near(r.chassis.Position, 80, true)
		local before = Fighters.standing(r.crew)
		for _, fighter in r.crew do
			Fighters.step(fighter, dt, targets)
		end
		if Fighters.standing(r.crew) ~= before then
			show(r)
		end
		return
	end
	if r.health <= 0 then
		stop(r)
		return
	end
	local position = r.chassis.Position
	if r.driver.needsRespawn or ((position - r.to) * Vector3.new(1, 0, 1)).Magnitude < 60 or r.driver.to == r.goal and ((position - RoadGraph.nodes[r.driver.to].position) * Vector3.new(1, 0, 1)).Magnitude < 40 then
		finish(`{ConvoyText.their(r.who.Name)} convoy got through.`)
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
		return Driver.toward(state, r.goal, rng)
	end)
	Driver.cruise(r.driver, r.ride.Speed, dt, now)
	local escort = r.escort
	if escort and not escort.out then
		if not escort.car.Parent or escort.driver.needsRespawn or escort.chassis.Position.Y < -60 then
			escort.out = true
			return
		end
		Driver.advance(escort.driver, function(state)
			return Driver.toward(state, r.goal, rng)
		end)
		-- (keeping up, but not in its trunk)
		local gap = (escort.chassis.Position - position).Magnitude
		Driver.cruise(escort.driver, r.ride.Speed * (if gap > 60 then 1.25 elseif gap < 34 then 0.85 else 1), dt, now)
	end
end

function RookService.init()
	CombatService.onCarHit(function(car)
		local r = run
		local escort = r and r.escort
		if r and r.car == car and not r.stopped then
			r.health -= 1
			r.wrecked = r.health <= 0
			car:SetAttribute("ShotDamage", 1 - math.max(0, r.health) / r.ride.Health)
		elseif r and escort and escort.car == car and r.ride.Escort and not escort.out and not r.stopped then
			escort.health -= 1
			car:SetAttribute("ShotDamage", 1 - math.max(0, escort.health) / r.ride.Escort.Health)
			if escort.health <= 0 then
				-- (out of it, and everyone in it)
				escort.out = true
				car:SetAttribute("BrokenDown", true)
				VehicleService.setAIInput(car, { throttle = 0, steer = 0, parked = true })
				show(r)
			end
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

-- Sets one off now, for somebody who's paid to hear about it (SlackwaterService). Returns what they're
-- told, or nil if nobody's moving anything.
function RookService.tip(): string?
	if run or not Config.Rooks.Enabled or not start() then
		return nil
	end
	local r = run :: Run
	return `{r.who.Name}. One {r.ride.Name}, on its way to {r.place} right now, and {ConvoyText.their(r.who.Name)} driver talks too much. You didn't hear it from me.`
end

-- Whether one's on (GetIdeas).
function RookService.isOut(): boolean
	return run ~= nil
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsRivals)
---------------------------------------------------------------------------------------------------

-- (whose, and in what: Config.Rooks.Convoy's ids, or whatever comes up)
function RookService.debugStart(crewId: string?, rideId: string?): any
	finish()
	start(crewId, rideId)
	return run
end

function RookService.debugRun(): any
	return run
end

function RookService.debugStop()
	if run then
		run.wrecked = true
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
