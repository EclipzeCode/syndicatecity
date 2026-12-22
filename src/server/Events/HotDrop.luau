--!strict
-- The hot drop (Config.Events.HotDrop): a valuable crate comes down on a parachute at one of the
-- roadside spots. The first player there straps it on and takes it to any of three buyers; a car
-- stopped beside them for a few seconds takes it off them, by the same rule as a rival's car
-- (RetaliationService). The police are all over the place it lands for the first minute.
--
-- It's dropped where they stood when its carrier goes down, is arrested, leaves, or takes to the
-- water or the air. EventService runs it: start() makes one, step() moves it on and says when it's
-- over, view() is what everyone's told.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local EconomyService = require(script.Parent.Parent.Services.EconomyService)
local HeatService = require(script.Parent.Parent.Services.HeatService)
local PartnerService = require(script.Parent.Parent.Services.PartnerService)
local PoliceService = require(script.Parent.Parent.Services.PoliceService)
local VehicleService = require(script.Parent.Parent.Services.VehicleService)

local CFG = Config.Events.HotDrop
local CATCH = Config.Retaliation

local BOX = Vector3.new(4, 3.6, 4)
local GREEN = Color3.fromRGB(74, 92, 62)
local GOLD = Color3.fromRGB(255, 200, 60)
local ORANGE = Color3.fromRGB(255, 122, 48)

export type Buyer = { name: string, position: Vector3 }
export type HotDrop = {
	id: string,
	stage: "falling" | "down" | "carried",
	place: string,
	-- where the crate is: on the ground, or with its carrier
	position: Vector3,
	buyers: { Buyer },
	crate: Model,
	fall: Tween,
	rings: Folder,
	carrier: Player?,
	-- all os.clock()
	landsAt: number,
	overAt: number,
	safeUntil: number,
	swarmUntil: number,
	grabbed: boolean,
	-- the last dry ground the carrier was over: where the crate goes if they lose it
	lastGround: Vector3,
	thief: Player?,
	taking: number,
	toldWanted: number,
	result: string?,
	joins: (Player) -> boolean,
	changed: (HotDrop) -> (),
}

local HotDrop = {}

local notice = Remotes.event("Notice")
local rng = Random.new()

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

local function say(player: Player, kind: string, text: string)
	if player.Parent == Players then
		notice:FireClient(player, kind, text)
	end
end

local function money(amount: number): string
	local text = string.reverse(tostring(amount))
	return "$" .. (string.gsub(string.reverse((string.gsub(text, "(%d%d%d)", "%1,"))), "^,", ""))
end

local function flat(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Where the player is, if they're up and about.
local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if player.Parent ~= Players or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil
	end
	return if root.Anchored or player:GetAttribute("Jailed") or root.Position.Y < -60 then nil else root
end

local function crewKey(player: Player): Player
	return PartnerService.hostOf(player) or player
end

-- In a boat or a plane, where nobody on the road could get at them.
local function offRoad(player: Player): boolean
	local vehicle = VehicleService.getOccupiedCar(player)
	local kind = vehicle and vehicle:GetAttribute("VehicleType")
	return kind == "Boat" or kind == "Plane"
end

---------------------------------------------------------------------------------------------------
-- Places
---------------------------------------------------------------------------------------------------

local function roadside(): { BasePart }
	local list = {}
	for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and JobKinds.pointsOf(part) == "road" then
			table.insert(list, part)
		end
	end
	return list
end

-- What's under `position`: nil for water, or nothing.
local function groundUnder(position: Vector3, from: number, ignore: { Instance }?): RaycastResult?
	local skip: { Instance } = CollectionService:GetTagged("Vehicle")
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skip, player.Character)
		end
	end
	for _, instance in ignore or {} do
		table.insert(skip, instance)
	end
	groundParams.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(position + Vector3.new(0, from, 0), Vector3.new(0, -from - 30, 0), groundParams)
	return if hit and hit.Material ~= Enum.Material.Water then hit else nil
end

