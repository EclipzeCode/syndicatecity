--!strict
-- Builds an arena room (ArenaService): an old warehouse high above the map, the same from both ends,
-- with containers, crates and a raised walkway to fight around, and a booth behind glass for whoever's
-- out of the round. The sides are red (-X) and blue (+X).

local ArenaRoom = {}

export type Room = {
	model: Model,
	-- where each side starts (two places each), and where they wait once they're out
	starts: { { CFrame } },
	booth: { CFrame },
	low: Vector3,
	high: Vector3,
}

local LENGTH, WIDTH, HEIGHT = 132, 84, 24
local RED, BLUE = Color3.fromRGB(150, 62, 56), Color3.fromRGB(58, 92, 146)
local CONCRETE, WALL, STEEL = Color3.fromRGB(126, 124, 128), Color3.fromRGB(150, 142, 136), Color3.fromRGB(74, 78, 90)
local WOOD, YELLOW = Color3.fromRGB(140, 102, 66), Color3.fromRGB(206, 160, 52)

function ArenaRoom.build(origin: Vector3, name: string): Room
	local model = Instance.new("Model")
	model.Name = name
	local base = CFrame.new(origin)

	local function part(className: string, label: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): BasePart
		local p = Instance.new(className) :: any
		p.Name = label
		p.Anchored = true
		p.Size = size
		p.CFrame = base * at
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local function block(label: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): BasePart
		return part("Part", label, size, at, color, material)
	end
	-- the same thing at both ends (turned half way round), in each side's color if it has one
	local function both(make: (turn: CFrame, side: Color3) -> ())
		make(CFrame.new(), RED)
		make(CFrame.Angles(0, math.pi, 0), BLUE)
	end

	-- the shell
	block("Floor", Vector3.new(LENGTH, 2, WIDTH), CFrame.new(0, -1, 0), CONCRETE, Enum.Material.Concrete)
	block("Roof", Vector3.new(LENGTH + 4, 2, WIDTH + 4), CFrame.new(0, HEIGHT + 1, 0), STEEL, Enum.Material.Metal)
	both(function(turn, side)
		block("EndWall", Vector3.new(2, HEIGHT, WIDTH + 4), turn * CFrame.new(-LENGTH / 2 - 1, HEIGHT / 2, 0), WALL, Enum.Material.Brick)
		block("Band", Vector3.new(0.5, 5, WIDTH - 2), turn * CFrame.new(-LENGTH / 2 + 0.25, 3.5, 0), side)
		block("StartLine", Vector3.new(1, 0.1, WIDTH - 8), turn * CFrame.new(-LENGTH / 2 + 18, 0.05, 0), side)
		for _, z in { -7, 7 } do
			block("StartPad", Vector3.new(8, 0.12, 8), turn * CFrame.new(-LENGTH / 2 + 9, 0.06, z), side)
		end
	end)
	block("BackWall", Vector3.new(LENGTH, HEIGHT, 2), CFrame.new(0, HEIGHT / 2, -WIDTH / 2 - 1), WALL, Enum.Material.Brick)
	-- (the other long wall has the booth's window in it)
	local OPEN, SILL, TOP = 44, 9, 18
	block("FrontWall", Vector3.new(LENGTH, SILL, 2), CFrame.new(0, SILL / 2, WIDTH / 2 + 1), WALL, Enum.Material.Brick)
	block("FrontWall", Vector3.new(LENGTH, HEIGHT - TOP, 2), CFrame.new(0, (HEIGHT + TOP) / 2, WIDTH / 2 + 1), WALL, Enum.Material.Brick)
	for _, sign in { -1, 1 } do
		block("FrontWall", Vector3.new((LENGTH - OPEN) / 2, TOP - SILL, 2), CFrame.new(sign * (LENGTH + OPEN) / 4, (TOP + SILL) / 2, WIDTH / 2 + 1), WALL, Enum.Material.Brick)
	end
	local glass = block("Window", Vector3.new(OPEN, TOP - SILL, 0.6), CFrame.new(0, (TOP + SILL) / 2, WIDTH / 2 + 1), Color3.fromRGB(170, 205, 225), Enum.Material.Glass)
	glass.Transparency = 0.7
	local boothZ = WIDTH / 2 + 2
	block("BoothFloor", Vector3.new(OPEN + 4, 1, 14), CFrame.new(0, SILL - 0.5, boothZ + 7), STEEL, Enum.Material.Metal)
	block("BoothRoof", Vector3.new(OPEN + 4, 1, 14), CFrame.new(0, TOP + 0.5, boothZ + 7), STEEL, Enum.Material.Metal)
	block("BoothBack", Vector3.new(OPEN + 4, TOP - SILL, 1), CFrame.new(0, (TOP + SILL) / 2, boothZ + 14.5), WALL, Enum.Material.Brick)
	for _, sign in { -1, 1 } do
		block("BoothSide", Vector3.new(1, TOP - SILL, 14), CFrame.new(sign * (OPEN / 2 + 1.5), (TOP + SILL) / 2, boothZ + 7), WALL, Enum.Material.Brick)
	end

	local function container(at: CFrame, color: Color3)
		local size = Vector3.new(20, 9, 9)
		block("Container", size, at * CFrame.new(0, size.Y / 2, 0), color, Enum.Material.Metal)
		local dark = color:Lerp(Color3.new(0, 0, 0), 0.22)
		for i = -4, 4 do
			for _, sign in { -1, 1 } do
				block("Rib", Vector3.new(0.8, 7.6, 0.3), at * CFrame.new(i * 2.1, size.Y / 2, sign * (size.Z / 2 + 0.15)), dark, Enum.Material.Metal)
			end
		end
		for _, sign in { -1, 1 } do
			block("Rail", Vector3.new(20.4, 0.5, 0.4), at * CFrame.new(0, 0.3, sign * (size.Z / 2 + 0.2)), dark, Enum.Material.Metal)
			block("Rail", Vector3.new(20.4, 0.5, 0.4), at * CFrame.new(0, size.Y - 0.3, sign * (size.Z / 2 + 0.2)), dark, Enum.Material.Metal)
		end
	end
	local function crate(at: CFrame, size: number)
		block("Crate", Vector3.one * size, at * CFrame.new(0, size / 2, 0), WOOD, Enum.Material.WoodPlanks)
		local dark = WOOD:Lerp(Color3.new(0, 0, 0), 0.25)
		for _, x in { -1, 1 } do
			for _, z in { -1, 1 } do
				block("Edge", Vector3.new(0.5, size + 0.16, 0.5), at * CFrame.new(x * (size / 2 - 0.12), (size + 0.16) / 2, z * (size / 2 - 0.12)), dark, Enum.Material.Wood)
			end
		end
	end

	both(function(turn, side)
		container(turn * CFrame.new(-30, 0, -24), side)
		container(turn * CFrame.new(-14, 0, 30) * CFrame.Angles(0, math.rad(90), 0), side:Lerp(YELLOW, 0.45))
		crate(turn * CFrame.new(-40, 0, 14) * CFrame.Angles(0, 0.3, 0), 5)
		crate(turn * CFrame.new(-34.6, 0, 18) * CFrame.Angles(0, -0.2, 0), 4)
		crate(turn * CFrame.new(-26, 0, 6), 4.5)
		crate(turn * CFrame.new(-4, 0, -31) * CFrame.Angles(0, 0.5, 0), 5)
		-- low walls to crouch behind
		for _, spot in { Vector3.new(-44, 0, -4), Vector3.new(-23, 0, -8) } do
			local at = turn * CFrame.new(spot)
			block("Barrier", Vector3.new(1.8, 3.4, 11), at * CFrame.new(0, 1.7, 0), Color3.fromRGB(158, 156, 152), Enum.Material.Concrete)
			block("Stripe", Vector3.new(1.9, 0.5, 11.1), at * CFrame.new(0, 2.8, 0), YELLOW)
		end
		-- a ramp up to the walkway
		local ramp = part("WedgePart", "Ramp", Vector3.new(10, 5, 12), turn * CFrame.new(-17, 2.5, 0) * CFrame.Angles(0, math.rad(90), 0), STEEL, Enum.Material.DiamondPlate)
		ramp.CustomPhysicalProperties = PhysicalProperties.new(1, 1, 0)
	end)
	block("Walkway", Vector3.new(22, 5, 14), CFrame.new(0, 2.5, 0), STEEL, Enum.Material.DiamondPlate)
	for _, sign in { -1, 1 } do
		block("Rail", Vector3.new(22, 0.4, 0.4), CFrame.new(0, 7.8, sign * 6.7), YELLOW, Enum.Material.Metal)
		for _, x in { -10.6, 0, 10.6 } do
			block("Post", Vector3.new(0.4, 2.6, 0.4), CFrame.new(x, 6.3, sign * 6.7), YELLOW, Enum.Material.Metal)
		end
	end
	crate(CFrame.new(0, 5, 0), 3.6)

	-- lamps under beams
	for _, x in { -48, -16, 16, 48 } do
		block("Beam", Vector3.new(1.4, 1.6, WIDTH), CFrame.new(x, HEIGHT - 0.8, 0), STEEL, Enum.Material.Metal)
		for _, z in { -22, 22 } do
			block("LampHood", Vector3.new(5, 0.8, 3), CFrame.new(x, HEIGHT - 2, z), STEEL, Enum.Material.Metal)
			local lamp = block("Lamp", Vector3.new(4.4, 0.2, 2.4), CFrame.new(x, HEIGHT - 2.5, z), Color3.fromRGB(255, 240, 210), Enum.Material.Neon)
			local light = Instance.new("SurfaceLight")
			light.Face = Enum.NormalId.Bottom
			light.Angle = 150
			light.Range = 46
			light.Brightness = 1.3
			light.Color = Color3.fromRGB(255, 236, 204)
			light.Shadows = false
			light.Parent = lamp
		end
	end
	local boothLight = Instance.new("PointLight")
	boothLight.Range, boothLight.Brightness = 26, 1
	boothLight.Parent = glass

	local function start(turn: CFrame, z: number): CFrame
		return base * turn * CFrame.new(-LENGTH / 2 + 9, 3.2, z) * CFrame.Angles(0, math.rad(-90), 0)
	end
	local half = CFrame.Angles(0, math.pi, 0)
	local booth = {}
	for i = 1, 4 do
		booth[i] = base * CFrame.new((i - 2.5) * 8, SILL + 3.2, boothZ + 5)
	end
	return {
		model = model,
		starts = { { start(CFrame.new(), -7), start(CFrame.new(), 7) }, { start(half, -7), start(half, 7) } },
		booth = booth,
		low = origin - Vector3.new(LENGTH / 2 + 4, 6, WIDTH / 2 + 4),
		high = origin + Vector3.new(LENGTH / 2 + 4, HEIGHT + 2, WIDTH / 2 + 18),
	}
end

return ArenaRoom
