--!strict
-- The two ends of the railway (SideProps.railway): a hill over each, a stone portal in the front of it with
-- a walled cutting leading in, and a tunnel that gets darker till there's nothing to see. Trains come and go
-- (Rail.isOut) behind the last of the dark. The stone's from art/blender/rail.py once it's been imported.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Rail = require(ReplicatedStorage.Shared.Rail)
local PropKit = require(script.Parent.PropKit)

local rgb = Color3.fromRGB
local part = PropKit.part
local RailEnds = {}

local STONE, STONE_B, DRESSED, DARK = rgb(172, 162, 148), rgb(158, 148, 136), rgb(206, 198, 182), rgb(46, 48, 58)
-- the opening: half as wide, where it starts to round over, and how much higher it goes
local HALF, SPRING, RISE = 8, 8.6, 8.4
-- how far in the dark is complete, how many sheets of it there are on the way, and how far they start in
local BLACK, SHEETS, FIRST = 41, 8, 11
local SHEET_CLEAR = 0.64
-- one length of the tunnel's lining, and what's kept clear of earth for it
local LINING = 24
local CLEAR_WIDE, CLEAR_HIGH, CLEAR_LONG = 12, 26, 54
-- the hill: how far to the sides and back it goes
local WIDE, LONG = 76, 142

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- How high the hill is `u` to the side of the line and `d` into it from the portal.
local function hill(u: number, d: number): number
	local along
	if d < -36 then
		along = 1.6 * smooth((d + 46) / 10)
	elseif d < 0 then
		along = 1.6 + (d + 36) * 0.5
	elseif d < 40 then
		along = 19.6 + 8.4 * smooth(d / 6) + 8 * smooth((d - 6) / 36)
	else
		along = 36 * (1 - smooth((d - 56) / (LONG - 56)))
	end
	local side = 1 - smooth((math.abs(u) - 24) / (WIDE - 24))
	local rough = math.noise(u / 24, d / 24, 3.7) * 5 * smooth((d - 8) / 20)
	return math.max(0, along * side + rough * math.min(1, along * side / 10))
end

-- Whether it's kept open: the tunnel, the cutting, and where the portal's wall is.
local function open(u: number, y: number, d: number): boolean
	u = math.abs(u)
	if d < 5 then
		return u < (if d > -2 then 23 else 20) and d > -50
	end
	return d < CLEAR_LONG and u < CLEAR_WIDE and y < CLEAR_HIGH
end

