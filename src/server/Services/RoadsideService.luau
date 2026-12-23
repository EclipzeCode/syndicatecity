--!strict
-- Roadside scenes (Shared/Roadside): every so often a player on an ordinary drive finds somebody (or
-- something) at the side of the road ahead. Only they can talk to them, driving past costs nothing, and
-- it's gone again once they're out of the way.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Roadside = require(ReplicatedStorage.Shared.Roadside)
local Analytics = require(script.Parent.Parent.Analytics)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local SideProps = require(script.Parent.Parent.Vehicles.SideProps)
local StreetProps = require(script.Parent.Parent.Vehicles.StreetProps)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local GuideService = require(script.Parent.GuideService)
local HeatService = require(script.Parent.HeatService)
local JobService = require(script.Parent.JobService)
local SideService = require(script.Parent.SideService)
local StoryService = require(script.Parent.StoryService)
local VehicleService = require(script.Parent.VehicleService)

local GROUP = "road"
local TALK_REACH = 20
-- (from the middle of the road)
local VERGE = { 15, 19, 23 }
local ARRIVE = 45

local RoadsideService = {}

type Place = { at: Vector3, name: string }
type Going = { kind: "lift" | "bet", to: Place, studs: number, endsAt: number?, who: any?, seat: Seat?, npc: Model?, told: boolean? }
type Scene = { def: Roadside.Scene, things: { Instance }, npc: Model, at: Vector3, to: Place?, seconds: number, endsAt: number, busy: boolean }

local notice = Remotes.event("Notice")
local sayEvent = Remotes.event("NpcSay")
local rng = Random.new()
local home: Folder
local scenes: { [Player]: Scene } = {}
local going: { [Player]: Going } = {}
local nextAt: { [Player]: number } = {}
local last: { [Player]: string } = {}
local paused = false

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function later(player: Player)
	nextAt[player] = os.clock() + rng:NextNumber(Roadside.Every[1], Roadside.Every[2])
end

local function clear(player: Player)
	local scene = scenes[player]
	if scene then
		scenes[player] = nil
		for _, thing in scene.things do
			thing:Destroy()
		end
		if not going[player] and player.Parent then
			SideService.show(player, GROUP, nil)
		end
	end
end

local function stop(player: Player)
	local trip = going[player]
	if trip then
		going[player] = nil
		if trip.seat then
			trip.seat.Disabled = false
		end
		if trip.npc then
			trip.npc:Destroy()
		end
		if player.Parent then
			SideService.show(player, GROUP, nil)
		end
	end
end

local function free(player: Player): boolean
	return not SideService.busy(player) and not going[player] and not GuideService.isActive(player) and not StoryService.isOn(player)
		and not JobService.hasJob(player) and not HeatService.isWanted(player) and SideService.line(player, "casino") == "" and SideService.line(player, "train") == ""
end

-- A place on the verge a little way on, the way they're heading: where, and facing the road.
local function verge(car: BasePart): CFrame?
	local velocity = car.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	if velocity.Magnitude < 12 then
		return nil
	end
	local way, here = velocity.Unit, car.Position
	local choices: { CFrame } = {}
	for _, id in RoadGraph.ids do
		local node = RoadGraph.nodes[id]
		local offset = (node.position - here) * Vector3.new(1, 0, 1)
		if offset.Magnitude < Roadside.Ahead.Max + 300 and math.abs(node.position.Y - here.Y) < 25 then
			for _, other in node.links do
				local along = (RoadGraph.nodes[other].position - node.position) * Vector3.new(1, 0, 1)
				-- (points along each stretch of road leading the same way)
				for part = 0.3, 0.7, 0.2 do
					local point = node.position:Lerp(RoadGraph.nodes[other].position, part)
					local gap = (point - here) * Vector3.new(1, 0, 1)
					if along.Magnitude > 90 and gap.Magnitude > Roadside.Ahead.Min and gap.Magnitude < Roadside.Ahead.Max and gap.Unit:Dot(way) > 0.8 and along.Unit:Dot(way) > 0.6 then
						table.insert(choices, CFrame.lookAlong(point, along.Unit))
					end
				end
			end
		end
	end
	rng:Shuffle(choices)
	for i = 1, math.min(#choices, 8) do
		for _, out in VERGE do
			local side = StreetProps.ground((choices[i] * CFrame.new(out, 0, 0)).Position)
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = CollectionService:GetTagged("Vehicle")
			local under = workspace:Raycast(side + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0), params)
			local surface = under and under.Instance:GetAttribute("Surface")
			if under and surface ~= "asphalt" and math.abs(side.Y - choices[i].Y) < 5
				and #workspace:GetPartBoundsInBox(CFrame.new(side + Vector3.new(0, 5, 0)), Vector3.new(9, 7, 9)) == 0 then
				return CFrame.lookAlong(side, -choices[i].RightVector)
			end
		end
	end
	return nil
