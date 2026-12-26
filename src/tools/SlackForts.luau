--!nocheck
-- The walled lots down the road south of Slackwater ("Slackwater Plan.md", step 4): five of them, two
-- either side and one at the end, each for a player's compound or a syndicate's stronghold, and a
-- gatehouse by the road for whoever's left over. Tools.Slackwater calls it as it builds the town.
--
-- A lot is a Model tagged CompoundLot (attributes Index and Size) with everything it could have on it;
-- CompoundService puts away what its owner hasn't got, and works the gate:
--   Gateway    the middle of the way in, looking out at the road (the lot is on its +Z side)
--   GateLeaf   the gate, shut; its parts are welded to its PrimaryPart
--   NameBoard  the owner's name, over the gate
--   House, Hall, Tower, Vault, Flag
-- and two doors on one spot (tagged HideoutDoor), kinds compound and stronghold.
--
-- The models are art/blender/slackforts.py's (the SlackForts bundle). Until they're imported, plain
-- blocks stand in for them.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CarKiosks = require(script.Parent.CarKiosks)
local Meshes = require(script.Parent.Meshes)

local SlackForts = {}

local rgb = Color3.fromRGB
local ROAD = 3420 -- the middle of the road
local HALF = 18
local TOP = 0.5 -- the yards, level with the road so cars get in
local WIDE, DEEP = 132, 128
local NORTH, EAST, WEST = Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0)

-- trees and dunes come off this: { x0, z0, x1, z1 }
SlackForts.GROUND = { 3252, 1580, 3588, 2146 }

-- { name, where the gateway is, the way it faces }
local LOTS = {
	{ "The Kiln", 3394, 1730, EAST },
	{ "The Anchorage", 3446, 1730, WEST },
	{ "The Quarry", 3394, 1886, EAST },
	{ "The Orchard", 3446, 1886, WEST },
	{ "The Point", ROAD, 2012, NORTH },
}
local NODES = { 1612, 1730, 1886, 1984 } -- along the road

local YARD = rgb(80, 80, 88)
local DRIVE = rgb(58, 58, 66)
local WALL = rgb(104, 106, 114)
local DARK = rgb(56, 58, 66)
local TIMBER = rgb(118, 82, 58)
local LETTERS = rgb(255, 214, 140)
local WARM = { 20, 0.9, rgb(255, 206, 146) }
local LAMP = { 46, 1.9, rgb(255, 214, 160), true }

function SlackForts.roads(plan)
	local from = "SL2_4"
	for i, z in NODES do
		plan.node(`SC{i}`, ROAD, z, "Slackwater")
		plan.link(from, `SC{i}`, "street", true)
		from = `SC{i}`
	end
end

