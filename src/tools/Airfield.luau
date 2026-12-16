--!nocheck
-- The airstrips: the Old Airstrip out by the industrial district, and (v0.9) Westwind Airfield,
-- a little bigger, between Pinehaven and Joule Junction. Each has a runway along X, a lot south of
-- it with a hangar facing the runway, a pad where a Kingpin's plane waits and an office where planes
-- are sold and taken out. The planes' contracts start at an apron beside each runway (JobSites.Air).
--
-- MapBuilder calls build with the outskirts and offices with the waterways, passing in its helpers.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)

local Airfield = {}

local ROAD_TOP = 0.4
local rgb = Color3.fromRGB

-- `runway`: its middle; `size`: its length and width; `lot`: the lot's length and depth; `hangar`:
-- how far east of the runway's middle the hangar is. `way`: the road in, from the node it leaves.
Airfield.FIELDS = {
	{ name = "Old Airstrip", runway = Vector3.new(1900, 0, 1450), size = Vector2.new(900, 70), lot = Vector2.new(220, 135), hangar = 30 },
	{ name = "Westwind Airfield", runway = Vector3.new(-3020, 0, 760), size = Vector2.new(1080, 84), lot = Vector2.new(250, 150), hangar = 34, dressed = true },
}

-- { x0, z0, x1, z1 }: trees and hills are cleared off the new one, and off the ends of its runway
Airfield.GROUND = { -3690, 655, -2350, 975 }

-- The road to the new field's lot, off Joule Junction's road in (nodes by JouleJunction.roads).
function Airfield.roads(plan)
	plan.node("JF", -3098, 945, "Outskirts")
	plan.link("JA2", "JF", "street", true)
end

-- Where things stand at a field: on its runway's south side.
local function spots(field)
	local edge = field.runway.Z + field.size.Y / 2
	local x = field.runway.X + field.hangar
	return {
		edge = edge,
		hangar = Vector3.new(x, ROAD_TOP + 0.1, edge + 77),
		plane = CFrame.new(x, ROAD_TOP + 0.1, edge + 3),
		office = Vector3.new(x - 64, ROAD_TOP + 0.1, edge + 12),
	}
end

