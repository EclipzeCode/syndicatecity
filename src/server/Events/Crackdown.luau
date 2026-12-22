--!strict
-- A police crackdown (Config.Events.Crackdown): one district has extra patrols and two checkpoints
-- on the roads in and out for a while. Jobs whose way goes through it pay more, for everyone who
-- has events on. EventService runs it, as it does the hot drop.
--
-- A checkpoint leaves both lanes open. Driving through with cargo, slowly, may get you searched
-- (less likely the less the cargo draws attention; a hidden compartment does its job); driving
-- through fast gets you chased for certain. Any other road into the district has none.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local HeatService = require(script.Parent.Parent.Services.HeatService)
local JobService = require(script.Parent.Parent.Services.JobService)
local PoliceService = require(script.Parent.Parent.Services.PoliceService)
local VehicleService = require(script.Parent.Parent.Services.VehicleService)

local CFG = Config.Events.Crackdown
local POLICE_BLUE = Color3.fromRGB(44, 74, 140)
local WHITE = Color3.fromRGB(244, 244, 240)
local RED = Color3.fromRGB(214, 58, 52)

-- on the road's middle, facing out of the district; `roads` is the link it's on
export type Checkpoint = { at: CFrame, model: Model, cars: { Model } }
export type Crackdown = {
	id: string,
	district: string,
	name: string,
	-- the district's middle and size on the ground, for the map
	center: Vector3,
	size: Vector2,
	checkpoints: { Checkpoint },
	overAt: number,
	-- os.clock() each player was last looked at, at each checkpoint
	passed: { [Player]: { [Checkpoint]: number } },
	warned: { [Player]: boolean },
	result: string?,
	joins: (Player) -> boolean,
}

local Crackdown = {}

local notice = Remotes.event("Notice")
local rng = Random.new()
local current: Crackdown? = nil
-- tests settle a search one way or the other
local forced: boolean? = nil

---------------------------------------------------------------------------------------------------
-- The district
---------------------------------------------------------------------------------------------------

local function boundsOf(district: string): (Vector3, Vector2)
	local low, high = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
	for _, node in RoadGraph.nodes do
		if node.district == district then
			low, high = low:Min(node.position), high:Max(node.position)
		end
	end
	local size = high - low
	return (low + high) / 2, Vector2.new(size.X + CFG.Margin * 2, size.Z + CFG.Margin * 2)
end

function Crackdown.inside(event: Crackdown, position: Vector3): boolean
	return math.abs(position.X - event.center.X) <= event.size.X / 2 and math.abs(position.Z - event.center.Z) <= event.size.Y / 2
end

-- Whether the quickest way from one point to the other goes through the district.
function Crackdown.routeCrosses(district: string, from: Vector3, to: Vector3): boolean
	local nodes, speeds = RoadGraph.nodes, Config.Jobs.RouteSpeeds :: { [string]: number }
	local a, b = RoadGraph.nearest(from), RoadGraph.nearest(to)
	if nodes[a].district == district then
		return true
	end
	local path = RoadGraph.findPath(a, b, function(x, y)
		return (y.position - x.position).Magnitude / (speeds[x.kinds[y.id]] or speeds.street)
	end)
	for _, id in path do
		if nodes[id].district == district then
			return true
		end
	end
	return false
end

-- What the crackdown adds to the player's job, as a share of its pay (0: nothing).
function Crackdown.bonus(player: Player, pickup: Vector3, dropoff: Vector3): number
	local event = current
	return if event and event.joins(player) and Crackdown.routeCrosses(event.district, pickup, dropoff) then CFG.PayShare else 0
end

---------------------------------------------------------------------------------------------------
-- Checkpoints
---------------------------------------------------------------------------------------------------

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A striped barrier along the middle of the road.
local function barrier(parent: Instance, at: CFrame)
	for _, z in { -3, 3 } do
		part(parent, "Leg", Vector3.new(1.4, 0.3, 0.5), at * CFrame.new(0, 0.15, z), Palette.PoliceWhite:Lerp(Color3.new(), 0.6))
		part(parent, "Post", Vector3.new(0.3, 2.4, 0.3), at * CFrame.new(0, 1.5, z), Palette.PoliceWhite:Lerp(Color3.new(), 0.6))
	end
	for i = 0, 4 do
		part(parent, "Board", Vector3.new(0.4, 1.1, 1.7), at * CFrame.new(0, 2.5, -3.4 + i * 1.7), if i % 2 == 0 then RED else WHITE)
	end
end

local function sign(parent: Instance, at: CFrame)
	part(parent, "SignPost", Vector3.new(0.3, 5, 0.3), at * CFrame.new(0, 2.5, 0), Color3.fromRGB(90, 94, 104))
	local board = part(parent, "Sign", Vector3.new(6, 2.4, 0.3), at * CFrame.new(0, 6.2, 0), POLICE_BLUE)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.3
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.9, 0.8)
		label.Position = UDim2.fromScale(0.05, 0.1)
		label.Font = Enum.Font.LuckiestGuy
		label.TextScaled = true
		label.TextColor3 = WHITE
		label.Text = "POLICE CHECK\nSLOW DOWN"
		label.Parent = gui
		gui.Parent = board
	end