-- `town` is the folder it goes in; `kit` is MapBuilder's helpers.
function SlackForts.build(town: Instance, map: Instance, kit): Instance
	local folder = Instance.new("Folder")
	folder.Name = "Forts"

	local function box(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector3, color: Color3, props)
		local p = { Name = name, Size = size, CFrame = frame * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return kit.part(parent, p)
	end
	local UNSEEN = { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	-- The model, or until it's imported blocks of about its shape: { x, y, z, w, h, d, color }.
	local function place(parent: Instance, asset: string, cf: CFrame, look, blocks): Model
		if kit.buildingTemplate(asset) then
			local model = Meshes.place(parent, asset, cf, look)
			kit.nightWindows(model)
			return model
		end
		local model = Instance.new("Model")
		model.Name = look and look.name or asset
		for _, b in blocks or {} do
			box(model, cf, b[8] or "Block", Vector3.new(b[1], b[2], b[3]), Vector3.new(b[4], b[5], b[6]), b[7])
		end
		model.WorldPivot = cf
		model.Parent = parent
		return model
	end
	local function letters(parent: Instance, frame: CFrame, name: string, at: Vector3, size: Vector2, text: string)
		local board = box(parent, frame, name, at, Vector3.new(size.X, size.Y, 0.05), Color3.new(), UNSEEN)
		kit.letterSign(board, Enum.NormalId.Front, size * 24, text, Enum.Font.GothamBlack, LETTERS, 0.3)
	end
	-- Somewhere to call it home: only a mark on the building's own door. The holder is always there, for
	-- the prompts and for spawning.
	local function door(parent: Instance, cf: CFrame, id: string, kind: string, name: string)
		local holder = Instance.new("Model")
		holder.Name = `Door {kind}`
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		local part = box(holder, cf, id, Vector3.zero, Vector3.new(4.6, 8, 0.4), DARK, UNSEEN)
		part:SetAttribute("Kind", kind)
		part:SetAttribute("DisplayName", name)
		CollectionService:AddTag(part, Config.Tags.HideoutDoor)
		holder.Parent = parent
	end

	local function wall(parent: Instance, a: Vector3, b: Vector3)
		-- (its outside is on the left, going from a to b)
		local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
		local length = (b - a).Magnitude
		if kit.buildingTemplate("FortWall") then
			Meshes.run(parent, "FortWall", cf, length, 16)
		else
			box(parent, cf, "Wall", Vector3.zero, Vector3.new(length, 11, 1.8), WALL)
		end
	end

	for i, lot in LOTS do
		local at = Vector3.new(lot[2], TOP, lot[3])
		local gate = CFrame.lookAt(at, at + lot[4])
		local model = Instance.new("Model")
		model.Name = lot[1]
		model:SetAttribute("Index", i)
		model:SetAttribute("Size", Vector3.new(WIDE, 40, DEEP))
		CollectionService:AddTag(model, Config.Tags.CompoundLot)
		local function on(x: number, z: number): CFrame
			return gate * CFrame.new(x, 0, z)
		end
		local function point(x: number, z: number): Vector3
			return (gate * CFrame.new(x, 0, z)).Position
		end

		-- the ground, and the drive in to the garage and the door
		box(model, gate, "YardGround", Vector3.new(0, -5, DEEP / 2), Vector3.new(WIDE + 3, 5, DEEP + 3), YARD, { CastShadow = false })
		for _, d in { { 0, 28, 24, 56 }, { 24.5, 70, 73, 28 } } do
			box(model, gate, "Drive", Vector3.new(d[1], 0, d[2]), Vector3.new(d[3], 0.08, d[4]), DRIVE, { CastShadow = false })
		end
		-- (from the road's edge to the gate)
		box(model, gate, "Ramp", Vector3.new(0, -2, -5.25), Vector3.new(24, 2.02, 7.5), DRIVE, { CastShadow = false })
		box(model, gate, "Gateway", Vector3.new(0, 0, 0), Vector3.one, DARK, UNSEEN).CFrame = gate

		-- the walls
		local x, e = WIDE / 2, 1.5
		wall(model, point(-x + e, 0), point(-16.4, 0))
		wall(model, point(16.4, 0), point(x - e, 0))
		wall(model, point(x, e), point(x, DEEP - e))
		wall(model, point(x - e, DEEP), point(-x + e, DEEP))
		wall(model, point(-x, DEEP - e), point(-x, e))
		for _, c in { { -x, 0 }, { x, 0 }, { -x, DEEP }, { x, DEEP } } do
			place(model, "FortPost", on(c[1], c[2]), { light = WARM }, { { 0, 0, 0, 3.6, 13, 3.6, DARK } })
		end
		place(model, "FortGate", gate, { light = WARM }, {
			{ -14.2, 0, 0, 4.4, 17, 4.4, DARK },
			{ 14.2, 0, 0, 4.4, 17, 4.4, DARK },
			{ 0, 14, -1.45, 18.6, 3.6, 0.5, DARK },
		})
		letters(model, gate, "NameBoard", Vector3.new(0, 14.4, -1.76), Vector2.new(17.2, 2.8), "")

		-- the gate itself: one solid slab does the stopping, and carries what's seen
		local leaf = Instance.new("Model")
		leaf.Name = "GateLeaf"
		local slab = box(leaf, on(0, 3.1), "Slab", Vector3.new(0, 0.3, 0), Vector3.new(25, 10.2, 0.6), DARK)
		leaf.PrimaryPart = slab
		if kit.buildingTemplate("FortLeaf") then
			Meshes.unseen(slab)
			for _, p in Meshes.place(leaf, "FortLeaf", on(0, 3.1), {}):GetDescendants() do
				if p:IsA("BasePart") then
					p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
					local weld = Instance.new("WeldConstraint")
					weld.Part0, weld.Part1 = slab, p
					weld.Parent = p
					p.Anchored = false
				end
			end
		end
		leaf.Parent = model

		-- what's on it
		local porch = { 18, 0.8, WARM[3] }
		place(model, "FortHouse", on(-18, 95), { name = "House", light = porch }, {
			{ 0, 0, 0, 56, 12.6, 34, WALL },
			{ 6, 12.6, -2, 40, 12, 32, TIMBER },
			{ 0, 0, -17.1, 5, 8.4, 0.4, DARK },
		})
		local hall = place(model, "FortHall", on(-18, 97), { name = "Hall", light = porch }, {
			{ 0, 0, 0, 58, 20, 38, rgb(74, 62, 64) },
			{ 0, 20, 0, 40, 7, 38, DARK },
			{ 0, 0, -19.1, 7.6, 10, 0.4, DARK },
		})
		letters(hall, on(-18, 97), "HallBoard", Vector3.new(0, 13, -20.06), Vector2.new(10.4, 3.2), "")
		place(model, "FortTower", on(-52, 14), { name = "Tower", light = WARM }, {
			{ 0, 0, 0, 7, 24, 7, DARK },
			{ 0, 24, 0, 12, 9, 12, TIMBER },
		})
		place(model, "FortVault", on(-54, 46) * CFrame.Angles(0, math.rad(-90), 0), { name = "Vault", light = WARM }, { { 0, 0, 0, 20, 11, 15, WALL } })
		place(model, "FortFlag", on(17, 72), { name = "Flag" }, { { 0, 0, 0, 0.5, 30, 0.5, DARK }, { 6.4, 21, 0, 12, 8, 0.2, DARK, "Cloth" } })
		place(model, "FortGarage", on(44, 100), { light = porch }, { { 0, 0, 0, 34, 14, 28, WALL } })
		place(model, "FortYard", on(41, 20), nil, { { 0, 0, 0, 22, 9, 8.4, rgb(84, 62, 58) } })
		door(model, on(-18, 77.6), `compound{i}`, "compound", `{lot[1]}, Slackwater`)
		door(model, on(-18, 77.6), `stronghold{i}`, "stronghold", `{lot[1]}, Slackwater`)
		CarKiosks.put(model, on(44, 76), lot[1], { on(35.4, 72) * CFrame.new(0, 0.08, 0), on(52.6, 72) * CFrame.new(0, 0.08, 0) })
		model.Parent = folder
	end

	-- the gatehouse, for whoever there's no lot for, and parking across the road from it
	local house = Vector3.new(3377, TOP, 1612)
	local cf = CFrame.lookAt(house, house + EAST)
	local guard = Instance.new("Model")
	guard.Name = "Gatehouse"
	box(guard, CFrame.new(3382, TOP - 5, 1612), "YardGround", Vector3.zero, Vector3.new(40, 5, 56), YARD, { CastShadow = false })
	place(guard, "FortGuard", cf, { light = WARM }, {
		{ 0, 0, 0, 46, 13, 26, WALL },
		{ 0, 13, 2, 22, 9, 16, TIMBER },
		{ -10, 0, -13.1, 4.6, 8.2, 0.4, DARK },
		{ 10, 0, -13.1, 4.6, 8.2, 0.4, DARK },
	})
	for _, d in { { -10, "compound", "COMPOUNDS" }, { 10, "stronghold", "STRONGHOLDS" } } do
		door(guard, cf * CFrame.new(d[1], 0, -13.4), `{d[2]}Shared`, d[2], "The gatehouse, Slackwater")
		letters(guard, cf, "Sign", Vector3.new(d[1], 10.1, -14.06), Vector2.new(9.8, 1.4), d[3])
	end
	box(guard, CFrame.new(3465, TOP - 5, 1612), "Paving", Vector3.zero, Vector3.new(54, 5, 44), DRIVE, { CastShadow = false })
	CarKiosks.put(guard, CFrame.new(3464, TOP, 1620) * CFrame.Angles(0, math.rad(90), 0), "Slackwater south parking", {
		CFrame.new(3460, TOP, 1608) * CFrame.Angles(0, math.rad(90), 0),
		CFrame.new(3480, TOP, 1608) * CFrame.Angles(0, math.rad(90), 0),
	})
	guard.Parent = folder

	-- lamps along the road
	for _, l in { { -1, 1650 }, { 1, 1652 }, { -1, 1808 }, { 1, 1808 }, { -1, 1962 }, { 1, 1962 } } do
		local side = Vector3.new(ROAD + l[1] * (HALF + 3), 0.2, l[2])
		if kit.buildingTemplate("SlackLamp") then
			Meshes.place(folder, "SlackLamp", CFrame.lookAt(side, side - Vector3.new(l[1], 0, 0)), { light = LAMP })
		end
	end
	folder.Parent = town
	return folder
end

return SlackForts
