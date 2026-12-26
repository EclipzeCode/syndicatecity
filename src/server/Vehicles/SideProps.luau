--!strict
-- What the railway, the smuggling routes and the roadside put out in the world (TrainService,
-- RouteService, RoadsideService): models from art/blender/side.py once they've been imported, plain ones
-- until then. Everything stands on the ground with its front toward -Z.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Rail = require(ReplicatedStorage.Shared.Rail)
local Routes = require(ReplicatedStorage.Shared.Routes)
local PropKit = require(script.Parent.PropKit)
local RailEnds = require(script.Parent.RailEnds)
local StreetProps = require(script.Parent.StreetProps)

local rgb = Color3.fromRGB
local part = PropKit.part
local SideProps = {}

local DARK, STEEL, GRAVEL = rgb(46, 48, 58), rgb(166, 172, 184), rgb(150, 142, 134)
local WOOD, WOOD_DARK, ROCK = rgb(186, 136, 92), rgb(122, 84, 58), rgb(132, 134, 142)
local RED, GOLD, NAVY, TEAL = rgb(206, 78, 66), rgb(240, 186, 76), rgb(62, 84, 122), rgb(70, 150, 150)
local SIDE = CFrame.Angles(0, math.rad(90), 0)

-- the frame and wheels under every car
local function bogies(m: Model)
	part(m, "Dark", Vector3.new(8, 1, 33), CFrame.new(0, 2.8, 0), DARK)
	for _, z in { -12, -8, 8, 12 } do
		part(m, "Wheel", Vector3.new(7.2, 2.6, 2.6), CFrame.new(0, 1.8, z), DARK, Enum.PartType.Cylinder)
	end
	part(m, "Dark", Vector3.new(1.2, 0.8, 1.6), CFrame.new(0, 2.8, -17.3), STEEL)
end

local function ladders(m: Model)
	for _, s in { -1, 1 } do
		for i = 0, 5 do
			part(m, "Rung", Vector3.new(0.2, 0.25, 2), CFrame.new(s * 4.65, 4 + i * 1.6, 12), GOLD)
		end
	end
end

