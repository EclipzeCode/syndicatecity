--!strict
-- The kinds of step the tales have besides Mags' (Shared/Missions says what each needs): scenes, searching
-- a place, following somebody on foot, getting past guards, listening in, a load to look after, a chase
-- over the water, and puzzles. StoryService runs them; what it lends them is the Kit.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WaterRoute = require(ReplicatedStorage.Shared.WaterRoute)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local HeatService = require(script.Parent.Parent.Services.HeatService)
local JobService = require(script.Parent.Parent.Services.JobService)
local OutfitService = require(script.Parent.Parent.Services.OutfitService)
local PartnerService = require(script.Parent.Parent.Services.PartnerService)
local SceneService = require(script.Parent.Parent.Services.SceneService)
local TaleBook = require(script.Parent.Parent.Services.TaleBook)
local VehicleService = require(script.Parent.Parent.Services.VehicleService)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local Keepsakes = require(script.Parent.Keepsakes)
local Passenger = require(script.Parent.Passenger)
local TaleSets = require(script.Parent.TaleSets)

local WALK_ANIMATION = "rbxassetid://507777826"
local FLAT = Vector3.new(1, 0, 1)
local MOVE = Config.Movement
local WATER_Y = Config.Vehicles.Water.SurfaceY

export type Kit = {
	next: (Player, any) -> (),
	again: (Player, any, string) -> (),
	on: (Player, any) -> boolean,
	where: (any, string) -> CFrame,
	person: (string) -> any,
	rook: (at: Vector3, out: number, stray: number, boss: string?, foes: any?) -> any,
	home: () -> Folder,
	-- keeps what they said: the reply's key, for this step
	said: (Player, any, Missions.Choice) -> (),
}

local TaleSteps = {}
local kit: Kit
local notice = Remotes.event("Notice")
local sayEvent = Remotes.event("TaleSay")
local puzzleEvent = Remotes.event("TalePuzzle")
local rng = Random.new()

-- A line said where they are: over the phone, from the next seat, or a thought ("").
function TaleSteps.say(player: Player, line: { string })
	local who = kit.person(line[1])
	sayEvent:FireClient(player, if who then who.name elseif line[1] == "you" then player.DisplayName else "", line[2], if who then who.color else nil)
end

