--!strict
-- Street races (Config.Races). Each route has a sign at its start line: drive up, and enter for
-- nothing or for cash (what it costs goes by the rank of whoever starts it). Others get a little
-- while to join, computer-run racers fill the grid, and everyone goes through the gates in order.
-- The server follows every car and times them; clients draw the gates (RaceController).
--
-- One race a route at a time. Money is taken when they enter and given back if it never starts.
-- At night there's more in it, and halfway round somebody calls the police.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Street = require(ReplicatedStorage.Shared.Street)
local Analytics = require(script.Parent.Parent.Analytics)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local StreetProps = require(script.Parent.Parent.Vehicles.StreetProps)
local EconomyService = require(script.Parent.EconomyService)
local EventService = require(script.Parent.EventService)
local FeatService = require(script.Parent.FeatService)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local VehicleService = require(script.Parent.VehicleService)
local WorldService = require(script.Parent.WorldService)

local CFG = Config.Races
local COLOR = Color3.fromRGB(255, 204, 51)
-- how far past its first junction a route's line is, and between rows on the grid
local LINE_AT = 112
local ROW = 24

local RaceService = {}

-- a route worked out on the roads
type Course = {
	route: Street.Route,
	-- the junctions after the first, in order, and the gates (their places; the last is the finish)
	path: { string },
	first: string,
	gates: { Vector3 },
	-- the line, facing the way they go
	line: CFrame,
	length: number,
	label: TextLabel?,
}
type Racer = {
	player: Player?,
	name: string,
	car: Model,
	driver: Driver.State?,
	speed: number,
	-- the gate it's heading for
	gate: number,
	place: number,
	tenths: number?,
	away: number,
	out: boolean,
}
type Race = {
	course: Course,
	buyIn: number,
	host: Player,
	entrants: { Player },
	racers: { Racer },
	state: "open" | "grid" | "racing" | "over",
	startsAt: number,
	goAt: number,
	pot: number,
	night: boolean,
	called: boolean,
	finishers: number,
	endsAt: number,
}
type Record = { name: string, value: number }

local notice = Remotes.event("Notice")
local update = Remotes.event("RaceUpdate")
local rng = Random.new()
local courses: { [string]: Course } = {}
local races: { [string]: Race } = {}
local raceOf: { [Player]: Race } = {}
local records: { [string]: Record } = {}
-- until when nobody computer-run will race them for money
local brokeUntil: { [Player]: number } = {}
local lobbySeconds: number? = nil

local function flat(v: Vector3): Vector3
	return v * Vector3.new(1, 0, 1)
end

local function plan(route: Street.Route): Course
	local first = RoadGraph.nearest(route.Points[1])
	local path: { string } = {}
	local at = first
	local stops = table.clone(route.Points)
	if route.Loop then
		table.insert(stops, route.Points[1])
	end
	for i = 2, #stops do
		local to = RoadGraph.nearest(stops[i])
		for _, id in (RoadGraph.findPath(at, to)) do
			table.insert(path, id)
		end
		at = to
	end
	local from = RoadGraph.nodes[first].position
	local way = flat(RoadGraph.nodes[path[1]].position - from).Unit
	local spot = StreetProps.ground(from + way * LINE_AT)
	local line = CFrame.lookAlong(spot, way)
	local gates, length, last = {}, 0, spot
	for _, id in path do
		local position = RoadGraph.nodes[id].position
		length += flat(position - last).Magnitude
		last = position
		table.insert(gates, position)
	end
	if route.Loop then
		-- (round to the line again, past the junction it started from)
		table.insert(gates, spot)
		table.insert(path, path[1])
		length += LINE_AT
	end
	return { route = route, path = path, first = first, gates = gates, line = line, length = length, label = nil }
end

local function paintSign(course: Course)
	local record = records[course.route.Id]
	if course.label then
		course.label.Text = `{string.format("%.1f", course.length * Config.Vehicles.MphPerStud / 3600)} mi\n{if record then `{record.name}: {Street.clock(record.value)}` else "No time set today"}`
	end
end

local function carOf(player: Player): (Model?, string?)
	local car = VehicleService.getOccupiedCar(player)
	local tuning: any = car and Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
	if not car or not tuning or tuning.Kind or VehicleService.getDriver(car) ~= player then
		return nil, "Drive up to the line first"
	end
	return car, nil
end