local PLAIN: { [string]: (Model) -> () } = {
	SideTrack = function(m)
		part(m, "Gravel", Vector3.new(11, 2.6, 40), CFrame.new(0, -1.3, 0), GRAVEL)
		for i = 0, 7 do
			part(m, "Sleeper", Vector3.new(9, 0.24, 1.4), CFrame.new(0, 0.12, -17.5 + i * 5), WOOD_DARK)
		end
		for _, s in { -1, 1 } do
			part(m, "Rail", Vector3.new(0.4, 0.5, 40), CFrame.new(s * 2.6, 0.35, 0), STEEL)
		end
	end,
	SideEngine = function(m)
		bogies(m)
		part(m, "Body", Vector3.new(8.6, 7, 22), CFrame.new(0, 6.8, 4), RED)
		part(m, "Body", Vector3.new(8.8, 9.4, 8), CFrame.new(0, 8, -9.5), RED)
		part(m, "Trim", Vector3.new(9, 1.2, 33), CFrame.new(0, 4.4, 0), GOLD)
		part(m, "Windows", Vector3.new(7.4, 2.4, 0.3), CFrame.new(0, 10.4, -13.6), rgb(140, 200, 230))
		part(m, "Dark", Vector3.new(9.2, 0.6, 9), CFrame.new(0, 12.9, -9.5), DARK)
		part(m, "Dark", Vector3.new(2, 1.6, 2), CFrame.new(0, 11, 6), DARK)
		part(m, "Lamp", Vector3.new(1.6, 1.6, 0.4), CFrame.new(0, 6.6, -13.8), rgb(255, 244, 206))
	end,
	SideTank = function(m)
		bogies(m)
		part(m, "Body", Vector3.new(31, 8.4, 8.4), CFrame.new(0, 7.6, 0) * SIDE, rgb(226, 222, 210), Enum.PartType.Cylinder)
		part(m, "Trim", Vector3.new(3, 8.7, 8.7), CFrame.new(0, 7.6, 0) * SIDE, TEAL, Enum.PartType.Cylinder)
		part(m, "Dark", Vector3.new(4, 0.8, 30), CFrame.new(0, 12, 0), DARK)
		ladders(m)
	end,
	SideBox = function(m)
		bogies(m)
		part(m, "Body", Vector3.new(8.8, 9, 32), CFrame.new(0, 7.8, 0), rgb(176, 92, 66))
		part(m, "Dark", Vector3.new(9, 0.4, 32.4), CFrame.new(0, 12.4, 0), DARK)
		for _, s in { -1, 1 } do
			part(m, "Trim", Vector3.new(0.3, 7.6, 8), CFrame.new(s * 4.45, 7.7, 0), rgb(214, 128, 88))
		end
		ladders(m)
	end,
	SideFlat = function(m)
		bogies(m)
		part(m, "Wood", Vector3.new(8.8, 0.6, 32), CFrame.new(0, 3.6, 0), WOOD)
		part(m, "Body", Vector3.new(8, 8.6, 14), CFrame.new(0, 8.2, -8), NAVY)
		part(m, "Trim", Vector3.new(8, 8.6, 14), CFrame.new(0, 8.2, 8), GOLD)
		ladders(m)
	end,
	SideCargo = function(m)
		bogies(m)
		part(m, "Body", Vector3.new(8.8, 9, 32), CFrame.new(0, 7.8, 0), rgb(74, 80, 104))
		part(m, "Dark", Vector3.new(9.1, 0.5, 32.4), CFrame.new(0, 12.4, 0), DARK)
		for _, z in { -12, -4, 4, 12 } do
			part(m, "Trim", Vector3.new(9.1, 9, 0.8), CFrame.new(0, 7.8, z), STEEL)
		end
		for _, s in { -1, 1 } do
			part(m, "Gold", Vector3.new(0.4, 7, 6), CFrame.new(s * 4.5, 7.4, 0), GOLD)
		end
	end,
	SideDoorway = function(m)
		for _, s in { -1, 1 } do
			part(m, "Rock", Vector3.new(8, 13, 16), CFrame.new(s * 12, 5.5, 8), ROCK)
			part(m, "Wood", Vector3.new(1.6, 12, 1.6), CFrame.new(s * 7.6, 6, -0.6), WOOD)
		end
		part(m, "Rock", Vector3.new(16, 3.4, 16), CFrame.new(0, 13.6, 8), ROCK)
		part(m, "Wood", Vector3.new(18, 1.8, 1.8), CFrame.new(0, 12.4, -0.7), WOOD)
		part(m, "Dark", Vector3.new(16, 12, 0.6), CFrame.new(0, 6, 4), rgb(18, 18, 24))
	end,
	SideRaft = function(m)
		for i = 0, 6 do
			part(m, "Wood", Vector3.new(16, 0.7, 3), CFrame.new(0, 1.3, -9 + i * 3), if i % 2 == 0 then WOOD else rgb(170, 122, 82))
		end
		for _, s in { -1, 1 } do
			part(m, "Dark", Vector3.new(20, 2, 2), CFrame.new(s * 6, 0.4, 0) * SIDE, NAVY, Enum.PartType.Cylinder)
			part(m, "Rail", Vector3.new(0.4, 3, 0.4), CFrame.new(s * 7.6, 3, 8), WOOD_DARK)
			part(m, "Rail", Vector3.new(0.4, 3, 0.4), CFrame.new(s * 7.6, 3, -8), WOOD_DARK)
			part(m, "Rope", Vector3.new(0.25, 0.25, 16), CFrame.new(s * 7.6, 4.2, 0), rgb(222, 200, 150))
		end
	end,
	SidePlane = function(m)
		part(m, "Body", Vector3.new(26, 6, 6), CFrame.new(0, 5, 0) * SIDE, rgb(236, 230, 214), Enum.PartType.Cylinder)
		part(m, "Trim", Vector3.new(38, 0.7, 6), CFrame.new(0, 8.2, -3), RED)
		part(m, "Trim", Vector3.new(13, 0.5, 3.4), CFrame.new(0, 6.6, 11), RED)
		part(m, "Trim", Vector3.new(0.5, 6, 3.6), CFrame.new(0, 9.4, 11.4), RED)
		for _, s in { -1, 1 } do
			part(m, "Dark", Vector3.new(1, 2.4, 2.4), CFrame.new(s * 4, 1.2, -4), DARK, Enum.PartType.Cylinder)
			part(m, "Dark", Vector3.new(5, 2.4, 2.4), CFrame.new(s * 10, 7, -5) * SIDE, DARK, Enum.PartType.Cylinder)
		end
		part(m, "Windows", Vector3.new(3.8, 1.6, 2), CFrame.new(0, 7.2, -10.4), rgb(140, 200, 230))
	end,
	SideCrate = function(m)
		part(m, "Wood", Vector3.new(4.4, 3.2, 4.4), CFrame.new(0, 1.6, 0), WOOD)
		part(m, "Trim", Vector3.new(4.7, 0.5, 4.7), CFrame.new(0, 3.1, 0), WOOD_DARK)
		part(m, "Trim", Vector3.new(4.7, 0.5, 4.7), CFrame.new(0, 0.25, 0), WOOD_DARK)
	end,
}