end

local function officer(parent: Instance, ground: CFrame)
	local model = Avatars.make("collector", ground, parent, POLICE_BLUE)
	model.Name = "Officer"
	local torso = (model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")) :: BasePart?
	if torso then
		local vest = part(model, "Vest", torso.Size + Vector3.new(0.15, -0.1, 0.15), torso.CFrame, POLICE_BLUE)
		local band = part(model, "Band", Vector3.new(vest.Size.X + 0.04, 0.25, vest.Size.Z + 0.04), torso.CFrame, WHITE)
		for _, p in { vest, band } do
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = torso
			weld.Part1 = p
			weld.Parent = p
		end
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function ground(position: Vector3): RaycastResult?
	local skip: { Instance } = CollectionService:GetTagged("Vehicle")
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skip, player.Character)
		end
	end
	rayParams.FilterDescendantsInstances = skip
	return workspace:Raycast(position + Vector3.new(0, 30, 0), Vector3.new(0, -50, 0), rayParams)
end

-- Where a checkpoint fits on the roads into the district: a level, straight stretch with the road
-- under it and room on both shoulders. The longest way apart comes first.
function Crackdown.spots(district: string): { CFrame }
	local spots: { CFrame } = {}
	for _, node in RoadGraph.nodes do
		if node.district ~= district then
			continue
		end
		for _, id in node.links do
			local other = RoadGraph.nodes[id]
			local along = other.position - node.position
			if other.district == district or along.Magnitude < CFG.MinRoad or #other.links < 2 then
				continue
			end
			local flat = Vector3.new(along.X, 0, along.Z).Unit
			for _, away in { 50, 70, 90, 120 } do
				if away > along.Magnitude - 25 then
					break
				end
				local at = node.position + along.Unit * away
				local hit = ground(at)
				if not hit or hit.Instance:GetAttribute("Surface") == nil then
					continue
				end
				local cframe = CFrame.lookAt(hit.Position, hit.Position + flat)
				local clear = true
				local overlap = OverlapParams.new()
				overlap.FilterType = Enum.RaycastFilterType.Exclude
				overlap.FilterDescendantsInstances = CollectionService:GetTagged("Vehicle")
				for _, side in { -1, 1 } do
					local shoulder = cframe * CFrame.new(side * CFG.Shoulder, 0, 0)
					local under = ground(shoulder.Position)
					clear = clear
						and under ~= nil
						and math.abs(under.Position.Y - hit.Position.Y) < 1
						and #workspace:GetPartBoundsInBox(shoulder * CFrame.new(0, 5.2, 0), Vector3.new(8.5, 7, 17), overlap) == 0
				end
				if clear then
					table.insert(spots, cframe)
					break
				end
			end
		end
	end
	-- the two furthest apart first
	local best, a, b = -1, nil :: CFrame?, nil :: CFrame?
	for i, one in spots do
		for j = i + 1, #spots do
			local apart = (one.Position - spots[j].Position).Magnitude
			if apart > best then
				best, a, b = apart, one, spots[j]
			end
		end
	end
	return if a and b then { a, b } else spots
end

local function buildCheckpoint(at: CFrame): Checkpoint
	local model = Instance.new("Model")
	model.Name = "Checkpoint"
	for _, z in { -9, 0, 9 } do
		barrier(model, at * CFrame.new(0, 0, z))
	end
	-- one for each way in, on that driver's right
	sign(model, at * CFrame.new(CFG.Shoulder + 1, 0, 16))
	sign(model, at * CFrame.new(-CFG.Shoulder - 1, 0, -16))
	officer(model, at * CFrame.new(CFG.Shoulder - 1, 0, 11.5) * CFrame.Angles(0, math.rad(90), 0))
	officer(model, at * CFrame.new(-CFG.Shoulder + 1, 0, -11.5) * CFrame.Angles(0, math.rad(-90), 0))
	model.Parent = workspace
	local cars = {}
	for _, side in { -1, 1 } do
		local on = ground((at * CFrame.new(side * CFG.Shoulder, 0, 0)).Position)
		local height = if on then on.Position.Y else at.Position.Y
		local spot = at * CFrame.new(side * CFG.Shoulder, 0, 0) * CFrame.Angles(0, if side == 1 then 0 else math.pi, 0)
		local car = VehicleService.spawn("Police", Palette.PoliceWhite, spot + Vector3.new(0, 4, 0))
		local box, size = car:GetBoundingBox()
		car:PivotTo(car:GetPivot() + Vector3.new(0, height + 0.05 - (box.Position.Y - size.Y / 2), 0));
		(car.PrimaryPart :: BasePart).Anchored = true
		-- parked for good: nobody drives it off, and its lights flash without the siren
		for _, seat in car:GetDescendants() do
			if seat:IsA("VehicleSeat") or seat:IsA("Seat") then
				seat.Disabled = true
			end
		end
		car:SetAttribute("Flashing", true)
		table.insert(cars, car)
	end
	return { at = at, model = model, cars = cars }