-- Why the player can't race right now, if they can't.
local function whyNot(player: Player): string?
	if not CFG.Enabled or not EventService.joins(player) then
		return "Not right now"
	elseif raceOf[player] then
		return "You're already in a race"
	elseif player:GetAttribute("Jailed") or player:GetAttribute("Arena") or player:GetAttribute("Heist") or player:GetAttribute("OnDuty") then
		return "Not right now"
	elseif player:GetAttribute("HasCargo") then
		return "Drop your load off first"
	elseif HeatService.isWanted(player) then
		return "Not with the police after you"
	end
	local _, why = carOf(player)
	return why
end

function RaceService.buyInFor(player: Player): number
	return (CFG.BuyIn :: any)[ProgressionService.rank(player).Id] or CFG.BuyIn.courier
end

local function tell(race: Race, kind: string, info: any)
	for _, racer in race.racers do
		if racer.player then
			update:FireClient(racer.player, kind, info)
		end
	end
end

local function close(race: Race, why: string?, refund: boolean?)
	if race.state == "over" then
		return
	end
	race.state = "over"
	if races[race.course.route.Id] == race then
		races[race.course.route.Id] = nil
	end
	for _, player in race.entrants do
		if raceOf[player] == race then
			raceOf[player] = nil
			player:SetAttribute("Racing", nil)
			update:FireClient(player, "over", why)
		end
		if refund and race.buyIn > 0 and player.Parent then
			EconomyService.grant(player, "dirty", race.buyIn, "race refund")
		end
	end
	for _, racer in race.racers do
		if racer.car.Parent then
			racer.car:SetAttribute("HoldUntil", nil)
		end
		if racer.driver then
			-- (they roll on a little before they go)
			VehicleService.setAIInput(racer.car, { throttle = 0, steer = 0, parked = true })
			task.delay(8, function()
				racer.car:Destroy()
			end)
		end
	end
end

