--!nocheck
-- Server tests: the police suspicion and reputation rules (pure), the pickup contact handoff and the
-- police encounter state machine (live, with the first player in the server).
--
-- Run during a Studio playtest (one player is enough), from the Server command bar:
--   print(game.ServerStorage.Debug:Invoke("test"))
-- Main passes the live services in, since requiring them from the command bar would load fresh
-- copies. The live tests move the player around and clean up after themselves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Suspicion = require(ServerScriptService.Server.Police.Suspicion)
local Handoff = require(ServerScriptService.Server.Jobs.Handoff)
local Collectors = require(ServerScriptService.Server.Jobs.Collectors)
local Avatars = require(ServerScriptService.Server.Jobs.Avatars)
local Syndicates = require(ServerScriptService.Server.Jobs.Syndicates)
local Reputation = require(ServerScriptService.Server.Jobs.Reputation)
local Payments = require(ServerScriptService.Server.Jobs.Payments)
local Goods = require(ServerScriptService.Server.Market.Goods)
local BankRules = require(ReplicatedStorage.Shared.BankRules)
local Items = require(ServerScriptService.Server.Market.Items)
local Pricing = require(ServerScriptService.Server.Market.Pricing)
local Evidence = require(ServerScriptService.Server.Police.Evidence)
local Progression = require(ServerScriptService.Server.Jobs.Progression)
local Skim = require(ServerScriptService.Server.Jobs.Skim)
local Retaliation = require(ServerScriptService.Server.Jobs.Retaliation)
local Bribe = require(ServerScriptService.Server.Police.Bribe)
local Vendors = require(ServerScriptService.Server.Market.Vendors)
local ContactLinesModule = require(ServerScriptService.Server.Jobs.ContactLines)

local results = {}
local failures = 0

local function check(name: string, ok: boolean, detail: any?)
	if not ok then
		failures += 1
	end
	table.insert(results, `{if ok then "PASS" else "FAIL"}  {name}{if not ok and detail ~= nil then `  ({tostring(detail)})` else ""}`)
end

local CFG = {
	SpeedingPerSecond = 14,
	SpeedingFullOver = 25,
	CargoPerSecond = 6,
	CargoSuspicionCap = 60,
	HeatMultiplier = 1,
	DecayPerSecond = 6,
	InvestigateThreshold = 35,
	PursuitThreshold = 100,
	ClearThreshold = 5,
	LoseSightSeconds = 6,
	InvestigateMaxSeconds = 35,
}

local function obs(speedOver, cargoRisk, heat)
	return { speedOver = speedOver or 0, cargoRisk = cargoRisk or 0, heat = heat or 0 }
end

local function runFor(value, o, seconds)
	for _ = 1, math.floor(seconds / 0.1) do
		value = Suspicion.step(value, o, 0.1, CFG)
	end
	return value
end

local function suspicionTests()
	check("clean driving near police isn't suspicious", not Suspicion.isSuspicious(obs(), CFG))
	local slow = Suspicion.rates(obs(2), CFG)
	local fast = Suspicion.rates(obs(30), CFG)
	check("far over the limit is worse than slightly over", fast > slow, `{slow} vs {fast}`)
	check("speeding rate is capped at 150%", Suspicion.rates(obs(500), CFG) == 14 * 1.5)
	check("suspicion builds while speeding is visible", runFor(0, obs(25), 2) > 20)
	check("suspicion never passes the pursuit threshold", runFor(0, obs(100), 30) == 100)
	check("cargo alone stops at the cargo cap", runFor(0, obs(0, 1), 60) == 60)
	check("higher-risk cargo is noticed faster", runFor(0, obs(0, 1.5), 3) > runFor(0, obs(0, 1), 3))
	check("heat makes patrols quicker", runFor(0, obs(10, 0, 1), 2) > runFor(0, obs(10, 0, 0), 2))
	check("suspicion decays when nothing is visible", runFor(50, obs(), 3) < 50 and runFor(50, obs(), 20) == 0)
	check("cargo keeps suspicion at the cap, not above", runFor(90, obs(0, 1), 10) == 60)

	local S = Suspicion.nextState
	check("observing -> investigating at threshold", S("Observing", 35, 0, 1, CFG) == "Investigating")
	check("observing stays below threshold", S("Observing", 20, 0, 1, CFG) == "Observing")
	check("observing -> patrolling when suspicion is gone", S("Observing", 0, 0, 1, CFG) == "Patrolling")
	check("observing -> patrolling after losing sight", S("Observing", 20, 6, 1, CFG) == "Patrolling")
	check("investigating -> pursuing at threshold", S("Investigating", 100, 0, 1, CFG) == "Pursuing")
	check("investigating -> returning when clear", S("Investigating", 5, 0, 1, CFG) == "Returning")
	check("investigating -> returning after losing sight", S("Investigating", 50, 6, 1, CFG) == "Returning")
	check("investigation can't last forever", S("Investigating", 60, 0, 35, CFG) == "Returning")
	check("patrolling isn't changed by nextState", S("Patrolling", 100, 0, 0, CFG) == "Patrolling")
	check("a jolt adds suspicion", Suspicion.bump(10, 30, CFG) == 40)
	check("a jolt stops at the pursuit threshold", Suspicion.bump(90, 30, CFG) == 100)
end

---------------------------------------------------------------------------------------------------

