--!nocheck
-- v0.7 Joule Junction: the rich part of the island, in its southwest corner (v0.9: it used to be a
-- few blocks behind the Sunset Motel). Two places close together:
--   * the town, six blocks by six, down to the beach on its west and south: walk-in places worth
--     robbing (a jeweler, a vault, a gallery, a casino), a hotel, a restaurant, a nightclub, a
--     boutique, a library, a car showroom, a square with a fountain, gardens, shops, apartments and
--     towers. A park and a promenade run along the shore, with a beach club on it, and a fence goes
--     round the whole town
--   * Joule Heights, a few hundred studs east of it: seven walled villas and a tennis court
--     (v0.10 a gated community now, down by the shore: a wall round it, one gate that opens for
--     cars, six more houses that aren't worth robbing, a clubhouse with a pool, and two cul-de-sacs
--     toward the beach. It's a folder of its own, JouleHeights)
--
-- What can be robbed is a part tagged Config.Tags.RobSpot with a Kind (Config.Robbery.Kinds) and a
-- Venue attribute; its children named Loot vanish while it's empty and one named Door swings open
-- (server: RobberyService). Alarm lamps are tagged RobAlarm, with their Venue.
--
-- v0.9 The halls are plain Parts inside (floor, walls, glass, ceiling), and round each stands a shell
-- modeled in Blender (art/blender/joule.py): its facade, roof and trim. Villas, palms, garden walls,
-- furniture and lamps are from there too (Tools.Meshes).
--
-- MapBuilder passes in its helpers (`kit`), and the road helpers (`plan`).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Fountains = require(script.Parent.Fountains)
local Meshes = require(script.Parent.Meshes)
local Interiors = require(script.Parent.Interiors)

local JouleJunction = {}

-- the town's streets, and Joule Heights'
local X = { -3790, -3660, -3530, -3400, -3270, -3140, -3010 }
local Z = { 1400, 1530, 1660, 1790, 1920, 2050, 2180 }
-- where the fence goes: { x0, z0, x1, z1 }. Past it on the west and south is the beach
local FENCE = { -3950, 1355, -2974, 2344 }
local VX = { -2790, -2660, -2530, -2400, -2270, -2140 }
local VZ = { 1800, 1930, 2060, 2190 }
-- (v0.10) the gate in its north wall, the wall's line, and the boulevard from the town
local GATE_X = VX[3]
local WALL_N, WALL_S = VZ[1] - 45, VZ[#VZ] + 96
local WALL_W, WALL_E = VX[1] - 46, VX[#VX] + 46
local BOULEVARD = Z[2]
local CUL_DE_SACS = { VX[2], VX[5] }
-- the avenue in, under the arch, is on this street; the road it comes off runs across at z CROSS
local AVENUE = 4
local CROSS = 1180
local TOP = 1.2 -- the sidewalk
local rgb = Color3.fromRGB

local GOLD = rgb(226, 182, 84)
local MARBLE = rgb(238, 234, 224)
local PAVING = rgb(222, 214, 198)
local NAVY = rgb(30, 40, 68)
local GLASS = rgb(150, 196, 214)
local HEDGE = rgb(66, 122, 70)
local CASH = rgb(112, 168, 104)

-- the middle of block (xi, zi), and a point from it
local function middle(xs, zs, xi: number, zi: number, dx: number, dz: number, y: number?): Vector3
	return Vector3.new((xs[xi] + xs[xi + 1]) / 2 + dx, y or TOP, (zs[zi] + zs[zi + 1]) / 2 + dz)
end

JouleJunction.CENTER = middle(X, Z, 4, 2, 0, 0, 0)
-- { x0, z0, x1, z1 }: trees and hills are cleared off this ground, the town's and Joule Heights'
JouleJunction.GROUND = { FENCE[1] - 8, CROSS + 60, FENCE[3] + 24, FENCE[4] + 8 }
JouleJunction.HEIGHTS = { WALL_W - 14, WALL_N - 60, WALL_E + 14, WALL_S + 14 }

-- Contracts here are always High-value ones (Config.Jobs.Premium, by the District attribute).
JouleJunction.JOB_POINTS = {
	{ name = "Halcyon Gallery", tag = "Pickup", district = "Joule Junction", position = middle(X, Z, 4, 1, 23, -36) },
	{ name = "Golden Volt Casino", tag = "Pickup", district = "Joule Junction", position = middle(X, Z, 3, 2, 19, -37) },
	{ name = "Joule Heights", tag = "Dropoff", district = "Joule Junction", position = middle(VX, VZ, 4, 2, -26, -32, TOP + 0.2) },
	{ name = "Joule Tower", tag = "Dropoff", district = "Joule Junction", position = middle(X, Z, 6, 2, 23, -35) },
}

local function grid(plan, prefix: string, xs, zs)
	local function id(xi: number, zi: number): string
		return `{prefix}{xi}_{zi}`
	end
	for xi, x in xs do
		for zi, z in zs do
			plan.node(id(xi, zi), x, z, "Joule Junction")
		end
	end
	for xi = 1, #xs do
		for zi = 1, #zs do
			if xi < #xs then
				plan.link(id(xi, zi), id(xi + 1, zi), "street", true)
			end
			if zi < #zs then
				plan.link(id(xi, zi), id(xi, zi + 1), "street", true)
			end
		end
	end
end

function JouleJunction.roads(plan)
	grid(plan, "J", X, Z)
	grid(plan, "V", VX, VZ)
	-- the cross road between the town and Westwind Airfield (JA2 is the way up to its lot)
	plan.node("JW", -3700, CROSS, "Outskirts")
	plan.node("JA1", X[AVENUE], CROSS, "Outskirts")
	plan.node("JA2", -3098, CROSS, "Outskirts")
	plan.node("JA3", VX[#VX], CROSS, "Outskirts")
	for _, pair in { { "JW", "JA1" }, { "JA1", "JA2" }, { "JA2", "JA3" }, { "JA1", `J{AVENUE}_1` } } do
		plan.link(pair[1], pair[2], "street", true)
	end
	-- in from the highway at both ends of the airfield: a new junction east of it, and the coast
	-- road west of it
	plan.split("HW2", "HW3", "HJ", VX[#VX], 486, "Highway")
	plan.link("HJ", "JA3", "street", true)
	plan.node("JW2", -3700, 440, "Outskirts")
	plan.link("JW", "JW2", "street", true)
	plan.link("JW2", "HW1", "street", true)
	-- (v0.10) the boulevard east from the town (JT, then JE where the road down from the cross road
	-- meets it, and on to the farm road), and the way up from it to Joule Heights' gate (JG)
	plan.node("JT", GATE_X, BOULEVARD, "Joule Junction")
	plan.node("JE", VX[#VX], BOULEVARD, "Outskirts")
	plan.node("JG", GATE_X, WALL_N - 60, "Joule Junction")
	for _, pair in { { `J{#X}_2`, "JT" }, { "JT", "JE" }, { "JA3", "JE" }, { "JE", "S1" }, { "JT", "JG" }, { "JG", `V3_1` } } do
		plan.link(pair[1], pair[2], "street", true)
	end
	-- the two cul-de-sacs toward the beach (dead ends: traffic keeps out of them)
	for i, x in CUL_DE_SACS do
		plan.node(`VC{i}`, x, VZ[#VZ] + 52, "Joule Junction")
		plan.link(`V{table.find(VX, x)}_{#VZ}`, `VC{i}`, "street", true)
	end
end

-- (`heightsOnly`: just Joule Heights, for MapBuilder.rebuildHeights; `townOnly`: all but it)
function JouleJunction.build(map: Instance, kit, heightsOnly: boolean?, townOnly: boolean?)
	local town = Instance.new("Folder")
	town.Name = "JouleJunction"
	local part = kit.part

	-- A part in a frame of its own: `at` is the middle of its underside.
	local function box(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = frame * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	-- The same for an upright cylinder.
	local function disk(parent: Instance, frame: CFrame, name: string, at: Vector3, height: number, across: number, color: Color3, props)
		local p = {
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(height, across, across),
			CFrame = frame * CFrame.new(at + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
		}
		for key, value in props or {} do
			p[key] = value
		end
		return part(parent, p)
	end
	local NEON = { Material = Enum.Material.Neon, CastShadow = false, CanCollide = false }
	local DECOR = { CanCollide = false, CastShadow = false }
	local PANE = { Transparency = 0.6, Reflectance = 0.1, CastShadow = false }
	local SHINY = { Reflectance = 0.25, CanCollide = false }

	-- A lamp that comes on at dusk (the StreetLight tag).
	local function nightLight(lamp: BasePart, range: number, brightness: number, color: Color3)
		local light = Instance.new("PointLight")
		light.Range = range
		light.Brightness = brightness
		light.Color = color
		light.Enabled = false
		light.Parent = lamp
		CollectionService:AddTag(lamp, "StreetLight")
	end

	-- Something to rob: `at` and `size` are the part the prompt hangs on.
	local function spot(parent: Instance, frame: CFrame, kind: string, venue: string, at: Vector3, size: Vector3, color: Color3, props): Part
		local p = box(parent, frame, "RobSpot", at, size, color, props)
		p:SetAttribute("Kind", kind)
		p:SetAttribute("Venue", venue)
		CollectionService:AddTag(p, Config.Tags.RobSpot)
		return p
	end

	local function staff(parent: Instance, frame: CFrame, role: string, at: Vector3)
		local pad = box(parent, frame, role, at, Vector3.new(2, 0.2, 2), PAVING, { Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
		pad:SetAttribute("Role", role)
		CollectionService:AddTag(pad, Config.Tags.Staff)
	end

	-- `height` to the crown; each leans its own way.
	local function palm(parent: Instance, at: Vector3, height: number)
		local asset, tall = "PalmShort", 16
		if height > 18.5 then
			asset, tall = "PalmTall", 21
		end
		Meshes.place(parent, asset, CFrame.new(at) * CFrame.Angles(0, at.X * 1.7 + at.Z, 0), { name = "Palm", scale = Vector3.one * (height / tall) })
	end

	-- Furniture on a hall's floor: things = { asset, x, z, degrees, scale, tints }. Everything faces
	-- -Z; 90 turns it to -X (its back on the east wall) and -90 to +X.
	local function furnish(model: Model, at: CFrame, things)
		for _, t in things do
			Meshes.place(model, t[1], at * CFrame.new(t[2], 0.3, t[3]) * CFrame.Angles(0, math.rad(t[4] or 0), 0), { scale = t[5] and Vector3.one * t[5], tints = t[6] })
		end
	end
	local function chandelier(model: Model, at: CFrame, x: number, ceiling: number, z: number, scale: number?)
		Meshes.place(model, "Chandelier", at * CFrame.new(x, ceiling - 0.2, z), { scale = scale and Vector3.one * scale })
	end

	-- A walk-in building: `frame` is the middle of its floor with the street at -Z. A wide open
	-- doorway in a glass front, a flat roof, lit inside. `shell` is the model that dresses its outside
	-- (a villa's is bigger than its hall, so it's put down by the villa). `mood`: { ceiling color,
	-- light color, brightness }. Returns its model.
	local function hall(name: string, frame: CFrame, size: Vector3, wall: Color3, floor: Color3, trim: Color3, door: number?, shell: string?, mood): Model
		local model = Instance.new("Model")
		model.Name = name
		local w, h, d = size.X, size.Y, size.Z
		local gap = door or 12
		local doorHeight = math.min(h - 3, 10)
		box(model, frame, "Floor", Vector3.zero, Vector3.new(w, 0.3, d), floor, { CastShadow = false })
		box(model, frame, "Wall", Vector3.new(0, 0, d / 2 - 0.5), Vector3.new(w, h, 1), wall)
		for _, side in { -1, 1 } do
			box(model, frame, "Wall", Vector3.new(side * (w / 2 - 0.5), 0, 0), Vector3.new(1, h, d - 2), wall)
			-- the front: a low sill, glass over it, and a pier at the end
			local run = (w - gap) / 2 - 3
			local at = side * (gap / 2 + 0.5 + run / 2)
			box(model, frame, "Wall", Vector3.new(at, 0, -d / 2 + 0.5), Vector3.new(run, 1.6, 1), wall)
			box(model, frame, "Glass", Vector3.new(at, 1.6, -d / 2 + 0.5), Vector3.new(run, doorHeight - 1.6, 0.4), GLASS, PANE)
			-- (the camera goes through see-through glass, so it gets a pane of its own to stop at)
			Meshes.unseen(box(model, frame, "CameraPane", Vector3.new(at, 1.6, -d / 2 + 0.5), Vector3.new(run, doorHeight - 1.6, 0.3), GLASS))
			box(model, frame, "Pier", Vector3.new(side * (w / 2 - 1.25), 0, -d / 2 + 0.5), Vector3.new(2.6, h - 0.1, 1.4), trim)
			box(model, frame, "DoorPost", Vector3.new(side * (gap / 2 + 0.25), 0, -d / 2 + 0.5), Vector3.new(0.6, doorHeight, 1.2), trim)
		end
		box(model, frame, "Lintel", Vector3.new(0, doorHeight, -d / 2 + 0.5), Vector3.new(w, h - doorHeight, 1), wall)
		box(model, frame, "Roof", Vector3.new(0, h, 0), Vector3.new(w + 2, 1, d + 2), wall:Lerp(Color3.new(), 0.15))
		if shell then
			local placed = Meshes.place(model, shell, frame, { name = "Shell", light = { 30, 1, rgb(255, 220, 170) } })
			if placed then
				kit.nightWindows(placed)
			end
		end
		-- a pale ceiling, with lights that are on day and night
		box(model, frame, "Ceiling", Vector3.new(0, h - 0.2, 0), Vector3.new(w - 2, 0.15, d - 2), if mood then mood[1] else rgb(246, 242, 234), { CastShadow = false })
		for _, lx in { -w / 4, w / 4 } do
			for _, lz in { -d / 5, d / 5 } do
				local lamp = box(model, frame, "CeilingLight", Vector3.new(lx, h - 0.5, lz), Vector3.new(5, 0.3, 5), if mood then mood[2] else rgb(255, 244, 220), NEON)
				local light = Instance.new("PointLight")
				light.Range = 36
				-- (gentle: the night's exposure is high enough to wash a small white room out)
				light.Brightness = if mood then mood[3] elseif w < 60 then 0.25 else 0.4
				light.Color = if mood then mood[2] else rgb(255, 236, 206)
				light.Parent = lamp
			end
		end
		model.Parent = town
		return model
	end

	local function nameplate(parent: Instance, frame: CFrame, at: Vector3, size: Vector2, text: string, back: Color3, color: Color3)
		local board = box(parent, frame, "NameSign", at, Vector3.new(size.X, size.Y, 0.5), back)
		kit.letterSign(board, Enum.NormalId.Front, size * 18, text, Enum.Font.GothamBlack, color, 0.3)
		box(parent, frame, "SignTrim", at + Vector3.new(0, -0.35, 0.1), Vector3.new(size.X + 0.8, size.Y + 0.7, 0.4), GOLD, DECOR)
	end

	-- A red lamp by a door that flashes while the place's alarm is going.
	local function alarm(parent: Instance, frame: CFrame, venue: string, at: Vector3)
		local lamp = box(parent, frame, "AlarmLamp", at, Vector3.new(1.4, 1, 1), rgb(110, 30, 30), { CastShadow = false, CanCollide = false })
		lamp:SetAttribute("Venue", venue)
		CollectionService:AddTag(lamp, Config.Tags.RobAlarm)
		local light = Instance.new("PointLight")
		light.Range = 24
		light.Brightness = 1.5
		light.Color = Palette.SirenRed
		light.Enabled = false
		light.Parent = lamp
	end

	-- A standing safe: a steel box whose door (toward -Z) swings open on cash.
	local function safe(parent: Instance, frame: CFrame, venue: string, at: Vector3)
		local here = frame * CFrame.new(at)
		local steel = rgb(92, 98, 110)
		box(parent, here, "SafeBack", Vector3.new(0, 0, 1.6), Vector3.new(4.4, 5, 0.4), steel)
		for _, side in { -1, 1 } do
			box(parent, here, "SafeSide", Vector3.new(side * 2, 0, 0), Vector3.new(0.4, 5, 3), steel)
		end
		box(parent, here, "SafeTop", Vector3.new(0, 4.6, 0), Vector3.new(3.6, 0.4, 3), steel)
		local body = spot(parent, here, "safe", venue, Vector3.new(0, 0, 0.1), Vector3.new(3.6, 0.5, 2.8), steel)
		for row = 0, 1 do
			for col = -1, 1 do
				box(body, here, "Loot", Vector3.new(col * 1.1, 0.5 + row * 0.7, 0.2), Vector3.new(0.9, 0.6, 1.8), CASH, DECOR)
			end
		end
		local leaf = box(body, here, "Door", Vector3.new(0, 0.1, -1.6), Vector3.new(4, 4.7, 0.4), steel:Lerp(Color3.new(), 0.2), { CanCollide = false })
		local dial = disk(leaf, here, "Dial", Vector3.zero, 0.3, 1.1, GOLD, DECOR)
		dial.CFrame = here * CFrame.new(0.8, 2.6, -1.95) * CFrame.Angles(0, math.rad(90), 0)
	end

	-- A jeweler's case: a dark plinth, a glass top and what's on the velvet.
	local function displayCase(parent: Instance, frame: CFrame, venue: string, at: Vector3, length: number)
		local here = frame * CFrame.new(at)
		Meshes.place(parent, "CasePlinth", here, { scale = Vector3.new(length / 12, 1, 1) })
		local velvet = spot(parent, here, "display", venue, Vector3.new(0, 2.8, 0), Vector3.new(length - 0.6, 0.15, 2.6), rgb(120, 30, 52))
		local gems = { rgb(120, 220, 232), GOLD, rgb(236, 92, 110), rgb(140, 230, 150), rgb(236, 236, 246) }
		for i = 1, 5 do
			local gx = (i - 3) * (length - 2) / 5
			box(velvet, here, "Loot", Vector3.new(gx, 2.95, -0.3), Vector3.new(0.6, 0.6, 0.6), gems[i], SHINY)
			disk(velvet, here, "Loot", Vector3.new(gx, 2.95, 0.7), 0.2, 0.8, GOLD, SHINY)
		end
		box(velvet, here, "Loot", Vector3.new(0, 2.95, 0), Vector3.new(length - 0.2, 1.5, 2.9), GLASS, { Transparency = 0.7, Reflectance = 0.15, CastShadow = false })
	end

	-- A painting on a wall: `frame` is on the wall facing -Z into the room. Without a venue it's only
	-- for show.
	local function painting(parent: Instance, frame: CFrame, venue: string?, seed: number)
		local here = frame * CFrame.new(0, 4, 0)
		local r = Random.new(seed)
		local function color()
			return Color3.fromHSV(r:NextNumber(), r:NextNumber(0.35, 0.75), r:NextNumber(0.55, 0.95))
		end
		local size, wood = Vector3.new(7, 5, 0.3), GOLD:Lerp(Palette.Trunk, 0.3)
		local back = if venue
			then spot(parent, here, "painting", venue, Vector3.zero, size, wood, { CastShadow = false })
			else box(parent, here, "Painting", Vector3.zero, size, wood, { CastShadow = false })
		box(back, here, "Loot", Vector3.new(0, 0.5, -0.2), Vector3.new(6, 4, 0.2), color(), DECOR)
		for i = 1, 4 do
			local w, h = r:NextNumber(0.8, 2.6), r:NextNumber(0.6, 2)
			box(back, here, "Loot", Vector3.new(r:NextNumber(-1.6, 1.6), r:NextNumber(0.7, 2.3), -0.3 - i * 0.03), Vector3.new(w, h, 0.1), color(), DECOR)
		end
	end

	-- A velvet rope on two posts, from `a` to `b`.
	local function rope(parent: Instance, frame: CFrame, a: Vector3, b: Vector3)
		Meshes.run(parent, "RopeStand", frame * CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), (b - a).Magnitude, 11)
	end

	-- A block's sidewalk; returns a frame at its middle, on top of it, with the street at -Z.
	local function block(xi: number, zi: number): CFrame
		kit.blockBase(town, X[xi], Z[zi], X[xi + 1], Z[zi + 1], PAVING)
		return CFrame.new(middle(X, Z, xi, zi, 0, 0))
	end
	-- The same in Joule Heights.
	local function plot(xi: number, zi: number): CFrame
		kit.blockBase(town, VX[xi], VZ[zi], VX[xi + 1], VZ[zi + 1], PAVING)
		return CFrame.new(middle(VX, VZ, xi, zi, 0, 0))
	end

	-- Clipped hedge, `length` along the frame's X; and garden wall `height` tall.
	local function hedge(cf: CFrame, length: number, height: number?)
		Meshes.run(town, "HedgeRow", cf, length, 8, { name = "Hedge", scale = Vector3.new(1, (height or 3) / 3.2, 1) })
	end
	local function gardenWall(cf: CFrame, length: number, height: number, color: Color3)
		Meshes.run(town, "GardenWall", cf, length, 10, { scale = Vector3.new(1, height / 5, 1), tints = { Body = color } })
	end

	-- A palm in a marble planter.
	local function planter(frame: CFrame, dx: number, dz: number)
		local at = frame.Position + Vector3.new(dx, 0, dz)
		Meshes.place(town, "JoulePlanter", CFrame.new(at))
		palm(town, at + Vector3.new(0, 1.6, 0), 17)
	end

	---------------------------------------------------------------------------------------------
	-- The places
	---------------------------------------------------------------------------------------------

	local function jeweler(xi: number, zi: number)
		local venue = "Joule Jewelers"
		local frame = block(xi, zi)
		planter(frame, -38, -34)
		planter(frame, 38, -34)
		local at = frame * CFrame.new(0, 0, 10)
		local model = hall("JouleJewelers", at, Vector3.new(76, 15, 56), NAVY, rgb(232, 226, 214), GOLD, nil, "JouleJeweler")
		-- (stands on the edge of the canopy)
		nameplate(model, at, Vector3.new(0, 11.4, -32.6), Vector2.new(26, 2.6), "JOULE JEWELERS", NAVY, rgb(250, 218, 140))
		alarm(model, at, venue, Vector3.new(29, 11, -28.5))
		box(model, at, "Rug", Vector3.new(0, 0.3, -6), Vector3.new(60, 0.08, 34), rgb(120, 36, 56), DECOR)
		for _, dx in { -22, 22 } do
			for _, dz in { -13, 1 } do
				displayCase(model, at, venue, Vector3.new(dx, 0.3, dz), 12)
			end
		end
		displayCase(model, at, venue, Vector3.new(0, 0.3, -6), 10)
		-- the counter, the clerk behind it and the safe in the corner
		box(model, at, "Counter", Vector3.new(-8, 0.3, 14), Vector3.new(30, 3.2, 3), MARBLE)
		box(model, at, "CounterTop", Vector3.new(-8, 3.5, 14), Vector3.new(31, 0.4, 3.8), GOLD)
		staff(model, at, "Jeweler", Vector3.new(-8, 0.3, 18))
		safe(model, at, venue, Vector3.new(30, 0.3, 24))
		box(model, at, "BackPanel", Vector3.new(-8, 4, 27.3), Vector3.new(34, 7, 0.3), rgb(54, 66, 102))
		for i = 0, 4 do -- lit shelves behind the counter
			box(model, at, "Shelf", Vector3.new(-20 + i * 6, 5.5 + (i % 2) * 2, 26.6), Vector3.new(4.6, 0.25, 1.2), GOLD)
			disk(model, at, "ShelfPiece", Vector3.new(-20 + i * 6, 5.75 + (i % 2) * 2, 26.5), 0.9, 0.9, ({ rgb(120, 220, 232), GOLD, rgb(236, 92, 110) })[i % 3 + 1], SHINY)
		end
		furnish(model, at, {
			{ "SofaLong", 34.5, 10, 90, 0.9, { Cushion = rgb(54, 66, 102) } }, { "Armchair", -33, -18, -90, 1, { Cushion = rgb(120, 36, 56) } },
			{ "Armchair", -33, -11, -90, 1, { Cushion = rgb(120, 36, 56) } }, { "VaseStand", -34, -24 }, { "VaseStand", 34, -24 },
			{ "Mannequin", 15, 23, 0, 1, { Cloth = NAVY } }, { "Mannequin", 20, 23, 0, 1, { Cloth = rgb(120, 30, 52) } }, { "PottedPlant", -34, 24 },
		})
		chandelier(model, at, 0, 15, -6, 1.1)
		chandelier(model, at, -24, 15, -6, 0.8)
		chandelier(model, at, 24, 15, -6, 0.8)
	end

	local function vault(xi: number, zi: number)
		local venue = "Crown Vault"
		local frame = block(xi, zi)
		planter(frame, -42, -40)
		planter(frame, 42, -40)
		local at = frame * CFrame.new(0, 0, 14)
		local steel = rgb(120, 126, 138)
		local model = hall("CrownVault", at, Vector3.new(80, 20, 56), MARBLE, rgb(206, 200, 188), rgb(190, 180, 158), nil, "CrownVaultShell")
		nameplate(model, at, Vector3.new(0, 18.3, -35.8), Vector2.new(44, 2), "CROWN VAULT", rgb(58, 50, 40), rgb(250, 218, 140))
		alarm(model, at, venue, Vector3.new(8, 11, -28.4))
		-- the lobby desk, then a steel wall with the round door standing open
		box(model, at, "Desk", Vector3.new(-24, 0.3, -10), Vector3.new(16, 3.4, 4), rgb(96, 66, 46))
		staff(model, at, "Vault clerk", Vector3.new(-24, 0.3, -5))
		for _, side in { -1, 1 } do
			box(model, at, "VaultWall", Vector3.new(side * 22.5, 0.3, 4), Vector3.new(33, 19.5, 2), steel)
		end
		box(model, at, "VaultWall", Vector3.new(0, 11, 4), Vector3.new(12, 8.8, 2), steel)
		local door = disk(model, at, "VaultDoor", Vector3.zero, 1.6, 11, rgb(150, 156, 168))
		door.CFrame = at * CFrame.new(-12.5, 5.9, 1.6) * CFrame.Angles(0, math.rad(90), 0)
		for i = 0, 2 do
			part(model, { Name = "VaultWheel", Size = Vector3.new(0.4, 6, 0.5), CFrame = door.CFrame * CFrame.new(1.1, 0, 0) * CFrame.Angles(i * math.pi / 3, 0, 0), Color = GOLD, CanCollide = false })
		end
		-- deposit boxes down both sides, and the vault's own cash at the back
		for _, side in { -1, 1 } do
			for i = 0, 1 do
				local wall = at * CFrame.new(side * 38.4, 0.3, 11 + i * 10) * CFrame.Angles(0, math.rad(side * 90), 0)
				local bank = spot(model, wall, "deposit", venue, Vector3.zero, Vector3.new(8, 9, 1.4), rgb(84, 90, 102))
				for row = 0, 3 do
					for col = -1, 1 do
						box(bank, wall, "Loot", Vector3.new(col * 2.5, 0.6 + row * 2.1, -0.75), Vector3.new(2.2, 1.8, 0.2), rgb(178, 160, 112), DECOR)
					end
				end
			end
		end
		local pallet = spot(model, at, "vault", venue, Vector3.new(0, 0.3, 21), Vector3.new(14, 1, 7), Palette.Wood)
		for layer = 0, 2 do
			for i = -2, 2 do
				for _, dz in { -1.5, 1.5 } do
					box(pallet, at, "Loot", Vector3.new(i * 2.5, 1.3 + layer * 1.1, 21 + dz), Vector3.new(2.3, 1, 2.6), if (i + layer) % 3 == 0 then GOLD else CASH, DECOR)
				end
			end
		end
		-- gold on steel tables either side of it
		for _, side in { -1, 1 } do
			box(model, at, "VaultTable", Vector3.new(side * 20, 0.3, 21), Vector3.new(11, 2.6, 5), steel)
			for layer = 0, 2 do
				for i = 1, 4 - layer do
					box(model, at, "GoldBar", Vector3.new(side * 20 + (i - (5 - layer) / 2) * 2.4, 2.9 + layer * 0.8, 21), Vector3.new(2, 0.8, 3.6), GOLD, { Reflectance = 0.2 })
				end
			end
		end
		-- the lobby: tellers, a waiting area, marble columns
		furnish(model, at, {
			{ "ReceptionDesk", 22, -4, 0, 1, { Wood = rgb(96, 66, 46) } }, { "SofaLong", 35.5, -17, 90, 0.9, { Cushion = rgb(60, 88, 76) } },
			{ "Armchair", 27, -22, -30, 1, { Cushion = rgb(60, 88, 76) } }, { "PottedPlant", 36, -25 }, { "PottedPlant", -36, -25 },
			{ "Bookshelf", -38.2, -14, -90 }, { "VaseStand", 9, 0 }, { "VaseStand", -36, 1 },
		})
		for _, dx in { -13, 13 } do
			disk(model, at, "Column", Vector3.new(dx, 0.3, -14), 19.5, 2.4, MARBLE)
			disk(model, at, "ColumnFoot", Vector3.new(dx, 0.3, -14), 1, 3.4, GOLD)
			disk(model, at, "ColumnHead", Vector3.new(dx, 18.6, -14), 1, 3.4, GOLD)
		end
		box(model, at, "Carpet", Vector3.new(0, 0.3, -11), Vector3.new(9, 0.08, 28), rgb(56, 84, 72), DECOR)
		chandelier(model, at, 0, 20, -12, 1.5)
	end

	local function gallery(xi: number, zi: number)
		local venue = "Halcyon Gallery"
		local frame = block(xi, zi)
		-- (the pickup's contact waits at the east end of the front)
		planter(frame, -38, -34)
		local at = frame * CFrame.new(0, 0, 14)
		local white, dark = rgb(244, 243, 240), rgb(54, 56, 64)
		local model = hall("HalcyonGallery", at, Vector3.new(78, 16, 52), white, rgb(196, 168, 132), dark, 14, "HalcyonShell")
		-- (stands on the frame round the front)
		nameplate(model, at, Vector3.new(0, 18.8, -33), Vector2.new(42, 3.2), "HALCYON GALLERY", dark, white)
		alarm(model, at, venue, Vector3.new(25, 11.2, -27.1))
		-- paintings on the back wall and the sides, a rope before each at the back
		for i, dx in { -24, 0, 24 } do
			painting(model, at * CFrame.new(dx, 0, 24.8), venue, 40 + i)
			rope(model, at, Vector3.new(dx - 5, 0.3, 19), Vector3.new(dx + 5, 0.3, 19))
		end
		for _, side in { -1, 1 } do
			painting(model, at * CFrame.new(side * 37.8, 0, 2) * CFrame.Angles(0, math.rad(side * 90), 0), venue, 50 + side)
		end
		-- sculptures, a bench and the guard
		for i, dx in { -18, 18 } do
			Meshes.place(model, if i == 1 then "SculptureLoop" else "SculptureStack", at * CFrame.new(dx, 0.3, -4) * CFrame.Angles(0, math.rad(20), 0))
		end
		box(model, at, "GalleryBench", Vector3.new(0, 0.3, 4), Vector3.new(12, 1.8, 3), dark)
		staff(model, at, "Gallery guard", Vector3.new(-32, 0.3, -18))
		-- a wall of its own in the middle of the room, hung on both sides
		box(model, at, "HangingWall", Vector3.new(0, 0.3, 10), Vector3.new(26, 11, 1), white)
		box(model, at, "HangingWallFoot", Vector3.new(0, 0.3, 10), Vector3.new(26.6, 0.6, 1.6), dark)
		for i, dx in { -8, 8 } do
			painting(model, at * CFrame.new(dx, 0, 9.3), nil, 60 + i)
			painting(model, at * CFrame.new(dx, 0, 10.7) * CFrame.Angles(0, math.pi, 0), nil, 63 + i)
		end
		furnish(model, at, {
			{ "ReceptionDesk", 32, -15, 90, 0.8 }, { "GrandPiano", 27, 10, 150 }, { "SculptureStack", -28, 11 }, { "VaseStand", -36, -23 },
			{ "PottedPlant", 36, -23 }, { "PottedPlant", -36, 22 }, { "PottedPlant", 36, 22 }, { "Armchair", -20, -19, 160 }, { "Armchair", -14, -19, 200 },
		})
		for _, dx in { -24, 0, 24 } do -- track lights over the paintings
			box(model, at, "LightTrack", Vector3.new(dx, 14, 18), Vector3.new(12, 0.3, 0.4), dark, DECOR)
			for k = -1, 1 do
				box(model, at, "TrackLamp", Vector3.new(dx + k * 4, 13.1, 18), Vector3.new(0.8, 0.9, 0.8), rgb(255, 240, 210), NEON)
			end
		end
	end

	local function showroom(xi: number, zi: number)
		local frame = block(xi, zi)
		local at = frame * CFrame.new(0, 0, 20)
		local text = rgb(250, 218, 140)
		local template = kit.buildingTemplate("Showroom")
		if template then
			local model = kit.placeTemplate(town, template, at.Position, Vector3.new(0, 0, -1), rgb(40, 42, 50), "JouleExotics")
			local face = model:FindFirstChild("Face")
			if face then
				kit.letterSign(face, Enum.NormalId.Front, Vector2.new(700, 70), "JOULE EXOTICS", Enum.Font.GothamBlack, text)
			end
		else
			nameplate(hall("JouleExotics", at, Vector3.new(80, 18, 40), NAVY, MARBLE, GOLD), at, Vector3.new(0, 13, -20.4), Vector2.new(40, 3.2), "JOULE EXOTICS", NAVY, text)
		end
		-- the supercars out front on round plinths (v0.10: sold at the counter by the door)
		for i, dx in { -30, 0, 30 } do
			Meshes.place(town, "CarPlinth", frame * CFrame.new(dx, 0, -26), { light = { 20, 0.6, rgb(255, 226, 180) } })
			kit.displayCar(town, frame * CFrame.new(dx, 0.7, -26) * CFrame.Angles(0, math.rad(25 + i * 8), 0), ({ rgb(24, 26, 32), GOLD, rgb(196, 30, 44) })[i], ({ "Kestrel", "Seraph", "Voltaic" })[i])
		end
		if template then
			-- (v0.10) inside: the fit-out, and a car on each turntable
			Interiors.showroom(town, at, { name = "JOULE EXOTICS", color = rgb(34, 36, 48), accent = GOLD, letter = function(board, words, color)
				kit.letterSign(board, Enum.NormalId.Front, Vector2.new(480, 52), words, Enum.Font.GothamBlack, color, 0.3)
			end })
			for i, side in { -1, 1 } do
				kit.displayCar(town, at * CFrame.new(side * 18.5, 0.75, 1) * CFrame.Angles(0, math.rad(side * -30), 0), ({ rgb(236, 238, 242), rgb(38, 92, 190) })[i], ({ "Voltaic", "Seraph" })[i])
			end
		end
		local desk = kit.counter(town, "Joule Exotics", Config.Tags.Dealer, (frame * CFrame.new(0, 0, -8)).Position, "Showroom", GOLD)
		desk:SetAttribute("Shop", "Joule Exotics")
	end

	local function square(xi: number, zi: number)
		local frame = block(xi, zi)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local lawn = box(town, frame, "Lawn", Vector3.new(sx * 26, 0, sz * 26), Vector3.new(30, 0.4, 30), Palette.Grass, { CastShadow = false })
				lawn:SetAttribute("Surface", "grass")
				hedge(frame * CFrame.new(sx * 26, 0.4, sz * 39.5), 30)
				hedge(frame * CFrame.new(sx * 39.5, 0.4, sz * 25) * CFrame.Angles(0, math.rad(90), 0), 26)
				palm(town, (frame * CFrame.new(sx * 27, 0.4, sz * 27)).Position, 22)
				Meshes.place(town, "JouleBench", frame * CFrame.new(sx * 22, 0, sz * 8) * CFrame.Angles(0, if sz > 0 then 0 else math.pi, 0))
			end
		end
		-- the fountain, and the cut jewel the town is named for over it
		Fountains.build(kit, town, frame.Position, MARBLE, true)
		disk(town, frame, "FountainTrim", Vector3.zero, 0.3, 30.6, GOLD)
		local gem = Meshes.place(town, "JouleJewel", frame * CFrame.new(0, 12.5, 0), { scale = Vector3.one * 1.15 })
		if gem then
			for _, name in { "Jewel", "Table" } do
				gem[name].Transparency, gem[name].Reflectance = 0.1, 0.25
			end
		end
		local glow = box(town, frame, "JewelGlow", Vector3.new(0, 8.6, 0), Vector3.new(2, 1, 2), rgb(150, 236, 246), NEON)
		nightLight(glow, 40, 2, rgb(150, 236, 246))
	end

	local function casino(xi: number, zi: number)
		local venue = "Golden Volt Casino"
		local frame = block(xi, zi)
		planter(frame, -42, -42)
		local at = frame * CFrame.new(0, 0, 14)
		local red = rgb(150, 36, 52)
		local model = hall("GoldenVoltCasino", at, Vector3.new(84, 20, 60), red, rgb(132, 48, 60), GOLD, 16, "GoldenVoltShell")
		-- (stands on the canopy)
		nameplate(model, at, Vector3.new(0, 14.2, -40.4), Vector2.new(34, 4.2), "GOLDEN VOLT CASINO", rgb(60, 12, 22), rgb(255, 222, 120))
		alarm(model, at, venue, Vector3.new(22, 13, -30.6))
		-- slot machines in rows, back to back
		for _, sx in { -1, 1 } do
			for _, row in { { 27, 90 }, { 31, -90 } } do
				for i = 0, 4 do
					local machine = at * CFrame.new(sx * row[1], 0.3, -18 + i * 6) * CFrame.Angles(0, math.rad(row[2] * sx), 0)
					Meshes.place(model, "SlotMachine", machine, { tints = { Body = ({ rgb(64, 40, 120), rgb(30, 90, 130), rgb(150, 40, 60) })[i % 3 + 1] } })
				end
			end
		end
		-- card tables in the middle
		for _, dz in { -15, 1 } do
			Meshes.place(model, "CardTable", at * CFrame.new(0, 0.3, dz))
		end
		-- the cashier's cage along the back: two drawers behind the bars (walk round the ends)
		box(model, at, "CageDesk", Vector3.new(0, 0.3, 17), Vector3.new(34, 3.2, 3), rgb(80, 50, 34))
		for i = 0, 16 do
			if math.abs(i - 8) > 1 then
				box(model, at, "CageBar", Vector3.new(-16 + i * 2, 3.5, 17), Vector3.new(0.25, 6.4, 0.25), GOLD, { CastShadow = false })
			end
		end
		box(model, at, "CageTop", Vector3.new(0, 9.9, 17), Vector3.new(34, 1.4, 3), GOLD)
		staff(model, at, "Cashier", Vector3.new(0, 0.3, 21))
		for _, dx in { -11, 11 } do
			local drawer = spot(model, at, "cash", venue, Vector3.new(dx, 0.3, 26), Vector3.new(8, 3, 3.4), rgb(70, 74, 84))
			for k = -1, 1 do
				box(drawer, at, "Loot", Vector3.new(dx + k * 2.3, 3.3, 26), Vector3.new(1.8, 0.9, 2.4), if k == 0 then GOLD else CASH, DECOR)
			end
		end
		furnish(model, at, {
			{ "RouletteTable", -15, -8, 90 }, { "RouletteTable", 15, -8, 90 }, { "CocktailBar", -35.5, 18, -90, 0.66 },
			{ "RoundBooth", 33, 20, 90, 0.95, { Cushion = rgb(150, 36, 52) } }, { "PottedPlant", -38, -26 }, { "PottedPlant", 38, -26 }, { "VaseStand", 20, 27 }, { "VaseStand", -20, 27 },
		})
		box(model, at, "Carpet", Vector3.new(0, 0.3, -7), Vector3.new(38, 0.06, 42), rgb(96, 26, 44), DECOR)
		for _, p in { { 0, -15, 1.5 }, { 0, 3, 1.5 }, { -15, -8, 0.8 }, { 15, -8, 0.8 } } do
			chandelier(model, at, p[1], 20, p[2], p[3])
		end
	end

	local TEAL = rgb(60, 128, 130)
	local function hotel(xi: number, zi: number)
		local frame = block(xi, zi)
		planter(frame, -40, -40)
		planter(frame, 40, -40)
		local at = frame * CFrame.new(0, 0, 16)
		local cream = rgb(240, 232, 214)
		local model = hall("JouleGrand", at, Vector3.new(80, 16, 52), cream, rgb(222, 208, 184), GOLD, 14, "JouleGrandShell")
		-- (stands on the canopy)
		nameplate(model, at, Vector3.new(0, 13.4, -37.6), Vector2.new(28, 3.4), "JOULE GRAND", TEAL, rgb(255, 236, 180))
		box(model, at, "Carpet", Vector3.new(0, 0.3, -6), Vector3.new(11, 0.08, 38), rgb(40, 96, 100), DECOR)
		staff(model, at, "Concierge", Vector3.new(0, 0.3, 18.5))
		box(model, at, "KeyWall", Vector3.new(0, 0.3, 24.4), Vector3.new(24, 11, 0.8), rgb(92, 62, 42))
		for row = 0, 3 do
			for col = -5, 5 do
				box(model, at, "KeySlot", Vector3.new(col * 2, 4.4 + row * 1.5, 23.9), Vector3.new(1.5, 1.1, 0.2), if (row * 3 + col) % 4 == 0 then GOLD else rgb(56, 38, 28), DECOR)
			end
		end
		for _, dx in { -24, 24 } do -- the elevators
			box(model, at, "ElevatorFrame", Vector3.new(dx, 0.3, 24.6), Vector3.new(10, 10, 0.8), MARBLE)
			for _, side in { -1, 1 } do
				box(model, at, "ElevatorDoor", Vector3.new(dx + side * 1.95, 0.3, 24.1), Vector3.new(3.8, 8.6, 0.3), GOLD, { Reflectance = 0.15 })
			end
			box(model, at, "ElevatorLamp", Vector3.new(dx, 9.3, 24), Vector3.new(2.4, 0.6, 0.3), rgb(255, 214, 140), NEON)
		end
		for _, side in { -1, 1 } do
			for _, dz in { -12, 8 } do
				disk(model, at, "Column", Vector3.new(side * 12, 0.3, dz), 15.5, 2.2, MARBLE)
				disk(model, at, "ColumnFoot", Vector3.new(side * 12, 0.3, dz), 0.9, 3.2, GOLD)
			end
			disk(model, at, "Rug", Vector3.new(side * 26, 0.3, -9), 0.08, 20, if side < 0 then rgb(40, 96, 100) else rgb(150, 70, 60), DECOR)
		end
		furnish(model, at, {
			{ "ReceptionDesk", 0, 14 },
			{ "SofaLong", -26, -2, 0, 0.9, { Cushion = TEAL } }, { "Armchair", -32, -13, 200, 1, { Cushion = rgb(226, 196, 130) } }, { "Armchair", -20, -13, 160, 1, { Cushion = rgb(226, 196, 130) } },
			{ "VillaLounge", 28, -9, 90, 0.9, { Cushion = rgb(150, 70, 60) } }, { "GrandPiano", 30, 9, 135 }, { "LuggageCart", 13, 3, 60 }, { "LuggageCart", -15, 18, 20 },
			{ "Bookshelf", -38, 8, -90 }, { "Bookshelf", -38, 16, -90 }, { "VaseStand", -10, -23 }, { "VaseStand", 10, -23 },
			{ "PottedPlant", -37, -23 }, { "PottedPlant", 37, -23 }, { "PottedPlant", 37, 23 }, { "PottedPlant", -16, 24 }, { "PottedPlant", 16, 24 },
		})
		chandelier(model, at, 0, 16, -4, 1.5)
		chandelier(model, at, -26, 16, -9)
		chandelier(model, at, 26, 16, -9)
	end

	local function restaurant(xi: number, zi: number)
		local frame = block(xi, zi)
		planter(frame, -40, -38)
		planter(frame, 40, -38)
		local at = frame * CFrame.new(0, 0, 14)
		local model = hall("TheFilament", at, Vector3.new(70, 14, 46), rgb(176, 98, 74), rgb(150, 108, 76), rgb(48, 64, 60), 10, "FilamentShell", { rgb(70, 52, 44), rgb(255, 214, 150), 0.35 })
		-- (on the parapet)
		nameplate(model, at, Vector3.new(0, 17.6, -23), Vector2.new(30, 3), "THE FILAMENT", rgb(40, 60, 54), rgb(255, 224, 160))
		staff(model, at, "Maitre d'", Vector3.new(-8, 0.3, -15))
		local green = { Cushion = rgb(44, 104, 88) }
		furnish(model, at, {
			{ "DiningTable", -27, -13, 20, 0.95 }, { "DiningTable", -27, 0, 45, 0.95 }, { "DiningTable", -15, -7, 0, 0.95 }, { "DiningTable", -1, 2, 30, 0.95 },
			{ "DiningTable", 11, -12, 15, 0.95 }, { "DiningTable", 12, 5, 60, 0.95 }, { "CocktailBar", 29, 0, 90, 0.85 },
			{ "KitchenSet", -20, 17, 0, 1 }, { "RoundBooth", 2, 17, 0, 0.8, green }, { "RoundBooth", 14, 17, 0, 0.8, green },
			{ "PottedPlant", -32, -20 }, { "PottedPlant", 32, -20 }, { "PottedPlant", 31, 20 }, { "VaseStand", 7, -20 },
		})
		box(model, at, "KitchenPass", Vector3.new(-9.5, 0.3, 15.5), Vector3.new(0.8, 9, 14), rgb(196, 124, 92))
		for i, dx in { -24, -12, 0, 12 } do -- bare bulbs on long cords
			box(model, at, "Cord", Vector3.new(dx, 10 - (i % 2) * 0.8, -6 + i), Vector3.new(0.12, 4, 0.12), rgb(40, 34, 30), DECOR)
			box(model, at, "Bulb", Vector3.new(dx, 9.1 - (i % 2) * 0.8, -6 + i), Vector3.new(0.9, 0.9, 0.9), rgb(255, 206, 120), { Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CanCollide = false, CastShadow = false })
		end
		painting(model, at * CFrame.new(-34, 0, -6) * CFrame.Angles(0, math.rad(-90), 0), nil, 71)
		painting(model, at * CFrame.new(22, 0, 21.8), nil, 72)
		-- tables out on the sidewalk
		for _, dx in { -30, -17, 17, 30 } do
			Meshes.place(town, "DiningTable", frame * CFrame.new(dx, 0, -30) * CFrame.Angles(0, dx, 0), { scale = Vector3.one * 0.85, tints = { Cushion = rgb(150, 104, 68) } })
		end
	end

	local function club(xi: number, zi: number)
		local frame = block(xi, zi)
		local at = frame * CFrame.new(0, 0, 14)
		local dark, pink, blue = rgb(40, 34, 56), rgb(240, 110, 220), rgb(110, 220, 250)
		local model = hall("ArcLounge", at, Vector3.new(76, 18, 54), dark, rgb(52, 46, 70), rgb(28, 24, 40), 12, "ArcLoungeShell", { rgb(30, 26, 42), rgb(200, 130, 255), 0.6 })
		-- (stands on the hood)
		nameplate(model, at, Vector3.new(0, 11.9, -31.4), Vector2.new(26, 3.4), "ARC LOUNGE", rgb(28, 24, 40), pink)
		-- the dance floor, a checkerboard of light
		for ix = -3, 3 do
			for iz = -2, 2 do
				local lit = (ix + iz) % 2 == 0
				box(model, at, "DanceTile", Vector3.new(ix * 4, 0.3, 2 + iz * 4), Vector3.new(3.8, 0.15, 3.8), if lit then (if (ix + iz * 3) % 4 == 0 then pink else blue):Lerp(dark, 0.25) else rgb(64, 54, 92),
					{ Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
			end
		end
		disk(model, at, "BallCord", Vector3.new(0, 14, 2), 4, 0.2, dark, DECOR)
		box(model, at, "MirrorBall", Vector3.new(0, 10.6, 2), Vector3.one * 3.6, rgb(220, 226, 240), { Shape = Enum.PartType.Ball, Reflectance = 0.5, CanCollide = false })
		box(model, at, "Stage", Vector3.new(0, 0.3, 21), Vector3.new(30, 1.4, 10), rgb(28, 24, 40))
		Meshes.place(model, "DjBooth", at * CFrame.new(0, 1.7, 20))
		for i = -5, 5 do -- light bars up the wall behind
			local tall = 5 + 4 * math.abs(math.sin(i * 1.1))
			box(model, at, "LightBar", Vector3.new(i * 2.6, 3, 25.7), Vector3.new(0.7, tall, 0.3), if i % 2 == 0 then pink else blue, NEON)
		end
		staff(model, at, "Bouncer", Vector3.new(-10, 0.3, -20))
		furnish(model, at, {
			{ "CocktailBar", 31, 2, 90, 1 }, { "RoundBooth", -31, -10, -90 }, { "RoundBooth", -31, 4, -90 }, { "RoundBooth", -31, 18, -90 },
			{ "RoundBooth", 16, -18, 180, 0.8 }, { "PottedPlant", -36, -24 }, { "PottedPlant", 36, -24 }, { "PottedPlant", 35, 24 },
		})
		for _, side in { -1, 1 } do
			local lamp = box(model, at, "ClubLight", Vector3.new(side * 18, 16.6, 4), Vector3.new(1.4, 1, 1.4), if side < 0 then pink else blue, NEON)
			local light = Instance.new("PointLight")
			light.Range, light.Brightness, light.Color = 34, 1.1, lamp.Color
			light.Parent = lamp
		end
		rope(town, frame, Vector3.new(9, 0, -41), Vector3.new(27, 0, -41))
		rope(town, frame, Vector3.new(9, 0, -36), Vector3.new(27, 0, -36))
	end

	local function boutique(xi: number, zi: number)
		local frame = block(xi, zi)
		planter(frame, -40, -40)
		planter(frame, 40, -40)
		local at = frame * CFrame.new(0, 0, 8)
		local blush, white, plum = rgb(240, 206, 200), rgb(250, 246, 240), rgb(130, 70, 100)
		local model = hall("MaisonOhm", at, Vector3.new(64, 15, 46), blush, rgb(226, 214, 200), white, 10, "MaisonOhmShell")
		nameplate(model, at, Vector3.new(0, 15.8, -24.3), Vector2.new(26, 2.6), "MAISON OHM", plum, rgb(255, 232, 214))
		disk(model, at, "Rug", Vector3.new(0, 0.3, 2), 0.08, 22, rgb(206, 150, 160), DECOR)
		-- dressed dummies on a round step in the middle
		disk(model, at, "Plinth", Vector3.new(0, 0.3, -7), 0.8, 11, white)
		disk(model, at, "PlinthTrim", Vector3.new(0, 0.3, -7), 0.35, 11.5, GOLD)
		for i, color in { rgb(150, 60, 90), NAVY, rgb(44, 104, 88) } do
			local a = i * math.pi * 2 / 3
			Meshes.place(model, "Mannequin", at * CFrame.new(math.sin(a) * 3, 1.1, -7 + math.cos(a) * 3) * CFrame.Angles(0, a + math.pi, 0), { tints = { Cloth = color } })
		end
		staff(model, at, "Shop assistant", Vector3.new(0, 0.3, 19.5))
		furnish(model, at, {
			{ "ReceptionDesk", 0, 15.5, 0, 0.8, { Wood = plum } }, { "ClothesRack", -24, -8, 90 }, { "ClothesRack", -24, 3, 90 }, { "ClothesRack", 24, -8, 90 }, { "ClothesRack", 24, 3, 90 },
			{ "ClothesRack", -16, -12, 0 }, { "ClothesRack", 16, -12, 0 }, { "SofaLong", 0, 7, 180, 0.8, { Cushion = rgb(206, 150, 160) } },
			{ "Mannequin", -28, -19, 180, 1, { Cloth = GOLD } }, { "Mannequin", -12, -19, 180 }, { "Mannequin", 12, -19, 180, 1, { Cloth = NAVY } }, { "Mannequin", 28, -19, 180, 1, { Cloth = rgb(60, 128, 130) } },
			{ "VaseStand", -29, 20 }, { "VaseStand", 29, 20 }, { "Armchair", -20, 14, -40, 1, { Cushion = plum } }, { "Armchair", 20, 14, 40, 1, { Cushion = plum } },
		})
		for _, dx in { -20, 0, 20 } do -- tall gold-framed mirrors
			box(model, at, "MirrorFrame", Vector3.new(dx, 2, 22), Vector3.new(6, 9, 0.4), GOLD)
			box(model, at, "Mirror", Vector3.new(dx, 2.4, 21.7), Vector3.new(5.2, 8.2, 0.2), rgb(196, 216, 226), { Reflectance = 0.45, CanCollide = false })
		end
		chandelier(model, at, 0, 15, -7, 1.1)
		chandelier(model, at, -20, 15, 0, 0.8)
		chandelier(model, at, 20, 15, 0, 0.8)
	end

	-- Clipped hedges, palms and sculptures round a small fountain.
	local function garden(xi: number, zi: number)
		local frame = block(xi, zi)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local lawn = box(town, frame, "Lawn", Vector3.new(sx * 24, 0, sz * 24), Vector3.new(36, 0.4, 36), Palette.Grass, { CastShadow = false })
				lawn:SetAttribute("Surface", "grass")
				hedge(frame * CFrame.new(sx * 24, 0.4, sz * 40.5), 34)
				hedge(frame * CFrame.new(sx * 40.5, 0.4, sz * 23) * CFrame.Angles(0, math.rad(90), 0), 32)
				hedge(frame * CFrame.new(sx * 26, 0.4, sz * 12), 22, 2.4)
				palm(town, (frame * CFrame.new(sx * 34, 0.4, sz * 34)).Position, 17 + sx * 2 + sz)
				Meshes.place(town, if sx == sz then "SculptureLoop" else "SculptureStack", frame * CFrame.new(sx * 24, 0.4, sz * 26) * CFrame.Angles(0, sx + sz, 0), { scale = Vector3.one * 1.3 })
				Meshes.place(town, "JouleTopiary", frame * CFrame.new(sx * 14, 0.4, sz * 34))
				Meshes.place(town, "JouleBench", frame * CFrame.new(sx * 16, 0, sz * 5) * CFrame.Angles(0, if sz > 0 then 0 else math.pi, 0))
			end
		end
		Fountains.build(kit, town, frame.Position, MARBLE)
	end

	-- A tower on its plaza: `asset` one of Tools.Towers' designs, stretched `tall`.
	local function tower(xi: number, zi: number, name: string, asset: string, tall: number, wall: Color3, accent: Color3)
		local frame = block(xi, zi)
		planter(frame, -38, -38)
		for _, dx in { -34, 34 } do
			hedge(frame * CFrame.new(dx, 0, 6) * CFrame.Angles(0, math.rad(90), 0), 48, 2.6)
			Meshes.place(town, "JouleBench", frame * CFrame.new(dx * 0.6, 0, -22) * CFrame.Angles(0, math.pi, 0))
		end
		local at = frame.Position + Vector3.new(0, 0, 10)
		local template = kit.buildingTemplate(asset)
		if template then
			local placed = kit.placeTemplate(town, template, at, Vector3.new(0, 0, -1), wall, name)
			for _, p in placed:GetChildren() do
				if p:IsA("BasePart") then
					p.Size *= Vector3.new(1, tall, 1)
					p.CFrame += Vector3.new(0, (p.Position.Y - at.Y) * (tall - 1), 0)
				end
			end
			local trim, lamp = placed:FindFirstChild("Accent"), placed:FindFirstChild("Lamp")
			if trim then
				trim.Color = accent
			end
			if lamp then
				lamp.Material = Enum.Material.SmoothPlastic
				CollectionService:AddTag(lamp, "StreetLight")
			end
		else
			kit.building(town, at, Vector3.new(50, 140 * tall, 56), wall, Vector3.new(0, 0, -1))
		end
		box(town, frame, "Carpet", Vector3.new(0, 0, -31), Vector3.new(9, 0.1, 26), accent:Lerp(Color3.new(), 0.35), DECOR)
		rope(town, frame, Vector3.new(-5.5, 0, -43), Vector3.new(-5.5, 0, -21))
		rope(town, frame, Vector3.new(5.5, 0, -43), Vector3.new(5.5, 0, -21))
	end

	-- Joule Heights' tennis court, fenced by hedges.
	local function tennis(xi: number, zi: number)
		local frame = plot(xi, zi)
		local lawn = box(town, frame, "Lawn", Vector3.zero, Vector3.new(86, 0.2, 86), Palette.Grass, { CastShadow = false })
		lawn:SetAttribute("Surface", "grass")
		box(town, frame, "CourtEdge", Vector3.new(0, 0, 6), Vector3.new(66, 0.3, 62), rgb(60, 112, 92), { CastShadow = false })
		box(town, frame, "Court", Vector3.new(0, 0, 6), Vector3.new(52, 0.4, 26), rgb(62, 104, 156), { CastShadow = false })
		local function line(x: number, z: number, sx: number, sz: number)
			box(town, frame, "CourtLine", Vector3.new(x, 0.4, 6 + z), Vector3.new(sx, 0.05, sz), Palette.LineWhite, DECOR)
		end
		for _, side in { -1, 1 } do
			line(side * 25.8, 0, 0.4, 26)
			line(0, side * 12.8, 52, 0.4)
			line(0, side * 9.6, 52, 0.4)
			line(side * 13, 0, 0.4, 19.2)
			box(town, frame, "NetPost", Vector3.new(0, 0.3, 6 + side * 14.5), Vector3.new(0.5, 3.8, 0.5), Palette.Roof)
			hedge(frame * CFrame.new(side * 40, 0.2, 6) * CFrame.Angles(0, math.rad(90), 0), 60, 4)
			Meshes.place(town, "JouleBench", frame * CFrame.new(side * 12, 0.3, -20) * CFrame.Angles(0, math.pi, 0))
			palm(town, (frame * CFrame.new(side * 22, 0.2, -32)).Position, 19 + side)
		end
		line(0, 0, 26, 0.4)
		box(town, frame, "Net", Vector3.new(0, 0.4, 6), Vector3.new(0.2, 3, 29), rgb(44, 48, 56), { Transparency = 0.35, CastShadow = false })
		box(town, frame, "NetTape", Vector3.new(0, 3.4, 6), Vector3.new(0.35, 0.4, 29), Palette.LineWhite, { CastShadow = false })
		hedge(frame * CFrame.new(0, 0.2, 40), 76, 4)
		for _, dx in { -30, 30 } do
			Meshes.place(town, "JouleLamp", frame * CFrame.new(dx, 0.3, -22), { light = { 40, 1.5, rgb(255, 240, 214) } })
		end
	end

	-- Which way round each shell was modeled: -1 has its drive and garage on the other side. (The rooms
	-- go in the shell, so they take its way round: the wrong one leaves its front standing on nothing.)
	local SHELL_SIDE = { VillaModern = 1, VillaTuscanEast = 1, VillaTuscan = -1, VillaDeco = -1 }

	-- A walled villa: lawn, hedges, a garage and drive, a two-story house you can walk into from
	-- the front, and a pool behind. `look` varies them.
	local function villa(xi: number, zi: number, look)
		local venue = look.venue
		local frame = plot(xi, zi)
		local m = SHELL_SIDE[look.shell]
		local lawn = box(town, frame, "Lawn", Vector3.zero, Vector3.new(86, 0.2, 86), Palette.Grass, { CastShadow = false })
		lawn:SetAttribute("Surface", "grass")
		-- walls and hedges, open at the drive and the path
		-- (`corner`: the side whose back corner the street curves round, where the wall cuts across)
		local cut = if look.corner then 17 else 0
		gardenWall(frame * CFrame.new(-(look.corner or 0) * cut / 2, 0, 42.4), 86 - cut, 5, look.wall)
		for _, side in { -1, 1 } do
			local short = if side == look.corner then cut else 0
			local along = CFrame.Angles(0, math.rad(90), 0)
			gardenWall(frame * CFrame.new(side * 42.4, 0, -short / 2) * along, 83.6 - short, 5, look.wall)
			hedge(frame * CFrame.new(side * 40.4, 0.2, 2 - short / 2) * along, 76 - short, 3.6)
			if short > 0 then
				gardenWall(frame * CFrame.new(side * (42.6 - cut / 2), 0, 42.6 - cut / 2) * CFrame.Angles(0, math.rad(side * 45), 0), cut * 1.42, 5, look.wall)
			end
		end
		for _, run in { { -42, -35 }, { -17, 4 }, { 12, 42 } } do
			local w, mid = run[2] - run[1], (run[1] + run[2]) / 2 * m
			gardenWall(frame * CFrame.new(mid, 0, -42.4), w, 4, look.wall)
			hedge(frame * CFrame.new(mid, 0.2, -40.2), w - 2, 3)
		end
		for _, dx in { -35, -17, 4, 12 } do
			Meshes.place(town, "GatePost", frame * CFrame.new(dx * m, 0, -42.4), { light = { 16, 1, rgb(255, 220, 170) } })
		end
		-- the drive, the garage and a car; the path to the door
		local drive = box(town, frame, "Drive", Vector3.new(-26 * m, 0, -23), Vector3.new(16, 0.3, 46), rgb(196, 186, 170), { CastShadow = false })
		drive:SetAttribute("Surface", "paved")
		box(town, frame, "Path", Vector3.new(8 * m, 0, -27), Vector3.new(7, 0.3, 38), PAVING, { CastShadow = false })
		-- (the shell has the garage, the porch and the upper floor)
		local shell = Meshes.place(town, look.shell, frame, { name = "VillaShell", tints = { Body = look.house }, light = { 24, 1, rgb(255, 220, 170) } })
		if shell then
			kit.nightWindows(shell)
		end
		if look.car then
			kit.displayCar(town, frame * CFrame.new(-29 * m, 0.3, -10), look.car, ({ "Kestrel", "Seraph", "Voltaic" })[(xi + zi) % 3 + 1])
		end
		-- the house
		local at = frame * CFrame.new(11 * m, 0.2, 10)
		local model = hall("Villa", at, Vector3.new(54, 12, 32), look.house, rgb(188, 150, 112), look.roof, 9)
		-- (v0.10 a house with no venue isn't worth robbing: no alarm, jewels or safe)
		if venue then
			alarm(model, at, venue, Vector3.new(16, 10, -16.4))
		end
		-- the living room: rug, sofa, TV, a jewel box on the dresser and the safe in the corner
		local walnut = rgb(80, 54, 38)
		box(model, at, "Rug", Vector3.new(0, 0.3, -2.6), Vector3.new(19, 0.08, 14), look.rug, DECOR)
		Meshes.place(model, "VillaLounge", at * CFrame.new(0, 0.3, -2.6), { tints = { Cushion = look.rug } })
		-- the bedroom behind a wall of its own, the kitchen along the back, and a table to eat at
		box(model, at, "InnerWall", Vector3.new(10.4 * m, 0.3, -6), Vector3.new(0.8, 11.6, 18), look.house:Lerp(look.rug, 0.18))
		painting(model, at * CFrame.new(9.9 * m, 0, -4) * CFrame.Angles(0, math.rad(90 * m), 0), nil, xi * 10 + zi)
		furnish(model, at, {
			{ "GrandBed", 16.4 * m, -6.5, -90 * m, 0.95, { Cushion = look.rug } }, { "KitchenSet", 2.6 * m, 11, 0, 0.8 },
			{ "DiningTable", -17 * m, 6, 45, 0.8, { Cushion = look.rug } }, { "Bookshelf", -25.4 * m, 10.4, -90 * m }, { "PottedPlant", -24 * m, -13.4 },
			{ "PottedPlant", 24.4 * m, -13.4 }, { "VaseStand", 15 * m, 13.4 }, { "Armchair", -10 * m, -9, 200, 0.9, { Cushion = look.rug } },
			{ "Armchair", 24 * m, 5, 60 * m, 0.9, { Cushion = look.rug } },
		})
		box(model, at, "BedroomRug", Vector3.new(19 * m, 0.3, -6.5), Vector3.new(13, 0.07, 11), look.rug:Lerp(MARBLE, 0.4), DECOR)
		chandelier(model, at, 0, 12, -4, 0.65)
		chandelier(model, at, 18 * m, 12, -6, 0.5)
		box(model, at, "TvStand", Vector3.new(-25 * m, 0.3, -2), Vector3.new(2, 2, 12), walnut)
		box(model, at, "Tv", Vector3.new(-25.6 * m, 3, -2), Vector3.new(0.4, 5, 10), rgb(20, 22, 28))
		box(model, at, "Dresser", Vector3.new(-12 * m, 0.3, 13.6), Vector3.new(9, 3.2, 2.6), rgb(110, 74, 50))
		if venue then
			local jewels = spot(model, at, "jewelbox", venue, Vector3.new(-12 * m, 3.5, 13.6), Vector3.new(2.6, 1, 1.6), rgb(96, 34, 60))
			for k = -1, 1 do
				box(jewels, at, "Loot", Vector3.new(-12 * m + k * 0.8, 4.5, 13.6), Vector3.new(0.5, 0.5, 0.5), ({ GOLD, rgb(120, 220, 232), rgb(236, 92, 110) })[k + 2], SHINY)
			end
			safe(model, at, venue, Vector3.new(22 * m, 0.3, 12.6))
		else
			Meshes.place(model, "VaseStand", at * CFrame.new(-12 * m, 0.3, 12.6))
		end
		-- the pool
		Meshes.place(town, "JoulePool", frame * CFrame.new(6 * m, 0, 34) * CFrame.Angles(0, if m < 0 then math.pi else 0, 0), { tints = { Cushion = look.rug } })
		box(town, frame, "PoolWater", Vector3.new(2 * m, 0.4, 34), Vector3.new(31.6, 0.3, 7.4), Palette.Water, { Transparency = 0.15, Reflectance = 0.1, CastShadow = false })
		-- planting
		for _, p in { { -10, -30, 19 }, { 31, -28, 23 }, { -34, 34, 18 } } do
			palm(town, (frame * CFrame.new(p[1] * m, 0.2, p[2])).Position, p[3])
		end
		for _, dx in { 2.4, 13.6 } do
			for k = 0, 2 do
				Meshes.place(town, "JouleTopiary", frame * CFrame.new(dx * m, 0.2, -34 + k * 8))
			end
		end
	end

	-- an arch over a street in from the north, and palms along it
	local function arch(x: number, z: number, name: string)
		local frame = CFrame.new(x, 0, z - 45)
		Meshes.place(town, "JouleArch", frame, { light = { 50, 1.5, rgb(255, 220, 170) } })
		for _, side in { -1, 1 } do
			for i = 0, 4 do
				palm(town, Vector3.new(x + side * 30, 0, z - 181 + i * 26), 20)
			end
		end
		local board = box(town, frame, "ArchSign", Vector3.new(0, 19.6, 0), Vector3.new(45, 7.6, 2.1), NAVY)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			kit.letterSign(board, face, Vector2.new(1000, 160), name, Enum.Font.GothamBlack, rgb(250, 218, 140), 0.2)
		end
	end

	-- (v0.10) Joule Heights' clubhouse: a pool on a deck with loungers and umbrellas, a little club
	-- room you can walk into at the front, hedges and palms.
	local function clubhouse(xi: number, zi: number)
		local frame = plot(xi, zi)
		local lawn = box(town, frame, "Lawn", Vector3.zero, Vector3.new(86, 0.2, 86), Palette.Grass, { CastShadow = false })
		lawn:SetAttribute("Surface", "grass")
		local deck = box(town, frame, "PoolDeck", Vector3.new(0, 0.2, 14), Vector3.new(66, 0.3, 42), PAVING, { CastShadow = false })
		deck:SetAttribute("Surface", "paved")
		box(town, frame, "PoolEdge", Vector3.new(0, 0.5, 14), Vector3.new(46, 0.35, 22), MARBLE, { CastShadow = false })
		box(town, frame, "PoolWater", Vector3.new(0, 0.6, 14), Vector3.new(43, 0.3, 19), Palette.Water, { Transparency = 0.15, Reflectance = 0.1, CastShadow = false })
		local stripes = { rgb(52, 110, 140), GOLD, rgb(196, 70, 60) }
		for i = -2, 2 do
			local x = i * 11
			box(town, frame, "Lounger", Vector3.new(x - 2, 0.5, 30), Vector3.new(3, 0.8, 6.5), MARBLE, DECOR)
			local back = box(town, frame, "LoungerBack", Vector3.new(x - 2, 1.1, 33.4), Vector3.new(3, 0.4, 2.6), MARBLE, DECOR)
			back.CFrame *= CFrame.Angles(math.rad(-40), 0, 0)
			if i % 2 == 0 then
				box(town, frame, "UmbrellaPole", Vector3.new(x + 3, 0.5, 31), Vector3.new(0.3, 7.5, 0.3), MARBLE, DECOR)
				box(town, frame, "Umbrella", Vector3.new(x + 3, 7.6, 31), Vector3.new(7, 0.4, 7), stripes[(i / 2) + 2], DECOR)
			end
		end
		-- the club room at the front
		local at = frame * CFrame.new(0, 0.2, -23)
		local room = hall("HeightsClub", at, Vector3.new(40, 11, 18), MARBLE, rgb(188, 150, 112), NAVY, 8)
		furnish(room, at, {
			{ "VillaLounge", 0, 1, 0, 0.85, { Cushion = rgb(52, 110, 140) } }, { "PottedPlant", -17, -6 }, { "PottedPlant", 17, -6 },
			{ "Bookshelf", -18.4, 5, -90 }, { "Armchair", 14, 3, 60, 0.9, { Cushion = GOLD } },
		})
		chandelier(room, at, 0, 11, 0, 0.55)
		local board = box(town, at, "ClubSign", Vector3.new(0, 11.2, -9.4), Vector3.new(22, 2.6, 0.3), NAVY, DECOR)
		kit.letterSign(board, Enum.NormalId.Front, Vector2.new(440, 52), "HEIGHTS CLUB", Enum.Font.GothamBlack, rgb(250, 218, 140), 0.2)
		for _, side in { -1, 1 } do
			hedge(frame * CFrame.new(side * 40.4, 0.2, 6) * CFrame.Angles(0, math.rad(90), 0), 70, 4)
			palm(town, (frame * CFrame.new(side * 30, 0.2, -36)).Position, 20)
			palm(town, (frame * CFrame.new(side * 36, 0.2, 38)).Position, 18)
			Meshes.place(town, "JouleLamp", frame * CFrame.new(side * 26, 0.3, -6), { light = { 32, 1.5, rgb(255, 230, 196) } })
		end
		hedge(frame * CFrame.new(0, 0.2, 40.4), 76, 4)
	end

	-- (v0.10) The wall round Joule Heights, its gate (two leaves tagged AutoGate that slide apart for a
	-- car or a walker: WorldService), the gatehouse, and the beach paths.
	local function perimeter()
		local stone = rgb(224, 206, 178)
		local function wall(a: Vector3, b: Vector3)
			local mid, length = (a + b) / 2, (b - a).Magnitude
			if length > 1 then
				gardenWall(CFrame.lookAt(mid, mid + (b - a).Unit) * CFrame.Angles(0, math.rad(90), 0), length, 8, stone)
			end
		end
		local nw, ne = Vector3.new(WALL_W, 0, WALL_N), Vector3.new(WALL_E, 0, WALL_N)
		local sw, se = Vector3.new(WALL_W, 0, WALL_S), Vector3.new(WALL_E, 0, WALL_S)
		-- the north wall, up to the middle of the arch's legs (21 to 29 either side of the road)
		wall(nw, Vector3.new(GATE_X - 25, 0, WALL_N))
		wall(Vector3.new(GATE_X + 25, 0, WALL_N), ne)
		wall(nw, sw)
		wall(ne, se)
		-- the south wall, open at the ends of the cul-de-sacs for the paths down to the sand
		local from = WALL_W
		for _, x in CUL_DE_SACS do
			wall(Vector3.new(from, 0, WALL_S), Vector3.new(x - 6, 0, WALL_S))
			from = x + 6
			local path = box(town, CFrame.new(x, 0, WALL_S), "BeachPath", Vector3.new(0, 0.1, 22), Vector3.new(8, 0.3, 44), PAVING, { CastShadow = false })
			path:SetAttribute("Surface", "paved")
		end
		wall(Vector3.new(from, 0, WALL_S), se)
		-- The gate: two tall iron leaves that fill the whole opening, rising to the middle, their outer
		-- ends behind the arch's legs so no edge shows. They run along a track inside the wall, behind
		-- the legs and the wall, and open for anyone who comes up, driving or on foot (WorldService).
		local GATE_Z, HALF, OVERLAP = WALL_N + 5.4, 21, 1.8
		local LEAF = HALF + OVERLAP
		local iron, ironLight = rgb(38, 42, 54), rgb(58, 64, 80)
		box(town, CFrame.new(GATE_X, 0, GATE_Z), "GateTrack", Vector3.zero, Vector3.new(LEAF * 4 - 1, 0.5, 0.36), rgb(70, 74, 82), DECOR)
		-- how tall the gate is `x` from the middle
		local function crest(x: number): number
			return 10.4 + 4.6 * (1 - (x / LEAF) ^ 2)
		end
		for _, side in { -1, 1 } do
			-- (what stops you is one plain pane; everything seen is fixed to it)
			local leaf = box(town, CFrame.new(GATE_X + side * LEAF / 2, 0, GATE_Z), "GateLeaf", Vector3.new(0, 0.6, 0), Vector3.new(LEAF - 0.1, 10.4, 0.6), iron, { Transparency = 1, CastShadow = false })
			leaf:SetAttribute("Open", Vector3.new(side * (LEAF - 0.6), 0, 0))
			CollectionService:AddTag(leaf, Config.Tags.AutoGate or "AutoGate")
			local function fix(p: BasePart): BasePart
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = leaf, p
				weld.Parent = p
				p.Anchored = false
				p.Massless = true
				return p
			end
			-- `x` from the middle of the opening, always outward
			local function piece(name: string, x: number, y: number, size: Vector3, color: Color3, props)
				return fix(box(town, CFrame.new(GATE_X + side * x, 0, GATE_Z), name, Vector3.new(0, y, 0), size, color, props or DECOR))
			end
			local middle = LEAF / 2
			piece("GateRail", middle, 0.6, Vector3.new(LEAF - 0.3, 0.7, 0.8), iron)
			piece("GatePanel", middle, 1.3, Vector3.new(LEAF - 1.4, 2.7, 0.3), NAVY)
			piece("GateRail", middle, 4, Vector3.new(LEAF - 0.3, 0.4, 0.9), GOLD)
			piece("GateRail", middle, 8.4, Vector3.new(LEAF - 0.3, 0.4, 0.7), iron)
			for k = 0, 3 do -- raised panels along the foot
				piece("GatePanel", 3.6 + k * 5.2, 1.65, Vector3.new(4.2, 2, 0.5), ironLight)
			end
			piece("GateStile", 0.45, 0.6, Vector3.new(0.7, crest(0) - 0.6, 0.9), iron)
			piece("GateStile", LEAF - 0.45, 0.6, Vector3.new(0.7, crest(LEAF) - 0.6, 0.9), iron)
			for k = 1, 12 do -- the bars, each with a gold point standing over the top rail
				local x = 0.45 + k * (LEAF - 0.9) / 13
				local top = crest(x)
				piece("GateBar", x, 4.4, Vector3.new(0.3, top - 4.4, 0.3), iron)
				local point = piece("GatePoint", x, top + 0.45, Vector3.new(0.55, 0.55, 0.55), GOLD)
				point.CFrame *= CFrame.Angles(0, 0, math.rad(45))
			end
			for k = 0, 6 do -- the top rail, in seven straight lengths
				local x0, x1 = k * LEAF / 7, (k + 1) * LEAF / 7
				local a = Vector3.new(GATE_X + side * x0, crest(x0), GATE_Z)
				local b = Vector3.new(GATE_X + side * x1, crest(x1), GATE_Z)
				fix(part(town, { Name = "GateCrest", Size = Vector3.new(0.7, 0.5, (b - a).Magnitude + 0.1), CFrame = CFrame.lookAt((a + b) / 2, b), Color = GOLD, CanCollide = false, CastShadow = false }))
			end
			-- a round crest on each leaf, the arch's jewel in the middle of it
			for i, ring in { { 5.4, 0.7, GOLD }, { 4.6, 0.9, NAVY } } do
				fix(part(town, { Name = "GateMedal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(ring[2], ring[1], ring[1]), CFrame = CFrame.new(GATE_X + side * middle, 8.6, GATE_Z) * CFrame.Angles(0, math.rad(90), 0), Color = ring[3], CanCollide = false, CastShadow = i == 1 }))
			end
			local jewel = piece("GateJewel", middle, 7.6, Vector3.new(2, 2, 1.1), rgb(120, 222, 236))
			jewel.CFrame *= CFrame.Angles(0, 0, math.rad(45))
		end
		-- the gatehouse just inside, east of the gate and clear of its open leaf: a window on the road
		-- and one to the front, under a wide flat roof
		local house = CFrame.new(GATE_X + 53, 0, WALL_N + 12)
		box(town, house, "Gatehouse", Vector3.new(0, 0.2, 0), Vector3.new(10, 9, 10), MARBLE)
		box(town, house, "GatehouseFoot", Vector3.new(0, 0.2, 0), Vector3.new(10.6, 1.2, 10.6), stone)
		box(town, house, "GatehouseTrim", Vector3.new(0, 8.6, 0), Vector3.new(10.7, 0.5, 10.7), GOLD, DECOR)
		box(town, house, "GatehouseRoof", Vector3.new(0, 9.2, 0), Vector3.new(13, 0.8, 13), NAVY)
		for _, turn in { 0, 90 } do
			local face = house * CFrame.Angles(0, math.rad(turn), 0)
			box(town, face, "GatehouseFrame", Vector3.new(0, 3.1, -5.05), Vector3.new(7.8, 4.4, 0.3), NAVY, DECOR)
			box(town, face, "GatehouseGlass", Vector3.new(0, 3.5, -5.15), Vector3.new(7, 3.6, 0.3), rgb(120, 168, 190), { Reflectance = 0.15, CanCollide = false, CastShadow = false })
			box(town, face, "GatehouseFrame", Vector3.new(0, 3.5, -5.25), Vector3.new(0.3, 3.6, 0.3), NAVY, DECOR)
		end
		-- palms inside the wall, all round
		for x = WALL_W + 30, WALL_E - 30, 60 do
			palm(town, Vector3.new(x, 0, WALL_S - 12), 18 + (x % 3))
		end
		for z = WALL_N + 40, WALL_S - 30, 70 do
			palm(town, Vector3.new(WALL_W + 12, 0, z), 18)
			palm(town, Vector3.new(WALL_E - 12, 0, z), 19)
		end
	end

	-- (v0.10) A turning circle at the end of each cul-de-sac, with a planted island.
	local function culDeSacs()
		for _, x in CUL_DE_SACS do
			local at = Vector3.new(x, 0, VZ[#VZ] + 52)
			local disc = part(town, {
				Name = "TurningCircle",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.4, 56, 56),
				CFrame = CFrame.new(at + Vector3.new(0, 0.21, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Palette.Asphalt,
				CastShadow = false,
			})
			disc:SetAttribute("Surface", "paved")
			part(town, {
				Name = "IslandCurb",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1, 15, 15),
				CFrame = CFrame.new(at + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Palette.Curb,
			})
			part(town, {
				Name = "Island",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.2, 13.6, 13.6),
				CFrame = CFrame.new(at + Vector3.new(0, 1.25, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Palette.Grass,
				CastShadow = false,
			})
			palm(town, at + Vector3.new(0, 1.3, 0), 20)
			for _, dx in { -34, 34 } do
				Meshes.place(town, "JouleLamp", CFrame.new(at + Vector3.new(dx, 0, 0)), { light = { 32, 1.5, rgb(255, 230, 196) } })
			end
		end
	end

	local function heights()
		perimeter()
		local slate, sand, plum, teal = rgb(70, 76, 88), rgb(150, 106, 78), rgb(96, 60, 84), rgb(52, 96, 106)
		local stone = rgb(224, 206, 178)
		tennis(1, 1)
		clubhouse(5, 1)
		task.wait()
		villa(2, 1, { venue = "Villa Ampere", shell = "VillaModern", wall = MARBLE, house = rgb(242, 238, 230), roof = slate, rug = rgb(52, 110, 140), car = rgb(24, 26, 32) })
		villa(4, 1, { venue = "Villa Faraday", shell = "VillaTuscanEast", wall = MARBLE, house = rgb(226, 232, 236), roof = teal, rug = rgb(40, 120, 120) })
		villa(1, 2, { venue = "Villa Volta", shell = "VillaTuscan", wall = stone, house = rgb(234, 214, 182), roof = sand, rug = rgb(170, 70, 60), car = GOLD })
		villa(2, 2, { venue = "Villa Tesla", shell = "VillaDeco", wall = rgb(214, 206, 214), house = rgb(240, 228, 232), roof = plum, rug = rgb(130, 70, 120), car = rgb(196, 30, 44) })
		task.wait()
		-- (its drive is the Joule Heights dropoff, so no car on it)
		villa(4, 2, { venue = "Villa Curie", shell = "VillaModern", wall = MARBLE, house = rgb(244, 242, 236), roof = rgb(40, 44, 54), rug = rgb(190, 150, 70) })
		villa(2, 3, { venue = "Villa Franklin", shell = "VillaTuscan", wall = stone, house = rgb(240, 222, 196), roof = sand, rug = rgb(80, 110, 70), car = rgb(52, 96, 106) })
		villa(4, 3, { venue = "Villa Edison", shell = "VillaModern", wall = MARBLE, house = rgb(232, 234, 238), roof = slate, rug = rgb(150, 90, 60), car = rgb(236, 236, 240) })
		task.wait()
		-- the neighbors: lived in, nothing worth taking
		villa(3, 1, { shell = "VillaTuscanEast", wall = stone, house = rgb(246, 226, 200), roof = rgb(170, 84, 60), rug = rgb(120, 90, 60), car = rgb(90, 120, 190) })
		villa(3, 2, { shell = "VillaDeco", wall = rgb(206, 220, 214), house = rgb(226, 240, 234), roof = teal, rug = rgb(60, 130, 120) })
		villa(5, 2, { shell = "VillaModern", wall = MARBLE, house = rgb(236, 230, 220), roof = rgb(96, 70, 52), rug = rgb(170, 120, 60), car = rgb(240, 240, 236) })
		task.wait()
		villa(1, 3, { shell = "VillaTuscanEast", wall = stone, house = rgb(238, 218, 206), roof = rgb(150, 70, 70), rug = rgb(150, 60, 70), corner = -1, car = rgb(60, 140, 90) })
		villa(3, 3, { shell = "VillaModern", wall = MARBLE, house = rgb(220, 232, 240), roof = rgb(50, 90, 130), rug = rgb(40, 90, 150) })
		villa(5, 3, { shell = "VillaDeco", wall = rgb(230, 214, 222), house = rgb(246, 232, 238), roof = plum, rug = rgb(150, 80, 120), corner = 1, car = rgb(30, 30, 34) })
		culDeSacs()
		-- lamps on two corners of every block
		for xi = 1, #VX - 1 do
			for zi = 1, #VZ - 1 do
				local first = if xi == 1 and zi == 1 then 38 else 20
				local last = if xi == #VX - 1 and zi == #VZ - 1 then 38 else 20
				for _, at in { Vector3.new(VX[xi] + first, TOP, VZ[zi] + 20), Vector3.new(VX[xi + 1] - last, TOP, VZ[zi + 1] - 20) } do
					Meshes.place(town, "JouleLamp", CFrame.new(at), { light = { 32, 1.5, rgb(255, 230, 196) } })
				end
			end
		end
		arch(GATE_X, VZ[1], "JOULE HEIGHTS")
		-- the boulevard from the town, a lamp and a palm either side every 62 studs
		for i = 0, 5 do
			local x = X[#X] + 62 + i * 62
			for _, side in { -1, 1 } do
				palm(town, Vector3.new(x + 26, 0, BOULEVARD + side * 27), 18 + i % 3)
				Meshes.place(town, "JouleLamp", CFrame.new(x, 0, BOULEVARD + side * 23), { light = { 32, 1.5, rgb(255, 230, 196) } })
			end
		end
	end

	-- Blocks of apartments or shops: two rows back to back, the front one facing -Z and the back one
	-- +Z, with a planted passage between. Each row is { template, wall color, ... } from west to east.
	local function rows(xi: number, zi: number, front, back)
		local frame = block(xi, zi)
		for i, row in { front, back } do
			local side = if i == 1 then -1 else 1
			local count = #row / 2
			local w = 88 / count
			for k = 1, count do
				local template = kit.buildingTemplate(row[k * 2 - 1])
				if template then
					local at = frame.Position + Vector3.new((k - (count + 1) / 2) * w, 0, side * 24.5)
					local placed = kit.placeTemplate(town, template, at, Vector3.new(0, 0, side), row[k * 2], "Building")
					local size = template:GetExtentsSize()
					placed:ScaleTo(placed:GetScale() * math.min((w - 3) / size.X, 39 / size.Z))
					-- (the scaling is about its pivot, so set it back down on the sidewalk)
					local cf, now = placed:GetBoundingBox()
					placed:PivotTo(placed:GetPivot() + Vector3.new(at.X - cf.X, at.Y - (cf.Y - now.Y / 2), at.Z - cf.Z))
				end
			end
		end
		for _, dx in { -36, -12, 12, 36 } do
			Meshes.place(town, "JouleTopiary", frame * CFrame.new(dx, 0, 0))
		end
	end

	-- A reading room under the vault's dome.
	local function library(xi: number, zi: number)
		local frame = block(xi, zi)
		planter(frame, -42, -40)
		planter(frame, 42, -40)
		local at = frame * CFrame.new(0, 0, 14)
		local model = hall("JouleLibrary", at, Vector3.new(80, 20, 56), rgb(232, 224, 206), rgb(150, 108, 76), rgb(190, 180, 158), nil, "CrownVaultShell")
		nameplate(model, at, Vector3.new(0, 18.3, -35.8), Vector2.new(44, 2), "JOULE LIBRARY", rgb(40, 60, 54), rgb(250, 218, 140))
		staff(model, at, "Librarian", Vector3.new(0, 0.3, 19))
		box(model, at, "Carpet", Vector3.new(0, 0.3, -6), Vector3.new(12, 0.08, 38), rgb(44, 92, 78), DECOR)
		local things = { { "ReceptionDesk", 0, 15, 0, 0.8 }, { "PottedPlant", -36, -24 }, { "PottedPlant", 36, -24 }, { "VaseStand", -12, 24 }, { "VaseStand", 12, 24 } }
		for _, side in { -1, 1 } do
			for i = 0, 4 do
				table.insert(things, { "Bookshelf", side * 38.4, -15 + i * 8.6, side * 90 })
			end
			for i = 0, 2 do
				table.insert(things, { "Bookshelf", side * (19 + i * 8.2), 26.6 })
			end
			for _, dz in { -14, 0 } do
				Interiors.readingTable(model, at * CFrame.new(side * 20, 0.3, dz), rgb(44, 92, 78))
			end
			table.insert(things, { "Armchair", side * 30, 15, side * 35, 1, { Cushion = rgb(120, 60, 50) } })
		end
		furnish(model, at, things)
		chandelier(model, at, 0, 20, -8, 1.5)
		chandelier(model, at, -22, 20, -5, 1)
		chandelier(model, at, 22, 20, -5, 1)
	end

	---------------------------------------------------------------------------------------------
	-- The seafront
	---------------------------------------------------------------------------------------------

	-- Between the last streets and the beach: grass with a path on from every street end, and a paved
	-- promenade along the fence.
	local WALK = 40 -- how wide the promenade is
	local function seafront()
		local x0, x1, z1 = FENCE[1] + 2, FENCE[3] - 2, FENCE[4] - 2
		local west, south = X[1] - 19, Z[#Z] + 19
		local function pave(ax: number, az: number, bx: number, bz: number)
			box(town, CFrame.new((ax + bx) / 2, 0, (az + bz) / 2), "Promenade", Vector3.new(0, -1, 0), Vector3.new(bx - ax, 1.8, bz - az), PAVING, { CastShadow = false })
		end
		pave(x0, FENCE[2] + 2, x0 + WALK, z1)
		pave(x0 + WALK, z1 - WALK, x1, z1)
		-- a darker band down the middle of it
		local band = rgb(196, 178, 150)
		local mid = WALK / 2
		box(town, CFrame.new(x0 + mid, 0, (FENCE[2] + z1 - mid) / 2), "PromenadeBand", Vector3.new(0, 0.8, 0), Vector3.new(8, 0.06, z1 - mid - FENCE[2] - 4), band, DECOR)
		box(town, CFrame.new((x0 + mid + x1) / 2, 0, z1 - mid), "PromenadeBand", Vector3.new(0, 0.8, 0), Vector3.new(x1 - x0 - mid, 0.07, 8), band, DECOR)
		for zi = 2, #Z - 1 do
			pave(x0 + WALK, Z[zi] - 7, west, Z[zi] + 7)
		end
		for xi = 2, #X - 1 do
			pave(X[xi] - 7, south, X[xi] + 7, z1 - WALK)
		end

		-- lamps, benches looking out to sea and palms down the promenade
		local function furniture(at: CFrame, i: number)
			-- (the frame's -Z is out to sea)
			if i % 2 == 0 then
				Meshes.place(town, "JouleLamp", at * CFrame.new(0, 0.8, 16), { light = { 34, 1.5, rgb(255, 230, 196) } })
			else
				Meshes.place(town, "JouleBench", at * CFrame.new(0, 0.8, -12))
				Meshes.place(town, "JoulePlanter", at * CFrame.new(0, 0.8, 15))
				palm(town, (at * CFrame.new(0, 2.4, 15)).Position, 18 + i % 3)
			end
		end
		for i = 0, 28 do
			furniture(CFrame.new(x0 + mid, 0, FENCE[2] + 30 + i * 32) * CFrame.Angles(0, math.rad(90), 0), i)
		end
		for i = 0, 27 do
			furniture(CFrame.new(x0 + 60 + i * 32.5, 0, z1 - mid) * CFrame.Angles(0, math.pi, 0), i)
		end

		-- the lawns: a hedge on the street side, palms, and something different in the middle of each
		local function lawn(at: CFrame, i: number)
			hedge(at * CFrame.new(0, 0, 36), 92)
			for _, side in { -1, 1 } do
				palm(town, (at * CFrame.new(side * 42, 0, 14)).Position, 19 + side + i % 2)
				palm(town, (at * CFrame.new(side * 38, 0, -22)).Position, 18 - side)
				Meshes.place(town, "JouleTopiary", at * CFrame.new(side * 18, 0, 26))
			end
			if i % 3 == 0 then
				disk(town, at, "Plinth", Vector3.new(0, 0, 0), 0.8, 26, MARBLE)
				Meshes.place(town, "SculptureLoop", at * CFrame.new(0, 0.8, 0), { scale = Vector3.one * 2 })
			elseif i % 3 == 1 then
				for k = 0, 3 do
					hedge(at * CFrame.Angles(0, k * math.pi / 2, 0) * CFrame.new(0, 0, 16), 20, 2.4)
				end
				palm(town, at.Position, 22)
			else
				disk(town, at, "Plinth", Vector3.new(0, 0, 0), 0.8, 26, MARBLE)
				Meshes.place(town, "SculptureStack", at * CFrame.new(0, 0.8, 0), { scale = Vector3.one * 2 })
			end
		end
		local lx, lz = (x0 + WALK + west) / 2, (south + z1 - WALK) / 2
		for zi = 1, #Z - 1 do
			lawn(CFrame.new(lx, 0, (Z[zi] + Z[zi + 1]) / 2) * CFrame.Angles(0, math.rad(90), 0), zi)
		end
		for xi = 1, #X - 1 do
			if xi ~= 3 then -- (the beach club's)
				lawn(CFrame.new((X[xi] + X[xi + 1]) / 2, 0, lz) * CFrame.Angles(0, math.pi, 0), xi + 1)
			end
		end

		-- the beach club: a low white bar with a pool in front, open toward the sea
		local club3 = CFrame.new((X[3] + X[4]) / 2, 0, lz) * CFrame.Angles(0, math.pi, 0)
		box(town, club3, "ClubDeck", Vector3.new(0, -1, 0), Vector3.new(112, 1.8, 102), rgb(206, 176, 136), { CastShadow = false })
		local at = club3 * CFrame.new(0, 0.8, 28)
		local blue = rgb(60, 128, 150)
		local model = hall("TidewaterClub", at, Vector3.new(84, 13, 36), rgb(246, 242, 234), rgb(206, 176, 136), blue, 16)
		box(model, at, "Awning", Vector3.new(0, 12.2, -22), Vector3.new(88, 0.8, 9), blue)
		for _, dx in { -42, -14, 14, 42 } do
			disk(model, at, "AwningPost", Vector3.new(dx, 0, -25.5), 12.2, 0.9, rgb(246, 242, 234))
		end
		nameplate(model, at, Vector3.new(0, 13.2, -24), Vector2.new(36, 3.4), "TIDEWATER CLUB", blue, rgb(255, 246, 224))
		staff(model, at, "Host", Vector3.new(-9, 0.3, -12))
		local sea = { Cushion = blue }
		furnish(model, at, {
			{ "CocktailBar", 0, 11, 0, 0.9 }, { "DiningTable", -30, -7, 20, 0.9, sea }, { "DiningTable", -18, 0, 45, 0.9, sea }, { "DiningTable", 18, 0, 45, 0.9, sea },
			{ "DiningTable", 30, -7, 20, 0.9, sea }, { "RoundBooth", -33, 10, -45, 0.8, sea }, { "RoundBooth", 33, 10, 45, 0.8, sea }, { "PottedPlant", -39, -15 }, { "PottedPlant", 39, -15 },
		})
		for _, s in { -1, 1 } do
			box(town, club3, "PoolRim", Vector3.new(0, 0.8, -22 + s * 13), Vector3.new(60, 0.9, 2), MARBLE)
			box(town, club3, "PoolRim", Vector3.new(s * 29, 0.8, -22), Vector3.new(2, 0.9, 24), MARBLE)
		end
		box(town, club3, "PoolWater", Vector3.new(0, 0.8, -22), Vector3.new(56, 0.6, 24), Palette.Water, { Transparency = 0.15, Reflectance = 0.1, CastShadow = false })
		for _, side in { -1, 1 } do
			for _, dz in { -38, -24, -10 } do -- parasols and loungers
				local here = club3 * CFrame.new(side * 42, 0.8, dz)
				disk(town, here, "ParasolPole", Vector3.zero, 8, 0.4, MARBLE)
				disk(town, here, "Parasol", Vector3.new(0, 7.6, 0), 0.5, 10, if dz == -24 then rgb(250, 244, 230) else blue, { CanCollide = false })
				for _, dx in { -3.4, 3.4 } do
					box(town, here, "Lounger", Vector3.new(dx, 0.5, 0), Vector3.new(2.6, 0.5, 7), rgb(250, 246, 238))
					box(town, here * CFrame.new(dx, 1, 2.6) * CFrame.Angles(math.rad(35), 0, 0), "LoungerBack", Vector3.new(0, 0, 0.6), Vector3.new(2.6, 0.4, 2.8), rgb(250, 246, 238), DECOR)
				end
			end
			palm(town, (club3 * CFrame.new(side * 50, 0.8, -44)).Position, 20)
		end
	end

	-- The beach comes right up to the fence: sand for grass from there to the shore, narrowing to
	-- nothing a little way past the town's corners.
	local function sand()
		local terrain = workspace.Terrain
		local STRIP = 16
		local function turn(ax: number, az: number, bx: number, bz: number)
			local region = Region3.new(Vector3.new(ax, -12, az), Vector3.new(bx, 12, bz)):ExpandToGrid(4)
			terrain:ReplaceMaterial(region, 4, kit.groundMaterial, Enum.Material.Sand)
		end
		-- (past the beach's own edge both ways; what's already sand stays as it is)
		local west, south = -4260, FENCE[4] + 216
		for z = FENCE[2] - 160, south - STRIP, STRIP do
			local past = math.max(0, FENCE[2] - z)
			local x = FENCE[1] - (if past > 0 then past * 0.8 + math.noise(z / 40, 1.5) * 10 else 0)
			turn(west, z, math.min(x, FENCE[1]), z + STRIP)
		end
		for x = FENCE[1], FENCE[3] + 320, STRIP do
			local past = math.max(0, x - FENCE[3])
			local z = FENCE[4] + (if past > 0 then past * 0.5 + math.noise(x / 40, 7.5) * 10 else 0)
			turn(x, math.max(z, FENCE[4]), x + STRIP, south)
		end
	end

	---------------------------------------------------------------------------------------------
	-- The fence
	---------------------------------------------------------------------------------------------

	-- Dark railings between marble posts on a low marble wall. Open where the streets and the paths to
	-- the beach go through, with a taller post either side.
	local function fence()
		local x0, z0, x1, z1 = FENCE[1], FENCE[2], FENCE[3], FENCE[4]
		local iron = rgb(38, 46, 66)
		local function post(at: Vector3, tall: boolean?)
			local frame = CFrame.new(at)
			local w, h = if tall then 3.4 else 2.2, if tall then 10 else 7.4
			box(town, frame, "FencePost", Vector3.new(0, -1, 0), Vector3.new(w, h + 1, w), MARBLE)
			box(town, frame, "FenceCap", Vector3.new(0, h, 0), Vector3.new(w + 0.8, 0.6, w + 0.8), if tall then GOLD else PAVING, { CastShadow = false })
			if tall then
				local globe = box(town, frame, "FenceLamp", Vector3.new(0, h + 0.6, 0), Vector3.one * 2.4, rgb(255, 236, 206), { Shape = Enum.PartType.Ball, CastShadow = false })
				nightLight(globe, 30, 1.2, rgb(255, 230, 196))
			end
		end
		-- from `a` to `b`; `gaps`: { distance from a, half width }, in order
		local function side(a: Vector3, b: Vector3, gaps)
			local length = (b - a).Magnitude
			local along = CFrame.lookAt(a, b)
			local from = 0
			local function run(s0: number, s1: number, openStart: boolean, openEnd: boolean)
				local count = math.max(1, math.round((s1 - s0) / 22))
				local bay = (s1 - s0) / count
				for i = 0, count - 1 do
					local frame = along * CFrame.new(0, 0, -(s0 + (i + 0.5) * bay))
					post((along * CFrame.new(0, 0, -(s0 + i * bay))).Position, i == 0 and openStart)
					box(town, frame, "FenceWall", Vector3.new(0, -1, 0), Vector3.new(1.2, 2.6, bay), MARBLE, { CastShadow = false })
					for _, y in { 2.3, 6 } do
						box(town, frame, "FenceRail", Vector3.new(0, y, 0), Vector3.new(0.5, 0.4, bay), iron, { CastShadow = false })
					end
					local bars = math.round(bay / 2.4)
					for k = 1, bars - 1 do
						box(town, frame, "FenceBar", Vector3.new(0, 1.6, (k / bars - 0.5) * bay), Vector3.new(0.3, 5.2, 0.3), iron, DECOR)
					end
				end
				if openEnd then
					post((along * CFrame.new(0, 0, -s1)).Position, true)
				end
			end
			for i, gap in gaps do
				run(from, gap[1] - gap[2], i > 1, true)
				from = gap[1] + gap[2]
			end
			run(from, length, #gaps > 0, false)
			task.wait()
		end
		local nw, ne, se, sw = Vector3.new(x0, 0, z0), Vector3.new(x1, 0, z0), Vector3.new(x1, 0, z1), Vector3.new(x0, 0, z1)
		side(nw, ne, { { X[AVENUE] - x0, 30 } }) -- the arch
		side(ne, se, { { Z[2] - z0, 24 } }) -- the street to Joule Heights
		side(se, sw, { { x1 - X[5], 8 }, { x1 - X[3], 8 } }) -- the beach
		side(sw, nw, { { z1 - Z[5], 8 }, { z1 - Z[3], 8 } })
	end

	kit.withRng(7300, function()
		if heightsOnly then
			return
		end
		arch(X[AVENUE], Z[1], "JOULE JUNCTION")
		jeweler(2, 1)
		vault(3, 1)
		gallery(4, 1)
		hotel(5, 1)
		-- (v0.10 Joule Exotics moved off the busy front row, to the back by the promenade)
		showroom(3, 6)
		task.wait()
		tower(2, 2, "AmpereHouse", "TowerSlant", 0.9, rgb(226, 232, 236), rgb(98, 164, 144))
		casino(3, 2)
		square(4, 2)
		restaurant(5, 2)
		tower(6, 2, "JouleTower", "TowerTwist", 1.12, rgb(240, 232, 214), GOLD)
		task.wait()
		boutique(2, 3)
		tower(3, 3, "CoulombPlace", "TowerTerrace", 0.92, rgb(236, 220, 200), rgb(188, 116, 82))
		club(4, 3)
		garden(5, 3)
		tower(6, 3, "FaradayHouse", "TowerCopper", 0.9, rgb(206, 186, 156), rgb(98, 164, 144))
		task.wait()
		-- the new streets toward the sea
		local cream, stone, blush, sage, mist = rgb(240, 230, 210), rgb(214, 206, 192), rgb(232, 206, 192), rgb(204, 214, 198), rgb(206, 216, 226)
		local copper = rgb(188, 116, 82)
		rows(1, 2, { "Midrise", cream, "Office", mist }, { "Midrise", sage, "Midrise", blush })
		tower(1, 1, "HenryHouse", "TowerDrum", 0.8, rgb(232, 226, 214), copper)
		garden(1, 3)
		task.wait()
		rows(1, 4, { "Office", stone, "Midrise", cream }, { "Midrise", mist, "Midrise", sage })
		rows(2, 4, { "Shop", blush, "ShopTall", cream, "Shop", sage }, { "ShopTall", mist, "Shop", cream, "ShopTall", blush })
		tower(3, 4, "OhmTower", "TowerFins", 1, rgb(222, 230, 236), GOLD)
		library(4, 4)
		rows(5, 4, { "Midrise", sage, "Midrise", cream }, { "Office", blush, "Midrise", stone })
		rows(6, 4, { "ShopTall", cream, "Shop", mist, "ShopTall", stone }, { "Shop", sage, "ShopTall", blush, "Shop", cream })
		task.wait()
		rows(1, 5, { "ShopTall", sage, "Shop", cream, "ShopTall", blush }, { "Shop", mist, "ShopTall", stone, "Shop", cream })
		tower(1, 6, "GalvaniTowers", "TowerTwin", 0.85, rgb(240, 232, 214), rgb(98, 164, 144))
		rows(3, 5, { "Midrise", blush, "Office", cream }, { "Office", sage, "Midrise", mist })
		garden(4, 5)
		tower(5, 5, "HertzHouse", "TowerSlant", 1.05, rgb(236, 220, 200), copper)
		rows(6, 5, { "ShopTall", stone, "Shop", blush, "ShopTall", mist }, { "Shop", cream, "Shop", sage, "Shop", blush })
		task.wait()
		rows(2, 5, { "Midrise", mist, "Midrise", cream }, { "Midrise", blush, "Office", stone })
		rows(2, 6, { "Shop", cream, "ShopTall", sage, "Shop", blush }, { "Shop", mist, "Shop", cream, "Shop", sage })
		garden(6, 1)
		-- the parking lot (and its car kiosk) next door to Joule Exotics, and the garage on its other side
		kit.parkingBlock(town, X[4], Z[6], X[5], Z[7])
		kit.chopShop(town, X[5], Z[6], X[6], Z[7], "Joule auto repair")
		tower(6, 6, "WattHouse", "TowerTwist", 0.8, rgb(226, 232, 236), rgb(98, 164, 144))
		task.wait()
		seafront()
		sand()
		fence()
		-- lamps on two corners of every block
		for _, g in { { X, Z } } do
			local xs, zs = g[1], g[2]
			for xi = 1, #xs - 1 do
				for zi = 1, #zs - 1 do
					-- (further along where the street curves round the corner)
					local first = if xi == 1 and zi == 1 then 38 else 20
					local last = if xi == #xs - 1 and zi == #zs - 1 then 38 else 20
					for _, at in { Vector3.new(xs[xi] + first, TOP, zs[zi] + 20), Vector3.new(xs[xi + 1] - last, TOP, zs[zi + 1] - 20) } do
						Meshes.place(town, "JouleLamp", CFrame.new(at), { light = { 32, 1.5, rgb(255, 230, 196) } })
					end
				end
			end
		end
	end)

	for _, def in {
		{ place = "Joule Jewelers", base = middle(X, Z, 2, 1, 44, -43), target = middle(X, Z, 2, 1, 0, -25, 1), fixed = true },
		{ place = "Crown Vault", base = middle(X, Z, 3, 1, 44, -43), target = middle(X, Z, 3, 1, 0, -27, 1), fixed = true },
		{ place = "Golden Volt Casino", base = middle(X, Z, 3, 2, 44, -43), target = middle(X, Z, 3, 2, 0, -27, 1), fixed = true },
		{ place = "Joule Junction avenue", base = Vector3.new(X[AVENUE] + 22, TOP, Z[1] + 26), target = Vector3.new(X[AVENUE], 1, Z[1]), fixed = false },
	} do
		if not heightsOnly then
			kit.cameraMount(town, def)
		end
	end
	if not heightsOnly then
		Interiors.finishAll(town)
		kit.flush(town, map)
	end

	if townOnly then
		return
	end
	-- (v0.10) Joule Heights, in a folder of its own
	town = Instance.new("Folder")
	town.Name = "JouleHeights"
	kit.withRng(7301, heights)
	kit.cameraMount(town, { place = "Joule Heights", base = Vector3.new(VX[4] + 22, TOP, VZ[2] + 26), target = Vector3.new(VX[4], 1, VZ[2]), fixed = false })
	Interiors.finishAll(town)
	kit.flush(town, map)
end

return JouleJunction
