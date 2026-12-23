--!nocheck
-- v0.10 Ironhold: the high-security penitentiary and the Central Precinct, in the open country
-- halfway between Syndicate City and Pinehaven. Ironhold Road runs north-south between Old Mill
-- Road and the highway; the jail stands on its west side and the station on its east.
--
-- The penitentiary: an outer wall with wire along its top, a guard tower with a searchlight at
-- each corner, a gatehouse with the sally-port gate, a chain-link fence inside the wall, two cell
-- blocks just inside the front, and the yard behind them (basketball court, benches, a guard
-- post). JailService's markers are here: the yard (JailCell, inmates kept OpenFrom studs back
-- from its front edge, clear of the cell blocks), the loose drain grate at the back of the yard
-- (JailEscape), where an escape comes out behind the back wall (JailOutside), and the release
-- point in front of the gate (JailRelease).
--
-- The Central Precinct: a three-story station with a glass front, a rooftop radio mast, flagpoles
-- out front, a parking lot of cruisers (a Lot, so it gets a car kiosk), the garage behind it and a
-- helipad. Busted players are let out at its door (PoliceRelease).
--
-- Its buildings and yard gear are art/blender/ironhold.py's (the Ironhold bundle); until that's
-- imported each stands as the plain Parts it was first built of. MapBuilder passes in its helpers
-- (`kit`) and its road helpers (`plan`).

