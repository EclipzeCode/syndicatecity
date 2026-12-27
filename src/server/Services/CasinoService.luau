--!strict
-- The vault under the Golden Volt (Shared/Casino has the rules, Vehicles/VaultRooms the room). Whoever
-- leads does the groundwork first (missions, through StoryService), then takes one to three others down
-- the staff lift. Quietly: keep out of the guards' sight and swipe both locks together. Loud: a drill that
-- jams, and more guards all the time. Everyone leaves by the lift with what they can carry, and the money's
-- split once they're all out and it's been driven somewhere safe. Being caught or knocked out loses a share.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Casino = require(ReplicatedStorage.Shared.Casino)
local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Analytics = require(script.Parent.Parent.Analytics)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local SiteKit = require(script.Parent.Parent.Heists.SiteKit)
local Landing = require(script.Parent.Parent.Vehicles.Landing)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local VaultRooms = require(script.Parent.Parent.Vehicles.VaultRooms)
local CombatService = require(script.Parent.CombatService)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local GuideService = require(script.Parent.GuideService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local ProgressionService = require(script.Parent.ProgressionService)
local SideService = require(script.Parent.SideService)
local StoryService = require(script.Parent.StoryService)

local GROUP = "casino"
local GOLD = Color3.fromRGB(240, 194, 92)
local DOWN = 380
local DOOR_REACH = 16
-- where the money goes afterwards
local SAFE = Missions.Places.garage
local SAFE_REACH = 45

local CasinoService = {}

type Run = {
	host: Player,
	way: Casino.Way,
	room: VaultRooms.Room,
	-- who's down there, and how many bags they have
	inside: { [Player]: number },
	-- who got out, with how many
	out: { [Player]: number },
	count: number,
	guards: { SiteKit.Guard },
	seen: number,
	fighters: { Fighters.Fighter },
	alarm: boolean,
	open: boolean,
	-- os.clock() the locks were last swiped, and by whom
	swiped: { { at: number, by: Player }? },
	-- how far the drill's got (nil: it isn't up), and how many times it's jammed
	drill: number?,
	jams: number,
	jammed: boolean,
	endsAt: number?,
	nextWave: number,
	left: number,
	sounds: { Sound },
	over: boolean,
}
type Away = { share: number, endsAt: number, quiet: boolean, way: Casino.Way }

local notice = Remotes.event("Notice")
local rng = Random.new()
local home: Folder
local active: Run? = nil
-- getting a crew together
local lobby: { host: Player, way: Casino.Way, crew: { Player }, asked: number }? = nil
local away: { [Player]: Away } = {}
local minCrew = Casino.MinCrew

local function now(): number
	return workspace:GetServerTimeNow()
end

local function stateOf(player: Player): Casino.State?
	local data = PlayerDataService.get(player)
	return if data then data.casino else nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if character and humanoid and humanoid.Health > 0 then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function tell(run: Run, kind: string, text: string)
	for player in run.inside do
		notice:FireClient(player, kind, text)
	end
end

local function send(player: Player, to: CFrame)
	Landing.put(player, to, true)
end

---------------------------------------------------------------------------------------------------
-- Carrying
---------------------------------------------------------------------------------------------------