-- Edge lights, threshold stripes, a windsock, a control tower and a fuel tank.
local function dress(parent: Instance, kit, field)
	local part = kit.part
	local c, length, width = field.runway, field.size.X, field.size.Y
	local FLAT = { CanCollide = false, CanQuery = false, CastShadow = false }
	local function flat(name: string, size: Vector3, x: number, z: number, color: Color3)
		local p = { Name = name, Size = size, Position = Vector3.new(x, ROAD_TOP + 0.15, z), Color = color }
		for key, value in FLAT do
			p[key] = value
		end
		return part(parent, p)
	end
	for _, side in { -1, 1 } do
		for i = -3, 3 do
			flat("RunwayDash", Vector3.new(34, 0.1, 4), c.X + side * (length / 2 - 26), c.Z + i * 9.5, Palette.LineWhite)
		end
		for _, dz in { -12, 12 } do
			flat("RunwayDash", Vector3.new(44, 0.1, 5), c.X + side * (length / 2 - 130), c.Z + dz, Palette.LineWhite)
		end
		flat("EdgeLine", Vector3.new(length - 8, 0.1, 1), c.X, c.Z + side * (width / 2 - 3), Palette.LineWhite)
		for i = 0, 12 do
			local x = c.X + (i / 12 - 0.5) * (length - 20)
			local z = c.Z + side * (width / 2 + 2.5)
			part(parent, { Name = "EdgeLightBase", Size = Vector3.new(1, 0.8, 1), Position = Vector3.new(x, 0.4, z), Color = Palette.Roof, CanCollide = false, CastShadow = false })
			local lamp = part(parent, { Name = "EdgeLight", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.1, Position = Vector3.new(x, 1.1, z), Color = if i == 0 or i == 12 then rgb(255, 110, 90) else rgb(150, 220, 255), CanCollide = false, CastShadow = false })
			CollectionService:AddTag(lamp, "StreetLight")
		end
	end

	local edge = c.Z + width / 2
	-- the windsock, streaming east
	local sock = Vector3.new(c.X + 190, 0, edge + 22)
	part(parent, { Name = "WindsockPole", Size = Vector3.new(0.8, 22, 0.8), Position = sock + Vector3.new(0, 11, 0), Color = Palette.PoliceWhite })
	for i = 0, 4 do
		local across = 3 - i * 0.42
		part(parent, {
			Name = "Windsock",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2.6, across, across),
			CFrame = CFrame.new(sock + Vector3.new(1.8 + i * 2.5, 21 - i * 0.35, 0)) * CFrame.Angles(0, 0, math.rad(-6)),
			Color = if i % 2 == 0 then rgb(236, 108, 52) else Palette.PoliceWhite,
			CanCollide = false,
		})
	end

	-- the control tower, at the lot's east end
	local tower = Instance.new("Model")
	tower.Name = "ControlTower"
	local at = CFrame.new(c.X + field.lot.X / 2 - 14, ROAD_TOP + 0.1, edge + field.lot.Y - 16)
	local function block(name: string, y: number, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = at * CFrame.new(0, y + size.Y / 2, 0), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(tower, p)
	end
	local white, red, dark = rgb(238, 236, 228), rgb(196, 70, 58), rgb(52, 60, 74)
	block("Base", 0, Vector3.new(20, 10, 20), white)
	block("BaseTrim", 10, Vector3.new(21.5, 1, 21.5), red)
	block("Shaft", 11, Vector3.new(12, 27, 12), white)
	for i = 0, 2 do
		block("Band", 15 + i * 8, Vector3.new(12.4, 2.4, 12.4), red)
	end
	block("Deck", 38, Vector3.new(21, 1.2, 21), dark)
	block("CabSill", 39.2, Vector3.new(16, 2.6, 16), white)
	block("CabGlass", 41.8, Vector3.new(15.4, 6, 15.4), rgb(120, 176, 196), { Reflectance = 0.2 })
	for _, dx in { -1, 1 } do
		for _, dz in { -1, 1 } do
			part(tower, { Name = "CabPost", Size = Vector3.new(1, 6, 1), CFrame = at * CFrame.new(dx * 7.6, 44.8, dz * 7.6), Color = dark })
			part(tower, { Name = "RailPost", Size = Vector3.new(0.4, 3.4, 0.4), CFrame = at * CFrame.new(dx * 10, 40.9, dz * 10), Color = dark })
		end
		part(tower, { Name = "Rail", Size = Vector3.new(20.4, 0.3, 0.3), CFrame = at * CFrame.new(0, 42.6, dx * 10), Color = dark })
		part(tower, { Name = "Rail", Size = Vector3.new(0.3, 0.3, 20.4), CFrame = at * CFrame.new(dx * 10, 42.6, 0), Color = dark })
	end
	block("CabRoof", 47.8, Vector3.new(19, 1.2, 19), red)
	block("Mast", 49, Vector3.new(0.6, 9, 0.6), dark)
	local beacon = block("Beacon", 58, Vector3.new(1.6, 1.6, 1.6), rgb(255, 90, 80), { Shape = Enum.PartType.Ball, CastShadow = false })
	CollectionService:AddTag(beacon, "StreetLight")
	part(tower, { Name = "Door", Size = Vector3.new(5, 8, 0.4), CFrame = at * CFrame.new(0, 4, -10.1), Color = dark })
	for _, dx in { -6.4, 6.4 } do
		part(tower, { Name = "Window", Size = Vector3.new(4, 3.6, 0.4), CFrame = at * CFrame.new(dx, 5.6, -10.1), Color = rgb(120, 176, 196), Reflectance = 0.2 })
	end
	local face = part(tower, { Name = "Sign", Size = Vector3.new(0.4, 5, 19), CFrame = at * CFrame.new(-10.3, 7, 0), Color = red })
	kit.letterSign(face, Enum.NormalId.Left, Vector2.new(380, 100), "WESTWIND", Enum.Font.GothamBlack, white, 0.2)
	tower.Parent = parent

	-- fuel, crates and lamps round the lot
	local tank = Vector3.new(c.X - field.lot.X / 2 + 13.5, ROAD_TOP + 0.1, edge + field.lot.Y - 18)
	part(parent, { Name = "FuelTank", Shape = Enum.PartType.Cylinder, Size = Vector3.new(26, 10, 10), CFrame = CFrame.new(tank + Vector3.new(0, 7.5, 0)), Color = Palette.PoliceWhite })
	for _, dx in { -8, 8 } do
		part(parent, { Name = "TankBand", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 10.3, 10.3), CFrame = CFrame.new(tank + Vector3.new(dx, 7.5, 0)), Color = red })
		part(parent, { Name = "TankFoot", Size = Vector3.new(2, 4, 8), Position = tank + Vector3.new(dx, 2, 0), Color = dark })
	end
	kit.crateStack(parent, Vector3.new(c.X + 106, ROAD_TOP + 0.1, edge + 66), 4)
	for _, p in { { -field.lot.X / 2 + 5, 6 }, { field.lot.X / 2 - 5, 6 }, { -field.lot.X / 2 + 5, 100 }, { field.lot.X / 2 - 5, 100 } } do
		kit.lampPost(parent, Vector3.new(c.X + p[1], ROAD_TOP + 0.1, edge + p[2]), 16, rgb(255, 236, 200))
	end
