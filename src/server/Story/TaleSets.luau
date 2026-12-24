--!strict
-- The memories' own places: a night years ago, put up far off the map for one player and gone after.
-- While they're there they look like whoever they are in it, and it's that night's weather and time of day
-- (the TaleClock and TaleWeather attributes: SceneController).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local Landing = require(script.Parent.Parent.Vehicles.Landing)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local Pieces = require(script.Parent.Parent.Tales.Pieces)

local rgb = Color3.fromRGB

export type Kind = {
	-- who they are in it (Avatars; themselves if it doesn't say), what time it is, and the weather
	as: string?,
	clock: number,
	weather: string,
	-- where they come in
	start: string,
	-- what's there, from the middle of it: returns the spots
	build: (model: Model, base: CFrame) -> { [string]: CFrame },
}
export type Set = {
	id: string,
	model: Model,
	spots: { [string]: CFrame },
	base: CFrame,
	slot: number,
	from: CFrame?,
	was: HumanoidDescription?,
}

local TaleSets = {}

-- how far from the middle of one counts as having left it, and where they're put
local EDGE = 260
local FAR = Vector3.new(9000, 260, -9000)
local APART = 1100

local function ground(model: Model, base: CFrame, size: Vector3, at: Vector3, color: Color3, material: Enum.Material?): Part
	return PropKit.part(model, "Ground", size, base * CFrame.new(at - Vector3.new(0, size.Y / 2, 0)), color, nil, material)
end

TaleSets.List = {
	-- the harbor light, twelve years ago: a rock in black water, and the way home over the causeway
	storm = {
		as = "marinaYoung", clock = 21.6, weather = "rain", start = "Start",
		build = function(model, base)
			ground(model, base, Vector3.new(1600, 2, 1600), Vector3.new(0, -9, 0), rgb(20, 34, 48), Enum.Material.Glass)
			ground(model, base, Vector3.new(74, 14, 66), Vector3.new(0, 0, -6), rgb(86, 90, 102), Enum.Material.Slate)
			ground(model, base, Vector3.new(18, 10, 190), Vector3.new(0, 0, -128), rgb(96, 96, 104), Enum.Material.Slate)
			ground(model, base, Vector3.new(150, 12, 70), Vector3.new(0, 0, -250), rgb(70, 92, 76), Enum.Material.Grass)
			for i = 0, 8 do
				for _, side in { -1, 1 } do
					PropKit.rod(model, "Post", 3.4, 0.5, base * CFrame.new(side * 8, 0, -44 - i * 21), rgb(120, 88, 62))
				end
			end
			-- (nobody goes over the side in the dark)
			for _, wall in { { Vector3.new(1, 30, 190), Vector3.new(9.4, 14, -128) }, { Vector3.new(1, 30, 190), Vector3.new(-9.4, 14, -128) }, { Vector3.new(74, 40, 1), Vector3.new(0, 18, 27) }, { Vector3.new(1, 40, 66), Vector3.new(37, 18, -6) }, { Vector3.new(1, 40, 66), Vector3.new(-37, 18, -6) }, { Vector3.new(27, 40, 1), Vector3.new(23, 18, -39) }, { Vector3.new(27, 40, 1), Vector3.new(-23, 18, -39) } } do
				local p = PropKit.part(model, "Edge", wall[1], base * CFrame.new(wall[2]), rgb(0, 0, 0))
				p.Transparency, p.CanQuery, p.CastShadow = 1, false, false
			end
			local piece = Pieces.make("HarborLight", base * CFrame.new(0, 0, 0), model, { nightGlow = false })
			local spots = piece.spots
			local lamp = PropKit.hidden(model, "HarborLamp", Vector3.one * 0.4, spots.Lamp)
			lamp:SetAttribute("Memory", true)
			CollectionService:AddTag(lamp, "HarborLamp")
			spots.Start = base * CFrame.new(0, 0, -60) * CFrame.Angles(0, math.rad(180), 0)
			spots.Path = base * CFrame.new(0, 0, -90)
			spots.PathFar = base * CFrame.new(0, 0, -180)
			spots.Home = base * CFrame.new(0, 0, -226)
			spots.Danny = base * CFrame.new(60, -8, 120) * CFrame.Angles(0, math.rad(180), 0)
			spots.High = base * CFrame.new(46, 60, -190)
			return spots
		end,
	},
	-- the Reyes' apartment, fifteen years ago, with dinner on the stove
	apartment = {
		as = "nadiaYoung", clock = 18.4, weather = "clear", start = "Start",
		build = function(model, base)
			-- (the hallway outside the door)
			ground(model, base, Vector3.new(22, 1, 12), Vector3.new(8, 0, -19), rgb(150, 108, 78), Enum.Material.WoodPlanks)
			PropKit.part(model, "Hall", Vector3.new(22, 12, 0.6), base * CFrame.new(8, 6, -25), rgb(196, 170, 140))
			for _, x in { -3, 19 } do
				PropKit.part(model, "Hall", Vector3.new(0.6, 12, 12), base * CFrame.new(x, 6, -19), rgb(196, 170, 140))
			end
			PropKit.part(model, "Hall", Vector3.new(22, 0.6, 12), base * CFrame.new(8, 12, -19), rgb(228, 214, 190))
			-- (nobody goes out of the windows, or the door)
			for _, wall in { { Vector3.new(36, 14, 1), Vector3.new(0, 6, 13.6) }, { Vector3.new(1, 14, 28), Vector3.new(-17.6, 6, 0) }, { Vector3.new(1, 14, 28), Vector3.new(17.6, 6, 0) }, { Vector3.new(36, 14, 1), Vector3.new(0, 6, -13.6) } } do
				local p = PropKit.part(model, "Edge", wall[1], base * CFrame.new(wall[2]), rgb(0, 0, 0))
				p.Transparency, p.CanQuery, p.CastShadow = 1, false, false
			end
			return Pieces.make("Apartment", base, model, { nightGlow = false }).spots
		end,
	},
	-- Mags' back room at the motel, now
	office = {
		clock = 20.4, weather = "clear", start = "Start",
		build = function(model, base)
			local wall, trim, wood, dark = rgb(214, 170, 142), rgb(244, 232, 210), rgb(140, 92, 64), rgb(96, 66, 52)
			local function box(name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material?): Part
				return PropKit.part(model, name, size, base * CFrame.new(at), color, nil, material)
			end
			ground(model, base, Vector3.new(30, 1, 24), Vector3.zero, rgb(156, 110, 78), Enum.Material.WoodPlanks)
			box("Rug", Vector3.new(13, 0.08, 9), Vector3.new(0, 0.04, -2.6), rgb(176, 82, 78), Enum.Material.Fabric)
			box("Ceiling", Vector3.new(30, 0.6, 24), Vector3.new(0, 11.9, 0), trim)
			for _, w in { { Vector3.new(30, 11.6, 0.6), Vector3.new(0, 5.8, 11.7) }, { Vector3.new(0.6, 11.6, 22.8), Vector3.new(-14.7, 5.8, 0) }, { Vector3.new(0.6, 11.6, 22.8), Vector3.new(14.7, 5.8, 0) }, { Vector3.new(30, 11.6, 0.6), Vector3.new(0, 5.8, -11.7) } } do
				box("Wall", w[1], w[2], wall)
			end
			for _, w in { { Vector3.new(28.8, 0.7, 0.2), Vector3.new(0, 0.35, 11.3) }, { Vector3.new(0.2, 0.7, 22.4), Vector3.new(-14.3, 0.35, 0) }, { Vector3.new(0.2, 0.7, 22.4), Vector3.new(14.3, 0.35, 0) } } do
				box("Skirting", w[1], w[2], trim)
			end
			-- the door, and the window with the sign's light in it
			box("DoorFrame", Vector3.new(5.6, 8.6, 0.3), Vector3.new(0, 4.3, -11.25), trim)
			box("Door", Vector3.new(4.6, 8, 0.2), Vector3.new(0, 4, -11), rgb(92, 150, 156))
			box("Knob", Vector3.new(0.4, 0.4, 0.4), Vector3.new(1.8, 3.8, -10.7), rgb(214, 176, 92))
			box("WindowFrame", Vector3.new(0.3, 5, 6.6), Vector3.new(-14.25, 6.4, -3), trim)
			box("Window", Vector3.new(0.2, 4.2, 5.8), Vector3.new(-14, 6.4, -3), rgb(196, 112, 128))
			for i = 0, 6 do
				box("Blind", Vector3.new(0.3, 0.16, 5.8), Vector3.new(-13.75, 4.6 + i * 0.6, -3), rgb(236, 220, 196))
			end
			-- her desk
			box("DeskTop", Vector3.new(11, 0.4, 4.6), Vector3.new(0, 3, 3), wood)
			box("DeskFront", Vector3.new(10, 2.4, 0.3), Vector3.new(0, 1.6, 1.4), dark)
			for _, x in { -4.2, 4.2 } do
				box("DeskSide", Vector3.new(2, 2.8, 3.6), Vector3.new(x, 1.4, 3.4), dark)
			end
			box("DrawerFront", Vector3.new(1.6, 0.8, 0.12), Vector3.new(4.2, 2.1, 5.26), wood)
			box("LampFoot", Vector3.new(1, 0.2, 1), Vector3.new(4.6, 3.3, 3.8), rgb(206, 164, 84))
			PropKit.rod(model, "LampStem", 1.5, 0.2, base * CFrame.new(4.6, 3.4, 3.8), rgb(206, 164, 84))
			local shade = PropKit.rod(model, "LampShade", 0.9, 1.7, base * CFrame.new(4.6, 4.9, 3.8), rgb(250, 226, 176))
			PropKit.light(shade, rgb(255, 214, 156), 26, 0.6)
			box("PhoneBase", Vector3.new(1.3, 0.5, 1), Vector3.new(-4.6, 3.45, 3.4), rgb(48, 46, 54))
			-- the closet, and shelves of her files
			box("Closet", Vector3.new(6, 9, 2.6), Vector3.new(10.4, 4.5, 10), dark)
			for _, x in { 8.95, 11.85 } do
				box("ClosetDoor", Vector3.new(2.7, 8.4, 0.16), Vector3.new(x, 4.5, 8.62), wood)
			end
			for _, y in { 1.6, 4.4, 7.2 } do
				box("Shelf", Vector3.new(9, 0.3, 2), Vector3.new(-8.6, y, 10.3), wood)
				for i = 0, 7 do
					local tall = 1.6 + (i * 5 % 3) * 0.2
					box("File", Vector3.new(0.7, tall, 1.4), Vector3.new(-12.2 + i, y + 0.15 + tall / 2, 10.3), if i % 3 == 0 then rgb(178, 86, 78) elseif i % 3 == 1 then rgb(92, 132, 146) else rgb(222, 190, 132))
				end
			end
			local spots: { [string]: CFrame } = {
				Start = base * CFrame.new(0, 0, -8) * CFrame.Angles(0, math.pi, 0), Door = base * CFrame.new(0, 0, -9) * CFrame.Angles(0, math.pi, 0),
				Mid = base * CFrame.new(0, 0, -1.6) * CFrame.Angles(0, math.pi, 0), Behind = base * CFrame.new(0, 0, 7), Chair = base * CFrame.new(0, 0, 7.4),
				Desk = base * CFrame.new(0, 3.2, 3), Phone = base * CFrame.new(-5.8, 3.4, 2.6), Drawer = base * CFrame.new(4.2, 2.4, 5.5),
				Closet = base * CFrame.new(10.4, 3.6, 8.2), Box = base * CFrame.new(-2.6, 3.2, 3.8), Window = base * CFrame.new(-12.6, 6.4, -3), Corner = base * CFrame.new(11, 0, -8.6),
			}
			for i = 1, 7 do
				spots[`Card{i}`] = base * CFrame.new(-4 + i * 1.15, 3.2, 1.5)
			end
			return spots
		end,
	},
	-- the Tullys' mill, six years ago, on the last good evening of it
	mill = {
		as = "boone", clock = 18.8, weather = "clear", start = "Start",
		build = function(model, base)
			ground(model, base, Vector3.new(420, 3, 420), Vector3.new(0, 0, 0), rgb(112, 156, 86), Enum.Material.Grass)
			local rng = Random.new(6)
			for i = 1, 46 do
				local angle, out = i / 46 * math.pi * 2, rng:NextNumber(96, 150)
				local tall, foot = rng:NextNumber(26, 44), base * CFrame.new(math.cos(angle) * out, 0, math.sin(angle) * out)
				PropKit.rod(model, "Trunk", tall * 0.4, 2, foot, rgb(104, 74, 54))
				for tier = 0, 2 do
					PropKit.rod(model, "Pine", tall * 0.24, 13 - tier * 3.6, foot * CFrame.new(0, tall * (0.26 + tier * 0.22), 0), rgb(56 + tier * 8, 96 + tier * 10, 70))
				end
			end
			for _, wall in { { Vector3.new(172, 40, 1), Vector3.new(0, 18, 82) }, { Vector3.new(172, 40, 1), Vector3.new(0, 18, -82) }, { Vector3.new(1, 40, 164), Vector3.new(86, 18, 0) }, { Vector3.new(1, 40, 164), Vector3.new(-86, 18, 0) } } do
				local p = PropKit.part(model, "Edge", wall[1], base * CFrame.new(wall[2]), rgb(0, 0, 0))
				p.Transparency, p.CanQuery, p.CastShadow = 1, false, false
			end
			local spots = Pieces.make("MillWorking", base, model, { nightGlow = false }).spots
			PropKit.words(model, Vector3.new(16, 1.9, 0.1), spots.Sign, "TULLY & BRIGGS", rgb(112, 76, 54), "BoardWords")
			-- their truck, out by the gate
			local truck, red, dark, pale = spots.Truck * CFrame.new(9, 0, 0), rgb(178, 74, 60), rgb(48, 50, 58), rgb(196, 220, 232)
			PropKit.part(model, "Truck", Vector3.new(7, 2, 17), truck * CFrame.new(0, 2.6, 0), red)
			PropKit.part(model, "Truck", Vector3.new(6.6, 2.8, 5), truck * CFrame.new(0, 5, -1.6), red)
			PropKit.part(model, "Truck", Vector3.new(5.6, 1.7, 0.2), truck * CFrame.new(0, 5.2, -4.15), pale)
			for _, x in { -3.3, 3.3 } do
				PropKit.part(model, "Truck", Vector3.new(0.4, 1.4, 7.4), truck * CFrame.new(x, 4.3, 4.7), red)
				for _, z in { -5.2, 5 } do
					PropKit.part(model, "Truck", Vector3.new(1.2, 3.2, 3.2), truck * CFrame.new(x, 1.6, z), dark, Enum.PartType.Cylinder)
				end
			end
			PropKit.part(model, "Truck", Vector3.new(6.2, 1.4, 0.4), truck * CFrame.new(0, 4.3, 8.2), red)
			spots.Start = spots.Door * CFrame.new(3, 0, 1)
			return spots
		end,
	},
} :: { [string]: Kind }

local open: { [Player]: Set } = {}
local holder: Folder

local function humanoidOf(player: Player): Humanoid?
	return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
end

function TaleSets.of(player: Player): Set?
	return open[player]
end

-- Puts a set up on its own, without anybody in it (a scene watched again).
function TaleSets.make(id: string, slot: number): Set
	local kind = TaleSets.List[id]
	assert(kind, `no set called {id}`)
	if not holder or not holder.Parent then
		holder = Instance.new("Folder")
		holder.Name = "TaleSets"
		holder.Parent = workspace
	end
	local base = CFrame.new(FAR + Vector3.new(slot * APART, 0, 0))
	local model = Instance.new("Model")
	model.Name = `Set_{id}`
	model.Parent = holder
	return { id = id, model = model, spots = kind.build(model, base), base = base, slot = slot, from = nil, was = nil }
end

local function freeSlot(): number
	local slot = 1
	while true do
		local taken = false
		for _, set in open do
			taken = taken or set.slot == slot
		end
		if not taken then
			return slot
		end
		slot += 1
	end
end

local function undress(character: Model)
	for _, child in character:GetChildren() do
		if child:GetAttribute("TaleWear") then
			child:Destroy()
		end
	end
end

-- Makes them look like whoever they are in it.
local function dress(player: Player, set: Set, as: string)
	local character, humanoid = player.Character, humanoidOf(player)
	if not character or not humanoid then
		return
	end
	local look, wear = Avatars.look(as)
	pcall(function()
		if not set.was then
			set.was = humanoid:GetAppliedDescription()
		end
		undress(character)
		humanoid:ApplyDescription(look)
		Avatars.wear(character, wear)
	end)
end

-- Takes them there. Yields. Nothing happens if they're in it already.
function TaleSets.enter(player: Player, id: string): Set
	local set = open[player]
	if set and set.id ~= id then
		TaleSets.leave(player)
		set = nil
	end
	if set and not TaleSets.strayed(player) then
		return set
	end
	local kind = TaleSets.List[id]
	local mine: Set = set or TaleSets.make(id, freeSlot())
	open[player] = mine
	local character = player.Character
	if character and not set then
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		mine.from = root and root.CFrame
	end
	player:SetAttribute("TaleClock", kind.clock)
	player:SetAttribute("TaleWeather", kind.weather)
	local start = mine.spots[kind.start]
	if kind.as then
		dress(player, mine, kind.as)
	end
	if player.Character and open[player] == mine then
		Landing.put(player, start * CFrame.new(0, 3.2, 0), true)
	end
	return mine
end

-- Sets the mill alight, and shuts its doors: a memory's set, once.
function TaleSets.burnSet(set: Set)
	if set.id ~= "mill" or set.model:FindFirstChild("Burning") then
		return
	end
	local fires = Instance.new("Model")
	fires.Name = "Burning"
	for _, x in { -3.55, 3.55 } do
		PropKit.part(fires, "Door", Vector3.new(7, 10.4, 0.5), set.base * CFrame.new(x, 6, -16.6), rgb(96, 66, 48))
		PropKit.part(fires, "Brace", Vector3.new(6.4, 0.7, 0.3), set.base * CFrame.new(x, 6, -17), rgb(72, 50, 40))
	end
	for i, at in { Vector3.new(-29, 3, 6), Vector3.new(-22, 9, -14), Vector3.new(-12, 14, -15), Vector3.new(2, 15, -15), Vector3.new(14, 11, -15), Vector3.new(21, 8, -10), Vector3.new(-14, 24, 0), Vector3.new(0, 25, 0), Vector3.new(14, 23, 0), Vector3.new(-10, 6, 4), Vector3.new(8, 6, 6) } do
		local spot = PropKit.hidden(fires, "Flame", Vector3.one, set.base * CFrame.new(at))
		local fire = Instance.new("Fire")
		fire.Size, fire.Heat = 16 + i % 3 * 4, 14
		fire.Color, fire.SecondaryColor = rgb(255, 150, 60), rgb(220, 70, 40)
		fire.Parent = spot
		if i % 3 == 1 then
			local smoke = Instance.new("Smoke")
			smoke.Size, smoke.RiseVelocity, smoke.Opacity = 14, 12, 0.35
			smoke.Color = rgb(60, 54, 58)
			smoke.Parent = spot
		end
		if i % 2 == 1 then
			PropKit.light(spot, rgb(255, 140, 60), 46, 0.5)
		end
	end
	fires.Parent = set.model
end
function TaleSets.burn(player: Player)
	local set = open[player]
	if set then
		TaleSets.burnSet(set)
		player:SetAttribute("TaleClock", 20.4)
		-- (out of the way of the doors, if they were in the way of them)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and set.base:PointToObjectSpace(root.Position).Z > -17.5 then
			(player.Character :: Model):PivotTo(set.spots.Outside * CFrame.new(0, 3.2, 0))
		end
	end
end

-- Lights the lamp in it, or puts it out.
function TaleSets.light(player: Player, on: boolean)
	local set = open[player]
	local lamp = set and set.model:FindFirstChild("HarborLamp")
	if lamp then
		lamp:SetAttribute("Lit", on)
	end
end

-- Whether they've got out of it somehow (reset, or over the edge).
function TaleSets.strayed(player: Player): boolean
	local set = open[player]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not set or not root then
		return false
	end
	local gap = root.Position - set.base.Position
	return (gap * Vector3.new(1, 0, 1)).Magnitude > EDGE + 60 or gap.Y < -40
end

-- Back to where they were, as themselves.
function TaleSets.leave(player: Player)
	local set = open[player]
	if not set then
		return
	end
	open[player] = nil
	player:SetAttribute("TaleClock", nil)
	player:SetAttribute("TaleWeather", nil)
	local character, humanoid = player.Character, humanoidOf(player)
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if player.Parent == Players and character and humanoid then
		if root and set.from and (root.Position - set.base.Position).Magnitude < 900 then
			local back = set.from
			pcall(function()
				player:RequestStreamAroundAsync(back.Position, 4)
			end)
			character:PivotTo(back)
		end
		undress(character)
		local was = set.was
		if was then
			pcall(function()
				humanoid:ApplyDescription(was)
			end)
		end
	end
	set.model:Destroy()
end

return TaleSets
