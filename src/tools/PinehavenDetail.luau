--!nocheck
-- v0.10 What makes Pinehaven itself rather than a few blocks of the city: every shop in the
-- town's blocks gets its own sign and striped awning on its street side (a hardware store, a
-- bakery, a barber, a bait shop...), the chapel with its steeple stands on the grounds behind the
-- sheriff's office where the old jail was, Pine Diner sits by the road out east with its own lot,
-- and the streets get benches, mailboxes, fire hydrants and power lines on wooden poles.
--
-- Each has a Blender model (art/blender/pinehaven.py, imported as the PinehavenBuildings and
-- PinehavenProps bundles). Once those are in, the town's generic city buildings are swapped for its
-- own five as well; until then everything is plain Parts. Built after the town (MapBuilder.buildPinehaven; MapBuilder.rebuildPinehavenDetail
-- redoes just this). MapBuilder passes in its helpers (`kit`).

local Palette = require(game:GetService("ReplicatedStorage").Shared.Palette)

local PinehavenDetail = {}

local rgb = Color3.fromRGB
local CENTER = Vector3.new(-2740, 0, -40) -- MapBuilder's PINEHAVEN_CENTER (the town isn't turned)
local XS = { -360, -180, 0, 180, 360 }
local ZS = { -285, -95, 95, 285 }
local STREET = 36
local TOP = 1.2 -- the sidewalk
local WOOD = rgb(120, 86, 58)
local CREAM = rgb(246, 238, 220)
local PINE = rgb(52, 92, 64)

-- the diner's spot, east of the town by the road out; { x0, z0, x1, z1 } is kept clear of woods
local DINER = Vector3.new(-2300, 0, 10)
PinehavenDetail.GROUND = { -2360, -60, -2260, 80 }

local SHOPS = {
	{ "HARDWARE", rgb(190, 60, 50) },
	{ "BAKERY", rgb(222, 160, 70) },
	{ "BARBER", rgb(40, 80, 150) },
	{ "BAIT & TACKLE", rgb(60, 120, 90) },
	{ "BOOKS", rgb(120, 70, 110) },
	{ "PHARMACY", rgb(50, 140, 130) },
	{ "GENERAL STORE", rgb(150, 100, 60) },
	{ "POST OFFICE", rgb(40, 60, 110) },
	{ "CAFE", rgb(160, 90, 60) },
	{ "OUTFITTERS", rgb(70, 110, 60) },
	{ "LAUNDROMAT", rgb(80, 130, 170) },
	{ "PIZZA", rgb(200, 70, 50) },
	{ "FLORIST", rgb(190, 100, 140) },
	{ "ANTIQUES", rgb(130, 100, 70) },
	{ "HOBBY SHOP", rgb(90, 90, 160) },
	{ "TAILOR", rgb(110, 80, 60) },
	{ "VIDEO RENTAL", rgb(150, 60, 120) },
	{ "TOY STORE", rgb(220, 120, 60) },
	{ "RECORDS", rgb(60, 60, 70) },
	{ "DELI", rgb(170, 120, 60) },
	{ "GUNSMITH", rgb(80, 70, 60) },
}

-- The town's own buildings by the lot they stand on ("width x depth" of the generic one there).
local TOWN = {
	{ width = 31, depth = 62, models = { "TownFalseFront", "TownBrickShop" } },
	{ width = 52, depth = 56, models = { "TownInn", "TownTurret" } },
	{ width = 44, depth = 30, models = { "TownCottage" } },
}
-- wall colors for each, taken in turn
local WALLS = {
	TownFalseFront = { rgb(206, 182, 140), rgb(150, 178, 176), rgb(196, 122, 100), rgb(176, 184, 146), rgb(222, 206, 172) },
	TownBrickShop = { rgb(176, 92, 74), rgb(150, 82, 70), rgb(190, 126, 92), rgb(166, 104, 96) },
	TownInn = { rgb(236, 222, 192), rgb(226, 208, 170), rgb(220, 216, 200) },
	TownTurret = { rgb(168, 98, 82), rgb(126, 138, 146), rgb(186, 146, 108) },
	TownCottage = { rgb(238, 214, 176), rgb(214, 220, 206), rgb(232, 196, 176) },
}