local CollectionService = game:GetService("CollectionService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Palette = require(game:GetService("ReplicatedStorage").Shared.Palette)

local Meshes = require(script.Parent.Meshes)

local Justice = {}

local rgb = Color3.fromRGB
local CONCRETE = rgb(168, 164, 156)
local CONCRETE_DARK = rgb(132, 128, 122)
local STEEL = rgb(70, 72, 80)
local WIRE = rgb(150, 154, 160)
local SLIT = rgb(36, 40, 48)
local YARD = rgb(176, 172, 164)
local GRAVEL = rgb(122, 118, 112)
local LAWN = rgb(104, 160, 80)
local COURT = rgb(176, 96, 64)
local LINE = rgb(240, 238, 228)
local NAVY = Palette.PoliceNavy
local WHITE = Palette.PoliceWhite
local GLASS = rgb(70, 104, 140)
local WARM = rgb(255, 236, 200)
local SIDEWALK_TOP = 1.2

-- Ironhold Road: from Old Mill Road (W2) straight down to the highway (HW3), with IR1 where the
-- two gates face each other
local NORTH = Vector3.new(-1650, 0, -420) -- W2
local SOUTH = Vector3.new(-1700, 0, 520) -- HW3
local ALONG = (SOUTH - NORTH).Unit
Justice.CENTER = NORTH + ALONG * 470
-- the road's frame: +Z runs south along the road, +X east (toward downtown)
local FRAME = CFrame.lookAt(Justice.CENTER, Justice.CENTER - ALONG)
-- the jail's and the station's own frames, each with its front (-Z) to the road
local JAIL = FRAME * CFrame.new(-205, 0, 0) * CFrame.Angles(0, math.rad(-90), 0)
local STATION = FRAME * CFrame.new(160, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
-- { x0, z0, x1, z1 }: the woods are kept off this (MapBuilder)
Justice.GROUND = { -2070, -230, -1360, 330 }

local JAIL_W, JAIL_D = 420, 260 -- across the front, and front to back
local WALL_H = 22

function Justice.roads(plan)
	plan.node("IR1", Justice.CENTER.X, Justice.CENTER.Z, "Outskirts")
	plan.link("W2", "IR1", "street", true)
	plan.link("IR1", "HW3", "street", true)
end

function Justice.build(map: Instance, kit)
	local folder = Instance.new("Folder")
	folder.Name = "Ironhold"
	local part = kit.part

	-- A part in a frame: `at` is the middle of its underside.
	local function box(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = frame * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	local function paved(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector2, color: Color3)
		local p = box(parent, frame, name, at + Vector3.new(0, -1, 0), Vector3.new(size.X, 1, size.Y), color, { CastShadow = false })
		p:SetAttribute("Surface", "paved")
		return p
	end
	local function marker(parent: Instance, name: string, cf: CFrame, tag: string)
		local p = part(parent, {
			Name = name,
			Size = Vector3.new(2, 0.2, 2),
			CFrame = cf,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
		CollectionService:AddTag(p, tag)
		return p
	end
	-- (`rear`: the lettering on its +Z side)
	local function sign(parent: Instance, frame: CFrame, at: Vector3, size: Vector2, text: string, back: Color3, color: Color3, rear: boolean?)
		local board = box(parent, frame, "Sign", at, Vector3.new(size.X, size.Y, 0.4), back, { CastShadow = false })
		kit.letterSign(board, if rear then Enum.NormalId.Back else Enum.NormalId.Front, size * 18, text, Enum.Font.GothamBlack, color, 0.3)
		return board
	end
	-- A row of window slits (or panes) along one face, `rows` high.
	local function windows(parent: Instance, frame: CFrame, from: Vector3, step: Vector3, count: number, size: Vector3, color: Color3, rows: number, rowStep: number, material)
		for r = 0, rows - 1 do
			for i = 0, count - 1 do
				box(parent, frame, "Window", from + step * i + Vector3.new(0, r * rowStep, 0), size, color, {
					CastShadow = false,
					CanCollide = false,
					Material = material or Enum.Material.SmoothPlastic,
					Reflectance = if material == Enum.Material.Glass then 0.15 else 0,
				})
			end
		end
	end
	-- A Blender model standing in a frame, lit at night; nil until it's imported. `back`: how far it's
	-- turned round (degrees)
	local function model(parent: Instance, frame: CFrame, asset: string, at: Vector3, turn: number?, look): Model?
		if not kit.buildingTemplate(asset) then
			return nil
		end
		local placed = Meshes.place(parent, asset, frame * CFrame.new(at) * CFrame.Angles(0, math.rad(turn or 0), 0), look)
		if placed then
			kit.nightWindows(placed, true)
		end
		return placed
	end
	-- Letters a model's Face (or FaceA, FaceB).
	local function letter(placed: Model, name: string, text: string, side: Enum.NormalId?)
		local board = placed:FindFirstChild(name) :: BasePart?
		if board then
			kit.letterSign(board, side or Enum.NormalId.Front, Vector2.new(math.max(board.Size.X, board.Size.Z), board.Size.Y) * 24, text, Enum.Font.GothamBlack, WHITE, 0.3)
		end
	end
	-- A tree in a stone-edged bed set in the paving.
	local function treeBed(parent: Instance, frame: CFrame, at: Vector3, scale: number)
		box(parent, frame, "TreeBed", at, Vector3.new(9, 1, 9), CONCRETE_DARK)
		box(parent, frame, "TreeSoil", at + Vector3.new(0, 1, 0), Vector3.new(7.6, 0.25, 7.6), Palette.GrassDark, { CastShadow = false })
		kit.tree(parent, frame:PointToWorldSpace(at + Vector3.new(0, 1.1, 0)), scale)
	end
	local function lamp(parent: Instance, frame: CFrame, at: Vector3, height: number)
		kit.lampPost(parent, frame:PointToWorldSpace(at), height, WARM)
	end

	-----------------------------------------------------------------------------------------------
	-- the penitentiary
	-----------------------------------------------------------------------------------------------
	local jail = Instance.new("Model")
	jail.Name = "IronholdPenitentiary"
	local hw, hd = JAIL_W / 2, JAIL_D / 2
	-- gravel between the wall and the fence; the yard inside it paved (below)
	paved(jail, JAIL, "JailGround", Vector3.new(0, 0.3, 0), Vector2.new(JAIL_W, JAIL_D), GRAVEL).Material = Enum.Material.Slate
	-- the approach from the road and the forecourt before the gate
	-- (all paved, along the whole front)
	paved(jail, JAIL, "Approach", Vector3.new(0, 0.3, -hd - 29.5), Vector2.new(JAIL_W, 56), Palette.Sidewalk):SetAttribute("Curb", true)

	-- the outer wall, with a gap at the gate (the gatehouse closes it); a cap and coiled wire on top
	local gate = 22
	local walls = {
		{ Vector3.new(0, 0, hd), Vector3.new(JAIL_W + 3, 0, 3) },
		{ Vector3.new(-hw, 0, 0), Vector3.new(3, 0, JAIL_D + 3) },
		{ Vector3.new(hw, 0, 0), Vector3.new(3, 0, JAIL_D + 3) },
		{ Vector3.new(-(hw + gate / 2) / 2, 0, -hd), Vector3.new(hw - gate / 2 + 1.5, 0, 3) },
		{ Vector3.new((hw + gate / 2) / 2, 0, -hd), Vector3.new(hw - gate / 2 + 1.5, 0, 3) },
	}
	for _, w in walls do
		local solid = box(jail, JAIL, "JailWall", w[1], Vector3.new(w[2].X, WALL_H, w[2].Z), CONCRETE, { Material = Enum.Material.Concrete })
		if kit.buildingTemplate("JailWall") then
			-- (the plain wall stays behind the modeled one, unseen: nothing gets through a joint)
			Meshes.unseen(solid)
			local outward = if w[2].X > w[2].Z then Vector3.new(0, 0, math.sign(w[1].Z)) else Vector3.new(math.sign(w[1].X), 0, 0)
			local length = math.max(w[2].X, w[2].Z)
			local panels = Instance.new("Model")
			panels.Name = "JailWallRun"
			Meshes.run(panels, "JailWall", JAIL * CFrame.lookAt(w[1], w[1] + outward), length, 30)
			for _, d in panels:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide = false
				end
			end
			panels.Parent = jail
			continue
		end
		box(jail, JAIL, "WallCap", w[1] + Vector3.new(0, WALL_H, 0), Vector3.new(w[2].X + 1, 0.8, w[2].Z + 1), CONCRETE_DARK)
		local long = w[2].X > w[2].Z
		local wire = box(jail, JAIL, "Wire", w[1] + Vector3.new(0, WALL_H + 0.8, 0), Vector3.new(if long then w[2].X else 1.6, 1.6, if long then 1.6 else w[2].Z), WIRE, {
			Material = Enum.Material.DiamondPlate,
			CanCollide = false,
			CastShadow = false,
		})
		wire.Transparency = 0.15
		-- pilasters every 30 studs along the outside
		local length = math.max(w[2].X, w[2].Z)
		for s = -length / 2 + 15, length / 2 - 15, 30 do
			local along = if long then Vector3.new(s, 0, 0) else Vector3.new(0, 0, s)
			local out = if long then Vector3.new(0, 0, if w[1].Z > 0 then 2 else -2) else Vector3.new(if w[1].X > 0 then 2 else -2, 0, 0)
			box(jail, JAIL, "Pilaster", w[1] + along + out, Vector3.new(if long then 2.4 else 1.4, WALL_H - 0.5, if long then 1.4 else 2.4), CONCRETE_DARK, { CanCollide = false })
		end
	end

	-- the inner fence, 14 studs in from the wall: posts and chain-link panels with wire on top
	local fin = 14
	local fw, fd = hw - fin, hd - fin
	for _, f in {
		{ Vector3.new(0, 0, fd), Vector3.new(fw * 2, 0, 0) },
		{ Vector3.new(-fw, 0, 0), Vector3.new(0, 0, fd * 2) },
		{ Vector3.new(fw, 0, 0), Vector3.new(0, 0, fd * 2) },
	} do
		local length = f[2].Magnitude
		local long = f[2].X > 0
		local panel = box(jail, JAIL, "Fence", f[1], Vector3.new(if long then length else 0.3, 12, if long then 0.3 else length), WIRE, {
			Material = Enum.Material.DiamondPlate,
			Transparency = 0.55,
			CastShadow = false,
		})
		panel:SetAttribute("Cuttable", true)
		for s = -length / 2, length / 2, 12 do
			local along = if long then Vector3.new(s, 0, 0) else Vector3.new(0, 0, s)
			box(jail, JAIL, "FencePost", f[1] + along, Vector3.new(0.6, 13, 0.6), STEEL, { CanCollide = false })
		end
		box(jail, JAIL, "FenceWire", f[1] + Vector3.new(0, 13, 0), Vector3.new(if long then length else 1.4, 1.4, if long then 1.4 else length), WIRE, {
			Material = Enum.Material.DiamondPlate,
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- a guard tower at each corner, its cab glazed all round, a searchlight on the roof
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local at = Vector3.new(c[1] * (hw - 2), 0, c[2] * (hd - 2))
		-- (its door faces the yard)
		local tower = model(jail, JAIL, "GuardTower", at, if c[2] < 0 then 0 else 180)
		if not tower then
		box(jail, JAIL, "TowerShaft", at, Vector3.new(10, 34, 10), CONCRETE, { Material = Enum.Material.Concrete })
		box(jail, JAIL, "TowerDeck", at + Vector3.new(0, 34, 0), Vector3.new(16, 1, 16), CONCRETE_DARK)
		for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local o = Vector3.new(side[1] * 7.6, 35, side[2] * 7.6)
			box(jail, JAIL, "TowerRail", at + o, Vector3.new(if side[1] == 0 then 16 else 0.4, 3, if side[1] == 0 then 0.4 else 16), STEEL, { CanCollide = false })
		end
		box(jail, JAIL, "TowerCab", at + Vector3.new(0, 35, 0), Vector3.new(11, 1.5, 11), NAVY)
		box(jail, JAIL, "TowerGlass", at + Vector3.new(0, 36.5, 0), Vector3.new(10.6, 4.5, 10.6), GLASS, {
			Material = Enum.Material.Glass,
			Transparency = 0.35,
			Reflectance = 0.2,
			CastShadow = false,
		})
		for _, k in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
			box(jail, JAIL, "TowerPost", at + Vector3.new(k[1] * 5.2, 36.5, k[2] * 5.2), Vector3.new(0.6, 4.5, 0.6), NAVY, { CanCollide = false })
		end
		box(jail, JAIL, "TowerRoof", at + Vector3.new(0, 41, 0), Vector3.new(14, 1.2, 14), NAVY)
		box(jail, JAIL, "TowerRoofCap", at + Vector3.new(0, 42.2, 0), Vector3.new(8, 0.8, 8), NAVY)
		end
		-- (on the roof, or on the rail of the modeled one)
		local head = box(jail, JAIL, "Searchlight", at + (if tower then Vector3.new(-c[1] * 7.7, 35.95, -c[2] * 7.7) else Vector3.new(0, 43, 0)), Vector3.new(2.2, 2, 2.6), STEEL, { CanCollide = false })
		-- aimed down into the yard
		local inward = JAIL:VectorToWorldSpace(Vector3.new(-c[1], 0, -c[2]).Unit)
		head.CFrame = CFrame.lookAt(head.Position, head.Position + inward * 60 + Vector3.new(0, -40, 0))
		local lens = part(jail, {
			Name = "SearchlightLens",
			Size = Vector3.new(1.8, 1.6, 0.2),
			CFrame = head.CFrame * CFrame.new(0, 0, -1.35),
			Color = WARM,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		})
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Range, light.Angle, light.Brightness, light.Color = 60, 35, 3, WARM
		light.Shadows = true
		light.Parent = lens
	end

	-- the gatehouse: a squat block across the gap, the steel gate in its middle, the name above
	local gz = -hd
	local gatehouse = model(jail, JAIL, "Gatehouse", Vector3.new(0, 0, gz))
	if gatehouse then
		letter(gatehouse, "Face", "IRONHOLD PENITENTIARY")
	else
	box(jail, JAIL, "Gatehouse", Vector3.new(-23, 0, gz), Vector3.new(24, 26, 16), CONCRETE_DARK, { Material = Enum.Material.Concrete })
	box(jail, JAIL, "Gatehouse", Vector3.new(23, 0, gz), Vector3.new(24, 26, 16), CONCRETE_DARK, { Material = Enum.Material.Concrete })
	box(jail, JAIL, "GateLintel", Vector3.new(0, 18, gz), Vector3.new(gate + 2, 8, 16), CONCRETE_DARK, { Material = Enum.Material.Concrete })
	box(jail, JAIL, "Gatehouse Roof", Vector3.new(0, 26, gz), Vector3.new(72, 1.2, 18), NAVY)
	box(jail, JAIL, "Gate", Vector3.new(0, 0, gz + 2), Vector3.new(gate, 18, 1.2), STEEL, { Material = Enum.Material.DiamondPlate })
	sign(jail, JAIL, Vector3.new(0, 19.2, gz - 8.3), Vector2.new(46, 4.4), "IRONHOLD PENITENTIARY", NAVY, WHITE)
	windows(jail, JAIL, Vector3.new(-30, 14, gz - 8.1), Vector3.new(7, 0, 0), 2, Vector3.new(3.4, 4, 0.3), SLIT, 1, 0)
	windows(jail, JAIL, Vector3.new(23.5, 14, gz - 8.1), Vector3.new(7, 0, 0), 2, Vector3.new(3.4, 4, 0.3), SLIT, 1, 0)
	end
	-- the barrier arm and guard booth out front
	if not model(jail, JAIL, "GuardBooth", Vector3.new(20, 0.25, gz - 26)) then
	box(jail, JAIL, "Booth", Vector3.new(18, 0.3, gz - 26), Vector3.new(7, 9, 7), WHITE)
	box(jail, JAIL, "BoothRoof", Vector3.new(18, 9.3, gz - 26), Vector3.new(9, 0.8, 9), NAVY)
	windows(jail, JAIL, Vector3.new(14.4, 4.3, gz - 26), Vector3.new(0, 0, 0), 1, Vector3.new(0.3, 3, 5), GLASS, 1, 0, Enum.Material.Glass)
	box(jail, JAIL, "BarrierPost", Vector3.new(13, 0.3, gz - 26), Vector3.new(1.4, 4, 1.4), STEEL)
	local arm = box(jail, JAIL, "BarrierArm", Vector3.new(-1, 3.6, gz - 26), Vector3.new(26, 0.6, 0.6), rgb(220, 60, 50), { CanCollide = false })
	for i = -5, 5, 2 do
		box(jail, JAIL, "BarrierStripe", Vector3.new(-1 + i * 2.2, 3.55, gz - 26), Vector3.new(1.4, 0.7, 0.7), WHITE, { CanCollide = false })
	end
	arm:SetAttribute("Note", "the arm stays up; the gate is shut")
	end

	-- where bail's posted (BailService): the booth's window, on the side people walk up to
	local desk = kit.counter(jail, "Bail window", Config.Tags.BailDesk, JAIL * Vector3.new(20, 0.45, gz - 36), "Post bail", rgb(255, 204, 51))
	desk.Name = "BailWindow"
	sign(jail, JAIL, Vector3.new(20, 9.6, gz - 31.4), Vector2.new(6.4, 1.8), "BAIL", NAVY, rgb(255, 204, 51))

	-- two cell blocks just inside the front, either side of the walk in from the gate
	for _, sx in { -1, 1 } do
		local cx = sx * 98
		local at = Vector3.new(cx, 0.3, -fd + 26)
		local block = model(jail, JAIL, "CellBlock", at)
		if block then
			for _, name in { "FaceA", "FaceB" } do
				letter(block, name, if sx < 0 then "BLOCK A" else "BLOCK B", Enum.NormalId.Back)
			end
			continue
		end
		box(jail, JAIL, "CellBlock", at, Vector3.new(150, 28, 36), CONCRETE, { Material = Enum.Material.Concrete })
		box(jail, JAIL, "CellBlockBand", at + Vector3.new(0, 9.5, 0), Vector3.new(150.6, 1.2, 36.6), CONCRETE_DARK)
		box(jail, JAIL, "CellBlockBand", at + Vector3.new(0, 19, 0), Vector3.new(150.6, 1.2, 36.6), CONCRETE_DARK)
		box(jail, JAIL, "CellBlockRoof", at + Vector3.new(0, 28, 0), Vector3.new(152, 1, 38), CONCRETE_DARK)
		for _, face in { -1, 1 } do
			windows(jail, JAIL, at + Vector3.new(-69, 4, face * 18.1), Vector3.new(6, 0, 0), 24, Vector3.new(1.2, 4, 0.3), SLIT, 3, 9.5)
		end
		-- rooftop air handlers
		for i = -1, 1 do
			box(jail, JAIL, "RoofUnit", at + Vector3.new(i * 42, 29, 4), Vector3.new(12, 4, 9), rgb(190, 190, 186))
			box(jail, JAIL, "RoofFan", at + Vector3.new(i * 42, 33, 4), Vector3.new(6, 0.6, 6), STEEL, { CanCollide = false })
		end
		-- the yard door
		box(jail, JAIL, "YardDoor", at + Vector3.new(sx * -40, 0, 18.1), Vector3.new(6, 9, 0.4), STEEL, { CanCollide = false })
		sign(jail, JAIL, at + Vector3.new(sx * -40, 10, 18.4), Vector2.new(14, 2.2), if sx < 0 then "BLOCK A" else "BLOCK B", NAVY, WHITE, true)
	end
	-- the walk between them, from the gate; the yard's own fence runs across behind the blocks
	paved(jail, JAIL, "Walk", Vector3.new(0, 0.32, -fd + 26), Vector2.new(46, 40), Palette.Sidewalk)
	local yardZ = -fd + 46
	local yardFence = box(jail, JAIL, "Fence", Vector3.new(0, 0.3, yardZ), Vector3.new(fw * 2, 12, 0.3), WIRE, {
		Material = Enum.Material.DiamondPlate,
		Transparency = 0.55,
		CastShadow = false,
	})
	yardFence:SetAttribute("Cuttable", true)
	for x = -fw, fw, 12 do
		box(jail, JAIL, "FencePost", Vector3.new(x, 0.3, yardZ), Vector3.new(0.6, 13, 0.6), STEEL, { CanCollide = false })
	end

	-- the yard: a basketball court, weight benches, picnic tables and a guard post in the middle
	local yardFrom, yardTo = yardZ, fd
	paved(jail, JAIL, "Yard", Vector3.new(0, 0.32, (yardFrom + yardTo) / 2), Vector2.new(fw * 2, yardTo - yardFrom), YARD)
	paved(jail, JAIL, "YardGrass", Vector3.new(110, 0.33, (yardFrom + yardTo) / 2 + 30), Vector2.new(140, 80), LAWN)
	local court = Vector3.new(-110, 0.34, (yardFrom + yardTo) / 2)
	paved(jail, JAIL, "Court", court + Vector3.new(0, 0.08, 0), Vector2.new(92, 58), COURT)
	local function line(at: Vector3, size: Vector2, turn: number?)
		local l = box(jail, JAIL, "CourtLine", court + at + Vector3.new(0, 0.09, 0), Vector3.new(size.X, 0.06, size.Y), LINE, { CanCollide = false, CastShadow = false })
		if turn then
			l.CFrame *= CFrame.Angles(0, turn, 0)
		end
	end
	for _, sz in { -1, 1 } do
		line(Vector3.new(0, 0, sz * 25), Vector2.new(84.6, 0.6))
	end
	for _, x in { -42, 0, 42 } do
		line(Vector3.new(x, 0, 0), Vector2.new(0.6, 49.4))
	end
	-- a ring of short bars: the middle circle, the free-throw circles and the three-point arcs
	local function arc(center: Vector3, radius: number, from: number, to: number, count: number)
		for i = 0, count - 1 do
			local a = math.rad(from + (i + 0.5) * (to - from) / count)
			local long = 2 * radius * math.sin(math.rad((to - from) / count) / 2)
			line(center + Vector3.new(math.cos(a), 0, math.sin(a)) * radius, Vector2.new(0.5, long), -a)
		end
	end
	arc(Vector3.zero, 6, 0, 90 * 4, 20)
	local RIM = 39.1 -- (from the middle of the court to the middle of a rim)
	for _, sx in { -1, 1 } do
		-- the key and its circle
		for _, sz in { -1, 1 } do
			line(Vector3.new(sx * 34, 0, sz * 8), Vector2.new(15.4, 0.5))
		end
		line(Vector3.new(sx * 26.3, 0, 0), Vector2.new(0.5, 15.5))
		arc(Vector3.new(sx * 26, 0, 0), 5.6, if sx > 0 then 93 else -87, if sx > 0 then 267 else 87, 12)
		-- (as far as YardRules calls three)
		local reach = Config.Yard.ThreeFrom
		arc(Vector3.new(sx * RIM, 0, 0), reach, if sx > 0 then 97 else -83, if sx > 0 then 263 else 83, 26)

		local at = court + Vector3.new(sx * 44, 0.08, 0)
		if not model(jail, JAIL, "YardHoop", at, sx * 90) then
			box(jail, JAIL, "HoopPole", at, Vector3.new(0.6, 11, 0.6), STEEL)
			box(jail, JAIL, "Backboard", at + Vector3.new(-sx * 2.95, 9.7, 0), Vector3.new(0.3, 4.3, 7.2), WHITE)
			box(jail, JAIL, "HoopArm", at + Vector3.new(-sx * 1.4, 11, 0), Vector3.new(2.8, 0.5, 0.5), STEEL, { CanCollide = false })
			for i = 0, 11 do
				local a = math.rad(i * 30)
				local bar = box(jail, JAIL, "Rim", at + Vector3.new(-sx * 4.9 + math.cos(a) * 1.5, 10.4, math.sin(a) * 1.5), Vector3.new(0.2, 0.2, 0.82), rgb(230, 100, 40), { CanCollide = false })
				bar.CFrame *= CFrame.Angles(0, -a, 0)
			end
		end
		marker(jail, "YardRim", JAIL * CFrame.new(at + Vector3.new(-sx * 4.9, 10.5, 0)), Config.Tags.YardRim)
		marker(jail, "YardBallHome", JAIL * CFrame.new(court + Vector3.new(sx * 12, 1, 0)), Config.Tags.YardBall)
	end
	for _, d in jail:GetDescendants() do
		-- the ball drops through the ring and the net; only the board and the pole stop it
		if d:IsA("BasePart") and d.Parent.Name == "YardHoop" and (d.Name == "Net" or d.Name == "Paint") then
			d.CanCollide = false
		end
	end
	-- the scoreboard, looking over the court from the back (YardService writes on it)
	local boardAt = court + Vector3.new(0, 0, 34)
	local scores = model(jail, JAIL, "YardScoreboard", boardAt)
	if scores then
		(scores:FindFirstChild("Face") :: BasePart).Transparency = 1
	else
		for _, sx in { -1, 1 } do
			box(jail, JAIL, "ScorePost", boardAt + Vector3.new(sx * 6, 0, 0), Vector3.new(0.8, 14, 0.8), STEEL)
		end
		box(jail, JAIL, "ScoreFrame", boardAt + Vector3.new(0, 6.6, 0), Vector3.new(15, 7, 1.4), NAVY)
	end
	local screen = box(jail, JAIL, "ScoreScreen", boardAt + Vector3.new(0, 7.2, -0.85), Vector3.new(13.6, 5.7, 0.1), rgb(22, 26, 36), { CanCollide = false, CastShadow = false })
	CollectionService:AddTag(screen, Config.Tags.YardBoard)

	-- the gym: benches, bars and heavy bags on a rubber mat. Each is a model of its own with a marker
	-- YardService works from (Kind) and, for the bench and the bag, the part that Moves
	local gymZ = yardFrom + 25
	paved(jail, JAIL, "GymMat", Vector3.new(40, 0.42, gymZ), Vector2.new(168, 26), rgb(74, 78, 88))
	local function station(kind: string, at: Vector3, turn: number, assets: { string }, plain: (Model, CFrame) -> Model?)
		local set = Instance.new("Model")
		set.Name = "Yard_" .. kind
		local frame = JAIL * CFrame.new(at) * CFrame.Angles(0, math.rad(turn), 0)
		local spot = marker(set, "Spot", frame, Config.Tags.YardSpot)
		spot:SetAttribute("Kind", kind)
		local moving: Model?
		if kit.buildingTemplate(assets[1]) then
			Meshes.place(set, assets[1], frame)
			if assets[2] then
				moving = Meshes.place(set, assets[2], frame * (if kind == "bench" then CFrame.new(0, 5.15, 2.2) else CFrame.new(0, 11, -3.4)))
			end
		else
			moving = plain(set, frame)
		end
		if moving then
			moving.Name = "Moving"
			for _, d in moving:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide = false
				end
			end
		end
		set.Parent = jail
	end
	-- a plain stand-in for a part that moves, about `pivot`
	local function loose(set: Model, pivot: CFrame): Model
		local m = Instance.new("Model")
		m.Name = "Moving"
		m.WorldPivot = pivot
		m.Parent = set
		return m
	end
	for i = 0, 2 do
		station("bench", Vector3.new(62 + i * 22, 0.42, gymZ), 0, { "YardBench", "YardBarbell" }, function(set, frame)
			box(set, frame, "WeightBench", Vector3.new(0, 0, 0), Vector3.new(2, 2.2, 7), STEEL)
			for _, sx in { -1, 1 } do
				box(set, frame, "WeightRack", Vector3.new(sx * 2.2, 0, 2.6), Vector3.new(0.5, 5, 0.5), STEEL)
			end
			local bar = loose(set, frame * CFrame.new(0, 5.15, 2.2))
			box(bar, frame, "Barbell", Vector3.new(0, 5, 2.2), Vector3.new(8, 0.3, 0.3), rgb(150, 154, 160))
			for _, sx in { -1, 1 } do
				box(bar, frame, "Plate", Vector3.new(sx * 3.4, 4.05, 2.2), Vector3.new(0.8, 2.2, 2.2), rgb(40, 40, 44))
			end
			return bar
		end)
	end
	for i = 0, 1 do
		station("bars", Vector3.new(14 + i * 24, 0.42, gymZ), 0, { "YardBars" }, function(set, frame)
			for _, x in { -9, -3, 3, 9 } do
				box(set, frame, "BarPost", Vector3.new(x, 0, 0), Vector3.new(0.6, 9.4, 0.6), STEEL)
			end
			box(set, frame, "PullBar", Vector3.new(0, 8.85, 0), Vector3.new(18, 0.3, 0.3), rgb(150, 154, 160), { CanCollide = false })
			return nil
		end)
	end
	for i = 0, 1 do
		station("bag", Vector3.new(-32 + i * 18, 0.42, gymZ + 5), 0, { "YardBagStand", "YardBag" }, function(set, frame)
			box(set, frame, "BagPost", Vector3.new(0, 0, 0), Vector3.new(0.8, 11.6, 0.8), STEEL)
			box(set, frame, "BagArm", Vector3.new(0, 11, -1.7), Vector3.new(0.7, 0.7, 4.4), STEEL)
			local bag = loose(set, frame * CFrame.new(0, 11, -3.4))
			box(bag, frame, "Chain", Vector3.new(0, 8.6, -3.4), Vector3.new(0.2, 2.4, 0.2), WIRE)
			box(bag, frame, "Bag", Vector3.new(0, 2.6, -3.4), Vector3.new(2.3, 6, 2.3), rgb(170, 58, 50))
			return bag
		end)
	end

	for i = 0, 3 do
		local at = Vector3.new(50 + (i % 2) * 40, 0.33, yardFrom + 74 + math.floor(i / 2) * 24)
		if not model(jail, JAIL, "YardTable", at) then
			box(jail, JAIL, "PicnicTable", at + Vector3.new(0, 2.4, 0), Vector3.new(8, 0.5, 3.6), CONCRETE_DARK)
			box(jail, JAIL, "PicnicLeg", at, Vector3.new(1.4, 2.4, 1.4), CONCRETE_DARK)
			for _, s in { -1, 1 } do
				box(jail, JAIL, "PicnicBench", at + Vector3.new(0, 1.4, s * 3.4), Vector3.new(8, 0.4, 1.4), CONCRETE_DARK)
			end
		end
	end
	local post = Vector3.new(0, 0.3, (yardFrom + yardTo) / 2 + 20)
	if not model(jail, JAIL, "GuardPost", post) then
		box(jail, JAIL, "GuardPost", post, Vector3.new(10, 3, 10), CONCRETE_DARK)
		box(jail, JAIL, "GuardPostGlass", post + Vector3.new(0, 3, 0), Vector3.new(9, 4, 9), GLASS, {
			Material = Enum.Material.Glass,
			Transparency = 0.35,
			CastShadow = false,
		})
		box(jail, JAIL, "GuardPostRoof", post + Vector3.new(0, 7, 0), Vector3.new(12, 0.8, 12), NAVY)
	end
	-- yard lights on tall poles
	for _, at in { Vector3.new(-160, 0, yardFrom + 10), Vector3.new(160, 0, yardFrom + 10), Vector3.new(-160, 0, fd - 10), Vector3.new(160, 0, fd - 10) } do
		lamp(jail, JAIL, at + Vector3.new(0, 0.3, 0), 20)
	end

	-- JailService's markers
	local cellSize = Vector3.new(fw * 2 - 2, 30, fd * 2 - 2)
	local cell = part(jail, {
		Name = "JailCell",
		Size = cellSize,
		CFrame = JAIL * CFrame.new(0, SIDEWALK_TOP + 15, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	-- inmates are let into the yard, behind the cell blocks and the walk's fence
	cell:SetAttribute("OpenFrom", yardZ - (-cellSize.Z / 2) + 4)
	CollectionService:AddTag(cell, Config.Tags.JailCell)
	local drain = box(jail, JAIL, "JailDrain", Vector3.new(-150, 0.3, fd - 4), Vector3.new(5, 0.3, 4), rgb(52, 52, 56), { Material = Enum.Material.DiamondPlate })
	CollectionService:AddTag(drain, Config.Tags.JailEscape)
	local out = Vector3.new(-150, SIDEWALK_TOP - 1, hd + 8)
	marker(jail, "JailOutside", JAIL * CFrame.lookAt(out, out + Vector3.new(0, 0, 1)), Config.Tags.JailOutside)
	local release = Vector3.new(-14, SIDEWALK_TOP - 1, -hd - 18)
	marker(jail, "JailRelease", JAIL * CFrame.lookAt(release, release + Vector3.new(0, 0, -1)), Config.Tags.JailRelease)
	jail.Parent = folder

	-----------------------------------------------------------------------------------------------
	-- the Central Precinct
	-----------------------------------------------------------------------------------------------
	local station = Instance.new("Model")
	station.Name = "CentralPrecinct"
	-- paving round the building and the garage, the forecourt, and lawn elsewhere
	-- (the whole block's paved, road to back fence, with a curb round it; the lot and lanes lie on it)
	paved(station, STATION, "Plaza", Vector3.new(0, 0.26, -18.75), Vector2.new(330, 249.5), Palette.Sidewalk):SetAttribute("Curb", true)
	paved(station, STATION, "BackLane", Vector3.new(-13, 0.38, 42), Vector2.new(276, 28), Palette.Asphalt)
	-- the station: three stories, white with a navy band, the front all glass between piers
	local front = -100
	local body = Vector3.new(-75, 0.26, front + 32)
	local door = body + Vector3.new(0, 0, -32)
	local precinct = model(station, STATION, "Precinct", body)
	if precinct then
		letter(precinct, "Face", "CENTRAL PRECINCT")
		box(station, STATION, "MastBeacon", body + Vector3.new(-48, 74.3, 14), Vector3.new(1.4, 1.2, 1.4), rgb(255, 60, 50), {
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		})
	else
	box(station, STATION, "Station", body, Vector3.new(140, 36, 64), WHITE)
	box(station, STATION, "StationBand", body + Vector3.new(0, 30, 0), Vector3.new(140.8, 4, 64.8), NAVY)
	box(station, STATION, "StationBase", body, Vector3.new(141, 2, 65), CONCRETE_DARK)
	box(station, STATION, "StationRoof", body + Vector3.new(0, 36, 0), Vector3.new(139, 0.6, 63), rgb(196, 198, 202))
	for _, e in { { Vector3.new(0, 0, -32), Vector3.new(141, 1.6, 1) }, { Vector3.new(0, 0, 32), Vector3.new(141, 1.6, 1) }, { Vector3.new(-70, 0, 0), Vector3.new(1, 1.6, 65) }, { Vector3.new(70, 0, 0), Vector3.new(1, 1.6, 65) } } do
		box(station, STATION, "StationParapet", body + e[1] + Vector3.new(0, 36, 0), e[2], NAVY)
	end
	for floor = 0, 2 do
		box(station, STATION, "Glass", body + Vector3.new(0, 3 + floor * 9.5, -32.1), Vector3.new(132, 7.4, 0.3), GLASS, {
			Material = Enum.Material.Glass,
			Reflectance = 0.2,
			CanCollide = false,
			CastShadow = false,
		})
		for _, face in { -1, 1 } do
			windows(station, STATION, body + Vector3.new(face * 70.1, 3 + floor * 9.5, -24), Vector3.new(0, 0, 8), 7, Vector3.new(0.3, 6, 5), GLASS, 1, 0, Enum.Material.Glass)
		end
	end
	for i = -6, 6 do
		box(station, STATION, "Pier", body + Vector3.new(i * 11, 1, -32.6), Vector3.new(1.6, 29, 1.2), WHITE, { CanCollide = false })
	end
	-- the entrance: a canopy on two columns, steps, and the name over the door
	box(station, STATION, "Canopy", door + Vector3.new(0, 11, -8), Vector3.new(36, 1.4, 16), NAVY)
	for _, sx in { -1, 1 } do
		box(station, STATION, "Column", door + Vector3.new(sx * 16, 0, -14), Vector3.new(1.6, 11, 1.6), WHITE)
	end
	box(station, STATION, "Doors", door + Vector3.new(0, 0, -0.4), Vector3.new(12, 8, 0.4), rgb(40, 52, 70), { CanCollide = false, Material = Enum.Material.Glass })
	sign(station, STATION, door + Vector3.new(0, 12.6, -16.4), Vector2.new(30, 3), "CENTRAL PRECINCT", NAVY, WHITE)
	sign(station, STATION, body + Vector3.new(0, 30.4, -32.9), Vector2.new(60, 3.4), "SYNDICATE CITY POLICE", NAVY, WHITE)
	-- the roof: a radio mast, aerials and plant
	box(station, STATION, "RoofPlant", body + Vector3.new(30, 37.4, 10), Vector3.new(24, 6, 18), rgb(196, 196, 192))
	box(station, STATION, "Mast", body + Vector3.new(-50, 37.4, 18), Vector3.new(1.2, 40, 1.2), rgb(200, 60, 50))
	for h = 8, 36, 7 do
		box(station, STATION, "MastBand", body + Vector3.new(-50, 37.4 + h, 18), Vector3.new(1.4, 2.4, 1.4), WHITE, { CanCollide = false })
	end
	local beacon = box(station, STATION, "MastBeacon", body + Vector3.new(-50, 77.4, 18), Vector3.new(1.6, 1.2, 1.6), rgb(255, 60, 50), {
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
	})
	beacon:SetAttribute("Note", "aircraft warning light")
	for i = 0, 2 do
		box(station, STATION, "Dish", body + Vector3.new(-30 + i * 9, 37.4, 22), Vector3.new(3, 3, 0.6), WHITE, { CanCollide = false })
	end
	end

	-- flagpoles and a planter in the forecourt
	for i = -1, 1 do
		local at = door + Vector3.new(i * 10, 0, -34)
		box(station, STATION, "Flagpole", at, Vector3.new(0.5, 26, 0.5), rgb(220, 222, 226))
		box(station, STATION, "Flag", at + Vector3.new(3.2, 21, 0), Vector3.new(6, 3.6, 0.15), if i == 0 then NAVY else rgb(60, 110, 70), { CanCollide = false, CastShadow = false })
	end
	box(station, STATION, "Planter", door + Vector3.new(0, 0, -34), Vector3.new(36, 1.6, 6), CONCRETE_DARK)
	box(station, STATION, "PlanterSoil", door + Vector3.new(0, 1.6, -34), Vector3.new(35, 0.4, 5), Palette.GrassDark, { CastShadow = false })
	marker(station, "PoliceRelease", STATION * CFrame.lookAt(door + Vector3.new(14, SIDEWALK_TOP - 1.3, -22), door + Vector3.new(14, SIDEWALK_TOP - 1.3, -40)), Config.Tags.PoliceRelease)

	-- the garage behind: three bays for the cruisers
	local garage = body + Vector3.new(0, 0, 60)
	local bays = model(station, STATION, "PrecinctGarage", garage, 180)
	if not bays then
	box(station, STATION, "Garage", garage, Vector3.new(120, 16, 30), CONCRETE)
	box(station, STATION, "GarageRoof", garage + Vector3.new(0, 16, 0), Vector3.new(122, 1, 32), NAVY)
	-- (the doors open onto the back lane)
	for i = -1, 1 do
		box(station, STATION, "GarageDoor", garage + Vector3.new(i * 34, 0, 15.2), Vector3.new(20, 12, 0.4), rgb(206, 208, 212), { CanCollide = false })
		for k = 1, 5 do
			box(station, STATION, "DoorRib", garage + Vector3.new(i * 34, k * 2.1, 15.5), Vector3.new(20, 0.2, 0.2), rgb(170, 172, 176), { CanCollide = false })
		end
	end

	end

	-- the cruisers' lot, beside the station (a Lot: it gets a car kiosk)
	local lotAt = Vector3.new(80, 0.38, -38)
	local lot = paved(station, STATION, "Lot", lotAt, Vector2.new(140, 120), Palette.Asphalt)
	lot.Name = "Lot"
	for i = -5, 5 do
		box(station, STATION, "BayLine", lotAt + Vector3.new(i * 12, 0.02, -44), Vector3.new(0.5, 0.05, 20), LINE, { CanCollide = false, CastShadow = false })
		box(station, STATION, "BayLine", lotAt + Vector3.new(i * 12, 0.02, 44), Vector3.new(0.5, 0.05, 20), LINE, { CanCollide = false, CastShadow = false })
	end
	for i, bay in { -4, -2, 1, 3 } do
		kit.displayCar(station, STATION * CFrame.new(lotAt + Vector3.new(bay * 12 + 6, 0, 44)) * CFrame.Angles(0, math.rad(180), 0), WHITE, "Police")
		if i == 2 then
			kit.displayCar(station, STATION * CFrame.new(lotAt + Vector3.new(bay * 12 - 18, 0, -44)), WHITE, "Police")
		end
	end
	-- the drive out to the road
	-- (from the lot's edge, 98 out, to just under the road's own edge, 160 less half a street)
	paved(station, STATION, "Drive", Vector3.new(80, 0.38, -(98 + 143) / 2), Vector2.new(30, 143 - 98), Palette.Asphalt)

	-- and on from the lot to the back lane, and the lane's end
	paved(station, STATION, "Drive", Vector3.new(80, 0.38, 25), Vector2.new(30, 6), Palette.Asphalt)
	-- the way over the drive, striped
	for i = -4, 4 do
		box(station, STATION, "Crossing", Vector3.new(80 + i * 3.2, 0.39, -118), Vector3.new(1.8, 0.05, 9), LINE, { CanCollide = false, CastShadow = false })
	end
	-- the name by the road, and trees in beds along the front and down the sides
	local name = model(station, STATION, "PrecinctSign", Vector3.new(124, 0.26, -124))
	if name then
		letter(name, "Face", "SYNDICATE CITY POLICE")
	end
	kit.withRng(4471, function()
		for _, at in { { -152, -126 }, { -118, -126 }, { -40, -126 }, { 24, -126 }, { 48, -126 }, { 157, -84 }, { 157, -38 }, { 157, 8 }, { -156, -80 }, { -156, -36 }, { -156, 8 }, { -110, 84 }, { -66, 84 }, { -22, 84 }, { 22, 84 } } do
			treeBed(station, STATION, Vector3.new(at[1], 0.26, at[2]), 0.85)
		end
	end)

	-- the helipad, behind the lot
	local pad = Vector3.new(85, 0.26, 82)
	box(station, STATION, "HelipadBase", pad, Vector3.new(50, 0.6, 50), CONCRETE_DARK, { CastShadow = false })
	local disc = part(station, {
		Name = "Helipad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 42, 42),
		CFrame = STATION * CFrame.new(pad + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = rgb(58, 62, 70),
		CastShadow = false,
	})
	disc:SetAttribute("Surface", "paved")
	local ring = part(station, {
		Name = "HelipadRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.18, 36, 36),
		CFrame = disc.CFrame * CFrame.new(0.02, 0, 0),
		Color = rgb(236, 196, 70),
		CanCollide = false,
		CastShadow = false,
	})
	part(station, {
		Name = "HelipadInner",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 33, 33),
		CFrame = ring.CFrame * CFrame.new(0.02, 0, 0),
		Color = rgb(58, 62, 70),
		CanCollide = false,
		CastShadow = false,
	})
	for _, h in {
		{ Vector3.new(-5, 0, 0), Vector3.new(2, 0.05, 14) },
		{ Vector3.new(5, 0, 0), Vector3.new(2, 0.05, 14) },
		{ Vector3.new(0, 0, 0), Vector3.new(8, 0.05, 2) },
	} do
		box(station, STATION, "HelipadH", pad + Vector3.new(0, 0.84, 0) + h[1], h[2], LINE, { CanCollide = false, CastShadow = false })
	end
	for a = 0, 330, 30 do
		local r = math.rad(a)
		box(station, STATION, "PadLight", pad + Vector3.new(math.cos(r) * 22, 0.6, math.sin(r) * 22), Vector3.new(0.8, 0.5, 0.8), rgb(120, 220, 120), {
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		})
	end
	box(station, STATION, "Windsock", pad + Vector3.new(26, 0.6, 26), Vector3.new(0.4, 12, 0.4), STEEL)
	box(station, STATION, "WindsockSock", pad + Vector3.new(28, 11, 26), Vector3.new(4, 1.4, 1.4), rgb(240, 120, 40), { CanCollide = false })

	-- lamps round the precinct and along the jail's front
	for _, at in { Vector3.new(-150, 0.3, front - 8), Vector3.new(0, 0.3, front - 8), Vector3.new(150, 0.3, front - 8), Vector3.new(150, 0.3, 66), Vector3.new(-150, 0.3, 66), Vector3.new(0, 0.3, 90) } do
		lamp(station, STATION, at, 16)
	end
	for _, x in { -150, -60, 60, 150 } do
		lamp(jail, JAIL, Vector3.new(x, 0.3, -hd - 10), 16)
	end
	station.Parent = folder

	-- a few trees round the outside of both
	kit.withRng(9131, function()
		for _, x in { -190, -136, -82, 82, 136, 190 } do
			treeBed(folder, JAIL, Vector3.new(x, 0.3, -hd - 38), 0.95)
		end
		for i = 0, 5 do
			kit.tree(folder, STATION:PointToWorldSpace(Vector3.new(-160 + i * 64, 0, 130)), 1)
		end
	end)
	folder.Parent = map
	return folder
end

return Justice