-- Open, level ground near `position` with nothing overhead, off the road if there's any; nil if
-- there's none.
function HotDrop.landingNear(position: Vector3): Vector3?
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	local onRoad: Vector3? = nil
	for _, away in { 26, 38, 50 } do
		local turn = rng:NextNumber(0, math.pi * 2)
		for i = 1, 12 do
			local angle = turn + i * math.pi / 6
			local at = position + Vector3.new(math.cos(angle) * away, 0, math.sin(angle) * away)
			local hit = groundUnder(at, CFG.FallHeight)
			if not hit or hit.Normal.Y < 0.97 or math.abs(hit.Position.Y - position.Y) > 3 then
				continue
			end
			overlap.FilterDescendantsInstances = { hit.Instance }
			if #workspace:GetPartBoundsInBox(CFrame.new(hit.Position + Vector3.new(0, 5, 0)), Vector3.new(9, 8, 9), overlap) > 0 then
				continue
			end
			if hit.Instance:GetAttribute("Surface") == nil then
				return hit.Position
			end
			onRoad = onRoad or hit.Position
		end
	end
	return onRoad
end

-- Three roadside spots to sell it at, a short drive off and apart from each other.
function HotDrop.pickBuyers(from: Vector3): { Buyer }
	local options = {}
	local low, high = CFG.BuyerSeconds[1], CFG.BuyerSeconds[2]
	for _, part in roadside() do
		local seconds = RoadGraph.routeTime(from, part.Position, Config.Jobs.RouteSpeeds)
		if flat(from, part.Position) > 250 then
			-- those outside the band come last, the nearest to it first
			table.insert(options, { part = part, off = math.max(low - seconds, seconds - high, 0) + rng:NextNumber() * 0.5 })
		end
	end
	table.sort(options, function(a, b)
		return a.off < b.off
	end)
	local buyers: { Buyer } = {}
	for _, spacing in { CFG.BuyerSpacing, 0 } do
		for _, option in options do
			if #buyers >= CFG.Buyers then
				return buyers
			end
			local clear = true
			for _, buyer in buyers do
				clear = clear and flat(buyer.position, option.part.Position) > spacing
			end
			if clear then
				table.insert(buyers, { name = option.part.Name, position = option.part.Position })
			end
		end
	end
	return buyers
end

---------------------------------------------------------------------------------------------------
-- The crate
---------------------------------------------------------------------------------------------------