-- Takes a player out of the race they're in. Whoever leaves before it starts gets their money back.
function RaceService.leave(player: Player, why: string?): boolean
	local race = raceOf[player]
	if not race then
		return false
	end
	raceOf[player] = nil
	player:SetAttribute("Racing", nil)
	update:FireClient(player, "over", why)
	table.remove(race.entrants, table.find(race.entrants, player) or #race.entrants + 1)
	if race.state == "open" then
		if race.buyIn > 0 and player.Parent then
			EconomyService.grant(player, "dirty", race.buyIn, "race refund")
		end
	end
	for _, racer in race.racers do
		if racer.player == player then
			racer.out = true
			racer.car:SetAttribute("HoldUntil", nil)
		end
	end
	if #race.entrants == 0 then
		close(race)
	end
	return true
end

local function gridSpot(course: Course, slot: number): CFrame
	local row, side = (slot - 1) // 2, if slot % 2 == 1 then -9 else 9
	local at = course.line * CFrame.new(side, 0, 12 + row * ROW)
	return CFrame.lookAlong(StreetProps.ground(at.Position), course.line.LookVector)
end

local function putOnGrid(car: Model, spot: CFrame, driver: Player?, goAt: number)
	local chassis = car.PrimaryPart :: BasePart
	local tuning: any = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
	car:SetAttribute("HoldUntil", goAt)
	if not chassis.Anchored then
		chassis:SetNetworkOwner(nil)
	end
	-- (pinned while it changes hands, or it's knocked about by where the driver's game still has it)
	chassis.Anchored = true
	car:PivotTo(spot * CFrame.new(0, tuning.RideHeight + tuning.Size.Y / 2 + 0.2, 0))
	chassis.AssemblyLinearVelocity = Vector3.zero
	chassis.AssemblyAngularVelocity = Vector3.zero
	task.delay(0.8, function()
		if car.Parent then
			chassis.Anchored = false
			if driver and VehicleService.getDriver(car) == driver then
				chassis:SetNetworkOwner(driver)
			end
		end
	end)
end

local function start(race: Race)
	local course = race.course
	-- whoever's wandered off isn't in it
	local cars: { [Player]: Model } = {}
	for _, player in table.clone(race.entrants) do
		local car = carOf(player)
		local chassis = car and car.PrimaryPart
		if car and chassis and (chassis.Position - course.line.Position).Magnitude <= CFG.StayReach and not HeatService.isWanted(player) then
			cars[player] = car
		else
			RaceService.leave(player, "The race went without you.")
		end
	end
	if race.state == "over" then
		return
	end
	race.state = "grid"
	race.night = WorldService.isNight()
	race.goAt = workspace:GetServerTimeNow() + CFG.CountSeconds + 1
	local bots = math.max(0, CFG.Fill - #race.entrants)
	local names = table.clone(CFG.Racers.Names)
	-- (the players at the back: they've somebody to catch)
	local slot = 0
	for _ = 1, bots do
		slot += 1
		local kind = CFG.Racers.Cars[rng:NextInteger(1, #CFG.Racers.Cars)]
		local spot = gridSpot(course, slot)
		local car = VehicleService.spawn(kind, Palette.CarColors[rng:NextInteger(1, #Palette.CarColors)], spot * CFrame.new(0, 4, 0))
		car.Name = "RaceCar"
		local name = table.remove(names, rng:NextInteger(1, #names)) :: string
		car:SetAttribute("RacerName", name)
		WorldService.autoHeadlights(car)
		putOnGrid(car, spot, nil, race.goAt)
		table.insert(race.racers, {
			player = nil,
			name = name,
			car = car,
			driver = Driver.new(car, course.first, course.path[1]),
			speed = rng:NextNumber(CFG.Racers.Speed[1], CFG.Racers.Speed[2]),
			gate = 1,
			place = slot,
			tenths = nil,
			away = 0,
			out = false,
		})
	end
	for _, player in race.entrants do
		slot += 1
		local car = cars[player]
		putOnGrid(car, gridSpot(course, slot), player, race.goAt)
		table.insert(race.racers, { player = player, name = player.DisplayName, car = car, driver = nil, speed = 0, gate = 1, place = slot, tenths = nil, away = 0, out = false })
	end
	race.pot = if race.buyIn > 0 then Street.pot(race.buyIn, #race.entrants, bots, race.night) else 0
	race.endsAt = race.goAt + CFG.MaxSeconds
	tell(race, "grid", {
		route = course.route.Id,
		name = course.route.Name,
		gates = course.gates,
		line = course.line,
		goAt = race.goAt,
		count = #race.racers,
		pot = race.pot,
		night = race.night,
	})
end

local function finish(race: Race, racer: Racer, now: number)
	race.finishers += 1
	racer.place = race.finishers
	racer.tenths = math.max(1, math.floor((now - race.goAt) * 10 + 0.5))
	race.endsAt = math.min(race.endsAt, now + CFG.LateSeconds)
	local player = racer.player
	if not player then
		return
	end
	local id = race.course.route.Id
	local tenths = racer.tenths :: number
	local prize = Street.prize(race.pot, racer.place, #race.racers)
	if prize > 0 then
		EconomyService.grant(player, "dirty", prize, "street race")
	end
	local data = PlayerDataService.get(player)
	local best = false
	if data then
		local street = data.street
		best = street.races[id] == nil or tenths < street.races[id]
		if best then
			street.races[id] = tenths
		end
		if racer.place == 1 then
			street.wins += 1
			FeatService.count(player, "racer")
			if race.night then
				FeatService.count(player, "midnight")
			end
			local others = 0
			for _, other in race.racers do
				others += if other.player then 1 else 0
			end
			if race.buyIn > 0 and others == 1 then
				brokeUntil[player] = os.clock() + CFG.RestSeconds
			end
		end
	end
	local record = records[id]
	if not record or tenths < record.value then
		records[id] = { name = player.DisplayName, value = tenths }
		paintSign(race.course)
	end
	Analytics.event(player, "RaceFinished", tenths, { id, tostring(racer.place) })
	update:FireClient(player, "done", { place = racer.place, of = #race.racers, tenths = tenths, best = best, prize = prize })
	raceOf[player] = nil
	player:SetAttribute("Racing", nil)
end

-- How far round a racer is, to put them in order.
local function progress(race: Race, racer: Racer): number
	local gate = race.course.gates[racer.gate]
	local chassis = racer.car.PrimaryPart
	if racer.tenths then
		return 1e7 - racer.place
	elseif not gate or not chassis or racer.out then
		return -1
	end
	return racer.gate * 10000 - flat(gate - chassis.Position).Magnitude
end

local function drive(race: Race, racer: Racer, lead: number, dt: number, now: number)
	local driver = racer.driver :: Driver.State
	local path = race.course.path
	local position = driver.chassis.Position
	-- (its gate is the junction it's going to)
	local index = math.min(racer.gate, #path)
	if driver.to ~= path[index] then
		driver.from = if index > 1 then path[index - 1] else race.course.first
		driver.to = path[index]
	end
	local nodes = RoadGraph.nodes
	local here = nodes[driver.to].position
	local corner, angle = flat(here - position).Magnitude, 0
	local before = nodes[driver.from or race.course.first].position
	if path[index + 1] then
		local a, b = flat(here - before), flat(nodes[path[index + 1]].position - here)
		if a.Magnitude > 1 and b.Magnitude > 1 then
			angle = math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1))
		end
	end
	local speed = Street.pace(racer.speed, lead, corner, angle)
	-- (just out of a corner)
	local left = flat(position - before).Magnitude
	if index > 1 and left < 46 then
		speed = math.min(speed, 50 + left)
	end
	local ignore = {}
	for _, other in race.racers do
		if other.driver then
			ignore[other.car] = true
		end
	end
	Driver.cruise(driver, speed, dt, now, { ignore = ignore })
end

local function step(race: Race, dt: number)
	local now = workspace:GetServerTimeNow()
	if race.state == "open" then
		if now >= race.startsAt then
			start(race)
		end
		return
	elseif race.state == "grid" then
		if now >= race.goAt then
			race.state = "racing"
		end
		return
	elseif race.state ~= "racing" then
		return
	end
	local best = -1
	for _, racer in race.racers do
		if racer.player then
			best = math.max(best, progress(race, racer))
		end
	end
	for _, racer in race.racers do
		local chassis = racer.car.PrimaryPart
		if racer.tenths or racer.out then
			-- (one that's home carries on down the road)
			if racer.driver and chassis and not racer.out then
				Driver.advance(racer.driver, function(state)
					return Driver.randomNext(state, rng)
				end)
				Driver.cruise(racer.driver, 34, dt, os.clock())
			end
			continue
		end
		if not chassis or not racer.car.Parent then
			if racer.player then
				RaceService.leave(racer.player, "You lost your car, and the race with it.")
			end
			racer.out = true
			continue
		end
		local gate = race.course.gates[racer.gate]
		-- (the last one's the finish: closer)
		local reach = if racer.gate == #race.course.gates then 28 else CFG.GateRadius
		if flat(gate - chassis.Position).Magnitude <= reach and math.abs(gate.Y - chassis.Position.Y) < 30 then
			racer.gate += 1
			if racer.gate > #race.course.gates then
				finish(race, racer, now)
				continue
			end
		end
		local player = racer.player
		if player then
			racer.away = if VehicleService.getDriver(racer.car) == player then 0 else racer.away + dt
			if racer.away > CFG.AwaySeconds or player:GetAttribute("Jailed") then
				RaceService.leave(player, "You're out of the race.")
				continue
			end
			if race.night and not race.called and racer.gate > #race.course.gates / 2 then
				race.called = true
				for _, other in race.entrants do
					if raceOf[other] == race then
						HeatService.raiseTo(other, CFG.NightHeat)
						notice:FireClient(other, "raceHeat", "The police are on their way. Finish it, then lose them.")
					end
				end
			end
		else
			local lead = (progress(race, racer) - best)
			drive(race, racer, if math.abs(lead) > 5000 then math.sign(lead) * CFG.Racers.SlackDistance else lead, dt, os.clock())
			if (racer.driver :: Driver.State).needsRespawn or chassis.Position.Y < -20 then
				racer.out = true
			end
		end
	end
	-- who's where
	local order = table.clone(race.racers)
	table.sort(order, function(a, b)
		return progress(race, a) > progress(race, b)
	end)
	for place, racer in order do
		if racer.place ~= place and not racer.tenths then
			racer.place = place
			if racer.player and raceOf[racer.player] == race then
				update:FireClient(racer.player, "place", { place = place, gate = racer.gate })
			end
		end
	end
	local running = false
	for _, player in race.entrants do
		running = running or raceOf[player] == race
	end
	if not running then
		close(race)
	elseif now >= race.endsAt then
		close(race, "Time's up.")
	end
end

-- Enters the player in a route's race, starting one if there isn't one waiting. `paid`: for money
-- (whoever starts it says).
function RaceService.enter(player: Player, id: unknown, paid: unknown): (boolean, string?)
	local course = if typeof(id) == "string" then courses[id] else nil
	if not course then
		return false, "Bad request"
	end
	local why = whyNot(player)
	if why then
		return false, why
	end
	local character = player.Character
	if not character or (character:GetPivot().Position - course.line.Position).Magnitude > CFG.Reach + 20 then
		return false, "Drive up to the line first"
	end
	local race = races[course.route.Id]
	if race and race.state ~= "open" then
		return false, "There's a race on. Wait for it to finish."
	elseif race and #race.entrants >= CFG.Most then
		return false, "The grid's full"
	end
	local buyIn = if race then race.buyIn elseif paid == true then RaceService.buyInFor(player) else 0
	if not race and buyIn > 0 and (brokeUntil[player] or 0) > os.clock() and #Players:GetPlayers() == 1 then
		return false, "You've cleaned them out. Race for free, or come back in a few minutes."
	end
	if buyIn > 0 and not EconomyService.spend(player, "dirty", buyIn, "race buy-in") then
		return false, `You need ${buyIn} in cash on you`
	end
	local now = workspace:GetServerTimeNow()
	if not race then
		local wait = lobbySeconds or if #Players:GetPlayers() > 1 then CFG.LobbySeconds else CFG.AloneSeconds
		race = {
			course = course,
			buyIn = buyIn,
			host = player,
			entrants = {},
			racers = {},
			state = "open",
			startsAt = now + wait,
			goAt = 0,
			pot = 0,
			night = false,
			called = false,
			finishers = 0,
			endsAt = 0,
		} :: Race
		races[course.route.Id] = race
		for _, other in Players:GetPlayers() do
			if other ~= player and EventService.joins(other) and not raceOf[other] and not other:GetAttribute("HasCargo") and not other:GetAttribute("Jailed") then
				update:FireClient(other, "open", { route = course.route.Id, name = course.route.Name, buyIn = buyIn, host = player.DisplayName, startsAt = now + wait, at = course.line.Position })
			end
		end
	end
	table.insert(race.entrants, player)
	raceOf[player] = race
	player:SetAttribute("Racing", course.route.Id)
	for _, other in race.entrants do
		update:FireClient(other, "waiting", { name = course.route.Name, startsAt = race.startsAt, count = #race.entrants, buyIn = race.buyIn })
	end
	return true, nil
end

export type RaceView = { id: string, name: string, where: string, at: Vector3, miles: number, best: number?, record: Record?, on: string? }
function RaceService.view(player: Player): { RaceView }
	local data = PlayerDataService.get(player)
	local list = {}
	for _, route in CFG.Routes do
		local course = courses[route.Id]
		if course then
			table.insert(list, {
				id = route.Id,
				name = route.Name,
				where = route.Where,
				at = course.line.Position,
				miles = course.length * Config.Vehicles.MphPerStud / 3600,
				best = if data then data.street.races[route.Id] else nil,
				record = records[route.Id],
				on = races[route.Id] and races[route.Id].state,
			})
		end
	end
	return list
end

function RaceService.init()
	if not CFG.Enabled or not RoadGraph.load() then
		return
	end
	for _, route in CFG.Routes do
		local course = plan(route :: any)
		courses[route.Id] = course
		StreetProps.line(course.line * CFrame.new(0, 0.06, 0), 34)
		local at = StreetProps.beside(course.line, 25)
		local side = math.sign(course.line:PointToObjectSpace(at).X)
		local sign, label = StreetProps.sign(CFrame.lookAlong(at, -course.line.LookVector - course.line.RightVector * 0.35 * side), route.Name, COLOR)
		course.label = label
		paintSign(course)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "RacePrompt"
		prompt.ActionText = "Race"
		prompt.ObjectText = route.Name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.GamepadKeyCode = Enum.KeyCode.DPadDown
		prompt.MaxActivationDistance = CFG.Reach
		prompt.RequiresLineOfSight = false
		prompt.Parent = sign:FindFirstChild("Face")
		prompt.Triggered:Connect(function(player)
			local why = whyNot(player)
			local race = races[route.Id]
			if why then
				notice:FireClient(player, "info", why)
			else
				update:FireClient(player, "ask", {
					route = route.Id,
					name = route.Name,
					buyIn = if race then race.buyIn else RaceService.buyInFor(player),
					joining = race ~= nil and race.state == "open",
				})
			end
		end)
	end
	RunService.Heartbeat:Connect(function(dt)
		for _, race in races do
			step(race, dt)
		end
	end)
	Remotes.func("RaceAction").OnServerInvoke = function(player: Player, action: unknown, a: unknown, b: unknown)
		if action == "enter" then
			return RaceService.enter(player, a, b)
		elseif action == "leave" then
			return RaceService.leave(player, "You left the race."), nil
		end
		return false, "Bad request"
	end
	PlayerDataService.onLeft(function(player)
		RaceService.leave(player)
		brokeUntil[player] = nil
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks
---------------------------------------------------------------------------------------------------

function RaceService.debugCourse(id: string): any
	return courses[id]
end

function RaceService.debugRace(id: string): any
	return races[id]
end

-- How long others have to join (nil: as usual).
function RaceService.debugLobby(seconds: number?)
	lobbySeconds = seconds
end

function RaceService.debugReset(player: Player)
	brokeUntil[player] = nil
	RaceService.leave(player)
end

return RaceService