end

-- What happens to `player` driving through a checkpoint at `speed` with cargo aboard: "ran",
-- "searched" or "waved".
local function pass(event: Crackdown, player: Player, speed: number, risk: number): string
	local outcome = "waved"
	if speed > CFG.SlowSpeed then
		outcome = "ran"
	else
		local searched = forced
		if searched == nil then
			searched = rng:NextNumber() < math.min(CFG.SearchChance * risk, CFG.SearchMax)
		end
		if searched then
			outcome = "searched"
		end
	end
	Analytics.event(player, "Checkpoint", 1, { event.district, outcome })
	if outcome == "waved" then
		notice:FireClient(player, "checkWaved", "They waved you through.")
	else
		notice:FireClient(player, "checkCaught", if outcome == "ran" then "You ran the checkpoint. They're coming after you." else "They saw the cargo. Drive!")
		HeatService.raiseTo(player, Config.Heat.WantedThreshold + 10)
	end
	return outcome
end

---------------------------------------------------------------------------------------------------
-- What EventService runs
---------------------------------------------------------------------------------------------------

function Crackdown.step(event: Crackdown, _dt: number): boolean
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not event.joins(player) then
			continue
		end
		if not event.warned[player] and Crackdown.inside(event, root.Position) then
			event.warned[player] = true
			notice:FireClient(player, "crackdown", `Police everywhere in {event.name}. Keep it slow.`)
		end
		local car = VehicleService.getOccupiedCar(player)
		if not car or VehicleService.getDriver(car) ~= player or HeatService.isWanted(player) then
			continue
		end
		for _, checkpoint in event.checkpoints do
			local away = checkpoint.at:PointToObjectSpace(root.Position)
			if math.abs(away.X) > CFG.Shoulder + 6 or math.abs(away.Z) > CFG.Reach or math.abs(away.Y) > 15 then
				continue
			end
			local passed = event.passed[player] or {}
			event.passed[player] = passed
			local last = passed[checkpoint]
			-- once on the way through; sitting there or turning round doesn't roll it again
			passed[checkpoint] = now
			if last and now - last < CFG.AgainSeconds then
				continue
			end
			local risk = JobService.getCargoRisk(player)
			if risk > 0 then
				pass(event, player, root.AssemblyLinearVelocity.Magnitude, risk)
			end
		end
	end
	if now >= event.overAt then
		event.result = `The police have packed up in {event.name}.`
	end
	return event.result ~= nil
end

function Crackdown.view(event: Crackdown): Types.EventView
	local checkpoints = {}
	for _, checkpoint in event.checkpoints do
		table.insert(checkpoints, checkpoint.at.Position)
	end
	return {
		event = "crackdown",
		stage = "on",
		place = event.name,
		position = event.center,
		zone = event.size,
		checkpoints = checkpoints,
		share = CFG.PayShare,
		endsAt = workspace:GetServerTimeNow() + event.overAt - os.clock(),
	}
end

function Crackdown.stop(event: Crackdown)
	if current == event then
		current = nil
	end
	PoliceService.setExtra(event.district, 0)
	for _, checkpoint in event.checkpoints do
		checkpoint.model:Destroy()
		for _, car in checkpoint.cars do
			car:Destroy()
		end
	end
end

-- A crackdown on `districtId`, or on one of them at random; nil if it doesn't fit there.
function Crackdown.start(joins: (Player) -> boolean, _changed: (any) -> (), districtId: string?): Crackdown?
	local districts = {}
	for _, district in CFG.Districts do
		if not districtId or district.Id == districtId then
			table.insert(districts, district)
		end
	end
	rng:Shuffle(districts)
	for _, district in districts do
		local spots = Crackdown.spots(district.Id)
		if #spots < CFG.Checkpoints then
			continue
		end
		local center, size = boundsOf(district.Id)
		local event: Crackdown = {
			id = "crackdown",
			district = district.Id,
			name = district.Name,
			center = center,
			size = size,
			checkpoints = {},
			overAt = os.clock() + CFG.Seconds,
			passed = setmetatable({}, { __mode = "k" }) :: any,
			warned = setmetatable({}, { __mode = "k" }) :: any,
			joins = joins,
		}
		for i = 1, CFG.Checkpoints do
			table.insert(event.checkpoints, buildCheckpoint(spots[i]))
		end
		PoliceService.setExtra(district.Id, CFG.ExtraPatrols)
		current = event
		-- those already on the road through there get it too
		for _, player in Players:GetPlayers() do
			local extra = JobService.crackdownMidRun(player)
			if extra > 0 then
				notice:FireClient(player, "crackdownPay", `Your drop's through {district.Name}. They're adding ${extra}.`)
			end
		end
		return event
	end
	return nil
end

-- Studio test hooks (see Tools.ServerTestsEvents)
function Crackdown.debugForce(searched: boolean?)
	forced = searched
end

return Crackdown