local function flatGap(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
end

---------------------------------------------------------------------------------------------------
-- The speedway
---------------------------------------------------------------------------------------------------

local LAP_GATES = { "Gate2", "Gate3", "Gate4", "Gate5", "Gate6", "Gate7", "Gate8", "Gate1" }
-- a car drawn see-through, moved by its one anchored part
local function ghostOf(car: Model, parent: Instance): Model
	local ghost = Instance.new("Model")
	ghost.Name = "Ghost"
	local middle = PropKit.hidden(ghost, "Middle", Vector3.one, car:GetPivot())
	for _, p in car:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 0.9 then
			local copy = p:Clone()
			copy:ClearAllChildren()
			local mesh = p:FindFirstChildOfClass("SpecialMesh")
			if mesh then
				mesh:Clone().Parent = copy
			end
			copy.Anchored, copy.CanCollide, copy.CanTouch, copy.CanQuery, copy.CastShadow, copy.Massless = false, false, false, false, false, true
			copy.Transparency = 0.6
			copy.Color = copy.Color:Lerp(Color3.fromRGB(170, 214, 255), 0.6)
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1 = middle, copy
			weld.C0 = middle.CFrame:ToObjectSpace(p.CFrame)
			weld.Parent = copy
			copy.Parent = ghost
		end
	end
	ghost.PrimaryPart = middle
	ghost.Parent = parent
	return ghost
end
-- A smooth way through the gates and back round to the line, `u` of the way (0 to 1).
local function lapAt(points: { Vector3 }, u: number): Vector3
	local n = #points
	local x = (u % 1) * n
	local i, t = math.floor(x), x % 1
	local function at(k: number): Vector3
		return points[k % n + 1]
	end
	local a, b, c, d = at(i - 1), at(i), at(i + 1), at(i + 2)
	return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
end

---------------------------------------------------------------------------------------------------
-- People on foot
---------------------------------------------------------------------------------------------------

export type Walker = { model: Model, lift: CFrame, at: CFrame, walk: AnimationTrack?, moving: boolean, speed: number }

function TaleSteps.walker(who: string, at: CFrame, parent: Instance, speed: number?): Walker
	local model = Avatars.make(who, at, parent)
	CollectionService:RemoveTag(model, "Witness")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local walk: AnimationTrack? = nil
	if animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = WALK_ANIMATION
		local ok, track = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		if ok and track then
			track.Looped = true
			walk = track
		end
	end
	return { model = model, lift = at:ToObjectSpace(model:GetPivot()), at = at, walk = walk, moving = false, speed = speed or 7 }
end

local function setMoving(w: Walker, on: boolean)
	if w.moving ~= on then
		w.moving = on
		if w.walk then
			if on then
				w.walk:Play(0.2, 1, w.speed / 14)
			else
				w.walk:Stop(0.2)
			end
		end
	end
end

-- Walks them `dt` nearer to `to`. Returns whether they're there (and then facing the way it does).
function TaleSteps.walkTo(w: Walker, to: CFrame, dt: number): boolean
	local gap = (to.Position - w.at.Position)
	local flat = gap * FLAT
	local stride = w.speed * dt
	if flat.Magnitude <= math.max(stride, 0.2) then
		w.at = CFrame.new(to.Position) * w.at.Rotation:Lerp(to.Rotation, math.min(1, dt * 6))
		setMoving(w, false)
		w.model:PivotTo(w.at * w.lift)
		return true
	end
	local position = w.at.Position + flat.Unit * stride
	-- (up and down with whatever's between here and there)
	position = Vector3.new(position.X, w.at.Position.Y + gap.Y * math.min(1, stride / flat.Magnitude), position.Z)
	w.at = CFrame.new(position) * w.at.Rotation:Lerp(CFrame.lookAlong(Vector3.zero, flat.Unit), math.min(1, dt * 8))
	setMoving(w, true)
	w.model:PivotTo(w.at * w.lift)
	return false
end

-- How much somebody at `at` notices whoever's at `root`, from 0 to 1.
local seeParams = RaycastParams.new()
seeParams.FilterType = Enum.RaycastFilterType.Exclude
function TaleSteps.notices(at: CFrame, root: BasePart, far: number, ignore: { Instance }): number
	local eye = at.Position + Vector3.new(0, 5, 0)
	local to = root.Position - eye
	local gap = to.Magnitude
	if gap > far or math.abs(to.Y) > 14 then
		return 0
	end
	local flat = to * FLAT
	local ahead = flat.Magnitude < 0.1 or at.LookVector:Dot(flat.Unit) > 0.68
	local loud = (root.AssemblyLinearVelocity * FLAT).Magnitude > MOVE.WalkSpeed + 3
	-- (running, right behind somebody, is as good as shouting)
	if not ahead and not (loud and gap < 16) and gap > 4 then
		return 0
	end
	local list = table.clone(ignore)
	table.insert(list, root.Parent :: Instance)
	seeParams.FilterDescendantsInstances = list
	if workspace:Raycast(eye, to, seeParams) then
		return 0
	end
	return math.clamp(1.15 - gap / far, 0.15, 1) * (if loud then 1.5 else 1)
end

local function place(run: any, spot: any): CFrame
	return kit.where(run, spot)
end

-- Whoever's standing about in a step, for as long as it lasts.
local function cast(player: Player, run: any, step: Missions.Step)
	for _, one in step.people or {} do
		local model = Avatars.make(one[1], place(run, one[2]), kit.home())
		CollectionService:RemoveTag(model, "Witness")
		local who = kit.person(one[1])
		if who then
			model.Name = who.name
			Avatars.belongs(model, one[1], player)
		end
		table.insert(run.things, model)
	end
end

-- What's lent for a step (`lend`), waiting where it's kept till they're by it. It's theirs for the rest of
-- the mission. Returns why not, if there's something in the way.
local function lend(player: Player, run: any, step: Missions.Step, root: BasePart): string?
	local spec = step.lend
	if not spec or run.own.lent then
		return nil
	end
	local boat = spec.car == "Boat"
	local at = place(run, spec.at)
	local mine: Model? = run.lent
	if mine and mine.Parent and mine.PrimaryPart and not spec.must and flatGap(mine.PrimaryPart.Position, root.Position) < 260 then
		run.own.lent = mine
		return nil
	end
	local now = VehicleService.getOccupiedCar(player)
	if now and not spec.must and (now:GetAttribute("VehicleType") == "Boat") == boat then
		return nil
	elseif flatGap(at.Position, root.Position) > 190 then
		return nil
	end
	local where = if boat then CFrame.new(at.X, WATER_Y + 2, at.Z) * at.Rotation else at * CFrame.new(0, 3, 0)
	local made = VehicleService.loan(player, spec.car, where, spec.color)
	if not made then
		return if boat then "Get out of your boat. There's another one waiting" else "Get out of your car. There's another one waiting"
	end
	run.lent, run.own.lent, run.own.start = made, made, where
	return nil
end

local function near(run: any, step: Missions.Step, root: BasePart, far: number): boolean
	return step.at == nil or flatGap(root.Position, place(run, step.at).Position) < far
end

---------------------------------------------------------------------------------------------------
-- The kinds
---------------------------------------------------------------------------------------------------

type Tick = (Player, any, Missions.Step, BasePart, number) -> ()
local begin: { [string]: (Player, any, Missions.Step) -> () } = {}
local tick: { [string]: Tick } = {}
-- every frame, for whoever's moving
local frame: { [string]: (Player, any, Missions.Step, number) -> () } = {}
local target: { [string]: (Player, any, Missions.Step) -> (Vector3?, string?) } = {}
TaleSteps.begin, TaleSteps.tick, TaleSteps.frame, TaleSteps.target = begin, tick, frame, target

-- Partners, and outfit members with nothing on, who are close by and could watch.
local function friends(player: Player, at: Vector3): { Player }
	local list = {}
	local with = PartnerService.membersOf(player)
	for _, one in OutfitService.members(player) do
		if one ~= player and not table.find(with, one) and not JobService.hasJob(one) and not one:GetAttribute("Racing") and not one:GetAttribute("Arena") then
			table.insert(with, one)
		end
	end
	for _, one in with do
		local root = one.Character and one.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - at).Magnitude < 90 and not one:GetAttribute("OnDuty") and not one:GetAttribute("Heist") and not one:GetAttribute("Jailed") and not HeatService.isWanted(one) then
			table.insert(list, one)
		end
	end
	return list
end

-- A cutscene, once they're there and nobody's after them.
function tick.scene(player, run, step, root)
	local own = run.own
	if own.playing or os.clock() < (own.wait or 0) then
		return
	elseif HeatService.isWanted(player) then
		run.hint = "Lose the police first"
		return
	elseif not near(run, step, root, step.within or 40) then
		run.hint = nil
		return
	end
	local car = VehicleService.getOccupiedCar(player)
	if car and car.PrimaryPart and car.PrimaryPart.AssemblyLinearVelocity.Magnitude > 8 then
		run.hint = "Pull up here"
		return
	end
	run.hint = nil
	own.playing = true
	local labels: { string }? = nil
	if step.choice then
		labels = {}
		for _, choice in step.choice do
			table.insert(labels :: any, choice.label)
		end
	end
	local set = TaleSets.of(player)
	SceneService.play(player, step.scene :: string, {
		here = if step.at then place(run, step.at) else root.CFrame * CFrame.new(0, -3.1, 0),
		set = set and set.spots, options = labels, friends = friends(player, root.Position),
	}, function(answer)
		if not kit.on(player, run) or run.own ~= own then
			return
		end
		own.playing = false
		if step.after and player.Character and (not step.choice or answer) then
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Sit = false
			end
			player.Character:PivotTo(place(run, step.after) * CFrame.new(0, 3.2, 0))
		end
		local choice = step.choice and answer and step.choice[answer]
		if step.choice and not choice then
			-- (they never got to answer: ask them again)
			own.wait = os.clock() + 4
			return
		elseif choice then
			kit.said(player, run, choice)
			if choice.reply ~= "" then
				TaleSteps.say(player, { step.who or run.mission.who, choice.reply })
			end
		end
		kit.next(player, run)
	end)
end

-- Once round the speedway in a car of theirs, with whoever's lap it is to beat drawn alongside.
function begin.lap(player, run, step)
	local own = run.own
	own.points = { place(run, step.at :: string).Position }
	local long = 0
	for i = 1, #LAP_GATES - 1 do
		table.insert(own.points, place(run, `speedway:{LAP_GATES[i]}`).Position)
	end
	for i = 1, 80 do
		long += (lapAt(own.points, i / 80) - lapAt(own.points, (i - 1) / 80)).Magnitude
	end
	own.gate = 1
	own.beat = if run.mission.tale then long / (step.pace or 46) else TaleBook.lap(player) or long / (step.pace or 46)
end
function tick.lap(player, run, step, root)
	local own = run.own
	local line = place(run, step.at :: string)
	if not run.loan then
		run.hint = "Get to the start line"
		if flatGap(root.Position, line.Position) < 130 then
			run.loan = VehicleService.loan(player, step.car :: string, line * CFrame.new(0, 3, 12), step.color)
			run.hint = if run.loan then nil else "Get out of your car. There's one waiting on the line"
		end
		return
	end
	local car: Model = run.loan
	local chassis = car.PrimaryPart
	if not car.Parent or not chassis then
		kit.again(player, run, "That car's not going anywhere. Line up again.")
		return
	end
	local aboard = VehicleService.getOccupiedCar(player) == car
	if not own.began then
		run.hint = if aboard then "Go when you like. The ghost goes when you do" else "Get in the car on the line"
		if not aboard then
			return
		end
		if not own.ghost then
			own.ghost = ghostOf(car, kit.home())
			own.ghost:PivotTo(line * CFrame.new(-9, 2.4, 0))
			table.insert(run.things, own.ghost)
		end
		if chassis.AssemblyLinearVelocity.Magnitude > 7 then
			own.began = os.clock()
		end
		return
	end
	local took = os.clock() - own.began
	run.hint = `Gate {own.gate} of {#LAP_GATES} · {string.format("%.1f", own.beat)}s to beat`
	if flatGap(chassis.Position, place(run, `speedway:{LAP_GATES[own.gate]}`).Position) < 34 then
		if own.gate < #LAP_GATES then
			own.gate += 1
		elseif took <= own.beat then
			TaleBook.lap(player, took)
			notice:FireClient(player, "info", `{string.format("%.1f", took)} seconds. That's the one to beat now.`)
			kit.next(player, run)
			return
		end
	end
	if took > own.beat + 1.5 then
		kit.again(player, run, `The ghost got there first, in {string.format("%.1f", own.beat)} seconds. Line up again.`)
	end
end
function frame.lap(_, run)
	local own = run.own
	if own.ghost and own.began and own.points then
		local u = math.min(0.999, (os.clock() - own.began) / own.beat)
		-- (off the line gently, like anybody)
		u = if u < 0.12 then u * u / 0.12 * 0.5 + u * 0.5 else u
		local at, ahead = lapAt(own.points, u), lapAt(own.points, u + 0.01)
		own.ghost:PivotTo(CFrame.lookAt(at, ahead) * CFrame.new(0, 2.4, 0))
	end
end
function target.lap(_, run, step)
	local own = run.own
	if own.began then
		return place(run, `speedway:{LAP_GATES[own.gate]}`).Position, `Gate {own.gate}`
	end
	return place(run, step.at :: string).Position, "The start line"
end

-- Things to look at, or do, each with its own prompt. In turn, if it says so.
type Look = { at: string, action: string, name: string, hold: number?, say: { string }?, clue: string?, prop: string?, times: number?, keep: boolean?, flag: string?, tracks: boolean?, last: boolean? }
local function lookAt(player: Player, run: any, step: Missions.Step, i: number)
	local own = run.own
	local spec = (step.look :: { Look })[i]
	local done = own.done
	if not kit.on(player, run) or run.own ~= own or done[i] or (step.ordered and i ~= own.at) then
		return
	end
	own.times[i] = (own.times[i] or 0) + 1
	if own.times[i] < (spec.times or 1) then
		return
	end
	done[i] = true
	own.count += 1
	own.prompts[i]:Destroy()
	if own.props[i] and not spec.keep then
		own.props[i]:Destroy()
	end
	if spec.say then
		TaleSteps.say(player, spec.say)
	end
	if spec.flag then
		TaleSets.light(player, true)
	end
	if spec.clue and run.mission.tale then
		TaleBook.find(player, run.mission.tale, spec.clue)
	end
	-- (`last`: that one's enough, whatever's left)
	if spec.last or own.count >= (step.need or #(step.look :: { Look })) then
		task.delay(if spec.say then 1.6 else 0.3, function()
			if run.own == own then
				kit.next(player, run)
			end
		end)
	elseif step.ordered then
		own.at += 1
		local following = own.prompts[own.at]
		if following then
			following.Enabled = true
		end
	end
end
TaleSteps.lookAt = lookAt

function begin.search(player, run, step)
	local own = run.own
	own.done, own.times, own.prompts, own.props, own.count, own.at = {}, {}, {}, {}, 0, 1
	for i, spec in step.look :: { Look } do
		local at = place(run, spec.at)
		local anchor = PropKit.hidden(kit.home(), "TaleLook", Vector3.one * 0.4, at * CFrame.new(0, if spec.prop then 0.4 else 0, 0))
		table.insert(run.things, anchor)
		if spec.prop then
			local source = ReplicatedStorage:FindFirstChild("TaleProps") and ReplicatedStorage.TaleProps:FindFirstChild(spec.prop)
			if source then
				local prop = source:Clone()
				prop.PrimaryPart.Anchored = true
				prop:PivotTo(at)
				prop.Parent = kit.home()
				own.props[i] = prop
				table.insert(run.things, prop)
			end
		end
		if spec.tracks then
			-- (two dark lines in the dirt, on to the next of them)
			local nextOne = (step.look :: { Look })[i + 1]
			local toward = if nextOne then place(run, nextOne.at).Position else nil
			local along = if toward then CFrame.lookAt(at.Position, Vector3.new(toward.X, at.Y, toward.Z)) else at
			for _, side in { -2.4, 2.4 } do
				local track = PropKit.part(kit.home(), "Track", Vector3.new(1, 0.12, 22), along * CFrame.new(side, 0.05, 0), Color3.fromRGB(84, 62, 46), nil, Enum.Material.Ground)
				track.CanCollide, track.CanQuery, track.CanTouch, track.CastShadow = false, false, false, false
				table.insert(run.things, track)
			end
		end
		local prompt = PropKit.prompt(anchor, "TaleLook", spec.action, spec.name, { hold = spec.hold or 0.4, reach = 9 })
		prompt.Enabled = not step.ordered or i == 1
		prompt:SetAttribute("ForUserId", player.UserId)
		CollectionService:AddTag(prompt, "StoryPrompt")
		prompt.Triggered:Connect(function(who)
			if who == player then
				lookAt(player, run, step, i)
			end
		end)
		own.prompts[i] = prompt
	end
end

function tick.search(_, run, step)
	local own = run.own
	local all = step.look :: { Look }
	if step.ordered then
		local now = all[own.at]
		run.hint = if now then `{now.action}: {now.name}` .. (if (now.times or 1) > 1 then ` ({own.times[own.at] or 0}/{now.times})` else "") else nil
	elseif #all > 1 then
		run.hint = `{step.text} ({own.count}/{step.need or #all})`
	end
end

function target.search(player, run, step)
	local own = run.own
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best, name, gap = nil :: Vector3?, "", math.huge
	for i, spec in step.look :: { Look } do
		if not own.done[i] and (not step.ordered or i == own.at) then
			local at = place(run, spec.at).Position
			local d = if root then (root.Position - at).Magnitude else 0
			if d < gap then
				best, name, gap = at, spec.name, d
			end
		end
	end
	return best, name
end

-- Somebody to follow on foot, who mustn't see you. `path` is where they go: { at, wait?, say? }.
local SHADOW = { See = 46, Lose = 95, Seconds = 1.3 }
function tick.shadow(player, run, step, root, dt)
	local own = run.own
	if not own.walker then
		if near(run, step, root, 170) then
			own.leg, own.pause = 1, 0
			own.walker = TaleSteps.walker(step.who :: string, place(run, (step.path :: any)[1].at), kit.home(), step.pace)
			if kit.person(step.who :: string) then
				Avatars.belongs(own.walker.model, step.who :: string, player)
			end
			own.walker.model.Name = kit.person(step.who :: string).name
			table.insert(run.things, own.walker.model)
		end
		return
	end
	local w: Walker = own.walker
	local gap = flatGap(root.Position, w.at.Position)
	if not own.going then
		run.hint = "Get close enough to follow, and stay out of sight"
		own.going = gap < 80
		return
	end
	local seen = TaleSteps.notices(w.at, root, SHADOW.See, { kit.home() })
	run.meter = math.clamp(run.meter + (if seen > 0 then seen * dt / SHADOW.Seconds else -dt / 4), 0, 1)
	run.lost = math.clamp(run.lost + (if gap > SHADOW.Lose then dt / 9 else -dt / 3), 0, 1)
	run.hint = if run.meter > 0.25 then "They're looking your way! Get behind something" elseif run.lost > 0.2 then "You're losing them" else nil
	if run.meter >= 1 then
		kit.again(player, run, "They saw you. Try again, and keep behind them.")
	elseif run.lost >= 1 then
		kit.again(player, run, "You lost them. They'll be back where they started.")
	elseif own.arrived then
		kit.next(player, run)
	end
end
function frame.shadow(player, run, step, dt)
	local own = run.own
	local w: Walker? = own.walker
	if not w or not own.going or own.arrived then
		return
	end
	local path = step.path :: { any }
	local leg = path[own.leg]
	if TaleSteps.walkTo(w, place(run, leg.at), dt) then
		if not own.said then
			own.said = true
			if leg.say then
				TaleSteps.say(player, leg.say)
			end
		end
		own.pause += dt
		if own.pause >= (leg.wait or 0.4) then
			own.pause, own.said = 0, false
			own.leg += 1
			if own.leg > #path then
				own.leg, own.arrived = #path, true
			end
		end
	end
end
function target.shadow(_, run, step)
	local w: Walker? = run.own.walker
	return if w then w.at.Position else place(run, step.at :: string).Position, kit.person(step.who :: string).name
end

-- Getting to `to` past whoever's on `posts` ({ from, to? }). Dressed for it (`wear`), they only mind
-- anybody running, or in their faces.
local SNEAK = { See = 40, Seconds = 1.1 }
function begin.sneak(player, run, step)
	run.own.guards = {}
	if step.wear and player.Character then
		TaleSteps.disguise(player, step.wear)
	end
end
function tick.sneak(player, run, step, root, dt)
	local own = run.own
	if #own.guards == 0 then
		if near(run, step, root, 200) then
			for _, post in step.posts :: { any } do
				local from = place(run, post[1])
				local w = TaleSteps.walker(step.guard or "guard", from, kit.home(), 5)
				w.model.Name = "Guard"
				table.insert(run.things, w.model)
				table.insert(own.guards, { w = w, from = from, to = if post[2] then place(run, post[2]) else nil, back = false, wait = rng:NextNumber(0, 2), turn = 0 })
			end
		end
		return
	end
	local worst = 0
	for _, guard in own.guards do
		local gap = (guard.w.at.Position - root.Position).Magnitude
		local loud = (root.AssemblyLinearVelocity * FLAT).Magnitude > MOVE.WalkSpeed + 3
		if not step.wear or (loud and gap < 24) or gap < 4.5 then
			worst = math.max(worst, TaleSteps.notices(guard.w.at, root, SNEAK.See, { kit.home() }))
		end
	end
	run.meter = math.clamp(run.meter + (if worst > 0 then worst * dt / SNEAK.Seconds else -dt / 3), 0, 1)
	run.hint = if run.meter > 0.2 then (if step.wear then "Slow down. You're only the waiter" else "Somebody's seen something! Get out of sight") else nil
	if run.meter >= 1 then
		local back = place(run, step.at :: string)
		local character = player.Character
		if character then
			character:PivotTo(back * CFrame.new(0, 3.2, 0))
		end
		kit.again(player, run, "They walked you out. Have another go.")
	elseif (root.Position - place(run, step.to :: string).Position).Magnitude < (step.within or 9) then
		kit.next(player, run)
	end
end
function frame.sneak(_, run, _, dt)
	for _, guard in run.own.guards or {} do
		if guard.wait > 0 then
			guard.wait -= dt
			-- (having a look round while they wait)
			guard.turn += dt
			guard.w.at *= CFrame.Angles(0, math.sin(guard.turn * 0.9) * dt * 0.5, 0)
			guard.w.model:PivotTo(guard.w.at * guard.w.lift)
			setMoving(guard.w, false)
		elseif not guard.to then
			guard.wait = 3
		elseif TaleSteps.walkTo(guard.w, if guard.back then guard.from else guard.to, dt) then
			guard.back = not guard.back
			guard.wait = rng:NextNumber(1.5, 3)
		end
	end
end
function target.sneak(_, run, step)
	return place(run, step.to :: string).Position, step.name
end

-- Standing near people till they've said it all.
function begin.listen(_, run)
	run.own.said, run.own.till, run.own.spot = {}, 0, nil
end
function tick.listen(player, run, step, root)
	local own = run.own
	local left = 0
	local close: number? = nil
	for i, one in step.hear :: { any } do
		if (own.said[i] or 0) < #one.says then
			left += 1
			if (place(run, one.at).Position - root.Position).Magnitude < (step.within or 12) then
				close = close or i
			end
		end
	end
	if left == 0 then
		if os.clock() > own.till then
			kit.next(player, run)
		end
		return
	end
	run.hint = if close then "Listening..." else `{step.text} ({#(step.hear :: { any }) - left}/{#(step.hear :: { any })})`
	if close and os.clock() > own.till then
		local lines = (step.hear :: { any })[close].says
		own.said[close] = (own.said[close] or 0) + 1
		local line = lines[own.said[close]]
		own.till = os.clock() + math.clamp(1.3 + #line[2] * 0.056, 2, 8.5) + 0.3
		TaleSteps.say(player, line)
	end
end
function target.listen(_, run, step)
	for i, one in step.hear :: { any } do
		if ((run.own.said or {})[i] or 0) < #one.says then
			return place(run, one.at).Position, step.name
		end
	end
	return nil, ""
end

-- Driving with somebody aboard, who's got things to say on the way (`says`), in whatever car the
-- player's brought. With `ambush`, there's a load in a truck of its own, and people who want it.
local function chat(player: Player, run: any, step: Missions.Step, dt: number)
	local own = run.own
	local says = step.says or {}
	own.quiet = (own.quiet or 3) - dt
	if own.quiet <= 0 and (own.line or 0) < #says then
		own.line = (own.line or 0) + 1
		local line = says[own.line]
		TaleSteps.say(player, line)
		own.quiet = math.clamp(1.3 + #line[2] * 0.056, 2, 8.5) + (step.gap or 2.2)
	end
end

-- Searchlights over the water: a pool of light going round each of these.
local SWEEP = { Out = 62, Wide = 60, Turn = 0.55, Seconds = 0.8 }
local LAMP = Color3.fromRGB(255, 240, 200)
local function sweepAt(run: any, i: number): Vector3
	local middle = run.own.sweeps[i].middle
	local angle = os.clock() * SWEEP.Turn * (if i % 2 == 0 then -1 else 1) + i * 1.9
	return Vector3.new(middle.X + math.cos(angle) * SWEEP.Out, WATER_Y + 0.5, middle.Z + math.sin(angle) * SWEEP.Out)
end
local function sweeps(run: any, step: Missions.Step)
	run.own.sweeps, run.own.lit = {}, 0
	for i, name in step.sweep or {} do
		local at = place(run, name).Position
		local model = Instance.new("Model")
		model.Name = "Searchlight"
		local foot = CFrame.new(at.X, WATER_Y, at.Z)
		PropKit.rod(model, "Float", 2, 7, foot * CFrame.new(0, -0.8, 0), Color3.fromRGB(196, 74, 62))
		PropKit.rod(model, "Mast", 14, 0.8, foot * CFrame.new(0, 1, 0), Color3.fromRGB(70, 74, 86))
		local lamp = PropKit.part(model, "Lamp", Vector3.new(2, 2, 2), foot * CFrame.new(0, 16, 0), LAMP, Enum.PartType.Ball, Enum.Material.Neon)
		local pool = PropKit.part(model, "Pool", Vector3.new(0.3, SWEEP.Wide, SWEEP.Wide), foot, LAMP, Enum.PartType.Cylinder, Enum.Material.Neon)
		pool.Transparency = 0.72
		pool.CanCollide, pool.CanQuery, pool.CanTouch, pool.CastShadow = false, false, false, false
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.Parent, to.Parent = lamp, pool
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = from, to
		beam.Width0, beam.Width1 = 1.6, SWEEP.Wide * 0.8
		beam.FaceCamera, beam.Segments = true, 1
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.Color = ColorSequence.new(LAMP)
		beam.Transparency = NumberSequence.new(0.6, 0.88)
		beam.Parent = lamp
		model.Parent = kit.home()
		table.insert(run.things, model)
		run.own.sweeps[i] = { middle = at, pool = pool }
	end
end
function frame.ride(_, run)
	for i, one in run.own.sweeps or {} do
		one.pool.CFrame = CFrame.new(sweepAt(run, i)) * CFrame.Angles(0, 0, math.rad(90))
	end
end

function begin.ride(player, run, step)
	run.own.rider = nil
	sweeps(run, step)
	if step.rider then
		local model = Avatars.make(step.rider, place(run, step.at :: string), kit.home())
		CollectionService:RemoveTag(model, "Witness")
		model.Name = kit.person(step.rider).name
		Avatars.belongs(model, step.rider, player)
		run.own.rider = model
		table.insert(run.things, model)
	end
end
function tick.ride(player, run, step, root, dt)
	local own = run.own
	local car = VehicleService.getOccupiedCar(player)
	local chassis = car and car.PrimaryPart
	local driving = car and VehicleService.getDriver(car) == player
	local stuck = lend(player, run, step, root)
	if not own.aboard then
		if step.lend and step.lend.must and (stuck or not own.lent or car ~= own.lent) then
			run.hint = stuck or (if near(run, step, root, 90) then "Get in the boat" else nil)
			return
		end
		run.hint = if near(run, step, root, 60) then (if step.boat then "Bring a boat alongside" else "Bring a car round, with a seat free") else nil
		if car and chassis and driving and flatGap(chassis.Position, place(run, step.at :: string).Position) < (if step.boat then 60 else 34) then
			run.hint = "Pull up"
			if chassis.AssemblyLinearVelocity.Magnitude < 5 and ((car:GetAttribute("VehicleType") == "Boat") == (step.boat == true)) then
				own.seat = if own.rider then Passenger.board(own.rider, car) else nil
				if own.rider and not own.seat then
					run.hint = "There's nowhere for them to sit"
					return
				end
				own.aboard = car
				if step.seconds then
					run.deadline = os.clock() + step.seconds
				end
				run.hint = nil
			end
		end
		return
	end
	if not own.aboard.Parent then
		kit.again(player, run, "That car's gone. They're waiting where you left them.")
		return
	elseif car ~= own.aboard then
		run.hint = "Get back in"
		return
	end
	run.hint = nil
	-- (caught in a searchlight: back to the start of it)
	local caught = false
	for i in own.sweeps do
		caught = caught or (chassis ~= nil and flatGap(chassis.Position, sweepAt(run, i)) < SWEEP.Wide / 2 + 2)
	end
	own.lit = math.clamp((own.lit or 0) + (if caught then dt / SWEEP.Seconds else -dt / 2), 0, 1)
	if caught then
		run.hint = "You're in the light! Get out of it"
	end
	if own.lit >= 1 and chassis then
		own.lit = 0
		local back = place(run, step.at :: string)
		chassis.AssemblyLinearVelocity, chassis.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
		own.aboard:PivotTo(own.start or CFrame.new(back.X, WATER_Y + 2, back.Z) * back.Rotation)
		notice:FireClient(player, "info", "They saw the boat. Back where you started: go round the lights.")
		return
	end
	chat(player, run, step, dt)
	if run.deadline and os.clock() > run.deadline then
		kit.again(player, run, "Too slow. Have another go.")
	elseif chassis and flatGap(chassis.Position, place(run, step.to :: string).Position) < (if step.boat then 60 else 40) then
		run.hint = "Pull up here"
		if chassis.AssemblyLinearVelocity.Magnitude < 8 then
			kit.next(player, run)
		end
	end
end
function target.ride(_, run, step)
	if run.own.aboard then
		return place(run, step.to :: string).Position, step.name
	end
	return place(run, step.at :: string).Position, if step.rider then kit.person(step.rider).name else ""
end

local LOAD = 45 -- seconds of being got at before there's nothing left of it
function begin.protect(player, run, step)
	for i, name in step.ambush :: { string } do
		local help = step.helps and step.helps[i]
		local tale, how = string.match(if help then help[1] else "", "^(%w+)=(%w+)$")
		local helped = tale ~= nil and player:GetAttribute(`Ending_{tale}`) == how
		table.insert(run.spots, { at = place(run, name).Position, crew = {}, awake = false, got = false, help = if helped then help else nil })
	end
	run.own.load = 1
end
function tick.protect(player, run, step, root, dt)
	local own = run.own
	local truck = run.loan
	if not truck then
		local at = place(run, step.at :: string)
		run.hint = `Get to {string.lower(step.name or "The truck")}`
		if flatGap(root.Position, at.Position) < 70 then
			run.loan = VehicleService.loan(player, step.car or "Van", at * CFrame.new(0, 3, 0), step.color)
			if not run.loan then
				run.hint = `Get out of your car. You're taking {string.lower(step.name or "The truck")}`
			elseif step.rider then
				local model = Avatars.make(step.rider, at * CFrame.new(6, 0, 0), kit.home())
				Avatars.belongs(model, step.rider, player)
				CollectionService:RemoveTag(model, "Witness")
				table.insert(run.things, model)
				Passenger.board(model, run.loan)
			end
		end
		return
	end
	local chassis = truck.PrimaryPart
	if not truck.Parent or not chassis or truck:GetAttribute("Sinking") or own.load <= 0 then
		kit.again(player, run, "The load's gone. There's another one where you found it.")
		return
	end
	local aboard = VehicleService.getOccupiedCar(player) == truck
	local fighting, left = false, 0
	for _, spot in run.spots do
		if not spot.got then
			left += 1
			local gap = flatGap(chassis.Position, spot.at)
			if not spot.awake and gap < 95 then
				spot.awake = true
				if spot.help then
					TaleSteps.say(player, { spot.help[2], spot.help[3] })
				else
					notice:FireClient(player, "info", "They're waiting for you up ahead")
				end
				for _ = 1, if spot.help then 1 else step.count or 3 do
					table.insert(spot.crew, kit.rook(spot.at, rng:NextNumber(6, 14), 18, nil, step.foes))
				end
			elseif spot.awake then
				if Fighters.standing(spot.crew) == 0 then
					spot.got = true
				elseif gap < 130 then
					fighting = true
					own.load -= dt / LOAD
				end
			end
		end
	end
	run.hint = if fighting then `See them off! Load: {math.max(0, math.ceil(own.load * 100))}%` elseif not aboard then `Get in {string.lower(step.name or "The truck")}` else nil
	if aboard and not fighting then
		chat(player, run, step, dt)
	end
	if aboard and flatGap(chassis.Position, place(run, step.to :: string).Position) < 45 then
		if left > 0 then
			run.hint = "There's still somebody on the road back there"
		elseif chassis.AssemblyLinearVelocity.Magnitude < 12 then
			kit.next(player, run)
		else
			run.hint = "Pull up here"
		end
	end
end
function target.protect(_, run, step)
	local truck = run.loan
	if not truck or not truck.PrimaryPart then
		return place(run, step.at :: string).Position, step.name or "The truck"
	end
	for _, spot in run.spots do
		if spot.awake and not spot.got and Fighters.standing(spot.crew) > 0 then
			return spot.at, "The Rooks"
		end
	end
	return place(run, step.to :: string).Position, step.name
end

-- After a boat, from `at` by way of `course` to wherever it gives out. Keep close and its lead goes;
-- drop back too far for too long and it's away.
local CHASE = { Close = 70, Far = 420, Seconds = 16 }
-- It's stopped, with something aboard worth having.
local function grab(player: Player, run: any, step: Missions.Step, boat: Model)
	local own = run.own
	local spec = step.take :: { prop: string, name: string }
	local chassis = boat.PrimaryPart :: BasePart
	local props = ReplicatedStorage:FindFirstChild("TaleProps")
	local source = props and props:FindFirstChild(spec.prop)
	local at = chassis.CFrame * CFrame.new(0, chassis.Size.Y / 2 + 0.6, chassis.Size.Z / 2 - 3)
	local anchor = PropKit.hidden(boat, "TaleTake", Vector3.one * 0.4, at)
	anchor.Anchored, anchor.Massless = false, true
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = chassis, anchor
	weld.Parent = anchor
	if source and source:IsA("Model") then
		local prop = source:Clone()
		prop:PivotTo(at)
		for _, p in prop:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored, p.Massless = false, true
				p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
			end
		end
		local hold = Instance.new("WeldConstraint")
		hold.Part0, hold.Part1 = chassis, prop.PrimaryPart :: BasePart
		hold.Parent = prop.PrimaryPart
		prop.Parent = boat
	end
	local prompt = PropKit.prompt(anchor, "TaleTake", "Grab", spec.name, { hold = 0.4, reach = 26 })
	prompt:SetAttribute("ForUserId", player.UserId)
	CollectionService:AddTag(prompt, "StoryPrompt")
	-- (own.grab: for the tests, too)
	function own.grab()
		if kit.on(player, run) and run.own == own then
			kit.next(player, run)
		end
	end
	prompt.Triggered:Connect(function(who)
		if who == player then
			own.grab()
		end
	end)
end

function tick.chase(player, run, step, root, dt)
	local own = run.own
	local stuck = lend(player, run, step, root)
	local boat: Model? = own.boat
	if not boat then
		if flatGap(root.Position, place(run, step.at :: string).Position) < 340 then
			local from = place(run, step.at :: string)
			local stops = { from.Position }
			for _, name in step.course :: { string } do
				local way = WaterRoute.find(stops[#stops], place(run, name).Position)
				for i = 2, if way then #way - 1 else 0 do
					table.insert(stops, (way :: any)[i])
				end
			end
			own.stops, own.leg = stops, 2
			local made = VehicleService.spawn("Boat", step.color or Color3.fromRGB(176, 62, 56), CFrame.new(from.X, WATER_Y + 2, from.Z) * from.Rotation)
			made.Name = "StoryBoat"
			made:SetAttribute("Npc", true)
			own.boat = made
			table.insert(run.things, made)
			if step.who then
				local model = Avatars.make(step.who, from, kit.home())
				if kit.person(step.who) then
					Avatars.belongs(model, step.who, player)
				end
				CollectionService:RemoveTag(model, "Witness")
				table.insert(run.things, model)
				Passenger.board(model, made, true)
			end
		end
		return
	end
	local chassis = boat.PrimaryPart
	if not boat.Parent or not chassis then
		kit.again(player, run, "They're gone. Pick them up again where they set off.")
		return
	end
	local gap = flatGap(root.Position, chassis.Position)
	own.gap = gap
	if own.stopped then
		run.hint = `Pull alongside and grab {string.lower((step.take :: any).name)}`
		return
	elseif not own.going then
		run.hint = stuck or "Get a boat out after them"
		own.going = gap < 170
		return
	end
	run.meter = math.clamp(run.meter + (if gap < CHASE.Close then dt / (step.seconds or CHASE.Seconds) else -dt / 40), 0, 1)
	run.lost = math.clamp(run.lost + (if gap > CHASE.Far then dt / 12 else -dt / 4), 0, 1)
	run.hint = if run.lost > 0.2 then "They're getting away!" elseif gap < CHASE.Close then `Stay with them · {math.floor(run.meter * 100)}%` else "Get up close"
	if run.lost >= 1 then
		kit.again(player, run, "They got away. They'll be back where they set off.")
	elseif run.meter >= 1 then
		VehicleService.setAIInput(boat, { throttle = 0, steer = 0, parked = true })
		run.carAt = chassis.Position
		if step.take then
			own.stopped = true
			grab(player, run, step, boat)
		else
			kit.next(player, run)
		end
	end
end
function frame.chase(_, run)
	local own = run.own
	local boat: Model? = own.boat
	local chassis = boat and boat.PrimaryPart
	if not boat or not chassis or not own.going or not own.stops or own.stopped then
		return
	end
	local to = own.stops[own.leg]
	if flatGap(chassis.Position, to) < 45 then
		-- (round again, if nobody's caught them by the end)
		own.leg = own.leg % #own.stops + 1
		to = own.stops[own.leg]
	end
	local way = chassis.CFrame:PointToObjectSpace(Vector3.new(to.X, chassis.Position.Y, to.Z))
	local turn = math.atan2(way.X, -way.Z)
	local gap = own.gap or 100
	local pace = (if gap > 220 then 0.45 elseif gap > 110 then 0.7 else 0.92) * (if math.abs(turn) > 0.9 then 0.5 else 1)
	VehicleService.setAIInput(boat, { throttle = pace, steer = math.clamp(turn * 1.6, -1, 1) })
end
function target.chase(_, run, step)
	local chassis = run.own.boat and run.own.boat.PrimaryPart
	return if chassis then chassis.Position else place(run, step.at :: string).Position, "The boat"
end

---------------------------------------------------------------------------------------------------
-- Puzzles: a page of rows, and one of them's what's wanted
---------------------------------------------------------------------------------------------------

type Round = { ask: string, rows: { { string } }, right: number }
local function money(n: number): string
	return `${n // 1000},{string.format("%03d", n % 1000)}`
end
TaleSteps.puzzles = {
	-- the same page in two books: which line's been changed?
	ledger = function(round: number): Round
		local rows, right = {}, rng:NextInteger(1, 7)
		for i = 1, 7 do
			local n = rng:NextInteger(1100, 9800)
			local other = n
			if i == right then
				-- (harder to spot each time)
				local step = if round == 1 then 1000 elseif round == 2 then 100 else 10
				other += if (n // step) % 10 == 9 then -step else step
			end
			table.insert(rows, { money(n), money(other) })
		end
		return { ask = "Two books, one page. Which line doesn't match?", rows = rows, right = right }
	end,
	adding = function(round: number): Round
		local a, b = rng:NextInteger(6, 12 + round * 9), rng:NextInteger(4, 9 + round * 8)
		local right = rng:NextInteger(1, 4)
		local used, rows = { [a + b] = true }, {}
		for i = 1, 4 do
			local n = a + b
			while i ~= right and used[n] do
				n = a + b + rng:NextInteger(-6, 6)
			end
			used[n] = true
			table.insert(rows, { tostring(n) })
		end
		return { ask = `{a} + {b} = ?`, rows = rows, right = right }
	end,
} :: { [string]: (number) -> Round }

local function deal(player: Player, run: any, step: Missions.Step)
	local own = run.own
	own.page = TaleSteps.puzzles[step.puzzle :: string](own.round)
	puzzleEvent:FireClient(player, { title = step.name or step.text, ask = own.page.ask, rows = own.page.rows, round = own.round, of = step.rounds or 3 })
end
function begin.puzzle(_, run)
	run.own.round = 1
end
function tick.puzzle(player, run, step, root)
	local own = run.own
	if near(run, step, root, step.within or 14) then
		if not own.page then
			deal(player, run, step)
		end
	elseif own.page then
		own.page = nil
		puzzleEvent:FireClient(player, nil)
	end
end
function TaleSteps.answer(player: Player, run: any, step: Missions.Step, index: unknown): boolean
	local own = run.own
	if step.kind ~= "puzzle" or not own.page then
		return false
	end
	local right = index == own.page.right
	if right then
		own.round += 1
		if own.round > (step.rounds or 3) then
			own.page = nil
			puzzleEvent:FireClient(player, nil)
			kit.next(player, run)
			return true
		end
	end
	deal(player, run, step)
	return right
end

---------------------------------------------------------------------------------------------------
-- Dressing up
---------------------------------------------------------------------------------------------------

-- One of the tales' coats over whatever they have on (till `undress`).
function TaleSteps.disguise(player: Player, name: string)
	local character = player.Character
	if character then
		TaleSteps.undress(player)
		Avatars.wear(character, { name })
	end
end
function TaleSteps.undress(player: Player)
	if TaleSets.of(player) then
		return
	end
	for _, child in player.Character and player.Character:GetChildren() or {} do
		if child:GetAttribute("TaleWear") then
			child:Destroy()
		end
	end
end

-- The hour, the sky and the harbor light, while a step lasts.
local function sky(player: Player, clock: number?, weather: string?, dark: boolean?)
	player:SetAttribute("TaleDark", dark)
	player:SetAttribute("TaleWeather", weather)
	player:SetAttribute("TaleClock", clock)
end

-- What every kind needs as it starts: a memory's place, and whoever's standing about.
function TaleSteps.ready(player: Player, run: any, step: Missions.Step)
	local own = {}
	run.own = own
	if step.set then
		TaleSets.enter(player, step.set)
	elseif TaleSets.of(player) then
		TaleSets.leave(player)
	end
	if not kit.on(player, run) or run.own ~= own then
		return
	end
	if not step.set then
		sky(player, step.clock, step.weather, step.dark)
	end
	if step.burning then
		TaleSets.burn(player)
	end
	cast(player, run, step)
	-- (nobody's in two places: StoryController)
	local away = { [step.away or ""] = true, [step.rider or ""] = true, [if step.kind == "shadow" or step.kind == "chase" or (step.kind == "talk" and step.at) then step.who or "" else ""] = true }
	for _, one in step.people or {} do
		away[one[1]] = true
	end
	for _, who in step.cast or {} do
		away[who] = true
	end
	-- (and whoever's stayed since an earlier step)
	for _, thing in run.kept do
		away[thing:GetAttribute("Who") or ""] = true
	end
	away[""] = nil
	local names = {}
	for who in away do
		table.insert(names, who)
	end
	player:SetAttribute("StoryAway", if #names > 0 then table.concat(names, " ") else nil)
	if step.title then
		Remotes.event("TaleTitle"):FireClient(player, step.title)
	end
	local start = begin[step.kind]
	if start then
		start(player, run, step)
	end
	own.ready = true
end

-- The step's over, or it's been put down.
function TaleSteps.clear(player: Player, run: any, whole: boolean)
	if run.own and run.own.page then
		puzzleEvent:FireClient(player, nil)
	end
	run.own = {}
	SceneService.stop(player)
	if whole then
		player:SetAttribute("StoryAway", nil)
		TaleSets.leave(player)
		sky(player, nil, nil, nil)
		TaleSteps.undress(player)
		Keepsakes.dress(player)
	end
end

function TaleSteps.init(lent: Kit)
	kit = lent
end

return TaleSteps