local function rootOf(player)
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function teleport(player, position)
	-- (the ground there has to reach the client first, or now and then they fall through it)
	pcall(function()
		player:RequestStreamAroundAsync(position, 3)
	end)
	-- (the client owns its character: a late update from it can put them back where they were, so
	-- make sure they've stayed, twice running)
	-- (getting out of a car, their client puts them down beside it a moment later, wherever they are by
	-- then: with several clients on one computer, a good moment)
	local sitting = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if sitting and sitting.SeatPart then
		sitting.Sit = false
		for _ = 1, 20 do
			task.wait(0.1)
			if not sitting.SeatPart then
				break
			end
		end
		task.wait(0.5)
	end
	local stayed = 0
	for _ = 1, 16 do
		local root = rootOf(player)
		if not root then
			return
		end
		if stayed == 0 then
			root.AssemblyLinearVelocity = Vector3.zero
			player.Character:PivotTo(CFrame.new(position + Vector3.new(0, 3, 0)))
		end
		task.wait(0.15)
		local off = root.Position - position
		stayed = if Vector3.new(off.X, 0, off.Z).Magnitude < 8 then stayed + 1 else 0
		if stayed == 4 then
			return
		end
	end
end

local function contactFor(pickupName)
	local folder = workspace:FindFirstChild("Contacts")
	return folder and folder:FindFirstChild(`Contact ({pickupName})`)
end

local function handoffTests(services, player)
	local Jobs = services.JobService
	-- start from no job
	Jobs.debugFail(player)
	task.wait(0.1)

	local pickupBefore = Handoff.debugPending(player)
	check("no contract, no pending pickup", pickupBefore == nil)

	local board = Jobs.debugBoard()
	check("board offers contracts", #board > 0, #board)
	local tiers = {}
	for _, c in board do
		tiers[c.tier or "?"] = true
		check(`contract {c.pickupName} -> {c.dropoffName} is tiered`, c.tier ~= nil and c.routeSeconds ~= nil and c.risk ~= nil)
	end
	check("board mixes tiers", tiers.Routine and tiers.Standard and tiers["High-value"], next(tiers))
	check("board contracts carry no passcode", board[1] and board[1].passcode == nil)

	-- an honest job on stated terms, so the payout check below knows what to expect
	local contract = Jobs.debugBoardWithTerms("disclosed") or board[1]
	Jobs.debugSetDebt(player, contract.syndicateId, 0)
	local ok = Jobs.debugAccept(player, contract.id)
	Jobs.debugSetScam(player, false)
	check("accept contract", ok)
	local ok2 = Jobs.debugAccept(player, board[1] and board[1].id)
	check("can't accept a second contract", not ok2)

	local pickupName, options, correct = Handoff.debugPending(player)
	check("pending pickup matches contract", pickupName == contract.pickupName, pickupName)
	check("three answer options", options and #options == 3, options and #options)
	local unique = {}
	for _, o in options or {} do
		unique[o] = true
	end
	local count = 0
	for _ in unique do
		count += 1
	end
	check("options are distinct", count == 3)
	check("correct index is valid", correct and correct >= 1 and correct <= 3)

	local contact = contactFor(contract.pickupName)
	check("contact NPC spawned at the pickup", contact ~= nil)
	check("avatars are ready", Avatars.readyCount(contract.syndicateId or "") > 0 and Avatars.readyCount("collector") > 0)
	check("the contact is a Roblox avatar", contact and contact:FindFirstChildOfClass("Humanoid") ~= nil and contact:FindFirstChild("UpperTorso") ~= nil)
	check("the contact can't be hurt", contact and contact:GetAttribute("Npc") == true)
	check("no collector before the cargo's loaded", Collectors.debugAt(contract.dropoffName) == nil)
	check("contact has a talk prompt", contact and contact:FindFirstChild("ContactPrompt", true) ~= nil)
	check("answer keeps nothing replicated", contact and contact:FindFirstChild("ContactPrompt", true):GetAttribute("Correct") == nil)

	-- too far away: talking does nothing
	teleport(player, contact:GetPivot().Position + Vector3.new(60, 0, 0))
	task.wait(0.2)
	Handoff.debugTalk(player)
	check("can't talk from far away", not Handoff.debugSessionOpen(player))
	check("can't answer without talking", Handoff.debugAnswer(player, correct) == nil)

	-- in range
	teleport(player, contact:GetPivot().Position + Vector3.new(4, 0, 4))
	task.wait(0.2)
	Handoff.debugTalk(player)
	check("talking opens the dialogue", Handoff.debugSessionOpen(player))

	for _, bad in { "1", 0, 4, 1.5, -1, nil, {} } do
		task.wait(Config.Jobs.Contact.AnswerCooldown + 0.05)
		check(`rejects bad answer {tostring(bad)}`, Handoff.debugAnswer(player, bad) == nil)
	end
	local _, hasCargo = Jobs.debugActive(player)
	check("bad answers give no cargo", not hasCargo)

	task.wait(Config.Jobs.Contact.AnswerCooldown + 0.05)
	local wrong = correct % 3 + 1
	local reply = Handoff.debugAnswer(player, wrong)
	check("wrong answer is refused", reply and reply.ok == false and reply.done == false)
	_, hasCargo = Jobs.debugActive(player)
	check("wrong answer gives no cargo", not hasCargo)
	check("dialogue stays open for a retry", Handoff.debugSessionOpen(player))

	check("answers too fast are ignored", Handoff.debugAnswer(player, correct) == nil)
	task.wait(Config.Jobs.Contact.AnswerCooldown + 0.05)
	reply = Handoff.debugAnswer(player, correct)
	check("right answer hands over the cargo", reply and reply.ok == true and reply.done == true)
	_, hasCargo = Jobs.debugActive(player)
	check("player has the cargo", hasCargo)
	check("player HasCargo attribute set", player:GetAttribute("HasCargo") == true)
	check("dialogue closed after the handoff", not Handoff.debugSessionOpen(player))
	check("cargo risk visible to police", services.JobService.getCargoRisk(player) == contract.risk)
	local collector = Collectors.debugAt(contract.dropoffName)
	check("a collector waits at the dropoff", collector ~= nil and collector:FindFirstChildOfClass("Humanoid") ~= nil)
	check("the collector takes the delivery", collector and collector:FindFirstChild("CollectorPrompt", true) ~= nil)

	task.wait(Config.Jobs.Contact.AnswerCooldown + 0.05)
	check("replayed answer does nothing", Handoff.debugAnswer(player, correct) == nil)
	Handoff.debugTalk(player)
	check("can't reopen after pickup", not Handoff.debugSessionOpen(player))

	-- deliver: pays the contract once
	local cash = services.EconomyService.balance(player, "dirty")
	for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
		if part.Name == contract.dropoffName then
			teleport(player, part.Position)
		end
	end
	task.wait(0.2)
	Jobs.debugDropoff(player)
	Jobs.debugDropoff(player)
	local expected = if contract.terms == "disclosed" then contract.payout else services.EconomyService.balance(player, "dirty") - cash
	check("delivery pays the payout once", services.EconomyService.balance(player, "dirty") == cash + expected, services.EconomyService.balance(player, "dirty") - cash)
	check("job cleared after delivery", Jobs.debugActive(player) == nil)
	check("cargo cleared after delivery", player:GetAttribute("HasCargo") == false)
	check("the collector hangs around a moment", Collectors.debugAt(contract.dropoffName) == collector)

	-- a contract that fails mid-dialogue closes the dialogue and the contact goes away
	board = Jobs.debugBoard()
	local accepted2, refused2 = Jobs.debugAccept(player, board[1] and board[1].id)
	check("a second contract is accepted", accepted2, `{refused2}, {#board} on the board`)
	local name2 = Handoff.debugPending(player)
	local contact2 = contactFor(name2)
	teleport(player, contact2:GetPivot().Position + Vector3.new(4, 0, 4))
	task.wait(0.2)
	Handoff.debugTalk(player)
	check("second contract: dialogue opens", Handoff.debugSessionOpen(player))
	local _, options2, correct2 = Handoff.debugPending(player)
	Jobs.debugFail(player)
	task.wait(0.1)
	check("failed contract closes the dialogue", not Handoff.debugSessionOpen(player))
	task.wait(Config.Jobs.Contact.AnswerCooldown + 0.05)
	check("failed contract can't be picked up", Handoff.debugAnswer(player, correct2) == nil)
	check("failed contract: no cargo", player:GetAttribute("HasCargo") == false)
	task.wait(0.2)
	check("contact leaves once nobody needs it", contactFor(name2) == nil)
	check("options were sent", options2 ~= nil)

	-- walking away closes an open dialogue
	board = Jobs.debugBoard()
	Jobs.debugAccept(player, board[1].id)
	local name3 = Handoff.debugPending(player)
	local contact3 = contactFor(name3)
	teleport(player, contact3:GetPivot().Position + Vector3.new(4, 0, 4))
	task.wait(0.2)
	Handoff.debugTalk(player)
	teleport(player, contact3:GetPivot().Position + Vector3.new(80, 0, 0))
	task.wait(1.2)
	check("walking away closes the dialogue", not Handoff.debugSessionOpen(player))
	Jobs.debugFail(player)

	-- a job that falls through with the cargo aboard: the collector stops waiting
	board = Jobs.debugBoard()
	Jobs.debugAccept(player, board[1].id)
	Jobs.debugLoad(player)
	local loaded = Jobs.debugActive(player)
	check("collector turns up for the loaded cargo", loaded ~= nil and Collectors.debugAt(loaded.dropoffName) ~= nil)
	Jobs.debugFail(player)
	task.wait(0.2)
	check("collector leaves when the job fails", loaded ~= nil and Collectors.debugAt(loaded.dropoffName) == nil)
end

---------------------------------------------------------------------------------------------------

local function snapshotFor(services, player)
	for _, cop in services.PoliceService.debugSnapshot() do
		if cop.watch == player or cop.target == player then
			return cop
		end
	end
	return nil
end

-- The patrol observing or investigating the player (not one pursuing them), if any.
local function watcherOf(services, player)
	for _, cop in services.PoliceService.debugSnapshot() do
		if cop.watch == player then
			return cop
		end
	end
	return nil
end

local function entryFor(services, car)
	for _, cop in services.PoliceService.debugSnapshot() do
		if cop.car == car then
			return cop
		end
	end
	return nil
end

-- The nearest patrol car that's free to notice the player: on (or heading back to) its beat,
-- busy with nobody, and not giving this player a breather after an earlier encounter.
local function nearestFreeCop(services, player)
	local root = rootOf(player)
	local now = os.clock()
	local target
	local best = math.huge
	for _, cop in services.PoliceService.debugSnapshot() do
		local free = (cop.state == "Patrolling" or cop.state == "Returning") and cop.watch == nil and cop.target == nil
			and not cop.disabled and (cop.ignoring[player] or 0) <= now
		if free and cop.car.PrimaryPart then
			local d = (cop.car.PrimaryPart.Position - root.Position).Magnitude
			if d < best then
				target, best = cop.car, d
			end
		end
	end
	return target
end

-- The spot 16 studs to the right of a patrol car, or to its left where a building or a wall would
-- hide the right one from the car.
local function besideCar(player, car)
	local cf = car.PrimaryPart.CFrame
	local eye = cf.Position + cf.UpVector * 4
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { car, player.Character }
	local right = cf.Position + cf.RightVector * 16 + Vector3.new(0, 2, 0)
	local left = cf.Position - cf.RightVector * 16 + Vector3.new(0, 2, 0)
	if workspace:Raycast(eye, right - eye, params) and not workspace:Raycast(eye, left - eye, params) then
		return left
	end
	return right
end

-- Keeps the player pinned beside `car` (on its right if that's in the open) with the given apparent velocity until
-- `done()` is true or `timeout` seconds pass (with no `done`, for the whole time). If a patrol
-- starts watching the player the player sticks with that one, so the encounter being tested keeps
-- its line of sight even when a different car noticed first. Returns the car it ended beside.
-- Polling the police state instead of sleeping a fixed time keeps the tests from racing the
-- detection loop.
local function shadow(services, player, car, velocity, timeout, done)
	local root = rootOf(player)
	root.Anchored = true
	local deadline = os.clock() + timeout
	while true do
		local watcher = watcherOf(services, player)
		if watcher and watcher.car.PrimaryPart then
			car = watcher.car
		end
		if (done and done()) or os.clock() >= deadline then
			return car
		end
		player.Character:PivotTo(CFrame.new(besideCar(player, car)))
		root.AssemblyLinearVelocity = velocity
		task.wait(0.05)
	end
end

local function waitFor(timeout, done)
	local deadline = os.clock() + timeout
	while not done() and os.clock() < deadline do
		task.wait(0.05)
	end
	return done()
end

local function policeTests(services, player)
	local Heat = services.HeatService
	local Police = services.PoliceService
	local snapshot = Police.debugSnapshot()
	local beats = {}
	for _, cop in snapshot do
		if cop.beat then
			beats[cop.beat] = (beats[cop.beat] or 0) + 1
		end
	end
	local expected = 0
	for beat, count in Config.Police.Beats do
		expected += count
		check(`{count} patrol(s) on the {beat} beat`, beats[beat] == count, beats[beat])
	end
	check("patrols exist with no heat", #snapshot >= expected, #snapshot)

	-- start from a clean slate: earlier runs leave cooldowns and encounters behind
	Heat.clear(player)
	services.JobService.debugFail(player)
	Police.debugReset(player)

	-- standing next to a patrol doing nothing wrong
	local root = rootOf(player)
	shadow(services, player, nearestFreeCop(services, player), Vector3.zero, 2)
	check("an innocent player next to a patrol isn't watched", snapshotFor(services, player) == nil)
	check("and isn't wanted", not Heat.isWanted(player))

	-- speeding right beside a patrol: observed, then tailed, then pursued
	local fast = Vector3.new(Config.Heat.SpeedingThreshold + 30, 0, 0)
	local car = shadow(services, player, nearestFreeCop(services, player), fast, 3, function()
		return watcherOf(services, player) ~= nil
	end)
	local cop = watcherOf(services, player)
	check("speeding beside a patrol gets noticed", cop ~= nil and (cop.state == "Observing" or cop.state == "Investigating"), cop and cop.state)
	car = shadow(services, player, car, fast, 3, function()
		return Heat.getHeat(player) > 0
	end)
	check("heat rises while observed", Heat.getHeat(player) > 0, Heat.getHeat(player))
	-- suspicion builds at ~17/s, so the pursuit is due in about 6 s
	shadow(services, player, car, fast, 15, function()
		local entry = entryFor(services, car)
		return entry ~= nil and entry.state == "Pursuing"
	end)
	cop = entryFor(services, car)
	check("keeping it up escalates to a pursuit", cop ~= nil and cop.state == "Pursuing" and cop.target == player, cop and cop.state)
	check("a pursuit makes the player wanted", Heat.isWanted(player))
	check("the patrol's siren is on", car:GetAttribute("Siren") == true)

	-- the pursuit ends: the patrol goes back to its beat rather than staying on the player
	root.AssemblyLinearVelocity = Vector3.zero
	Heat.clear(player)
	waitFor(2, function()
		return snapshotFor(services, player) == nil
	end)
	cop = snapshotFor(services, player)
	check("pursuers stand down when the player isn't wanted", cop == nil, cop and cop.state)
	check("the patrol returns to its route", car:GetAttribute("PoliceState") == "Returning" or car:GetAttribute("PoliceState") == "Patrolling", car:GetAttribute("PoliceState"))
	local pursuer = entryFor(services, car)
	check("and leaves the player alone for a while", pursuer ~= nil and (pursuer.ignoring[player] or 0) > os.clock(), pursuer and pursuer.ignoring[player])

	-- slowing down ends an investigation (cars from the last encounter leave this player alone
	-- for a while, so use one that's free)
	Heat.clear(player)
	local second = shadow(services, player, nearestFreeCop(services, player), fast, 8, function()
		local watcher = watcherOf(services, player)
		return watcher ~= nil and watcher.state == "Investigating"
	end)
	local watcher = watcherOf(services, player)
	check("a second patrol starts tailing", watcher ~= nil and watcher.state == "Investigating" and watcher.car ~= car, watcher and watcher.state)
	check("the HUD hears about the tail", player:GetAttribute("PoliceAttention") == "tailed", player:GetAttribute("PoliceAttention"))
	check("tailing isn't a pursuit", not Heat.isWanted(player) and second:GetAttribute("Siren") ~= true)
	-- suspicion decays at 6/s from the investigate threshold, so the tail ends in about 5 s
	shadow(services, player, second, Vector3.zero, 15, function()
		return snapshotFor(services, player) == nil and (player:GetAttribute("PoliceAttention") or "") == ""
	end)
	local after = snapshotFor(services, player)
	check("driving clean ends the investigation", after == nil, after and `{after.state} {after.suspicion}`)
	check("the HUD tail indicator clears", (player:GetAttribute("PoliceAttention") or "") == "", player:GetAttribute("PoliceAttention"))
	check("the second patrol heads back to its beat", second:GetAttribute("PoliceState") == "Returning" or second:GetAttribute("PoliceState") == "Patrolling", second:GetAttribute("PoliceState"))
	check("and the player was never wanted", not Heat.isWanted(player))
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = false
	Heat.clear(player)
	Police.debugReset(player)
end

-- Debug:Invoke("contact"): accept a contract (a downtown one if offered), stand the player in
-- front of its contact and open the dialogue, to try the UI by hand.
local function meetContact(services, player)
	local Jobs = services.JobService
	Jobs.debugFail(player)
	local board = Jobs.debugBoard()
	local pick = board[1]
	for _, c in board do
		if c.pickupName == "Parking Lot B" then
			pick = c
		end
	end
	if not pick then
		return "the board is empty; wait for it to refill"
	end
	Jobs.debugAccept(player, pick.id)
	local name = Handoff.debugPending(player)
	local contact = contactFor(name)
	local cf = contact:GetPivot()
	local stand = cf.Position + cf.LookVector * 7 + Vector3.new(0, 3, 0)
	player.Character:PivotTo(CFrame.lookAt(stand, Vector3.new(cf.Position.X, stand.Y, cf.Position.Z)))
	task.wait(0.5)
	Handoff.debugTalk(player)
	return `talking to the contact at {name}`
end

local function drivingTests(services, player)
	local Heat = services.HeatService
	Heat.clear(player)
	services.JobService.debugFail(player)
	services.PoliceService.debugReset(player)
	local root = rootOf(player)
	local now = os.clock()

	-- traffic is out and lights follow the time of day
	task.wait(2.5)
	local traffic = services.TrafficService.debugSnapshot()
	check("civilian traffic is on the roads", #traffic >= Config.Traffic.Count, #traffic)
	local night = game.Lighting.ClockTime >= 18.3 or game.Lighting.ClockTime < 6.2
	local wrongLights = 0
	for _, cop in services.PoliceService.debugSnapshot() do
		if cop.car:GetAttribute("Headlights") ~= night then
			wrongLights += 1
		end
	end
	check(`police headlights are {if night then "on at night" else "off by day"}`, wrongLights == 0, wrongLights)

	-- standing in a patrol car's lane: it stops short instead of running you over. The player is
	-- put 45 studs ahead of a moving car; if the road bends or the car turns off before it gets
	-- there (it ends up further away than it started), that car never had the player in its lane,
	-- so another one is tried.
	local tried: { [Model]: boolean } = {}
	local car, speed, gap
	for _ = 1, 4 do
		local target
		for _, cop in services.PoliceService.debugSnapshot() do
			if not tried[cop.car] and cop.state == "Patrolling" and cop.car.PrimaryPart.AssemblyLinearVelocity.Magnitude > 20 then
				target = cop
				break
			end
		end
		if not target then
			task.wait(1)
			continue
		end
		car = target.car
		tried[car] = true
		root.Anchored = true
		local cf = car.PrimaryPart.CFrame
		local stand = cf.Position + cf.LookVector * 45
		player.Character:PivotTo(CFrame.new(stand.X, stand.Y + 1, stand.Z))
		task.wait(4)
		speed = car.PrimaryPart.AssemblyLinearVelocity.Magnitude
		gap = (car.PrimaryPart.Position - root.Position).Magnitude
		if gap <= 60 then
			break
		end
		root.Anchored = false
	end
	if not car or not gap then
		check("a moving patrol car to stand in front of", false, "none moving")
		return
	end
	check("a patrol car brakes for someone in its lane", speed < 4 and gap > 6, string.format("speed %.1f gap %.1f", speed, gap))

	-- and if you don't move, it takes an interest in you
	task.wait(5)
	local cop = snapshotFor(services, player)
	check("blocking a patrol car makes it suspicious", cop ~= nil and cop.car == car, cop and cop.state)
	root.Anchored = false
	Heat.clear(player)
	task.wait(0.5)

	-- ramming a patrol car: a hard knock gets you tailed straight away
	local rammed = services.PoliceService.debugRam(player, 45)
	task.wait(0.8)
	cop = nil
	for _, entry in services.PoliceService.debugSnapshot() do
		if entry.car == rammed then
			cop = entry
		end
	end
	check("ramming a patrol car gets you noticed", cop ~= nil and cop.watch == player, cop and cop.state)
	check("a hard ram goes straight to a tail", cop ~= nil and (cop.state == "Investigating" or cop.state == "Pursuing"), cop and `{cop.state} {cop.suspicion}`)
	check("ramming adds heat", Heat.getHeat(player) > 0, Heat.getHeat(player))
	Heat.clear(player)
	-- the rammed car would otherwise still be tailing the player when the next run starts
	services.PoliceService.debugReset(player)
end

-- A car driven out into deep water floods, sinks and is removed, and its cargo is lost.
local function sinkTests(services, player)
	local Jobs = services.JobService
	local Vehicles = services.VehicleService
	Jobs.debugFail(player)
	-- disclosed terms: an upfront job would be refused while the player owes that syndicate
	local contract = Jobs.debugBoardWithTerms("disclosed")
	Jobs.debugAccept(player, contract and contract.id)
	Jobs.debugLoad(player)
	check("sink test: carrying cargo", player:GetAttribute("HasCargo") == true)

	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	local car = Vehicles.debugGive(player, "Sedan", CFrame.new(1200, -4, -1000))
	local chassis = car.PrimaryPart
	car.DriverSeat:Sit(humanoid)
	waitFor(2, function()
		return humanoid.SeatPart ~= nil
	end)
	check("car goes under in deep water", waitFor(6, function()
		return car:GetAttribute("Sinking") == true
	end))
	check("cargo goes down with the car", waitFor(1, function()
		return player:GetAttribute("HasCargo") == false
	end))
	check("the driver gets out", waitFor(Config.Vehicles.Water.ExitSeconds + 1, function()
		return humanoid.SeatPart == nil
	end))
	local y = chassis.Position.Y
	task.wait(1)
	check("the car keeps sinking", chassis.Position.Y < y - 2, chassis.Position.Y - y)
	check("the sunk car is removed", waitFor(Config.Vehicles.Water.SinkSeconds + 1, function()
		return car.Parent == nil
	end))
	check("the owner has no car left", Vehicles.getPlayerCar(player) == nil)
	local flooded = 0
	for _, other in workspace.Vehicles:GetChildren() do
		if other:GetAttribute("Sinking") then
			flooded += 1
		end
	end
	check("cars on the roads stay dry", flooded == 0, flooded)
end

-- Reputation rules (pure).
local function reputationRuleTests()
	check("routine jobs are open to newcomers", Reputation.canTake(0, "Routine"))
	check("standard jobs need some trust", not Reputation.canTake(0, "Standard") and Reputation.canTake(Reputation.needed("Standard"), "Standard"))
	check("high-value jobs need more trust than standard", Reputation.needed("High-value") > Reputation.needed("Standard"))
	check("shunned players get nothing", not Reputation.canTake(Config.Reputation.Shunned, "Routine"))
	check("bigger jobs earn more", Reputation.gainFor("High-value") > Reputation.gainFor("Standard") and Reputation.gainFor("Standard") > Reputation.gainFor("Routine"))
	check("vengeful syndicates take a failure harder", Reputation.lossFor(0.9, "failed") < Reputation.lossFor(0.2, "failed"))
	check("losses are always losses", Reputation.lossFor(0, "busted") < 0)
	check("abandoning costs more than failing, failing more than a bust", Reputation.lossFor(0.5, "abandoned") < Reputation.lossFor(0.5, "failed") and Reputation.lossFor(0.5, "failed") < Reputation.lossFor(0.5, "busted"))
	check("reputation stays in range", Reputation.clamp(1000) == Config.Reputation.Max and Reputation.clamp(-1000) == Config.Reputation.Min)
end

-- Payment terms and scams (pure).
local function paymentRuleTests()
	local rng = Random.new(42)
	local honest, crooked = 0.95, 0.65
	check("upfront jobs are never scams", Payments.scamChance(crooked, 0, "upfront") == 0)
	check("dishonest syndicates scam more", Payments.scamChance(crooked, 0, "disclosed") > Payments.scamChance(honest, 0, "disclosed"))
	check("trust lowers the odds", Payments.scamChance(crooked, 60, "disclosed") < Payments.scamChance(crooked, 0, "disclosed"))
	check("but never to zero", Payments.scamChance(crooked, 100, "disclosed") > 0)

	local everyScamTold, honestClean, honestTold = true, 0, 0
	for _ = 1, 400 do
		everyScamTold = everyScamTold and #Payments.pickTells(rng, true) >= 1
		local tells = Payments.pickTells(rng, false)
		if #tells == 0 then
			honestClean += 1
		else
			honestTold += 1
		end
	end
	check("every scam shows a warning sign", everyScamTold)
	check("most honest jobs show none", honestClean > honestTold * 3, `{honestClean} clean, {honestTold} with a sign`)
	check("some honest jobs show one anyway", honestTold > 0)

	check("upfront pays less than on delivery", Payments.promised(1000, "upfront", false, rng) < Payments.promised(1000, "disclosed", false, rng))
	check("a generous promise is over the odds", Payments.promised(1000, "disclosed", true, rng) > 1000)
	check("upfront pays nothing on delivery", Payments.onDelivery(1000, 750, "upfront", false, rng) == 0)
	check("an honest disclosed job pays the promise", Payments.onDelivery(1000, 1200, "disclosed", false, rng) == 1200)
	local short, pittance, total, big = true, true, 0, false
	for _ = 1, 300 do
		short = short and Payments.onDelivery(1000, 1500, "disclosed", true, rng) < 1500
		pittance = pittance and Payments.onDelivery(1000, 0, "undisclosed", true, rng) <= 150
		local pay = Payments.onDelivery(1000, 0, "undisclosed", false, rng)
		total += pay
		big = big or pay >= 1800
	end
	check("a disclosed scam pays short", short)
	check("an undisclosed scam pays next to nothing", pittance)
	check("honest undisclosed pay averages about the job's worth", total / 300 > 850 and total / 300 < 1400, total / 300)
	check("undisclosed jobs sometimes pay big", big)

	local kept, repaid = Payments.settle(500, 800)
	check("a debt takes the whole payout first", kept == 0 and repaid == 500)
	kept, repaid = Payments.settle(500, 200)
	check("and the rest is kept", kept == 300 and repaid == 200)
	check("no debt, all kept", (Payments.settle(500, 0)) == 500)

	local spared = 0
	for _ = 1, 400 do
		if not Payments.keepScam(rng, crooked, 60) then
			spared += 1
		end
	end
	check("trusted players are often spared a scam", spared > 100 and spared < 400, spared)
	check("strangers never are", Payments.keepScam(rng, crooked, 0))
end

-- Upfront pay, debts and scams, live.
local function paymentTests(services, player)
	local Jobs, Economy = services.JobService, services.EconomyService
	Jobs.debugFail(player)
	local function deliver(contract)
		for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(player, part.Position)
			end
		end
		task.wait(0.2)
		Jobs.debugDropoff(player)
	end

	local client = services.JobService.debugBoard()
	local leaked = false
	for _, c in client do
		leaked = leaked or c.scam ~= nil or c.tells ~= nil or c.base ~= nil
	end
	check("the board never shows whether a job is a scam", not leaked)

	local upfront = Jobs.debugBoardWithTerms("upfront")
	if upfront then
		local id = upfront.syndicateId
		Jobs.debugSetDebt(player, id, 0)
		Jobs.debugAccept(player, upfront.id)
		local before = Economy.balance(player, "dirty")
		Jobs.debugLoad(player)
		check("upfront pay comes at the pickup", Economy.balance(player, "dirty") == before + upfront.payout, Economy.balance(player, "dirty") - before)
		Jobs.debugFail(player)
		check("losing upfront cargo leaves a debt", Jobs.debugDebt(player, id) == upfront.payout, Jobs.debugDebt(player, id))
		task.wait(3)
		local again = Jobs.debugBoardWithTerms("upfront", id)
		check("no upfront pay while in debt", again ~= nil and not Jobs.debugAccept(player, again.id))
		-- the next payout from that syndicate goes to the debt first
		local disclosed = Jobs.debugBoardWithTerms("disclosed", id)
		check("found a job to repay with", disclosed ~= nil)
		if disclosed then
			Jobs.debugSetDebt(player, id, 100)
			Jobs.debugAccept(player, disclosed.id)
			Jobs.debugSetScam(player, false)
			Jobs.debugLoad(player)
			before = Economy.balance(player, "dirty")
			deliver(disclosed)
			check("a payout clears the debt first", Jobs.debugDebt(player, id) == 0 and Economy.balance(player, "dirty") == before + disclosed.payout - 100, Economy.balance(player, "dirty") - before)
			task.wait(3)
		end
		Jobs.debugSetDebt(player, id, 0)
	end

	local job = Jobs.debugBoardWithTerms("disclosed")
	if job then
		Jobs.debugSetDebt(player, job.syndicateId, 0)
		Jobs.debugAccept(player, job.id)
		Jobs.debugSetScam(player, true)
		Jobs.debugLoad(player)
		local before = Economy.balance(player, "dirty")
		deliver(job)
		local paid = Economy.balance(player, "dirty") - before
		check("a scam pays less than promised", paid < job.payout, paid)
		check("but the job still counts as delivered", Jobs.debugActive(player) == nil)
		task.wait(3)
	end
end

-- Syndicates own the board's jobs, and reputation with them opens bigger ones.
local function syndicateTests(services, player)
	local Jobs, Rep = services.JobService, services.ReputationService
	Jobs.debugFail(player)
	local board = Jobs.debugBoard()
	local owned, scaled = true, true
	for _, c in board do
		local owner = Syndicates.forPickup(c.pickupName)
		owned = owned and owner ~= nil and owner.id == c.syndicateId and owner.name == c.syndicate
		local tier
		for _, t in Config.Jobs.Tiers do
			if t.Name == c.tier then
				tier = t
			end
		end
		-- (hot cargo draws more on top)
		local trait = RunRules.get(c.trait)
		local risk = if tier and owner then tier.Risk * owner.policePriority * (if trait then trait.RiskScale else 1) else 0
		scaled = scaled and owner ~= nil and tier ~= nil and math.abs(c.risk - risk) < 1e-6
	end
	local starters = 0
	for _, c in Jobs.debugFullBoard() do
		if (c.minReputation or 0) <= 0 then
			starters += 1
		end
	end
	check("the board keeps work for newcomers", starters >= Config.Jobs.MinStarterJobs, starters)
	check("every job belongs to its pickup's syndicate", owned)
	check("cargo risk follows the syndicate", scaled)

	-- start every syndicate at 0
	local saved = {}
	for _, syndicate in Syndicates.List do
		saved[syndicate.id] = Rep.get(player, syndicate.id)
		Rep.add(player, syndicate.id, -saved[syndicate.id])
	end
	local locked, open
	for _, c in board do
		if c.tier ~= "Routine" and not locked then
			locked = c
		elseif c.tier == "Routine" and not open then
			open = c
		end
	end
	if locked then
		local ok, err = Jobs.debugAccept(player, locked.id, true)
		check("a newcomer can't take a bigger job", not ok, err)
		check("the refusal names the syndicate", err and string.find(err, locked.syndicate, 1, true) ~= nil, err)
		Rep.add(player, locked.syndicateId, locked.minReputation)
		check("enough reputation opens it", Jobs.debugCanTake(player, locked))
		Rep.add(player, locked.syndicateId, -locked.minReputation)
	end
	check("routine jobs are open at 0 rep", open == nil or Jobs.debugCanTake(player, open))
	check("the phone hears the reputation", player:GetAttribute(`Rep_{Syndicates.List[1].id}`) == 0)

	-- a delivery earns reputation with that syndicate (an honest job on stated terms, owing
	-- nothing, so the accept can't be refused)
	local contract = Jobs.debugBoardWithTerms("disclosed")
	Jobs.debugSetDebt(player, contract.syndicateId, 0)
	check("took the job to deliver", Jobs.debugAccept(player, contract.id))
	Jobs.debugSetScam(player, false)
	Jobs.debugLoad(player)
	for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
		if part.Name == contract.dropoffName then
			teleport(player, part.Position)
		end
	end
	task.wait(0.2)
	Jobs.debugDropoff(player)
	check("a delivery earns reputation", Rep.get(player, contract.syndicateId) == Reputation.gainFor(contract.tier), Rep.get(player, contract.syndicateId))
	task.wait(3)

	-- losing the cargo costs reputation, scaled by how vengeful they are
	contract = Jobs.debugBoardWithTerms("disclosed")
	Jobs.debugSetDebt(player, contract.syndicateId, 0)
	local before = Rep.get(player, contract.syndicateId)
	Jobs.debugAccept(player, contract.id)
	Jobs.debugLoad(player)
	Jobs.debugFail(player)
	local syndicate = Syndicates.get(contract.syndicateId)
	check("losing the cargo costs reputation", Rep.get(player, contract.syndicateId) == Reputation.clamp(before + Reputation.lossFor(syndicate.vengefulness, "failed")), Rep.get(player, contract.syndicateId) - before)
	contract = Jobs.debugBoard()[1]
	before = Rep.get(player, contract.syndicateId)
	Jobs.debugAccept(player, contract.id)
	Jobs.debugFail(player)
	check("dropping a job before the pickup costs nothing", Rep.get(player, contract.syndicateId) == before)
	task.wait(3)

	for id, value in saved do
		Rep.add(player, id, value - Rep.get(player, id))
	end
end

-- Saves and money: every change goes through EconomyService, bad amounts are refused, and a
-- rejoin (a fresh session on the same save) keeps everything.
local function economyTests(services, player)
	local Data, Economy = services.PlayerDataService, services.EconomyService
	check("save is loaded", waitFor(10, function()
		return Data.get(player) ~= nil
	end))
	check("studio uses the in-memory store", Data.isMock())
	local data = Data.get(player)
	local startDirty, startClean = data.dirtyCash, data.cleanCash

	check("grant adds dirty cash", Economy.grant(player, "dirty", 250, "test") and Economy.balance(player, "dirty") == startDirty + 250)
	check("the HUD attribute follows", player:GetAttribute("DirtyCash") == startDirty + 250, player:GetAttribute("DirtyCash"))
	for _, bad in { 0, -50, 0 / 0, 1.5, math.huge } do
		check(`grant refuses {bad}`, not Economy.grant(player, "dirty", bad, "test"))
	end
	check("bad amounts change nothing", Economy.balance(player, "dirty") == startDirty + 250)
	check("can't spend more than you carry", not Economy.spend(player, "dirty", startDirty + 251, "test"))
	check("spending exactly what you have works", Economy.spend(player, "dirty", startDirty + 250, "test") and Economy.balance(player, "dirty") == 0)
	Economy.grant(player, "dirty", 400, "test")
	check("take stops at what's there", Economy.take(player, "dirty", 1000, "test") == 400 and Economy.balance(player, "dirty") == 0)
	Economy.grant(player, "dirty", 300, "test")
	check("convert moves dirty to clean", Economy.convert(player, "dirty", "clean", 300, "test")
		and Economy.balance(player, "dirty") == 0 and Economy.balance(player, "clean") == startClean + 300)
	check("convert refuses what you don't have", not Economy.convert(player, "dirty", "clean", 1, "test"))
	check("the clean attribute follows", player:GetAttribute("CleanCash") == startClean + 300, player:GetAttribute("CleanCash"))
	local ledger = Economy.ledger(player)
	local last = ledger[#ledger]
	check("the ledger records each change with its reason", last and last.reason == "test" and last.currency == "clean" and last.amount == 300, last and last.reason)

	-- rejoin: a new session on the same save keeps money and the rest of the profile
	Economy.grant(player, "dirty", 1234, "test")
	data = Data.get(player)
	data.inventory.TestItem = 2
	data.reputation.TestSyndicate = 15
	local reloaded = Data.debugReload(player)
	check("the save loads again after a rejoin", reloaded ~= nil and reloaded ~= data)
	if reloaded then
		check("dirty cash survives a rejoin", reloaded.dirtyCash == 1234, reloaded.dirtyCash)
		check("clean money survives a rejoin", reloaded.cleanCash == startClean + 300, reloaded.cleanCash)
		check("inventory and reputation survive a rejoin", reloaded.inventory.TestItem == 2 and reloaded.reputation.TestSyndicate == 15)
		check("the HUD is told after a rejoin", player:GetAttribute("DirtyCash") == 1234, player:GetAttribute("DirtyCash"))
		reloaded.inventory.TestItem = nil
		reloaded.reputation.TestSyndicate = nil
		reloaded.dirtyCash, reloaded.cleanCash = startDirty, startClean
		player:SetAttribute("DirtyCash", startDirty)
		player:SetAttribute("CleanCash", startClean)
	end
end

-- An arrest freezes the player for the animation, then lets them go.
local function arrestTests(services, player)
	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	local Economy = services.EconomyService
	local data = services.PlayerDataService.get(player)
	-- a plain bust: no case against them (that goes to interrogation)
	services.EvidenceService.debugClear(player)
	local dirty, clean = data.dirtyCash, data.cleanCash
	data.dirtyCash, data.cleanCash = 1000, 500
	services.PoliceService.bust(player)
	check("a bust fines a share of carried cash", Economy.balance(player, "dirty") == 1000 - math.floor(1000 * Config.Police.BustFinePercent), Economy.balance(player, "dirty"))
	check("a bust leaves the bank alone", Economy.balance(player, "clean") == 500)
	data = services.PlayerDataService.get(player)
	data.dirtyCash, data.cleanCash = dirty, clean
	player:SetAttribute("DirtyCash", dirty)
	player:SetAttribute("CleanCash", clean)
	check("an arrest holds the player still", humanoid.WalkSpeed == 0, humanoid.WalkSpeed)
	check("and lets them go afterwards", waitFor(4, function()
		return humanoid.WalkSpeed > 0
	end))
end

-- The investigation file's rules (pure): fading, bands, the cap on pieces, removal.
local function evidenceRuleTests()
	local E = Config.Evidence
	local function near(a, b)
		return math.abs(a - b) < 1e-6
	end
	check("evidence halves every half-life", near(Evidence.fade(40, E.OnlineHalfLife, E.OnlineHalfLife), 20))
	check("evidence doesn't fade in no time", Evidence.fade(40, 0, E.OnlineHalfLife) == 40)
	check("evidence fades more slowly offline", E.OfflineHalfLife > E.OnlineHalfLife
		and Evidence.fade(40, 3600, E.OfflineHalfLife) > Evidence.fade(40, 3600, E.OnlineHalfLife))
	local pieces = {
		{ kind = "a", strength = 10, createdAt = 1 },
		{ kind = "b", strength = 0.8, createdAt = 2 },
	}
	Evidence.fadeAll(pieces, E.OnlineHalfLife, E.OnlineHalfLife, E.DropBelow)
	check("fading forgets pieces that get too weak", #pieces == 1 and pieces[1].kind == "a" and near(pieces[1].strength, 5), #pieces)

	local B = E.Bands
	check("an empty file is quiet", Evidence.band(0, B) == "Quiet")
	check("bands climb with the file's strength", Evidence.band(B[2].Min, B) == "Noticed"
		and Evidence.band(B[3].Min + 1, B) == "Open case" and Evidence.band(B[4].Min, B) == "Warrant")
	check("just under a line stays below it", Evidence.band(B[4].Min - 0.01, B) == "Open case")
	local _, index = Evidence.band(500, B)
	check("the band comes with its index", index == #B)

	local file = {}
	for i = 1, E.MaxPieces do
		Evidence.insert(file, { kind = "x", strength = i, createdAt = i }, E.MaxPieces)
	end
	check("the file holds up to the cap", #file == E.MaxPieces)
	check("a strong piece pushes out the weakest", Evidence.insert(file, { kind = "big", strength = 99, createdAt = 100 }, E.MaxPieces)
		and #file == E.MaxPieces and Evidence.total(file) == (E.MaxPieces * (E.MaxPieces + 1)) / 2 - 1 + 99)
	check("a piece weaker than all of them doesn't make the cut", not Evidence.insert(file, { kind = "tiny", strength = 0.6, createdAt = 101 }, E.MaxPieces)
		and #file == E.MaxPieces)
	local removed = Evidence.remove(file, function(piece)
		return piece.kind == "big"
	end)
	check("removing pieces returns their strength", removed == 99 and #file == E.MaxPieces - 1, removed)
	check("cars are keyed by model and paint", Evidence.carKey("Sedan", 2) == "Sedan:2" and Evidence.carKey("Sedan", 2) ~= Evidence.carKey("Sedan", 3))

	-- what fake plates and a disguise take off
	check("fake plates halve evidence about the car", near(Evidence.cut(10, true, false, E.FakePlatesFactor, E.DisguiseFactor), 10 * E.FakePlatesFactor))
	check("a disguise cuts what's said about you", near(Evidence.cut(10, false, true, E.FakePlatesFactor, E.DisguiseFactor), 10 * E.DisguiseFactor))
	check("both together stack", near(Evidence.cut(10, true, true, E.FakePlatesFactor, E.DisguiseFactor), 10 * E.FakePlatesFactor * E.DisguiseFactor))
	check("nothing hidden, nothing cut", Evidence.cut(10, false, false, E.FakePlatesFactor, E.DisguiseFactor) == 10)

	local S = E.Strength
	check("a flagged deposit is evidence", near(Evidence.depositStrength(0, S), S.Deposit))
	check("bigger deposits are stronger evidence", Evidence.depositStrength(4000, S) > Evidence.depositStrength(3000, S))
	check("up to a limit", Evidence.depositStrength(1e7, S) == S.MaxDeposit)
	check("dishonest syndicates' people talk more", Evidence.informantChance(0.2, S) > Evidence.informantChance(0.9, S))
	check("everyone might talk, nobody always does", Evidence.informantChance(1, S) > 0 and Evidence.informantChance(0, S) < 1)

	-- habits: the same car, the same places
	local W = S.ReuseWindow
	local runs = {
		{ at = 1000, car = "Sedan:1", pickup = "A", dropoff = "B" },
		{ at = 1100, car = "Sedan:1", pickup = "A", dropoff = "C" },
		{ at = 1200, car = "Van:1", pickup = "D", dropoff = "E" },
	}
	local sameCar, samePlaces = Evidence.repeats(runs, { at = 1300, car = "Sedan:1", pickup = "A", dropoff = "B" }, W, 1300, S.MaxRepeats)
	check("the same car again is counted", sameCar == 2, sameCar)
	check("the same pickup and dropoff count twice", samePlaces == 3, samePlaces)
	sameCar, samePlaces = Evidence.repeats(runs, { at = 1300, car = "Sedan:2", pickup = "X", dropoff = "Y" }, W, 1300, S.MaxRepeats)
	check("a repainted car on a new route is clean", sameCar == 0 and samePlaces == 0)
	sameCar = Evidence.repeats(runs, { at = 1300 + W + 500, car = "Sedan:1", pickup = "X", dropoff = "Y" }, W, 1300 + W + 500, S.MaxRepeats)
	check("old runs are forgotten", sameCar == 0, sameCar)
	local many = {}
	for i = 1, 10 do
		table.insert(many, { at = i, car = "Sedan:1", pickup = "A", dropoff = "B" })
	end
	sameCar, samePlaces = Evidence.repeats(many, { at = 20, car = "Sedan:1", pickup = "A", dropoff = "B" }, W, 20, S.MaxRepeats)
	check("repeats are capped", sameCar == S.MaxRepeats and samePlaces == S.MaxRepeats * 2, `{sameCar} {samePlaces}`)
	Evidence.pruneRuns(runs, W, 1100 + W)
	check("pruning drops runs out of the window", #runs == 2, #runs)

	-- what a camera can see
	local eye = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1))
	local C = E.Cameras
	check("a camera sees what's ahead", Evidence.inView(eye, Vector3.new(0, 0, -50), C.Range, C.FieldOfView))
	check("but not behind it", not Evidence.inView(eye, Vector3.new(0, 0, 50), C.Range, C.FieldOfView))
	check("or out of range", not Evidence.inView(eye, Vector3.new(0, 0, -(C.Range + 5)), C.Range, C.FieldOfView))
	local edge = math.rad(C.FieldOfView / 2)
	check("its field of view has edges", Evidence.inView(eye, Vector3.new(math.sin(edge - 0.05), 0, -math.cos(edge - 0.05)) * 40, C.Range, C.FieldOfView)
		and not Evidence.inView(eye, Vector3.new(math.sin(edge + 0.05), 0, -math.cos(edge + 0.05)) * 40, C.Range, C.FieldOfView))
end

-- Old saves: deposits flagged before v0.3 go into the file when the save is migrated.
local function evidenceMigrationTests(services)
	local now = os.time()
	local data = {
		schema = 1,
		deposits = {
			{ at = now - 60, amount = 3000, flagged = true },
			{ at = now - 30, amount = 500, flagged = false },
			{ at = now - 4 * 3600 * 10, amount = 3000, flagged = true },
		},
		evidence = {},
		evidenceAt = 0,
		runs = {},
	}
	services.PlayerDataService.debugMigrate(data)
	check("migration moves flagged deposits into the file", #data.evidence == 1 and data.evidence[1].kind == "deposit", #data.evidence)
	check("faded for the time since", data.evidence[1] and data.evidence[1].strength < Evidence.depositStrength(3000, Config.Evidence.Strength))
	check("and the save is up to date", data.schema >= 2 and data.evidenceAt > 0)
end

-- The file on a live player: the band attribute, notifications, listeners, and fading across a
-- rejoin at the offline rate.
local function evidenceTests(services, player)
	local Ev, Data = services.EvidenceService, services.PlayerDataService
	check("the evidence file is ready", waitFor(10, function()
		return Data.get(player) ~= nil
	end))
	-- (the Ghost perk, if the tests' deliveries have earned it, makes evidence fade faster)
	local perks = Data.get(player).perks
	local ghost = perks.ghost
	perks.ghost = nil
	-- the band is only shown with a bent cop on the payroll
	services.InsiderService.debugHire(player, false)
	check("nobody sees their case on their own", player:GetAttribute("CaseBand") == nil)
	services.InsiderService.debugHire(player, true)
	Ev.debugClear(player)
	check("a clean file shows as quiet", player:GetAttribute("CaseBand") == "Quiet" and Ev.total(player) == 0, player:GetAttribute("CaseBand"))
	check("worthless evidence isn't added", not Ev.add(player, { kind = "test", strength = 0 }) and not Ev.add(player, { kind = "test", strength = 0 / 0 }))

	local changes = {}
	Ev.onBandChanged(function(p, band, index, previous)
		if p == player then
			table.insert(changes, { band, index, previous })
		end
	end)
	local bands = Config.Evidence.Bands
	check("evidence is added", Ev.add(player, { kind = "test", strength = bands[3].Min + 5, place = "Test spot" }))
	check("the phone shows an open case", player:GetAttribute("CaseBand") == "Open case", player:GetAttribute("CaseBand"))
	task.wait()
	check("listeners hear the band change", #changes >= 1 and changes[#changes][1] == "Open case" and changes[#changes][3] == 1, #changes)
	Ev.add(player, { kind = "test", strength = bands[4].Min - bands[3].Min + 10 })
	check("more evidence makes a warrant", Ev.band(player) == "Warrant" and player:GetAttribute("CaseBand") == "Warrant", Ev.total(player))
	local pieces = Ev.pieces(player)
	check("the file keeps what each piece points at", #pieces == 2 and pieces[1].createdAt > 0
		and (pieces[1].place == "Test spot" or pieces[2].place == "Test spot"))
	pieces[1].strength = 9999
	check("pieces() hands out a copy", Ev.total(player) < 9999)

	local before = Ev.total(player)
	Ev.debugFade(player, Config.Evidence.OnlineHalfLife)
	check("an online half-life halves the file", math.abs(Ev.total(player) - before / 2) < 0.01, Ev.total(player))
	check("and the band follows it down", Ev.band(player) == "Open case", Ev.band(player))

	-- an hour away: the save fades at the offline rate when it loads again
	local data = Data.get(player)
	local held = Ev.total(player)
	data.evidenceAt = os.time() - 3600
	local reloaded = Data.debugReload(player)
	check("the file survives a rejoin", reloaded ~= nil and #reloaded.evidence == 2, reloaded and #reloaded.evidence)
	local expected = Evidence.fade(held, 3600, Config.Evidence.OfflineHalfLife)
	check("time away fades it at the offline rate", math.abs(Ev.total(player) - expected) < held * 0.01, `{Ev.total(player)} vs {expected}`)
	check("the band is shown again after a rejoin", player:GetAttribute("CaseBand") == Ev.band(player))

	Ev.debugFade(player, Config.Evidence.OnlineHalfLife * 20)
	check("enough time forgets everything", Ev.total(player) == 0 and player:GetAttribute("CaseBand") == "Quiet", Ev.total(player))
	Ev.debugClear(player)
	Data.get(player).perks.ghost = ghost
end

-- The pieces of `kind` (or whose kind starts with it) in the player's file.
local function piecesOf(services, player, kind)
	local found = {}
	for _, piece in services.EvidenceService.pieces(player) do
		if piece.kind == kind or string.sub(piece.kind, 1, #kind + 1) == kind .. ":" then
			table.insert(found, piece)
		end
	end
	return found
end

local function close(a, b)
	return math.abs(a - b) < 0.01
end

-- Where evidence comes from: cars, runs, dropped cargo, witnesses, cameras, escapes.
local function evidenceSourceTests(services, player)
	local Ev, Vehicles, Jobs = services.EvidenceService, services.VehicleService, services.JobService
	local Witness, Cameras, Police, Heat = services.WitnessService, services.CameraService, services.PoliceService, services.HeatService
	local E, S = Config.Evidence, Config.Evidence.Strength
	local data = services.PlayerDataService.get(player)
	Ev.debugClear(player)
	Witness.debugReset(player)
	Cameras.debugReset(player)
	table.clear(data.runs)
	Heat.clear(player)
	player:SetAttribute("DisguiseUntil", nil)
	local spot = Vector3.new(80, 1.2, -400)
	teleport(player, spot)
	task.wait(0.3)

	-- what a sighting says
	local car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	check("a player car is keyed by model and paint", car:GetAttribute("CarKey") == "Sedan:2", car:GetAttribute("CarKey"))
	Ev.record(player, "test", 10, Ev.sight(player, car, false))
	local pieces = piecesOf(services, player, "test")
	check("evidence about a car points at it", #pieces == 1 and pieces[1].car == "Sedan:2" and close(pieces[1].strength, 10))
	car:SetAttribute("FakePlates", true)
	Ev.debugClear(player)
	Ev.record(player, "test", 10, Ev.sight(player, car, false))
	pieces = piecesOf(services, player, "test")
	check("fake plates halve it", #pieces == 1 and close(pieces[1].strength, 10 * E.FakePlatesFactor), pieces[1] and pieces[1].strength)
	Ev.debugClear(player)
	player:SetAttribute("DisguiseUntil", workspace:GetServerTimeNow() + 30)
	check("the disguise is noticed", Ev.isDisguised(player))
	Ev.record(player, "test", 10, Ev.sight(player, nil, true))
	pieces = piecesOf(services, player, "test")
	check("a disguise cuts a description of you", #pieces == 1 and close(pieces[1].strength, 10 * E.DisguiseFactor), pieces[1] and pieces[1].strength)
	player:SetAttribute("DisguiseUntil", nil)
	Ev.debugClear(player)

	-- habits
	car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	check("a first run is no pattern", Ev.noteRun(player, car, "Pier 4", "Gas Station", "t1") == 0)
	local added = Ev.noteRun(player, car, "Pier 4", "Gas Station", "t2")
	check("the same car and route again is", close(added, S.SameCar + S.SamePlace * 2), added)
	car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 3)
	added = Ev.noteRun(player, car, "Pier 4", "Old Airstrip", "t3")
	check("a repaint hides the car, not the pickup", close(added, S.SamePlace * 2), added)
	check("runs are kept in the save", #data.runs == 3, #data.runs)
	table.clear(data.runs)
	Ev.debugClear(player)

	-- cars left behind
	car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	Vehicles.debugAway(player, E.AbandonSeconds + 1)
	check("an unused car nearby isn't abandoned", #piecesOf(services, player, "car") == 0)
	Vehicles.markUsed(car, "job1")
	car:PivotTo(CFrame.new(spot + Vector3.new(E.AbandonDistance + 200, 40, 0)))
	car.PrimaryPart.Anchored = true
	Vehicles.debugAway(player, E.AbandonSeconds - 5)
	check("walking away takes a while", #piecesOf(services, player, "car") == 0)
	Vehicles.debugAway(player, E.AbandonSeconds + 1)
	pieces = piecesOf(services, player, "car")
	check("a used car left behind is evidence", #pieces == 1 and close(pieces[1].strength, S.AbandonedCar) and pieces[1].job == "job1" and pieces[1].car == "Sedan:2", #pieces)
	Vehicles.debugAway(player, E.AbandonSeconds + 1)
	check("only once per car", #piecesOf(services, player, "car") == 1)
	Ev.debugClear(player)
	car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2, true)
	check("replacing a clean car leaves nothing", #piecesOf(services, player, "car") == 0)
	car = Vehicles.getPlayerCar(player)
	car:SetAttribute("Damaged", true)
	car:SetAttribute("FakePlates", true)
	check("a damaged car is suspect", Vehicles.isSuspect(car))
	Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2, true)
	pieces = piecesOf(services, player, "car")
	check("a damaged car left behind is worse (plates still halve it)", #pieces == 1
		and close(pieces[1].strength, (S.AbandonedCar + S.DamagedCar) * E.FakePlatesFactor), pieces[1] and pieces[1].strength)
	Ev.debugClear(player)

	-- dropped cargo
	local contract = Jobs.debugBoardWithTerms("disclosed")
	local ok = contract and Jobs.debugAccept(player, contract.id)
	check("a job to drop cargo from", ok)
	if ok then
		Jobs.debugLoad(player)
		task.wait(0.2)
		local crate = Jobs.debugDrop(player, spot + Vector3.new(6, 0, 0))
		local active, hasCargo = Jobs.debugActive(player)
		check("going down drops the crate in the world", crate ~= nil and crate.Parent == workspace)
		check("the job waits for it", active ~= nil and not hasCargo and player:GetAttribute("HasCargo") == false)
		pieces = piecesOf(services, player, "cargo")
		check("the dropped crate is on file", #pieces == 1 and close(pieces[1].strength, S.DroppedCargo) and pieces[1].job == contract.id, #pieces)
		check("the contact won't hand over another", not Jobs.debugCanLoad(player))
		Jobs.debugRecover(player)
		active, hasCargo = Jobs.debugActive(player)
		check("picking it up carries on the job", active ~= nil and hasCargo and crate.Parent == nil)
		check("and takes it off the file", #piecesOf(services, player, "cargo") == 0)
		crate = Jobs.debugDrop(player, spot + Vector3.new(6, 0, 0))
		Jobs.debugFail(player)
		check("a lost job clears the crate away", crate ~= nil and crate.Parent == nil)
	end
	Ev.debugClear(player)
	Witness.debugReset(player)

	-- witnesses
	local root = rootOf(player)
	local witness = Instance.new("Model")
	witness.Name = "TestWitness"
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Anchored = true
	head.Size = Vector3.new(1, 1, 1)
	head.Position = root.Position + Vector3.new(0, 4, 12)
	head.Parent = witness
	witness.Parent = workspace
	game:GetService("CollectionService"):AddTag(witness, "Witness")
	local seen = Witness.saw(player, "test", root.Position, nil, witness)
	check("a witness sees it happen", seen >= 1 and Witness.debugPending(player) >= 1, seen)
	check("and reports it later, not at once", #piecesOf(services, player, "witness") == 0)
	Witness.debugFlush(player)
	pieces = piecesOf(services, player, "witness")
	check("the report goes on file", #pieces >= 1 and pieces[1].kind == "witness:test" and close(pieces[1].strength, S.Witness), #pieces)
	local reportedAt = Witness.debugLastReport(witness, player)
	task.wait(0.1)
	Witness.saw(player, "test", root.Position, nil, witness)
	check("the same witness doesn't report twice in a row", reportedAt ~= nil and Witness.debugLastReport(witness, player) == reportedAt)
	Witness.debugReset(player)
	Ev.debugClear(player)
	player:SetAttribute("DisguiseUntil", workspace:GetServerTimeNow() + 60)
	Witness.saw(player, "test", root.Position, nil, witness)
	Witness.debugFlush(player)
	pieces = piecesOf(services, player, "witness")
	check("a disguise cuts what witnesses say", #pieces >= 1 and close(pieces[1].strength, S.Witness * E.DisguiseFactor), pieces[1] and pieces[1].strength)
	player:SetAttribute("DisguiseUntil", nil)
	witness:Destroy()
	Witness.debugReset(player)
	Ev.debugClear(player)

	-- cameras
	local cameras = Cameras.debugCameras()
	local fixed, roaming = nil, 0
	for _, camera in cameras do
		if camera.roaming then
			roaming += 1
		elseif not fixed then
			fixed = camera
		end
	end
	check("the map has fixed cameras", fixed ~= nil and #cameras - roaming >= 6, #cameras - roaming)
	check("and roaming ones", roaming == E.Cameras.Roaming, roaming)
	if fixed then
		local source = `camera:{fixed.id}`
		local function sightings()
			local n = 0
			for _, piece in piecesOf(services, player, "camera") do
				n += if piece.source == source then 1 else 0
			end
			return n
		end
		root = rootOf(player)
		Cameras.debugAim(fixed.id, root.Position + Vector3.new(0, 14, 18), root.Position)
		Cameras.debugScan()
		check("a camera ignores someone minding their business", sightings() == 0)
		player:SetAttribute("HasCargo", true)
		Cameras.debugScan()
		check("but records someone carrying cargo", sightings() == 1)
		pieces = piecesOf(services, player, "camera")
		check("as a sighting of them, at its place", pieces[1] and close(pieces[1].strength, S.Camera) and pieces[1].place == fixed.place)
		Cameras.debugScan()
		check("once a minute at most", sightings() == 1)
		Cameras.debugReset(player)
		check("a camera can be shot out", Cameras.debugBreak(fixed.id))
		Cameras.debugScan()
		check("and records nothing while it's dark", sightings() == 1)
		Cameras.debugReset(player)
		Cameras.debugAim(fixed.id, root.Position + Vector3.new(0, 14, -18), root.Position + Vector3.new(0, 14, -60))
		Cameras.debugScan()
		check("it only sees where it's looking", sightings() == 1)
		player:SetAttribute("HasCargo", false)
		Cameras.debugReturn(fixed.id)
	end
	for _, camera in cameras do
		if camera.roaming then
			local before = camera.place
			local after = Cameras.debugRoam(camera.id)
			check("roaming cameras move to another mount", after ~= nil and after ~= before, `{before} -> {after}`)
			break
		end
	end
	Ev.debugClear(player)

	-- getting away
	car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	Police.escaped(player, car)
	pieces = piecesOf(services, player, "escape")
	check("an escape leaves a description of the car", #pieces == 1 and pieces[1].car == "Sedan:2" and close(pieces[1].strength, S.Escape))
	check("and the car counts as used", Vehicles.isSuspect(car))
	Ev.debugClear(player)
	Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
	Heat.clear(player)
	task.wait(0.1)
	check("losing the police is an escape", #piecesOf(services, player, "escape") == 1)
	Ev.debugClear(player)
	Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
	Police.bust(player)
	task.wait(0.1)
	check("a bust isn't", #piecesOf(services, player, "escape") == 0)
	Police.debugReset(player)
	task.wait(Config.Police.BustSeconds + 0.6)
	Ev.debugClear(player)
	Witness.debugReset(player)
	Cameras.debugReset(player)
end

-- Recognizing someone with a warrant (pure).
local function warrantRuleTests()
	local Warrant = require(ServerScriptService.Server.Police.Warrant)
	local E = Config.Evidence
	local cfg = {
		RecognizeSeconds = Config.Warrant.RecognizeSeconds,
		DecayPerSecond = Config.Warrant.DecayPerSecond,
		InCarFace = Config.Warrant.InCarFace,
		FakePlatesFactor = E.FakePlatesFactor,
		DisguiseFactor = E.DisguiseFactor,
	}
	check("a face on foot is recognized at a glance", Warrant.factor(true, false, false, false, cfg) == 1)
	check("a disguise makes it harder", Warrant.factor(true, true, false, false, cfg) == E.DisguiseFactor)
	check("a car on file gives you away", Warrant.factor(false, false, true, false, cfg) == 1)
	check("fake plates on it help", Warrant.factor(false, false, true, true, cfg) == E.FakePlatesFactor)
	check("an unknown car hides most of you", Warrant.factor(false, false, false, false, cfg) == cfg.InCarFace)
	check("an unknown car and a disguise hide more", Warrant.factor(false, true, false, false, cfg) < cfg.InCarFace)
	local value = 0
	for _ = 1, 10 do
		value = Warrant.step(value, 1, cfg.RecognizeSeconds / 10, cfg)
	end
	check("a clear look for long enough is recognition", math.abs(value - 1) < 1e-9, value)
	check("a passing glance isn't", Warrant.step(0, 1, cfg.RecognizeSeconds / 3, cfg) < 1)
	check("it fades with nobody looking", Warrant.step(0.5, 0, 1, cfg) < 0.5 and Warrant.step(0.1, 0, 10, cfg) == 0)
	check("bands are found by name", Warrant.bandIndex(E.Bands, Config.Warrant.Band) == #E.Bands and Warrant.bandIndex(E.Bands, "nope") == 0)
end

-- Warrants, live: patrols recognize a wanted face and move in; an arrest with an open case goes
-- to the case handler instead of a fine.
local function warrantTests(services, player)
	local Police, Heat, Ev, Economy = services.PoliceService, services.HeatService, services.EvidenceService, services.EconomyService
	Ev.debugClear(player)
	Heat.clear(player)
	Police.debugReset(player)
	player:SetAttribute("DisguiseUntil", nil)
	task.wait(0.3)

	-- stays beside a free patrol car for `seconds`, or until the player is wanted
	local function standBy(seconds)
		local cop
		for _, entry in Police.debugSnapshot() do
			if entry.state == "Patrolling" and not entry.disabled and entry.watch == nil then
				cop = entry
				break
			end
		end
		if not cop then
			return false
		end
		local deadline = os.clock() + seconds
		while os.clock() < deadline and not Heat.isWanted(player) do
			local cf = cop.car.PrimaryPart.CFrame
			teleport(player, cf.Position + cf.RightVector * 14)
			task.wait(0.25)
		end
		return true
	end

	check("a patrol to walk past", standBy(Config.Warrant.RecognizeSeconds + 1))
	check("no warrant, no arrest", not Heat.isWanted(player) and Police.debugRecognition(player) == 0)
	Ev.add(player, { kind = "test", strength = Config.Evidence.Bands[#Config.Evidence.Bands].Min + 20 })
	player:SetAttribute("DisguiseUntil", workspace:GetServerTimeNow() + 60)
	standBy(Config.Warrant.RecognizeSeconds + 0.5)
	local partly = Police.debugRecognition(player)
	check("a disguise slows recognition down", not Heat.isWanted(player) and partly > 0 and partly < 1, partly)
	player:SetAttribute("DisguiseUntil", nil)
	standBy(Config.Warrant.RecognizeSeconds * 2 + 2)
	check("with a warrant out, a patrol recognizes you and moves in", Heat.isWanted(player))
	local cop = snapshotFor(services, player)
	check("that patrol is after you", cop ~= nil and cop.target == player, cop and cop.state)
	Heat.clear(player)
	Police.debugReset(player)
	task.wait(0.3)

	-- the arrest: an open case goes to the handler, a weak one is fined as before
	local handled = {}
	Police.setCaseHandler(function(p, knockedOut)
		table.insert(handled, { p, knockedOut })
	end)
	local data = services.PlayerDataService.get(player)
	local dirty = data.dirtyCash
	data.dirtyCash = 1000
	Ev.debugClear(player)
	Ev.add(player, { kind = "test", strength = Config.Evidence.Bands[3].Min + 5 })
	Police.bust(player)
	check("an arrest with an open case goes to interrogation", #handled == 1 and handled[1][1] == player and handled[1][2] == false, #handled)
	check("not a fine", Economy.balance(player, "dirty") == 1000)
	Ev.debugClear(player)
	Police.bust(player)
	check("a weak case is just a fine", #handled == 1 and Economy.balance(player, "dirty") < 1000)
	task.wait(3)
	data.dirtyCash = dirty
	player:SetAttribute("DirtyCash", dirty)
	Heat.clear(player)
	Police.debugReset(player)
	Ev.debugClear(player)
end

-- The phone's settings: saved, and only valid choices.
local function settingsTests(services, player)
	local Settings = services.SettingsService
	local data = services.PlayerDataService.get(player)
	local saved = table.clone(data.phone)
	local PhoneStyles = require(ReplicatedStorage.Shared.PhoneStyles)
	check("a phone starts on the defaults", Settings.get(player).wallpaper >= 1 and Settings.get(player).case >= 1)
	check("a wallpaper can be picked", Settings.set(player, "wallpaper", #PhoneStyles.Wallpapers) and data.phone.wallpaper == #PhoneStyles.Wallpapers)
	check("a case can be picked", Settings.set(player, "case", 2) and data.phone.case == 2)
	check("the ringtone can be turned off", Settings.set(player, "ringtone", false) and data.phone.ringtone == false)
	for _, bad in { { "wallpaper", 0 }, { "wallpaper", 99 }, { "case", 1.5 }, { "ringtone", "no" }, { "volume", 3 }, { "case", 0 / 0 } } do
		check(`bad setting {bad[1]}={tostring(bad[2])} is refused`, not Settings.set(player, bad[1], bad[2]))
	end
	check("refused settings change nothing", data.phone.case == 2 and data.phone.ringtone == false)
	data.phone = saved

	-- the defaults, and older saves' choices after White and Black moved to the front
	local defaults = PhoneStyles.defaults()
	check("a new phone is white in a black case", PhoneStyles.Wallpapers[defaults.wallpaper].name == "White" and PhoneStyles.Cases[defaults.case].name == "Black")
	check("a white wallpaper takes dark text", PhoneStyles.isLight(PhoneStyles.Wallpapers[1]) and not PhoneStyles.isLight(PhoneStyles.Wallpapers[2]))
	local old = { wallpaper = 1, case = 1, ringtone = true }
	PhoneStyles.migrate(old)
	check("a phone left on the old defaults gets the new ones", old.wallpaper == 1 and old.case == 1)
	local chosen = { wallpaper = 3, case = 3, ringtone = false }
	PhoneStyles.migrate(chosen)
	check("a phone someone styled keeps its look", PhoneStyles.Wallpapers[chosen.wallpaper].name == "Moss" and PhoneStyles.Cases[chosen.case].name == "Red")
	local black = { wallpaper = 2, case = 2, ringtone = true }
	PhoneStyles.migrate(black)
	check("an old black case stays black", PhoneStyles.Cases[black.case].name == "Black" and PhoneStyles.Wallpapers[black.wallpaper].name == "Ink")
end

-- The testers' bankroll: paid into a live save once, topped up in Studio, never for anyone else.
local function bankrollTests(services)
	local Data = services.PlayerDataService
	local B = Config.Debug.TestBankroll
	local tester = B.UserIds[1]
	local function save()
		return { dirtyCash = 10, cleanCash = 20, bankrollGranted = false } :: any
	end
	local live = save()
	check("a tester's live save is paid the bankroll", Data.debugPayBankroll(live, tester, true) and live.dirtyCash == B.Amount and live.cleanCash == B.Amount and live.bankrollGranted)
	live.dirtyCash = 5
	check("only once: what they spend stays spent", not Data.debugPayBankroll(live, tester, true) and live.dirtyCash == 5)
	local other = save()
	check("nobody else is paid", not Data.debugPayBankroll(other, 1, true) and other.dirtyCash == 10)
	-- (the tests pause Studio top-ups while they run)
	check("Studio doesn't top up while the tests run", not Data.debugPayBankroll(save(), tester, false))
	Data.debugPauseBankroll(false)
	local studio = save()
	studio.bankrollGranted = true
	check("Studio tops up every time", Data.debugPayBankroll(studio, tester, false) and studio.dirtyCash == B.Amount)
	Data.debugPauseBankroll(true)
end

-- Pinehaven: on the road network, with its dealership, garage, vendor, pumps and police.
local function pinehavenTests(services)
	local CollectionService = game:GetService("CollectionService")
	local RoadGraph = require(ServerScriptService.Server.Navigation.RoadGraph)
	local count = 0
	local any
	for id, n in RoadGraph.nodes do
		if n.district == "Pinehaven" then
			count += 1
			any = n.position
		end
	end
	check("Pinehaven's streets are on the road graph", count >= 20, count)
	local route = any and RoadGraph.routeTime(Vector3.new(0, 0, -160), any, Config.Jobs.RouteSpeeds)
	check("you can drive there from downtown", route ~= nil and route < math.huge and route > 30, route)
	-- (v0.10 Joule Exotics has the other one, with its Shop attribute)
	local pinehavenCounters = 0
	for _, part in CollectionService:GetTagged(Config.Tags.Dealer) do
		pinehavenCounters += if part:GetAttribute("Shop") == nil then 1 else 0
	end
	check("it has a dealership counter", pinehavenCounters == 1, pinehavenCounters)
	check("and a back-lot garage, with another in Joule Junction", #CollectionService:GetTagged(Config.Tags.ChopShop) == 2)
	local vendor = false
	for _, spot in CollectionService:GetTagged(Config.Tags.Vendor) do
		vendor = vendor or spot.Name == "Pinehaven backstreet"
	end
	check("and a black-market vendor", vendor)
	local pumps = 0
	for _, pump in CollectionService:GetTagged(Config.Tags.FuelPump) do
		local offset = pump.Position - Vector3.new(-2740, 0, -40)
		pumps += if math.abs(offset.X) < 360 and math.abs(offset.Z) < 285 then 1 else 0
	end
	check("and fuel pumps", pumps >= 2, pumps)
	local map = workspace:FindFirstChild("Map")
	-- (v0.10 its jail moved to Ironhold, halfway to the city; Pinehaven keeps a sheriff's office)
	check("and a sheriff's office, its jail gone", map and map:FindFirstChild("PinehavenJail", true) == nil and map:FindFirstChild("PinehavenPolice", true) ~= nil)
	local jailParts = 0
	for _, tag in { Config.Tags.JailCell, Config.Tags.JailEscape, Config.Tags.JailOutside, Config.Tags.JailRelease } do
		local all = CollectionService:GetTagged(tag)
		local offset = #all == 1 and all[1].Position - Vector3.new(-1675, 0, 50)
		jailParts += if offset and Vector3.new(offset.X, 0, offset.Z).Magnitude < 450 then 1 else 0
	end
	check("Ironhold has the yard, drain, way out and release point, and only it", jailParts == 4, jailParts)
	-- v0.10 its own character: shop signs, the chapel, the diner, the street furniture
	local detail = map and map:FindFirstChild("PinehavenDetail")
	local signs, has = 0, {}
	for _, d in (if detail then detail:GetDescendants() else {}) do
		signs += if d.Name == "ShopSign" then 1 else 0
		has[d.Name] = true
	end
	-- (its own buildings carry their name on themselves; the graybox ones had a board put up)
	for _, d in (if map then map:GetDescendants() else {}) do
		local board = d:GetAttribute("Town") and d:FindFirstChild("Face")
		signs += if board and board:FindFirstChildWhichIsA("SurfaceGui") then 1 else 0
	end
	-- the finished rooms, and nothing in the map overlapping, lost or drawn where it shouldn't be
	local finished, lost, cubes = 0, 0, 0
	for _, d in map:GetDescendants() do
		finished += if d.Name == "Finish" and d.Parent and d.Parent:FindFirstChild("Ceiling") then 1 else 0
		lost += if d:IsA("BasePart") and d.Position.Y < -500 then 1 else 0
		cubes += if d:IsA("SpecialMesh") and d.MeshType == Enum.MeshType.FileMesh and d.MeshId == "" and d.Scale ~= Vector3.zero then 1 else 0
	end
	check("every hall in Joule Junction and the Heights is finished inside", finished == 24, finished)
	check("no part is lost under the world", lost == 0, lost)
	check("the camera's panes don't show", cubes == 0, cubes)
	-- (Roblox draws one that's in a square's stand-in as a gray block over the whole district. Which
	-- models have stand-ins can't be read while the game runs, but Optimize marks its squares)
	local blocks = 0
	for _, d in map:GetDescendants() do
		if d:IsA("SpecialMesh") and d.MeshId == "" and d.Scale == Vector3.zero then
			local model = d:FindFirstAncestorWhichIsA("Model")
			while model do
				blocks += if model:GetAttribute("Square") then 1 else 0
				model = model:FindFirstAncestorWhichIsA("Model")
			end
		end
	end
	check("nor in what's drawn far off", blocks == 0, blocks)
	local overlaps = require(script.Parent.FaceScan).scan(map)
	local first = overlaps[1]
	check("no two faces overlap anywhere in the map", #overlaps == 0, if first then `{#overlaps}: {first.a:GetFullName()} / {first.b.Name} at {first.at}` else 0)
	check("Pinehaven's shops have signs of their own", signs >= 15, signs)
	check("and it has its chapel, Pine Diner, benches, hydrants and power lines", (has.Tower or has.PineChapel) and (has.Diner or has.PineDiner) and (has.Bench or has.TownBench) and (has.Hydrant or has.TownHydrant) and (has.PowerPole or has.TownPowerPole) and has.Wire)
	-- v0.11 nobody waits, and nothing's hidden, in the middle of a road
	do
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Map.Roads }
		local onRoad = {}
		for _, tag in { Config.Tags.Vendor, Config.Tags.StashSpot, Config.Tags.HideoutDoor, Config.Tags.CarKiosk, Config.Tags.FuelPump } do
			for _, spot in game:GetService("CollectionService"):GetTagged(tag) do
				if spot:IsA("BasePart") and spot:IsDescendantOf(workspace.Map) and workspace:Raycast(Vector3.new(spot.Position.X, 20, spot.Position.Z), Vector3.new(0, -24, 0), params) then
					table.insert(onRoad, spot:GetFullName())
				end
			end
		end
		check("no vendor, stash, hideout, kiosk or pump is on a road", #onRoad == 0, table.concat(onRoad, ", "))
	end
	local releases = CollectionService:GetTagged(Config.Tags.PoliceRelease)
	check("busted players are let out at the Central Precinct", #releases == 1 and (releases[1].Position - Vector3.new(-1675, 0, 50)).Magnitude < 250, #releases)
	local Graph = require(ServerScriptService.Server.Navigation.RoadGraph)
	local fromCity = Graph.routeTime(Vector3.new(0, 0, -160), releases[1] and releases[1].Position or Vector3.zero, Config.Jobs.RouteSpeeds)
	local fromPinehaven = Graph.routeTime(Vector3.new(-2740, 0, -40), releases[1] and releases[1].Position or Vector3.zero, Config.Jobs.RouteSpeeds)
	check("Ironhold Road takes you there from the city and from Pinehaven", fromCity < 90 and fromPinehaven < 90, `{fromCity} {fromPinehaven}`)
	local labels = 0
	for _, value in (map and map:FindFirstChild("GpsAreas") or Instance.new("Folder")):GetChildren() do
		labels += if value:GetAttribute("Kind") == "label" then 1 else 0
	end
	check("the towns are named on the GPS", labels == 4, labels)
end

-- Buying in person at Pinehaven Motors and the garage, and the boost mod.
local function dealerAndBoostTests(services, player)
	local Dealer, Vehicles, Economy = services.DealershipService, services.VehicleService, services.EconomyService
	local CollectionService = game:GetService("CollectionService")
	local B = Config.Dealership.Boost
	local data = services.PlayerDataService.get(player)
	local saved = { dirty = data.dirtyCash, mods = data.mods, cars = data.cars }
	data.mods, data.cars = {}, {}
	data.dirtyCash = B.Price + 100
	Dealer.debugReset(player)
	local counter = CollectionService:GetTagged(Config.Tags.Dealer)[1]
	local garage = CollectionService:GetTagged(Config.Tags.ChopShop)[1]
	if counter and garage then
		teleport(player, Vector3.new(80, 1.2, -400))
		task.wait(0.2)
		check("you have to be at the dealership", not Dealer.isAt(player, Config.Tags.Dealer))
		teleport(player, counter.Position)
		task.wait(0.2)
		check("standing at its counter counts", Dealer.isAt(player, Config.Tags.Dealer) and not Dealer.isAt(player, Config.Tags.ChopShop))
		teleport(player, garage.Position)
		task.wait(0.2)
		check("and at the garage", Dealer.isAt(player, Config.Tags.ChopShop))
	end
	check("stock cars have no boost", not Dealer.hasMod(player, "Sedan", "boost"))
	check("no mods for cars you don't own", not Dealer.buyMod(player, "Van", "boost"))
	check("only real mods", not Dealer.buyMod(player, "Sedan", "rockets"))
	check("the boost is fitted for dirty cash", (Dealer.buyMod(player, "Sedan", "boost")) and Dealer.hasMod(player, "Sedan", "boost") and data.dirtyCash == 100)
	Dealer.debugReset(player)
	check("it comes off again, and goes back on for nothing", (Dealer.buyMod(player, "Sedan", "boost")) and not Dealer.hasMod(player, "Sedan", "boost"))
	Dealer.debugReset(player)
	check("(back on)", (Dealer.buyMod(player, "Sedan", "boost")) and Dealer.hasMod(player, "Sedan", "boost") and data.dirtyCash == 100)
	local view = Dealer.view(player)
	check("the garage shows what's fitted", view.cars[1].boost == true and view.boostPrice == B.Price)

	-- the boost at the wheel
	local spot = Vector3.new(80, 1.2, -400)
	teleport(player, spot)
	task.wait(0.2)
	local car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	check("a modded car comes with its boost", car:GetAttribute("Boost") == true)
	check("not from outside the car", not Vehicles.boost(player))
	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	local seat = car:FindFirstChild("DriverSeat")
	seat:Sit(humanoid)
	waitFor(2, function()
		return humanoid.SeatPart == seat
	end)
	Vehicles.debugSetFuel(car, 50)
	check("the driver can boost", Vehicles.boost(player))
	check("it burns fuel", math.abs(Vehicles.getFuel(car) - (50 - B.FuelPerUse)) < 0.01, Vehicles.getFuel(car))
	local untilTime = car:GetAttribute("BoostUntil")
	check("and lasts a few seconds", typeof(untilTime) == "number" and math.abs(untilTime - workspace:GetServerTimeNow() - B.Seconds) < 0.5)
	check("then needs a rest", not Vehicles.boost(player))
	humanoid.Sit = false
	task.wait(0.3)
	data.mods = {}
	local plain = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	check("an unmodded car has none", plain:GetAttribute("Boost") ~= true)
	data.dirtyCash, data.mods, data.cars = saved.dirty, saved.mods, saved.cars
	player:SetAttribute("DirtyCash", saved.dirty)
	Dealer.debugReset(player)
end

-- The interrogation's rules (pure).
local function interrogationRuleTests()
	local Interrogation = require(ServerScriptService.Server.Police.Interrogation)
	local I = Config.Interrogation
	local openAt = Config.Evidence.Bands[3].Min
	check("an open case gets the shortest sentence", Interrogation.sentence(openAt, openAt, I) == I.MinSeconds)
	check("a case at its worst gets the longest", Interrogation.sentence(I.MaxAt, openAt, I) == I.MaxSeconds and Interrogation.sentence(I.MaxAt * 3, openAt, I) == I.MaxSeconds)
	local mid = Interrogation.sentence((openAt + I.MaxAt) / 2, openAt, I)
	check("and in between in between", mid > I.MinSeconds and mid < I.MaxSeconds, mid)
	check("sentences run two to six minutes", I.MinSeconds == 120 and I.MaxSeconds == 360)
	check("confessing takes time off", Interrogation.scaled(mid, I.ConfessFactor, I) < mid)
	check("lying adds time, never past the maximum", Interrogation.scaled(mid, I.LieFactor, I) > mid and Interrogation.scaled(I.MaxSeconds, I.LieFactor, I) == I.MaxSeconds)
	check("silence beats a weak case", Interrogation.silent(I.SilentReleaseBelow - 1, I) == nil)
	check("not a strong one", Interrogation.silent(I.SilentReleaseBelow + 1, I) == I.MaxSeconds)

	local pieces = {
		{ kind = "camera", strength = 30, createdAt = 1, place = "Bank junction", car = "Sedan:1" },
		{ kind = "deposit", strength = 12, createdAt = 2 },
		{ kind = "witness:shooting", strength = 8, createdAt = 3 },
	}
	local real = {}
	for _, piece in pieces do
		real[require(ServerScriptService.Server.Police.Evidence).describe(piece)] = true
	end
	local claims = Interrogation.claims(pieces, Random.new(3), I)
	local reals, bluffs, honest = 0, 0, true
	for _, claim in claims do
		if claim.real then
			reals += 1
			honest = honest and real[claim.text] == true
		else
			bluffs += 1
			honest = honest and real[claim.text] == nil
		end
	end
	check("playing dumb faces a handful of claims", #claims == I.Claims, #claims)
	check("some real and some bluffs", reals >= 1 and bluffs >= 1, `{reals} real {bluffs} bluffs`)
	check("real claims are from the file, bluffs aren't", honest)
	local S = Interrogation.score
	local p, lied = S({ text = "", real = true }, "deny")
	check("denying something real is a lie", lied and p == 0)
	p, lied = S({ text = "", real = false }, "deny")
	check("calling a bluff earns credit", not lied and p == 1)
	check("owning up to a bluff costs", (S({ text = "", real = false }, "explain")) == -1)
	check("explaining something real is neither", (S({ text = "", real = true }, "explain")) == 0)
	local W = Interrogation.walkChance
	check("bluffs called help you walk", W(2, 80, openAt, 0, I) > W(0, 80, openAt, 0, I))
	check("a record hurts", W(1, 80, openAt, 2, I) < W(1, 80, openAt, 0, I))
	check("so does more evidence", W(1, 150, openAt, 0, I) < W(1, 70, openAt, 0, I))
	check("the odds stay in bounds", W(99, 0, openAt, 0, I) == I.WalkMax and W(-9, 999, openAt, 9, I) == I.WalkMin)
end

-- Interrogation, live: busted with an open case, the player is questioned, and each choice ends
-- the way it should.
local function interrogationTests(services, player)
	local Interrogator, Police, Ev, Rep = services.InterrogationService, services.PoliceService, services.EvidenceService, services.ReputationService
	local I = Config.Interrogation
	local Interrogation = require(ServerScriptService.Server.Police.Interrogation)
	local openAt = Config.Evidence.Bands[3].Min
	local data = services.PlayerDataService.get(player)
	local saved = { dirty = data.dirtyCash, sentence = data.sentence, convictions = data.convictions, debt = data.debts.saltline, rep = data.reputation.saltline }
	local root = rootOf(player)

	local function bustWith(strength)
		Ev.debugClear(player)
		Ev.add(player, { kind = "test", strength = strength })
		data.dirtyCash = 1000
		Police.bust(player)
		task.wait(0.2)
		return Interrogator.debugSession(player)
	end
	local function close()
		Interrogator.act(player, "done", "")
		Interrogator.debugEnd(player)
		-- a sentence would be served in the jail: not in these tests
		services.JailService.debugReset(player)
		task.wait(0.2)
	end

	-- staying silent on a weak case
	local session = bustWith(I.SilentReleaseBelow - 10)
	check("an open case goes to the interview room", session ~= nil and session.stage == "choose")
	check("the player is taken there", root.Position.Y < -50, root.Position.Y)
	check("and held still", root.Anchored == true)
	check("no fine for a case like this", data.dirtyCash == 1000)
	local view = Interrogator.act(player, "choose", "silent")
	check("silence beats a weak case", view and view.stage == "outcome" and view.outcome.released)
	close()
	check("then they're let out at the station", Interrogator.debugSession(player) == nil and root.Position.Y > -20 and root.Anchored == false)
	check("with the file halved", math.abs(Ev.total(player) - (I.SilentReleaseBelow - 10) / 2) < 0.5, Ev.total(player))
	check("and nobody reporting the player as missing", data.sentence == saved.sentence)

	-- confessing
	session = bustWith(100)
	Interrogator.debugSetSyndicate(player, "saltline")
	local repBefore = Rep.get(player, "saltline")
	local debtBefore = data.debts.saltline or 0
	local bountyBefore = data.grudges.saltline and data.grudges.saltline.bounty or 0
	view = Interrogator.act(player, "choose", "confess")
	local expected = Interrogation.scaled(Interrogation.sentence(100, openAt, I), I.ConfessFactor, I)
	check("a confession earns a lighter sentence", view and view.outcome and view.outcome.seconds == expected and not view.outcome.released, view and view.outcome and view.outcome.seconds)
	check("the syndicate hears of it", Rep.get(player, "saltline") < repBefore or repBefore + I.ConfessRepLoss < -50)
	check("and puts a bounty on the snitch", data.grudges.saltline and data.grudges.saltline.bounty >= bountyBefore + Config.Retaliation.ConfessBounty
		and view.outcome.bounty == data.grudges.saltline.bounty, data.grudges.saltline and data.grudges.saltline.bounty)
	check("not a debt any more", (data.debts.saltline or 0) == debtBefore)
	-- (the bounty would send hunters and block saltline jobs for the rest of the tests)
	data.grudges.saltline = nil
	check("the sentence is on record", data.sentence == saved.sentence + expected and data.convictions == saved.convictions + 1)
	check("and the case is closed", Ev.total(player) == 0)
	close()
	check("the player leaves the room", Interrogator.debugSession(player) == nil and root.Anchored == false)

	-- staying silent on a strong case
	bustWith(I.SilentReleaseBelow + 40)
	Interrogator.debugSetSyndicate(player, "saltline")
	repBefore = Rep.get(player, "saltline")
	view = Interrogator.act(player, "choose", "silent")
	check("silence on a strong case is the maximum", view and view.outcome and view.outcome.seconds == I.MaxSeconds)
	check("but the syndicate respects it", Rep.get(player, "saltline") > repBefore or repBefore >= 100)
	close()

	-- playing dumb: calling a bluff and owning the truth, then a lucky roll
	bustWith(100)
	view = Interrogator.act(player, "choose", "dumb")
	check("playing dumb starts the claims", view and view.stage == "claim" and view.claim and view.claim.index == 1)
	Interrogator.debugSetClaims(player, { { text = "a bluff", real = false }, { text = "the truth", real = true } })
	Interrogator.act(player, "answer", "deny")
	view = Interrogator.act(player, "answer", "explain", 0)
	check("a good story and some luck walks free", view and view.outcome and view.outcome.released)
	close()
	-- and a lie
	bustWith(100)
	Interrogator.act(player, "choose", "dumb")
	Interrogator.debugSetClaims(player, { { text = "the truth", real = true }, { text = "a bluff", real = false } })
	view = Interrogator.act(player, "answer", "deny")
	local lieSentence = Interrogation.scaled(Interrogation.sentence(100, openAt, I), I.LieFactor, I)
	check("lying about the truth fails at once", view and view.outcome and view.outcome.seconds == lieSentence, view and view.outcome and view.outcome.seconds)
	close()
	check("no wrong buttons", Interrogator.act(player, "choose", "dance") == nil)

	data.dirtyCash, data.sentence, data.convictions = saved.dirty, saved.sentence, saved.convictions
	data.debts.saltline, data.reputation.saltline = saved.debt, saved.rep
	player:SetAttribute("DirtyCash", saved.dirty)
	player:SetAttribute("Rep_saltline", saved.rep or 0)
	Ev.debugClear(player)
	services.HeatService.clear(player)
	Police.debugReset(player)
end

-- The jail's rules (pure).
local function jailRuleTests()
	local Jail = require(ServerScriptService.Server.Police.Jail)
	local J = Config.Jail
	check("a recapture doubles the time owed", Jail.recapture(200, J) == 400)
	check("never less than the minimum", Jail.recapture(10, J) == J.RecaptureMinSeconds)
	check("nor more than the maximum", Jail.recapture(J.RecaptureMaxSeconds, J) == J.RecaptureMaxSeconds)
	check("nobody calls a stranger", Jail.offer({ saltline = J.BreakoutRep - 1 }, 200, J) == nil)
	check("or once the time is served", Jail.offer({ saltline = 90 }, 0, J) == nil)
	local offer = Jail.offer({ saltline = J.BreakoutRep + 5, harbor = J.BreakoutRep + 20 }, 300, J)
	check("the syndicate that thinks best of them calls", offer and offer.syndicate == "harbor")
	check("asking more for more time", offer and offer.fee == math.max(J.BreakoutMinFee, 300 * J.BreakoutFeePerSecond), offer and offer.fee)
	check("and more again as a debt", offer and offer.debt > offer.fee)
	local short = Jail.offer({ saltline = 90 }, 5, J)
	check("never less than the minimum fee", short and short.fee == J.BreakoutMinFee)
	local a, b = Jail.offer({ b = 50, a = 50 }, 100, J), Jail.offer({ a = 50, b = 50 }, 100, J)
	check("the same standing always gets the same call", a and b and a.syndicate == "a" and b.syndicate == "a")
	check("the clock reads minutes and seconds", Jail.clock(185) == "3:05" and Jail.clock(-4) == "0:00")
end

-- v0.3 balance (pure, expected values rather than dice, so it never flakes). The questions:
-- how fast does a file build up, careless and careful; which interview choice pays when; and
-- do the ways out of trouble (breakout, escape, the insider) cost about what a job pays?
local function v03BalanceTests()
	local Evidence = require(ServerScriptService.Server.Police.Evidence)
	local Interrogation = require(ServerScriptService.Server.Police.Interrogation)
	local Jail = require(ServerScriptService.Server.Police.Jail)
	local E, S = Config.Evidence, Config.Evidence.Strength
	local I, J = Config.Interrogation, Config.Jail
	local openAt, warrantAt = E.Bands[3].Min, E.Bands[4].Min

	-- An hour of steady work: a job every four minutes. Each job, half the time a camera sees
	-- the car and three times in ten a witness sees the player; driving a car used on a job in
	-- the last ReuseWindow adds SameCar per earlier run. `cars`: how many cars they rotate.
	-- Returns the file's strength after each job.
	local function session(cars: number, plates: boolean, disguise: boolean): { number }
		local cycle, jobs = 240, 15
		local plateCut = if plates then E.FakePlatesFactor else 1
		local faceCut = if disguise then E.DisguiseFactor else 1
		local file, runs, after = 0, {}, {}
		for job = 1, jobs do
			local now = job * cycle
			file = Evidence.fade(file, cycle, E.OnlineHalfLife)
			local car = job % cars
			local repeats = 0
			for _, run in runs do
				repeats += if run.car == car and now - run.at <= S.ReuseWindow then 1 else 0
			end
			table.insert(runs, { car = car, at = now })
			file += math.min(repeats, S.MaxRepeats) * S.SameCar * plateCut + 0.5 * S.Camera * plateCut + 0.3 * S.Witness * faceCut
			table.insert(after, file)
		end
		return after
	end
	local function firstJobOver(after: { number }, line: number): number
		for job, file in after do
			if file >= line then
				return job
			end
		end
		return math.huge
	end
	local careless = session(1, false, false)
	local careful = session(3, true, true)
	check("one car and no precautions: an open case, but not before the fifth job", firstJobOver(careless, openAt) >= 5 and firstJobOver(careless, openAt) <= 8, firstJobOver(careless, openAt))
	check("and close to a warrant by the end of an hour", careless[#careless] >= warrantAt * 0.85, careless[#careless])
	check("three cars, fake plates and a disguise: an hour without an open case", careful[#careful] < openAt, careful[#careful])
	check("one slip (a chase got away from and a dropped crate) isn't a case on its own", S.Escape + S.DroppedCargo < openAt)
	check("a night away takes a warrant down below an open case", Evidence.fade(warrantAt * 1.5, 8 * 3600, E.OfflineHalfLife) < openAt)
	check("lying low online for twenty minutes halves the file", math.abs(Evidence.fade(80, 20 * 60, E.OnlineHalfLife) - 40) < 0.01)

	-- the interview: expected seconds inside for each choice. A sharp player playing dumb
	-- calls every bluff (half the claims) and owns up to the real ones.
	local function dumbTime(strength: number, convictions: number): number
		local points = I.Claims - math.floor(I.Claims / 2)
		local walk = Interrogation.walkChance(points, strength, openAt, convictions, I)
		return (1 - walk) * Interrogation.scaled(Interrogation.sentence(strength, openAt, I), I.DumbFactor, I)
	end
	local function confessTime(strength: number): number
		return Interrogation.scaled(Interrogation.sentence(strength, openAt, I), I.ConfessFactor, I)
	end
	local weak, strong = I.SilentReleaseBelow - 10, I.MaxAt
	check("a weak case: silence walks, every time", Interrogation.silent(weak, I) == nil and confessTime(weak) > 0)
	check("a first offense: playing it sharp beats confessing", dumbTime(openAt + 10, 0) < confessTime(openAt + 10), `{dumbTime(openAt + 10, 0)} vs {confessTime(openAt + 10)}`)
	check("a strong case and a record: confessing beats playing dumb", confessTime(strong) < dumbTime(strong, 3), `{confessTime(strong)} vs {dumbTime(strong, 3)}`)
	check("silence on a strong case is the longest stay", (Interrogation.silent(strong, I) :: number) >= confessTime(strong) and (Interrogation.silent(strong, I) :: number) >= dumbTime(strong, 3))
	check("a confession's bounty is about a Standard job's pay", Config.Retaliation.ConfessBounty >= Config.Jobs.Tiers[2].Payout[1] and Config.Retaliation.ConfessBounty <= Config.Jobs.Tiers[2].Payout[2])

	-- the ways out, against what jobs pay
	local function average(tier: number): number
		local pay = Config.Jobs.Tiers[tier].Payout
		return (pay[1] + pay[2]) / 2
	end
	local longest = Jail.offer({ x = J.BreakoutRep }, I.MaxSeconds, J)
	check("breaking out of the longest sentence costs one and a half to three high-value jobs", longest ~= nil and longest.fee >= 1.5 * average(3) and longest.fee <= 3 * average(3), longest and longest.fee)
	local shortest = Jail.offer({ x = J.BreakoutRep }, I.MinSeconds, J)
	check("the shortest costs between a Standard and a high-value job", shortest ~= nil and shortest.fee >= average(2) and shortest.fee <= average(3), shortest and shortest.fee)
	-- a job takes about four minutes start to finish, so this is pay per second of work
	check("buying time out costs more than working through it would earn", J.BreakoutFeePerSecond > average(3) / 240)
	check("a recapture can't go past twice the longest sentence", J.RecaptureMaxSeconds == 2 * I.MaxSeconds)
	check("a jailbreak is a warrant on its own", J.EscapeEvidence >= warrantAt)
	check("but not by the time the search is called off", Evidence.fade(J.EscapeEvidence, J.EscapeClearSeconds, E.OnlineHalfLife) < warrantAt)
	check("most escapes get past the tower", J.EscapeCaughtChance < 0.5)
	local function killPrice(strength: number): number
		return math.floor((Config.Insider.KillBase + Config.Insider.KillPerStrength * strength) / 10 + 0.5) * 10
	end
	check("the insider makes a camera lead go away for about a Routine job", killPrice(S.Camera) >= Config.Jobs.Tiers[1].Payout[1] and killPrice(S.Camera) <= average(2), killPrice(S.Camera))
	check("and the strongest lead for less than a high-value job pays", killPrice(S.DroppedCargo) < average(3), killPrice(S.DroppedCargo))
end

-- Ironhold's yard, live: shots thrown by the server drop in or miss as they should, sets of reps
-- count, both take time off a sentence up to its share, and it all stops when they're let out.
local function yardTests(services, player)
	local Yard, Jail = services.YardService, services.JailService
	local Y = Config.Yard
	local Rules = require(game:GetService("ReplicatedStorage").Shared.YardRules)
	local CollectionService = game:GetService("CollectionService")
	local data = services.PlayerDataService.get(player)
	local rims, spots = CollectionService:GetTagged(Config.Tags.YardRim), CollectionService:GetTagged(Config.Tags.YardSpot)
	local kinds = {}
	for _, spot in spots do
		local kind = spot:GetAttribute("Kind")
		kinds[kind] = kinds[kind] or spot
	end
	check("the yard has two hoops, two balls and a scoreboard", #rims == 2 and #Yard.debugBalls() == 2 and #CollectionService:GetTagged(Config.Tags.YardBoard) == 1)
	check("and benches, bars and heavy bags", #spots == 7 and kinds.bench ~= nil and kinds.bars ~= nil and kinds.bag ~= nil, #spots)
	check("a good release is good from anywhere", Rules.miss(Y.Sweet, 5, Y) == 0 and Rules.miss(Y.Sweet, 80, Y) == 0)
	check("further out is harder", Rules.tolerance(60, Y) < Rules.tolerance(8, Y))
	check("a weak one falls short, a strong one long", Rules.miss(0.2, 20, Y) < -Y.RimRadius and Rules.miss(1, 20, Y) > Y.RimRadius)

	Jail.debugReset(player)
	data.sentence = 200
	Jail.jail(player)
	task.wait(0.3)
	local already = Yard.debugPoints(player)
	local function sees(): number
		return Yard.debugPoints(player) - already
	end
	-- stands `distance` out from a rim, toward the other one, and lets go at `power`
	local function shoot(distance: number, power: number)
		local rim, other = rims[1].Position, rims[2].Position
		local out = ((other - rim) * Vector3.new(1, 0, 1)).Unit
		local at = rim + out * distance
		player.Character:PivotTo(CFrame.lookAt(Vector3.new(at.X, 3.6, at.Z), Vector3.new(rim.X, 3.6, rim.Z)))
		task.wait(0.2)
		Yard.drop(player) -- (walking onto a ball picks it up)
		local ball = Yard.debugBalls()[1]
		check("a ball's picked up", Yard.pickUp(player, ball) and ball.holder == player)
		check("one at a time", not Yard.pickUp(player, Yard.debugBalls()[2]))
		Yard.shoot(player, power, -out)
		check("and it leaves their hands", ball.holder == nil and ball.part:FindFirstChild("Hold") == nil)
		local from = os.clock()
		while ball.shot and os.clock() - from < 4.5 do
			task.wait()
		end
		task.wait(1)
	end
	local before = data.sentence
	shoot(10, Y.Sweet)
	check("a good shot close in is two points", sees() == 2, sees())
	check("and time off", before - data.sentence >= Y.BasketSeconds, before - data.sentence)
	shoot(32, Y.Sweet)
	check("from further out it's three", sees() == 5, sees())
	shoot(16, 0.35)
	check("a weak one misses", sees() == 5, sees())
	shoot(16, 1)
	check("and so does one thrown too hard", sees() == 5, sees())

	for _, kind in { "bench", "bars", "bag" } do
		local plan, spot = (Y.Work :: any)[kind], kinds[kind]
		before = data.sentence
		check(`{kind}: they get on`, Yard.start(player, spot) and Yard.debugWork(player) ~= nil)
		check(`{kind}: held in place there`, rootOf(player).Anchored and (rootOf(player).Position - spot.Position).Magnitude < 12)
		Yard.rep(player, true)
		check(`{kind}: no two reps at once`, not Yard.rep(player, true) and Yard.debugWork(player).reps == 1)
		task.wait(plan.Beat * 0.45)
		Yard.rep(player, false)
		check(`{kind}: a mistimed one costs one`, Yard.debugWork(player).reps == 0)
		for _ = 1, plan.Reps do
			task.wait(plan.Beat * 0.45)
			Yard.rep(player, true)
		end
		task.wait(0.8)
		check(`{kind}: the set's done and they're up`, Yard.debugWork(player) == nil and not rootOf(player).Anchored)
		check(`{kind}: with time off for it`, before - data.sentence >= plan.Seconds, before - data.sentence)
	end
	local most, total = math.floor(200 * Config.Jail.GoodBehaviorShare), 0
	for _ = 1, 40 do
		total += Jail.goodBehavior(player, 10)
	end
	check("time off runs out", Jail.goodBehavior(player, 10) == 0 and total < most, total)

	Yard.start(player, kinds.bars)
	Jail.debugReset(player)
	task.wait(0.2)
	check("let out in the middle of a set, they're free of it", Yard.debugWork(player) == nil and not rootOf(player).Anchored)
	data.sentence = 0
	Yard.pickUp(player, Yard.debugBalls()[1])
	check("outside a sentence there's no time to take off", Jail.goodBehavior(player, 10) == 0)
	Yard.drop(player)
	check("a dropped ball's free", Yard.debugBalls()[1].holder == nil)
end

-- The jail, live: a sentence from the interview room is served in Ironhold's yard; nothing
-- works from a cell; the drain and a syndicate's call get the player out early; an escapee
-- caught again is back in with double the time.
local function jailTests(services, player)
	local Jail, Interrogator, Police, Ev = services.JailService, services.InterrogationService, services.PoliceService, services.EvidenceService
	local J = Config.Jail
	local CollectionService = game:GetService("CollectionService")
	local data = services.PlayerDataService.get(player)
	local saved = {
		dirty = data.dirtyCash,
		clean = data.cleanCash,
		convictions = data.convictions,
		reputation = table.clone(data.reputation),
		debts = table.clone(data.debts),
	}
	local root = rootOf(player)
	local function near(tag: string): boolean
		local point = CollectionService:GetTagged(tag)[1]
		return point ~= nil and (root.Position - point.Position).Magnitude < 10
	end
	local function inYard(): boolean
		local cell = CollectionService:GetTagged(Config.Tags.JailCell)[1]
		if not cell then
			return false
		end
		local l = cell.CFrame:PointToObjectSpace(root.Position)
		return math.abs(l.X) <= cell.Size.X / 2 and math.abs(l.Z) <= cell.Size.Z / 2
	end
	local function standing(rep: number)
		for id in data.reputation do
			data.reputation[id] = 0
		end
		data.reputation.saltline = rep
	end
	Jail.debugReset(player)
	standing(0)

	-- sentenced in the interview room
	Ev.debugClear(player)
	Ev.add(player, { kind = "test", strength = Config.Interrogation.SilentReleaseBelow + 40 })
	data.dirtyCash = 700
	player:SetAttribute("DirtyCash", 700)
	Police.bust(player)
	task.wait(0.2)
	Interrogator.act(player, "choose", "silent")
	Interrogator.act(player, "done", "")
	task.wait(0.2)
	check("a sentence is served in the jail", Jail.isJailed(player) and player:GetAttribute("Jailed") == true)
	check("in the yard at Ironhold", inYard(), root.Position)
	check("with the time to serve on screen", player:GetAttribute("JailSeconds") == data.sentence and data.sentence > 0)
	check("and the cash they carried confiscated", data.dirtyCash == 0, data.dirtyCash)

	-- nothing works from a cell
	data.cleanCash = 5000
	data.dirtyCash = 5000
	check("no contracts", (select(2, services.JobService.debugAccept(player))) == "Not from a jail cell")
	check("no banking", (select(2, services.BankService.deposit(player, 1000))) == "Not from a jail cell")
	check("no black market", (select(2, services.MarketService.buy(player, "burner", 1))) == "Not from a jail cell")
	check("no inside man", (select(2, services.InsiderService.hire(player))) == "Not from a jail cell")
	check("no dealer", (select(2, services.DealershipService.buyCar(player, "Van"))) == "Not from a jail cell")
	data.dirtyCash = 0

	-- the clock runs, and the walls hold
	local before = data.sentence
	Jail.debugTick()
	check("the clock counts down", data.sentence < before and data.sentence >= before - 3, `{before} -> {data.sentence}`)
	player.Character:PivotTo(CollectionService:GetTagged(Config.Tags.JailRelease)[1].CFrame + Vector3.new(0, 3, 0))
	Jail.debugTick()
	check("a player outside the walls is put back", inYard(), root.Position)

	-- the drain: caught by the tower
	before = data.sentence
	local out, why = Jail.escape(player, 0)
	check("the tower can catch an escape", not out and why == "caught" and Jail.isJailed(player))
	check("and that costs time", data.sentence >= before + J.EscapeCaughtPenalty - 2, data.sentence - before)

	-- nobody calls a stranger
	Jail.debugCall(player)
	check("a syndicate that doesn't know them doesn't call", Jail.debugOffer(player) == nil)

	-- a syndicate breaks them out for a fee
	standing(J.BreakoutRep + 10)
	Jail.debugCall(player)
	local offer = Jail.debugOffer(player)
	check("a syndicate that rates them calls with an offer", offer ~= nil and offer.syndicate == "saltline")
	data.cleanCash = 0
	check("the fee comes from the bank", (select(2, Jail.breakout(player, "fee"))) == "Not enough in the bank" and Jail.isJailed(player))
	data.cleanCash = (offer and offer.fee or 0) + 100
	check("paid, they're out", Jail.breakout(player, "fee") == true and not Jail.isJailed(player))
	check("the money's gone", data.cleanCash == 100, data.cleanCash)
	check("out the back", near(Config.Tags.JailOutside))
	check("with nothing owed and nobody looking", data.sentence == 0 and data.escaped == 0 and player:GetAttribute("Jailed") == nil and player:GetAttribute("Escaped") == nil)

	-- or as a debt
	data.sentence = 200
	Jail.jail(player)
	check("back inside", Jail.isJailed(player) and inYard())
	Jail.debugCall(player)
	offer = Jail.debugOffer(player)
	local debtBefore = data.debts.saltline or 0
	check("owed instead", Jail.breakout(player, "debt") == true and offer ~= nil and data.debts.saltline == debtBefore + offer.debt)
	check("and out", not Jail.isJailed(player) and data.sentence == 0)

	-- turning it down
	data.sentence = 200
	Jail.jail(player)
	Jail.debugCall(player)
	check("hanging up keeps them inside", Jail.breakout(player, "decline") == true and Jail.debugOffer(player) == nil and Jail.isJailed(player))

	-- out through the drain
	Ev.debugClear(player)
	data.sentence = 200
	out = Jail.escape(player, 0.99)
	check("the drain gets them out", out and not Jail.isJailed(player))
	check("behind the wall", near(Config.Tags.JailOutside))
	check("wanted", services.HeatService.isWanted(player))
	check("with a jailbreak on file", Ev.total(player) >= J.EscapeEvidence - 1, Ev.total(player))
	check("still owing the time", data.sentence == 200 and data.escaped == J.EscapeClearSeconds and player:GetAttribute("Escaped") ~= nil)

	-- caught again
	Police.bust(player)
	task.wait(0.2)
	check("an escapee caught again goes straight back to jail", Jail.isJailed(player) and Interrogator.debugSession(player) == nil)
	check("with the time doubled", data.sentence >= 400 - 2 and data.sentence <= 400 and data.escaped == 0, data.sentence)

	-- bail (two players' worth of it: ServerTestsOutfits.pairTests)
	local JailRules = require(ServerScriptService.Server.Police.Jail)
	check("bail has a floor, and rounds to fifties", JailRules.bail(1, J.Bail) == J.Bail.Min and JailRules.bail(123, J.Bail) == 1250, JailRules.bail(123, J.Bail))
	check("there's a window to pay it at, outside the walls", #CollectionService:GetTagged(Config.Tags.BailDesk) == 1)
	check("nobody can bail themselves", not services.BailService.pay(player, player.UserId, "own", 1e9) and #services.BailService.view(player).inmates == 0)

	-- served
	data.sentence = 1
	Jail.debugTick()
	task.wait(0.1)
	check("time served, they're let out", not Jail.isJailed(player) and data.sentence == 0)
	check("in front of the station", near(Config.Tags.JailRelease))

	-- staying free long enough
	data.sentence, data.escaped = 150, 1
	Jail.debugTick()
	check("the search is called off in time", data.escaped == 0 and data.sentence == 0)

	-- back from being away
	data.sentence = 90
	services.PlayerDataService.debugReload(player)
	data = services.PlayerDataService.get(player)
	local waited = 0
	while not Jail.isJailed(player) and waited < 5 do
		waited += task.wait(0.2)
	end
	check("rejoining with time owed puts them back in the yard", Jail.isJailed(player) and data.sentence > 0 and data.sentence <= 90)

	-- all of that went to analytics
	local Analytics = require(ServerScriptService.Server.Analytics)
	local function logged(name: string, field: string?): boolean
		for _, event in Analytics.debugRecent(name) do
			if event.player == player and (field == nil or event.fields[1] == field) then
				return true
			end
		end
		return false
	end
	check("arrests are logged, by how they ended", logged("Arrest", "interview") and logged("Arrest", "recapture"))
	check("so is the interview", logged("Interrogation", "silent"))
	check("and the jail: going in, escapes, breakouts", logged("Jailed") and logged("JailEscape", "caught") and logged("JailEscape", "out") and logged("JailBreakout", "fee") and logged("JailBreakout", "debt") and logged("JailBreakout", "declined") and logged("JailServed"))

	Jail.debugReset(player)
	data.dirtyCash, data.cleanCash, data.convictions = saved.dirty, saved.clean, saved.convictions
	data.reputation, data.debts = saved.reputation, saved.debts
	player:SetAttribute("DirtyCash", saved.dirty)
	Ev.debugClear(player)
	services.HeatService.clear(player)
	Police.debugReset(player)
end

-- Contracts never pair points that are next door to each other, and every tier still has work.
local function routeTests(services)
	local routes = services.JobService.debugRoutes()
	local shortest, count = math.huge, 0
	for _, list in routes do
		for _, route in list do
			count += 1
			shortest = math.min(shortest, route.seconds)
			if route.distance < Config.Jobs.MinRouteDistance then
				shortest = -1
			end
		end
	end
	check("no contract is a two-minute walk", count > 0 and shortest >= Config.Jobs.MinRouteSeconds, shortest)
	for _, tier in Config.Jobs.Tiers do
		check(`the {tier.Name} tier has routes`, routes[tier.Name] ~= nil and #routes[tier.Name] >= 3, routes[tier.Name] and #routes[tier.Name])
	end
end

-- Black-market orders are collected in person from a vendor.
local function vendorTests(services, player)
	local Market, Economy, Heat = services.MarketService, services.EconomyService, services.HeatService
	local data = services.PlayerDataService.get(player)
	local savedInventory, savedOrders = table.clone(data.inventory), data.orders
	data.orders = {}
	data.inventory.plates = nil
	Heat.clear(player)
	Market.debugReset(player)
	local vendors = {}
	for _, spot in game:GetService("CollectionService"):GetTagged(Config.Tags.Vendor) do
		table.insert(vendors, spot)
	end
	check("the map has vendors", #vendors >= 3, #vendors)
	local vendor = vendors[1]
	if vendor then
		Economy.grant(player, "dirty", 5000, "test")
		teleport(player, vendor.Position + Vector3.new(30, 0, 0))
		task.wait(0.2)
		local ok, where = Market.buy(player, "plates", 1)
		check("an order goes to the nearest vendor", ok and where == vendor.Name, where)
		check("and isn't in your pocket yet", data.inventory.plates == nil)
		ok, where = Market.collect(player, vendor.Name)
		check("collecting needs you at the vendor", not ok and where == "Get closer", where)
		teleport(player, vendor.Position + Vector3.new(4, 0, 0))
		task.wait(0.2)
		Heat.raiseTo(player, Config.Heat.WantedThreshold + 5)
		ok = Market.collect(player, vendor.Name)
		check("vendors won't deal with the police on you", not ok)
		Heat.clear(player)
		services.PoliceService.debugReset(player)
		-- (v0.4 vendors can come up short or not show; the vendor trust tests cover that)
		Market.debugVendorsBack(player)
		Market.debugVendorOutcome(player, "full")
		local count
		ok, count = Market.collect(player, vendor.Name)
		check("collecting hands the order over", ok and count == 1 and data.inventory.plates == 1 and #data.orders == 0, count)
		ok = Market.collect(player, vendor.Name)
		check("there's nothing more to collect", not ok)
		local view = Market.view(player)
		check("the phone lists no orders now", #view.orders == 0)
		Market.debugReset(player)
		Market.buy(player, "plates", 1)
		view = Market.view(player)
		check("the phone lists an order with where it is", #view.orders == 1 and view.orders[1].vendor == vendor.Name and view.orders[1].position ~= nil)
		data.orders = {}
		Economy.take(player, "dirty", 5000, "test")
	end
	data.inventory = savedInventory
	data.orders = savedOrders
	Market.debugReset(player)
end

-- Fuel: driving burns it, an empty car won't go, pumps fill it, and a new car remembers it.
local function fuelTests(services, player)
	local Vehicles, Economy = services.VehicleService, services.EconomyService
	local F = Config.Vehicles.Fuel
	local data = services.PlayerDataService.get(player)
	local savedFuel = table.clone(data.fuel)
	local spot = Vector3.new(80, 1.2, -400)
	teleport(player, spot)
	task.wait(0.2)
	local car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 20)), 2)
	check("a fresh car has a full tank", car:GetAttribute("Fuel") == 100)
	Vehicles.debugDrive(car, F.TankStuds.Sedan / 4)
	check("driving burns fuel", math.abs(Vehicles.getFuel(car) - 75) < 0.01 and car:GetAttribute("Fuel") == 75, Vehicles.getFuel(car))
	check("what's left is saved", math.abs(data.fuel.Sedan - 75) < 0.2, data.fuel.Sedan)
	Vehicles.debugDrive(car, F.TankStuds.Sedan)
	check("a tank can't go below empty", Vehicles.getFuel(car) == 0 and car:GetAttribute("Fuel") == 0)
	check("a new car comes with the last one's fuel (or a little)", Vehicles.debugStartingFuel(player, "Sedan") == F.MinStart)
	check("other models start full", Vehicles.debugStartingFuel(player, "Van") == (if data.fuel.Van then math.max(data.fuel.Van, F.MinStart) else 100))

	local pumps = game:GetService("CollectionService"):GetTagged(Config.Tags.FuelPump)
	check("the map has fuel pumps", #pumps >= 2, #pumps)
	local pump = pumps[1]
	if pump then
		local dirty, clean = data.dirtyCash, data.cleanCash
		data.dirtyCash, data.cleanCash = 1000, 0
		local ok, result = Vehicles.refuel(player, pump)
		check("the car has to be at the pump", not ok, result)
		car:PivotTo(CFrame.new(pump.Position + Vector3.new(0, 3, 8)))
		Vehicles.debugSetFuel(car, 40)
		ok, result = Vehicles.refuel(player, pump)
		check("a pump fills the tank", ok and result == 60 and Vehicles.getFuel(car) == 100, result)
		check("and charges for it", data.dirtyCash == 1000 - 60 * F.PricePerPercent, data.dirtyCash)
		ok = Vehicles.refuel(player, pump)
		check("a full tank takes no more", not ok)
		Vehicles.debugSetFuel(car, 0)
		data.dirtyCash = 10 * F.PricePerPercent
		ok, result = Vehicles.refuel(player, pump)
		check("you get what you can pay for", ok and result == 10 and data.dirtyCash == 0, result)
		data.dirtyCash, data.cleanCash = dirty, clean
		player:SetAttribute("DirtyCash", dirty)
		player:SetAttribute("CleanCash", clean)
	end
	data.fuel = savedFuel
end

-- The bent cop: hiring, the leads, burying one, getting caught.
local function insiderTests(services, player)
	local Insider, Ev, Economy = services.InsiderService, services.EvidenceService, services.EconomyService
	local I = Config.Insider
	local data = services.PlayerDataService.get(player)
	local dirty = data.dirtyCash
	Insider.debugHire(player, false)
	Ev.debugClear(player)
	check("no cop, no view of the case", Insider.view(player).band == nil and #Insider.view(player).leads == 0 and player:GetAttribute("CaseBand") == nil)
	data.dirtyCash = 0
	check("hiring costs money", not Insider.hire(player))
	data.dirtyCash = I.HirePrice + 10000
	check("hiring a cop works", Insider.hire(player) and Insider.isHired(player) and data.dirtyCash == 10000)
	check("and shows the case", player:GetAttribute("CaseBand") == "Quiet")
	check("one at a time", not Insider.hire(player))
	Ev.add(player, { kind = "camera", strength = 30, place = "Bank junction", car = "Sedan:2", source = "camera:F1" })
	Ev.add(player, { kind = "witness:shooting", strength = 7 })
	Ev.add(player, { kind = "deposit", strength = 3 })
	Ev.add(player, { kind = "samePlace", strength = 1, place = "Pier 4" })
	local view = Insider.view(player)
	check("the cop names the strongest leads", #view.leads == I.Leads and view.leads[1].weight == "strong"
		and string.find(view.leads[1].text, "Bank junction", 1, true) ~= nil, view.leads[1] and view.leads[1].text)
	check("in words, not numbers", not string.find(view.leads[1].text, "%d"))
	check("bigger leads cost more to bury", view.leads[1].price > view.leads[2].price)
	local before = Ev.total(player)
	local ok, outcome = Insider.kill(player, view.leads[2].id, 0.99)
	check("a lead can be buried", ok and outcome == "gone" and math.abs(Ev.total(player) - (before - 7)) < 0.01, outcome)
	check("for a price", data.dirtyCash == 10000 - view.leads[2].price, data.dirtyCash)
	check("a buried lead is gone", not Insider.kill(player, view.leads[2].id, 0.99))
	ok, outcome = Insider.kill(player, view.leads[1].id, 0)
	check("sometimes the cop gets caught", ok and outcome == "caught" and not Insider.isHired(player))
	local bribery = 0
	for _, piece in Ev.pieces(player) do
		bribery += if piece.kind == "bribery" then 1 else 0
	end
	check("the lead stays and the bribe's on file", bribery == 1 and Ev.total(player) > before)
	check("and the case goes dark again", player:GetAttribute("CaseBand") == nil)
	check("no cop, no favors", not Insider.kill(player, view.leads[3].id, 0.99))
	Ev.debugClear(player)
	data.dirtyCash = dirty
	player:SetAttribute("DirtyCash", dirty)
end

-- Destroying evidence: burning a car, a fresh burner, shooting out a camera.
local function destroyEvidenceTests(services, player)
	local Ev, Vehicles, Market, Jobs = services.EvidenceService, services.VehicleService, services.MarketService, services.JobService
	local Witness, Cameras, Heat = services.WitnessService, services.CameraService, services.HeatService
	local data = services.PlayerDataService.get(player)
	local savedInventory = table.clone(data.inventory)
	table.clear(data.runs)
	Ev.debugClear(player)
	Witness.debugReset(player)
	Cameras.debugReset(player)
	Heat.clear(player)
	Market.debugReset(player)
	local spot = Vector3.new(80, 1.2, -400)
	teleport(player, spot)
	task.wait(0.3)

	-- the jerry can
	data.inventory.jerrycan = 1
	local car = Vehicles.debugGive(player, "Sedan", CFrame.new(spot + Vector3.new(0, 4, 40)), 2)
	Ev.add(player, { kind = "car", strength = 20, car = "Sedan:2" })
	Ev.add(player, { kind = "escape", strength = 10, car = "Van:5" })
	local ok, err = Market.use(player, "jerrycan")
	check("you have to be at the car to burn it", not ok and err == "Get closer to your car", err)
	Market.debugReset(player)
	teleport(player, spot + Vector3.new(6, 0, 40))
	task.wait(0.2)
	player:SetAttribute("CargoInBoot", true)
	ok, err = Market.use(player, "jerrycan")
	check("not with the cargo in the boot", not ok, err)
	player:SetAttribute("CargoInBoot", false)
	Market.debugReset(player)
	ok, err = Market.use(player, "jerrycan")
	check("a jerry can sets the car alight", ok and car:GetAttribute("Burning") == true, err)
	check("and wipes the evidence about it", #piecesOf(services, player, "car") == 0)
	check("but not about other cars", #piecesOf(services, player, "escape") == 1)
	check("a fire draws heat", Heat.getHeat(player) > 0, Heat.getHeat(player))
	check("the can is used up", (data.inventory.jerrycan or 0) == 0)
	check("the car burns out", waitFor(Config.Market.Items.jerrycan.BurnSeconds + 2, function()
		return car.Parent == nil
	end) and Vehicles.getPlayerCar(player) == nil)
	check("a burnt car isn't evidence of anything", #piecesOf(services, player, "car") == 0)
	Market.debugReset(player)
	data.inventory.jerrycan = 1
	ok = Market.use(player, "jerrycan")
	check("no car, nothing to burn", not ok and data.inventory.jerrycan == 1)
	data.inventory.jerrycan = nil
	Heat.clear(player)
	Ev.debugClear(player)
	Witness.debugReset(player)

	-- the burner phone
	data.inventory.burner = 2
	Market.debugReset(player)
	ok, err = Market.use(player, "burner")
	check("a clean phone needs no wiping", not ok and err == "Your phone is already clean", err)
	Ev.add(player, { kind = "witness:shooting", strength = 7 })
	Ev.add(player, { kind = "informant", strength = 6 })
	Ev.add(player, { kind = "samePlace", strength = 6 })
	Ev.add(player, { kind = "camera", strength = 9 })
	table.insert(data.runs, { at = os.time(), car = "Sedan:2", pickup = "A", dropoff = "B" })
	local contract = Jobs.debugBoardWithTerms("disclosed")
	if contract and Jobs.debugAccept(player, contract.id) then
		Market.debugReset(player)
		ok = Market.use(player, "burner")
		check("not in the middle of a job", not ok)
		Jobs.debugFail(player)
	end
	Market.debugReset(player)
	ok, err = Market.use(player, "burner")
	check("a burner wipes what witnesses and contacts said", ok and #piecesOf(services, player, "witness") == 0
		and #piecesOf(services, player, "informant") == 0 and #piecesOf(services, player, "samePlace") == 0, err)
	check("and the trail of past runs", #data.runs == 0)
	check("but not what cameras saw", #piecesOf(services, player, "camera") == 1)
	check("a burner is used up", data.inventory.burner == 1)
	data.inventory.burner = nil
	Ev.debugClear(player)

	-- shooting out a camera
	local fixed
	for _, camera in Cameras.debugCameras() do
		if not camera.roaming then
			fixed = camera
			break
		end
	end
	if fixed then
		local root = rootOf(player)
		Cameras.debugAim(fixed.id, root.Position + Vector3.new(0, 14, 18), root.Position)
		player:SetAttribute("HasCargo", true)
		Cameras.debugScan()
		player:SetAttribute("HasCargo", false)
		local source = `camera:{fixed.id}`
		local function footage()
			local n = 0
			for _, piece in piecesOf(services, player, "camera") do
				n += if piece.source == source then 1 else 0
			end
			return n
		end
		check("the camera has footage", footage() == 1)
		Ev.add(player, { kind = "camera", strength = 9, source = "camera:elsewhere" })
		check("shooting it out", Cameras.debugBreak(fixed.id, player))
		check("destroys its footage of the shooter", footage() == 0)
		check("and only that camera's", #piecesOf(services, player, "camera") == 1)
		Cameras.debugReturn(fixed.id)
	end
	Cameras.debugReset(player)
	Witness.debugReset(player)
	Ev.debugClear(player)
	Heat.clear(player)
	Market.debugReset(player)
	data.inventory = savedInventory
end

-- The black market's catalog and prices (pure).
local function marketRuleTests()
	local M = Config.Market
	check("the market sells 18 items", #Items.List == 18, #Items.List)
	for _, id in { "scanner", "plates", "compartment", "disguise", "jerrycan", "burner", "vest", "baton", "smoke", "shotgun" } do
		local item = Items.get(id)
		check(`{id} is in the catalog with a price`, item ~= nil and item.price > 0 and item.maxOwned >= 1 and M.Items[id] ~= nil)
	end
	check("unknown ids aren't items", Items.get("rocket") == nil and Items.get(5) == nil and Items.get(nil) == nil)
	check("plates, disguises, jerry cans and burners are used up", Items.isUsable(Items.get("plates")) and Items.isUsable(Items.get("disguise"))
		and Items.isUsable(Items.get("jerrycan")) and Items.isUsable(Items.get("burner"))
		and not Items.isUsable(Items.get("scanner")) and not Items.isUsable(Items.get("compartment")))
	check("the market never sells hot goods", not Items.get("scanner").canBeHot and not Items.get("plates").canBeHot)

	local base = 1000
	check("no drift, no heat: the base price", Pricing.unit(base, 0, 0, M) == base)
	check("buying pushes the price up", Pricing.unit(base, Pricing.bump(0, 1, M), 0, M) > base)
	check("drift is capped", Pricing.bump(0, 1000, M) == M.MaxDrift and Pricing.unit(base, 5, 0, M) == math.round(base * (1 + M.MaxDrift)))
	local d = Pricing.bump(0, 4, M)
	check("drift halves over its half-life", math.abs(Pricing.decay(d, M.DriftHalfLifeSeconds, M) - d / 2) < 1e-6)
	check("prices settle back to base", Pricing.unit(base, Pricing.decay(d, M.DriftHalfLifeSeconds * 20, M), 0, M) == base)
	check("heat makes it dearer", Pricing.unit(base, 0, 0.5, M) > base and Pricing.unit(base, 0, 1, M) == math.round(base * (1 + M.HeatPremium)))
	check("prices round to the step", Pricing.unit(777, 0.013, 0.3, M) % M.RoundTo == 0)
	check("each unit in a bulk buy costs more", Pricing.total(base, 0, 0, 3, M) > 3 * base)
	check("a bulk buy of one is the unit price", Pricing.total(base, 0.1, 0.2, 1, M) == Pricing.unit(base, 0.1, 0.2, M))
end

-- Buying and using items, live: validation, charging, the save, and what each item does.
-- Stolen goods and the fence (pure).
local function goodsRuleTests()
	local rng = Random.new(7)
	local watch = Goods.get("watch")
	check("goods keys round-trip", select(2, Goods.parse(Goods.key("watch", "hot"))) == "hot" and Goods.parse(Goods.key("watch", "fake")) == watch and select(2, Goods.parse("watch")) == "clean")
	check("unknown keys aren't goods", Goods.parse("scanner") == nil)
	local good, count = Goods.pickPayment(2000)
	check("a payment comes close to its promise", good.value * count >= 1000 and good.value * count <= 3000 and count <= Config.Fence.MaxUnits, `{count}x {good.name}`)
	good, count = Goods.pickPayment(100_000)
	check("so does a big one", good.value * count >= 85_000 and good.value * count <= 115_000 and count <= Config.Fence.MaxUnits, `{count}x {good.name}`)
	check("a small promise still pays one unit", select(2, Goods.pickPayment(100)) == 1)
	check("the fence takes a cut", Goods.offer(watch, "clean", 0) < watch.value)
	check("hot goods fetch less", Goods.offer(watch, "hot", 0) < Goods.offer(watch, "clean", 0))
	check("fakes are worth next to nothing", Goods.offer(watch, "fake", 0) <= watch.value * 0.15)
	check("selling a lot lowers the offer", Goods.offer(watch, "clean", 0.3) < Goods.offer(watch, "clean", 0))
	local scamClean = false
	for _ = 1, 200 do
		for _, v in Goods.variants(rng, 3, true, 0.35) do
			scamClean = scamClean or v == "clean"
		end
	end
	check("a scam never pays clean goods", not scamClean)
	local hot, fake = 0, 0
	for _ = 1, 300 do
		for _, v in Goods.variants(rng, 1, false, 0.35) do
			hot += if v == "hot" then 1 else 0
			fake += if v == "fake" then 1 else 0
		end
	end
	check("honest goods are never fake", fake == 0, fake)
	check("some honest goods are hot", hot > 40 and hot < 180, hot)
	check("hot goods hold heat up", Goods.heatFloor(2) > 0 and Goods.heatFloor(100) == Config.Fence.HotHeatMax and Goods.heatFloor(0) == 0)
	check("items jobs promise more than cash ones", Payments.promised(1000, "items", false, rng) > Payments.promised(1000, "disclosed", false, rng))
	check("items jobs pay no cash", Payments.onDelivery(1000, 1600, "items", false, rng) == 0)
end

-- Item payments, hot goods and the fence, live.
local function fenceTests(services, player)
	local Jobs, Market, GoodsService, Heat, Economy = services.JobService, services.MarketService, services.GoodsService, services.HeatService, services.EconomyService
	local data = services.PlayerDataService.get(player)
	local saved = table.clone(data.goods)
	table.clear(data.goods)
	Market.debugReset(player, true)
	Jobs.debugFail(player)
	Heat.clear(player)

	-- an honest items job pays its goods on delivery
	local contract = Jobs.debugBoardWithTerms("items")
	check("items jobs say what they pay", contract.goodsName ~= nil and (contract.goodsCount or 0) >= 1)
	Jobs.debugSetDebt(player, contract.syndicateId, 0)
	Jobs.debugAccept(player, contract.id)
	Jobs.debugSetScam(player, false)
	Jobs.debugLoad(player)
	local cash = Economy.balance(player, "dirty")
	for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
		if part.Name == contract.dropoffName then
			teleport(player, part.Position)
		end
	end
	task.wait(0.2)
	Jobs.debugDropoff(player)
	local units = 0
	for _, n in data.goods do
		units += n
	end
	check("an items job pays in goods", units == contract.goodsCount, units)
	check("and no cash", Economy.balance(player, "dirty") == cash)
	task.wait(3)

	-- hot goods keep heat from dropping (out on a dock at sea, where no patrol happening by can
	-- see the player and make them wanted, which would stop the fence dealing at all)
	teleport(player, Vector3.new(2000, Config.Vehicles.Water.SurfaceY + 2, 2846))
	services.PoliceService.debugReset(player)
	table.clear(data.goods)
	GoodsService.add(player, Goods.key("watch", "hot"), 2)
	check("the HUD hears about hot goods", player:GetAttribute("HotGoods") == 2)
	Heat.clear(player)
	check("hot goods hold heat up", waitFor(Goods.heatFloor(2) / Config.Fence.HotHeatRise + 4, function()
		return Heat.getHeat(player) >= Goods.heatFloor(2) - 0.5
	end), Heat.getHeat(player))
	task.wait(1.5)
	check("and keep it there", Heat.getHeat(player) >= Goods.heatFloor(2) - 0.5, Heat.getHeat(player))

	-- the fence: pays for them, then heat can drain again
	local view = Market.view(player)
	local row
	for _, g in view.goods do
		if g.id == "watch" and g.variant == "hot" then
			row = g
		end
	end
	check("the fence lists hot goods as hot", row ~= nil and row.count == 2)
	cash = Economy.balance(player, "dirty")
	local ok, result = Market.sell(player, "watch", "hot")
	check("the fence buys them", ok and result.sold == 2 and Economy.balance(player, "dirty") == cash + result.paid, result)
	check("each sale lowers the next offer", ok and result.paid < row.offer * 2, result.paid)
	check("no hot goods left", GoodsService.hotCount(player) == 0 and player:GetAttribute("HotGoods") == 0)
	check("heat drains again", waitFor(4, function()
		return Heat.getHeat(player) < Goods.heatFloor(2) - 1
	end))

	-- fakes look clean until they're sold
	Market.debugReset(player, true)
	GoodsService.add(player, Goods.key("watch", "fake"), 1)
	GoodsService.add(player, Goods.key("watch", "clean"), 1)
	view = Market.view(player)
	local looks
	for _, g in view.goods do
		if g.id == "watch" then
			looks = g
		end
	end
	check("fakes look like clean goods", looks ~= nil and looks.variant == "clean" and looks.count == 2 and #view.goods == 1)
	ok, result = Market.sell(player, "watch", "clean")
	check("the fence spots the fake", ok and result.fakes == 1 and result.sold == 2, result)
	check("selling nothing is refused", not (Market.sell(player, "watch", "clean")))
	Market.debugReset(player)
	check("bad requests are refused", not Market.sell(player, "watch", "fake") and not Market.sell(player, "nope", "clean") and not Market.sell(player, "watch", "clean", -1))

	-- a scam that pays in goods hands over fakes or hot ones
	table.clear(data.goods)
	contract = Jobs.debugBoardWithTerms("items")
	Jobs.debugSetDebt(player, contract.syndicateId, 0)
	Jobs.debugAccept(player, contract.id)
	Jobs.debugSetScam(player, true)
	Jobs.debugLoad(player)
	for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
		if part.Name == contract.dropoffName then
			teleport(player, part.Position)
		end
	end
	task.wait(0.2)
	Jobs.debugDropoff(player)
	local cleanFromScam = 0
	for key, n in data.goods do
		local _, variant = Goods.parse(key)
		cleanFromScam += if variant == "clean" then n else 0
	end
	check("a scam's goods are never clean", next(data.goods) ~= nil and cleanFromScam == 0)
	task.wait(3)

	table.clear(data.goods)
	for key, n in saved do
		data.goods[key] = n
	end
	player:SetAttribute("HotGoods", GoodsService.hotCount(player))
	Heat.clear(player)
	Market.debugReset(player, true)
end

-- The economy's balance (pure, simulated): what each kind of terms pays on average, per
-- syndicate, for a Standard job, counting scams and hot goods at no reputation. Keeps tuning in
-- Config from quietly making one choice always right.
local function balanceTests()
	local rng = Random.new(2026)
	local N = 1500
	local tier = Config.Jobs.Tiers[2]
	for _, syn in Syndicates.List do
		local ev = { upfront = 0, disclosed = 0, undisclosed = 0, items = 0 }
		for terms in ev do
			for _ = 1, N do
				local base = Payments.round(rng:NextInteger(tier.Payout[1], tier.Payout[2]) * syn.generosity)
				local scam = rng:NextNumber() < Payments.scamChance(syn.honesty, 0, terms)
				local tells = Payments.pickTells(rng, scam)
				local promised = if terms == "undisclosed" then 0 else Payments.promised(base, terms, terms ~= "upfront" and table.find(tells, "generous") ~= nil, rng)
				if terms == "items" then
					local good, count = Goods.pickPayment(promised)
					for _, v in Goods.variants(rng, count, scam, Config.Fence.HotChance * syn.policePriority) do
						ev.items += Goods.offer(good, v, 0) / N
					end
				elseif terms == "upfront" then
					ev.upfront += promised / N
				else
					ev[terms] += Payments.onDelivery(base, promised, terms, scam, rng) / N
				end
			end
		end
		local text = string.format("up %d, dis %d, und %d, itm %d", ev.upfront, ev.disclosed, ev.undisclosed, ev.items)
		check(`{syn.name}: upfront is the safe, smaller pay`, ev.upfront < ev.disclosed, text)
		check(`{syn.name}: undisclosed is a fair gamble`, ev.undisclosed > ev.disclosed * 0.85 and ev.undisclosed < ev.disclosed * 1.3, text)
		check(`{syn.name}: goods pay about what cash does`, ev.items > ev.disclosed * 0.8 and ev.items < ev.disclosed * 1.3, text)
	end
	-- the outskirts outfit pays best, and scams by far the most
	local saltline, ridgeback = Syndicates.get("saltline"), Syndicates.get("ridgeback")
	check("the dishonest syndicate pays more but scams more", ridgeback.generosity > saltline.generosity and Payments.scamChance(ridgeback.honesty, 0, "disclosed") > Payments.scamChance(saltline.honesty, 0, "disclosed") * 3)
	-- the bank lets a careful player launder a steady half hour of routine work
	local routine = Config.Jobs.Tiers[1]
	check("the bank's limit fits a few jobs' pay", Config.Bank.Limits.courier.Threshold >= routine.Payout[2] * 4)
	local last: any = nil
	local rising, buttons = true, true
	for _, rank in Config.Progression.Ranks do
		local limits = BankRules.limits(rank.Id)
		buttons = buttons and limits.LargeDeposit < limits.Threshold
		for _, amount in limits.Amounts do
			buttons = buttons and not BankRules.assess({}, 1e5, amount, limits).flagged
		end
		if last then
			rising = rising and limits.Threshold > last.Threshold and limits.LargeDeposit > last.LargeDeposit and limits.MaxDeposits > last.MaxDeposits
		end
		last = limits
	end
	check("every rank can bank more than the one below", rising)
	check("and none of its deposit buttons is flagged on its own", buttons)
	check("a rank the bank doesn't know is a Courier's", BankRules.limits(nil) == Config.Bank.Limits.courier)
	local low, high = BankRules.limits("courier"), BankRules.limits("kingpin")
	check("going over by as much, for its rank, is as much heat", math.abs(BankRules.assessWindow(low.Threshold, 1, low.Threshold * 0.2, low).heat - BankRules.assessWindow(high.Threshold, 1, high.Threshold * 0.2, high).heat) < 1e-6)
	check("and as much on file", math.abs(BankRules.evidence(low.Threshold, low) - BankRules.evidence(high.Threshold, high)) < 1e-6)
end

-- Bank suspicion (pure).
local function bankRuleTests()
	local B, L = Config.Bank, Config.Bank.Limits.courier
	local t = 100000
	check("a small deposit is fine", not BankRules.assess({}, t, 500, L).flagged)
	check("a large deposit is flagged", BankRules.assess({}, t, L.LargeDeposit, L).flagged)
	local steady = {}
	for i = 1, 3 do
		table.insert(steady, { at = t - i * 60, amount = (L.Threshold - 200) / 3, flagged = false })
	end
	check("going over the limit is flagged", BankRules.assess(steady, t, 500, L).flagged)
	local many = {}
	for i = 1, L.MaxDeposits do
		table.insert(many, { at = t - i * 30, amount = 100, flagged = false })
	end
	check("one deposit too many is flagged", BankRules.assess(many, t, 100, L).flagged)
	check("flag heat is capped", BankRules.assess({}, t, 1e6, L).heat == B.MaxFlagHeat)
	local old = { { at = t - B.WindowSeconds - 1, amount = L.Threshold, flagged = false } }
	check("old deposits don't count", not BankRules.assess(old, t, 500, L).flagged and BankRules.current(old, t, L) == 0)
	check("suspicion grows with what's gone through", BankRules.current(steady, t, L) > BankRules.current({ steady[1] }, t, L))
	local kept = BankRules.prune({
		{ at = t - B.WindowSeconds - 50, amount = 100, flagged = false },
		{ at = t - B.WindowSeconds - 40, amount = 4000, flagged = true },
		{ at = t - 10, amount = 200, flagged = false },
	}, t)
	check("flagged deposits stay on record", #kept == 2 and kept[1].flagged and kept[2].amount == 200)
end

-- The owner's controls, and what a wire refuses (sending one needs two: ServerTestsPartners).
local function adminTests(services, player)
	local Admin, Bank, Economy, Progress = services.AdminService, services.BankService, services.EconomyService, services.ProgressionService
	local data = services.PlayerDataService.get(player)
	local saved = { clean = data.cleanCash, dirty = data.dirtyCash, rep = data.streetRep, rank = data.rank }
	check("the owner is an admin, and only them", #Config.Admin.UserIds == 1 and Admin.isAdmin(Config.Admin.UserIds[1]))
	check("nobody else is", not Admin.isAdmin(1) and not Admin.isAdmin(0) and not Admin.isAdmin(-1))
	local stranger = { UserId = 1, Name = "Stranger" }
	check("anyone else is turned away", select(2, Admin.act(stranger, "money", player.UserId, 5000, "clean")) == "Not allowed" and Admin.view(stranger) == nil and data.cleanCash == saved.clean)
	-- (whoever's testing, for the rest)
	local ids = Config.Admin.UserIds
	Config.Admin.UserIds = { player.UserId }
	local id = player.UserId
	data.cleanCash, data.dirtyCash = 0, 0
	check("the admin sees who's in the server", #Admin.view(player).players == #Players:GetPlayers())
	check("gives money to a bank", Admin.act(player, "money", id, 5000, "clean") and Economy.balance(player, "clean") == 5000 and Economy.balance(player, "dirty") == 0)
	check("or in cash", Admin.act(player, "money", id, 700, "dirty") and Economy.balance(player, "dirty") == 700)
	for _, bad in { 0, -500, 1.5, 0 / 0, math.huge, Config.Admin.MaxGive + 1, "500" } do
		check(`not {tostring(bad)}`, not (Admin.act(player, "money", id, bad, "clean")))
	end
	check("nor in some other money", not (Admin.act(player, "money", id, 500, "gems")) and Economy.balance(player, "clean") == 5000)
	check("nor to someone who isn't here", not (Admin.act(player, "money", 1, 500, "clean")))
	check("a rank can go down", Admin.act(player, "rank", id, "runner") and Progress.rank(player).Id == "runner" and player:GetAttribute("Rank") == "runner")
	check("and up", Admin.act(player, "rank", id, "captain") and Progress.rank(player).Id == "captain" and Progress.streetRep(player) == 400, Progress.streetRep(player))
	check("not to one there isn't", not (Admin.act(player, "rank", id, "emperor")) and Progress.rank(player).Id == "captain")
	check("and nothing else is on offer", not (Admin.act(player, "kick", id)))
	Config.Admin.UserIds = ids

	Bank.debugReset(player)
	check("no wiring yourself money", select(2, Bank.wire(player, id, 500)) == "That's your own account")
	check("nor anyone who isn't here", select(2, Bank.wire(player, 1, 500)) == "They've left")
	for _, bad in { 0, 99, -500, 100.5, 0 / 0, Config.Bank.MaxWire + 1, "500" } do
		check(`a wire of {tostring(bad)} is refused`, string.find((select(2, Bank.wire(player, id, bad))), "at a time") ~= nil)
	end
	check("and no money moved", Economy.balance(player, "clean") == 5000)

	local last, rising, lower = { Send = 0, Receive = 0 }, true, true
	for _, rank in Config.Progression.Ranks do
		local caps = Config.Bank.WireCaps[rank.Id]
		rising = rising and caps ~= nil and caps.Send > last.Send and caps.Receive > last.Receive
		lower = lower and caps ~= nil and caps.Receive < caps.Send
		last = caps or last
	end
	check("wire caps go up with every rank", rising)
	check("and receiving is always capped lower than sending", lower)
	check("no cap is more than one wire can carry", last.Send <= Config.Bank.MaxWire)
	Progress.setRank(player, "runner")
	check("the Bank app shows the caps for the rank", Bank.view(player).wires.sendCap == 15000 and Bank.view(player).wires.receiveCap == 7500)

	data.cleanCash, data.dirtyCash = saved.clean, saved.dirty
	player:SetAttribute("CleanCash", saved.clean)
	player:SetAttribute("DirtyCash", saved.dirty)
	Progress.debugSet(player, saved.rep, saved.rank)
end

-- The bank and the dealership, live.
local function bankTests(services, player)
	local Bank, Dealer, Economy, Heat = services.BankService, services.DealershipService, services.EconomyService, services.HeatService
	local data = services.PlayerDataService.get(player)
	local saved = { dirty = data.dirtyCash, clean = data.cleanCash, deposits = data.deposits, cars = data.cars, paint = data.paint }
	data.dirtyCash, data.cleanCash, data.deposits, data.cars, data.paint = 10000, 0, {}, {}, 0
	-- (hot goods from earlier tests would keep the heat up)
	for key, count in table.clone(data.goods) do
		services.GoodsService.take(player, key, count)
	end
	Heat.clear(player)
	Bank.debugReset(player)

	local teller
	for _, p in game:GetService("CollectionService"):GetTagged(Config.Tags.Bank) do
		teller = p
	end
	check("the map has a bank teller", teller ~= nil)
	if teller then
		-- (a Courier, for the smallest limits)
		local rank = data.rank
		data.rank = "courier"
		teleport(player, teller.Position + Vector3.new(200, 0, 0))
		task.wait(0.2)
		check("deposits are made at the bank", not (Bank.deposit(player, 500)))
		teleport(player, teller.Position)
		task.wait(0.2)
		check("the phone knows you're at the bank", Bank.view(player).nearBank)
		for _, bad in { 0, 50, -500, 1.5, 0 / 0, "500" } do
			check(`a deposit of {tostring(bad)} is refused`, not (Bank.deposit(player, bad)))
		end
		check("can't deposit more than you carry", not (Bank.deposit(player, 20000)))
		local ok, result = Bank.deposit(player, 500)
		check("a deposit turns dirty cash clean", ok and Economy.balance(player, "clean") == 500 and Economy.balance(player, "dirty") == 9500, result)
		check("a small deposit isn't flagged", ok and not result.flagged and Heat.getHeat(player) == 0)
		check("deposits have a cooldown", not (Bank.deposit(player, 500)))
		Bank.debugReset(player)
		ok, result = Bank.deposit(player, Config.Bank.Limits.courier.LargeDeposit)
		check("a large deposit is flagged", ok and result.flagged, result)
		check("and draws heat", Heat.getHeat(player) > 0, Heat.getHeat(player))
		check("it stays on record", #data.deposits == 2 and data.deposits[2].flagged)
		local onFile = 0
		for _, piece in services.EvidenceService.pieces(player) do
			onFile += if piece.kind == "deposit" then 1 else 0
		end
		check("and goes on the police file", onFile >= 1, onFile)
		check("the account shows the activity", Bank.view(player).suspicion > 0.5)
		Bank.debugAdvance(Config.Bank.WindowSeconds + 1)
		check("activity eases off with time", Bank.view(player).suspicion == 0 and Bank.view(player).flaggedOnRecord == 1)
		-- v0.6 withdrawals: clean money back out as cash on you, at the teller
		Bank.debugReset(player)
		teleport(player, teller.Position + Vector3.new(200, 0, 0))
		task.wait(0.2)
		check("withdrawals are made at the bank too", not (Bank.withdraw(player, 500)))
		teleport(player, teller.Position)
		task.wait(0.2)
		local clean, dirty, onRecord = Economy.balance(player, "clean"), Economy.balance(player, "dirty"), #data.deposits
		check("can't withdraw more than the account holds", not (Bank.withdraw(player, clean + 100)))
		check("bad withdrawals are refused", not (Bank.withdraw(player, 50)) and not (Bank.withdraw(player, 1.5)) and not (Bank.withdraw(player, "500")))
		check("a withdrawal turns clean money into cash on you", (Bank.withdraw(player, 1000))
			and Economy.balance(player, "clean") == clean - 1000 and Economy.balance(player, "dirty") == dirty + 1000)
		check("and nobody notes it", #data.deposits == onRecord)
		check("withdrawals have a cooldown", not (Bank.withdraw(player, 100)))
		Bank.debugReset(player)
		Heat.raiseTo(player, Config.Heat.WantedThreshold)
		check("no deposits while wanted", not (Bank.deposit(player, 500)))
		check("nor withdrawals", not (Bank.withdraw(player, 500)))
		Heat.clear(player)
		data.rank = rank
	end

	-- the dealership
	Dealer.debugReset(player)
	check("everyone has a sedan", Dealer.owns(player, "Sedan"))
	check("a van has to be bought", not Dealer.owns(player, "Van"))
	check("police cars aren't for sale", not Dealer.owns(player, "Police") and not (Dealer.buyCar(player, "Police")))
	data.cleanCash = 100
	Dealer.debugReset(player)
	check("cars cost clean money", not (Dealer.buyCar(player, "Van")))
	data.cleanCash = 20000
	Dealer.debugReset(player)
	check("buying a van", (Dealer.buyCar(player, "Van")) and Dealer.owns(player, "Van") and Economy.balance(player, "clean") == 20000 - 8000)
	Dealer.debugReset(player)
	check("only one of each", not (Dealer.buyCar(player, "Van")))
	Dealer.debugReset(player)
	check("dirty cash doesn't buy cars", data.dirtyCash > 0 and Economy.balance(player, "clean") >= 0)
	local paints = data.paints
	data.paints = {}
	local colors = require(ReplicatedStorage.Shared.Palette).CarColors
	data.paint = 3
	check("cars painted before paint went a car at a time keep it", Dealer.colorFor(player, "Van") == colors[3] and Dealer.colorFor(player, "Sedan") == colors[3])
	check("new paint", (Dealer.buyPaint(player, 2, "Van")) and Dealer.colorFor(player, "Van") == colors[2])
	check("only on that car", Dealer.colorFor(player, "Sedan") == colors[3] and data.paint == 3)
	Dealer.debugReset(player)
	check("not the same color twice", not (Dealer.buyPaint(player, 2, "Van")))
	check("bad paint is refused", not (Dealer.buyPaint(player, 99, "Van")) and not (Dealer.buyPaint(player, "red", "Van")))
	check("nor on a car that isn't theirs", not (Dealer.buyPaint(player, 1, "Voltaic")) and not (Dealer.buyPaint(player, 1)) and not (Dealer.buyPaint(player, 1, "Police")))
	data.paints = paints

	data.dirtyCash, data.cleanCash, data.deposits, data.cars, data.paint = saved.dirty, saved.clean, saved.deposits, saved.cars, saved.paint
	player:SetAttribute("DirtyCash", saved.dirty)
	player:SetAttribute("CleanCash", saved.clean)
	Bank.debugReset(player)
	Heat.clear(player)
end

local function marketTests(services, player)
	local Market, Economy, Data, Heat, Jobs = services.MarketService, services.EconomyService, services.PlayerDataService, services.HeatService, services.JobService
	local data = Data.get(player)
	local savedInventory = table.clone(data.inventory)
	local savedDirty = data.dirtyCash
	-- tests go faster than the cooldowns allow; each step starts fresh
	local function reset()
		Market.debugReset(player)
	end
	for id in Config.Market.Items do
		data.inventory[id] = nil
	end
	data.dirtyCash = 0
	Market.debugReset(player, true)
	Heat.clear(player)
	services.PoliceService.debugReset(player)

	local view = Market.view(player)
	local onPhone = 0
	for _, item in Items.List do
		onPhone += if item.shop then 0 else 1
	end
	check("the phone gets every item with a price, but no guns", #view.items == onPhone and onPhone == 11 and view.items[1].price > 0, #view.items)

	-- bad requests
	for _, bad in { 5, "rocket", false } do
		check(`buy refuses item {tostring(bad)}`, not Market.buy(player, bad, 1))
	end
	for _, bad in { 0, -1, 1.5, 0 / 0, math.huge, Config.Market.MaxQuantity + 1, "2", {} } do
		reset()
		check(`buy refuses quantity {tostring(bad)}`, not Market.buy(player, "disguise", bad))
	end
	reset()
	check("buy refuses a bad price limit", not Market.buy(player, "plates", 1, "lots"))
	reset()
	local ok, err = Market.buy(player, "plates", 1)
	check("can't buy without the cash", not ok and err == "Not enough dirty cash", err)
	check("nothing was charged or given", Economy.balance(player, "dirty") == 0 and data.inventory.plates == nil)

	-- a real purchase
	Economy.grant(player, "dirty", 20000, "test")
	reset()
	local price = Market.priceFor(player, "plates")
	ok, err = Market.buy(player, "plates", 1, price)
	check("buying plates works", ok, err)
	check("buying places an order with a vendor", typeof(err) == "string" and Data.get(player).inventory.plates == nil
		and #Data.get(player).orders == 1 and Data.get(player).orders[1].vendor == err, err)
	check("an order counts toward what you can hold", Market.view(player).items[2].ordered == 1)
	Market.debugCollectAll(player)
	check("it costs the shown price, in dirty cash", Economy.balance(player, "dirty") == 20000 - price, Economy.balance(player, "dirty"))
	local ledger = Economy.ledger(player)
	check("the charge is logged as market", ledger[#ledger].reason == "market" and ledger[#ledger].amount == -price)
	check("the plates are in the save", Data.get(player).inventory.plates == 1)
	check("buying too fast is refused", not Market.buy(player, "plates", 1))
	local after = Market.priceFor(player, "plates")
	check("buying pushed the price up", after > price, `{price} -> {after}`)
	reset()
	check("a price limit below the price is refused", not Market.buy(player, "plates", 1, after - 1))
	check("the price drift is server-wide", Market.debugDrift("plates") > 0)
	reset()
	check("can't hold more than the max", not Market.buy(player, "plates", Config.Market.Items.plates.MaxOwned))
	Heat.add(player, 80)
	check("heat makes the market dearer", Market.priceFor(player, "plates") > after)
	Heat.clear(player)

	-- the scanner
	reset()
	check("no scanner, no patrols", Market.debugScanner(player) == nil)
	check("buying a scanner works", Market.buy(player, "scanner", 1) and Market.debugCollectAll(player) == 1)
	reset()
	check("only one scanner", not Market.buy(player, "scanner", 1))
	local blips = Market.debugScanner(player)
	local cops = #services.PoliceService.debugSnapshot()
	check("the scanner shows every patrol", blips and #blips == cops and cops > 0, `{blips and #blips} of {cops}`)
	local states = { Patrolling = true, Observing = true, Investigating = true, Pursuing = true, Returning = true }
	local allKnown = true
	for _, blip in blips or {} do
		allKnown = allKnown and states[blip.state] == true and typeof(blip.position) == "Vector3"
	end
	check("with each car's state", allKnown)
	reset()
	check("a scanner can't be used up", not Market.use(player, "scanner"))

	-- fake plates
	reset()
	check("using needs a known item", not Market.use(player, "rocket") and not Market.use(player, 3))
	check("can't use what you don't have", not Market.use(player, "disguise"))
	check("plates need heat to clear", not Market.use(player, "plates"))
	Heat.add(player, 30)
	player:SetAttribute("PoliceAttention", "tailed")
	reset()
	ok, err = Market.use(player, "plates")
	check("no plate swap with a patrol tailing you", not ok and Heat.getHeat(player) >= 29, err)
	player:SetAttribute("PoliceAttention", "")
	reset()
	ok, err = Market.use(player, "plates")
	check("fake plates clear your heat", ok and Heat.getHeat(player) == 0, err)
	check("and are used up", Data.get(player).inventory.plates == nil, Data.get(player).inventory.plates)
	reset()
	check("can't use plates you no longer have", not Market.use(player, "plates"))

	-- disguise (out on a dock at sea, where no patrol happening by adds heat to the comparison)
	local ashore = rootOf(player).Position
	teleport(player, Vector3.new(2000, Config.Vehicles.Water.SurfaceY + 2, 2846))
	services.PoliceService.debugReset(player)
	reset()
	check("buying a disguise works", Market.buy(player, "disguise", 1) and Market.debugCollectAll(player) == 1)
	-- under the wanted threshold, so no pursuit adds or drains heat meanwhile
	Heat.add(player, Config.Heat.WantedThreshold - 10)
	local before = Heat.getHeat(player)
	task.wait(1.5)
	local plainDrop = before - Heat.getHeat(player)
	reset()
	ok, err = Market.use(player, "disguise")
	check("putting on a disguise works", ok, err)
	check("the phone gets the countdown", (player:GetAttribute("DisguiseUntil") or 0) > workspace:GetServerTimeNow() + Config.Market.Items.disguise.Seconds - 5)
	before = Heat.getHeat(player)
	task.wait(1.5)
	local disguisedDrop = before - Heat.getHeat(player)
	-- (heat ticks every half second, so 1.5s samples come out uneven: "clearly faster" rather
	-- than the full DecayMultiplier)
	check("heat drains faster in disguise", disguisedDrop > plainDrop * 1.5, `{plainDrop} vs {disguisedDrop}`)
	reset()
	Data.get(player).inventory.disguise = 1
	check("only one disguise at a time", not Market.use(player, "disguise"))
	Heat.boostDecay(player, 1, 0)
	player:SetAttribute("DisguiseUntil", nil)
	Heat.clear(player)
	-- back ashore: a car given beside the dock would sink
	teleport(player, ashore - Vector3.new(0, 3, 0))
	task.wait(0.2)

	-- hidden compartment
	-- paid on delivery, so dropping it leaves no debt behind
	Jobs.debugFail(player)
	local savedDebts = table.clone(Data.get(player).debts)
	local contract = Jobs.debugBoardWithTerms("disclosed")
	Jobs.debugAccept(player, contract and contract.id)
	Jobs.debugLoad(player)
	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(player)
	local car = services.VehicleService.debugGive(player, "Sedan", root.CFrame * CFrame.new(14, 2, 0))
	car.DriverSeat:Sit(humanoid)
	waitFor(2, function()
		return humanoid.SeatPart ~= nil
	end)
	check("compartment test: driving with cargo", humanoid.SeatPart ~= nil and player:GetAttribute("HasCargo") == true)
	check("cargo without a compartment is noticed", Jobs.getCargoRisk(player) > 0, Jobs.getCargoRisk(player))
	reset()
	check("buying a compartment works", Market.buy(player, "compartment", 1) and Market.debugCollectAll(player) == 1)
	check("cargo in the compartment draws nothing", Jobs.getCargoRisk(player) == 0, Jobs.getCargoRisk(player))
	check("the car shows it's fitted", waitFor(2, function()
		return car:GetAttribute("HiddenCompartment") == true
	end))
	reset()
	check("a compartment can't be used up", not Market.use(player, "compartment"))
	local weld = car.DriverSeat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	waitFor(2, function()
		return humanoid.SeatPart == nil
	end)
	check("out of the car, the cargo shows again", Jobs.getCargoRisk(player) > 0, Jobs.getCargoRisk(player))
	Jobs.debugFail(player)
	services.VehicleService.impound(player)

	-- everything bought survives a rejoin
	local reloaded = Data.debugReload(player)
	check("market items survive a rejoin", reloaded and reloaded.inventory.scanner == 1 and reloaded.inventory.compartment == 1)

	-- put the save back as it was
	data = Data.get(player)
	data.inventory = savedInventory
	data.debts = savedDebts
	data.dirtyCash = savedDirty
	player:SetAttribute("DirtyCash", savedDirty)
	Market.debugReset(player, true)
	Heat.clear(player)
end

-- v0.4 M1: skimming at the handover (pure).
local function skimRuleTests()
	local S = Config.Skim
	check("keeping nothing is never noticed", Skim.noticeChance(0, 6, 0.9, 3, 0) == 0)
	check("keeping more is likelier to be noticed", Skim.noticeChance(3, 6, 0.5, 0, 0) > Skim.noticeChance(1, 6, 0.5, 0, 0))
	check("vengeful syndicates watch closer", Skim.noticeChance(1, 6, 0.9, 0, 0) > Skim.noticeChance(1, 6, 0.2, 0, 0))
	check("skimming again soon is likelier to be noticed", Skim.noticeChance(1, 6, 0.5, 2, 0) > Skim.noticeChance(1, 6, 0.5, 0, 0))
	check("trust makes it less likely", Skim.noticeChance(1, 6, 0.5, 0, 80) < Skim.noticeChance(1, 6, 0.5, 0, 0))
	check("distrust doesn't make it likelier", Skim.noticeChance(1, 6, 0.5, 0, -40) == Skim.noticeChance(1, 6, 0.5, 0, 0))
	check("never certain", Skim.noticeChance(5, 6, 1, 20, -50) == S.MaxChance)
	check("a careful skim from a forgiving crew is a fair bet", Skim.noticeChance(1, 6, 0.2, 0, 0) < 0.2, Skim.noticeChance(1, 6, 0.2, 0, 0))
	check("a greedy skim from the Marlows is a bad one", Skim.noticeChance(3, 6, 0.9, 0, 0) > 0.6, Skim.noticeChance(3, 6, 0.9, 0, 0))
	check("risky cargo kept back is hot", Skim.isHot(1.3) and Skim.isHot(S.HotRisk) and not Skim.isHot(0.8) and not Skim.isHot(nil))
	check("handover requests are checked", Skim.handed(3, 6) == 3 and Skim.handed(6, 6) == 6 and Skim.handed(0, 6) == nil
		and Skim.handed(7, 6) == nil and Skim.handed(2.5, 6) == nil and Skim.handed("3", 6) == nil and Skim.handed(0 / 0, 6) == nil)
	check("an unnoticed skim is paid in full", Skim.payFor(1000, 4, 6, false) == 1000)
	check("a noticed one only for what was handed over", Skim.payFor(1000, 4, 6, true) == 666)
	local now = os.time()
	local g = Skim.newGrudge()
	Skim.record(g, { at = now, units = 1, value = 100, caught = false })
	check("a skim is remembered (the grudge itself is Retaliation's)", #g.skims == 1 and g.level == 0 and g.score == 0)
	for _ = 1, 20 do
		Skim.record(g, { at = now, units = 1, value = 100, caught = true })
	end
	check("only the last skims are kept", #g.skims == S.KeepSkims)
	check("recent skims are counted in the window", Skim.recent({ { at = now - 10 }, { at = now - S.RecentSeconds - 5 } } :: any, now, S.RecentSeconds) == 1 and Skim.recent(nil, now, 60) == 0)
	local function kinds(beats)
		local out = {}
		for _, b in beats do
			table.insert(out, b.kind)
		end
		return table.concat(out, ",")
	end
	check("a full handover is a quick count", kinds(Skim.beats(0, false, 0, 0)) == "fine")
	check("a noticed skim: a pause, a recount, a look", kinds(Skim.beats(2, true, 0.5, 0.9)) == "pause,recount,caught")
	check("an unnoticed one is mostly a plain count", kinds(Skim.beats(2, false, 0.5, 0.99)) == "count,fine")
	check("but now and then a nervy pause first", kinds(Skim.beats(2, false, 0.5, 0)) == "pause,letGo")
	check("the collector takes a moment before a caught skim lands", Skim.duration(Skim.beats(2, true, 0.5, 0)) == S.PauseSeconds + S.RecountSeconds + S.LookSeconds)
	check("wary collectors", Skim.isWary(0.9, 0) and Skim.isWary(0.2, 1) and not Skim.isWary(0.2, 0))
	-- the goods kept units become
	local everyCargo = true
	for _, tier in Config.Jobs.Tiers do
		check(`{tier.Name} cargo comes in units`, tier.Units and tier.Units[1] >= 2 and tier.Units[2] >= tier.Units[1])
		for _, cargo in tier.Cargo do
			local good = Goods.forCargo(cargo)
			everyCargo = everyCargo and good ~= nil and good.value == S.UnitValue[tier.Name] and Goods.get(good.id) == good
		end
	end
	check("every cargo has a kind of goods for the fence", everyCargo)
	check("cargo goods round-trip as hot", select(2, Goods.parse(Goods.key(Goods.forCargo("Cigarettes").id, "hot"))) == "hot")
	local paysCargo = false
	for value = 100, 8000, 150 do
		local good = Goods.pickPayment(value)
		paysCargo = paysCargo or table.find(Goods.Cargo, good) ~= nil
	end
	check("items jobs never pay in cargo", not paysCargo)
	check("a unit kept is worth a share of the job, and more than handing it over pays", Goods.skimWorth(10000, 5) == 10000 / 5 * S.Premium and S.Premium > 1)
	local worthy, how, each = Goods.parse(Goods.key("watch", "hot", 3000))
	check("and its worth goes with it", worthy and worthy.id == "watch" and how == "hot" and each == 3000 and Goods.offer(worthy, "hot", 0, 3000) == 3000)
	local last = -1
	for _, rank in Config.Progression.Ranks do
		local bonus = (Config.Progression.PayBonus :: any)[rank.Id]
		check(`a {rank.Name} has a pay bonus, bigger than the last`, bonus and bonus > last, bonus)
		last = bonus or last
	end
	check("bigger cargo is worth more a unit", S.UnitValue["High-value"] > S.UnitValue.Standard and S.UnitValue.Standard > S.UnitValue.Routine)
end

-- v0.4 M1: skimming at a live dropoff: the units kept become goods, the grudge remembers, and a
-- caught skim is paid short and costs reputation.
local function skimTests(services, player)
	local Jobs, Economy, Rep, GoodsService, Heat = services.JobService, services.EconomyService, services.ReputationService, services.GoodsService, services.HeatService
	local Analytics = require(ServerScriptService.Server.Analytics)
	local data = services.PlayerDataService.get(player)
	local savedGoods = table.clone(data.goods)
	local savedGrudges = data.grudges
	local savedRep = Rep.get(player, "marlow")
	data.grudges = {}
	Jobs.debugFail(player)
	Heat.clear(player)
	-- a rival's bonus would muddle the payout checks (the retaliation tests cover it)
	services.RetaliationService.debugSetRivalChance(0)

	for _, contract in Jobs.debugBoard() do
		local tier
		for _, t in Config.Jobs.Tiers do
			if t.Name == contract.tier then
				tier = t
			end
		end
		check(`board jobs come in units ({contract.tier})`, tier and contract.units and contract.units >= tier.Units[1] and contract.units <= tier.Units[2], contract.units)
	end

	local function startJob()
		local contract = Jobs.debugBoardWithTerms("disclosed", "marlow")
		Jobs.debugSetDebt(player, "marlow", 0)
		Jobs.debugAccept(player, contract.id)
		Jobs.debugSetScam(player, false)
		Jobs.debugLoad(player)
		for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(player, part.Position)
			end
		end
		task.wait(0.2)
		return contract
	end
	local function goodsKey(contract)
		local good = Goods.forCargo(contract.cargo)
		return Goods.key(good.id, if Skim.isHot(contract.risk) then "hot" else "clean", Goods.skimWorth(Jobs.worth(contract), contract.units))
	end

	-- bad answers at the handover change nothing
	local contract = startJob()
	local units = contract.units
	local bad = Jobs.debugAnswerHandover(player, 0) or Jobs.debugAnswerHandover(player, units + 1)
		or Jobs.debugAnswerHandover(player, 1.5) or Jobs.debugAnswerHandover(player, "all")
	check("bad handover answers are refused", not bad and Jobs.debugActive(player) ~= nil)

	-- an unnoticed skim: paid in full, the units kept are goods, remembered but no grudge
	Rep.add(player, "marlow", 20 - Rep.get(player, "marlow"))
	local cash = Economy.balance(player, "dirty")
	local function lastSkim()
		local events = Analytics.debugRecent("skim")
		return events[#events]
	end
	local skimBefore = lastSkim()
	local result = Jobs.debugHandOver(player, units - 2, false)
	check("an unnoticed skim is delivered", result and result.kept == 2 and not result.noticed and Jobs.debugActive(player) == nil)
	check("and paid in full", Economy.balance(player, "dirty") == cash + contract.payout, Economy.balance(player, "dirty") - cash)
	check("the units kept are goods for the fence", GoodsService.count(player, goodsKey(contract)) == 2, goodsKey(contract))
	local _, _, each = Goods.parse(goodsKey(contract))
	check("each worth more than its share of the pay", each and each > contract.payout / units * 1.2, each)
	check("hot ones show on the HUD", not Skim.isHot(contract.risk) or player:GetAttribute("HotGoods") >= 2)
	local grudge = data.grudges.marlow
	check("the syndicate remembers the skim", grudge and #grudge.skims == 1 and grudge.skims[1].units == 2 and not grudge.skims[1].caught)
	check("but holds no grudge yet", grudge and grudge.level == 0)
	check("reputation still goes up", Rep.get(player, "marlow") > 20)
	check("the skim is logged", lastSkim() ~= skimBefore and lastSkim().value == 2 and lastSkim().fields[2] == "unnoticed")
	task.wait(3)

	-- the next skim is likelier to be noticed (they've seen it before)
	contract = startJob()
	units = contract.units
	local rep = Rep.get(player, "marlow")
	local fresh = Skim.noticeChance(1, units, Syndicates.get("marlow").vengefulness, 0, rep)
	cash = Economy.balance(player, "dirty")
	result = Jobs.debugHandOver(player, units - 1, true)
	check("skimming again is likelier to be noticed", result and result.chance > fresh, result and result.chance)
	check("a caught skim is paid only for what was handed over", Economy.balance(player, "dirty") == cash + math.floor(contract.payout * (units - 1) / units), Economy.balance(player, "dirty") - cash)
	check("and costs reputation", Rep.get(player, "marlow") < rep)
	grudge = data.grudges.marlow
	check("and raises the grudge", grudge and grudge.level >= 1 -- (a unit of a small job is a bigger share: level 2)
		and grudge.level == Retaliation.levelFor(grudge.score) and grudge.skims[2].caught, grudge and grudge.level)
	check("the kept unit is still theirs", GoodsService.count(player, goodsKey(contract)) >= 1)
	task.wait(3)

	-- a full handover through the real answer path: paid at once, nothing kept
	contract = startJob()
	cash = Economy.balance(player, "dirty")
	check("a full handover is accepted", Jobs.debugAnswerHandover(player, contract.units))
	check("and paid at once", Jobs.debugActive(player) == nil and Economy.balance(player, "dirty") == cash + contract.payout and not Jobs.debugPendingSkim(player))
	check("it isn't a skim", #data.grudges.marlow.skims == 2)
	task.wait(3)

	-- a live caught skim: the collector reacts before the outcome lands
	contract = startJob()
	rep = Rep.get(player, "marlow")
	result = Jobs.debugHandOver(player, contract.units - 1, true, true)
	check("a skim waits on the collector's reaction", result and Jobs.debugPendingSkim(player) and Rep.get(player, "marlow") == rep)
	local marks = {}
	local landed = waitFor(Skim.duration(result.beats) + Config.Skim.MaxWaitForCrate + 3, function()
		local mark = Collectors.debugMark(contract.dropoffName)
		if mark and mark ~= "" then
			marks[mark] = true
		end
		return not Jobs.debugPendingSkim(player)
	end)
	check("then lands", landed and Rep.get(player, "marlow") < rep)
	check("the collector recounts and looks before it does", marks["?"] and marks["!"], next(marks))
	check("and their mark clears afterwards", Collectors.debugMark(contract.dropoffName) == "" or Collectors.debugMark(contract.dropoffName) == nil)
	task.wait(3)

	-- put things back
	Jobs.debugSetDebt(player, "marlow", 0)
	Rep.add(player, "marlow", savedRep - Rep.get(player, "marlow"))
	data.grudges = savedGrudges
	table.clear(data.goods)
	for key, n in savedGoods do
		data.goods[key] = n
	end
	GoodsService.take(player, "none", 0)
	Heat.clear(player)
	services.RetaliationService.debugSetRivalChance(nil)
	-- the collectors linger a while after a skim; later tests expect empty dropoffs
	Collectors.debugDismissIdle()
end

-- v0.4 M2: the retaliation ladder and police bribes (pure).
local function retaliationRuleTests()
	local R = Config.Retaliation
	local L = R.Levels
	check("the ladder climbs", #L == 5 and L[1] < L[2] and L[2] < L[3] and L[3] < L[4] and L[4] < L[5])
	check("no grudge, no level", Retaliation.levelFor(0) == 0 and Retaliation.levelFor(L[1] - 1) == 0)
	check("each threshold is its step", Retaliation.levelFor(L[1]) == Retaliation.WARNING and Retaliation.levelFor(L[3]) == Retaliation.SQUAD and Retaliation.levelFor(L[5] + 1000) == Retaliation.BANNED)
	check("dropping below a step", Retaliation.levelFor(Retaliation.below(Retaliation.SQUAD)) == Retaliation.FINE)
	check("vengeful syndicates forgive more slowly", Retaliation.halfLife(0.9) > Retaliation.halfLife(0.2))
	check("a grudge halves over its half-life", math.abs(Retaliation.fade(80, Retaliation.halfLife(0.5), 0.5) - 40) < 0.01)
	check("and wears away to nothing", Retaliation.fade(10, Retaliation.halfLife(0.5) * 20, 0.5) == 0 and Retaliation.fade(10, 0, 0.5) == 10)
	check("vengeful syndicates climb faster", Retaliation.caughtScore(0.2, 0.9) > Retaliation.caughtScore(0.2, 0.2))
	check("greed climbs faster", Retaliation.caughtScore(0.5, 0.5) > Retaliation.caughtScore(0.1, 0.5))
	check("one careful skim caught by Saltline is just a warning", Retaliation.levelFor(Retaliation.caughtScore(1 / 6, 0.2)) == Retaliation.WARNING)
	check("one greedy skim caught by the Marlows is a fine at once", Retaliation.levelFor(Retaliation.caughtScore(0.5, 0.9)) == Retaliation.FINE)
	check("fines and bounties have a floor", Retaliation.fine(0) == R.FineMin and Retaliation.bounty(0) == R.BountyMin)
	check("a bounty costs more than a fine", Retaliation.bounty(1000) > Retaliation.fine(1000))
	check("rivals pay a share", Retaliation.rivalBonus(1000) == math.floor(1000 * R.RivalShare / 10 + 0.5) * 10)
	local function list(t)
		return table.concat(t, ",")
	end
	check("the steps climbed", list(Retaliation.steps(0, 3)) == "1,2,3" and list(Retaliation.steps(2, 4)) == "3,4" and #Retaliation.steps(3, 1) == 0)
	local now = os.time()
	local g = { level = 0, score = 0, at = now, skims = {}, bounty = 0, banned = false }
	check("no grudge, no squad", Retaliation.squadDue(g, now) == nil and not Retaliation.blocks(g))
	g.score = L[3]
	check("a squad at the squad level", Retaliation.squadDue(g, now) == "squad")
	g.squadAt = now - 5
	check("but not again so soon", Retaliation.squadDue(g, now) == nil and Retaliation.squadDue(g, now + R.SquadCooldown) == "squad")
	g.bounty = 2000
	check("hunters while a bounty's open", Retaliation.squadDue(g, now + R.SquadCooldown) == "bounty" and Retaliation.blocks(g))
	g.bounty, g.score, g.banned = 0, 0, true
	check("a ban blocks work but sends nobody once it's cooled", Retaliation.blocks(g) and Retaliation.squadDue(g, now + R.SquadCooldown) == nil)
	check("no grudge record blocks nothing", not Retaliation.blocks(nil))
	local h = { level = 0, score = 80, at = now - Retaliation.halfLife(0.5), skims = {}, bounty = 0, banned = false }
	check("update fades a grudge for the time since", math.abs(Retaliation.update(h, now, 0.5) - Retaliation.levelFor(40)) == 0 and math.abs(h.score - 40) < 0.5 and h.at == now, h.score)
	local rivalsOk = true
	for _, syndicate in Syndicates.List do
		rivalsOk = rivalsOk and #syndicate.rivals > 0
		for _, rivalId in syndicate.rivals do
			rivalsOk = rivalsOk and rivalId ~= syndicate.id and Syndicates.get(rivalId) ~= nil
		end
	end
	check("every syndicate has rivals", rivalsOk)

	local B = Config.Bribe
	check("a bribe costs more the hotter you are", Bribe.price(60, false) > Bribe.price(10, false))
	check("and more in a chase", Bribe.price(30, true) > Bribe.price(30, false))
	check("prices are round", Bribe.price(37, false) % B.RoundTo == 0 and Bribe.price(0, false) >= B.RoundTo)
	check("bent cops take it more often", Bribe.acceptChance(true, false) > Bribe.acceptChance(false, false))
	check("nobody likes a bribe mid-chase", Bribe.acceptChance(true, true) < Bribe.acceptChance(true, false))
	check("odds stay odds", Bribe.acceptChance(false, true) >= 0 and Bribe.acceptChance(true, false) <= 1)
	check("you can tell a bent cop", Bribe.demeanor(true) ~= Bribe.demeanor(false))
end

-- v0.4 M2: the ladder on a live player: a warning, a fine, a bounty, hit squads escaped and
-- caught, hunters, a ban, fading, and rivals.
local function retaliationTests(services, player)
	local R, Economy, Jobs, Rep = services.RetaliationService, services.EconomyService, services.JobService, services.ReputationService
	local L = Config.Retaliation.Levels
	local data = services.PlayerDataService.get(player)
	local saved = { grudges = data.grudges, debt = data.debts.marlow, saltDebt = data.debts.saltline, dirty = Economy.balance(player, "dirty"), clean = Economy.balance(player, "clean"), rep = Rep.get(player, "ridgeback") }
	data.grudges = {}
	data.debts.marlow = nil
	Jobs.debugFail(player)
	local function setCash(currency, amount)
		Economy.take(player, currency, Economy.balance(player, currency), "test")
		if amount > 0 then
			Economy.grant(player, currency, amount, "test")
		end
	end

	R.debugSetScore(player, "marlow", L[1])
	local g = R.debugGrudge(player, "marlow")
	check("a little grudge is a warning call", g and g.level == Retaliation.WARNING and (data.debts.marlow or 0) == 0)
	R.debugSetScore(player, "marlow", L[2], 300)
	check("then a fine, owed like a debt", g.level == Retaliation.FINE and data.debts.marlow == Retaliation.fine(300), data.debts.marlow)
	R.debugSetScore(player, "marlow", L[4], 300)
	check("straight on up to a bounty", g.level == Retaliation.BOUNTY and g.bounty == Retaliation.bounty(300), g.bounty)
	check("and the squad's due soon after the call", g.squadAt and Retaliation.squadDue(g, os.time() + Config.Retaliation.SquadFirstDelay) == "bounty")
	local contract = Jobs.debugBoardWithTerms("disclosed", "marlow")
	check("no work from them while there's a bounty", contract and not Jobs.debugCanTake(player, contract) and R.blocks(player, "marlow"))
	local view = R.view(player)
	check("the phone shows it", #view == 1 and view[1].syndicateId == "marlow" and view[1].bounty == g.bounty and view[1].stage == "bounty")
	setCash("dirty", 0)
	check("paying it off needs the cash", not R.settle(player, "marlow") and g.bounty > 0)
	setCash("dirty", g.bounty + 100)
	check("paying it off", R.settle(player, "marlow") and g.bounty == 0 and Economy.balance(player, "dirty") == 100)
	check("calls off the grudge to below the squad", g.level < Retaliation.SQUAD and not R.blocks(player, "marlow")
		and Jobs.debugCanTake(player, contract) == Reputation.canTake(Rep.get(player, "marlow"), contract.tier))
	check("bad settle requests are refused", not R.settle(player, 42) and not R.settle(player, "saltline"))

	-- a hit squad: shot out
	R.debugSetScore(player, "marlow", L[3] + 1, 300)
	local car = R.debugDispatch(player, "marlow", "squad")
	check("a hit squad comes out", car ~= nil and car:GetAttribute("HitSquad") == "marlow" and player:GetAttribute("HuntedBy") == "marlow")
	check("one squad at a time", R.debugDispatch(player, "marlow", "squad") == nil)
	if car then
		for _ = 1, Config.Retaliation.SquadHealth do
			services.CombatService.debugCarHit(car, player)
		end
	end
	check("shooting out their car ends it", waitFor(2, function()
		return R.debugSquad(player) == nil
	end) and player:GetAttribute("HuntedBy") == nil)

	-- a hit squad: caught
	setCash("dirty", 1000)
	R.debugDispatch(player, "marlow", "squad")
	R.debugCatch(player)
	check("caught by the squad: they take a share of the cash", Economy.balance(player, "dirty") == 1000 - math.floor(1000 * Config.Retaliation.RobShare), Economy.balance(player, "dirty"))
	check("and call it settled", R.debugSquad(player) == nil and g.level < Retaliation.SQUAD and g.score <= Retaliation.below(Retaliation.SQUAD))
	check("for a while", Retaliation.squadDue(g, os.time()) == nil)

	-- bounty hunters collect
	R.debugSetScore(player, "marlow", L[4], 300)
	local bounty = g.bounty
	setCash("dirty", 500)
	setCash("clean", bounty)
	R.debugDispatch(player, "marlow", "bounty")
	R.debugCatch(player)
	check("hunters collect the bounty, cash first, then the bank", g.bounty == 0 and Economy.balance(player, "dirty") == 0 and Economy.balance(player, "clean") == 500, Economy.balance(player, "clean"))

	-- a ban
	R.debugSetScore(player, "marlow", L[5])
	check("too far, and they're done with you", g.banned and g.level == Retaliation.BANNED and R.blocks(player, "marlow"))
	R.debugSetScore(player, "marlow", 0)
	check("for good", g.banned and g.level == Retaliation.BANNED and R.blocks(player, "marlow"))
	contract = Jobs.debugBoardWithTerms("disclosed", "marlow")
	check("no more work from them", contract and not Jobs.debugCanTake(player, contract))

	-- fading
	R.debugSetScore(player, "saltline", 60)
	local s = R.debugGrudge(player, "saltline")
	s.at = os.time() - Retaliation.halfLife(Syndicates.get("saltline").vengefulness)
	R.debugTick()
	check("grudges fade with time", math.abs(s.score - 30) < 1 and s.level == Retaliation.levelFor(s.score), s.score)

	-- rivals
	R.debugSetRivalChance(1)
	setCash("dirty", 0)
	local repBefore = Rep.get(player, "ridgeback")
	R.caught(player, "marlow", 0.2, 500)
	check("a rival pays when a skim on its enemy comes out", Economy.balance(player, "dirty") == Retaliation.rivalBonus(500) and Rep.get(player, "ridgeback") == repBefore + Config.Retaliation.RivalRep, Economy.balance(player, "dirty"))
	R.debugSetRivalChance(0)
	R.caught(player, "marlow", 0.2, 500)
	check("but not always", Economy.balance(player, "dirty") == Retaliation.rivalBonus(500))
	R.debugSetRivalChance(nil)

	-- put things back
	R.debugEndSquad(player)
	data.grudges = saved.grudges
	data.debts.marlow = saved.debt
	data.debts.saltline = saved.saltDebt
	setCash("dirty", saved.dirty)
	setCash("clean", saved.clean)
	Rep.add(player, "ridgeback", saved.rep - Rep.get(player, "ridgeback"))
end

-- v0.4 M2: bribing a patrol that's tailing or chasing the player.
local function bribeTests(services, player)
	local Police, Heat, Economy, Ev = services.PoliceService, services.HeatService, services.EconomyService, services.EvidenceService
	local savedDirty = Economy.balance(player, "dirty")
	Economy.grant(player, "dirty", 20000, "test")
	Police.debugReset(player)
	Heat.clear(player)
	Ev.debugClear(player)

	Heat.add(player, 20)
	local price = Bribe.price(Heat.getHeat(player), false)
	local cash = Economy.balance(player, "dirty")
	local outcome, car = Police.debugBribe(player, false, true)
	check("a tailing cop takes the money", outcome == "taken", outcome)
	check("for the asking price", Economy.balance(player, "dirty") == cash - price, cash - Economy.balance(player, "dirty"))
	check("and forgets they saw you", Heat.getHeat(player) < 1 and not Heat.isWanted(player))
	check("no second offer this encounter", car and not (Police.debugBribePrompt(car)))
	Police.debugReset(player)
	Heat.clear(player)

	Heat.add(player, 20)
	cash = Economy.balance(player, "dirty")
	outcome = Police.debugBribe(player, false, false)
	check("a straight cop turns it down", outcome == "refused", outcome)
	check("you keep your money", Economy.balance(player, "dirty") == cash)
	check("but now it's a chase", Heat.isWanted(player))
	check("and it's on file", #piecesOf(services, player, "bribe") == 1)
	Police.debugReset(player)
	Heat.clear(player)
	Ev.debugClear(player)

	cash = Economy.balance(player, "dirty")
	outcome = Police.debugBribe(player, true, true)
	check("a chasing cop can be bought too", outcome == "taken" and not Heat.isWanted(player), outcome)
	check("at chase prices", cash - Economy.balance(player, "dirty") >= Bribe.price(0, true))
	check("and it isn't an escape on file", #piecesOf(services, player, "escape") == 0)
	Police.debugReset(player)
	Heat.clear(player)

	Economy.take(player, "dirty", Economy.balance(player, "dirty"), "test")
	Heat.add(player, 10)
	outcome = Police.debugBribe(player, false, true)
	check("no cash, no bribe", outcome == "broke", outcome)

	Police.debugReset(player)
	Heat.clear(player)
	Ev.debugClear(player)
	Economy.grant(player, "dirty", savedDirty, "test")
end

-- Polish before v0.4 M3: the leaderboard, the gear switches in Settings, and cars knocking
-- people down.
local function polishTests(services, player)
	local data = services.PlayerDataService.get(player)
	local stats = player:FindFirstChild("leaderstats")
	check("the leaderboard shows contracts, the bounty and the rank", stats ~= nil and stats:FindFirstChild("Contracts") ~= nil and stats:FindFirstChild("Bounty") ~= nil and stats:FindFirstChild("Rank") ~= nil)
	if stats then
		local Bounty = services.BountyService
		Bounty.refresh(player)
		check("the bounty is the player's net worth", stats.Bounty.Value == Bounty.netWorth(data) and stats.Bounty.Value >= data.dirtyCash + data.cleanCash - 1e6, stats.Bounty.Value)
		local worth = Bounty.netWorth(data)
		services.EconomyService.grant(player, "dirty", 500, "test")
		check("it rises with their cash", Bounty.netWorth(data) == worth + 500 or worth == 0)
		services.EconomyService.take(player, "dirty", 500, "test")
		check("the rank is there for the chat", player:GetAttribute("Rank") == data.rank)
		local held = services.ProgressionService.rank(player)
		check("the leaderboard names the rank", stats.Rank.Value == held.Name, stats.Rank.Value)
		local before = data.contractsDone
		services.ProgressionService.contractDone(player)
		check("a delivered contract counts", data.contractsDone == before + 1 and stats.Contracts.Value == before + 1)
		data.contractsDone = before
		stats.Contracts.Value = before
	end

	-- the showroom: a model of everything sold, and stats that rate it from 1 to 5
	local Stats = require(ReplicatedStorage.Shared.VehicleStats)
	local stock = ReplicatedStorage:FindFirstChild("Showroom")
	local function rated(vehicleType: string, mods): { [string]: any }
		local by = {}
		for _, stat in Stats.of(vehicleType, mods) do
			by[stat.id] = stat
		end
		return by
	end
	for _, vehicleType in { "Sedan", "Van", "Kestrel", "Seraph", "Voltaic", "Boat", "Plane" } do
		local model = stock and stock:FindFirstChild(vehicleType)
		local loose = 0
		for _, d in if model then model:GetDescendants() else {} do
			loose += if (d:IsA("BasePart") and (not d.Anchored or d.CanCollide)) or d:IsA("Constraint") or d:IsA("LuaSourceContainer") then 1 else 0
		end
		check(`the {vehicleType} is in the showroom, only to look at`, model ~= nil and #model:GetChildren() > 5 and loose == 0, loose)
		local fine = true
		for _, stat in Stats.of(vehicleType) do
			fine = fine and stat.bars >= 1 and stat.bars <= 5 and stat.bars % 1 == 0 and stat.text ~= ""
		end
		check(`the {vehicleType}'s stats rate it`, fine and #Stats.of(vehicleType) >= 5)
	end
	check("a supercar rates over a sedan", rated("Voltaic").speed.bars > rated("Sedan").speed.bars and rated("Voltaic").grip.bars > rated("Van").grip.bars)
	check("a part shows in the stats", rated("Sedan", { brakes = true }).brakes.bars > rated("Sedan").brakes.bars and rated("Sedan", { offroad = true }).offroad.bars > rated("Sedan").offroad.bars)
	local swapped = Stats.with({ sports = true, boost = true }, "offroad")
	check("and new tires replace the others there too", swapped.offroad and swapped.boost and not swapped.sports)

	local S = services.SettingsService
	check("gear switches start on", S.enabled(player, "scanner") and S.enabled(player, "compartment"))
	check("switches only take on or off", not S.set(player, "scanner", "no") and not S.set(player, "volume", true))
	local hadCompartment = data.inventory.compartment
	data.inventory.compartment = 1
	check("switching the compartment off", S.set(player, "compartment", false) and not S.enabled(player, "compartment") and not services.MarketService.debugCovered(player))
	check("and the scanner", S.set(player, "scanner", false) and not S.enabled(player, "scanner"))
	S.set(player, "compartment", true)
	S.set(player, "scanner", true)
	data.inventory.compartment = hadCompartment

	-- the GPS's places, published for every client
	local places = game:GetService("ReplicatedStorage"):FindFirstChild("GpsPlaces")
	local kinds = {}
	for _, value in (if places then places:GetChildren() else {}) do
		kinds[value:GetAttribute("Kind")] = (kinds[value:GetAttribute("Kind")] or 0) + 1
	end
	check("the GPS knows the places worth driving to", places ~= nil and kinds.gas == 3 and kinds.bank == 1 and kinds.police == 1 and kinds.jail == 1
		and (kinds.market or 0) >= 4 and kinds.dealer == 2 and kinds.garage == 2 and kinds.motel == 1, kinds.gas)

	local I = services.ImpactService
	check("a slow car doesn't hurt", I.damageFor(Config.Impact.KnockSpeed - 1) == 0)
	check("a faster one hurts more, up to a limit", I.damageFor(60) > I.damageFor(30) and I.damageFor(1000) == Config.Impact.DamageMax)
	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(player)
	I.debugReset(player)
	humanoid.Health = humanoid.MaxHealth
	-- a car coming at the player from just behind (held in place, so only its speed counts: a
	-- real one would shove the player off somewhere if the check missed)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local car = services.VehicleService.spawn("Sedan", Color3.new(0.5, 0.5, 0.5), CFrame.lookAt(root.Position - look * 5, root.Position))
	local chassis = car.PrimaryPart
	for _, p in car:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
		end
	end
	local knocked = waitFor(1, function()
		if chassis.Parent then
			chassis.AssemblyLinearVelocity = look * 40
		end
		return humanoid.Health < humanoid.MaxHealth
	end)
	check("a car running into someone knocks them down", knocked and humanoid.Health <= humanoid.MaxHealth - Config.Impact.DamageMin, humanoid.Health)
	local after = humanoid.Health
	task.wait(0.3)
	check("once, not every frame", humanoid.Health == after)
	car:Destroy()
	I.debugReset(player)
	humanoid.Health = humanoid.MaxHealth
	task.wait(Config.Impact.DownSeconds + 0.3)
end

-- v0.4 M3: vendor trust (pure).
local function vendorRuleTests()
	local W = Config.VendorTrust.BadOutcomeWeights
	local total = W.short + W.dud + W.noShow
	local dudRoll = (W.short + W.dud / 2) / total
	local noShowRoll = (W.short + W.dud + W.noShow / 2) / total
	check("a reliable pickup goes as ordered", select(2, Vendors.roll(1, 3, true, 0.5, 0.5)) == 3 and (Vendors.roll(1, 3, true, 0.5, 0.5)) == "full")
	local outcome, handed = Vendors.roll(0, 2, true, 0.99, 0)
	check("a short pickup hands over part of it", outcome == "short" and handed == 1, handed)
	check("short on one is nothing", select(2, Vendors.roll(0, 1, true, 0.99, 0)) == 0)
	check("duds come in full", (Vendors.roll(0, 2, true, 0.99, dudRoll)) == "dud" and select(2, Vendors.roll(0, 2, true, 0.99, dudRoll)) == 2)
	check("gear that isn't used up can't be a dud", (Vendors.roll(0, 2, false, 0.99, dudRoll)) == "short")
	check("or the vendor doesn't show", (Vendors.roll(0, 2, true, 0.99, noShowRoll)) == "noShow")
	check("trusted vendors are rarely trouble", Vendors.reliability("Alley off Sixth") > 0.9 and Vendors.reliability("Old Mill turnout") < 0.7)
	check("an honest rumor about a good vendor is good", Vendors.rumor(0.97, true) == Vendors.rumor(0.6, false))
	check("and about a bad one, bad", Vendors.rumor(0.6, true) ~= Vendors.rumor(0.97, true) and Vendors.rumor(0.97, false) ~= Vendors.rumor(0.97, true))
	check("no history, no verdict", Vendors.historyText(nil) == "You haven't bought here yet")
	local record = { orders = 0, shorted = 0, duds = 0, noShows = 0, at = 0 }
	Vendors.note(record, "full", 5)
	Vendors.note(record, "short", 6)
	Vendors.note(record, "noShow", 7)
	check("the record keeps count", record.orders == 2 and record.shorted == 1 and record.noShows == 1 and record.at == 7)
	check("and says how it went", Vendors.historyText(record) == "2 pickups: 1 short, 1 no-show", Vendors.historyText(record))
	check("a clean record says so", Vendors.historyText({ orders = 3, shorted = 0, duds = 0, noShows = 0, at = 0 }) == "3 pickups, all good")
	local T = Config.VendorTrust.Tell
	check("a vendor about to burn you usually looks jumpy", Vendors.nervous(0.97, true, T.Chance - 0.01) and not Vendors.nervous(0.97, true, T.Chance + 0.01))
	check("a trusted vendor on a good pickup never does", not Vendors.nervous(0.97, false, 0))
	check("a shady one sometimes does anyway", Vendors.nervous(0.6, false, T.FalseAlarm - 0.01) and not Vendors.nervous(0.6, false, T.FalseAlarm + 0.01))
	check("so a jumpy vendor is a warning, not proof", T.FalseAlarm > 0 and T.Chance < 1)
	check("each kind of line has some to pick from", #Vendors.Lines.nervous > 1 and #Vendors.Lines.calm > 1 and Vendors.line("calm", 0.999) == Vendors.Lines.calm[#Vendors.Lines.calm] and Vendors.line("nervous", 0) == Vendors.Lines.nervous[1])
	check("one vendor is a scammer", Vendors.scamChance("Fish market") == Config.VendorTrust.ScamChance and Vendors.scamChance("Alley off Sixth") == 0)
	check("an honest rumor warns about them", Vendors.rumor(0.7, true, true) ~= Vendors.rumor(0.7, true) and string.find(Vendors.rumor(0.7, true, true), "never see them") ~= nil)
	check("a false one says they're solid", Vendors.rumor(0.7, false, true) == Vendors.rumor(0.97, true))
	local scammed = { orders = 0, shorted = 0, duds = 0, noShows = 0, at = 0 }
	Vendors.note(scammed, "scam", 9)
	check("a scam goes on the record, not as a pickup", scammed.scams == 1 and scammed.orders == 0 and scammed.at == 9)
	check("and says so", string.find(Vendors.historyText(scammed), "ran off with your money once") ~= nil, Vendors.historyText(scammed))
	check("old records without scams still read", Vendors.historyText({ orders = 2, shorted = 1, duds = 0, noShows = 0, at = 0 }) == "2 pickups: 1 short")
	local R = Config.VendorTrust.Refund
	check("a trusted vendor always pays you back", Vendors.refund(0.97, 0.999, 0) == "refund")
	check("others as often as they're reliable", Vendors.refund(0.6, 0.59, 0) == "refund" and Vendors.refund(0.6, 0.61, 0.99) == "refuse")
	check("and some make a scene", Vendors.refund(0.6, 0.61, R.SceneChance - 0.01) == "scene")
	local codes = ContactLinesModule.Collector
	check("impostors have their tells", #codes.impostorOpen > 0 and #codes.impostorWrong > 0 and #codes.impostorDodge > 0 and #codes.impostorNervous > 0)
end

-- v0.4 M3: code words at a live dropoff: the phone names the collector, an impostor gets the
-- word wrong, handing them the cargo loses it, turning them away brings the real one, and asking
-- the real one every time annoys them.
local function codeWordTests(services, player)
	local Jobs, Rep, Economy = services.JobService, services.ReputationService, services.EconomyService
	local CW = Config.CodeWords
	local savedRep = Rep.get(player, "saltline")
	Jobs.debugFail(player)
	Jobs.debugResetAsks(player)
	local function startJob(impostor)
		local contract = Jobs.debugBoardWithTerms("disclosed", "saltline")
		Jobs.debugSetDebt(player, "saltline", 0)
		Jobs.debugAccept(player, contract.id)
		Jobs.debugSetScam(player, false)
		Jobs.debugForceImpostor(player, impostor)
		Jobs.debugLoad(player)
		for _, part in game:GetService("CollectionService"):GetTagged(Config.Tags.Dropoff) do
			if part.Name == contract.dropoffName then
				teleport(player, part.Position)
			end
		end
		task.wait(0.2)
		return contract
	end
	Rep.add(player, "saltline", 30 - Rep.get(player, "saltline"))

	-- an impostor
	local contract = startJob(true)
	local impostor, word = Jobs.debugCodeWords(player)
	check("now and then someone else is waiting", impostor ~= nil and impostor ~= Collectors.nameFor(contract.dropoffName) and Collectors.impostorOf(player) ~= nil)
	check("and the real collector isn't there yet", Collectors.debugAt(contract.dropoffName) == nil)
	Jobs.debugTalkTo(player, true)
	local reply = Jobs.debugHandoverAction(player, "ask")
	check("an impostor doesn't know the word", reply and reply.kind == "suspicious" and not string.find(reply.line, `"{word}"`, 1, true), reply and reply.line)
	local rep, cash = Rep.get(player, "saltline"), Economy.balance(player, "dirty")
	check("but takes the cargo all the same", Jobs.debugAnswerHandover(player, contract.units))
	check("and it's gone: no pay, and reputation lost", Jobs.debugActive(player) == nil and Economy.balance(player, "dirty") == cash and Rep.get(player, "saltline") < rep)
	check("and the impostor's gone too", Collectors.impostorOf(player) == nil)
	task.wait(1)

	-- spotting one
	contract = startJob(true)
	_, word = Jobs.debugCodeWords(player)
	Jobs.debugTalkTo(player, true)
	rep = Rep.get(player, "saltline")
	reply = Jobs.debugHandoverAction(player, "refuse")
	check("turned away, an impostor runs", reply and reply.kind == "fled" and reply.close and Collectors.impostorOf(player) == nil)
	check("good eye", Rep.get(player, "saltline") == rep + CW.CaughtImpostorRep and Jobs.debugActive(player) ~= nil)
	check("and the real collector turns up", waitFor(CW.RealArriveSeconds + 3, function()
		return Collectors.debugAt(contract.dropoffName) ~= nil
	end))
	Jobs.debugTalkTo(player, false)
	reply = Jobs.debugHandoverAction(player, "ask")
	check("the real one knows the word", reply and reply.kind == "word" and string.find(reply.line, `"{word}"`, 1, true) ~= nil, reply and reply.line)
	reply = Jobs.debugHandoverAction(player, "ask")
	rep = Rep.get(player, "saltline")
	reply = Jobs.debugHandoverAction(player, "ask")
	check("but asking every time gets insulting", reply and reply.kind == "annoyed" and Rep.get(player, "saltline") == rep + CW.AskAnnoyRep)
	rep = Rep.get(player, "saltline")
	reply = Jobs.debugHandoverAction(player, "refuse")
	check("turning away the real one costs more", reply and reply.kind == "refused" and Rep.get(player, "saltline") == rep + CW.RefuseRealRep and Jobs.debugActive(player) ~= nil)
	cash = Economy.balance(player, "dirty")
	Jobs.debugTalkTo(player, false)
	check("the job still goes through after", Jobs.debugAnswerHandover(player, contract.units) and Economy.balance(player, "dirty") == cash + contract.payout)
	check("bad handover actions are refused", Jobs.debugHandoverAction(player, "dance") == nil)
	task.wait(1)

	Jobs.debugResetAsks(player)
	Jobs.debugSetDebt(player, "saltline", 0)
	Rep.add(player, "saltline", savedRep - Rep.get(player, "saltline"))
	Collectors.debugDismissIdle()
end

-- v0.4 M3: vendor trust at a live vendor: short pickups, no-shows, duds, picking a vendor, and
-- the Market app's rumors and history.
local function vendorTrustTests(services, player)
	local M, Economy = services.MarketService, services.EconomyService
	local data = services.PlayerDataService.get(player)
	local saved = { inventory = table.clone(data.inventory), orders = table.clone(data.orders), trust = data.vendorTrust }
	data.vendorTrust = {}
	table.clear(data.orders)
	M.debugReset(player, true)
	local spots = game:GetService("CollectionService"):GetTagged(Config.Tags.Vendor)
	local spot = spots[1]
	local other = spots[2]
	local name = spot.Name
	teleport(player, spot.Position + Vector3.new(0, 3, 4))
	task.wait(0.2)
	local function order(item, count)
		table.insert(data.orders, { item = item, count = count, vendor = name, at = os.time() })
	end
	-- a patrol happening by the vendor would stop them dealing; these checks aren't about that
	local function collect()
		services.HeatService.clear(player)
		services.PoliceService.debugReset(player)
		return M.collect(player, name)
	end

	data.inventory.plates = nil
	order("plates", 2)
	M.debugVendorOutcome(player, "short")
	local ok, handed, note = collect()
	check("a short pickup hands over less", ok and handed == 1 and note ~= nil and data.inventory.plates == 1, handed)
	check("and goes on the record", data.vendorTrust[name] and data.vendorTrust[name].shorted == 1 and data.vendorTrust[name].orders == 1)

	order("plates", 1)
	M.debugVendorOutcome(player, "noShow")
	ok = collect()
	check("a no-show hands over nothing", not ok and #data.orders == 1 and data.vendorTrust[name].noShows == 1)
	check("and they're not around for a while", not (collect()))
	M.debugVendorsBack(player)
	M.debugVendorOutcome(player, "full")
	ok, handed = collect()
	check("later they hand it over", ok and handed == 1 and data.inventory.plates == 2)

	data.inventory.plates = nil
	order("plates", 1)
	M.debugVendorOutcome(player, "dud")
	ok, handed = collect()
	local dudKey = `plates:dud@{name}`
	check("a dud looks like the real thing", ok and handed == 1 and data.inventory[dudKey] == 1 and data.inventory.plates == nil)
	local item
	for _, i in M.view(player).items do
		if i.id == "plates" then
			item = i
		end
	end
	check("the Market counts it as owned", item and item.owned == 1)
	services.HeatService.add(player, 10)
	services.PoliceService.debugReset(player)
	local used, why = M.use(player, "plates")
	check("until it's used: it does nothing", not used and typeof(why) == "string" and string.find(why, "Junk") ~= nil and data.inventory[dudKey] == nil, why)
	check("and the dud goes on the record", data.vendorTrust[name].duds == 1)
	services.HeatService.clear(player)

	-- picking the vendor
	Economy.grant(player, "dirty", 5000, "test")
	M.debugReset(player, true)
	local bought, vendor = M.buy(player, "burner", 1, nil, other.Name)
	check("orders go to the vendor the player picks", bought and vendor == other.Name and data.orders[#data.orders].vendor == other.Name, vendor)
	local view = M.view(player)
	local mine, nearest = nil, 0
	for _, v in view.vendors do
		if v.name == name then
			mine = v
		end
		nearest += if v.nearest then 1 else 0
	end
	check("the Market lists every vendor", #view.vendors == #spots and nearest == 1)
	check("with the player's own history", mine and string.find(mine.history, "short") ~= nil and string.find(mine.history, "dud") ~= nil, mine and mine.history)
	local honest = M.debugRumor(name)
	M.debugRumor(name, true)
	local trueSay = Vendors.rumor(Vendors.reliability(name), true, Vendors.scamChance(name) > 0)
	check("and what the street says", mine and (mine.rumor == trueSay or not honest))
	M.debugRumor(name, honest)

	-- in person: the vendor's tell, settled with the pickup
	local function nervousLine(line)
		return table.find(Vendors.Lines.nervous, line) ~= nil
	end
	M.debugForgetPlans(player)
	M.debugVendorsBack(player)
	data.inventory.plates = nil
	order("plates", 2)
	M.debugVendorOutcome(player, "short")
	local line, jumpy = M.debugTell(player, name, 0)
	check("a vendor about to short you looks jumpy", jumpy and nervousLine(line), line)
	M.debugVendorOutcome(player, "noShow")
	line, jumpy = M.debugTell(player, name)
	check("one who won't deal today says so", not jumpy and table.find(Vendors.Lines.away, line) ~= nil, line)
	M.debugVendorOutcome(player, "full")
	line, jumpy = M.debugTell(player, name, 0.99)
	check("one handing it all over is calm", not jumpy and table.find(Vendors.Lines.calm, line) ~= nil, line)
	-- (rolled: the tell and the pickup agree, and walking off and back doesn't change either)
	M.debugVendorOutcome(player, nil)
	local first = { M.debugTell(player, name) }
	local same = true
	for _ = 1, 5 do
		local again = { M.debugTell(player, name) }
		same = same and again[1] == first[1] and again[2] == first[2]
	end
	check("coming back gets the same pickup", same)

	-- getting money back: a short pickup leaves a claim; confronting the vendor settles it
	M.debugForgetPlans(player)
	table.clear(data.orders)
	data.inventory.plates = nil
	table.insert(data.orders, { item = "plates", count = 2, vendor = name, at = os.time(), paid = 1400 })
	M.debugVendorOutcome(player, "short")
	collect()
	check("a short pickup leaves the vendor owing what's missing", M.debugOwed(player, name) == 700, M.debugOwed(player, name))
	check("and a prompt to demand it", string.find((player:GetAttribute("RefundAt") :: string?) or "", name, 1, true) ~= nil)
	local cashNow = Economy.balance(player, "dirty")
	M.debugRefundOutcome(player, "refund")
	local how, amount = M.demand(player, name)
	check("a vendor who pays it back pays it all", how == "refund" and amount == 700 and Economy.balance(player, "dirty") == cashNow + 700, how)
	check("and then owes nothing", M.debugOwed(player, name) == 0 and player:GetAttribute("RefundAt") == nil and M.demand(player, name) == nil)

	table.insert(data.orders, { item = "plates", count = 2, vendor = name, at = os.time(), paid = 1400 })
	M.debugVendorOutcome(player, "short")
	collect()
	cashNow = Economy.balance(player, "dirty")
	M.debugRefundOutcome(player, "refuse")
	how = M.demand(player, name)
	check("one who refuses pays nothing, and that's the end of it", how == "refuse" and Economy.balance(player, "dirty") == cashNow and M.debugOwed(player, name) == 0)

	table.insert(data.orders, { item = "plates", count = 2, vendor = name, at = os.time(), paid = 1400 })
	M.debugVendorOutcome(player, "short")
	collect()
	services.HeatService.clear(player)
	M.debugRefundOutcome(player, "scene")
	how = M.demand(player, name)
	check("one who makes a scene brings heat", how == "scene" and services.HeatService.getHeat(player) >= Config.VendorTrust.Refund.Heat)
	services.HeatService.clear(player)
	services.PoliceService.debugReset(player)
	table.insert(data.orders, { item = "plates", count = 2, vendor = name, at = os.time(), paid = 1400 })
	M.debugVendorOutcome(player, "short")
	collect()
	local again, whyNot = M.demand(player, name)
	check("and won't hear another complaint for a while", again == nil and string.find(tostring(whyNot), "last time") ~= nil, whyNot)

	-- a dud found out leaves a claim too
	M.debugForgetPlans(player)
	table.clear(data.orders)
	data.inventory.plates = nil
	data.inventory[`plates:dud@{name}`] = 1
	services.HeatService.add(player, 10)
	services.PoliceService.debugReset(player)
	M.debugReset(player)
	M.use(player, "plates")
	check("a dud that's found out is owed too", M.debugOwed(player, name) > 0, M.debugOwed(player, name))
	services.HeatService.clear(player)

	-- the scammer: takes the money and runs
	M.debugForgetPlans(player)
	table.clear(data.orders)
	order("plates", 1)
	order("burner", 1)
	M.debugVendorOutcome(player, "scam")
	line, jumpy = M.debugTell(player, name, 0)
	check("a vendor about to run looks jumpy too", jumpy and nervousLine(line), line)
	local okScam, why, kind = collect()
	check("a scam hands over nothing", not okScam and kind == "scam" and typeof(why) == "string", why)
	check("and everything waiting there is lost", #data.orders == 0 and data.inventory.plates == nil)
	check("it goes on the record", data.vendorTrust[name] and data.vendorTrust[name].scams == 1)
	check("and you can't demand money from someone who's gone", M.demand(player, name) == nil)
	Economy.grant(player, "dirty", 2000, "test")
	M.debugReset(player, true)
	local cashBefore = Economy.balance(player, "dirty")
	local boughtThere, whyNot = M.buy(player, "plates", 1, nil, name)
	check("then they're gone: no orders there", not boughtThere and Economy.balance(player, "dirty") == cashBefore, whyNot)
	local goneRow
	for _, v in M.view(player).vendors do
		if v.name == name then
			goneRow = v
		end
	end
	check("and the Market says so", goneRow and string.find(goneRow.history, "Gone") ~= nil and not goneRow.nearest, goneRow and goneRow.history)
	M.debugReset(player, true)
	local boughtNear, nearVendor = M.buy(player, "plates", 1)
	check("orders go to someone else instead", boughtNear and nearVendor ~= name, nearVendor)
	M.debugVendorOutcome(player, nil)
	M.debugForgetPlans(player)
	table.clear(data.orders)
	data.inventory.plates = nil
	data.vendorTrust = {}

	data.vendorTrust = saved.trust
	table.clear(data.inventory)
	for k, v in saved.inventory do
		data.inventory[k] = v
	end
	table.clear(data.orders)
	for _, o in saved.orders do
		table.insert(data.orders, o)
	end
	M.debugReset(player, true)
	M.debugVendorsBack(player)
end

-- v0.4 M0: Street Rep and ranks (pure).
local function progressionRuleTests()
	local R = Config.Progression.Ranks
	check("newcomers are couriers", Progression.rankFor(0).Id == "courier")
	check("ranks are in rising order", (function()
		for i = 2, #R do
			if R[i].StreetRep <= R[i - 1].StreetRep then
				return false
			end
		end
		return true
	end)())
	check("each threshold reaches its rank", Progression.rankFor(R[3].StreetRep).Id == R[3].Id and Progression.rankFor(R[3].StreetRep - 1).Id == R[2].Id)
	check("the top rank is the ceiling", Progression.rankFor(10 ^ 9).Id == R[#R].Id and Progression.nextRank(R[#R].Id) == nil)
	check("a rank once reached is kept", Progression.current(0, "hauler").Id == "hauler")
	check("Street Rep can still lift a kept rank", Progression.current(R[4].StreetRep, "runner").Id == R[4].Id)
	check("unknown ranks fall back to courier", Progression.higher(nil, "nonsense") == "courier" and Progression.index("nonsense") == 0)
	check("rank comparisons", Progression.atLeast("hauler", "runner") and not Progression.atLeast("runner", "hauler"))
	check("bigger jobs earn more Street Rep", Progression.gainFor("High-value") > Progression.gainFor("Standard") and Progression.gainFor("Standard") > Progression.gainFor("Routine"))
	check("Street Rep never goes negative", Progression.clamp(-20) == 0)
	check("old reputation seeds Street Rep (losses don't count)", Progression.seed({ saltline = 20, marlow = -10, ridgeback = 5 }) == 25)
end

-- v0.4 M0: old saves move to the new format without losing anything.
local function progressionMigrationTests(services)
	local Data = services.PlayerDataService
	local function oldSave(reputation, runs)
		return {
			schema = 3,
			dirtyCash = 1234,
			cleanCash = 5678,
			inventory = { plates = 2 },
			goods = { ["watch:hot"] = 1 },
			reputation = reputation,
			debts = { marlow = 300 },
			deposits = {},
			evidence = {},
			evidenceAt = os.time(),
			runs = runs,
			convictions = 0,
			streetRep = 0,
			rank = "courier",
		}
	end
	local veteran = oldSave({ saltline = 20, marlow = 12, ridgeback = -6 }, {})
	Data.debugMigrate(veteran)
	check("a veteran's save is brought up to date", veteran.schema >= 4)
	check("their Street Rep starts from their reputation", veteran.streetRep == 32, veteran.streetRep)
	check("and they keep doing car jobs", Progression.atLeast(veteran.rank, Config.Progression.VeteranRank), veteran.rank)
	check("nothing else is lost", veteran.dirtyCash == 1234 and veteran.cleanCash == 5678 and veteran.inventory.plates == 2
		and veteran.goods["watch:hot"] == 1 and veteran.debts.marlow == 300 and veteran.reputation.ridgeback == -6)
	local driver = oldSave({}, { { at = os.time() } })
	Data.debugMigrate(driver)
	check("someone with runs but no reputation is a veteran too", driver.rank == Config.Progression.VeteranRank and driver.streetRep == 0)
	local fresh = oldSave({}, {})
	Data.debugMigrate(fresh)
	check("an untouched old save starts as a courier", fresh.rank == "courier" and fresh.streetRep == 0)
	local big = oldSave({ saltline = 100, marlow = 100, ridgeback = 100 }, {})
	Data.debugMigrate(big)
	check("a big reputation can start higher than Runner", big.rank == Progression.rankFor(300).Id, big.rank)
	local again = big.streetRep
	Data.debugMigrate(big)
	check("migrating twice changes nothing", big.streetRep == again and big.rank == Progression.rankFor(300).Id)
end

-- v0.4 M0: the new save fields on a live player, Street Rep and promotions, and that it all
-- survives a rejoin.
local function progressionTests(services, player)
	local Data = services.PlayerDataService
	local P = services.ProgressionService
	local data = Data.get(player)
	local savedRep, savedRank = data.streetRep, data.rank
	check("a fresh save has the v0.4 fields", type(data.grudges) == "table" and type(data.perks) == "table"
		and type(data.vendorTrust) == "table" and data.crashPad and data.crashPad.place == "" and data.crashPad.stash.dirty == 0
		and data.lieutenant == "")
	P.debugSet(player, 0, "courier")
	check("attributes show Street Rep and rank", player:GetAttribute("StreetRep") == 0 and player:GetAttribute("Rank") == "courier")
	local runner = Config.Progression.Ranks[2]
	local gained, promoted = P.add(player, runner.StreetRep - 1)
	check("Street Rep adds up", gained == runner.StreetRep - 1 and promoted == nil and P.rank(player).Id == "courier")
	gained, promoted = P.add(player, 1)
	check("reaching a threshold promotes", promoted ~= nil and promoted.Id == runner.Id and player:GetAttribute("Rank") == runner.Id)
	gained, promoted = P.add(player, -1000)
	check("losing Street Rep keeps the rank", P.streetRep(player) == 0 and P.rank(player).Id == runner.Id and promoted == nil and gained == -runner.StreetRep)
	check("hasRank", P.hasRank(player, "courier") and P.hasRank(player, "runner") and not P.hasRank(player, "hauler"))
	P.add(player, 7)
	data = Data.get(player)
	data.grudges.marlow = { level = 1, score = 12, at = os.time(), skims = { { at = os.time(), units = 2, value = 300, caught = true } }, bounty = 0, banned = false }
	data.vendorTrust.TestVendor = { orders = 3, shorted = 1, duds = 0, noShows = 0, at = os.time() }
	data.perks.ghost = true
	data = Data.debugReload(player)
	check("Street Rep and rank survive a rejoin", data and data.streetRep == 7 and data.rank == runner.Id and player:GetAttribute("StreetRep") == 7)
	check("grudges, vendor history and perks survive a rejoin", data and data.grudges.marlow and data.grudges.marlow.skims[1].units == 2
		and data.vendorTrust.TestVendor.shorted == 1 and data.perks.ghost == true)
	-- put the save back as it was
	data.grudges.marlow = nil
	data.vendorTrust.TestVendor = nil
	data.perks.ghost = nil
	P.debugSet(player, savedRep, savedRank)
end

-- v0.4 M4-M5 tests live in Tools.ServerTestsV04 (Studio caps a script's source at 200,000
-- characters)
local V04 = require(script.Parent.ServerTestsV04)({ check = check, teleport = teleport, rootOf = rootOf, waitFor = waitFor })
local jobKindRuleTests, jobKindTests, crewRuleTests, crewTests = V04.jobKindRuleTests, V04.jobKindTests, V04.crewRuleTests, V04.crewTests
local balanceV04Tests = V04.balanceTests
local garageTests, jouleTests = V04.garageTests, V04.jouleTests
local guideTests = V04.guideTests
local Runs = require(script.Parent.ServerTestsRuns)({ check = check, teleport = teleport })
local BestsTests = require(script.Parent.ServerTestsBests)({ check = check, teleport = teleport })
local Surprises = require(script.Parent.ServerTestsSurprises)({ check = check, teleport = teleport, waitFor = waitFor })
local PartnerTests = require(script.Parent.ServerTestsPartners)({ check = check, teleport = teleport, waitFor = waitFor })
local HeistTests = require(script.Parent.ServerTestsHeist)({ check = check, teleport = teleport, waitFor = waitFor })
local StingTests = require(script.Parent.ServerTestsStings)({ check = check, teleport = teleport })
local OutfitTests = require(script.Parent.ServerTestsOutfits)({ check = check, teleport = teleport })
local HideoutTests = require(script.Parent.ServerTestsHideouts)({ check = check, teleport = teleport })
local EventTests = require(script.Parent.ServerTestsEvents)({ check = check, teleport = teleport, waitFor = waitFor })
local FeatTests = require(script.Parent.ServerTestsFeats)({ check = check, teleport = teleport })
local LooksTests = require(script.Parent.ServerTestsLooks)({ check = check, teleport = teleport, waitFor = waitFor })
local PvpTests = require(script.Parent.ServerTestsPvp)({ check = check, teleport = teleport, waitFor = waitFor })
local RivalTests = require(script.Parent.ServerTestsRivals)({ check = check, teleport = teleport, waitFor = waitFor })
-- later parts, by the name that runs them on their own ("rook tests"): ruleTests and liveTests, each
-- leaving the player as it found them
local MORE: { [string]: any } = {
	-- car looks and the body shop (Debug:Invoke("looks tests"))
	looks = LooksTests,
	chapter = require(script.Parent.ServerTestsChapters)({ check = check, teleport = teleport, waitFor = waitFor }),
	scene = require(script.Parent.ServerTestsScenes)({ check = check, teleport = teleport, waitFor = waitFor }),
	places = require(script.Parent.ServerTestsPlaces)({ check = check, teleport = teleport, waitFor = waitFor }),
	tale = require(script.Parent.ServerTestsTales)({ check = check, teleport = teleport, waitFor = waitFor }),
	drive = require(script.Parent.ServerTestsDrive)({ check = check, teleport = teleport, waitFor = waitFor }),
	side = require(script.Parent.ServerTestsSide)({ check = check, teleport = teleport, waitFor = waitFor }),
	hangout = require(script.Parent.ServerTestsHangout)({ check = check, teleport = teleport, waitFor = waitFor }),
	front = require(script.Parent.ServerTestsFronts)({ check = check, teleport = teleport, waitFor = waitFor }),
	story = require(script.Parent.ServerTestsStory)({ check = check, teleport = teleport, waitFor = waitFor }),
	law = require(script.Parent.ServerTestsLaw)({ check = check, teleport = teleport, waitFor = waitFor }),
	guns = require(script.Parent.ServerTestsGuns)({ check = check, teleport = teleport, waitFor = waitFor }),
	-- (the rivals' yards in Slackwater: "yard" is the prison's)
	rivals = require(script.Parent.ServerTestsYards)({ check = check, teleport = teleport, waitFor = waitFor }),
	-- (the bar, pawn shop and night market there)
	slack = require(script.Parent.ServerTestsSlack)({ check = check, teleport = teleport, waitFor = waitFor }),
	market = { ruleTests = marketRuleTests, liveTests = marketTests },
	-- (Joule Junction and Joule Heights, and robbing them)
	joule = { ruleTests = function() end, liveTests = jouleTests },
	weather = require(script.Parent.ServerTestsWeather)({ check = check, teleport = teleport, waitFor = waitFor }),
	street = require(script.Parent.ServerTestsStreet)({ check = check, teleport = teleport, waitFor = waitFor }),
	rook = { ruleTests = RivalTests.ideaTests, liveTests = RivalTests.rookTests },
}
return function(services, mode: string?)
	if mode == "contact" then
		return meetContact(services, Players:GetPlayers()[1])
	end
	table.clear(results)
	-- (fine weather and no helicopter, but for their own tests)
	services.WeatherService.debugPause(true)
	services.WeatherService.set("clear")
	services.HelicopterService.debugPause(true)
	if mode == "yard" then
		local player = Players:GetPlayers()[1]
		check("the client started without an error", player:GetAttribute("ClientReady") == true)
		services.GuideService.skip(player)
		local ok, err = pcall(yardTests, services, player)
		check("yard tests ran", ok, err)
		services.JailService.debugReset(player)
		return table.concat(results, "\n")
	end
	failures = 0
	services.EventService.debugPause(true)
	services.RookService.debugPause(true)
	services.TurfService.debugReset()
	services.HideoutService.debugPause(true)
	services.JobService.debugPauseStings(true)
	services.JobService.debugPauseHighRisk(true)
	if mode == "feats" then
		-- just the feats and car looks, one player (Debug:Invoke("feat tests"))
		services.TipService.debugPause(true)
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.SurpriseService.debugPause(true)
		services.RetaliationService.debugPauseDispatch(true)
		FeatTests.ruleTests()
		local ok, err = pcall(FeatTests.liveTests, services, Players:GetPlayers()[1])
		check("feat tests ran", ok, err)
		LooksTests.ruleTests()
		ok, err = pcall(LooksTests.liveTests, services, Players:GetPlayers()[1])
		check("looks tests ran", ok, err)
		ok, err = pcall(bankTests, services, Players:GetPlayers()[1])
		check("dealership tests ran", ok, err)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if MORE[mode] then
		-- one of the later parts on its own: Invoke("rook tests")
		services.PlayerDataService.debugPauseBankroll(true)
		services.ProgressionService.debugPauseTesterRank(true)
		services.TipService.debugPause(true)
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.SurpriseService.debugPause(true)
		services.RetaliationService.debugPauseDispatch(true)
		local part = MORE[mode]
		if part.ruleTests then
			part.ruleTests()
		end
		local fine, wrong = pcall(part.liveTests, services, Players:GetPlayers()[1])
		check(`{mode} tests ran`, fine, wrong)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "pvp" then
		-- just the player fighting tests, one player (Debug:Invoke("pvp tests"))
		services.TipService.debugPause(true)
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.SurpriseService.debugPause(true)
		services.RetaliationService.debugPauseDispatch(true)
		RivalTests.ruleTests()
		local fine, wrong = pcall(RivalTests.liveTests, services, Players:GetPlayers()[1])
		check("rivals tests ran", fine, wrong)
		PvpTests.ruleTests()
		local ok, err = pcall(PvpTests.liveTests, services, Players:GetPlayers()[1])
		check("pvp tests ran", ok, err)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "money" then
		-- what jobs, extras and the bank pay, one player (Debug:Invoke("money tests")): run it after
		-- changing any of Config's prices or pay
		services.PlayerDataService.debugPauseBankroll(true)
		services.ProgressionService.debugPauseTesterRank(true)
		services.TipService.debugPause(true)
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.SurpriseService.debugPause(true)
		services.RetaliationService.debugPauseDispatch(true)
		for _, part in { Runs.runRuleTests, Runs.streakRuleTests, PartnerTests.partnerRuleTests, paymentRuleTests, goodsRuleTests, bankRuleTests, balanceTests, balanceV04Tests, jobKindRuleTests, skimRuleTests, retaliationRuleTests } do
			part()
		end
		local player = Players:GetPlayers()[1]
		local rep, rank = services.ProgressionService.streetRep(player), services.ProgressionService.rank(player).Id
		services.ProgressionService.debugSet(player, 900, "kingpin")
		for name, part in { run = Runs.runTests, streak = Runs.streakTests, surprise = Surprises.surpriseTests, bank = bankTests, fence = fenceTests, skim = skimTests, retaliation = retaliationTests } do
			services.JobService.debugFail(player)
			services.JobService.debugPauseRuns(true)
			local ok, err = pcall(part, services, player)
			check(`{name} tests ran`, ok, err)
		end
		services.ProgressionService.debugSet(player, rep, rank)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "hideouts" then
		-- just the hideout tests, one player (Debug:Invoke("hideout tests"))
		services.TipService.debugPause(true)
		HideoutTests.ruleTests()
		local ok, err = pcall(HideoutTests.liveTests, services, Players:GetPlayers()[1])
		check("hideout tests ran", ok, err)
		services.HideoutService.debugPause(false)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "outfits" then
		-- just the player syndicate tests, one player (Debug:Invoke("outfit tests"))
		services.TipService.debugPause(true)
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.SurpriseService.debugPause(true)
		services.RetaliationService.debugPauseDispatch(true)
		OutfitTests.ruleTests()
		local ok, err = pcall(OutfitTests.liveTests, services, Players:GetPlayers()[1])
		check("outfit tests ran", ok, err)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "stings" then
		-- just the police sting tests, one player (Debug:Invoke("sting tests"))
		services.TipService.debugPause(true)
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.SurpriseService.debugPause(true)
		services.RetaliationService.debugPauseDispatch(true)
		StingTests.ruleTests()
		local ok, err = pcall(StingTests.liveTests, services, Players:GetPlayers()[1])
		check("sting tests ran", ok, err)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "events" then
		-- just the server event tests, one player (Debug:Invoke("event tests"))
		services.JobService.debugPauseRuns(true)
		services.RetaliationService.debugPauseDispatch(true)
		services.TipService.debugPause(true)
		local ok, err = pcall(EventTests.liveTests, services, Players:GetPlayers()[1])
		check("server event tests ran", ok, err)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "heist" then
		-- just the heist tests, one player (Debug:Invoke("heist tests"))
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.RetaliationService.debugPauseDispatch(true)
		services.TipService.debugPause(true)
		services.SurpriseService.debugPause(true)
		HeistTests.ruleTests()
		local ok, err = pcall(HeistTests.liveTests, services, Players:GetPlayers()[1])
		check("heist tests ran", ok, err)
		services.HeistService.debugMinCrew(nil)
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	if mode == "partners" then
		-- two players, in a test of its own (see ServerTestsPartners)
		services.PlayerDataService.debugPauseBankroll(true)
		services.ProgressionService.debugPauseTesterRank(true)
		services.RetaliationService.debugPauseDispatch(true)
		services.JobService.debugPauseImpostors(true)
		services.JobService.debugPauseRuns(true)
		services.TipService.debugPause(true)
		services.SurpriseService.debugPause(true)
		local both = Players:GetPlayers()
		local ok, err
		if #both >= 3 then
			-- three players: the crew tests (see ServerTestsPartners)
			ok, err = pcall(PartnerTests.crewTests, services, both[1], both[2], both[3])
			check("crew tests ran", ok, err)
			ok, err = pcall(MORE.scene.groupTests, services, both)
			check("scene tests for three ran", ok, err)
			ok, err = pcall(EventTests.crewTests, services, both[1], both[2], both[3])
			check("server event tests for three ran", ok, err)
		else
			ok, err = pcall(PartnerTests.pairTests, services, both[1], both[2])
			check("partner tests ran", ok, err)
			ok, err = pcall(MORE.scene.groupTests, services, both)
			check("scene tests for two ran", ok, err)
			ok, err = pcall(OutfitTests.pairTests, services, both[1], both[2])
			check("outfit tests for two ran", ok, err)
			ok, err = pcall(PvpTests.pairTests, services, both[1], both[2])
			check("pvp tests for two ran", ok, err)
			ok, err = pcall(RivalTests.pairTests, services, both[1], both[2])
			check("rivals tests for two ran", ok, err)
			-- what the pair did above, as feats
			local feats, Feats = services.FeatService, require(game:GetService("ReplicatedStorage").Shared.Feats)
			local taken, shared = 0, 0
			for _, player in both do
				local state = services.PlayerDataService.get(player).feats
				taken += if feats.isDone(player, "takeback") then 1 else 0
				shared += if Feats.progress(state, "partner") > 0 then 1 else 0
			end
			check("taking your load back is a feat", taken >= 1, taken)
			check("jobs together count for both", shared == 2, shared)
			local state = services.PlayerDataService.get(both[1]).feats
			local other = services.PlayerDataService.get(both[2]).feats
			check("delivering a stolen load is one too", Feats.progress(state, "robber") + Feats.progress(other, "robber") >= 1)
		end
		table.insert(results, `{failures} failure(s)`)
		return table.concat(results, "\n")
	end
	-- the testers' bankroll would top up the saves the tests reload; off while they run
	services.PlayerDataService.debugPauseBankroll(true)
	services.ProgressionService.debugPauseTesterRank(true)
	-- hit squads going out on their own would get in the way of the live tests
	services.RetaliationService.debugPauseDispatch(true)
	-- impostors at dropoffs would stand in for the collectors the live tests expect
	services.JobService.debugPauseImpostors(true)
	-- cargo rules and bonuses would change what the older tests expect to be paid
	services.JobService.debugPauseRuns(true)
	services.TipService.debugPause(true)
	services.SurpriseService.debugPause(true)
	suspicionTests()
	Runs.runRuleTests()
	Runs.streakRuleTests()
	BestsTests.ruleTests()
	PartnerTests.partnerRuleTests()
	PvpTests.ruleTests()
	RivalTests.ruleTests()
	for _, part in MORE do
		if part.ruleTests then
			part.ruleTests()
		end
	end
	FeatTests.ruleTests()
	HeistTests.ruleTests()
	reputationRuleTests()
	paymentRuleTests()
	goodsRuleTests()
	bankRuleTests()
	balanceTests()
	marketRuleTests()
	evidenceRuleTests()
	evidenceMigrationTests(services)
	routeTests(services)
	warrantRuleTests()
	pinehavenTests(services)
	interrogationRuleTests()
	jailRuleTests()
	v03BalanceTests()
	bankrollTests(services)
	progressionRuleTests()
	progressionMigrationTests(services)
	skimRuleTests()
	retaliationRuleTests()
	vendorRuleTests()
	jobKindRuleTests()
	crewRuleTests()
	StingTests.ruleTests()
	OutfitTests.ruleTests()
	HideoutTests.ruleTests()
	V04.goalRuleTests()
	balanceV04Tests()
	local player = Players:GetPlayers()[1]
	local watched, stopWatching = true, nil
	if player and player.Character and rootOf(player) then
		local home = player.Character:GetPivot()
		-- dying mid-test fails whatever comes next, so say where it happened
		local function watch(character)
			local humanoid, root = character:WaitForChild("Humanoid"), character:WaitForChild("HumanoidRootPart")
			local at = root.Position
			local dead = false
			humanoid.Died:Connect(function()
				dead = true
				if not watched then
					return
				end
				check("the test player stays alive", false, `died at {root.Position}, {humanoid.Health} health`)
			end)
			task.spawn(function()
				while root.Parent do
					at = root.Position
					task.wait()
				end
				if watched and not dead and player.Character == character then
					check("the test player stays in the world", false, `gone at {at}`)
				end
			end)
		end
		task.spawn(watch, player.Character)
		local watching = player.CharacterAdded:Connect(watch)
		stopWatching = function()
			watching:Disconnect()
			watched = false
		end
		-- debts a previous run left behind (the jail's breakout deal) would stop upfront jobs
		local data = services.PlayerDataService.get(player)
		if data then
			table.clear(data.debts)
		end
		local ok, err = pcall(progressionTests, services, player)
		check("progression tests ran", ok, err)
		-- the live tests take every size of job: a Kingpin for the run, put back afterwards
		local savedStreetRep = services.ProgressionService.streetRep(player)
		local savedRank = services.ProgressionService.rank(player).Id
		services.ProgressionService.debugSet(player, 900, "kingpin")
		ok, err = pcall(jobKindTests, services, player)
		check("job size tests ran", ok, err)
		services.JobService.debugFail(player)
		ok, err = pcall(crewTests, services, player)
		check("crew tests ran", ok, err)
		ok, err = pcall(StingTests.liveTests, services, player)
		check("sting tests ran", ok, err)
		ok, err = pcall(OutfitTests.liveTests, services, player)
		check("outfit tests ran", ok, err)
		ok, err = pcall(HideoutTests.liveTests, services, player)
		check("hideout tests ran", ok, err)
		ok, err = pcall(guideTests, services, player)
		check("guided first job tests ran", ok, err)
		ok, err = pcall(V04.tipTests, services, player)
		check("first-time tip tests ran", ok, err)
		ok, err = pcall(V04.publicStatsTests, services, player)
		check("public stats tests ran", ok, err)
		ok, err = pcall(Runs.runStatsTests, services, player)
		check("run measurement tests ran", ok, err)
		ok, err = pcall(Runs.runTests, services, player)
		check("cargo rule and bonus tests ran", ok, err)
		services.JobService.debugPauseRuns(true)
		ok, err = pcall(BestsTests.liveTests, services, player)
		check("personal best tests ran", ok, err)
		services.JobService.debugPauseRuns(true)
		ok, err = pcall(Runs.streakTests, services, player)
		check("hot streak tests ran", ok, err)
		services.JobService.debugPauseRuns(true)
		ok, err = pcall(Surprises.surpriseTests, services, player)
		check("surprise tests ran", ok, err)
		ok, err = pcall(PartnerTests.soloTests, services, player)
		check("partner checks for one player ran", ok, err)
		ok, err = pcall(PvpTests.liveTests, services, player)
		check("pvp tests ran", ok, err)
		ok, err = pcall(RivalTests.liveTests, services, player)
		check("rivals tests ran", ok, err)
		services.JobService.debugFail(player)
		for name, part in MORE do
			ok, err = pcall(part.liveTests, services, player)
			check(`{name} tests ran`, ok, err)
			services.JobService.debugFail(player)
		end
		ok, err = pcall(FeatTests.liveTests, services, player)
		check("feat tests ran", ok, err)
		services.JobService.debugFail(player)
		ok, err = pcall(HeistTests.liveTests, services, player)
		check("heist tests ran", ok, err)
		services.HeistService.debugMinCrew(nil)
		services.JobService.debugPauseRuns(true)
		ok, err = pcall(EventTests.liveTests, services, player)
		check("server event tests ran", ok, err)
		ok, err = pcall(garageTests, services, player)
		check("garage tests ran", ok, err)
		ok, err = pcall(jouleTests, services, player)
		check("Joule Junction tests ran", ok, err)
		services.JobService.debugFail(player)
		-- the collectors from those deliveries would stand in for the next ones
		Collectors.debugDismissIdle()
		services.ProgressionService.debugSet(player, 900, "kingpin")
		ok, err = pcall(polishTests, services, player)
		check("polish tests ran", ok, err)
		ok, err = pcall(skimTests, services, player)
		check("skim tests ran", ok, err)
		services.JobService.debugFail(player)
		ok, err = pcall(retaliationTests, services, player)
		check("retaliation tests ran", ok, err)
		services.RetaliationService.debugEndSquad(player)
		ok, err = pcall(bribeTests, services, player)
		check("bribe tests ran", ok, err)
		services.PoliceService.debugReset(player)
		ok, err = pcall(codeWordTests, services, player)
		check("code word tests ran", ok, err)
		services.JobService.debugFail(player)
		ok, err = pcall(vendorTrustTests, services, player)
		check("vendor trust tests ran", ok, err)
		ok, err = pcall(handoffTests, services, player)
		check("handoff tests ran", ok, err)
		ok, err = pcall(policeTests, services, player)
		check("police tests ran", ok, err)
		ok, err = pcall(drivingTests, services, player)
		check("driving tests ran", ok, err)
		ok, err = pcall(sinkTests, services, player)
		check("sink tests ran", ok, err)
		ok, err = pcall(syndicateTests, services, player)
		check("syndicate tests ran", ok, err)
		ok, err = pcall(paymentTests, services, player)
		check("payment tests ran", ok, err)
		ok, err = pcall(fenceTests, services, player)
		check("fence tests ran", ok, err)
		ok, err = pcall(bankTests, services, player)
		check("bank tests ran", ok, err)
		ok, err = pcall(adminTests, services, player)
		check("admin and wire tests ran", ok, err)
		ok, err = pcall(economyTests, services, player)
		check("economy tests ran", ok, err)
		ok, err = pcall(arrestTests, services, player)
		check("arrest tests ran", ok, err)
		ok, err = pcall(marketTests, services, player)
		check("market tests ran", ok, err)
		ok, err = pcall(evidenceTests, services, player)
		check("evidence tests ran", ok, err)
		ok, err = pcall(evidenceSourceTests, services, player)
		check("evidence source tests ran", ok, err)
		ok, err = pcall(destroyEvidenceTests, services, player)
		check("destroying evidence tests ran", ok, err)
		ok, err = pcall(vendorTests, services, player)
		check("vendor tests ran", ok, err)
		ok, err = pcall(fuelTests, services, player)
		check("fuel tests ran", ok, err)
		ok, err = pcall(insiderTests, services, player)
		check("insider tests ran", ok, err)
		ok, err = pcall(settingsTests, services, player)
		check("settings tests ran", ok, err)
		ok, err = pcall(dealerAndBoostTests, services, player)
		check("dealer and boost tests ran", ok, err)
		ok, err = pcall(interrogationTests, services, player)
		check("interrogation tests ran", ok, err)
		services.InterrogationService.debugEnd(player)
		ok, err = pcall(jailTests, services, player)
		check("jail tests ran", ok, err)
		services.JailService.debugReset(player)
		check("the client started without an error", player:GetAttribute("ClientReady") == true)
		ok, err = pcall(yardTests, services, player)
		check("yard tests ran", ok, err)
		services.JailService.debugReset(player)
		services.InterrogationService.debugEnd(player)
		-- the warrant tests swap in their own case handler; put the real one back afterwards
		local caseHandler = services.PoliceService.getCaseHandler()
		ok, err = pcall(warrantTests, services, player)
		check("warrant tests ran", ok, err)
		services.PoliceService.setCaseHandler(caseHandler)
		services.EvidenceService.debugClear(player)
		local root = rootOf(player)
		if root then
			root.Anchored = false
		end
		services.HeatService.clear(player)
		services.ProgressionService.debugSet(player, savedStreetRep, savedRank)
		player.Character:PivotTo(home)
	else
		table.insert(results, "SKIP  live tests (start a playtest first)")
	end
	services.PlayerDataService.debugPauseBankroll(false)
	services.ProgressionService.debugPauseTesterRank(false)
	services.RetaliationService.debugPauseDispatch(false)
	services.JobService.debugPauseImpostors(false)
	services.JobService.debugPauseRuns(false)
	if stopWatching then
		stopWatching()
	end
	services.TipService.debugPause(false)
	services.SurpriseService.debugPause(false)
	services.RookService.debugPause(false)
	table.insert(results, `{failures} failure(s)`)
	return table.concat(results, "\n")
end