end

-- The runways, lots and hangars.
function Airfield.build(parent: Instance, kit)
	local part = kit.part
	for _, field in Airfield.FIELDS do
		local c, at = field.runway, spots(field)
		local length, width = field.size.X, field.size.Y
		part(parent, {
			Name = "Runway",
			Size = Vector3.new(length, 0.4, width),
			Position = Vector3.new(c.X, ROAD_TOP - 0.1, c.Z),
			Color = Palette.Asphalt,
			CastShadow = false,
		}):SetAttribute("Surface", "asphalt")
		local from, to = if field.dressed then 180 else 30, if field.dressed then 180 else 30
		local x = c.X - length / 2 + from
		while x < c.X + length / 2 - to + 1 do
			part(parent, { Name = "RunwayDash", Size = Vector3.new(24, 0.1, 1.2), Position = Vector3.new(x + 10, ROAD_TOP + 0.15, c.Z), Color = Palette.LineWhite, CastShadow = false })
			x += 60
		end
		part(parent, {
			Name = "Lot",
			Size = Vector3.new(field.lot.X, 0.4, field.lot.Y),
			Position = Vector3.new(c.X, ROAD_TOP - 0.1, at.edge + field.lot.Y / 2),
			Color = Palette.AsphaltLight,
			CastShadow = false,
		}):SetAttribute("Surface", "asphalt")
		-- the hangar stands on the lot, its doors to the runway
		local template = kit.buildingTemplate("Hangar")
		if template then
			kit.placeTemplate(parent, template, at.hangar, Vector3.new(0, 0, -1), nil, "Hangar")
		else
			kit.warehouse(parent, at.hangar, Vector3.new(120, 28, 110), Palette.Industrial[2], Vector3.new(0, 0, -1))
		end
		if field.dressed then
			dress(parent, kit, field)
		end
	end
end

-- The planes' pads, nose to the runway (-Z), and the offices' counters beside the hangar doors.
function Airfield.offices(folder: Instance, kit)
	for _, field in Airfield.FIELDS do
		local at = spots(field)
		local pad = kit.part(folder, {
			Name = "PlaneSpawn",
			Size = Vector3.new(12, 0.2, 30),
			CFrame = at.plane,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		pad:SetAttribute("VehicleType", "Plane")
		pad:SetAttribute("Lot", field.name)
		CollectionService:AddTag(pad, Config.Tags.CarSpawn)
		local office = Instance.new("Model")
		office.Name = `{field.name} office`
		kit.craftCounter(office, field.name, "Plane", at.office)
		-- a sign on two posts beside the counter
		for _, dx in { -5, 5 } do
			kit.part(office, { Name = "SignPost", Size = Vector3.new(0.6, 9, 0.6), Position = at.office + Vector3.new(dx, 4.5, 6), Color = Palette.Roof })
		end
		kit.signBoard(office, "OfficeSign", CFrame.new(at.office + Vector3.new(0, 8.4, 6)), Vector3.new(12, 2.6, 0.4), rgb(60, 52, 40), "AIRCRAFT SALES")
		office.Parent = folder
	end
end

return Airfield
