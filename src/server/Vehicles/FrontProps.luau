--!strict
-- What stands on a business lot (Config.Fronts.Lots): the pavement and its drive, and either a "for
-- lease" sign or somebody's car wash, diner or arcade with whatever they've put outside it. Put up while
-- the game runs, so it needs no place in the map. The models are art/blender/businesses.py's; plain parts
-- until they're in. Everything's set out round the middle of the lot, front toward -Z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fronts = require(script.Parent.Parent.Jobs.Fronts)
local Approach = require(script.Parent.Approach)
local PropKit = require(script.Parent.PropKit)

local CFG = Config.Fronts
local part, rod, put = PropKit.part, PropKit.rod, PropKit.put

local FrontProps = {}

local rgb = Color3.fromRGB
local ASPHALT, WHITE, CREAM, DARK = rgb(74, 76, 86), rgb(244, 244, 240), rgb(244, 236, 220), rgb(42, 42, 50)
local STEEL, GLASS, WOOD, GOLD, GREEN = rgb(170, 174, 184), rgb(150, 206, 220), rgb(206, 152, 104), rgb(246, 190, 70), rgb(92, 158, 84)
local FLOOR = 0.3

-- where each kind has its door, its name board and its roof star
type Plan = { door: Vector3, board: Vector3, size: Vector3, star: Vector3 }
local PLANS: { [string]: Plan } = {
	wash = { door = Vector3.new(-9, 0, -2), board = Vector3.new(-9, 13.6, -1.6), size = Vector3.new(20, 3.6, 0.1), star = Vector3.new(11, 13.6, 6.4) },
	diner = { door = Vector3.new(0, 0, -3), board = Vector3.new(0, 13.9, -1.6), size = Vector3.new(25, 3.8, 0.1), star = Vector3.new(16, 11.8, 8) },
	arcade = { door = Vector3.new(0, 0, -2), board = Vector3.new(0, 13.2, -4.6), size = Vector3.new(27, 4, 0.1), star = Vector3.new(14, 16.6, 8) },
}

-- Plain versions. "Main" takes the owner's paint and "Accent" the sign's color.
local BUILD: { [string]: (Model, CFrame) -> () } = {}

function BUILD.wash(m, at)
	part(m, "Main", Vector3.new(22, 11, 22), at * CFrame.new(-9, 5.5, 9), CREAM)
	part(m, "Accent", Vector3.new(22.6, 0.8, 22.6), at * CFrame.new(-9, 11.2, 9), GOLD)
	part(m, "Glass", Vector3.new(6, 5, 0.3), at * CFrame.new(-16, 5, -2.1), GLASS)
	part(m, "Glass", Vector3.new(4, 5, 0.3), at * CFrame.new(-2.4, 5, -2.1), GLASS)
	part(m, "Dark", Vector3.new(4.2, 7.6, 0.4), at * CFrame.new(-9, 3.8, -2.15), DARK)
	-- the tunnel
	for _, x in { 2.6, 19.4 } do
		part(m, "Main", Vector3.new(1.2, 11, 22), at * CFrame.new(x, 5.5, 9), CREAM)
	end
	part(m, "Main", Vector3.new(15.6, 11, 1), at * CFrame.new(11, 5.5, 19.5), CREAM)
	part(m, "Accent", Vector3.new(18.6, 1.6, 23), at * CFrame.new(11, 11.8, 9), GOLD)
	for i = 0, 2 do
		for _, x in { 4.6, 17.4 } do
			rod(m, "Brush", 8, 2.6, at * CFrame.new(x, 0.2, 3 + i * 5.5), if i % 2 == 0 then rgb(76, 150, 220) else rgb(240, 108, 96)).CanCollide = false
		end
	end
end

function BUILD.diner(m, at)
	part(m, "Main", Vector3.new(40, 4.4, 22), at * CFrame.new(0, 2.2, 9), CREAM)
	part(m, "Glass", Vector3.new(39.4, 4, 21.4), at * CFrame.new(0, 6.4, 9), GLASS)
	part(m, "Steel", Vector3.new(40.3, 0.4, 22.3), at * CFrame.new(0, 4.4, 9), STEEL)
	part(m, "Main", Vector3.new(40, 2.6, 22), at * CFrame.new(0, 9.7, 9), CREAM)
	part(m, "Accent", Vector3.new(42, 0.7, 24), at * CFrame.new(0, 11.3, 9), GOLD)
	part(m, "Accent", Vector3.new(38, 0.5, 3), at * CFrame.new(0, 8.6, -3.4), GOLD)
	part(m, "Dark", Vector3.new(4.6, 7.8, 0.6), at * CFrame.new(0, 3.9, -2.1), DARK)
end