local function carry(player: Player, count: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	for _, child in character:GetChildren() do
		if child.Name == "VaultBag" then
			child:Destroy()
		end
	end
	humanoid.WalkSpeed = if count > 0 then Casino.CarrySpeed[count] else Config.Movement.WalkSpeed
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	for i = 1, if torso then count else 0 do
		local at = (torso :: BasePart).CFrame * CFrame.new(0, -0.6 + (i - 1) * 1.1, (torso :: BasePart).Size.Z / 2 + 0.7)
		local bag = PropKit.part(character, "VaultBag", Vector3.new(2.2, 1, 1.4), at, Color3.fromRGB(214, 190, 142), nil, Enum.Material.Fabric)
		bag.CanCollide, bag.CanTouch, bag.CanQuery, bag.Massless = false, false, false, true
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = torso, bag
		weld.Parent = bag
		bag.Anchored = false
	end
end

---------------------------------------------------------------------------------------------------
-- What to do now
---------------------------------------------------------------------------------------------------

local function lineFor(run: Run, player: Player): string
	local bags = run.inside[player] or 0
	if run.open then
		if bags >= Casino.Carry or run.left == 0 then
			return `Get to the lift · {bags} {if bags == 1 then "bag" else "bags"}`
		end
		return `Fill your arms, then the lift · {bags}/{Casino.Carry} bags`
	elseif run.way == "loud" then
		if not run.drill then
			return "Set up the drill on the vault door"
		elseif run.jammed then
			return "The drill's jammed. Free it!"
		end
		return `Hold them off · Drill {math.floor((run.drill :: number) / Casino.DrillSeconds * 100)}%`
	elseif run.seen > 0.15 and not run.alarm then
		return "Somebody's looking. Get out of sight!"
	end
	for i in run.swiped do
		return `Now the {if i == 1 then "right" else "left"} lock, quick`
	end
	return if run.count > 1 then "Swipe both vault locks at the same time" else "Swipe both vault locks"
end

local function show(run: Run)
	for player in run.inside do
		SideService.show(player, GROUP, { line = lineFor(run, player), color = GOLD, endsAt = run.endsAt })
	end
	for player in run.out do
		SideService.show(player, GROUP, { line = "Waiting for the others to come up", color = GOLD })
	end
end

---------------------------------------------------------------------------------------------------
-- Inside
---------------------------------------------------------------------------------------------------

local function release(player: Player)
	player:SetAttribute("Heist", nil)
	PoliceService.leaveAlone(player, false)
end

local finish: (Run) -> ()

-- Whoever's still in it, one way or another; closes the room when nobody's left down there.
local function check(run: Run)
	if next(run.inside) == nil and not run.over then
		run.over = true
		finish(run)
	end
end

-- Out of it with nothing.
local function lose(run: Run, player: Player)
	if run.inside[player] then
		run.inside[player] = nil
		carry(player, 0)
	elseif run.out[player] then
		run.out[player] = nil
	else
		return
	end
	release(player)
	if player.Parent then
		SideService.show(player, GROUP, nil)
	end
	check(run)
end

local function sound(run: Run, name: string, at: CFrame): Sound
	local spot = PropKit.hidden(run.room.model, name, Vector3.one, at)
	local made = Sounds.make(name, spot)
	made:Play()
	table.insert(run.sounds, made)
	return made
end

local function raiseAlarm(run: Run, why: string?)
	if run.alarm then
		return
	end
	run.alarm = true
	run.room.alarm()
	run.endsAt = now() + Casino.AlarmSeconds
	run.nextWave = os.clock() + 4
	-- (the ones who were walking about are the first of them)
	for _, guard in run.guards do
		local at = guard.ground.Position
		guard.model:Destroy()
		table.insert(run.fighters, Fighters.make(at, 14, { kind = "collector", name = "Vault guard", health = Casino.Wave.Health, parent = run.room.model, accuracy = 0.28, damage = 10 }))
	end
	table.clear(run.guards)
	sound(run, "Alarm", run.room.vault * CFrame.new(0, 4, 40))
	for player in run.inside do
		HeatService.raiseTo(player, Casino.Heat.loud)
	end
	if why then
		tell(run, "vaultAlarm", why)
	end
end

local function openVault(run: Run)
	if run.open then
		return
	end
	run.open = true
	run.room.open()
	for _, lock in run.room.locks do
		lock.Enabled = false
	end
	run.room.drillPrompt.Enabled = false
	for _, cart in run.room.carts do
		cart.prompt.Enabled = true
	end
	if not run.alarm then
		run.endsAt = now() + Casino.OpenSeconds
	end
	local state = stateOf(run.host)
	if state then
		-- (that's the groundwork used up)
		state.prep = {}
		state.doneAt = os.time()
	end
	tell(run, "vault", "It's open! Three bags each, then the lift.")
end

function CasinoService.swipe(player: Player, index: number): boolean
	local run = active
	if not run or not run.inside[player] or run.open or run.way ~= "quiet" then
		return false
	end
	run.swiped[index] = { at = os.clock(), by = player }
	run.room.setLock(index, true)
	local other = run.swiped[3 - index]
	if other and os.clock() - other.at <= Casino.LockSeconds then
		openVault(run)
	end
	show(run)
	return true
end

function CasinoService.drill(player: Player): boolean
	local run = active
	if not run or not run.inside[player] or run.open or run.way ~= "loud" then
		return false
	end
	if not run.drill then
		run.drill = 0
		run.room.setDrill(true)
		sound(run, "Drill", run.room.drillPrompt.Parent and (run.room.drillPrompt.Parent :: BasePart).CFrame or run.room.vault)
		raiseAlarm(run, "That's woken them up. Keep them off the drill!")
	elseif run.jammed then
		run.jammed = false
	else
		return false
	end
	run.room.drillPrompt.Enabled = false
	show(run)
	return true
end

function CasinoService.take(player: Player, index: number): boolean
	local run = active
	local cart = run and run.room.carts[index]
	local bags = run and run.inside[player]
	if not run or not cart or not bags or not run.open or not cart.prompt.Enabled then
		return false
	elseif bags >= Casino.Carry then
		notice:FireClient(player, "info", "That's all you can carry")
		return false
	end
	cart.prompt.Enabled = false
	cart.bag:Destroy()
	run.left -= 1
	run.inside[player] = bags + 1
	carry(player, bags + 1)
	show(run)
	return true
end

function CasinoService.leave(player: Player): boolean
	local run = active
	local bags = run and run.inside[player]
	if not run or not bags then
		return false
	end
	run.inside[player] = nil
	run.out[player] = bags
	carry(player, 0)
	send(player, Casino.Door * CFrame.new(rng:NextNumber(-3, 3), 2, -4))
	release(player)
	PoliceService.grace(player, 8)
	if bags > 0 or run.alarm then
		HeatService.raiseTo(player, if run.alarm then Casino.Heat.loud else Casino.Heat.quiet)
	end
	show(run)
	check(run)
	return true
end

function finish(run: Run)
	active = nil
	local bags, crew = 0, 0
	for _, count in run.out do
		bags += count
		crew += 1
	end
	for player in run.out do
		if bags == 0 then
			SideService.show(player, GROUP, nil)
			notice:FireClient(player, "info", "Nothing this time. The groundwork's still good if the vault never opened.")
		else
			local share = Casino.share(bags, crew, run.alarm)
			away[player] = { share = share, endsAt = now() + Casino.AwaySeconds, quiet = not run.alarm, way = run.way }
			notice:FireClient(player, "vault", `{bags} bags out. {SideService.money(share)} each, once you're at {SAFE.name}.`)
		end
	end
	Analytics.event(run.host, "CasinoVault", bags, { run.way, if run.alarm then "alarm" else "quiet" })
	task.delay(2, function()
		Fighters.clear(run.fighters)
		-- (an arrest takes a moment to walk somebody out, and there's nothing under the floor)
		local inside, waited = run.room.inside.Position, 0
		local function anyone(): boolean
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root and (root.Position - inside).Magnitude < 200 then
					return true
				end
			end
			return false
		end
		while waited < 20 and anyone() do
			waited += task.wait(0.5)
		end
		run.room.model:Destroy()
	end)
end

-- Time's up: whoever's still down there is theirs.
local function caught(run: Run)
	for player in table.clone(run.inside) do
		lose(run, player)
		if player.Parent then
			PoliceService.bust(player)
		end
	end
end

local function stepRun(run: Run, dt: number)
	local clock = os.clock()
	if not run.alarm then
		local seenNow = false
		for _, guard in run.guards do
			SiteKit.step(guard, dt)
			local eye = SiteKit.eye(guard)
			for player in run.inside do
				local root = rootOf(player)
				if root and Casino.sees(eye, root.Position) then
					local params = RaycastParams.new()
					params.FilterDescendantsInstances = { guard.model, player.Character :: Model }
					if not workspace:Raycast(eye.Position, root.Position - eye.Position, params) then
						seenNow = true
					end
				end
			end
		end
		run.seen = math.clamp(run.seen + (if seenNow then dt / Casino.Sight.Seconds else -dt / 3), 0, 1)
		if run.seen >= 1 then
			raiseAlarm(run, "They've seen you! Get what you can.")
		end
	else
		local targets = {}
		for player in run.inside do
			table.insert(targets, player)
		end
		for _, fighter in run.fighters do
			Fighters.step(fighter, dt, targets)
		end
		if clock >= run.nextWave then
			run.nextWave = clock + Casino.Wave.Every
			for i = 1, Casino.Wave.Count do
				if Fighters.standing(run.fighters) < Casino.Wave.Most then
					local fighter = Fighters.make(run.room.doors[(i - 1) % 2 + 1], 16, { kind = "collector", name = "Vault guard", health = Casino.Wave.Health, parent = run.room.model, accuracy = 0.28, damage = 10 })
					fighter.home = (run.room.inside * CFrame.new(rng:NextNumber(-12, 12), -3.2, rng:NextNumber(-58, -24))).Position
					fighter.goal = fighter.home
					table.insert(run.fighters, fighter)
				end
			end
		end
	end
	for index = 1, 2 do
		local swipe = run.swiped[index]
		if swipe and not run.open and clock - swipe.at > Casino.LockSeconds then
			run.swiped[index] = nil
			run.room.setLock(index, false)
		end
	end
	local drill = run.drill
	if drill and not run.open and not run.jammed then
		drill += dt
		run.drill = drill
		local jam = Casino.Jams[run.jams + 1]
		if jam and drill >= jam * Casino.DrillSeconds then
			run.jams += 1
			run.jammed = true
			run.room.drillPrompt.ActionText = "Free the drill"
			run.room.drillPrompt.Enabled = true
			tell(run, "info", "The drill's jammed!")
		elseif drill >= Casino.DrillSeconds then
			openVault(run)
		end
	end
	for _, made in run.sounds do
		if made.Name == "Drill" then
			made.Playing = run.drill ~= nil and not run.jammed and not run.open
		end
	end
	if run.endsAt and now() > run.endsAt then
		if run.alarm then
			caught(run)
		else
			raiseAlarm(run, "Somebody's missed their round. Out, now!")
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Getting in
---------------------------------------------------------------------------------------------------

local function fit(player: Player): string?
	local root = rootOf(player)
	if not root or SideService.busy(player) or GuideService.isActive(player) then
		return "Not right now"
	elseif JobService.hasJob(player) then
		return "Finish the job you're on first"
	elseif StoryService.isOn(player) then
		return "Finish what you're on first"
	elseif away[player] then
		return "Get rid of what you're carrying first"
	elseif HeatService.isWanted(player) then
		return "Lose the police first"
	end
	return nil
end

local function descend(host: Player, way: Casino.Way, crew: { Player })
	local base = CFrame.new(Casino.Door.Position - Vector3.new(0, DOWN, 0)) * Casino.Door.Rotation
	local room = VaultRooms.build(home, base)
	local run: Run = {
		host = host, way = way, room = room, inside = {}, out = {}, count = #crew,
		guards = {}, seen = 0, fighters = {}, alarm = false, open = false, swiped = {},
		drill = nil, jams = 0, jammed = false, endsAt = nil, nextWave = 0, left = #room.carts, sounds = {}, over = false,
	}
	active = run
	if way == "quiet" then
		run.guards = SiteKit.guards(room.model, { Beats = room.beats } :: any)
	end
	for i, lock in room.locks do
		lock.Enabled = way == "quiet"
		lock.Triggered:Connect(function(player)
			CasinoService.swipe(player, i)
		end)
	end
	room.drillPrompt.Enabled = way == "loud"
	room.drillPrompt.Triggered:Connect(function(player)
		CasinoService.drill(player)
	end)
	for i, cart in room.carts do
		cart.prompt.Enabled = false
		cart.prompt.Triggered:Connect(function(player)
			CasinoService.take(player, i)
		end)
	end
	room.exit.Triggered:Connect(function(player)
		CasinoService.leave(player)
	end)
	for i, player in crew do
		run.inside[player] = 0
		player:SetAttribute("Heist", true)
		PoliceService.leaveAlone(player, true)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Sit = false
		end
		task.spawn(send, player, room.inside * CFrame.new((i - (#crew + 1) / 2) * 4, 0, 0))
	end
	show(run)
	Analytics.event(host, "CasinoStart", #crew, { way })
end

local function gather(host: Player, way: Casino.Way)
	local root = rootOf(host)
	if not root then
		return
	end
	local mine = { host = host, way = way, crew = { host }, asked = 0 }
	lobby = mine
	local function go()
		if lobby ~= mine then
			return
		end
		lobby = nil
		local crew = {}
		for _, player in mine.crew do
			local at = rootOf(player)
			if player.Parent and at and not fit(player) and (at.Position - Casino.Door.Position).Magnitude < Casino.JoinReach + 20 then
				table.insert(crew, player)
			end
		end
		for _, player in Players:GetPlayers() do
			SideService.unask(player, "casinoJoin")
		end
		if not table.find(crew, host) then
			return
		elseif active then
			notice:FireClient(host, "info", "Somebody else is down there already")
		elseif #crew < minCrew then
			notice:FireClient(host, "info", "You need at least one more. Bring somebody and stand by the lift together.")
		else
			descend(host, way, crew)
		end
	end
	local waiting = 0
	for _, player in Players:GetPlayers() do
		local at = rootOf(player)
		if player ~= host and at and (at.Position - root.Position).Magnitude < Casino.JoinReach and not fit(player) then
			waiting += 1
			SideService.ask(player, "casinoJoin", {
				title = "The Golden Volt",
				color = GOLD,
				body = `{host.DisplayName} is going down to the vault, {if way == "quiet" then "quietly" else "with a drill"}. Even split.`,
				accept = "I'm in",
				decline = "No thanks",
				seconds = Casino.JoinSeconds,
			}, function(accept)
				waiting -= 1
				if lobby == mine and accept and #mine.crew < Casino.MaxCrew then
					table.insert(mine.crew, player)
				end
				if waiting == 0 or #mine.crew >= Casino.MaxCrew then
					go()
				end
			end)
		end
	end
	if waiting == 0 then
		go()
	else
		notice:FireClient(host, "info", "Asking whoever's here…")
		task.delay(Casino.JoinSeconds + 0.5, go)
	end
end

function CasinoService.start(player: Player, way: Casino.Way): (boolean, string?)
	local state, root = stateOf(player), rootOf(player)
	if not state or not root then
		return false, "Not right now"
	elseif (root.Position - Casino.Door.Position).Magnitude > DOOR_REACH * 2 then
		return false, "Get back to the lift"
	elseif active or lobby then
		return false, "Somebody's already at it. Give them a few minutes"
	end
	local why = fit(player)
	if why then
		return false, why
	elseif Goals.index(ProgressionService.rank(player).Id) < Goals.index(Casino.Rank) then
		return false, Unlocks.why(ProgressionService.rank(player).Id, Casino.Rank)
	end
	local rest = Casino.rest(state, os.time())
	if rest > 0 then
		return false, `They're still jumpy. Give it {math.ceil(rest / 60)} minutes`
	end
	local missing = Casino.missing(state, way)
	if missing then
		return false, `Not ready yet: {missing}. See the Street app`
	end
	gather(player, way)
	return true, nil
end

function CasinoService.atDoor(player: Player)
	local state = stateOf(player)
	if not state then
		return
	end
	local quiet, loud = Casino.missing(state, "quiet") == nil, Casino.missing(state, "loud") == nil
	local function go(way: Casino.Way)
		local ok, why = CasinoService.start(player, way)
		if not ok then
			notice:FireClient(player, "info", why or "Not right now")
		end
	end
	if quiet and loud then
		SideService.ask(player, "casinoWay", {
			title = "How are you doing this?",
			color = GOLD,
			body = "Quietly, in uniform with the keycard. Or loud, with the drill.",
			accept = "Quiet",
			alt = "Loud",
			decline = "Not now",
			seconds = 20,
		}, function(accept, alt)
			if alt then
				go("loud")
			elseif accept then
				go("quiet")
			end
		end)
	elseif quiet or loud then
		go(if quiet then "quiet" else "loud")
	else
		notice:FireClient(player, "info", "Staff only. The vault's down there, but you'd need a plan first: see the Street app.")
	end
end

---------------------------------------------------------------------------------------------------
-- Around it
---------------------------------------------------------------------------------------------------

function CasinoService.prep(player: Player, id: unknown): (boolean, string?)
	local state = stateOf(player)
	if not state then
		return false, "Bad request"
	elseif Goals.index(ProgressionService.rank(player).Id) < Goals.index(Casino.Rank) then
		return false, Unlocks.why(ProgressionService.rank(player).Id, Casino.Rank)
	end
	for _, prep in Casino.Prep do
		if prep.id == id then
			if state.prep[prep.id] then
				return false, "That's done already"
			end
			return StoryService.special(player, prep.mission)
		end
	end
	return false, "Bad request"
end

function CasinoService.view(player: Player): any
	local state = stateOf(player)
	if not state then
		return nil
	end
	local prep = {}
	for _, one in Casino.Prep do
		local mission: any = Missions.get(one.mission)
		table.insert(prep, { id = one.id, name = one.name, about = mission.about, needs = one.needs, done = state.prep[one.id] == true })
	end
	return {
		locked = Goals.index(ProgressionService.rank(player).Id) < Goals.index(Casino.Rank),
		prep = prep,
		quiet = Casino.missing(state, "quiet") == nil,
		loud = Casino.missing(state, "loud") == nil,
		rest = Casino.rest(state, os.time()),
		at = Casino.Door.Position,
	}
end

-- For "What now?": "ready", "plan", or nil when there's nothing to do about it yet.
function CasinoService.idea(player: Player): string?
	local view = CasinoService.view(player)
	if not view or view.locked or view.rest > 0 then
		return nil
	end
	return if view.quiet or view.loud then "ready" else "plan"
end

local function stepAway(player: Player, it: Away)
	local root = rootOf(player)
	if now() > it.endsAt then
		away[player] = nil
		SideService.show(player, GROUP, nil)
		notice:FireClient(player, "info", "Too slow. The buyer's gone, and so is the money.")
		return
	end
	SideService.show(player, GROUP, { line = `Get the money to {SAFE.name}`, target = SAFE.at, name = "Drop the money", color = GOLD, endsAt = it.endsAt })
	if root and ((root.Position - SAFE.at) * Vector3.new(1, 0, 1)).Magnitude < SAFE_REACH then
		if HeatService.isWanted(player) and PoliceService.canSee(player) then
			return
		end
		away[player] = nil
		SideService.show(player, GROUP, nil)
		EconomyService.grant(player, "dirty", it.share, "casino")
		local _, promoted = ProgressionService.add(player, 12)
		if promoted then
			notice:FireClient(player, "promoted", `You're a {promoted.Name} now. {Unlocks.news(promoted.Id)}`)
		end
		FeatService.count(player, "vault")
		if it.quiet then
			FeatService.count(player, "vaultquiet")
		end
		Analytics.event(player, "CasinoPaid", it.share, { it.way })
		notice:FireClient(player, "vaultPay", `Your share: {SideService.money(it.share)}.`)
	end
end

function CasinoService.init()
	home = Instance.new("Folder")
	home.Name = "CasinoVault"
	home.Parent = workspace

	-- the staff lift, behind the cashiers
	local lift = Instance.new("Model")
	lift.Name = "StaffLift"
	local foot = Casino.Door
	for _, s in { -1, 1 } do
		PropKit.part(lift, "Door", Vector3.new(2.9, 8, 0.3), foot * CFrame.new(s * 1.5, 4, 0.2), GOLD)
		PropKit.part(lift, "Frame", Vector3.new(0.7, 8.8, 0.7), foot * CFrame.new(s * 3.3, 4.4, 0.2), Color3.fromRGB(92, 28, 42))
	end
	PropKit.part(lift, "Frame", Vector3.new(7.3, 0.9, 0.7), foot * CFrame.new(0, 9.2, 0.2), Color3.fromRGB(92, 28, 42))
	PropKit.words(lift, Vector3.new(6, 0.8, 0.1), foot * CFrame.new(0, 9.2, -0.2), "STAFF ONLY", Color3.fromRGB(255, 232, 180))
	local point = PropKit.hidden(lift, "Point", Vector3.one, foot * CFrame.new(0, 4, -0.8))
	PropKit.prompt(point, "CasinoLift", "Go down", "Staff lift", { hold = 0.5, reach = 11 }).Triggered:Connect(CasinoService.atDoor)
	lift.Parent = home

	for _, prep in Casino.Prep do
		StoryService.onSpecial(prep.mission, function(player)
			local state = stateOf(player)
			if state then
				state.prep[prep.id] = true
				notice:FireClient(player, "vault", if Casino.missing(state, "quiet") == nil or Casino.missing(state, "loud") == nil then "You're ready. Bring a friend to the staff lift at the Golden Volt." else `{prep.name}: done. See the Street app for what's left.`)
			end
		end)
	end
	-- (a shot down there, and that's the quiet part over)
	CombatService.onShot(function(player)
		local run = active
		if run and run.inside[player] then
			raiseAlarm(run, "They heard that!")
		end
	end)
	local function drop(player: Player)
		if active then
			lose(active, player)
		end
		if away[player] then
			away[player] = nil
			if player.Parent then
				SideService.show(player, GROUP, nil)
				notice:FireClient(player, "info", "They took your share of the vault.")
			end
		end
	end
	PoliceService.onBust(drop)
	Players.PlayerRemoving:Connect(function(player)
		drop(player)
		if lobby and lobby.host == player then
			lobby = nil
		end
	end)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			-- (knocked out down there: back on their feet up here, without a share)
			if active and active.inside[player] then
				lose(active, player)
				notice:FireClient(player, "info", "They carried you out. No share this time.")
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	RunService.Heartbeat:Connect(function(dt)
		local run = active
		if run then
			stepRun(run, dt)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			if active then
				show(active)
			end
			for player, it in table.clone(away) do
				stepAway(player, it)
			end
		end
	end)
end

-- Studio test hooks (Tools.ServerTestsSide)

function CasinoService.debugMinCrew(count: number?)
	minCrew = count or Casino.MinCrew
end

function CasinoService.debugRun(): Run?
	return active
end

function CasinoService.debugAway(player: Player): Away?
	return away[player]
end

function CasinoService.debugReady(player: Player, on: boolean)
	local state = stateOf(player)
	if state then
		state.doneAt = 0
		state.prep = {}
		for _, prep in Casino.Prep do
			state.prep[prep.id] = if on then true else nil
		end
	end
end

function CasinoService.debugAlarm()
	if active then
		raiseAlarm(active)
	end
end

return CasinoService
