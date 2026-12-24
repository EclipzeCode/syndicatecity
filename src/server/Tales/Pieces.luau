--!strict
-- The tales' places, props and clothes, from the lists Blender writes (CoastParts and the rest): every
-- model as plain Roblox parts, with named spots and lamps. Once a model's been imported (its template's in
-- ServerStorage.Assets.Environment) that's what's seen, and the plain parts stay as what's walked on.
--
-- A list's `parts`: "B x y z sx sy sz qx qy qz qw;…". B a block, C a cylinder along x, W a wedge, S a ball;
-- without a turn when it has none.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Pieces = {}

type Mat = { key: string, color: { number }, kind: string, solid: boolean, parts: string }
type Spec = { mats: { Mat }, spots: { { any } }, lights: { { any } } }
export type Piece = {
	model: Model,
	-- places in it, by name, looking along -Z
	spots: { [string]: CFrame },
	-- how many parts it's made of
	count: number,
}
export type Options = {
	-- drawn only: nothing to bump into or stand on
	ghost: boolean?,
	-- its Glow parts go off by day
	nightGlow: boolean?,
	noLights: boolean?,
	scale: number?,
}

local LISTS = { "CoastParts", "EstateParts", "WoodsParts", "TalesParts", "CastParts" }
local SHAPES = { B = Enum.PartType.Block, C = Enum.PartType.Cylinder, W = Enum.PartType.Wedge, S = Enum.PartType.Ball }
-- plain parts smaller than this (their two longest sides, multiplied) aren't worth bumping into once
-- there's a mesh to look at
local WORTH = 1.5
-- parts made before letting the server breathe
local AT_ONCE = 400

local specs: { [string]: Spec } = {}
for _, list in LISTS do
	for name, spec in require(script.Parent:FindFirstChild(list)) :: any do
		specs[name] = spec
	end
end

function Pieces.has(name: string): boolean
	return specs[name] ~= nil
end

function Pieces.names(): { string }
	local list = {}
	for name in specs do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end

local function templateOf(name: string): Instance?
	local assets = ServerStorage:FindFirstChild("Assets")
	local category = assets and assets:FindFirstChild("Environment")
	return category and category:FindFirstChild(name)
end

-- Where a place's spots are when it stands at `at`, without building it.
function Pieces.spots(name: string, at: CFrame, scale: number?): { [string]: CFrame }
	local spots = {}
	for _, s in specs[name].spots do
		spots[s[1]] = at * CFrame.new(Vector3.new(s[2], s[3], s[4]) * (scale or 1)) * CFrame.Angles(0, math.rad(s[5]), 0)
	end
	return spots
end

local function round(size: Vector3): boolean
	return math.max(size.X, size.Y, size.Z) - math.min(size.X, size.Y, size.Z) < 0.02
end

-- Builds `name` with its foot at `at`. Yields now and then when it's big.
function Pieces.make(name: string, at: CFrame, parent: Instance?, options: Options?): Piece
	local spec = specs[name]
	assert(spec, `no piece called {name}`)
	local o: Options = options or {}
	local scale = o.scale or 1
	local template = templateOf(name)
	local model = Instance.new("Model")
	model.Name = name
	local count = 0
	local function done(p: BasePart, solid: boolean)
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery = solid, false, solid
		p.Parent = model
		count += 1
		if count % AT_ONCE == 0 and parent then
			task.wait()
		end
	end
	if template then
		for _, child in template:GetChildren() do
			if child:IsA("BasePart") then
				local copy = child:Clone()
				copy.Size *= scale
				copy.CFrame = at * CFrame.new(child.Position * scale) * child.CFrame.Rotation
				if o.nightGlow and copy.Name == "Glow" then
					CollectionService:AddTag(copy, "StreetLight")
				end
				done(copy, false)
			end
		end
	end
	for _, mat in spec.mats do
		local color = Color3.fromRGB(mat.color[1], mat.color[2], mat.color[3])
		local solid = mat.solid and not o.ghost
		if template and not solid then
			continue
		end
		for word in string.gmatch(mat.parts, "[^;]+") do
			local v = string.split(word, " ")
			local size = Vector3.new(tonumber(v[5]) :: number, tonumber(v[6]) :: number, tonumber(v[7]) :: number) * scale
			if template and size.X * size.Y * size.Z / math.min(size.X, size.Y, size.Z) < WORTH then
				continue
			end
			local place = Vector3.new(tonumber(v[2]) :: number, tonumber(v[3]) :: number, tonumber(v[4]) :: number) * scale
			local turn = if v[8] then CFrame.new(0, 0, 0, tonumber(v[8]) :: number, tonumber(v[9]) :: number, tonumber(v[10]) :: number, tonumber(v[11]) :: number) else CFrame.identity
			local p = Instance.new("Part")
			p.Name = mat.key
			local shape = SHAPES[v[1]]
			if v[1] == "S" and not round(size) then
				-- (a ball part's always round: this one's an egg)
				local egg = Instance.new("SpecialMesh")
				egg.MeshType = Enum.MeshType.Sphere
				egg.Parent = p
				shape = Enum.PartType.Block
			end
			p.Shape = shape
			p.Size = size
			p.CFrame = at * CFrame.new(place) * turn
			p.Color = color
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.Material = if mat.kind == "neon" then Enum.Material.Neon elseif mat.kind == "glass" then Enum.Material.Glass else Enum.Material.SmoothPlastic
			p.Transparency = if template then 1 elseif mat.kind == "glass" then 0.45 else 0
			p.CastShadow = not template and mat.kind == "plain" and size.Magnitude > 3
			if o.nightGlow and mat.kind == "neon" and not template then
				CollectionService:AddTag(p, "StreetLight")
			end
			done(p, solid)
		end
	end
	if not o.noLights then
		for _, l in spec.lights do
			local lamp = Instance.new("Part")
			lamp.Name = "Lamp"
			lamp.Size = Vector3.new(0.2, 0.2, 0.2)
			lamp.Transparency = 1
			lamp.CastShadow = false
			lamp.CFrame = at * CFrame.new(Vector3.new(l[1], l[2], l[3]) * scale)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(l[4], l[5], l[6])
			light.Range = l[7]
			light.Brightness = l[8] * 0.3
			light.Parent = lamp
			if l[9] then
				CollectionService:AddTag(lamp, "StreetLight")
			end
			done(lamp, false)
		end
	end
	model.WorldPivot = at
	model.Parent = parent
	return { model = model, spots = Pieces.spots(name, at, scale), count = count }
end

-- A prop or something to wear: loose, in one piece, held by its invisible PrimaryPart ("Handle", at 0).
-- Its spots are attachments on that.
function Pieces.prop(name: string, parent: Instance?): Model
	local piece = Pieces.make(name, CFrame.identity, nil, { ghost = true })
	local model = piece.model
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	handle.CanCollide, handle.CanTouch, handle.CanQuery, handle.CastShadow = false, false, false, false
	handle.CFrame = CFrame.identity
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = handle, p
			weld.Parent = p
		end
	end
	for spot, at in piece.spots do
		local attachment = Instance.new("Attachment")
		attachment.Name = spot
		attachment.CFrame = at
		attachment.Parent = handle
	end
	handle.Anchored = true
	handle.Parent = model
	model.PrimaryPart = handle
	model.Parent = parent
	return model
end

return Pieces
