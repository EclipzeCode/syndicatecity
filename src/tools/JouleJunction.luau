--!nocheck
-- v0.7 Joule Junction: the rich part of the island, a small grid of its own south of the highway,
-- straight behind the Sunset Motel. Walk-in places worth robbing (a jeweler, a vault, a gallery, a
-- casino and walled villas), a car showroom, a tower and a square with a fountain.
--
-- What can be robbed is a part tagged Config.Tags.RobSpot with a Kind (Config.Robbery.Kinds) and a
-- Venue attribute; its children named Loot vanish while it's empty and one named Door swings open
-- (server: RobberyService). Alarm lamps are tagged RobAlarm, with their Venue.
--
-- MapBuilder passes in its helpers (`kit`), and the road helpers (`plan`).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)

local JouleJunction = {}

local X = { -420, -290, -160, -30, 100 }
-- how far south of the highway it stands, past a stretch of open country (its places below were
-- measured from a first row at z 600)
local SOUTH = 330
local Z = { 600 + SOUTH, 730 + SOUTH, 860 + SOUTH, 990 + SOUTH }
local TOP = 1.2 -- the sidewalk
local rgb = Color3.fromRGB

local GOLD = rgb(226, 182, 84)
local MARBLE = rgb(238, 234, 224)
local PAVING = rgb(222, 214, 198)
local NAVY = rgb(30, 40, 68)
local GLASS = rgb(150, 196, 214)
local HEDGE = rgb(66, 122, 70)
local CASH = rgb(112, 168, 104)

JouleJunction.CENTER = Vector3.new(-160, 0, 795 + SOUTH)
-- { x0, z0, x1, z1 }: trees and hills are cleared off this ground
JouleJunction.GROUND = { X[1] - 70, 450 + SOUTH, X[5] + 45, Z[4] + 60 }

-- Contracts here are always High-value ones (Config.Jobs.Premium, by the District attribute).
JouleJunction.JOB_POINTS = {
	{ name = "Halcyon Gallery", tag = "Pickup", district = "Joule Junction", position = Vector3.new(-72, TOP, 629 + SOUTH) },
	{ name = "Golden Volt Casino", tag = "Pickup", district = "Joule Junction", position = Vector3.new(-76, TOP, 758 + SOUTH) },
	{ name = "Joule Heights", tag = "Dropoff", district = "Joule Junction", position = Vector3.new(9, TOP + 0.2, 893 + SOUTH) },
	{ name = "Joule Tower", tag = "Dropoff", district = "Joule Junction", position = Vector3.new(58, TOP, 760 + SOUTH) },
}

local function id(xi: number, zi: number): string
	return `J{xi}_{zi}`
end

function JouleJunction.roads(plan)
	for xi, x in X do
		for zi, z in Z do
			plan.node(id(xi, zi), x, z, "Joule Junction")
		end
	end
	for xi = 1, #X do
		for zi = 1, #Z do
			if xi < #X then
				plan.link(id(xi, zi), id(xi + 1, zi), "street", true)
			end
			if zi < #Z then
				plan.link(id(xi, zi), id(xi, zi + 1), "street", true)
			end
		end
	end
	-- the avenue in from the highway, under the arch; out west to the highway; and east onto the
	-- farm track
	plan.link("H3", id(3, 1), "street", true)
	plan.link(id(1, 2), "HW4", "street", true)
	plan.split("S5", "S3", "JE", 170, Z[3], "Outskirts")
	plan.link(id(5, 3), "JE", "street", true)
end