function SideProps.put(parent: Instance, name: string, at: CFrame, colors: { [string]: Color3 }?): Model
	return PropKit.put(parent, name, at, colors, function(model)
		PLAIN[name](model)
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				p.CFrame = at * p.CFrame
			end
		end
	end)
end

local put = SideProps.put

---------------------------------------------------------------------------------------------------
-- The railway
---------------------------------------------------------------------------------------------------

local LENGTH = 40

-- The remade model of something of the railway's (art/blender/rail.py), if it's been imported.
local function newest(name: string): string
	local remade = string.gsub(name, "^Side", "Rail")
	local assets = ServerStorage:FindFirstChild("Assets")
	local category = assets and assets:FindFirstChild("Environment")
	return if category and category:FindFirstChild(remade) then remade else name
end

-- The whole line: track in short pieces (so far-off ones needn't be there), and a tunnel at each end.
function SideProps.railway(parent: Instance)
	-- (it ends in the dark at the back of the tunnels)
	local along = Rail.Portal - 44
	while along < Rail.Length - Rail.Portal + 44 do
		-- (each piece reaches from one point on the line to the next, `LENGTH` away in a straight line)
		local from = Rail.at(along).Position
		local step = LENGTH
		for _ = 1, 4 do
			step *= LENGTH / (Rail.at(along + step).Position - from).Magnitude
		end
		local to = Rail.at(along + step).Position
		local track = put(parent, newest("SideTrack"), CFrame.lookAt((from + to) / 2, to))
		for _, p in track:GetChildren() do
			if p:IsA("BasePart") then
				-- (only the bank's solid, so wheels don't catch on the rails)
				p.CanCollide = p.Name == "Gravel"
				p.CanTouch = false
				p.CastShadow = false
			end
		end
		along += step
	end
	RailEnds.build(parent)
end

-- Where the line goes over a road: a flat bit to drive over with a slope up to it on each side, and on
-- each approach a post with lights and an arm that comes down. Returns what closes it and opens it, and
-- where cars wait.
function SideProps.crossing(parent: Instance, crossing: Rail.Crossing): ((shut: boolean) -> (), { { post: BasePart, at: Vector3 } })
	local rail = Rail.at(crossing.x - Rail.From)
	local model = Instance.new("Model")
	model.Name = "Crossing"
	-- (as wide as the road, along the line, and a bit; its top just under the top of the rails)
	local wide, half = crossing.wide + 3, 5.6
	local top = rail.Position.Y + 0.56
	local flat = CFrame.lookAlong(Vector3.new(rail.X, top, rail.Z), rail.LookVector * Vector3.new(1, 0, 1))
	local ASPHALT = rgb(74, 76, 88)
	local panel = part(model, "Panel", Vector3.new(half * 2, 0.6, wide), flat * CFrame.new(0, -0.3, 0), ASPHALT)
	panel:SetAttribute("Surface", "asphalt")
	local high, long = top - crossing.y, 13
	for _, s in { -1, 1 } do
		local slope = Instance.new("WedgePart")
		slope.Name = "Slope"
		slope.Anchored = true
		slope.Size = Vector3.new(wide, high, long)
		slope.CFrame = CFrame.lookAlong((flat * CFrame.new(s * (half + long / 2), -high / 2, 0)).Position, flat.RightVector * s)
		slope.Color = ASPHALT
		slope.Material = Enum.Material.SmoothPlastic
		slope:SetAttribute("Surface", "asphalt")
		slope.Parent = model
	end
	local lamps: { BasePart } = {}
	local arms: { { part: BasePart, up: CFrame, down: CFrame } } = {}
	local waits = {}
	for _, s in { -1, 1 } do
		-- (facing whoever's coming: `s` is the side of the line they're on, and they're on the right)
		local toward = crossing.look * -s
		local stand = CFrame.lookAlong(Vector3.new(rail.X, crossing.y, rail.Z) + crossing.look * s * 25, toward)
		local at = stand * CFrame.new(crossing.wide / 2 + 2.4, 0, 0)
		at = CFrame.lookAlong(StreetProps.ground(at.Position), -toward)
		local post = PropKit.rod(model, "Post", 9.5, 0.6, at, STEEL)
		for _, turn in { -45, 45 } do
			local cross = part(model, "Cross", Vector3.new(4.4, 0.7, 0.2), at * CFrame.new(0, 8.6, -0.45) * CFrame.Angles(0, 0, math.rad(turn)), rgb(244, 240, 230))
			cross.Size -= Vector3.new(0, 0, if turn > 0 then 0.06 else 0)
		end
		for _, x in { -1.1, 1.1 } do
			part(model, "Hood", Vector3.new(1.4, 1.4, 0.4), at * CFrame.new(x, 6, -0.4), DARK)
			table.insert(lamps, part(model, "Lamp", Vector3.new(0.2, 1, 1), at * CFrame.new(x, 6, -0.65) * SIDE, rgb(110, 34, 34), Enum.PartType.Cylinder))
		end
		-- (out over the lane they're in: `at` faces them, so that's to its right)
		local arm = part(model, "Arm", Vector3.new(crossing.wide / 2 + 1, 0.5, 0.3), at, rgb(232, 84, 72))
		arm.CanCollide, arm.CanTouch, arm.CanQuery = false, false, false
		local pivot, reach = at * CFrame.new(0, 3.4, 0.5), CFrame.new(arm.Size.X / 2, 0, 0)
		table.insert(arms, { part = arm, up = pivot * CFrame.Angles(0, 0, math.rad(82)) * reach, down = pivot * reach })
		arm.CFrame = arms[#arms].up
		table.insert(waits, { post = post, at = (stand * CFrame.new(9, 2, 0)).Position })
	end
	model.Parent = parent

	local shut = false
	local OFF, ON = rgb(110, 34, 34), rgb(255, 70, 56)
	local function set(to: boolean)
		if to == shut then
			return
		end
		shut = to
		for _, arm in arms do
			TweenService:Create(arm.part, TweenInfo.new(1.6, Enum.EasingStyle.Sine), { CFrame = if to then arm.down else arm.up }):Play()
		end
		if not to then
			for _, lamp in lamps do
				lamp.Color, lamp.Material = OFF, Enum.Material.SmoothPlastic
			end
			return
		end
		task.spawn(function()
			local tick = 0
			while shut do
				tick += 1
				for i, lamp in lamps do
					local on = (i + tick) % 2 == 0
					lamp.Color, lamp.Material = if on then ON else OFF, if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
				end
				task.wait(0.6)
			end
		end)
	end
	return set, waits
end

local CARS: { [string]: string } = { engine = "SideEngine", tank = "SideTank", box = "SideBox", flat = "SideFlat", cargo = "SideCargo" }

-- One of the train's cars, its wheels on the track at `at` and its front along it.
function SideProps.car(parent: Instance, kind: string, at: CFrame): Model
	local car = put(parent, newest(CARS[kind]), at)
	-- (what's solid is a plain block with a flat roof: easier to stand on, and to get out of the way of)
	for _, p in car:GetChildren() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		end
	end
	local block = PropKit.hidden(car, "Block", Vector3.new(Rail.CarWide, Rail.CarHigh - 1, Rail.CarLong), at * CFrame.new(0, (Rail.CarHigh + 1) / 2, 0))
	block.CanCollide, block.CanQuery = true, true
	if kind == "engine" then
		local beam = Instance.new("SpotLight")
		beam.Face = Enum.NormalId.Front
		beam.Angle, beam.Range, beam.Brightness = 60, 60, 2.5
		beam.Color = rgb(255, 240, 200)
		beam.Parent = block
	end
	car.PrimaryPart = block
	return car
end

-- The cars every client copies.
function SideProps.publishTrain(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Train"
	for i, car in Rail.Cars do
		local model = SideProps.car(folder, car.kind, CFrame.new())
		model.Name = `Car{i}`
	end
	folder.Parent = ReplicatedStorage
	return folder
end

---------------------------------------------------------------------------------------------------
-- The routes
---------------------------------------------------------------------------------------------------

local function sign(parent: Instance, at: CFrame, text: string, color: Color3)
	for _, x in { -2.6, 2.6 } do
		part(parent, "Post", Vector3.new(0.5, 5, 0.5), at * CFrame.new(x, 2.5, 0.3), WOOD_DARK)
	end
	part(parent, "Board", Vector3.new(7, 2.4, 0.4), at * CFrame.new(0, 4.4, 0), WOOD)
	PropKit.words(parent, Vector3.new(6.4, 1.9, 0.1), at * CFrame.new(0, 4.4, -0.26), text, color)
end

-- One end of a route. Returns where a car comes out (on the ground, facing away) and what its prompt's on.
function SideProps.routeEnd(parent: Instance, route: Routes.Route, spot: Routes.End): (CFrame, Attachment)
	local base = CFrame.lookAlong(StreetProps.ground(spot.at), spot.look)
	local model = Instance.new("Model")
	model.Name = `Route_{route.id}`
	if route.id == "tunnel" then
		put(model, "SideDoorway", base * CFrame.new(0, 0, 15))
		for _, x in { -6.4, 6.4 } do
			local lamp = part(model, "Lamp", Vector3.new(0.8, 1, 0.8), base * CFrame.new(x, 9.6, 13), rgb(255, 214, 140), nil, Enum.Material.Neon)
			PropKit.light(lamp, rgb(255, 206, 130), 18, 0.8)
		end
	elseif route.id == "undertow" then
		-- (art/blender/slacknight.py's, or the mine's till that's in)
		if not PropKit.building(model, "SmugglerDrain", base * CFrame.new(0, 0, 15)) then
			put(model, "SideDoorway", base * CFrame.new(0, 0, 15))
		end
		for _, x in { -6.4, 6.4 } do
			local lamp = PropKit.hidden(model, "Glow", Vector3.one * 0.4, base * CFrame.new(x, 9, 12.4))
			PropKit.light(lamp, rgb(120, 240, 200), 20, 0.8)
		end
		-- (after dark, with the street lamps)
		for _, lamp in model:GetDescendants() do
			if lamp:IsA("BasePart") and lamp.Name == "Glow" then
				local light = lamp:FindFirstChildWhichIsA("Light")
				if light then
					light.Enabled = false
				end
				CollectionService:AddTag(lamp, "StreetLight")
			end
		end
	elseif route.id == "raft" then
		put(model, "SideRaft", base * CFrame.new(0, 0, 21))
	else
		put(model, "SidePlane", base * CFrame.new(0, 0, 24))
		part(model, "Pole", Vector3.new(0.5, 13, 0.5), base * CFrame.new(16, 6.5, 6), STEEL)
		part(model, "Sock", Vector3.new(1.6, 1.6, 5), base * CFrame.new(16, 12.4, 8.6), RED)
	end
	sign(model, base * CFrame.new(-13, 0, 4) * CFrame.Angles(0, math.rad(-18), 0), route.name, rgb(255, 244, 220))
	local anchor = PropKit.hidden(model, "Way", Vector3.one, base * CFrame.new(0, 3.5, 4))
	local point = Instance.new("Attachment")
	point.Parent = anchor
	model.Parent = parent
	return base, point
end

return SideProps