local function make(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function weld(part: BasePart, to: BasePart)
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = to
	joint.Part1 = part
	joint.Parent = part
end

-- The box with its straps and lid, `scale` times full size, its middle at `cframe`. Its parts are
-- welded to the first, which is returned.
local function buildBox(cframe: CFrame, scale: number, parent: Instance): Part
	local size = BOX * scale
	local box = make("Box", size, cframe, GREEN, Enum.Material.SmoothPlastic, parent)
	local lid = make("Lid", Vector3.new(size.X * 1.08, size.Y * 0.14, size.Z * 1.08), cframe * CFrame.new(0, size.Y * 0.47, 0), GREEN:Lerp(Color3.new(), 0.25), Enum.Material.SmoothPlastic, parent)
	weld(lid, box)
	for _, side in { -1, 1 } do
		local strap = make("Strap", Vector3.new(size.X * 0.13, size.Y * 1.1, size.Z * 1.12), cframe * CFrame.new(side * size.X * 0.27, size.Y * 0.01, 0), GOLD, Enum.Material.SmoothPlastic, parent)
		weld(strap, box)
	end
	return box
end

local function buildCrate(position: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "HotDrop"
	local box = buildBox(CFrame.new(position + Vector3.new(0, BOX.Y / 2, 0)), 1, model)
	box.Anchored = true
	box.CanCollide = true
	model.PrimaryPart = box

	local flare = Instance.new("Smoke")
	flare.Color = ORANGE
	flare.Opacity = 0.35
	flare.RiseVelocity = 14
	flare.Size = 4
	flare.Parent = box
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 18
	light.Brightness = 0.7
	light.Parent = box

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GrabPrompt"
	prompt.ActionText = "Take the crate"
	prompt.ObjectText = "Hot drop"
	prompt.HoldDuration = CFG.GrabSeconds
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = box
	return model
end

-- A striped canopy over the crate, on four lines.
local function addChute(crate: Model)
	local box = crate.PrimaryPart :: Part
	local chute = Instance.new("Model")
	chute.Name = "Parachute"
	local top = box.CFrame * CFrame.new(0, 17, 0)
	for i, scale in { 1, 0.82, 0.52 } do
		local color = if i % 2 == 1 then ORANGE else Color3.fromRGB(250, 244, 232)
		local gore = make("Canopy", Vector3.new(18 * scale, 7, 18 * scale), top * CFrame.new(0, (i - 1) * 2.3, 0), color, Enum.Material.Fabric, chute)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = gore
		weld(gore, box)
	end
	for _, corner in { Vector3.new(1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(-1, 0, -1) } do
		local from = box.CFrame:PointToWorldSpace(corner * 1.8 + Vector3.new(0, 1.8, 0))
		local to = top:PointToWorldSpace(corner * 5.6)
		local line = make("Line", Vector3.new(0.12, 0.12, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), Color3.fromRGB(60, 56, 52), Enum.Material.Fabric, chute)
		weld(line, box)
	end
	chute.Parent = crate
end

-- The rings on the ground where the buyers wait.
local function buildRings(buyers: { Buyer }): Folder
	local folder = Instance.new("Folder")
	folder.Name = "HotDropBuyers"
	for _, buyer in buyers do
		local hit = groundUnder(buyer.position, 12)
		local at = if hit then hit.Position else buyer.position
		local ring = make("Buyer", Vector3.new(0.3, 16, 16), CFrame.new(at + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Neon, folder)
		ring.Shape = Enum.PartType.Cylinder
		ring.Transparency = 0.55
		ring.Anchored = true
		ring:SetAttribute("Place", buyer.name)
		local smoke = Instance.new("Smoke")
		smoke.Color = GOLD
		smoke.Opacity = 0.2
		smoke.RiseVelocity = 10
		smoke.Size = 3
		smoke.Parent = ring
	end
	return folder
end

-- Straps the crate on the player's back (or takes it off), under a marker others can chase.
local function wear(player: Player, on: boolean)
	local character = player.Character
	local old = character and character:FindFirstChild("HotCrate")
	if old then
		old:Destroy()
	end
	player:SetAttribute("HotCrate", if on then true else nil)
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not on or not character or not torso then
		return
	end
	local model = Instance.new("Model")
	model.Name = "HotCrate"
	local box = buildBox(torso.CFrame * CFrame.new(0, 0.1, torso.Size.Z / 2 + 0.9), 0.42, model)
	weld(box, torso)
	local tag = Instance.new("BillboardGui")
	tag.Name = "Tag"
	tag.Adornee = box
	tag.AlwaysOnTop = true
	tag.LightInfluence = 0
	tag.MaxDistance = 700
	tag.Size = UDim2.fromOffset(22, 22)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	tag.PlayerToHideFrom = player
	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Size = UDim2.fromScale(0.65, 0.65)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = GOLD
	diamond.BorderSizePixel = 0
	local edge = Instance.new("UIStroke")
	edge.Thickness = 2
	edge.Color = Color3.fromRGB(20, 14, 36)
	edge.Parent = diamond
	diamond.Parent = tag
	tag.Parent = model
	model.Parent = character
end

---------------------------------------------------------------------------------------------------
-- Changing hands
---------------------------------------------------------------------------------------------------

local function setThief(drop: HotDrop, thief: Player?, share: number)
	if drop.thief and drop.thief ~= thief then
		drop.thief:SetAttribute("CrateTaking", nil)
	end
	drop.thief = thief
	drop.taking = if thief then share else 0
	if thief then
		thief:SetAttribute("CrateTaking", share)
	end
	if drop.carrier then
		drop.carrier:SetAttribute("CrateLosing", if thief then share else nil)
	end
end

-- Why the player can't have the crate; nil if they can.
local function refusal(drop: HotDrop, player: Player): string?
	if not drop.joins(player) then
		return "Server events are off in your phone's Settings."
	elseif not rootOf(player) then
		return "Not right now."
	elseif player:GetAttribute("HasCargo") or player:GetAttribute("CarryingCrate") then
		return "Your hands are full. Finish the delivery first."
	elseif offRoad(player) then
		return "It has to go by road."
	end
	return nil
end

local function give(drop: HotDrop, player: Player)
	local before = drop.carrier
	setThief(drop, nil, 0)
	if before then
		wear(before, false)
	end
	local now = os.clock()
	if not drop.grabbed then
		drop.grabbed = true
		drop.overAt = now + CFG.RunSeconds
		drop.rings.Parent = workspace
	end
	drop.stage = "carried"
	drop.carrier = player
	drop.safeUntil = now + CFG.SafeSeconds
	local root = rootOf(player)
	if root then
		drop.position = root.Position
	end
	drop.crate.Parent = nil
	wear(player, true)
	drop.changed(drop)
end

-- The crate back on the ground, where its carrier last stood on any.
local function letGo(drop: HotDrop)
	local carrier = drop.carrier
	setThief(drop, nil, 0)
	if carrier then
		wear(carrier, false)
		carrier:SetAttribute("CrateLosing", nil)
	end
	drop.carrier = nil
	drop.stage = "down"
	drop.position = drop.lastGround
	drop.crate:PivotTo(CFrame.new(drop.lastGround + Vector3.new(0, BOX.Y / 2, 0)))
	drop.crate.Parent = workspace
	drop.changed(drop)
end

-- Takes the crate off the ground. Returns why not, if they can't.
function HotDrop.grab(drop: HotDrop, player: Player): string?
	local root = rootOf(player)
	if drop.stage ~= "down" or not root or (root.Position - drop.position).Magnitude > 20 then
		return "Too late."
	end
	local why = refusal(drop, player)
	if why then
		return why
	end
	if os.clock() < drop.swarmUntil and PoliceService.near(root.Position, CFG.SwarmReach) then
		HeatService.raiseTo(player, Config.Heat.WantedThreshold + 10)
	else
		HeatService.add(player, CFG.GrabHeat)
	end
	Analytics.event(player, "HotDrop", 1, { "grabbed", drop.place })
	give(drop, player)
	return nil
end

local function sell(drop: HotDrop, buyer: Buyer)
	local carrier = drop.carrier :: Player
	EconomyService.grant(carrier, "dirty", CFG.Pay, "hot drop")
	Analytics.event(carrier, "HotDrop", CFG.Pay, { "sold", buyer.name })
	say(carrier, "hotSold", `{buyer.name} paid {money(CFG.Pay)} for the crate.`)
	local share = math.round(CFG.Pay * CFG.MateShare / 10) * 10
	local key = crewKey(carrier)
	for _, mate in Players:GetPlayers() do
		local root = rootOf(mate)
		if mate ~= carrier and crewKey(mate) == key and root and (root.Position - drop.position).Magnitude <= CFG.MateDistance then
			EconomyService.grant(mate, "dirty", share, "hot drop")
			say(mate, "hotSold", `{carrier.DisplayName} sold the crate. Your cut: {money(share)}.`)
		end
	end
	drop.result = `{carrier.DisplayName} sold the crate at {buyer.name}.`
end

-- Whoever has pulled up beside the carrier in a car, if anyone who could take the crate has.
local function thiefBeside(drop: HotDrop, root: BasePart): Player?
	local carrier = drop.carrier :: Player
	local nearest: Player?, best = nil, CATCH.CatchDistance
	for _, player in Players:GetPlayers() do
		local car = VehicleService.getOccupiedCar(player)
		local chassis = car and car.PrimaryPart
		if player == carrier or not car or not chassis or VehicleService.getDriver(car) ~= player or VehicleService.getOccupiedCar(carrier) == car then
			continue
		end
		local away = (chassis.Position - root.Position).Magnitude
		if away <= best and chassis.AssemblyLinearVelocity.Magnitude <= CATCH.CatchMaxSpeed and crewKey(player) ~= crewKey(carrier) and not refusal(drop, player) then
			nearest, best = player, away
		end
	end
	return nearest
end

local function stepCarried(drop: HotDrop, dt: number, now: number)
	local carrier = drop.carrier :: Player
	local root = rootOf(carrier)
	if not root or not drop.joins(carrier) then
		letGo(drop)
		return
	end
	if offRoad(carrier) then
		say(carrier, "hotLost", "The crate has to go by road. You left it behind.")
		letGo(drop)
		return
	end
	drop.position = root.Position
	local hit = groundUnder(root.Position, 2)
	if hit then
		drop.lastGround = hit.Position
	end
	local character = carrier.Character
	if character and not character:FindFirstChild("HotCrate") then
		wear(carrier, true)
	end
	local speed = root.AssemblyLinearVelocity.Magnitude

	for _, buyer in drop.buyers do
		if flat(root.Position, buyer.position) <= CFG.SellDistance and math.abs(root.Position.Y - buyer.position.Y) < 20 and speed <= CFG.SellMaxSpeed then
			if not HeatService.isWanted(carrier) then
				sell(drop, buyer)
				return
			elseif now - drop.toldWanted > 8 then
				drop.toldWanted = now
				say(carrier, "hotWanted", "The buyer won't deal with the police on you. Lose them first.")
			end
		end
	end

	local thief = if now >= drop.safeUntil and speed <= CATCH.CatchMaxSpeed then thiefBeside(drop, root) else nil
	if not thief then
		if drop.thief then
			setThief(drop, nil, 0)
		end
		return
	end
	local share = (if thief == drop.thief then drop.taking else 0) + dt / CFG.TakeSeconds
	setThief(drop, thief, math.min(share, 1))
	if share >= 1 then
		say(carrier, "hotLost", `{thief.DisplayName} took the crate off you.`)
		Analytics.event(thief, "HotDrop", 1, { "stole", drop.place })
		give(drop, thief)
	end
end

---------------------------------------------------------------------------------------------------
-- What EventService runs
---------------------------------------------------------------------------------------------------

-- Moves it on by `dt` seconds. Returns true once it's over (`result` says how).
function HotDrop.step(drop: HotDrop, dt: number): boolean
	local now = os.clock()
	if drop.stage == "falling" then
		if now >= drop.landsAt then
			drop.stage = "down"
			drop.swarmUntil = now + CFG.SwarmSeconds
			drop.overAt = now + CFG.UnclaimedSeconds
			drop.fall:Cancel()
			drop.crate:PivotTo(CFrame.new(drop.position + Vector3.new(0, BOX.Y / 2, 0)))
			local chute = drop.crate:FindFirstChild("Parachute")
			if chute then
				chute:Destroy()
			end
			local prompt = drop.crate:FindFirstChild("GrabPrompt", true) :: ProximityPrompt
			prompt.Enabled = true
			PoliceService.swarm(drop.position, CFG.SwarmCars, CFG.SwarmSeconds)
			drop.changed(drop)
		end
	elseif drop.stage == "carried" then
		stepCarried(drop, dt, now)
	end
	if not drop.result and now >= drop.overAt then
		drop.result = if drop.grabbed then "The buyers got tired of waiting. Nobody got paid." else "Nobody came for the crate. It's gone."
	end
	return drop.result ~= nil
end

function HotDrop.view(drop: HotDrop): Types.EventView
	local ahead = workspace:GetServerTimeNow() - os.clock()
	return {
		event = "hotdrop",
		stage = drop.stage,
		place = drop.place,
		position = drop.position,
		carrier = if drop.carrier then drop.carrier.DisplayName else nil,
		carrierId = if drop.carrier then drop.carrier.UserId else nil,
		buyers = drop.buyers,
		pay = CFG.Pay,
		landsAt = drop.landsAt + ahead,
		endsAt = drop.overAt + ahead,
	}
end

function HotDrop.stop(drop: HotDrop)
	setThief(drop, nil, 0)
	if drop.carrier then
		wear(drop.carrier, false)
		drop.carrier:SetAttribute("CrateLosing", nil)
	end
	drop.crate:Destroy()
	drop.rings:Destroy()
	PoliceService.endSwarm()
end

-- A crate on its way down, at `placeName` or anywhere; nil if there's nowhere for it. `joins` says
-- who's in on events, and `changed` is called whenever everyone should hear.
function HotDrop.start(joins: (Player) -> boolean, changed: (HotDrop) -> (), placeName: string?): HotDrop?
	local places = roadside()
	rng:Shuffle(places)
	for _, part in places do
		if placeName and part.Name ~= placeName then
			continue
		end
		local at = HotDrop.landingNear(part.Position)
		if not at then
			continue
		end
		local buyers = HotDrop.pickBuyers(at)
		if #buyers == 0 then
			continue
		end
		local crate = buildCrate(at + Vector3.new(0, CFG.FallHeight, 0))
		addChute(crate)
		crate.Parent = workspace
		local box = crate.PrimaryPart :: Part
		local fall = TweenService:Create(box, TweenInfo.new(CFG.FallSeconds, Enum.EasingStyle.Linear), { CFrame = CFrame.new(at + Vector3.new(0, BOX.Y / 2, 0)) })
		fall:Play()
		local now = os.clock()
		local drop: HotDrop = {
			id = "hotdrop",
			stage = "falling",
			place = part.Name,
			position = at,
			buyers = buyers,
			crate = crate,
			fall = fall,
			rings = buildRings(buyers),
			landsAt = now + CFG.FallSeconds,
			overAt = math.huge,
			safeUntil = 0,
			swarmUntil = 0,
			grabbed = false,
			lastGround = at,
			taking = 0,
			toldWanted = 0,
			joins = joins,
			changed = changed,
		}
		local prompt = box:FindFirstChild("GrabPrompt") :: ProximityPrompt
		prompt.Triggered:Connect(function(player)
			local why = HotDrop.grab(drop, player)
			if why then
				say(player, "info", why)
			end
		end)
		return drop
	end
	return nil
end

return HotDrop
