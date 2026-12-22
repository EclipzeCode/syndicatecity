--!nocheck
-- v0.10 Finishes the walk-in rooms: a hall (JouleJunction's `hall`) is a floor, walls, glass and a
-- ceiling, and this dresses it. Skirting, paneled walls with a rail, pilasters with sconces, crown
-- molding, a beamed ceiling with framed lights, a patterned floor and curtains, in colors taken from
-- the room's own (STYLES).
--
-- Interiors.finish(hall) reads the room's size off its parts, so it works on a room just built or one
-- already in the map (run again, it starts over). What stands against a wall is left room: a panel,
-- pilaster or curtain that would run into furniture isn't put up. Nothing shares a plane with
-- anything of another color (Tools.FaceScan checks), and it's all for show: no collision, no shadows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Meshes = require(script.Parent.Meshes)
local _ = ReplicatedStorage

local Interiors = {}

local rgb = Color3.fromRGB
local GOLD = rgb(214, 170, 74)
local WALNUT = rgb(92, 62, 44)
local MARBLE = rgb(240, 236, 228)

-- floor: "tile" (seams both ways with little diamonds), "wood" (boards) or nil (as it is)
-- low: the wall below the rail; accent: rail, crown and frames; diamond, curtain: their colors
local STYLES = {
	JouleJewelers = { floor = "tile", low = rgb(40, 50, 84), accent = GOLD, diamond = GOLD, curtain = rgb(120, 36, 56) },
	CrownVault = { floor = "tile", low = rgb(206, 196, 174), accent = GOLD, diamond = rgb(70, 78, 92) },
	HalcyonGallery = { floor = "wood", low = nil, accent = rgb(52, 54, 62), plain = true },
	GoldenVoltCasino = { floor = nil, low = rgb(84, 24, 34), accent = GOLD, curtain = rgb(150, 34, 46) },
	JouleGrand = { floor = "tile", low = rgb(206, 184, 146), accent = GOLD, diamond = rgb(140, 40, 50), curtain = rgb(140, 40, 50) },
	TheFilament = { floor = "wood", low = rgb(74, 50, 38), accent = rgb(196, 150, 84), curtain = rgb(48, 64, 60) },
	ArcLounge = { floor = "tile", low = rgb(60, 46, 92), accent = rgb(150, 110, 220), diamond = rgb(150, 110, 220) },
	MaisonOhm = { floor = "tile", low = rgb(232, 196, 192), accent = GOLD, diamond = rgb(206, 150, 150), curtain = rgb(250, 240, 236) },
	JouleLibrary = { floor = "wood", low = WALNUT, accent = rgb(150, 108, 66), curtain = rgb(44, 92, 78) },
	TidewaterClub = { floor = "wood", low = rgb(120, 170, 196), accent = rgb(250, 250, 248) },
	HeightsClub = { floor = "wood", low = rgb(70, 96, 130), accent = GOLD, curtain = rgb(52, 110, 140) },
	Villa = { floor = "wood", low = nil, accent = rgb(250, 248, 242) },
}

-- the room itself, which doesn't count as something in the way
local ROOM = {}
for _, name in { "Floor", "Wall", "Glass", "CameraPane", "Pier", "DoorPost", "Lintel", "Roof", "Ceiling", "CeilingLight", "Rug", "Carpet", "BedroomRug", "Shell" } do
	ROOM[name] = true
end

local LOOK = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }

local function make(parent: Instance, name: string, cf: CFrame, size: Vector3, color: Color3, neon: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	for key, value in LOOK do
		p[key] = value
	end
	p.Parent = parent
	return p
end

export type Room = { at: CFrame, w: number, h: number, d: number, gap: number, doorHeight: number }

-- The room's frame (the middle of its floor, the street at -Z) and size, off its own parts.
function Interiors.measure(hall: Instance): Room?
	local floor, roof, ceiling = hall:FindFirstChild("Floor"), hall:FindFirstChild("Roof"), hall:FindFirstChild("Ceiling")
	if not (floor and roof and ceiling) then
		return nil
	end
	local at = floor.CFrame * CFrame.new(0, -floor.Size.Y / 2, 0)
	local gap, doorHeight = 10, 10
	for _, post in hall:GetChildren() do
		if post.Name == "DoorPost" then
			gap = math.abs(at:PointToObjectSpace(post.Position).X) * 2 - 0.5
			doorHeight = post.Size.Y
		end
	end
	return {
		at = at,
		w = roof.Size.X - 2,
		h = at:PointToObjectSpace(roof.Position).Y - roof.Size.Y / 2,
		d = roof.Size.Z - 2,
		gap = gap,
		doorHeight = doorHeight,
	}
end

-- The boxes (in the room's frame) round everything standing in it.
local function furniture(hall: Instance, room: Room): { { Vector3 } }
	local boxes = {}
	local function add(d: Instance)
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			local cf = room.at:ToObjectSpace(d.CFrame)
			local s = d.Size / 2
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local half = Vector3.new(
				math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
				math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
				math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
			)
			table.insert(boxes, { cf.Position - half, cf.Position + half })
		end
		if not (d:IsA("Model") and ROOM[d.Name]) then
			for _, child in d:GetChildren() do
				add(child)
			end
		end
	end
	for _, child in hall:GetChildren() do
		if not ROOM[child.Name] and child.Name ~= "Finish" then
			add(child)
		end
	end
	return boxes
end

function Interiors.finish(hall: Model): number
	local room = Interiors.measure(hall)
	if not room then
		return 0
	end
	local old = hall:FindFirstChild("Finish")
	if old then
		old:Destroy()
	end
	local style = STYLES[hall.Name] or {}
	local at, w, h, d = room.at, room.w, room.h, room.d
	local wallColor = (hall:FindFirstChild("Wall") :: BasePart).Color
	local floor = hall:FindFirstChild("Floor") :: BasePart
	local ceilingColor = (hall:FindFirstChild("Ceiling") :: BasePart).Color
	local accent = style.accent or wallColor:Lerp(MARBLE, 0.5)
	local low = style.low or wallColor:Lerp(floor.Color, 0.3)
	local panel = wallColor:Lerp(if wallColor.R + wallColor.G + wallColor.B > 1.5 then Color3.new() else Color3.new(1, 1, 1), 0.07)
	-- the floor stops just short of the walls' outside, so its edge isn't in their plane
	floor.Size = Vector3.new(w - 0.2, floor.Size.Y, d - 0.2)

	local out = Instance.new("Folder")
	out.Name = "Finish"
	local boxes = furniture(hall, room)
	-- is this space (in the room's frame) clear of furniture?
	local function clear(cf: CFrame, size: Vector3, slack: number?): boolean
		local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, sx in { -0.5, 0.5 } do
			for _, sy in { -0.5, 0.5 } do
				for _, sz in { -0.5, 0.5 } do
					local p = cf * Vector3.new(size.X * sx, size.Y * sy, size.Z * sz)
					lo, hi = lo:Min(p), hi:Max(p)
				end
			end
		end
		local s = slack or 0.1
		for _, b in boxes do
			if b[1].X < hi.X + s and b[2].X > lo.X - s and b[1].Y < hi.Y + s and b[2].Y > lo.Y - s and b[1].Z < hi.Z + s and b[2].Z > lo.Z - s then
				return false
			end
		end
		return true
	end
	-- (cf is in the room's frame)
	local function put(name: string, cf: CFrame, size: Vector3, color: Color3, neon: boolean?): Part
		return make(out, name, at * cf, size, color, neon)
	end
	local function tryPut(name: string, cf: CFrame, size: Vector3, color: Color3, neon: boolean?): Part?
		return if clear(cf, size) then put(name, cf, size, color, neon) else nil
	end

	-----------------------------------------------------------------------------------------------
	-- the walls: X runs along each, -Z into the room
	-----------------------------------------------------------------------------------------------
	local top = h - 0.2
	local RAIL = math.min(4.2, h * 0.32)
	local walls = {
		{ CFrame.new(0, 0, d / 2 - 1), w - 2 },
		{ CFrame.new(w / 2 - 1, 0, 0) * CFrame.Angles(0, math.rad(90), 0), d - 2 },
		{ CFrame.new(-w / 2 + 1, 0, 0) * CFrame.Angles(0, math.rad(-90), 0), d - 2 },
	}
	for _, entry in walls do
		local wall, length = entry[1], entry[2]
		-- a box on the wall: `x` along it, `y` its underside, standing `thick` out from it
		local function on(name: string, x: number, y: number, long: number, tall: number, thick: number, color: Color3, always: boolean?, neon: boolean?): Part?
			local cf = wall * CFrame.new(x, y + tall / 2, -thick / 2)
			local size = Vector3.new(long, tall, thick)
			return if always then put(name, cf, size, color, neon) else tryPut(name, cf, size, color, neon)
		end
		on("Skirting", 0, 0.3, length, 0.8, 0.24, accent, true)
		on("Crown", 0, top - 0.7, length, 0.7, 0.6, accent, true)
		on("CrownStep", 0, top - 1.1, length, 0.4, 0.3, accent, true)
		if style.plain then
			continue
		end
		local bays = math.max(2, math.round(length / 9))
		local bay = length / bays
		for k = 0, bays do
			-- a pilaster between bays (half of one shows at the corners: leave those out)
			if k > 0 and k < bays then
				local x = -length / 2 + k * bay
				if on("Pilaster", x, 0.3, 1, top - 1.6, 0.34, panel) then
					on("PilasterFoot", x, 0.3, 1.3, 1.2, 0.46, accent, true)
					on("PilasterCap", x, top - 1.7, 1.3, 0.6, 0.46, accent, true)
					if k % 2 == 1 and h > 10 then
						on("SconcePlate", x, 6.3, 0.5, 1.4, 0.5, accent, true)
						on("Sconce", x, 6.9, 0.7, 1.1, 0.95, rgb(255, 226, 170), true, true)
					end
				end
			end
			if k < bays then
				local x = -length / 2 + (k + 0.5) * bay
				local long = bay - 1
				-- below the rail a paneled band, over it a framed panel
				if on("Wainscot", x, 1.1, long, RAIL - 1.1, 0.12, low) then
					on("Rail", x, RAIL, long, 0.3, 0.3, accent)
					on("WainscotPanel", x, 1.6, long - 1.2, RAIL - 2.1, 0.2, low:Lerp(Color3.new(1, 1, 1), 0.1), true)
				end
				local y1 = top - 2.1
				for _, y0 in { RAIL + 1, 9.4, 11 } do
					if y1 - y0 > 2 and on("PanelFrame", x, y0, long - 1, y1 - y0, 0.1, accent) then
						on("Panel", x, y0 + 0.25, long - 1.5, y1 - y0 - 0.5, 0.17, panel, true)
						break
					end
				end
			end
		end
	end
	-- over the glass front: just the crown
	local front = CFrame.new(0, 0, -d / 2 + 1) * CFrame.Angles(0, math.pi, 0)
	put("Crown", front * CFrame.new(0, top - 0.35, -0.3), Vector3.new(w - 2, 0.7, 0.6), accent)
	put("CrownStep", front * CFrame.new(0, top - 0.9, -0.15), Vector3.new(w - 2, 0.4, 0.3), accent)

	-----------------------------------------------------------------------------------------------
	-- the ceiling: beams across between the lights, and each light smaller and in a frame
	-----------------------------------------------------------------------------------------------
	local beam = if style.plain then ceilingColor:Lerp(accent, 0.75) else ceilingColor:Lerp(accent, 0.35)
	for _, x in { -3 * w / 8, -w / 8, w / 8, 3 * w / 8 } do
		tryPut("Beam", CFrame.new(x, top - 0.3, 0), Vector3.new(1, 0.6, d - 3.2), beam)
	end
	for _, light in hall:GetChildren() do
		if light.Name == "CeilingLight" then
			local p = at:PointToObjectSpace(light.Position)
			local across = math.min(3.4, w / 12, d / 8)
			light.Size = Vector3.new(across, 0.3, across)
			light.CFrame = at * CFrame.new(p.X, h - 0.45, p.Z)
			put("LightFrame", CFrame.new(p.X, h - 0.34, p.Z), Vector3.new(across + 1, 0.3, across + 1), accent)
		end
	end

	-----------------------------------------------------------------------------------------------
	-- the floor, a hair above the slab: rugs lie over it
	-----------------------------------------------------------------------------------------------
	local Y = 0.3
	local seam = floor.Color:Lerp(Color3.new(), 0.16)
	if style.floor then
		-- a border round the edge
		local edge = floor.Color:Lerp(if style.floor == "wood" then Color3.new() else accent, if style.floor == "wood" then 0.22 else 0.35)
		for _, side in { -1, 1 } do
			put("FloorBorder", CFrame.new(0, Y + 0.023, side * (d / 2 - 2.4)), Vector3.new(w - 4.2, 0.046, 0.7), edge)
			put("FloorBorder", CFrame.new(side * (w / 2 - 2.4), Y + 0.023, 0), Vector3.new(0.7, 0.046, d - 5.5), edge)
		end
	end
	local iw, id = w - 5.6, d - 5.6 -- inside the border
	if style.floor == "wood" then
		local rows = math.round(id / 2.4)
		for k = 1, rows - 1 do
			put("FloorSeam", CFrame.new(0, Y + 0.015, -id / 2 + k * id / rows), Vector3.new(iw, 0.03, 0.1), seam)
		end
		-- the boards' ends, staggered
		for k = 0, rows - 1 do
			local z = -id / 2 + (k + 0.5) * id / rows
			for x = -iw / 2 + 5 + (k * 7) % 12, iw / 2 - 2, 18 do
				put("FloorSeam", CFrame.new(x, Y + 0.015, z), Vector3.new(0.1, 0.03, id / rows - 0.1), seam)
			end
		end
	elseif style.floor == "tile" then
		local nx, nz = math.round(iw / 6), math.round(id / 6)
		for k = 1, nx - 1 do
			put("FloorSeam", CFrame.new(-iw / 2 + k * iw / nx, Y + 0.015, 0), Vector3.new(0.12, 0.03, id), seam)
		end
		for k = 1, nz - 1 do
			put("FloorSeam", CFrame.new(0, Y + 0.015, -id / 2 + k * id / nz), Vector3.new(iw, 0.03, 0.12), seam)
		end
		for i = 1, nx - 1 do
			for k = 1, nz - 1 do
				local cf = CFrame.new(-iw / 2 + i * iw / nx, Y + 0.025, -id / 2 + k * id / nz) * CFrame.Angles(0, math.rad(45), 0)
				put("FloorDiamond", cf, Vector3.new(1.1, 0.05, 1.1), style.diamond or accent)
			end
		end
	end
	-- a mat inside the door
	if not hall:FindFirstChild("Carpet") then
		tryPut("DoorMat", CFrame.new(0, Y + 0.05, -d / 2 + 3.6), Vector3.new(room.gap - 2, 0.1, 3), low:Lerp(Color3.new(), 0.35))
	end

	-----------------------------------------------------------------------------------------------
	-- curtains at both ends of each side's glass, in folds, under a rod
	-----------------------------------------------------------------------------------------------
	if style.curtain then
		local inner, outer = room.gap / 2 + 0.8, w / 2 - 2.8
		for _, side in { -1, 1 } do
			local z = -d / 2 + 1.5
			local rod = CFrame.new(side * (inner + outer) / 2, room.doorHeight + 0.3, z)
			if tryPut("CurtainRod", rod, Vector3.new(outer - inner + 0.6, 0.2, 0.2), accent) then
				for _, x in { inner + 1.2, outer - 1.2 } do
					local tall = room.doorHeight - 0.2
					if clear(CFrame.new(side * x, 0.5 + tall / 2, z), Vector3.new(2.4, tall, 0.7)) then
						for k = 0, 3 do
							put("Curtain", CFrame.new(side * (x - 0.9 + k * 0.6), 0.45 + tall / 2, z + (k % 2) * 0.16), Vector3.new(0.6, tall, 0.4), style.curtain:Lerp(Color3.new(), (k % 2) * 0.12))
						end
					end
				end
			end
		end
	end

	out.Parent = hall
	return #out:GetChildren()
end

-- A long reading table: two banker's lamps, open books, and a stool at each place. `cf` is the
-- middle of its foot.
function Interiors.readingTable(parent: Instance, cf: CFrame, cushion: Color3): Model
	local model = Instance.new("Model")
	model.Name = "ReadingTable"
	local function box(name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, turn: number?): Part
		return make(model, name, cf * CFrame.new(x, y + sy / 2, z) * CFrame.Angles(0, math.rad(turn or 0), 0), Vector3.new(sx, sy, sz), color)
	end
	local top = box("TableTop", 0, 2.9, 0, 12, 0.35, 5, WALNUT)
	top.CanCollide = true
	box("TableApron", 0, 2.4, 0, 11, 0.5, 4, WALNUT:Lerp(Color3.new(), 0.25))
	for _, x in { -5.2, 5.2 } do
		for _, z in { -1.8, 1.8 } do
			box("TableLeg", x, 0, z, 0.5, 2.4, 0.5, WALNUT:Lerp(Color3.new(), 0.25))
		end
	end
	for _, x in { -2.9, 2.9 } do
		box("LampFoot", x, 3.25, 0, 1, 0.2, 0.7, GOLD)
		box("LampStem", x, 3.45, 0, 0.18, 1.1, 0.18, GOLD)
		box("LampShade", x, 4.55, 0, 2, 0.5, 0.9, rgb(40, 122, 84))
		make(model, "LampGlow", cf * CFrame.new(x, 4.5, 0), Vector3.new(1.7, 0.08, 0.7), rgb(255, 232, 180), true)
		for _, z in { -1, 1 } do
			-- an open book, two pages and a cover, and the stool it's read from
			local turn = if x * z > 0 then 8 else -6
			box("BookCover", x, 3.25, z * 1.4, 1.7, 0.08, 1.2, if x * z > 0 then rgb(120, 40, 46) else rgb(44, 72, 120), turn)
			box("BookPages", x, 3.33, z * 1.4, 1.5, 0.12, 1.05, rgb(246, 240, 224), turn)
			local seat = box("StoolSeat", x, 1.5, z * 3.6, 1.9, 0.5, 1.9, cushion)
			seat.CanCollide = true
			box("StoolBase", x, 0, z * 3.6, 1.3, 1.5, 1.3, WALNUT)
		end
	end
	box("BookPile", 0, 3.25, 0.3, 1.5, 0.35, 1.1, rgb(150, 108, 66), 12)
	box("BookPile", 0, 3.6, 0.3, 1.3, 0.3, 1, rgb(44, 92, 78), -8)
	model.Parent = parent
	return model
end

-- Every hall in a folder. Returns how many rooms and parts.
function Interiors.finishAll(root: Instance): (number, number)
	local rooms, parts = 0, 0
	for _, model in root:GetDescendants() do
		if model:IsA("Model") and (STYLES[model.Name] or model:GetAttribute("Hall")) then
			local n = Interiors.finish(model)
			if n > 0 then
				rooms += 1
				parts += n
			end
		end
	end
	return rooms, parts
end

-------------------------------------------------------------------------------------------------
-- The car showrooms (the Showroom mesh: a glass box 74 x 32, its back wall solid, a turntable each
-- side). `at` is the middle of its floor, the street at -Z.
-------------------------------------------------------------------------------------------------
function Interiors.showroom(parent: Instance, at: CFrame, look: { name: string, color: Color3, accent: Color3, letter: any })
	local old = parent:FindFirstChild("ShowroomFit")
	if old then
		old:Destroy()
	end
	local out = Instance.new("Model")
	out.Name = "ShowroomFit"
	local dark = rgb(40, 44, 54)
	local function box(name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, neon: boolean?): Part
		return make(out, name, at * CFrame.new(x, y + sy / 2, z), Vector3.new(sx, sy, sz), color, neon)
	end
	-- the back wall: a dark feature panel with the name on it, slats either side and a lit strip
	-- under and over
	local back = 14.6
	box("FeatureWall", 0, 1, back, 30, 9.5, 0.4, look.color)
	local sign = box("FeatureSign", 0, 6.6, back - 0.35, 24, 2.6, 0.3, dark)
	look.letter(sign, look.name, look.accent)
	box("FeatureLight", 0, 0.7, back - 0.1, 30, 0.2, 0.5, rgb(255, 232, 196), true)
	box("FeatureLight", 0, 10.6, back - 0.1, 30, 0.2, 0.5, rgb(255, 232, 196), true)
	for i = 0, 9 do
		box("Slat", -19 - i * 1.6, 0.7, back, 0.5, 10.2, 0.5, look.accent)
	end
	-- light rails across the ceiling over each turntable and the desk
	for _, x in { -24, -13, 0, 13, 24 } do
		box("LightRail", x, 12.5, -1, 0.5, 0.3, 22, dark)
		local strip = box("LightStrip", x, 12.4, -1, 0.3, 0.1, 21, rgb(255, 244, 220), true)
		if x ~= -13 and x ~= 13 then
			local light = Instance.new("PointLight")
			light.Range, light.Brightness, light.Color = 26, 0.5, rgb(255, 240, 214)
			light.Parent = strip
		end
	end
	-- where the salesperson works, and somewhere to wait
	local function place(asset: string, x: number, z: number, turn: number, scale: number?, tints)
		Meshes.place(out, asset, at * CFrame.new(x, 0.45, z) * CFrame.Angles(0, math.rad(turn), 0), { scale = scale and Vector3.one * scale, tints = tints })
	end
	place("SofaLong", 33.5, 4, 90, 0.8, { Cushion = look.accent })
	place("Armchair", 28, 10.5, 20, 0.9, { Cushion = look.color })
	place("PottedPlant", 34, 11.5, 0, 0.9)
	place("PottedPlant", -34, 11.5, 0, 0.9)
	box("Rug", 0, 0.45, 5, 18, 0.1, 13, look.color:Lerp(Color3.new(), 0.25))
	out.Parent = parent
	return out
end

return Interiors