end

-- Somewhere to go that's far enough away, by road.
local function somewhere(from: Vector3, near: number, far: number): (Place?, number)
	local list = {}
	for _, place in Missions.Places :: any do
		local straight = (place.at - from).Magnitude
		if straight > near * 0.5 and straight < far then
			table.insert(list, place)
		end
	end
	rng:Shuffle(list)
	for i = 1, math.min(#list, 6) do
		local studs = RoadGraph.routeLength(from, list[i].at)
		if studs >= near and studs <= far * 1.4 then
			return list[i], studs
		end
	end
	return nil, 0
end

local function pay(player: Player, amount: number, text: string)
	EconomyService.grant(player, "dirty", amount, "roadside")
	notice:FireClient(player, "roadside", `{text} {SideService.money(amount)}.`)
end

local function helped(player: Player)
	FeatService.count(player, "roadside")
end

-- A hitchhiker gets into an empty seat, which nobody else can have till they're out. Returns it.
local function board(npc: Model, car: Model): Seat?
	local chassis = car.PrimaryPart
	local root = npc.PrimaryPart or npc:FindFirstChild("HumanoidRootPart") :: BasePart?
	local seat: Seat? = nil
	for _, one in car:GetDescendants() do
		if one:IsA("Seat") and not one.Occupant and not seat then
			seat = one
		end
	end
	if not chassis or not root or not seat then
		return nil
	end
	seat.Disabled = true
	for _, p in npc:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
		elseif p:IsA("ProximityPrompt") then
			p:Destroy()
		end
	end
	npc:PivotTo(seat.CFrame * CFrame.new(0, 1.6, 0.2))
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = seat, root
	weld.Parent = root
	for _, p in npc:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	local humanoid = npc:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.EvaluateStateMachine = false
	end
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = "rbxassetid://2506281703"
		pcall(function()
			local track = animator:LoadAnimation(animation)
			track.Looped = true
			track:Play(0)
		end)
	end
	return seat
end

local answer: { [string]: (Player, Scene, number) -> string? } = {}

function answer.lift(player, scene, index)
	if index ~= 1 then
		return "No trouble. Somebody'll stop."
	end
	local car = VehicleService.getPlayerCar(player)
	local to = scene.to :: Place
	if not car or not car.PrimaryPart or (car.PrimaryPart.Position - scene.at).Magnitude > 90 then
		scene.busy = false
		return "In what? Bring your car over."
	end
	local seat = board(scene.npc, car)
	if not seat then
		return "There's no room in there for me. Thanks, though."
	end
	-- (they go with the car now, not the scene)
	table.remove(scene.things, table.find(scene.things, scene.npc) :: number)
	going[player] = { kind = "lift", to = to, studs = RoadGraph.routeLength(scene.at, to.at), who = Roadside.pick(Roadside.Lift.Kinds, rng:NextNumber()), npc = scene.npc, seat = seat }
	return nil
end

function answer.breakdown(player, _, index)
	helped(player)
	if index == 1 then
		pay(player, Roadside.Breakdown.Fixed, "They insisted on paying you.")
		return "You're a wizard! Take this. No, really, take it."
	end
	EconomyService.grant(player, "dirty", Roadside.Breakdown.Tools, "roadside")
	HeatService.add(player, Roadside.Breakdown.Heat)
	notice:FireClient(player, "roadside", `The toolbox is worth {SideService.money(Roadside.Breakdown.Tools)}. They're on the phone already.`)
	return "Hey! Hey, that's my dad's!"
end

function answer.crate(player, _, index)
	helped(player)
	if index == 1 then
		pay(player, Roadside.Crate.Keep, "Watches. All of it's worth")
		if rng:NextNumber() < Roadside.Crate.Tracked then
			task.delay(6, function()
				if player.Parent then
					HeatService.raiseTo(player, Roadside.Crate.Heat)
					notice:FireClient(player, "info", "There was a tracker in the crate. The police know where it went.")
				end
			end)
		end
		return nil
	end
	pay(player, Roadside.Crate.Reward, "Somebody was very glad to hear from you. A reward of")
	return nil
end

function answer.bet(player, scene, index)
	if index ~= 1 then
		return "Suit yourself."
	elseif not VehicleService.getPlayerCar(player) then
		scene.busy = false
		return "You'd need a car for that."
	elseif not EconomyService.spend(player, "dirty", Roadside.Bet.Stake, "roadsideBet") then
		scene.busy = false
		return "Come back when you've got five hundred on you."
	end
	local to = scene.to :: Place
	going[player] = { kind = "bet", to = to, studs = RoadGraph.routeLength(scene.at, to.at), endsAt = workspace:GetServerTimeNow() + scene.seconds + 4 }
	return "Go on, then. Clock's running!"
end

local function talk(player: Player)
	local scene = scenes[player]
	local root = rootOf(player)
	if not scene or scene.busy or not root or (root.Position - scene.at).Magnitude > TALK_REACH then
		return
	end
	local def = scene.def
	local line = def.line:gsub("{place}", if scene.to then scene.to.name else ""):gsub("{seconds}", tostring(scene.seconds))
	StoryService.chat(player, scene.npc, { name = def.name, does = def.does, color = def.color }, line, def.options, function(index)
		if scenes[player] ~= scene or scene.busy then
			return nil
		end
		scene.busy = true
		local reply = answer[def.id](player, scene, index)
		if scene.busy then
			Analytics.event(player, "Roadside", index, { def.id })
			SideService.show(player, GROUP, nil)
			-- (a moment to hear what they say)
			task.delay(if def.id == "crate" then 0.2 else 9, function()
				if scenes[player] == scene then
					clear(player)
				end
			end)
		end
		return reply
	end)
end

-- Puts scene `id` (or one picked by chance) out for them. Returns whether there was somewhere for it.
function RoadsideService.start(player: Player, id: string?, at: CFrame?): boolean
	local car = VehicleService.getOccupiedCar(player)
	local spot = at or (car and car.PrimaryPart and verge(car.PrimaryPart))
	if not spot then
		return false
	end
	local def = if id then Roadside.get(id) else nil
	while not def do
		local pick = Roadside.pick(Roadside.List, rng:NextNumber())
		def = if pick.id ~= last[player] then pick else nil
	end
	local d = def :: Roadside.Scene
	local to: Place?, seconds = nil, 0
	if d.id == "lift" or d.id == "bet" then
		local limits: any = if d.id == "lift" then Roadside.Lift else Roadside.Bet
		local place, studs = somewhere(spot.Position, limits.Near, limits.Far)
		if not place then
			return false
		end
		to, seconds = place, Roadside.betSeconds(studs)
	end
	clear(player)
	local things: { Instance } = {}
	local npc: Model
	if d.id == "crate" then
		npc = SideProps.put(home, "SideCrate", spot)
		npc.PrimaryPart = npc:FindFirstChildWhichIsA("BasePart")
	else
		npc = Avatars.make(d.kind, spot, home, d.color)
		npc.Name = d.name
		CollectionService:RemoveTag(npc, "Witness")
		if d.id == "breakdown" then
			-- (their car, off the road behind them with the hood smoking)
			local broken = VehicleService.spawn("Sedan", Color3.fromRGB(196, 178, 148), spot * CFrame.new(-7, 2.4, 1) * CFrame.Angles(0, math.rad(90), 0))
			broken:SetAttribute("BrokenDown", true)
			broken:SetAttribute("ShotDamage", 1)
			broken.Name = "StrandedCar"
			VehicleService.setAIInput(broken, { throttle = 0, steer = 0, parked = true } :: any)
			table.insert(things, broken)
		end
	end
	table.insert(things, npc)
	local root = npc.PrimaryPart or npc:FindFirstChild("HumanoidRootPart") :: BasePart
	local prompt = PropKit.prompt(root, "RoadsidePrompt", if d.id == "crate" then "Look inside" else "Talk", d.name, { hold = 0, reach = 14 })
	prompt:SetAttribute("ForUserId", player.UserId)
	CollectionService:AddTag(prompt, "StoryPrompt")
	prompt.Triggered:Connect(function(who)
		if who == player then
			talk(player)
		end
	end)
	scenes[player] = { def = d, things = things, npc = npc, at = spot.Position, to = to, seconds = seconds, endsAt = os.clock() + Roadside.Seconds, busy = false }
	last[player] = d.id
	SideService.show(player, GROUP, { line = if d.id == "crate" then "Something fell off a truck. Pull over and get out" else "Somebody's flagging you down. Pull over and get out", target = spot.Position, name = d.name, color = d.color })
	return true
end

local function arrive(player: Player, trip: Going)
	if trip.kind == "bet" then
		stop(player)
		FeatService.count(player, "roadside")
		pay(player, Roadside.Bet.Win, "Made it! Freddy pays up:")
		return
	end
	local kind = trip.who
	local npc = trip.npc
	local car = VehicleService.getPlayerCar(player)
	going[player] = nil
	if trip.seat then
		trip.seat.Disabled = false
	end
	SideService.show(player, GROUP, nil)
	helped(player)
	FeatService.count(player, "lifts")
	pay(player, math.max(200, Roadside.fare(trip.studs, kind.scale)), "For the ride:")
	sayEvent:FireClient(player, nil, kind.line, "Hitchhiker")
	if kind.id == "officer" then
		HeatService.add(player, -30)
	end
	if npc and npc.Parent and car then
		local root = npc.PrimaryPart or npc:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.Anchored = true
			local weld = root:FindFirstChildOfClass("WeldConstraint")
			if weld then
				weld:Destroy()
			end
			local side = StreetProps.ground((car:GetPivot() * CFrame.new(9, 0, 0)).Position)
			npc:PivotTo(CFrame.lookAt(side, side + car:GetPivot().LookVector * Vector3.new(1, 0, 1)) * CFrame.new(0, 3, 0))
		end
		task.delay(12, function()
			npc:Destroy()
		end)
	end
end

local function step(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	local trip = going[player]
	if trip then
		local car = VehicleService.getPlayerCar(player)
		local gap = ((root.Position - trip.to.at) * Vector3.new(1, 0, 1)).Magnitude
		if trip.kind == "lift" and (not trip.npc or not trip.npc.Parent or not car or player:GetAttribute("Jailed")) then
			stop(player)
			notice:FireClient(player, "info", "Your passenger decided to walk.")
		elseif trip.endsAt and workspace:GetServerTimeNow() > trip.endsAt then
			stop(player)
			notice:FireClient(player, "info", "Out of time. Freddy keeps your five hundred.")
		elseif gap < ARRIVE and VehicleService.getOccupiedCar(player) ~= nil and (trip.kind == "bet" or root.AssemblyLinearVelocity.Magnitude < 14) then
			arrive(player, trip)
		else
			if trip.who and trip.who.id == "wanted" and gap < trip.studs * 0.45 and not trip.told then
				-- (what they didn't mention)
				trip.told = true
				HeatService.raiseTo(player, 45)
				sayEvent:FireClient(player, nil, "So, funny story. Those sirens might be for me.", "Hitchhiker")
			end
			SideService.show(player, GROUP, {
				line = if trip.kind == "bet" then `Get to {trip.to.name}` elseif gap < ARRIVE then "Pull up here" else `Take them to {trip.to.name}`,
				target = trip.to.at,
				name = trip.to.name,
				color = Color3.fromRGB(126, 196, 108),
				endsAt = trip.endsAt,
			})
		end
		return
	end
	local scene = scenes[player]
	if scene then
		local gap = (root.Position - scene.at).Magnitude
		if not scene.busy and (os.clock() > scene.endsAt or gap > Roadside.GiveUp or not free(player)) then
			clear(player)
		end
		return
	end
	if not paused and os.clock() >= (nextAt[player] or 0) then
		local car = VehicleService.getOccupiedCar(player)
		local kind = car and car:GetAttribute("VehicleType")
		if car and kind ~= "Boat" and kind ~= "Plane" and VehicleService.getDriver(car) == player and free(player) then
			if RoadsideService.start(player) then
				later(player)
			else
				nextAt[player] = os.clock() + 12
			end
		end
	end
end

function RoadsideService.init()
	home = Instance.new("Folder")
	home.Name = "Roadside"
	home.Parent = workspace
	Players.PlayerAdded:Connect(later)
	for _, player in Players:GetPlayers() do
		later(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		clear(player)
		stop(player)
		nextAt[player], last[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				step(player)
			end
		end
	end)
end

-- Studio test hooks (Tools.ServerTestsSide)

function RoadsideService.debugPause(on: boolean)
	paused = on
end

function RoadsideService.debugScene(player: Player): Scene?
	return scenes[player]
end

function RoadsideService.debugGoing(player: Player): Going?
	return going[player]
end

function RoadsideService.debugTalk(player: Player)
	talk(player)
end

function RoadsideService.debugVerge(car: Model): CFrame?
	return verge(car.PrimaryPart :: BasePart)
end

function RoadsideService.debugClear(player: Player)
	clear(player)
	stop(player)
end

return RoadsideService