function BUILD.arcade(m, at)
	part(m, "Main", Vector3.new(40, 15, 22), at * CFrame.new(0, 7.5, 9), rgb(112, 134, 206))
	part(m, "Accent", Vector3.new(41, 1, 23), at * CFrame.new(0, 15.4, 9), GOLD)
	part(m, "Dark", Vector3.new(29, 5, 2.6), at * CFrame.new(0, 13.2, -3.2), DARK)
	part(m, "Accent", Vector3.new(29.6, 0.5, 3), at * CFrame.new(0, 10.6, -3.2), GOLD)
	for _, x in { -13, 13 } do
		part(m, "Glass", Vector3.new(9, 6, 0.3), at * CFrame.new(x, 5, -2.1), GLASS)
	end
	part(m, "Dark", Vector3.new(7, 8, 0.4), at * CFrame.new(0, 4, -2.15), DARK)
end

-- What's solid of each, as plain blocks nobody sees: { size, where its middle is }. (The car wash can be
-- driven into.)
local SOLID: { [string]: { { Vector3 } } } = {
	wash = {
		{ Vector3.new(22.6, 11.6, 22), Vector3.new(-8.8, 5.8, 9) },
		{ Vector3.new(1.6, 10.6, 22), Vector3.new(20.2, 5.3, 9) },
		{ Vector3.new(18, 10.6, 1.4), Vector3.new(11, 5.3, 19.2) },
		{ Vector3.new(19, 1, 22), Vector3.new(11, 11.4, 9) },
		{ Vector3.new(8, 1, 22), Vector3.new(11, 13, 9) },
		{ Vector3.new(1.9, 3.8, 9), Vector3.new(-21.2, 1.9, 8) },
	},
	diner = {
		{ Vector3.new(40, 11.7, 13), Vector3.new(0, 5.85, 9) },
		{ Vector3.new(32, 11.7, 22), Vector3.new(0, 5.85, 9) },
		{ Vector3.new(8.6, 10.4, 1), Vector3.new(0, 5.2, -2.4) },
	},
	arcade = { { Vector3.new(40, 16.8, 22), Vector3.new(0, 8.4, 9) } },
}

local function solid(parent: Instance, size: Vector3, at: CFrame, shape: Enum.PartType?)
	local block = PropKit.hidden(parent, "Solid", size, at)
	block.Shape = shape or Enum.PartType.Block
	block.CanCollide, block.CanQuery = true, true
end