function PinehavenDetail.build(map: Instance, kit)
	local folder = Instance.new("Folder")
	folder.Name = "PinehavenDetail"
	local part = kit.part

	-- A Blender model stood at `at` facing `facing`, or nil while it isn't imported.
	local function mesh(name: string, at: Vector3, facing: Vector3, parent: Instance?, color: Color3?): Model?
		local template = kit.buildingTemplate(name)
		return if template then kit.placeTemplate(parent or folder, template, at, facing, color) else nil
	end
	-- Letters a model's Face, both sides if `back`.
	local function face(model: Model, text: string, color: Color3, back: boolean?)
		local board = model:FindFirstChild("Face") :: BasePart?
		if board then
			local canvas = Vector2.new(board.Size.X, board.Size.Y) * 30
			kit.letterSign(board, Enum.NormalId.Front, canvas, text, Enum.Font.GothamBlack, color, 0.3)
			if back then
				kit.letterSign(board, Enum.NormalId.Back, canvas, text, Enum.Font.GothamBlack, color, 0.3)
			end
		end
	end

	-- A part in a frame: `at` is the middle of its underside.
	local function box(frame: CFrame, name: string, at: Vector3, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = frame * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(folder, p)
	end
	local DECOR = { CanCollide = false, CastShadow = false }
	local function label(board: BasePart, text: string, color: Color3, face: Enum.NormalId?)
		kit.letterSign(board, face or Enum.NormalId.Front, Vector2.new(board.Size.X, board.Size.Y) * 20, text, Enum.Font.GothamBlack, color, 0.3)
	end
	local function world(x: number, z: number, y: number?): Vector3
		return CENTER + Vector3.new(x, y or 0, z)
	end

	-----------------------------------------------------------------------------------------------
	-- shop signs: on each building's face nearest a street, a board and a striped awning
	-----------------------------------------------------------------------------------------------
	local town = map:FindFirstChild("Pinehaven")
	local buildings = {}
	for _, b in (if town then town:GetChildren() else {}) do
		if b:IsA("Model") and b.Name == "Building" then
			table.insert(buildings, b)
		end
	end
	-- the same order every build
	table.sort(buildings, function(a, b)
		local pa, pb = a:GetPivot().Position, b:GetPivot().Position
		return if math.abs(pa.X - pb.X) > 1 then pa.X < pb.X else pa.Z < pb.Z
	end)
	local used: { [string]: number } = {}
	for i, b in buildings do
		-- its own building, if it's been imported (and hasn't been put there already)
		if b:GetAttribute("Town") then
			continue
		end
		local extents = b:GetExtentsSize()
		local swapped = false
		for _, lot in TOWN do
			if math.abs(extents.X - lot.width) < 4 and math.abs(extents.Z - lot.depth) < 4 then
				local key = tostring(lot.width)
				used[key] = (used[key] or 0) + 1
				local name = lot.models[(used[key] - 1) % #lot.models + 1]
				used[name] = (used[name] or 0) + 1
				local pivot = b:GetPivot()
				local own = mesh(name, pivot.Position, pivot.LookVector, b.Parent, WALLS[name][(used[name] - 1) % #WALLS[name] + 1])
				if own then
					local shop = SHOPS[(i - 1) % #SHOPS + 1]
					own.Name = "Building"
					own:SetAttribute("Town", name)
					for _, tinted in { "Face", "Awning" } do
						local p = own:FindFirstChild(tinted) :: BasePart?
						if p then
							p.Color = shop[2]
						end
					end
					-- (the shop on the gas station's lot is the station's)
					local station = pivot.Position.X - CENTER.X > XS[4]
					face(own, if name == "TownInn" then "PINEHAVEN INN" elseif station then "GAS & GROCERY" else shop[1], CREAM)
					b:Destroy()
					swapped = true
				end
				break
			end
		end
		if swapped then
			continue
		end
		local cf, size = b:GetBoundingBox()
		local c = cf.Position - CENTER
		-- each face's outward direction and how far its plane is from the nearest street parallel to it
		local best, bestGap = nil, math.huge
		for _, f in { { Vector3.xAxis, size.X / 2, XS, c.X }, { -Vector3.xAxis, size.X / 2, XS, c.X }, { Vector3.zAxis, size.Z / 2, ZS, c.Z }, { -Vector3.zAxis, size.Z / 2, ZS, c.Z } } do
			local dir, half, lines, at = f[1], f[2], f[3], f[4]
			local s = if dir.X ~= 0 then dir.X else dir.Z
			local plane = at + s * half
			for _, line in lines do
				local gap = (line - plane) * s
				if gap > 0 and gap < bestGap then
					best, bestGap = f, gap
				end
			end
		end
		if best and bestGap < 60 then
			local dir = best[1]
			local width = if dir.X ~= 0 then size.Z else size.X
			local faceAt = cf.Position + dir * (best[2] + 0.25)
			local base = CFrame.lookAt(Vector3.new(faceAt.X, TOP, faceAt.Z), Vector3.new(faceAt.X, TOP, faceAt.Z) + dir)
			local shop = SHOPS[(i - 1) % #SHOPS + 1]
			local w = math.clamp(width * 0.55, 10, 20)
			local board = box(base, "ShopSign", Vector3.new(0, 9.2, -0.2), Vector3.new(w, 2.6, 0.4), shop[2], DECOR)
			-- (a lookAt frame's front is -Z, so the lettering goes on the board's front)
			label(board, shop[1], CREAM)
			-- the awning: stripes in the shop's color and cream, sloping out over the sidewalk
			local stripes = math.max(3, math.floor(w / 2.4))
			for k = 0, stripes - 1 do
				local sx = -w / 2 + (k + 0.5) * (w / stripes)
				local stripe = box(base, "Awning", Vector3.new(sx, 7.2, -1.8), Vector3.new(w / stripes, 0.25, 3.8), if k % 2 == 0 then shop[2] else CREAM, DECOR)
				stripe.CFrame = stripe.CFrame * CFrame.Angles(math.rad(-18), 0, 0)
			end
		end
	end

	-----------------------------------------------------------------------------------------------
	-- the chapel, on the grounds behind the sheriff's office (its door faces south)
	-----------------------------------------------------------------------------------------------
	local function chapel()
		-- (on the block's sidewalk, which is TOP high)
		local frame = CFrame.lookAt(world(-270, -78, TOP - 0.3), world(-270, 100, TOP - 0.3))
		local white = rgb(244, 242, 236)
		local roof = rgb(70, 64, 72)
		local lawn = box(frame, "ChapelLawn", Vector3.new(0, 0.3, -7), Vector3.new(106, 0.2, 146), Palette.Grass, { CastShadow = false })
		lawn:SetAttribute("Surface", "grass")
		local own = mesh("PineChapel", frame:PointToWorldSpace(Vector3.new(0, 0.5, 4)), frame.LookVector)
		if own then
			box(frame, "ChapelPath", Vector3.new(0, 0.3, -39.5), Vector3.new(6, 0.25, 21), rgb(196, 188, 172), { CastShadow = false })
			for _, s in { -1, 1 } do
				mesh("TownBench", frame:PointToWorldSpace(Vector3.new(s * 9, 0.5, -38)), frame:VectorToWorldSpace(Vector3.new(-s, 0, 0)))
				mesh("TownLantern", frame:PointToWorldSpace(Vector3.new(s * 5.4, 0.5, -46)), frame.LookVector)
			end
			local sign = mesh("ChapelBoard", frame:PointToWorldSpace(Vector3.new(15, 0.5, -44)), frame.LookVector)
			if sign then
				face(sign, "PINEHAVEN CHAPEL", CREAM)
			end
			return
		end
		local nave = Vector3.new(0, 0.3, 4)
		box(frame, "Nave", nave, Vector3.new(24, 15, 44), white)
		box(frame, "NaveBase", nave, Vector3.new(24.6, 1.4, 44.6), rgb(150, 146, 140))
		-- the gable roof
		for _, s in { -1, 1 } do
			local slope = box(frame, "ChapelRoof", nave + Vector3.new(s * 6.65, 19.65, 0), Vector3.new(15.6, 0.9, 46), roof)
			slope.CFrame = slope.CFrame * CFrame.Angles(0, 0, math.rad(-s * 38))
			-- the gable ends under it: a wedge for each half of each end
			for _, z in { -21.6, 21.6 } do
				local wedge = Instance.new("WedgePart")
				wedge.Name = "Gable"
				wedge.Anchored = true
				wedge.Size = Vector3.new(0.8, 9.6, 12.2)
				wedge.Color = white
				wedge.Material = Enum.Material.SmoothPlastic
				wedge.CFrame = frame * CFrame.new(nave + Vector3.new(s * 6.1, 15 + 4.8, z)) * CFrame.Angles(0, math.rad(-s * 90), 0)
				wedge.Parent = folder
			end
		end
		-- tall windows down both sides
		for _, s in { -1, 1 } do
			for k = -2, 2 do
				box(frame, "ChapelWindow", nave + Vector3.new(s * 12.1, 4, k * 8), Vector3.new(0.3, 8, 3), rgb(90, 140, 190), {
					Material = Enum.Material.Glass,
					Reflectance = 0.15,
					CanCollide = false,
					CastShadow = false,
				})
				box(frame, "WindowArch", nave + Vector3.new(s * 12.15, 12, k * 8), Vector3.new(0.3, 0.8, 3.6), white:Lerp(roof, 0.15), DECOR)
			end
		end
		-- the steeple over the door: a tower, a belfry with open sides, and the spire
		local tower = Vector3.new(0, 0.3, -21)
		box(frame, "Tower", tower, Vector3.new(10, 22, 10), white)
		box(frame, "Door", tower + Vector3.new(0, 0, -5.1), Vector3.new(5, 8, 0.4), rgb(110, 60, 40), DECOR)
		box(frame, "DoorArch", tower + Vector3.new(0, 8, -5.15), Vector3.new(6, 0.8, 0.4), rgb(150, 146, 140), DECOR)
		box(frame, "Rose", tower + Vector3.new(0, 13, -5.15), Vector3.new(3, 3, 0.3), rgb(190, 90, 90), { Material = Enum.Material.Glass, CanCollide = false, CastShadow = false })
		for _, k in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
			box(frame, "BelfryPost", tower + Vector3.new(k[1] * 4.2, 22, k[2] * 4.2), Vector3.new(1.6, 7, 1.6), white)
		end
		box(frame, "BelfryFloor", tower + Vector3.new(0, 22, 0), Vector3.new(10, 0.6, 10), white)
		box(frame, "Bell", tower + Vector3.new(0, 24.2, 0), Vector3.new(2.6, 2.8, 2.6), rgb(176, 140, 70), DECOR)
		box(frame, "BelfryCap", tower + Vector3.new(0, 29, 0), Vector3.new(11, 1, 11), roof)
		-- the spire: squares stepping in, turned a little each step
		local apex = 14
		for k = 0, 6 do
			local w = 9 - k * 1.25
			local step = box(frame, "Spire", tower + Vector3.new(0, 30 + k * 2, 0), Vector3.new(w, 2, w), roof)
			step.CFrame = step.CFrame * CFrame.Angles(0, math.rad(k * 6), 0)
		end
		box(frame, "Cross", tower + Vector3.new(0, 30 + apex, 0), Vector3.new(0.4, 3.6, 0.4), rgb(214, 180, 90), DECOR)
		box(frame, "CrossBar", tower + Vector3.new(0, 31.2 + apex, 0), Vector3.new(2, 0.4, 0.4), rgb(214, 180, 90), DECOR)
		-- the path, benches and the noticeboard out front
		box(frame, "ChapelPath", Vector3.new(0, 0.3, -38), Vector3.new(6, 0.25, 22), rgb(196, 188, 172), { CastShadow = false })
		for _, s in { -1, 1 } do
			box(frame, "Bench", Vector3.new(s * 9, 0.3, -36), Vector3.new(1.6, 1.6, 6), WOOD)
			box(frame, "BenchBack", Vector3.new(s * 9.7, 1.9, -36), Vector3.new(0.3, 1.8, 6), WOOD, DECOR)
		end
		local board = box(frame, "ChapelSign", Vector3.new(14, 1.6, -44), Vector3.new(9, 3.4, 0.4), PINE)
		box(frame, "SignLeg", Vector3.new(10, 0.3, -44), Vector3.new(0.5, 1.4, 0.5), WOOD)
		box(frame, "SignLeg", Vector3.new(18, 0.3, -44), Vector3.new(0.5, 1.4, 0.5), WOOD)
		label(board, "PINEHAVEN CHAPEL", CREAM)
	end
	chapel()

	-----------------------------------------------------------------------------------------------
	-- Pine Diner, by the road out east (its front to the west, toward the town's east street)
	-----------------------------------------------------------------------------------------------
	local function diner()
		local frame = CFrame.lookAt(DINER, DINER - Vector3.xAxis)
		local chrome, red, mint = rgb(206, 210, 216), rgb(196, 48, 52), rgb(170, 220, 200)
		box(frame, "DinerPad", Vector3.new(0, 0, 6), Vector3.new(64, 0.3, 30), Palette.Sidewalk, { CastShadow = false })
		local body = Vector3.new(0, 0.3, 10)
		local own = mesh("PineDiner", frame:PointToWorldSpace(body), frame.LookVector)
		if own then
			-- (seen into: the rest of the map's glass is solid)
			local glass = own:FindFirstChild("WindowsClear") :: BasePart?
			if glass then
				glass.Transparency = 0.6
			end
			face(own, "PINE DINER", rgb(255, 236, 190))
			for _, s in { -1, 1 } do
				mesh("TownPlanter", frame:PointToWorldSpace(Vector3.new(s * 6.5, 0.3, -3.6)), frame.LookVector)
				mesh("TownBench", frame:PointToWorldSpace(Vector3.new(s * 14, 0.3, -4)), frame.LookVector)
			end
			mesh("TownBin", frame:PointToWorldSpace(Vector3.new(19, 0.3, -4)), frame.LookVector)
		else
			box(frame, "Diner", body, Vector3.new(46, 11, 18), chrome, { Reflectance = 0.15 })
			box(frame, "DinerBand", body + Vector3.new(0, 4.4, 0), Vector3.new(46.4, 1.4, 18.4), red)
			box(frame, "DinerRoof", body + Vector3.new(0, 11, 0), Vector3.new(48, 1, 20), mint)
			box(frame, "DinerGlass", body + Vector3.new(0, 1.4, -9.1), Vector3.new(40, 3, 0.3), rgb(120, 170, 200), { Material = Enum.Material.Glass, Reflectance = 0.2, CanCollide = false, CastShadow = false })
			box(frame, "DinerDoor", body + Vector3.new(-17, 0, -9.15), Vector3.new(4, 7, 0.3), rgb(60, 80, 100), DECOR)
			box(frame, "DoorHood", body + Vector3.new(-17, 7.4, -10.4), Vector3.new(6, 0.4, 3), red, DECOR)
			-- the sign up on the roof, and the stools seen through the glass
			local sign = box(frame, "DinerSign", body + Vector3.new(0, 12, -2), Vector3.new(22, 4.4, 0.6), red, DECOR)
			label(sign, "PINE DINER", rgb(255, 236, 190))
			box(frame, "SignPost", body + Vector3.new(-8, 11, -2), Vector3.new(0.5, 1.2, 0.5), chrome, DECOR)
			box(frame, "SignPost", body + Vector3.new(8, 11, -2), Vector3.new(0.5, 1.2, 0.5), chrome, DECOR)
			for k = -4, 4 do
				box(frame, "Stool", body + Vector3.new(k * 4, 0, -6), Vector3.new(1.4, 2.6, 1.4), red, DECOR)
			end
		end
		-- its lot, between it and the street (big enough for a car kiosk)
		local lot = box(frame, "Lot", Vector3.new(0, 0.05, -26), Vector3.new(70, 0.3, 46), Palette.Asphalt, { CastShadow = false })
		lot:SetAttribute("Surface", "paved")
		for k = -5, 5 do
			box(frame, "BayLine", Vector3.new(k * 6.2, 0.36, -16), Vector3.new(0.4, 0.05, 12), Palette.LineWhite, DECOR)
		end
		-- a pole sign by the road
		-- (turned so its two faces look up and down the road)
		local road = mesh("DinerRoadSign", frame:PointToWorldSpace(Vector3.new(29, 0.3, -44)), frame.RightVector)
		if road then
			face(road, "EAT", red, true)
			return
		end
		box(frame, "PoleSign", Vector3.new(30, 0.3, -46), Vector3.new(0.8, 16, 0.8), chrome)
		local pole = box(frame, "PoleSignBoard", Vector3.new(30, 16, -46), Vector3.new(10, 5, 0.6), mint)
		label(pole, "EAT", red)
		label(pole, "EAT", red, Enum.NormalId.Back)
	end
	diner()

	-----------------------------------------------------------------------------------------------
	-- the streets: benches and mailboxes by the blocks, hydrants on the corners, power lines
	-----------------------------------------------------------------------------------------------
	local HYDRANT = rgb(206, 56, 48)
	local function hydrant(at: Vector3)
		if mesh("TownHydrant", at, Vector3.zAxis) then
			return
		end
		local frame = CFrame.new(at)
		box(frame, "Hydrant", Vector3.new(0, 0, 0), Vector3.new(1.1, 2.2, 1.1), HYDRANT)
		box(frame, "HydrantCap", Vector3.new(0, 2.2, 0), Vector3.new(0.8, 0.5, 0.8), HYDRANT, DECOR)
		box(frame, "HydrantArm", Vector3.new(0, 1.2, 0), Vector3.new(1.8, 0.5, 0.5), HYDRANT, DECOR)
	end
	local function bench(frame: CFrame)
		if mesh("TownBench", frame.Position, frame.LookVector) then
			mesh("TownBin", frame.Position + frame.RightVector * 4.2, frame.LookVector)
			mesh("TownPlanter", frame.Position - frame.RightVector * 4.8, frame.LookVector)
			return
		end
		box(frame, "Bench", Vector3.new(0, 0, 0), Vector3.new(5, 1.6, 1.6), WOOD)
		box(frame, "BenchBack", Vector3.new(0, 1.6, 0.7), Vector3.new(5, 1.6, 0.3), WOOD, DECOR)
	end
	local function mailbox(frame: CFrame)
		if mesh("TownMailbox", frame.Position, frame.LookVector) then
			return
		end
		box(frame, "MailboxPost", Vector3.new(0, 0, 0), Vector3.new(0.4, 3, 0.4), WOOD)
		box(frame, "Mailbox", Vector3.new(0, 3, 0), Vector3.new(1.2, 1.2, 2), rgb(40, 70, 140), DECOR)
	end
	for _, b in { { 1, 3 }, { 2, 1 }, { 2, 3 }, { 3, 1 }, { 3, 3 } } do
		local x0, z0, x1, z1 = XS[b[1]], ZS[b[2]], XS[b[1] + 1], ZS[b[2] + 1]
		local mx = (x0 + x1) / 2
		for _, side in { -1, 1 } do
			local z = if side < 0 then z0 + STREET / 2 + 3.5 else z1 - STREET / 2 - 3.5
			local out = if side < 0 then Vector3.new(0, 0, -1) else Vector3.new(0, 0, 1)
			local at = world(mx + 14, z, TOP)
			bench(CFrame.lookAt(at, at + out))
			local m = world(mx - 14, z, TOP)
			mailbox(CFrame.lookAt(m, m + out))
		end
	end
	for xi = 1, #XS - 1 do
		for zi = 2, #ZS do
			if (xi + zi) % 2 == 0 then
				hydrant(world(XS[xi] + STREET / 2 + 4, ZS[zi] - STREET / 2 - 4, TOP))
			end
		end
	end
	-- power lines on wooden poles down the outside of the east and south streets
	local function powerLine(from: Vector3, to: Vector3, step: number)
		local poles = {}
		local wireY = 22.1
		local length = (to - from).Magnitude
		for d = 0, length, step do
			local at = from + (to - from).Unit * d
			-- (a street crosses the line here and there: the pole goes on this side of it, or the
			-- first one of all on the far side)
			local slide = (to - from).Unit * (if d == 0 then 2 else -2)
			for _ = 1, step / 2 - 2 do
				if kit.offRoads(at, 4) then
					break
				end
				at += slide
			end
			local frame = CFrame.lookAt(at, at + (to - from).Unit)
			-- (its wires hang from the insulators, a little higher than off the plain cross-arm)
			if mesh("TownPowerPole", at, frame.LookVector) then
				wireY = 23.6
			else
				box(frame, "PowerPole", Vector3.new(0, 0, 0), Vector3.new(0.9, 24, 0.9), WOOD)
				box(frame, "CrossArm", Vector3.new(0, 21.5, 0), Vector3.new(6, 0.5, 0.5), WOOD)
			end
			table.insert(poles, at)
		end
		for k = 1, #poles - 1 do
			for _, dx in { -2.6, 2.6 } do
				local side = CFrame.lookAt(poles[k], poles[k + 1]).RightVector * dx
				local a, b = poles[k] + side + Vector3.new(0, wireY, 0), poles[k + 1] + side + Vector3.new(0, wireY, 0)
				part(folder, {
					Name = "Wire",
					Size = Vector3.new(0.12, 0.12, (b - a).Magnitude),
					CFrame = CFrame.lookAt((a + b) / 2 + Vector3.new(0, -0.6, 0), b + Vector3.new(0, -0.6, 0)),
					Color = rgb(30, 30, 34),
					CanCollide = false,
					CanQuery = false,
					CastShadow = false,
				})
			end
		end
	end
	powerLine(world(XS[#XS] + STREET / 2 + 9, ZS[1] + 20), world(XS[#XS] + STREET / 2 + 9, ZS[#ZS] - 10), 58)
	powerLine(world(XS[1] + 20, ZS[#ZS] + STREET / 2 + 9), world(XS[#XS] - 20, ZS[#ZS] + STREET / 2 + 9), 62)

	folder.Parent = map
	return folder
end

return PinehavenDetail
