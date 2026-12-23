--!strict
-- A shift with the police (Config.Patrol): sign on at the stand outside the Central Precinct and go
-- out in a patrol car. An officer's paid for arrests, and there are two kinds:
--
--   a call       a computer-run car making a run for it. Stay on its tail till it pulls over (or put
--                spikes down in front of it), then arrest the driver. There's always one going, so
--                there's work on a quiet server too
--   a player     anyone the police are already after. An officer counts as one more police car: if
--                they can see someone, the police can, and someone who's stopped next to them is
--                under arrest (PoliceService does the arresting, exactly as it always does)
--
-- An officer can't take jobs or hurt anybody, the computer's police leave them alone, and getting
-- wanted costs them the badge. Nobody's paid for arresting a friend, or the same player again and
-- again. For the client (PatrolController): the OnDuty attribute (when the shift ends) and the
-- "PatrolUpdate" event.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Patrol = require(ReplicatedStorage.Shared.Patrol)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Weather = require(ReplicatedStorage.Shared.Weather)
local Analytics = require(script.Parent.Parent.Analytics)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local LawProps = require(script.Parent.Parent.Vehicles.LawProps)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local GadgetService = require(script.Parent.GadgetService)
local GuideService = require(script.Parent.GuideService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PartnerService = require(script.Parent.PartnerService)
local PoliceService = require(script.Parent.PoliceService)
local PvpService = require(script.Parent.PvpService)
local VehicleService = require(script.Parent.VehicleService)
local WeatherService = require(script.Parent.WeatherService)
local WorldService = require(script.Parent.WorldService)

local CFG = Config.Patrol

local PatrolService = {}

type Call = {
	car: Model,
	chassis: BasePart,
	driver: Driver.State,
	what: string,
	-- how close they are to giving up, 0 to 1
	pressure: number,
	stopped: boolean,
	endsAt: number,
	prompt: ProximityPrompt?,
}
type Shift = {
	endsAt: number,
	car: Model?,
	call: Call?,
	nextCall: number,
	arrests: number,
	earned: number,
	cap: Model?,
	away: number,
}

local notice = Remotes.event("Notice")
local patrolEvent = Remotes.event("PatrolUpdate")
local shifts: { [Player]: Shift } = {}
local restUntil: { [Player]: number } = {}
-- officer -> who they've been paid for arresting, and when
local paidFor: { [Player]: { [number]: number } } = {}
local rng = Random.new()
local desk: Vector3? = nil

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function PatrolService.isOn(player: Player): boolean
	return shifts[player] ~= nil
end

local function count(): number
	local n = 0
	for _ in shifts do
		n += 1
	end
	return n
end

---------------------------------------------------------------------------------------------------
-- Calls
---------------------------------------------------------------------------------------------------

local function endCall(shift: Shift, after: number?)
	local call = shift.call
	if not call then
		return
	end
	shift.call = nil
	shift.nextCall = os.clock() + rng:NextNumber(CFG.CallEvery[1], CFG.CallEvery[2])
	if call.prompt then
		call.prompt:Destroy()
	end
	VehicleService.setAIInput(call.car, { throttle = 0, steer = 0, parked = true })
	task.delay(after or 0, function()
		call.car:Destroy()
	end)
end

local function pay(player: Player, shift: Shift, amount: number, line: string)
	shift.arrests += 1
	shift.earned += amount
	EconomyService.grant(player, "clean", amount, "patrol")
	FeatService.count(player, "officer")
	notice:FireClient(player, "patrolPay", `{line} ${amount} in the bank.`)
end

local function startCall(player: Player, shift: Shift): boolean
	local root = rootOf(player)
	-- (the nearest by road of a few: one the other side of a river's a long way round)
	local spot: Driver.Spawn? = nil
	local shortest = math.huge
	for _ = 1, if root then 8 else 0 do
		local try = Driver.findSpawn(rng, { around = (root :: BasePart).Position, near = NumberRange.new(220, 520), nearOnly = true })
		local length = if try then RoadGraph.routeLength((root :: BasePart).Position, try.cframe.Position) else math.huge
		if length < shortest then
			spot, shortest = try, length
		end
	end
	if not spot then
		return false
	end
	local call = CFG.Calls[rng:NextInteger(1, #CFG.Calls)]
	local colors = Palette.CarColors
	local car = VehicleService.spawn(call.Car, colors[rng:NextInteger(1, #colors)], spot.cframe)
	car.Name = "Suspect"
	WorldService.autoHeadlights(car)
	shift.call = {
		car = car,
		chassis = car.PrimaryPart :: BasePart,
		driver = Driver.new(car, spot.from, spot.to),
		what = call.What,
		pressure = 0,
		stopped = false,
		endsAt = os.clock() + CFG.CallSeconds,
		prompt = nil,
	}
	notice:FireClient(player, "patrol", `{call.What} Stay on their tail till they pull over.`)
	return true
end

local function pullOver(player: Player, shift: Shift, call: Call)
	if call.stopped then
		return
	end
	call.stopped = true
	call.pressure = 1
	call.endsAt = os.clock() + CFG.StoppedSeconds
	VehicleService.setAIInput(call.car, { throttle = 0, steer = 0, parked = true })
	local handle = Instance.new("Attachment")
	handle.CFrame = CFrame.new(-call.chassis.Size.X / 2 - 1, 1, 0)
	handle.Parent = call.chassis
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Arrest"
	prompt.ActionText = "Arrest"
	prompt.ObjectText = "The driver's given up"
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle
	prompt.Triggered:Connect(function(who)
		if who == player then
			PatrolService.arrestCall(player)
		end
	end)
	call.prompt = prompt
	notice:FireClient(player, "patrol", "They've pulled over. Go and arrest the driver.")
end

function PatrolService.arrestCall(player: Player): boolean
	local shift = shifts[player]
	local call = shift and shift.call
	if not shift or not call or not call.stopped then
		return false
	end
	pay(player, shift, CFG.CallPay, "One off the streets.")
	Analytics.event(player, "PatrolArrest", CFG.CallPay, { "call" })
	endCall(shift, 6)
	return true
end

-- Which way they run: away from the officer, and not back the way they came.
local function fleeTo(state: Driver.State, from: Vector3): string
	local here = RoadGraph.nodes[state.to]
	local best, bestScore = nil, -math.huge
	for _, id in here.links do
		local node = RoadGraph.nodes[id]
		if id ~= state.from and #node.links > 1 then
			local away = (node.position - here.position).Unit:Dot((here.position - from).Unit) + rng:NextNumber(-0.5, 0.5)
			if away > bestScore then
				best, bestScore = id, away
			end
		end
	end
	return best or Driver.randomNext(state, rng)
end

local function runCall(player: Player, shift: Shift, call: Call, dt: number, now: number)
	if not call.car.Parent or call.driver.needsRespawn or call.chassis.Position.Y < -60 or now > call.endsAt then
		if not call.stopped then
			notice:FireClient(player, "patrol", "They got away. There'll be another call in a moment.")
		end
		endCall(shift)
		return
	end
	if call.stopped then
		return
	end
	local root = rootOf(player)
	local gap = if root then (root.Position - call.chassis.Position).Magnitude else math.huge
	local driving = VehicleService.getOccupiedCar(player) ~= nil
	call.pressure = Patrol.pressure(call.pressure, if driving then gap else math.huge, dt)
	if call.pressure >= 1 then
		pullOver(player, shift, call)
		return
	end
	Driver.advance(call.driver, function(state)
		return fleeTo(state, if root then root.Position else call.chassis.Position)
	end)
	-- (they take it steady till there's someone behind them; then, the closer they are to giving up,
	-- the slower they go)
	Driver.cruise(call.driver, if gap > 300 then CFG.CallSpeed * 0.5 else CFG.CallSpeed * (1 - call.pressure * 0.3), dt, now)
end

---------------------------------------------------------------------------------------------------
-- Players
---------------------------------------------------------------------------------------------------

local sightParams = RaycastParams.new()
sightParams.RespectCanCollide = true

-- Whether some officer has their eye on a wanted player.
local function watched(player: Player): boolean
	local root = rootOf(player)
	if not root then
		return false
	end
	for officer in shifts do
		local from = rootOf(officer)
		if officer ~= player and from and (from.Position - root.Position).Magnitude <= CFG.Sight * Weather.sight(WeatherService.at(root.Position)) then
			sightParams.FilterDescendantsInstances = { officer.Character :: Instance, player.Character :: Instance, workspace:FindFirstChild("Vehicles") :: Instance }
			if not workspace:Raycast(from.Position, root.Position - from.Position, sightParams) then
				return true
			end
		end
	end
	return false
end

-- Whether an officer's near enough to arrest them.
local function atHand(player: Player): boolean
	local root = rootOf(player)
	for officer in shifts do
		local from = rootOf(officer)
		if root and from and officer ~= player and (from.Position - root.Position).Magnitude <= CFG.Reach then
			return true
		end
	end
	return false
end

-- Somebody's been arrested: the officer who was there, if there was one, gets the credit.
local function credit(target: Player, heat: number)
	local root = rootOf(target)
	local best: Player?, bestGap = nil, CFG.Reach * 1.5
	for officer in shifts do
		local from = rootOf(officer)
		local gap = if root and from and officer ~= target then (from.Position - root.Position).Magnitude else math.huge
		if gap <= bestGap then
			best, bestGap = officer, gap
		end
	end
	if not best then
		return
	end
	local list = paidFor[best] or {}
	paidFor[best] = list
	local last = list[target.UserId]
	if PvpService.allies(best, target) or (last and os.clock() - last < CFG.RepeatSeconds) then
		notice:FireClient(best, "patrol", `{target.DisplayName} is under arrest.`)
		return
	end
	list[target.UserId] = os.clock()
	local amount = Patrol.arrestPay(heat)
	pay(best, shifts[best], amount, `You arrested {target.DisplayName}.`)
	Analytics.event(best, "PatrolArrest", amount, { "player" })
end

---------------------------------------------------------------------------------------------------
-- The shift
---------------------------------------------------------------------------------------------------

local function dress(player: Player, shift: Shift)
	if shift.cap then
		shift.cap:Destroy()
		shift.cap = nil
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if character and head and head:IsA("BasePart") then
		shift.cap = LawProps.wearCap(character, head)
	end
end

function PatrolService.finish(player: Player, line: string?)
	local shift = shifts[player]
	if not shift then
		return
	end
	shifts[player] = nil
	restUntil[player] = os.clock() + CFG.RestSeconds
	endCall(shift)
	player:SetAttribute("OnDuty", nil)
	PoliceService.leaveAlone(player, false)
	GadgetService.issue(player, 0)
	if shift.cap then
		shift.cap:Destroy()
	end
	patrolEvent:FireClient(player, nil)
	local car = shift.car
	if car and car.Parent then
		car:SetAttribute("Siren", false)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.SeatPart and humanoid.SeatPart:IsDescendantOf(car) then
			humanoid.Sit = false
		end
		task.delay(3, VehicleService.takeBack, car)
	end
	Analytics.event(player, "PatrolOver", shift.earned, { tostring(shift.arrests) })
	notice:FireClient(player, "patrol", (line or "That's your shift.") .. (if shift.arrests > 0 then ` {shift.arrests} arrest{if shift.arrests == 1 then "" else "s"}, ${shift.earned}.` else ""))
end

-- Why they can't sign on now, or nil.
local function refusal(player: Player): string?
	if player:GetAttribute("Jailed") or player:GetAttribute("Arena") or player:GetAttribute("Racing") or player:GetAttribute("Heist") then
		return "Not right now"
	elseif GuideService.isActive(player) then
		return "Finish your first job first"
	elseif shifts[player] then
		return "You're already on"
	elseif player:GetAttribute("Escaped") then
		return "They'd recognize you from the wanted posters"
	elseif HeatService.isWanted(player) or HeatService.getHeat(player) > CFG.MostHeat then
		return "Not with that much heat on you"
	elseif JobService.hasJob(player) or PartnerService.hostOf(player) then
		return "Finish the job you're on first"
	elseif (restUntil[player] or 0) > os.clock() then
		return `Take a break first: {Patrol.clock((restUntil[player] or 0) - os.clock())}`
	elseif count() >= Patrol.places(#Players:GetPlayers()) then
		return "There's no car free. Try again later"
	end
	return nil
end

function PatrolService.signOn(player: Player): (boolean, string?)
	local why = refusal(player)
	local root = rootOf(player)
	if why or not root then
		return false, why
	end
	local spot = Driver.findSpawn(rng, { around = desk or root.Position, near = NumberRange.new(10, 220), nearOnly = true, inSight = true })
	if not spot then
		return false, "The road's blocked outside. Try again"
	end
	local car = VehicleService.loan(player, "Police", spot.cframe, Palette.PoliceWhite)
	if not car then
		return false, "Get out of your car first"
	end
	car:SetAttribute("Siren", false)
	local shift: Shift = {
		endsAt = os.clock() + CFG.ShiftSeconds,
		car = car,
		call = nil,
		nextCall = os.clock() + 8,
		arrests = 0,
		earned = 0,
		cap = nil,
		away = 0,
	}
	shifts[player] = shift
	player:SetAttribute("OnDuty", workspace:GetServerTimeNow() + CFG.ShiftSeconds)
	PoliceService.leaveAlone(player, true)
	PoliceService.releaseFrom(player)
	GadgetService.issue(player, CFG.Spikes)
	dress(player, shift)
	Analytics.event(player, "PatrolOn")
	notice:FireClient(player, "patrol", "You're on. Your patrol car's out on the road: it's marked on your map.")
	return true, nil
end

type Mark = { id: string, name: string, position: Vector3, color: Color3 }

local function tell(player: Player, shift: Shift)
	local marks: { Mark } = {}
	local line = "On patrol"
	local call = shift.call
	local siren = false
	if call then
		table.insert(marks, { id = "call", name = "Suspect", position = call.chassis.Position, color = Config.Patrol.SuspectColor })
		line = if call.stopped then "Arrest the driver" else `Stay on the suspect · {math.floor(call.pressure * 100)}%`
		siren = true
	end
	for _, other in Players:GetPlayers() do
		local root = rootOf(other)
		if other ~= player and root and HeatService.isWanted(other) and PoliceService.canSee(other) then
			table.insert(marks, { id = tostring(other.UserId), name = other.DisplayName, position = root.Position, color = Config.Patrol.WantedColor })
			siren = true
			if not call then
				line = `{other.DisplayName} is wanted. Stop them`
			end
		end
	end
	local car = shift.car
	if car and car.Parent then
		if VehicleService.getOccupiedCar(player) ~= car then
			table.insert(marks, { id = "car", name = "Your patrol car", position = car:GetPivot().Position, color = Config.Patrol.CarColor })
		end
		local on = siren and VehicleService.getDriver(car) == player
		if car:GetAttribute("Siren") ~= on then
			car:SetAttribute("Siren", on)
		end
	end
	patrolEvent:FireClient(player, { line = line, marks = marks, arrests = shift.arrests, earned = shift.earned, endsAt = workspace:GetServerTimeNow() + shift.endsAt - os.clock() })
end

local function step(dt: number)
	local now = os.clock()
	for player, shift in table.clone(shifts) do
		if player.Parent ~= Players then
			endCall(shift)
			shifts[player] = nil
			continue
		end
		if HeatService.isWanted(player) then
			PatrolService.finish(player, "You're wanted. They want the badge back.")
			continue
		elseif player:GetAttribute("Jailed") or player:GetAttribute("Arena") then
			PatrolService.finish(player)
			continue
		elseif now > shift.endsAt then
			PatrolService.finish(player, "Your shift's over.")
			continue
		end
		local car = shift.car
		if not car or not car.Parent then
			PatrolService.finish(player, "You lost the car. That's the end of your shift.")
			continue
		end
		-- (wandered off and left it)
		local root = rootOf(player)
		shift.away = if root and (root.Position - car:GetPivot().Position).Magnitude > CFG.AwayStuds then shift.away + dt else 0
		if shift.away > CFG.AwaySeconds then
			PatrolService.finish(player, "You left your car behind. That's the end of your shift.")
			continue
		end
		local call = shift.call
		if call then
			runCall(player, shift, call, dt, now)
		elseif now > shift.nextCall and VehicleService.getOccupiedCar(player) == car then
			if not startCall(player, shift) then
				shift.nextCall = now + 5
			end
		end
	end
end

local function makeDesk()
	local at = nil
	for _, part in CollectionService:GetTagged(Config.Tags.PoliceRelease) do
		if part:IsA("BasePart") then
			at = part.CFrame
			break
		end
	end
	if not at then
		return
	end
	local stand = LawProps.stand(at * CFrame.new(-9, 0, 0))
	desk = stand:GetPivot().Position
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Patrol"
	prompt.ActionText = "Go on patrol"
	prompt.ObjectText = "City police"
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = stand.PrimaryPart
	prompt.Triggered:Connect(function(player)
		if shifts[player] then
			PatrolService.finish(player)
			return
		end
		local ok, why = PatrolService.signOn(player)
		if not ok and why then
			notice:FireClient(player, "patrol", why)
		end
	end)
end

function PatrolService.desk(): Vector3?
	return desk
end

function PatrolService.init()
	if not CFG.Enabled then
		return
	end
	makeDesk()
	PoliceService.addEyes(watched)
	PoliceService.setHands(atHand)
	PoliceService.onBust(credit)
	JobService.setOffDuty(PatrolService.isOn)
	GadgetService.onCaught(function(player, position, reach)
		local shift = shifts[player]
		local call = shift and shift.call
		if shift and call and not call.stopped and (call.chassis.Position - position).Magnitude <= reach + 4 then
			pullOver(player, shift, call)
			return true
		end
		return false
	end)
	Remotes.func("Patrol").OnServerInvoke = function(player: Player, action: unknown): any
		if action == "end" then
			PatrolService.finish(player)
		end
		return shifts[player] ~= nil
	end
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			task.wait(0.6)
			local shift = shifts[player]
			if shift then
				dress(player, shift)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local shift = shifts[player]
		if shift then
			endCall(shift)
		end
		shifts[player], restUntil[player], paidFor[player] = nil, nil, nil
	end)
	local told = 0
	RunService.Heartbeat:Connect(function(dt)
		if next(shifts) == nil then
			return
		end
		step(dt)
		told += dt
		if told >= 0.5 then
			told = 0
			for player, shift in shifts do
				tell(player, shift)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks
---------------------------------------------------------------------------------------------------

function PatrolService.debugShift(player: Player): any
	return shifts[player]
end

function PatrolService.debugCall(player: Player): any
	local shift = shifts[player]
	if shift then
		endCall(shift)
		startCall(player, shift)
		return shift.call
	end
	return nil
end

function PatrolService.debugCredit(target: Player)
	credit(target, 80)
end

function PatrolService.debugReset(player: Player)
	PatrolService.finish(player)
	restUntil[player], paidFor[player] = nil, nil
end

return PatrolService