-- (standing on `at`)
local function solidRound(parent: Instance, high: number, wide: number, at: CFrame)
	solid(parent, Vector3.new(high, wide, wide), at * CFrame.new(0, high / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
end

local MODEL = { wash = "FrontWash", diner = "FrontDiner", arcade = "FrontArcade" }

local function planter(home: Instance, at: CFrame)
	put(home, "FrontPlanter", at, nil, function(m)
		part(m, "Wood", Vector3.new(2.6, 1.6, 2.6), at * CFrame.new(0, 0.8, 0), WOOD)
		part(m, "Leaves", Vector3.new(2.8, 2.8, 2.8), at * CFrame.new(0, 2.6, 0), GREEN, Enum.PartType.Ball)
	end)
	solid(home, Vector3.new(2.8, 2, 2.8), at * CFrame.new(0, 1, 0))
end

-- What each thing is and where it goes.
local DECOR: { [string]: (Instance, CFrame, Plan, Color3) -> () } = {}

function DECOR.planters(home, base, plan)
	-- (either side of the step, which is wider where there are two doors)
	local out = if plan.door.X == 0 then 7.4 else 5
	for _, s in { -1, 1 } do
		planter(home, base * CFrame.new(plan.door.X + s * out, FLOOR, -4.4))
	end
end

function DECOR.lights(home, base)
	for _, s in { -1, 1 } do
		local from, to = Vector3.new(s * 20, 9.6, -2.4), Vector3.new(s * 30, 9.6, -20)
		rod(home, "Pole", 10, 0.4, base * CFrame.new(to.X, FLOOR, to.Z), DARK)
		local before = from
		for i = 1, 8 do
			local t = i / 8
			local here = from:Lerp(to, t) - Vector3.new(0, 1.8 * 4 * t * (1 - t), 0)
			local a, b = base * before, base * here
			local wire = part(home, "Wire", Vector3.new(0.07, 0.07, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), DARK)
			wire.CanCollide, wire.CastShadow = false, false
			if i < 8 then
				local bulb = part(home, "Bulb", Vector3.one * 0.5, base * CFrame.new(here - Vector3.new(0, 0.3, 0)), rgb(255, 224, 160), Enum.PartType.Ball, Enum.Material.Neon)
				bulb.CanCollide, bulb.CastShadow = false, false
				if i == 4 then
					PropKit.light(bulb, rgb(255, 210, 140), 22, 0.6)
				end
			end
			before = here
		end
	end
end

function DECOR.tables(home, base, _plan, accent)
	for i = 0, 1 do
		local at = base * CFrame.new(26, FLOOR, -5 - i * 7.5)
		put(home, "FrontTable", at, { Accent = accent }, function(m)
			rod(m, "Steel", 7.4, 0.25, at, STEEL)
			rod(m, "Wood", 0.3, 4, at * CFrame.new(0, 2.6, 0), WOOD)
			rod(m, "Accent", 0.5, 6.4, at * CFrame.new(0, 7, 0), accent).CanCollide = false
			for k = 0, 2 do
				rod(m, "Dark", 1.6, 1.4, at * CFrame.Angles(0, k * math.pi * 2 / 3, 0) * CFrame.new(0, 0, 2.7), DARK)
			end
		end)
		solidRound(home, 2.8, 4.2, at)
	end
end

function DECOR.tubeman(home, base, _plan, accent)
	local at = base * CFrame.new(-4.5, FLOOR, -19)
	put(home, "FrontTubeMan", at, { Accent = accent }, function(m)
		part(m, "Dark", Vector3.new(2.4, 1.6, 2.4), at * CFrame.new(0, 0.8, 0), DARK)
		for i, bend in { 4, -6, 9 } do
			rod(m, "Accent", 3.4, 1.8, at * CFrame.new((i - 2) * 0.25, 1.5 + (i - 1) * 3.2, 0) * CFrame.Angles(0, 0, math.rad(bend)), accent)
		end
		for _, s in { -1, 1 } do
			rod(m, "Accent", 4, 0.9, at * CFrame.new(s * 0.7, 8, 0) * CFrame.Angles(0, 0, math.rad(-s * 50)), accent).CanCollide = false
			part(m, "Eye", Vector3.one * 0.5, at * CFrame.new(s * 0.4, 10.2, -0.85), WHITE, Enum.PartType.Ball)
		end
	end)
	solidRound(home, 9, 2, at)
end

function DECOR.star(home, base, plan, accent)
	local at = base * CFrame.new(plan.star + Vector3.new(0, FLOOR, 0))
	put(home, "FrontStar", at, { Accent = accent }, function(m)
		rod(m, "Steel", 2.6, 0.5, at, STEEL)
		for i = 0, 2 do
			part(m, "Accent", Vector3.new(1.5, 6, 0.8), at * CFrame.new(0, 5, 0) * CFrame.Angles(0, 0, math.rad(i * 60)), accent)
		end
	end)
end

function DECOR.statue(home, base)
	local at = base * CFrame.new(26.5, FLOOR, -19.6)
	put(home, "FrontFish", at, nil, function(m)
		part(m, "Dark", Vector3.new(3.4, 2, 3.4), at * CFrame.new(0, 1, 0), DARK)
		part(m, "Gold", Vector3.new(2.6, 5, 3.4), at * CFrame.new(0, 4.6, 0), GOLD, Enum.PartType.Ball)
		part(m, "Gold", Vector3.new(0.6, 2.4, 2.4), at * CFrame.new(0, 7, 0) * CFrame.Angles(math.rad(45), 0, 0), GOLD)
	end)
	solid(home, Vector3.new(4, 9, 4), at * CFrame.new(0, 4.5, 0))
end

function DECOR.fountain(home, base)
	local at = base * CFrame.new(-20, FLOOR, -12)
	put(home, "FrontFountain", at, nil, function(m)
		rod(m, "Stone", 1.4, 9, at, CREAM)
		rod(m, "Water", 0.1, 7.8, at * CFrame.new(0, 1.4, 0), rgb(104, 190, 220))
		rod(m, "Stone", 4, 1.2, at, CREAM)
		rod(m, "Stone", 0.5, 4, at * CFrame.new(0, 3.6, 0), CREAM)
	end)
	solidRound(home, 1.9, 9.2, at)
	solidRound(home, 4.4, 1.4, at)
	-- the water, up and over
	local jet = PropKit.hidden(home, "Jet", Vector3.new(0.4, 0.4, 0.4), at * CFrame.new(0, 4.6, 0))
	local spray = Instance.new("ParticleEmitter")
	spray.Texture = "rbxasset://textures/particles/smoke_main.dds"
	spray.Color = ColorSequence.new(rgb(206, 236, 246))
	spray.Transparency = NumberSequence.new(0.45, 1)
	spray.Size = NumberSequence.new(0.35, 0.7)
	spray.Lifetime = NumberRange.new(0.7, 0.9)
	spray.Speed = NumberRange.new(7, 9)
	spray.Acceleration = Vector3.new(0, -26, 0)
	spray.SpreadAngle = Vector2.new(24, 24)
	spray.Rate = 22
	spray.Parent = jet
end

export type Built = { model: Model, door: BasePart, state: TextLabel? }

function FrontProps.base(index: number): CFrame
	local lot = CFG.Lots[index]
	return CFrame.lookAlong(lot.At, lot.Face)
end

-- Puts up lot `index`: `front` and who has it, or nothing on it.
function FrontProps.build(home: Instance, index: number, front: Fronts.Front?, owner: string?): Built
	local base = FrontProps.base(index)
	local size = CFG.LotSize
	local model = Instance.new("Model")
	model.Name = `Lot{index}`
	local slab = part(model, "Pavement", Vector3.new(size.X, FLOOR + 0.4, size.Z), base * CFrame.new(0, FLOOR / 2 - 0.2, 0), rgb(196, 192, 184), nil, Enum.Material.Concrete)
	slab:SetAttribute("Surface", "paved")
	-- the drive, out to the road's edge with the curb opened for it
	local edge = base * CFrame.new(11, 0, -size.Z / 2 - CFG.Out)
	Approach.openCurb(edge.Position, 32)
	Approach.lay(model, { edge.Position, (edge * CFrame.new(0, 0, CFG.Out)).Position }, { wide = 20, look = "asphalt", flare = 6, roadTop = 0.44, under = 2, endTop = FLOOR + 0.03, name = "Drive" })
	local yard = part(model, "Yard", Vector3.new(20, 0.06, 19), base * CFrame.new(11, FLOOR + 0.03, -12.5), ASPHALT)
	yard:SetAttribute("Surface", "paved")

	if not front or front.kind == "" then
		local at = base * CFrame.new(-10, FLOOR, -17)
		put(model, "FrontLease", at, nil, function(m)
			for _, s in { -1, 1 } do
				part(m, "Wood", Vector3.new(0.6, 8, 0.6), at * CFrame.new(s * 4.4, 4, 0.4), WOOD)
			end
			part(m, "Cream", Vector3.new(10.4, 5, 0.4), at * CFrame.new(0, 5.4, 0), CREAM)
		end)
		PropKit.words(model, Vector3.new(9.4, 2.2, 0.1), at * CFrame.new(0, 6.5, -0.26), "FOR LEASE", rgb(206, 74, 64))
		PropKit.words(model, Vector3.new(9.4, 1.4, 0.1), at * CFrame.new(0, 4.4, -0.26), "Your business here", DARK)
		solid(model, Vector3.new(13, 9, 1), at * CFrame.new(0, 4.5, 0.2))
		local spot = PropKit.hidden(model, "Door", Vector3.one, at * CFrame.new(0, 3.5, -0.5))
		model.Parent = home
		return { model = model, door = spot }
	end

	local plan = PLANS[front.kind]
	local main, accent = CFG.Colors[front.paint] or CFG.Colors[1], CFG.Colors[front.sign] or CFG.Colors[1]
	local at = base * CFrame.new(0, FLOOR, 0)
	put(model, MODEL[front.kind], at, { Main = main, Accent = accent }, function(m)
		BUILD[front.kind](m, at)
	end)
	for _, block in SOLID[front.kind] do
		solid(model, block[1], at * CFrame.new(block[2]))
	end
	local kind = Fronts.kind(front.kind)
	-- its name, on a dark board
	local board = at * CFrame.new(plan.board)
	if front.kind ~= "arcade" then
		part(model, "Board", plan.size + Vector3.new(1.2, 1, 0.5), board * CFrame.new(0, 0, 0.4), rgb(44, 46, 66))
	end
	PropKit.words(model, plan.size, board, kind.Names[front.name] or kind.Names[1], accent:Lerp(WHITE, 0.25), "Sign")
	PropKit.light(PropKit.hidden(model, "SignLight", Vector3.one, board * CFrame.new(0, -1, -5)), accent:Lerp(WHITE, 0.5), 20, 0.5)
	part(model, "StatePlate", Vector3.new(3.3, 1.2, 0.12), at * CFrame.new(plan.door + Vector3.new(0, 6.2, -0.48)), rgb(44, 46, 66)).CanCollide = false
	local state = PropKit.words(model, Vector3.new(3, 1, 0.1), at * CFrame.new(plan.door + Vector3.new(0, 6.2, -0.6)), "OPEN", rgb(140, 230, 150), "State")
	for id, out in front.decor do
		if out and DECOR[id] then
			DECOR[id](model, base, plan, accent)
		end
	end
	local door = PropKit.hidden(model, "Door", Vector3.new(4, 7, 1), at * CFrame.new(plan.door + Vector3.new(0, 3.6, -0.7)))
	door:SetAttribute("Owner", owner)
	model.Parent = home
	return { model = model, door = door, state = state }
end

return FrontProps