local function raise(portal: CFrame)
	local a, b = portal * Vector3.new(-WIDE, 0, -48), portal * Vector3.new(WIDE, 0, LONG)
	local low = Vector3.new(math.min(a.X, b.X), -8, math.min(a.Z, b.Z))
	local high = Vector3.new(math.max(a.X, b.X), 44, math.max(a.Z, b.Z))
	local region = Region3.new(low, high):ExpandToGrid(4)
	local corner = region.CFrame.Position - region.Size / 2
	-- (by channel, which keeps the painted ground's own materials: see Tools/Drylands)
	local channels = workspace.Terrain:ReadVoxelChannels(region, 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
	local materials, fill = channels.SolidMaterialIndex, channels.SolidOccupancy
	for i = 1, #fill do
		local column = fill[i]
		for k = 1, #column[1] do
			local x, z = corner.X + i * 4 - 2, corner.Z + k * 4 - 2
			local at = portal:PointToObjectSpace(Vector3.new(x, portal.Y, z))
			local top = hill(at.X, at.Z)
			if top > 0.5 then
				-- (of whatever the ground's made of there)
				local earth = materials[i][1][k]
				for j = #column, 1, -1 do
					if column[j][k] > 0.2 then
						earth = materials[i][j][k]
						break
					end
				end
				for j = 1, #column do
					local row = column[j]
					local y = corner.Y + j * 4 - 2
					local full = math.clamp((top - y + 2) / 4, 0, 1)
					if full > row[k] and not open(at.X, y, at.Z) then
						row[k] = full
						materials[i][j][k] = earth
					end
				end
			end
		end
	end
	workspace.Terrain:WriteVoxelChannels(region, 4, { SolidMaterialIndex = materials, SolidOccupancy = fill, LiquidOccupancy = channels.LiquidOccupancy })
end

-- What was growing there goes up with the ground, or goes if it's in the way.
local function lift(portal: CFrame)
	local map = workspace:FindFirstChild("Map")
	if not map then
		return
	end
	for _, name in { "Greenery", "Drylands" } do
		local folder = map:FindFirstChild(name)
		for _, square in if folder then folder:GetChildren() else {} do
			local middle = if square:IsA("Model") then square:GetPivot().Position else nil
			if not middle or ((middle - portal.Position) * Vector3.new(1, 0, 1)).Magnitude > 600 then
				continue
			end
			for _, plant in square:GetChildren() do
				if not plant:IsA("Model") then
					continue
				end
				local box, size = plant:GetBoundingBox()
				local at = portal:PointToObjectSpace(box.Position)
				if math.abs(at.X) > WIDE or at.Z < -46 or at.Z > LONG or math.max(size.X, size.Z) > 40 then
					continue
				end
				local up = hill(at.X, at.Z)
				if math.abs(at.X) < 25 and at.Z < 8 then
					plant:Destroy()
				elseif up > 1 then
					plant:PivotTo(plant:GetPivot() + Vector3.new(0, up - 0.4, 0))
				end
			end
		end
	end
end

local function template(name: string): Instance?
	local assets = ServerStorage:FindFirstChild("Assets")
	for _, category in if assets then assets:GetChildren() else {} do
		local found = category:FindFirstChild(name)
		if found then
			return found
		end
	end
	return nil
end

local function plant(parent: Instance, portal: CFrame, names: { string }, seed: number)
	local random = Random.new(seed)
	local placed: { Vector3 } = {}
	local model = Instance.new("Model")
	model.Name = "Hillside"
	for i = 1, 90 do
		if #placed >= 30 then
			break
		end
		local u, d = random:NextNumber(-60, 60), random:NextNumber(-30, 118)
		local tall = #placed % 3 ~= 2
		local up = hill(u, d)
		local spot = Vector3.new(u, 0, d)
		local clear = up > 5 and (math.abs(u) > 26 or d > 14)
		for _, other in placed do
			clear = clear and (other - spot).Magnitude > 13
		end
		local source = if clear then template(names[if tall then 1 + i % (#names - 2) else #names - i % 2]) else nil
		if source then
			table.insert(placed, spot)
			local at = portal * CFrame.new(u, up - portal.Y - 0.9, d) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
			for _, child in source:GetChildren() do
				if child:IsA("BasePart") then
					local copy = child:Clone()
					copy.Anchored = true
					copy.CFrame = at * child.CFrame
					copy.Parent = model
				end
			end
		end
	end
	model.Parent = parent
end

-- the portal and the lining in plain parts, until the models are in
local function plainPortal(m: Model, at: CFrame)
	local function put(name: string, size: Vector3, cf: CFrame, color: Color3): Part
		return part(m, name, size, at * cf, color)
	end
	for _, s in { -1, 1 } do
		put("Wall", Vector3.new(15, 27, 3.2), CFrame.new(s * 15.5, 10.5, 1.6), STONE)
		put("Dressed", Vector3.new(3.6, 27, 1.4), CFrame.new(s * 21.1, 10.5, -0.5), STONE_B)
		put("Dressed", Vector3.new(4.4, 1.2, 4.6), CFrame.new(s * 21.1, 24.6, 0.9), DRESSED)
		for i = 0, 4 do
			put("Dressed", Vector3.new(if i % 2 == 0 then 2.2 else 2.7, 1.8, 1.5), CFrame.new(s * (HALF + if i % 2 == 0 then 1 else 1.25), 0.2 + i * 1.83, -0.2), DRESSED)
		end
		-- the cutting's wall: a wedge down to a pier, with a coping along it
		local wall = Instance.new("WedgePart")
		wall.Name, wall.Anchored, wall.Material, wall.Color = "Wall", true, Enum.Material.SmoothPlastic, STONE
		wall.Size = Vector3.new(2.4, 18, 36)
		wall.CFrame = at * CFrame.new(s * 18.6, 11.6, -18.2)
		wall.Parent = m
		put("Wall", Vector3.new(2.4, 5.6, 36), CFrame.new(s * 18.6, -0.2, -18.2), STONE)
		put("Dressed", Vector3.new(3.2, 0.7, 40.4), CFrame.lookAt(Vector3.new(s * 18.6, 20.9, -0.2), Vector3.new(s * 18.6, 2.9, -36.2)) * CFrame.new(0, 0, -20.1), DRESSED)
		put("Dressed", Vector3.new(3.4, 7.6, 3), CFrame.new(s * 18.6, 0.8, -37.4), STONE_B)
		put("Dressed", Vector3.new(4, 0.7, 3.6), CFrame.new(s * 18.6, 4.9, -37.4), DRESSED)
	end
	for i = 0, 7 do
		local x = -7 + i * 2
		local under = SPRING + RISE * math.sqrt(1 - (math.max(0, math.abs(x) - 1) / HALF) ^ 2)
		put("Wall", Vector3.new(2, 24 - under, 3.2), CFrame.new(x, (24 + under) / 2, 1.6), STONE)
	end
	for i = 0, 14 do
		local turn = math.pi * (i + 0.5) / 15
		local long = if i == 7 then 3.4 elseif i % 2 == 0 then 2.2 else 2.7
		put("Dressed", Vector3.new(long, 1.95, if i == 7 then 2 else 1.6), CFrame.new(0, SPRING, -0.2) * CFrame.Angles(0, 0, turn) * CFrame.new(HALF - 0.1 + long / 2, 0, 0), DRESSED)
	end
	put("Dressed", Vector3.new(38.6, 1.2, 1.6), CFrame.new(0, 22.8, -0.6), DRESSED)
	put("Wall", Vector3.new(37, 2, 1.9), CFrame.new(0, 24.5, 0.9), STONE)
	put("Dressed", Vector3.new(37.4, 0.6, 2.5), CFrame.new(0, 25.7, 0.9), DRESSED)
	put("Dressed", Vector3.new(15, 3.6, 1.2), CFrame.new(0, 25, -0.3), DRESSED)
	put("Dark", Vector3.new(13.4, 2.2, 0.1), CFrame.new(0, 25.04, -0.9), DARK)
end

local function plainTunnel(m: Model, at: CFrame)
	for _, s in { -1, 1 } do
		part(m, "Lining", Vector3.new(1.4, 11.4, LINING), at * CFrame.new(s * (HALF + 1.2), 2.9, LINING / 2), STONE_B)
		part(m, "Walk", Vector3.new(2.4, 1.3, LINING), at * CFrame.new(s * 7.2, 0, LINING / 2), STONE)
	end
	for i = 0, 8 do
		part(m, "Lining", Vector3.new(1.4, 3.6, LINING), at * CFrame.new(0, SPRING, LINING / 2) * CFrame.Angles(0, 0, math.pi * (i + 0.5) / 9) * CFrame.new(HALF + 1.2, 0, 0), STONE_B)
	end
end

local function glow(parent: Instance, at: CFrame, range: number, bright: number)
	PropKit.light(PropKit.hidden(parent, "Glow", Vector3.one, at), rgb(255, 214, 150), range, bright)
end

-- One end. `portal`: the top of the ballast at its opening, facing out of it.
local function build(parent: Instance, portal: CFrame, name: string, trees: { string }, seed: number)
	raise(portal)
	lift(portal)
	local model = Instance.new("Model")
	model.Name = "Tunnel"
	PropKit.put(model, "RailPortal", portal, nil, function(m)
		plainPortal(m, portal)
	end)
	PropKit.words(model, Vector3.new(12.6, 1.8, 0.1), portal * CFrame.new(0, 25.04, -1.02), name, rgb(240, 214, 150))
	for i = 0, 1 do
		local at = portal * CFrame.new(0, 0, 3.2 + i * LINING)
		PropKit.put(model, "RailTunnel", at, nil, function(m)
			plainTunnel(m, at)
		end)
	end
	for _, s in { -1, 1 } do
		glow(model, portal * CFrame.new(s * 14, 11.8, -3.4), 20, 0.7)
	end
	glow(model, portal * CFrame.new(0, 10, 15), 16, 0.5)
	-- the dark, a sheet at a time
	for i = 0, SHEETS do
		local last = i == SHEETS
		local depth = if last then BLACK else FIRST + (BLACK - FIRST) * i / SHEETS
		local sheet = part(model, "Dark", Vector3.new(HALF * 2 + 1.4, 21, 0.2), portal * CFrame.new(0, 8, depth), rgb(0, 0, 0))
		sheet.Transparency = if last then 0 else SHEET_CLEAR
		sheet.CanCollide, sheet.CanTouch, sheet.CanQuery, sheet.CastShadow = last, false, last, false
	end
	plant(model, portal, trees, seed)
	model.Parent = parent
end

function RailEnds.build(parent: Instance)
	local first, last = Rail.at(Rail.Portal), Rail.at(Rail.Length - Rail.Portal)
	build(parent, CFrame.lookAlong(first.Position, first.LookVector), "MESA TUNNEL", { "DesertJoshua", "DesertOak", "DesertJoshuaB", "CactusTall", "DesertSage", "DesertAgave" }, 5)
	build(parent, CFrame.lookAlong(last.Position, -last.LookVector), "SOUTH WOODS TUNNEL", { "TreePine", "TreeRound", "TreeTall", "Bush", "RockA" }, 8)
end

return RailEnds
