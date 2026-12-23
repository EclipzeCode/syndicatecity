--!strict
-- Runs the story (Shared/Missions): who's standing where, what they say, and each step of whatever
-- mission a player's on. A mission's a player's own (friends can come along and help fight), and it can
-- be put down at any step and picked up again: by going back to whoever gave it, or in the Tales app. The tales' chapters (Shared/Tales, TaleBook) run here too.
-- Taking a job, a shift or a trip to jail puts it down by itself.
--
-- For the client (StoryController): "StoryUpdate" says what to do now and where; "StoryTalk" opens a
-- conversation, and StoryAnswer moves it on.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Tales = require(ReplicatedStorage.Shared.Tales)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local Driver = require(script.Parent.Parent.Navigation.Driver)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local StoryProps = require(script.Parent.Parent.Vehicles.StoryProps)
local StreetProps = require(script.Parent.Parent.Vehicles.StreetProps)
local CombatService = require(script.Parent.CombatService)
local DuckService = require(script.Parent.DuckService)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local GadgetService = require(script.Parent.GadgetService)
local GuideService = require(script.Parent.GuideService)
local HandService = require(script.Parent.HandService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local TaleBook = require(script.Parent.TaleBook)
local VehicleService = require(script.Parent.VehicleService)
local WorldService = require(script.Parent.WorldService)

local ROOKS = Config.Rooks
local FLAT = Vector3.new(1, 0, 1)
-- how near a place somebody has to be before it's peopled, and how far off before it's cleared again
local WAKE, SLEEP = 260, 420
local TALK_REACH = 18
local TAIL_SPEED, RUN_SPEED = 44, 60
local STOP_HEALTH, BOX_SECONDS = 8, 3
local BOSS_HEALTH = 420
local LOU_CASH = 5000

local StoryService = {}

type Spot = { at: Vector3, item: Model?, crew: { Fighters.Fighter }, awake: boolean, got: boolean }
type Run = {
	mission: Missions.Mission,
	index: number,
	since: number,
	-- goes with the step, and with the mission
	things: { Instance },
	kept: { Instance },
	spots: { Spot },
	-- the wave being fought
	wave: number,
	-- a car of the computer's, or one lent to the player
	car: Model?,
	chassis: BasePart?,
	driver: Driver.State?,
	-- the junction it's making for
	goal: string,
	going: boolean,
	health: number,
	boxed: number,
	loan: Model?,
	deadline: number?,
	meter: number,
	lost: number,
	-- where the last car stopped, and who got out of it
	carAt: Vector3?,
	npc: Model?,
	hint: string?,
	shown: string,
	-- they've made up their mind (a choice)
	chosen: boolean?,
}
type Talk = {
	who: string,
	npc: Model,
	lines: { Missions.Line },
	at: number,
	last: { string },
	onEnd: (index: number) -> string?,
	-- they've answered the last line, and been answered back
	over: boolean,
	-- somebody who isn't in the story
	info: any?,
}

local notice = Remotes.event("Notice")
local updateEvent = Remotes.event("StoryUpdate")
local talkEvent = Remotes.event("StoryTalk")
local sayEvent = Remotes.event("NpcSay")
local runs: { [Player]: Run } = {}
local talks: { [Player]: Talk } = {}
-- what happens when a mission that isn't part of the story is done, by its id
local sideDone: { [string]: (Player) -> () } = {}
local people: { [string]: Model } = {}
local rng = Random.new()
local home: Folder

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function stateOf(player: Player): Missions.State?
	local data = PlayerDataService.get(player)
	return if data then data.story else nil
end

local function placeAt(name: string): Vector3
	return (Missions.Places :: any)[name].at
end

local function flatGap(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
end

local function person(who: string): any
	return (Missions.People :: any)[who]
end

local function call(player: Player, line: { string }?)
	if line then
		sayEvent:FireClient(player, nil, line[2], person(line[1]).name)
	end
end

-- Facing the nearest road, standing on the ground.
local function standing(at: Vector3): CFrame
	local ground = StreetProps.ground(at)
	local node = RoadGraph.nodes[RoadGraph.nearest(at)]
	local look = if node then (node.position - ground) * FLAT else Vector3.zAxis
	return CFrame.lookAlong(ground, if look.Magnitude > 1 then look.Unit else Vector3.zAxis)
end

local function someone(who: string, at: CFrame, parent: Instance, forPlayer: Player?): Model
	local info = person(who)
	local model = Avatars.make(who, at, parent, info.color)
	model.Name = info.name
	model:SetAttribute("Story", who)
	-- (not one to go telling the police)
	CollectionService:RemoveTag(model, "Witness")
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart") :: BasePart
	local prompt = PropKit.prompt(root, "StoryPrompt", "Talk", info.name, { hold = 0, reach = 10 })
	if forPlayer then
		prompt:SetAttribute("ForUserId", forPlayer.UserId)
	end
	CollectionService:AddTag(prompt, "StoryPrompt")
	prompt.Triggered:Connect(function(player)
		StoryService.talkTo(player, who)
	end)
	return model
end

---------------------------------------------------------------------------------------------------
-- What to do now, on screen
---------------------------------------------------------------------------------------------------

local function stepOf(run: Run): Missions.Step
	return run.mission.steps[run.index]
end

-- Where the step is, and what that place is called.
local function target(player: Player, run: Run): (Vector3?, string)
	local step = stepOf(run)
	if step.kind == "talk" then
		local npc = run.npc or people[step.who or ""]
		return if npc then npc:GetPivot().Position else nil, person(step.who :: string).name
	elseif step.kind == "fetch" then
		local root = rootOf(player)
		local best: Vector3?, gap = nil, math.huge
		for _, spot in run.spots do
			local d = if root then (root.Position - spot.at).Magnitude else 0
			if not spot.got and d < gap then
				best, gap = spot.at, d
			end
		end
		return best, StoryProps.Names[step.item or ""] or ""
	elseif step.kind == "drive" and run.loan then
		if VehicleService.getOccupiedCar(player) == run.loan then
			return placeAt(step.to :: string), (Missions.Places :: any)[step.to].name
		end
		return (run.loan.PrimaryPart :: BasePart).Position, "The car"
	elseif (step.kind == "tail" or step.kind == "stop") and run.chassis then
		return run.chassis.Position, "The car"
	elseif step.kind == "lose" then
		return nil, ""
	end
	return placeAt(step.at :: string), (Missions.Places :: any)[step.at].name
end

local function show(player: Player, run: Run)
	local step = stepOf(run)
	local at, name = target(player, run)
	local line = run.hint or step.text
	if step.kind == "fetch" and #run.spots > 1 then
		local got = 0
		for _, spot in run.spots do
			got += if spot.got then 1 else 0
		end
		line ..= ` ({got}/{#run.spots})`
	elseif step.kind == "watch" and run.meter > 0 then
		line ..= ` · {math.floor(run.meter * 100)}%`
	elseif step.kind == "fight" and (step.waves or 1) > 1 and run.wave > 0 then
		line ..= ` ({math.min(run.wave, step.waves :: number)}/{step.waves})`
	end
	local key = `{run.index}|{line}|{name}|{if at then `{at.X // 30},{at.Z // 30}` else ""}|{run.deadline or 0}`
	if key == run.shown then
		return
	end
	run.shown = key
	updateEvent:FireClient(player, {
		title = run.mission.name,
		line = line,
		target = at,
		name = name,
		color = person(run.mission.who).color,
		endsAt = if run.deadline then workspace:GetServerTimeNow() + run.deadline - os.clock() else nil,
	})
end

---------------------------------------------------------------------------------------------------
-- Steps
---------------------------------------------------------------------------------------------------

local function keep(run: Run, thing: Instance)
	table.insert(run.things, thing)
end

local function clearCrews(run: Run)
	for _, spot in run.spots do
		Fighters.clear(spot.crew)
		table.clear(spot.crew)
	end
end

-- Puts a lent car away once nobody's in it.
local function putAway(car: Model?)
	if not car then
		return
	end
	task.spawn(function()
		for _ = 1, 60 do
			task.wait(4)
			if not car.Parent then
				return
			end
			VehicleService.takeBack(car)
		end
	end)
end

local function clearStep(run: Run)
	clearCrews(run)
	for _, thing in run.things do
		thing:Destroy()
	end
	table.clear(run.things)
	table.clear(run.spots)
	putAway(run.loan)
	run.car, run.chassis, run.driver, run.loan, run.deadline, run.hint = nil, nil, nil, nil, nil, nil
	run.goal, run.wave, run.meter, run.lost, run.health, run.boxed, run.going = "", 0, 0, 0, STOP_HEALTH, 0, false
	run.shown = ""
	run.since = os.clock()
end

local function clearAll(run: Run)
	clearStep(run)
	for _, thing in run.kept do
		thing:Destroy()
	end
	table.clear(run.kept)
	run.npc = nil
end

local function begin(player: Player, run: Run)
	clearStep(run)
	local step = stepOf(run)
	local state = stateOf(player)
	if state and step.at ~= "car" then
		state.mission, state.step = run.mission.id, run.index
		state.holds[run.mission.id] = run.index
	end
	if step.kind == "talk" and step.at == "car" then
		local at = run.carAt or placeAt("layby")
		local side = StreetProps.ground(at + Vector3.new(7, 0, 0))
		local root = rootOf(player)
		local look = if root then (root.Position - side) * FLAT else Vector3.zAxis
		local npc = someone(step.who :: string, CFrame.lookAlong(side, if look.Magnitude > 1 then look.Unit else Vector3.zAxis), home, player)
		run.npc = npc
		table.insert(run.kept, npc)
	elseif step.kind == "fetch" then
		for _, name in step.spots :: { string } do
			table.insert(run.spots, { at = placeAt(name), crew = {}, awake = false, got = false })
		end
	elseif step.kind == "fight" then
		run.spots = { { at = placeAt(step.at :: string), crew = {}, awake = false, got = false } }
	elseif step.kind == "lose" and (step.heat or 0) > 0 then
		HeatService.raiseTo(player, step.heat :: number)
	end
	call(player, step.call)
	show(player, run)
end

local function finish(player: Player, run: Run)
	local mission, state = run.mission, stateOf(player)
	clearAll(run)
	runs[player] = nil
	updateEvent:FireClient(player, nil)
	if not state then
		return
	end
	state.holds[mission.id] = nil
	-- (back to anything else that was put down)
	local other = next(state.holds)
	state.mission, state.step = other or "", if other then state.holds[other] else 0
	local after = sideDone[mission.id]
	if after then
		after(player)
	elseif mission.tale then
		TaleBook.finished(player, mission)
	elseif mission.hand then
		state.extra[mission.id] = true
		FeatService.count(player, "handstories")
	else
		state.done += 1
		FeatService.reach(player, "storyhalf", state.done)
		FeatService.reach(player, "story", state.done)
	end
	EconomyService.grant(player, "clean", mission.pay, "story")
	local _, promoted = ProgressionService.add(player, mission.rep)
	Analytics.event(player, "MissionDone", mission.pay, { mission.id })
	notice:FireClient(player, "mission", `{mission.name}: ${mission.pay} in the bank.`)
	if promoted then
		notice:FireClient(player, "promoted", `You're a {promoted.Name} now. {Goals.unlocks(promoted.Id)}.`)
	end
	if mission.joins then
		HandService.hire(player, mission.joins)
	else
		HandService.worked(player)
	end
	local npc = people[mission.who]
	local root = rootOf(player)
	sayEvent:FireClient(player, if npc and root and (npc:GetPivot().Position - root.Position).Magnitude < 60 then npc else nil, mission.outro, person(mission.who).name)
	TaleBook.changed(player)
end

local function nextStep(player: Player, run: Run)
	if runs[player] ~= run then
		return
	elseif run.index >= #run.mission.steps then
		finish(player, run)
	else
		run.index += 1
		begin(player, run)
	end
end

-- The step didn't work out: from the top of it.
local function again(player: Player, run: Run, why: string)
	notice:FireClient(player, "info", why)
	begin(player, run)
end

-- Whoever's helping: the player and their partners, near enough and on foot.
local function fighting(player: Player, at: Vector3): { Player }
	local list = {}
	local side = PartnerService.membersOf(player)
	table.insert(side, player)
	for _, one in side do
		local character = one.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 and not humanoid.SeatPart and (character:GetPivot().Position - at).Magnitude < 110 then
			table.insert(list, one)
		end
	end
	return list
end

local function rook(at: Vector3, out: number, stray: number, boss: string?): Fighters.Fighter
	local angle = rng:NextNumber(0, math.pi * 2)
	local info = boss and person(boss)
	return Fighters.make(at + Vector3.new(math.cos(angle) * out, 0, math.sin(angle) * out), stray, {
		kind = boss or ROOKS.Look,
		name = if info then info.name else "Rook",
		health = if boss then BOSS_HEALTH else ROOKS.Health,
		parent = home,
		accuracy = if boss then 0.36 else ROOKS.Accuracy,
		damage = if boss then 14 else ROOKS.Damage,
		interval = if boss then 0.9 else nil,
	})
end

local function pickUp(player: Player, who: Player, run: Run, spot: Spot)
	if who ~= player or runs[player] ~= run or spot.got or not table.find(run.spots, spot) then
		return
	elseif Fighters.standing(spot.crew) > 0 then
		notice:FireClient(player, "info", "Deal with The Rooks first")
		return
	end
	spot.got = true
	if spot.item then
		spot.item:Destroy()
	end
	for _, other in run.spots do
		if not other.got then
			run.shown = ""
			show(player, run)
			return
		end
	end
	nextStep(player, run)
end

local function wake(player: Player, run: Run, spot: Spot)
	local step = stepOf(run)
	spot.awake = true
	if step.kind == "fetch" then
		local item, point = StoryProps.item(home, step.item :: string, standing(spot.at))
		local prompt = PropKit.prompt(point, "StoryItem", "Pick up", StoryProps.Names[step.item :: string], { hold = 0.6, reach = 10 })
		prompt:SetAttribute("ForUserId", player.UserId)
		CollectionService:AddTag(prompt, "StoryPrompt")
		prompt.Triggered:Connect(function(who)
			pickUp(player, who, run, spot)
		end)
		spot.item = item
		keep(run, item)
		for _ = 1, step.guards or 0 do
			table.insert(spot.crew, rook(spot.at, rng:NextNumber(6, 12), 14))
		end
	else
		run.wave = math.max(1, run.wave)
		local state = stateOf(player)
		for _ = 1, Missions.count(step, if state then state.choice else "") do
			table.insert(spot.crew, rook(spot.at, rng:NextNumber(8, 17), 16))
		end
		if step.boss then
			table.insert(spot.crew, rook(spot.at, 4, 18, step.boss))
		end
	end
end

local function sleep(run: Run, spot: Spot)
	spot.awake = false
	Fighters.clear(spot.crew)
	table.clear(spot.crew)
	if spot.item then
		spot.item:Destroy()
		spot.item = nil
	end
end

local function setOff(run: Run, step: Missions.Step): boolean
	local at, to = placeAt(step.at :: string), placeAt(step.to :: string)
	-- (the nearest by road of a few, so it isn't the other side of a river)
	local spot: Driver.Spawn?, shortest = nil, math.huge
	for _ = 1, 6 do
		local try = Driver.findSpawn(rng, { around = at, near = NumberRange.new(20, 420), nearOnly = true, inSight = true } :: any)
		local length = if try then RoadGraph.routeLength(at, try.cframe.Position) else math.huge
		if try and length < shortest then
			spot, shortest = try, length
		end
	end
	if not spot then
		return false
	end
	-- (the one from an earlier try)
	for i = #run.kept, 1, -1 do
		if run.kept[i].Name == "StoryCar" then
			table.remove(run.kept, i):Destroy()
		end
	end
	local car = VehicleService.spawn(step.car :: string, if step.kind == "stop" then Color3.fromRGB(150, 116, 84) else Color3.fromRGB(138, 142, 152), spot.cframe)
	car.Name = "StoryCar"
	WorldService.autoHeadlights(car)
	run.car = car
	run.chassis = car.PrimaryPart :: BasePart
	run.driver = Driver.new(car, spot.from, spot.to)
	run.goal = RoadGraph.nearest(to)
	table.insert(run.kept, car)
	return true
end

local function pullOver(player: Player, run: Run)
	local car, chassis = run.car :: Model, run.chassis :: BasePart
	car:SetAttribute("BrokenDown", true)
	car:SetAttribute("ShotDamage", 1)
	VehicleService.setAIInput(car, { throttle = 0, steer = 0, parked = true })
	run.driver = nil
	run.carAt = chassis.Position
	notice:FireClient(player, "info", "They've pulled over.")
	task.delay(1.5, function()
		if runs[player] == run and run.car == car then
			run.carAt = if car.Parent then chassis.Position else run.carAt
			nextStep(player, run)
		end
	end)
end

-- Every frame: whoever's fighting, and a car on the move.
local function frame(player: Player, run: Run, dt: number)
	for _, spot in run.spots do
		if #spot.crew > 0 then
			local targets = fighting(player, spot.at)
			for _, fighter in spot.crew do
				Fighters.step(fighter, dt, targets)
			end
		end
	end
	local driver, chassis = run.driver, run.chassis
	if driver and chassis and run.going then
		Driver.advance(driver, function(state)
			return Driver.toward(state, run.goal, rng)
		end)
		Driver.cruise(driver, if stepOf(run).kind == "stop" then RUN_SPEED else TAIL_SPEED, dt, os.clock())
	end
end

local tick: { [string]: (Player, Run, Missions.Step, BasePart, number) -> () } = {}

function tick.go(player, run, step, root)
	if flatGap(root.Position, placeAt(step.at :: string)) < 34 then
		nextStep(player, run)
	end
end

function tick.fetch(player, run, _, root)
	for _, spot in run.spots do
		local gap = (root.Position - spot.at).Magnitude
		if not spot.got and not spot.awake and gap < WAKE then
			wake(player, run, spot)
		elseif spot.awake and gap > SLEEP then
			sleep(run, spot)
		end
	end
end

function tick.fight(player, run, step, root)
	local spot = run.spots[1]
	local gap = (root.Position - spot.at).Magnitude
	if not spot.awake then
		if gap < (if run.wave > 1 then WAKE else 130) then
			wake(player, run, spot)
		end
	elseif gap > SLEEP then
		sleep(run, spot)
	elseif Fighters.standing(spot.crew) == 0 then
		if run.wave >= (step.waves or 1) then
			nextStep(player, run)
			return
		end
		run.wave += 1
		spot.awake = false
		table.clear(spot.crew)
		notice:FireClient(player, "info", "Here come some more")
	end
end

function tick.drive(player, run, step, root)
	local loan = run.loan
	if not loan then
		run.hint = `Get to {(Missions.Places :: any)[step.at].name}`
		local at = placeAt(step.at :: string)
		if flatGap(root.Position, at) < 90 then
			run.loan = VehicleService.loan(player, step.car :: string, standing(at) * CFrame.new(0, 3, 0), Color3.fromRGB(186, 72, 62))
			run.hint = if run.loan then nil else "Get out of your car. You're taking another one"
		end
		return
	end
	local chassis = loan.PrimaryPart
	if not loan.Parent or not chassis or loan:GetAttribute("Sinking") then
		again(player, run, "That car's not going anywhere. There's another one where you found it.")
		return
	end
	local aboard = VehicleService.getOccupiedCar(player) == loan
	run.hint = if aboard then nil else "Get in the car"
	if aboard and not run.going then
		run.going = true
		if step.heat then
			HeatService.raiseTo(player, step.heat)
		end
		if step.seconds then
			run.deadline = os.clock() + step.seconds
		end
	end
	if run.deadline and os.clock() > run.deadline then
		again(player, run, "Out of time. Have another go.")
	elseif aboard and flatGap(chassis.Position, placeAt(step.to :: string)) < 45 then
		run.hint = "Pull up here"
		if chassis.AssemblyLinearVelocity.Magnitude < 12 then
			nextStep(player, run)
		end
	end
end

local function lead(player: Player, run: Run, step: Missions.Step, root: BasePart): boolean
	if not run.car then
		if flatGap(root.Position, placeAt(step.at :: string)) < 420 then
			setOff(run, step)
		end
		return false
	end
	local chassis = run.chassis
	if not run.car.Parent or not chassis or chassis.Position.Y < -60 or (run.driver and run.driver.needsRespawn) then
		-- (stuck, or in the river: nobody's fault)
		begin(player, run)
		return false
	end
	return true
end

local function arrived(run: Run, step: Missions.Step): boolean
	local position = (run.chassis :: BasePart).Position
	local driver = run.driver
	return flatGap(position, placeAt(step.to :: string)) < 90 or (driver ~= nil and driver.to == run.goal and flatGap(position, RoadGraph.nodes[driver.to].position) < 45)
end

function tick.tail(player, run, step, root, dt)
	if not lead(player, run, step, root) then
		return
	end
	local gap = ((run.chassis :: BasePart).Position - root.Position).Magnitude
	if not run.going then
		run.hint = "Find the car, and hang back"
		if gap < 150 then
			run.going = true
			run.hint = nil
		end
		return
	end
	run.meter, run.lost = Missions.tail(run.meter, run.lost, gap, dt)
	run.hint = if run.meter > 0.3 then "Too close! Back off" elseif run.lost > 0.2 then "You're losing them. Catch up" else nil
	if run.meter >= 1 then
		again(player, run, "They saw you. Give it a minute and pick them up again.")
	elseif run.lost >= 1 then
		again(player, run, "You lost them. They'll be back at the same place.")
	elseif arrived(run, step) then
		VehicleService.setAIInput(run.car :: Model, { throttle = 0, steer = 0, parked = true })
		run.driver = nil
		nextStep(player, run)
	end
end

function tick.stop(player, run, step, root, dt)
	if run.carAt and run.car and not run.driver or not lead(player, run, step, root) then
		return
	end
	local chassis = run.chassis :: BasePart
	local gap = (chassis.Position - root.Position).Magnitude
	if not run.going then
		run.going = gap < 170
		return
	end
	run.lost = if gap > 700 then run.lost + dt / 20 else 0
	run.boxed = if chassis.AssemblyLinearVelocity.Magnitude < 5 and gap < 26 then run.boxed + dt else math.max(0, run.boxed - dt)
	if run.health <= 0 or run.boxed >= BOX_SECONDS then
		pullOver(player, run)
	elseif arrived(run, step) or run.lost >= 1 then
		again(player, run, "He got away. June's found him again, back where he started.")
	end
end

function tick.watch(player, run, step, root, dt)
	local at = placeAt(step.at :: string)
	local gap = flatGap(root.Position, at)
	if gap < WAKE and #run.things == 0 then
		for i, who in (step.cast or { ROOKS.Look, ROOKS.Look }) :: { string } do
			local side = if i % 2 == 0 then 1 else -1
			local feet = StreetProps.ground(at + Vector3.new(side * 2.4, 0, 0))
			local model = Avatars.make(who, CFrame.lookAlong(feet, Vector3.new(-side, 0, 0)), home)
			CollectionService:RemoveTag(model, "Witness")
			keep(run, model)
		end
	end
	local near, far = step.near :: number, step.far :: number
	if gap < near then
		run.meter = math.max(0, run.meter - dt * 0.25)
		run.hint = "Too close! They'll see you"
	elseif gap <= far then
		run.meter += dt / (step.seconds :: number)
		run.hint = nil
		if run.meter >= 1 then
			nextStep(player, run)
		end
	else
		run.hint = if run.meter > 0 then "Too far off to see anything" else nil
	end
end

function tick.lose(player, run)
	if os.clock() - run.since > 4 and not HeatService.isWanted(player) then
		nextStep(player, run)
	end
end

local function step(player: Player, run: Run, dt: number)
	local root = rootOf(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if player:GetAttribute("Jailed") or player:GetAttribute("OnDuty") or player:GetAttribute("Arena") or player:GetAttribute("Heist") then
		StoryService.pause(player)
		return
	elseif not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local now = stepOf(run)
	local act = tick[now.kind]
	if act then
		act(player, run, now, root, dt)
	end
	if runs[player] == run then
		show(player, run)
	end
end

---------------------------------------------------------------------------------------------------
-- Starting, stopping and talking
---------------------------------------------------------------------------------------------------

local function rankIndex(player: Player): number
	return Goals.index(ProgressionService.rank(player).Id)
end

-- Everything they could start now: Mags' work, the hands' own, and the tales.
local function openTo(player: Player, state: Missions.State): { Missions.Mission }
	local list = Missions.open(state, rankIndex(player), Goals.index)
	for _, mission in TaleBook.open(player) do
		table.insert(list, mission)
	end
	return list
end

function StoryService.isOn(player: Player): boolean
	return runs[player] ~= nil
end

local function mayStart(player: Player): (boolean, string?)
	if GuideService.isActive(player) then
		return false, "Finish your first job first"
	elseif JobService.hasJob(player) then
		return false, "Finish the job you're on first"
	elseif player:GetAttribute("Jailed") or player:GetAttribute("OnDuty") or player:GetAttribute("Arena") or player:GetAttribute("Heist") or player:GetAttribute("Racing") then
		return false, "Not right now"
	end
	return true, nil
end

local function run(player: Player, mission: Missions.Mission, index: number)
	local r: Run = {
		mission = mission, index = math.clamp(index, 1, #mission.steps), since = os.clock(),
		things = {}, kept = {}, spots = {}, wave = 0, car = nil, chassis = nil, driver = nil, goal = "", going = false,
		health = STOP_HEALTH, boxed = 0, loan = nil, deadline = nil, meter = 0, lost = 0, carAt = nil, npc = nil, hint = nil, shown = "",
	}
	runs[player] = r
	begin(player, r)
end

function StoryService.start(player: Player, id: unknown): (boolean, string?)
	local state, mission = stateOf(player), Missions.get(id)
	if not state or not mission then
		return false, "Bad request"
	elseif runs[player] then
		return false, "One thing at a time"
	end
	local ok, why = mayStart(player)
	if not ok then
		return false, why
	elseif not table.find(openTo(player, state), mission) then
		return false, "Not yet"
	end
	Analytics.event(player, "MissionStart", 1, { mission.id })
	notice:FireClient(player, "info", `Mission: {mission.name}`)
	run(player, mission, state.holds[mission.id] or 1)
	TaleBook.changed(player)
	return true, nil
end

-- Starts one that isn't part of the story (Missions.Side).
function StoryService.special(player: Player, id: string): (boolean, string?)
	local state, mission = stateOf(player), Missions.get(id)
	if not state or not mission or not mission.side then
		return false, "Bad request"
	elseif runs[player] then
		return false, "One thing at a time"
	end
	local ok, why = mayStart(player)
	if not ok then
		return false, why
	end
	run(player, mission, state.holds[id] or 1)
	return true, nil
end

-- What happens once it's done.
function StoryService.onSpecial(id: string, done: (Player) -> ())
	sideDone[id] = done
end

-- Picks up one that was put down (the last, unless it says), at the step it was on.
function StoryService.resume(player: Player, id: unknown): (boolean, string?)
	local state = stateOf(player)
	local mission = state and Missions.get(if id == nil then state.mission else id)
	local index = state and mission and state.holds[mission.id]
	if runs[player] then
		return false, "Put down the one you're on first"
	elseif not state or not mission or not index then
		return false, "There's nothing on hold"
	end
	local ok, why = mayStart(player)
	if not ok then
		return false, why
	end
	run(player, mission, index)
	TaleBook.changed(player)
	return true, nil
end

function StoryService.pause(player: Player, quiet: boolean?)
	local r = runs[player]
	if not r then
		return
	end
	clearAll(r)
	runs[player] = nil
	if player.Parent then
		updateEvent:FireClient(player, nil)
		if not quiet then
			notice:FireClient(player, "info", `{r.mission.name} is on hold. Pick it up again in the Tales app.`)
		end
		TaleBook.changed(player)
	end
end

-- The next thing said, and what can be answered.
local function saying(talk: Talk): any
	local info = talk.info or person(talk.who)
	local line = talk.lines[talk.at]
	return {
		npc = talk.npc,
		name = info.name,
		caption = info.does,
		color = info.color,
		line = line[1],
		options = if talk.over then { "See you" } elseif talk.at == #talk.lines then talk.last else { line[2] },
	}
end

local function open(player: Player, who: string, npc: Model, lines: { Missions.Line }, last: { string }, onEnd: (number) -> string?, info: any?)
	local talk: Talk = { who = who, npc = npc, lines = lines, at = 1, last = last, onEnd = onEnd, over = false, info = info }
	talks[player] = talk
	talkEvent:FireClient(player, saying(talk))
end

-- A few words with somebody who isn't in the story: `info` is { name, does, color }. `onEnd` gets which
-- answer they gave, and says what's said back.
function StoryService.chat(player: Player, npc: Model, info: any, line: string, options: { string }, onEnd: (number) -> string?)
	open(player, info.name, npc, { { line } }, options, onEnd, info)
end

-- Answers whoever they're talking to. Returns what's said next, or false once it's over.
function StoryService.answer(player: Player, index: unknown): any
	local talk = talks[player]
	local root = rootOf(player)
	if not talk or typeof(index) ~= "number" then
		return false
	elseif index == 0 or not root or not talk.npc.Parent or (talk.npc:GetPivot().Position - root.Position).Magnitude > TALK_REACH * 1.6 then
		talks[player] = nil
		return false
	elseif talk.over then
		talks[player] = nil
		return false
	elseif talk.at < #talk.lines then
		if index ~= 1 then
			return false
		end
		talk.at += 1
		return saying(talk)
	elseif not talk.last[index] then
		return false
	end
	local reply = talk.onEnd(index)
	if reply then
		talk.over = true
		talk.lines = { { reply } }
		talk.at = 1
		return saying(talk)
	end
	if talks[player] == talk then
		talks[player] = nil
	end
	return false
end

function StoryService.talkTo(player: Player, who: string)
	local state = stateOf(player)
	local r = runs[player]
	local npc = if r and r.npc and r.npc:GetAttribute("Story") == who then r.npc else people[who]
	local root = rootOf(player)
	if not state or not npc or not root or (npc:GetPivot().Position - root.Position).Magnitude > TALK_REACH then
		return
	end
	local info = person(who)
	if r then
		local now = stepOf(r)
		if now.kind == "talk" and now.who == who then
			local lines = now.lines :: { Missions.Line }
			local last = { lines[#lines][2] }
			if now.choice then
				last = {}
				for _, choice in now.choice do
					table.insert(last, choice.label)
				end
			end
			open(player, who, npc, lines, last, function(index)
				if runs[player] ~= r or stepOf(r) ~= now or r.chosen then
					return nil
				end
				local choice = now.choice and now.choice[index]
				if choice then
					r.chosen = true
					state.choice = choice.key
					Analytics.event(player, "StoryChoice", 1, { choice.key })
					if choice.key == "hand" then
						EconomyService.grant(player, "dirty", LOU_CASH, "story")
					end
					-- (time to hear the answer before he's gone)
					task.delay(6, nextStep, player, r)
					return choice.reply
				end
				nextStep(player, r)
				return nil
			end)
			return
		end
	else
		for _, mission in openTo(player, state) do
			if mission.who ~= who then
				continue
			elseif state.holds[mission.id] then
				open(player, who, npc, { { `Ready to get back to it? {mission.about}`, "" } }, { "Let's go", "Not now" }, function(index)
					if index == 1 then
						local ok, why = StoryService.resume(player, mission.id)
						return if ok then nil else `{why}.`
					end
					return nil
				end)
				return
			else
				open(player, who, npc, mission.intro, { "I'm in", "Not now" }, function(index)
					if index == 1 then
						local ok, why = StoryService.start(player, mission.id)
						return if ok then nil else `{why}.`
					end
					return nil
				end)
				return
			end
		end
		local following = Missions.nextMain(state)
		if following and following.who == who then
			for _, rank in Config.Progression.Ranks do
				if rank.Id == following.rank and Goals.index(rank.Id) > rankIndex(player) then
					sayEvent:FireClient(player, npc, `I'll have something for you once you're a {rank.Name}.`, info.name)
					return
				end
			end
		end
	end
	sayEvent:FireClient(player, npc, info.idle[rng:NextInteger(1, #info.idle)], info.name)
end

---------------------------------------------------------------------------------------------------
-- The Crew app
---------------------------------------------------------------------------------------------------

export type MissionView = { id: string, name: string, about: string, who: string, place: string, at: Vector3, rank: string? }

local function missionView(player: Player, mission: Missions.Mission): MissionView
	local info = person(mission.who)
	local place = (Missions.Places :: any)[info.place]
	local needs = Goals.index(mission.rank)
	return {
		id = mission.id, name = mission.name, about = mission.about, who = info.name, place = place.name, at = place.at,
		rank = if needs > rankIndex(player) then (Config.Progression.Ranks :: any)[needs].Name else nil,
	}
end

function StoryService.view(player: Player): any
	local state = stateOf(player)
	if not state then
		return nil
	end
	local r = runs[player]
	local held = Missions.get(state.mission)
	local following = Missions.nextMain(state)
	local extra = {}
	for _, mission in Missions.open(state, rankIndex(player), Goals.index) do
		if mission.hand and mission ~= held then
			table.insert(extra, missionView(player, mission))
		end
	end
	return {
		done = state.done,
		of = #Missions.Main,
		on = if r then { name = r.mission.name, line = stepOf(r).text } else nil,
		held = if held and not r then missionView(player, held) else nil,
		following = if following and following ~= held then missionView(player, following) else nil,
		extra = extra,
	}
end

-- Something for the "What now?" button: what's on hold, or what could be started.
function StoryService.idea(player: Player): { name: string, who: string, held: boolean }?
	local state = stateOf(player)
	if not state or runs[player] then
		return nil
	end
	local held = Missions.get(state.mission)
	local mission = held or openTo(player, state)[1]
	return if mission then { name = mission.name, who = person(mission.who).name, held = held ~= nil } else nil
end

function StoryService.init()
	home = Instance.new("Folder")
	home.Name = "Story"
	home.Parent = workspace
	task.spawn(function()
		-- (once their avatars are ready, or as good as they'll get)
		for _ = 1, 20 do
			if Avatars.readyCount("tino") > 0 and Avatars.readyCount("mags") > 0 and Avatars.readyCount("june") > 0 and Avatars.readyCount("lou") > 0 and Avatars.readyCount("benny") > 0 then
				break
			end
			task.wait(0.5)
		end
		for who, info in Missions.People :: any do
			if info.place then
				people[who] = someone(who, standing(placeAt(info.place)), home)
			end
		end
	end)

	CombatService.onCarHit(function(car, shooter)
		for player, r in runs do
			if r.car == car and r.driver and stepOf(r).kind == "stop" and (shooter == player or table.find(PartnerService.membersOf(player), shooter)) then
				r.health -= 1
				car:SetAttribute("ShotDamage", 1 - math.max(0, r.health) / STOP_HEALTH)
			end
		end
	end)
	GadgetService.onCaught(function(catcher, position, reach)
		local r = runs[catcher]
		if r and r.driver and r.chassis and stepOf(r).kind == "stop" and (r.chassis.Position - position).Magnitude <= reach then
			r.health = 0
			return true
		end
		return false
	end)
	JobService.onStatus(function(player, status)
		if status == "accepted" then
			StoryService.pause(player)
		end
	end)
	PlayerDataService.onLoaded(function(_, data)
		-- (from when only one could be on hold)
		local story = data.story
		if story.mission ~= "" and not story.holds[story.mission] then
			story.holds[story.mission] = story.step
		end
	end)
	PlayerDataService.onLeft(function(player)
		StoryService.pause(player, true)
		talks[player] = nil
	end)

	Remotes.func("GetStory").OnServerInvoke = function(player: Player)
		local r = runs[player]
		return { book = TaleBook.view(player, if r then r.mission.id else nil, if r then stepOf(r).text else nil), story = StoryService.view(player), hands = HandService.view(player), ducks = DuckService.view(player) }
	end
	Remotes.func("StoryAnswer").OnServerInvoke = StoryService.answer
	TaleBook.init(function(player)
		return runs[player] ~= nil or talks[player] ~= nil
	end)
	Remotes.func("StoryAction").OnServerInvoke = function(player: Player, action: unknown, id: unknown)
		if action == "resume" then
			return StoryService.resume(player, id)
		elseif action == "track" then
			return TaleBook.track(player, id)
		elseif action == "pause" then
			StoryService.pause(player, true)
			return true
		end
		return false, "Bad request"
	end

	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		for player, r in runs do
			frame(player, r, dt)
		end
		since += dt
		if since >= 0.25 then
			for player, r in table.clone(runs) do
				step(player, r, since)
			end
			since = 0
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (Tools.ServerTestsStory)
---------------------------------------------------------------------------------------------------

function StoryService.debugRun(player: Player): any
	return runs[player]
end

function StoryService.debugPerson(who: string): Model?
	return people[who]
end

function StoryService.debugStart(player: Player, id: string, index: number?)
	StoryService.pause(player, true)
	run(player, Missions.get(id) :: Missions.Mission, index or 1)
end

function StoryService.debugTalk(player: Player): any
	return talks[player]
end

-- As if they'd held the prompt on the first thing left.
function StoryService.debugPick(player: Player)
	local r = runs[player]
	for _, spot in r.spots do
		if not spot.got then
			pickUp(player, player, r, spot)
			return
		end
	end
end

return StoryService