function JouleJunction.build(map: Instance, kit)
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

	local function palm(parent: Instance, at: Vector3, height: number)
		local lean = CFrame.new(at) * CFrame.Angles(0, at.X * 1.7 + at.Z, 0) * CFrame.Angles(0, 0, math.rad(4))
		part(parent, { Name = "PalmTrunk", Size = Vector3.new(1.5, height * 0.55, 1.5), CFrame = lean * CFrame.new(0, height * 0.27, 0), Color = Palette.Trunk })
		local upper = lean * CFrame.new(0, height * 0.53, 0) * CFrame.Angles(0, 0, math.rad(4))
		part(parent, { Name = "PalmTrunk", Size = Vector3.new(1.1, height * 0.5, 1.1), CFrame = upper * CFrame.new(0, height * 0.24, 0), Color = Palette.Trunk:Lerp(MARBLE, 0.15) })
		local crown = upper * CFrame.new(0, height * 0.48, 0)
		for i = 1, 7 do
			-- each frond rises from the crown, then droops
			local rise = crown * CFrame.Angles(0, i * math.pi * 2 / 7, 0) * CFrame.Angles(math.rad(16), 0, 0)
			local color = Palette.Leaves[i % 3 + 1]
			part(parent, { Name = "PalmLeaf", Size = Vector3.new(1.8, 0.25, 4.6), CFrame = rise * CFrame.new(0, 0, -2.2), Color = color, CanCollide = false })
			local droop = rise * CFrame.new(0, 0, -4.4) * CFrame.Angles(math.rad(-48), 0, 0)
			part(parent, { Name = "PalmLeaf", Size = Vector3.new(1.3, 0.2, 4), CFrame = droop * CFrame.new(0, 0, -1.9), Color = color, CanCollide = false })
		end
	end

	-- A walk-in building: `frame` is the middle of its floor with the street at -Z. A wide open
	-- doorway in a glass front, a flat roof with a trim, lit inside. Returns its model.
	local function hall(name: string, frame: CFrame, size: Vector3, wall: Color3, floor: Color3, trim: Color3, door: number?): Model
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
			box(model, frame, "Pier", Vector3.new(side * (w / 2 - 1.25), 0, -d / 2 + 0.5), Vector3.new(2.6, h - 0.1, 1.4), trim)
			box(model, frame, "DoorPost", Vector3.new(side * (gap / 2 + 0.25), 0, -d / 2 + 0.5), Vector3.new(0.6, doorHeight, 1.2), trim)
			for m = 1, 2 do
				box(model, frame, "Mullion", Vector3.new(at + (m - 1.5) * run / 2, 1.6, -d / 2 + 0.3), Vector3.new(0.4, doorHeight - 1.6, 0.6), trim, DECOR)
			end
		end
		box(model, frame, "Lintel", Vector3.new(0, doorHeight, -d / 2 + 0.5), Vector3.new(w, h - doorHeight, 1), wall)
		box(model, frame, "Roof", Vector3.new(0, h, 0), Vector3.new(w + 2, 1, d + 2), wall:Lerp(Color3.new(), 0.15))
		-- the trim runs round the roof's edge (four strips, so there's none across the ceiling)
		for _, side in { -1, 1 } do
			box(model, frame, "RoofTrim", Vector3.new(0, h - 0.6, side * (d / 2 + 1)), Vector3.new(w + 3, 0.8, 1), trim, { CanCollide = false })
			box(model, frame, "RoofTrim", Vector3.new(side * (w / 2 + 1), h - 0.6, 0), Vector3.new(1, 0.8, d + 1), trim, { CanCollide = false })
		end
		-- a pale ceiling, with lights that are on day and night
		box(model, frame, "Ceiling", Vector3.new(0, h - 0.2, 0), Vector3.new(w - 2, 0.15, d - 2), rgb(246, 242, 234), DECOR)
		for _, lx in { -w / 4, w / 4 } do
			for _, lz in { -d / 5, d / 5 } do
				local lamp = box(model, frame, "CeilingLight", Vector3.new(lx, h - 0.5, lz), Vector3.new(5, 0.3, 5), rgb(255, 244, 220), NEON)
				local light = Instance.new("PointLight")
				light.Range = 36
				-- (gentle: the night's exposure is high enough to wash a small white room out)
				light.Brightness = if w < 60 then 0.25 else 0.4
				light.Color = rgb(255, 236, 206)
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
		box(parent, here, "Plinth", Vector3.zero, Vector3.new(length, 2.6, 3), Palette.Wood:Lerp(Color3.new(), 0.45))
		box(parent, here, "PlinthTrim", Vector3.new(0, 2.6, 0), Vector3.new(length + 0.2, 0.2, 3.2), GOLD)
		local velvet = spot(parent, here, "display", venue, Vector3.new(0, 2.8, 0), Vector3.new(length - 0.6, 0.15, 2.6), rgb(120, 30, 52))
		local gems = { rgb(120, 220, 232), GOLD, rgb(236, 92, 110), rgb(140, 230, 150), rgb(236, 236, 246) }
		for i = 1, 5 do
			local gx = (i - 3) * (length - 2) / 5
			box(velvet, here, "Loot", Vector3.new(gx, 2.95, -0.3), Vector3.new(0.6, 0.6, 0.6), gems[i], SHINY)
			disk(velvet, here, "Loot", Vector3.new(gx, 2.95, 0.7), 0.2, 0.8, GOLD, SHINY)
		end
		box(velvet, here, "Loot", Vector3.new(0, 2.95, 0), Vector3.new(length - 0.2, 1.5, 2.9), GLASS, { Transparency = 0.7, Reflectance = 0.15, CastShadow = false })
	end

	-- A painting on a wall: `frame` is on the wall facing -Z into the room.
	local function painting(parent: Instance, frame: CFrame, venue: string, seed: number)
		local here = frame * CFrame.new(0, 4, 0)
		local r = Random.new(seed)
		local function color()
			return Color3.fromHSV(r:NextNumber(), r:NextNumber(0.35, 0.75), r:NextNumber(0.55, 0.95))
		end
		local back = spot(parent, here, "painting", venue, Vector3.zero, Vector3.new(7, 5, 0.3), GOLD:Lerp(Palette.Trunk, 0.3), { CastShadow = false })
		box(back, here, "Loot", Vector3.new(0, 0.5, -0.2), Vector3.new(6, 4, 0.2), color(), DECOR)
		for i = 1, 4 do
			local w, h = r:NextNumber(0.8, 2.6), r:NextNumber(0.6, 2)
			box(back, here, "Loot", Vector3.new(r:NextNumber(-1.6, 1.6), r:NextNumber(0.7, 2.3), -0.3 - i * 0.03), Vector3.new(w, h, 0.1), color(), DECOR)
		end
	end

	local function rope(parent: Instance, frame: CFrame, a: Vector3, b: Vector3)
		for _, at in { a, b } do
			disk(parent, frame, "RopePost", at, 3, 0.4, GOLD, DECOR)
			disk(parent, frame, "RopeFoot", at, 0.2, 1.4, GOLD, DECOR)
		end
		local lift = Vector3.new(0, 2.5, 0)
		part(parent, { Name = "Rope", Size = Vector3.new(0.25, 0.25, (b - a).Magnitude), CFrame = frame * CFrame.lookAt((a + b) / 2 + lift, b + lift), Color = rgb(150, 30, 48), CanCollide = false })
	end

	-- A block's sidewalk; returns a frame at its middle, on top of it, with the street at -Z.
	local function block(xi: number, zi: number): CFrame
		kit.blockBase(town, X[xi], Z[zi], X[xi + 1], Z[zi + 1], PAVING)
		return CFrame.new((X[xi] + X[xi + 1]) / 2, TOP, (Z[zi] + Z[zi + 1]) / 2)
	end

	-- A palm in a marble planter.
	local function planter(frame: CFrame, dx: number, dz: number)
		local at = frame.Position + Vector3.new(dx, 0, dz)
		part(town, { Name = "Planter", Size = Vector3.new(6, 1.8, 6), Position = at + Vector3.new(0, 0.9, 0), Color = MARBLE })
		part(town, { Name = "PlanterTrim", Size = Vector3.new(6.4, 0.3, 6.4), Position = at + Vector3.new(0, 1.8, 0), Color = GOLD })
		palm(town, at + Vector3.new(0, 1.4, 0), 17)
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
		local model = hall("JouleJewelers", at, Vector3.new(76, 15, 56), NAVY, rgb(232, 226, 214), GOLD)
		nameplate(model, at, Vector3.new(0, 10.9, -28.4), Vector2.new(44, 3.2), "JOULE JEWELERS", NAVY, rgb(250, 218, 140))
		alarm(model, at, venue, Vector3.new(26, 11, -28.4))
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
		box(model, at, "BackPanel", Vector3.new(-8, 4, 27.3), Vector3.new(34, 7, 0.3), rgb(54, 66, 102), DECOR)
	end

	local function vault(xi: number, zi: number)
		local venue = "Crown Vault"
		local frame = block(xi, zi)
		planter(frame, -42, -40)
		planter(frame, 42, -40)
		local at = frame * CFrame.new(0, 0, 14)
		local steel = rgb(120, 126, 138)
		local model = hall("CrownVault", at, Vector3.new(80, 20, 56), MARBLE, rgb(206, 200, 188), rgb(190, 180, 158))
		box(model, at, "Portico", Vector3.new(0, 18, -31.5), Vector3.new(84, 3, 8), MARBLE)
		box(model, at, "PorticoTrim", Vector3.new(0, 21, -31.5), Vector3.new(85, 0.6, 9), GOLD)
		for _, dx in { -38, -24, -11, 11, 24, 38 } do
			disk(model, at, "Column", Vector3.new(dx, 0, -33), 18, 3, MARBLE)
			box(model, at, "ColumnBase", Vector3.new(dx, 0, -33), Vector3.new(4, 1, 4), MARBLE)
		end
		nameplate(model, at, Vector3.new(0, 18.2, -35.9), Vector2.new(44, 2.5), "CROWN VAULT", rgb(58, 50, 40), rgb(250, 218, 140))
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
	end

	local function gallery(xi: number, zi: number)
		local venue = "Halcyon Gallery"
		local frame = block(xi, zi)
		-- (the pickup's contact waits at the east end of the front)
		planter(frame, -38, -34)
		local at = frame * CFrame.new(0, 0, 14)
		local white, dark = rgb(244, 243, 240), rgb(54, 56, 64)
		local model = hall("HalcyonGallery", at, Vector3.new(78, 16, 52), white, rgb(196, 168, 132), dark, 14)
		nameplate(model, at, Vector3.new(0, 11.2, -26.4), Vector2.new(42, 3.2), "HALCYON GALLERY", dark, white)
		alarm(model, at, venue, Vector3.new(25, 11.2, -26.4))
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
			box(model, at, "Pedestal", Vector3.new(dx, 0.3, -4), Vector3.new(4, 3, 4), white)
			for k = 0, 3 do
				local s = 2.6 - k * 0.5
				part(model, { Name = "Sculpture", Size = Vector3.new(s, 1.4, s), CFrame = at * CFrame.new(dx, 4 + k * 1.4, -4) * CFrame.Angles(0, k * 0.5 * i, 0), Color = if i == 1 then GOLD else rgb(84, 150, 170), Reflectance = 0.1 })
			end
		end
		box(model, at, "GalleryBench", Vector3.new(0, 0.3, 4), Vector3.new(12, 1.8, 3), dark)
		staff(model, at, "Gallery guard", Vector3.new(-32, 0.3, -18))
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
		-- cars out front on round plinths
		for i, dx in { -30, 0, 30 } do
			disk(town, frame, "CarPlinth", Vector3.new(dx, 0, -26), 0.7, 20, MARBLE)
			disk(town, frame, "PlinthTrim", Vector3.new(dx, 0, -26), 0.5, 20.8, GOLD)
			kit.displayCar(town, frame * CFrame.new(dx, 0.7, -26) * CFrame.Angles(0, math.rad(25 + i * 8), 0), ({ rgb(24, 26, 32), GOLD, rgb(196, 30, 44) })[i])
		end
	end

	local function square(xi: number, zi: number)
		local frame = block(xi, zi)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local lawn = box(town, frame, "Lawn", Vector3.new(sx * 26, 0, sz * 26), Vector3.new(30, 0.4, 30), Palette.Grass, { CastShadow = false })
				lawn:SetAttribute("Surface", "grass")
				box(town, frame, "Hedge", Vector3.new(sx * 26, 0.4, sz * 39.5), Vector3.new(30, 2.4, 2.4), HEDGE)
				box(town, frame, "Hedge", Vector3.new(sx * 39.5, 0.4, sz * 25), Vector3.new(2.4, 2.4, 26), HEDGE)
				palm(town, (frame * CFrame.new(sx * 27, 0.4, sz * 27)).Position, 22)
				box(town, frame, "Bench", Vector3.new(sx * 22, 1.4, sz * 8), Vector3.new(7, 0.5, 2), Palette.Wood)
				box(town, frame, "BenchLeg", Vector3.new(sx * 22, 0, sz * 8), Vector3.new(5, 1.4, 1.4), MARBLE)
			end
		end
		-- the fountain, and the cut jewel the town is named for over it
		local basin = { Transparency = 0.2, CastShadow = false }
		disk(town, frame, "Fountain", Vector3.zero, 2.2, 26, MARBLE)
		disk(town, frame, "FountainTrim", Vector3.new(0, 1.2, 0), 0.5, 26.6, GOLD)
		disk(town, frame, "FountainWater", Vector3.new(0, 2, 0), 0.4, 23, Palette.Water, basin)
		disk(town, frame, "FountainStem", Vector3.new(0, 2.4, 0), 5, 4, MARBLE)
		disk(town, frame, "FountainBowl", Vector3.new(0, 7.4, 0), 1, 11, MARBLE)
		disk(town, frame, "FountainWater", Vector3.new(0, 8.1, 0), 0.4, 9.8, Palette.Water, basin)
		for i = 0, 3 do
			part(town, {
				Name = "Jewel",
				Size = Vector3.new(6.5, 6.5, 6.5),
				CFrame = frame * CFrame.new(0, 16, 0) * CFrame.Angles(0, i * math.pi / 8, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35.26)),
				Color = rgb(96, 214, 232):Lerp(rgb(190, 244, 250), i / 4),
				Transparency = 0.1,
				Reflectance = 0.25,
				CanCollide = false,
			})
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
		local model = hall("GoldenVoltCasino", at, Vector3.new(84, 20, 60), red, rgb(132, 48, 60), GOLD, 16)
		nameplate(model, at, Vector3.new(0, 12, -30.4), Vector2.new(50, 5), "GOLDEN VOLT CASINO", rgb(60, 12, 22), rgb(255, 222, 120))
		alarm(model, at, venue, Vector3.new(30, 13, -30.4))
		-- bulbs along the front, and a lightning bolt on the roof
		for i = 0, 20 do
			local bulb = box(model, at, "Bulb", Vector3.new(-40 + i * 4, 17.9, -30.7), Vector3.new(0.9, 0.9, 0.9), rgb(255, 226, 150), { Shape = Enum.PartType.Ball, CastShadow = false, CanCollide = false, Material = Enum.Material.Neon })
			CollectionService:AddTag(bulb, "StreetLight")
		end
		for _, b in { { 2, 34, 9, -24 }, { 0, 29, 8, 64 }, { -2, 24.6, 9, -24 } } do
			part(model, { Name = "Bolt", Size = Vector3.new(3, b[3], 1.4), CFrame = at * CFrame.new(b[1], b[2], -27) * CFrame.Angles(0, 0, math.rad(b[4])), Color = rgb(255, 214, 80), Material = Enum.Material.Neon, CastShadow = false })
		end
		-- slot machines in rows, back to back
		for _, sx in { -1, 1 } do
			for _, row in { { 27, 90 }, { 31, -90 } } do
				for i = 0, 4 do
					local machine = at * CFrame.new(sx * row[1], 0.3, -18 + i * 6) * CFrame.Angles(0, math.rad(row[2] * sx), 0)
					box(model, machine, "SlotMachine", Vector3.zero, Vector3.new(3.6, 6.4, 3), ({ rgb(64, 40, 120), rgb(30, 90, 130), rgb(150, 40, 60) })[i % 3 + 1])
					box(model, machine, "SlotScreen", Vector3.new(0, 3.2, -1.55), Vector3.new(2.8, 1.8, 0.2), rgb(226, 190, 110), NEON)
					box(model, machine, "SlotTop", Vector3.new(0, 6.4, 0), Vector3.new(3.2, 0.8, 2.4), GOLD)
				end
			end
		end
		-- card tables in the middle
		for _, dz in { -15, 1 } do
			disk(model, at, "TableLeg", Vector3.new(0, 0.3, dz), 2.2, 2.6, GOLD)
			disk(model, at, "TableRim", Vector3.new(0, 2.5, dz), 0.5, 12, rgb(80, 50, 34))
			disk(model, at, "CardTable", Vector3.new(0, 2.6, dz), 0.5, 11, rgb(34, 110, 74))
			for k = 0, 5 do
				local a = k * math.pi / 3
				disk(model, at, "Stool", Vector3.new(math.cos(a) * 8, 0.3, dz + math.sin(a) * 6.6), 1.8, 1.8, red:Lerp(GOLD, 0.25))
			end
		end
		-- the cashier's cage along the back: two drawers behind the bars (walk round the ends)
		box(model, at, "CageDesk", Vector3.new(0, 0.3, 17), Vector3.new(34, 3.2, 3), rgb(80, 50, 34))
		for i = 0, 16 do
			if math.abs(i - 8) > 1 then
				box(model, at, "CageBar", Vector3.new(-16 + i * 2, 3.5, 17), Vector3.new(0.25, 6.4, 0.25), GOLD, DECOR)
			end
		end
		box(model, at, "CageTop", Vector3.new(0, 9.9, 17), Vector3.new(34, 1.4, 3), GOLD, { CanCollide = false })
		staff(model, at, "Cashier", Vector3.new(0, 0.3, 21))
		for _, dx in { -11, 11 } do
			local drawer = spot(model, at, "cash", venue, Vector3.new(dx, 0.3, 26), Vector3.new(8, 3, 3.4), rgb(70, 74, 84))
			for k = -1, 1 do
				box(drawer, at, "Loot", Vector3.new(dx + k * 2.3, 3.3, 26), Vector3.new(1.8, 0.9, 2.4), if k == 0 then GOLD else CASH, DECOR)
			end
		end
	end

	local function tower(xi: number, zi: number)
		local frame = block(xi, zi)
		planter(frame, -38, -38)
		planter(frame, -38, 38)
		planter(frame, 38, 38)
		local at = frame.Position + Vector3.new(0, 0, 14)
		local template = kit.buildingTemplate("OfficeTall")
		if template then
			local placed = kit.placeTemplate(town, template, at, Vector3.new(0, 0, -1), rgb(236, 230, 216), "JouleTower")
			local roof = placed:FindFirstChild("Roof")
			if roof then
				-- (round the foot of its antenna)
				disk(town, CFrame.new(roof.Position.X, roof.Position.Y + roof.Size.Y / 2 - 0.2, roof.Position.Z), "TowerCrown", Vector3.zero, 5, 24, GOLD)
			end
		else
			kit.building(town, at, Vector3.new(50, 140, 56), MARBLE, Vector3.new(0, 0, -1))
		end
		box(town, frame, "Carpet", Vector3.new(0, 0, -30), Vector3.new(9, 0.1, 28), rgb(140, 28, 46), DECOR)
		rope(town, frame, Vector3.new(-5.5, 0, -43), Vector3.new(-5.5, 0, -19))
		rope(town, frame, Vector3.new(5.5, 0, -43), Vector3.new(5.5, 0, -19))
	end

	-- A walled villa: lawn, hedges, a garage and drive, a two-story house you can walk into from
	-- the front, and a pool behind. `look` varies them; `mirror` puts the drive on the other side.
	local function villa(xi: number, zi: number, look)
		local venue = look.venue
		local frame = block(xi, zi)
		local m = if look.mirror then -1 else 1
		local lawn = box(town, frame, "Lawn", Vector3.zero, Vector3.new(86, 0.2, 86), Palette.Grass, { CastShadow = false })
		lawn:SetAttribute("Surface", "grass")
		-- walls and hedges, open at the drive and the path
		-- (`corner`: the side whose back corner the street curves round, where the wall cuts across)
		local cut = if look.corner then 17 else 0
		box(town, frame, "GardenWall", Vector3.new(-(look.corner or 0) * cut / 2, 0, 42.4), Vector3.new(86 - cut, 5, 1.2), look.wall)
		for _, side in { -1, 1 } do
			local short = if side == look.corner then cut else 0
			box(town, frame, "GardenWall", Vector3.new(side * 42.4, 0, -short / 2), Vector3.new(1.2, 5, 83.6 - short), look.wall)
			box(town, frame, "Hedge", Vector3.new(side * 40.6, 0.2, 2 - short / 2), Vector3.new(2.4, 3.6, 76 - short), HEDGE)
			if short > 0 then
				box(town, frame * CFrame.new(side * (42.6 - cut / 2), 0, 42.6 - cut / 2) * CFrame.Angles(0, math.rad(side * 45), 0), "GardenWall", Vector3.zero, Vector3.new(cut * 1.42, 5, 1.2), look.wall)
			end
		end
		for _, run in { { -42, -35 }, { -17, 4 }, { 12, 42 } } do
			local w, mid = run[2] - run[1], (run[1] + run[2]) / 2 * m
			box(town, frame, "GardenWall", Vector3.new(mid, 0, -42.4), Vector3.new(w, 4, 1.2), look.wall)
			box(town, frame, "Hedge", Vector3.new(mid, 0.2, -40.4), Vector3.new(w - 2, 3, 2.2), HEDGE)
		end
		for _, dx in { -35, -17, 4, 12 } do
			box(town, frame, "GatePost", Vector3.new(dx * m, 0, -42.4), Vector3.new(2, 6, 2), MARBLE)
			local lamp = box(town, frame, "GateLamp", Vector3.new(dx * m, 6, -42.4), Vector3.new(1.4, 1.4, 1.4), rgb(255, 232, 180), NEON)
			nightLight(lamp, 16, 1, rgb(255, 220, 170))
		end
		-- the drive, the garage and a car; the path to the door
		local drive = box(town, frame, "Drive", Vector3.new(-26 * m, 0, -23), Vector3.new(16, 0.3, 46), rgb(196, 186, 170), { CastShadow = false })
		drive:SetAttribute("Surface", "paved")
		box(town, frame, "Path", Vector3.new(8 * m, 0, -27), Vector3.new(7, 0.3, 38), PAVING, { CastShadow = false })
		box(town, frame, "Garage", Vector3.new(-29 * m, 0, 12), Vector3.new(20, 11, 24), look.house)
		box(town, frame, "GarageRoof", Vector3.new(-29 * m, 11, 12), Vector3.new(22, 1, 26), look.roof)
		box(town, frame, "GarageDoor", Vector3.new(-29 * m, 0.2, -0.2), Vector3.new(15, 8.4, 0.4), look.roof:Lerp(Color3.new(1, 1, 1), 0.25))
		for i = 1, 3 do
			box(town, frame, "GarageSeam", Vector3.new(-29 * m, 0.2 + i * 2.1, -0.5), Vector3.new(15, 0.15, 0.2), look.roof, DECOR)
		end
		if look.car then
			kit.displayCar(town, frame * CFrame.new(-29 * m, 0.3, -10), look.car)
		end
		-- the house
		local at = frame * CFrame.new(11 * m, 0.2, 10)
		local model = hall("Villa", at, Vector3.new(54, 12, 32), look.house, rgb(188, 150, 112), look.roof, 9)
		alarm(model, at, venue, Vector3.new(16, 10, -16.4))
		box(model, at, "Upper", Vector3.new(5 * m, 13, 2), Vector3.new(38, 11, 26), look.house)
		box(model, at, "UpperGlass", Vector3.new(5 * m, 15.4, 2), Vector3.new(30, 5.4, 26.4), Palette.Glass, { Reflectance = 0.15 })
		for _, dx in { -7, 0, 7 } do
			box(model, at, "UpperMullion", Vector3.new(5 * m + dx, 15.2, 2), Vector3.new(0.6, 5.8, 26.8), look.house)
		end
		box(model, at, "UpperRoof", Vector3.new(5 * m, 24, 2), Vector3.new(42, 1, 30), look.roof)
		box(model, at, "Balcony", Vector3.new(5 * m, 13, -13.6), Vector3.new(38, 0.4, 5), PAVING)
		box(model, at, "BalconyGlass", Vector3.new(5 * m, 13.4, -15.9), Vector3.new(38, 3, 0.3), GLASS, PANE)
		for _, dx in { -7, 7 } do
			box(model, at, "PorchColumn", Vector3.new(dx - 3 * m, 0, -20), Vector3.new(1.4, 10.2, 1.4), MARBLE)
		end
		box(model, at, "PorchRoof", Vector3.new(-3 * m, 10.2, -19.6), Vector3.new(18, 1, 5.6), look.roof)
		-- the living room: rug, sofa, TV, a jewel box on the dresser and the safe in the corner
		local walnut = rgb(80, 54, 38)
		box(model, at, "Rug", Vector3.new(0, 0.3, 0), Vector3.new(20, 0.08, 14), look.rug, DECOR)
		box(model, at, "Sofa", Vector3.new(0, 0.3, 4), Vector3.new(12, 1.8, 4), rgb(226, 220, 210))
		box(model, at, "SofaBack", Vector3.new(0, 2.1, 5.6), Vector3.new(12, 2, 1), rgb(214, 206, 194))
		box(model, at, "CoffeeTable", Vector3.new(0, 0.3, -2), Vector3.new(7, 1.4, 3), walnut)
		box(model, at, "TvStand", Vector3.new(-25 * m, 0.3, -2), Vector3.new(2, 2, 12), walnut)
		box(model, at, "Tv", Vector3.new(-25.6 * m, 3, -2), Vector3.new(0.4, 5, 10), rgb(20, 22, 28))
		box(model, at, "Dresser", Vector3.new(-12 * m, 0.3, 13.6), Vector3.new(9, 3.2, 2.6), rgb(110, 74, 50))
		local jewels = spot(model, at, "jewelbox", venue, Vector3.new(-12 * m, 3.5, 13.6), Vector3.new(2.6, 1, 1.6), rgb(96, 34, 60))
		for k = -1, 1 do
			box(jewels, at, "Loot", Vector3.new(-12 * m + k * 0.8, 4.5, 13.6), Vector3.new(0.5, 0.5, 0.5), ({ GOLD, rgb(120, 220, 232), rgb(236, 92, 110) })[k + 2], SHINY)
		end
		safe(model, at, venue, Vector3.new(22 * m, 0.3, 12.6))
		-- the pool
		box(town, frame, "PoolDeck", Vector3.new(6 * m, 0.1, 34), Vector3.new(58, 0.3, 13), PAVING, { CastShadow = false })
		box(town, frame, "PoolRim", Vector3.new(2 * m, 0.2, 34), Vector3.new(34, 0.5, 9.4), MARBLE)
		box(town, frame, "PoolWater", Vector3.new(2 * m, 0.4, 34), Vector3.new(32, 0.4, 7.6), Palette.Water, { Transparency = 0.15, Reflectance = 0.1, CastShadow = false })
		for _, dx in { 24, 31 } do
			box(town, frame, "Lounger", Vector3.new(dx * m, 0.4, 34), Vector3.new(2.4, 0.8, 6), rgb(244, 240, 230))
			box(town, frame, "LoungerCushion", Vector3.new(dx * m, 1.2, 34), Vector3.new(2, 0.3, 5.6), look.rug, DECOR)
		end
		disk(town, frame, "UmbrellaPole", Vector3.new(27.5 * m, 0.4, 36), 8, 0.4, MARBLE)
		disk(town, frame, "Umbrella", Vector3.new(27.5 * m, 8, 36), 0.6, 9, look.rug, { CanCollide = false })
		-- planting
		for _, p in { { -10, -30, 19 }, { 31, -28, 23 }, { -34, 34, 18 } } do
			palm(town, (frame * CFrame.new(p[1] * m, 0.2, p[2])).Position, p[3])
		end
		for _, dx in { 2.4, 13.6 } do
			for k = 0, 2 do
				part(town, { Name = "Topiary", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 3, 3), CFrame = frame * CFrame.new(dx * m, 1.5, -34 + k * 8), Color = HEDGE, CanCollide = false })
			end
		end
	end

	-- the arch over the avenue in from the highway, and palms along it
	local function arch()
		local frame = CFrame.new(-160, 0, 560 + SOUTH)
		for _, side in { -1, 1 } do
			box(town, frame, "ArchFoot", Vector3.new(side * 25, 0, 0), Vector3.new(7, 3, 7), MARBLE)
			box(town, frame, "ArchPillar", Vector3.new(side * 25, 3, 0), Vector3.new(5, 19, 5), MARBLE)
			box(town, frame, "ArchCap", Vector3.new(side * 25, 27.4, 0), Vector3.new(7, 1.4, 7), GOLD)
			local lamp = box(town, frame, "ArchLamp", Vector3.new(side * 25, 28.8, 0), Vector3.new(3, 3, 3), rgb(255, 232, 180), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, CastShadow = false })
			nightLight(lamp, 40, 1.5, rgb(255, 220, 170))
			for i = 0, 2 do
				palm(town, Vector3.new(-160 + side * 30, 0, 476 + SOUTH + i * 26), 20)
			end
		end
		local board = box(town, frame, "ArchSign", Vector3.new(0, 19.4, 0), Vector3.new(50, 8, 2), NAVY)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			kit.letterSign(board, face, Vector2.new(1000, 160), "JOULE JUNCTION", Enum.Font.GothamBlack, rgb(250, 218, 140), 0.2)
		end
		for _, y in { 19, 27.2 } do
			box(town, frame, "ArchTrim", Vector3.new(0, y, 0), Vector3.new(51, 0.6, 2.8), GOLD)
		end
	end

	kit.withRng(7300, function()
		arch()
		jeweler(1, 1)
		vault(2, 1)
		gallery(3, 1)
		showroom(4, 1)
		square(2, 2)
		casino(3, 2)
		tower(4, 2)
		task.wait()
		local slate, sand, plum, teal = rgb(70, 76, 88), rgb(150, 106, 78), rgb(96, 60, 84), rgb(52, 96, 106)
		villa(1, 2, { venue = "Villa Ampere", wall = MARBLE, house = rgb(242, 238, 230), roof = slate, rug = rgb(52, 110, 140), car = rgb(24, 26, 32) })
		villa(1, 3, { venue = "Villa Volta", wall = rgb(224, 206, 178), house = rgb(234, 214, 182), roof = sand, rug = rgb(170, 70, 60), mirror = true, corner = -1, car = GOLD })
		villa(2, 3, { venue = "Villa Faraday", wall = MARBLE, house = rgb(226, 232, 236), roof = teal, rug = rgb(40, 120, 120) })
		villa(3, 3, { venue = "Villa Tesla", wall = rgb(214, 206, 214), house = rgb(240, 228, 232), roof = plum, rug = rgb(130, 70, 120), mirror = true, car = rgb(196, 30, 44) })
		-- (its drive is the Joule Heights dropoff, so no car on it)
		villa(4, 3, { venue = "Villa Curie", wall = MARBLE, house = rgb(244, 242, 236), roof = rgb(40, 44, 54), rug = rgb(190, 150, 70), corner = 1 })
		-- lamps on two corners of every block
		for xi = 1, #X - 1 do
			for zi = 1, #Z - 1 do
				-- (further along where the street curves round the corner)
				local first = if xi == 1 and zi == 1 then 38 else 20
				local last = if xi == #X - 1 and zi == #Z - 1 then 38 else 20
				kit.lampPost(town, Vector3.new(X[xi] + first, TOP, Z[zi] + 20), 13, rgb(255, 226, 160))
				kit.lampPost(town, Vector3.new(X[xi + 1] - last, TOP, Z[zi + 1] - 20), 13, rgb(255, 226, 160))
			end
		end
	end)

	for _, def in {
		{ place = "Joule Jewelers", base = Vector3.new(-311, TOP, 622 + SOUTH), target = Vector3.new(-355, 1, 640 + SOUTH), fixed = true },
		{ place = "Crown Vault", base = Vector3.new(-181, TOP, 622 + SOUTH), target = Vector3.new(-225, 1, 638 + SOUTH), fixed = true },
		{ place = "Golden Volt Casino", base = Vector3.new(-51, TOP, 752 + SOUTH), target = Vector3.new(-95, 1, 768 + SOUTH), fixed = true },
		{ place = "Joule Junction avenue", base = Vector3.new(-138, TOP, 626 + SOUTH), target = Vector3.new(-160, 1, 600 + SOUTH), fixed = false },
		{ place = "Joule Heights", base = Vector3.new(-8, TOP, 886 + SOUTH), target = Vector3.new(-30, 1, 860 + SOUTH), fixed = false },
	} do
		kit.cameraMount(town, def)
	end
	kit.flush(town, map)
end

return JouleJunction
