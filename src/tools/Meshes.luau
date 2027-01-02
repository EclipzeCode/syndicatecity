--!nocheck
-- v0.9 Puts down the models from art/blender/docks.py and joule.py (Assets.Buildings, adopted by
-- MeshImporter.adoptBundle). They collide by their own shapes, so nothing needs a hidden box.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Meshes = {}

local warned = {}

-- `cf` is where the model's origin goes (the middle of its foot, its front toward -Z). `look`:
--   name    the placed model's name
--   tints   { [part name]: Color3 }
--   scale   Vector3, stretches it along its own axes
--   light   { range, brightness, color, [4] = true for a spot pointing down }: the Lamp part then
--           comes on at dusk with it (the StreetLight tag). Without it the Lamp always glows.
function Meshes.place(parent: Instance, asset: string, cf: CFrame, look): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Buildings")
	local template = folder and folder:FindFirstChild(asset)
	if not template then
		if not warned[asset] then
			warned[asset] = true
			warn(`Meshes: {asset} isn't imported (MeshImporter.adoptBundle)`)
		end
		return nil
	end
	look = look or {}
	local model = template:Clone()
	model.Name = look.name or asset
	local scale = look.scale
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local at = p.CFrame -- (templates stand unrotated at the origin)
			if scale then
				p.Size *= scale
				at = CFrame.new(at.Position * scale)
			end
			p.CFrame = cf * at
			local tint = look.tints and look.tints[p.Name]
			if tint then
				p.Color = tint
			end
		end
	end
	model.WorldPivot = cf
	if model.PrimaryPart then
		model.PrimaryPart.PivotOffset = model.PrimaryPart.CFrame:ToObjectSpace(cf)
	end
	local lamp = look.light and model:FindFirstChild("Lamp")
	if lamp then
		lamp.Material = Enum.Material.SmoothPlastic
		local light = Instance.new(if look.light[4] then "SpotLight" else "PointLight")
		if look.light[4] then
			light.Face = Enum.NormalId.Bottom
			light.Angle = 130
		end
		light.Range, light.Brightness, light.Color = look.light[1], look.light[2], look.light[3]
		light.Enabled = false
		light.Parent = lamp
		CollectionService:AddTag(lamp, "StreetLight")
	end
	model.Parent = parent
	return model
end

-- `length` of something that comes in pieces `each` long (a wall, a hedge), centered on `cf` along
-- its X, stretched a little to fit.
function Meshes.run(parent: Instance, asset: string, cf: CFrame, length: number, each: number, look)
	local count = math.max(1, math.round(length / each))
	local step = length / count
	local settings = table.clone(look or {})
	settings.scale = (settings.scale or Vector3.one) * Vector3.new(step / each, 1, 1)
	for i = 1, count do
		Meshes.place(parent, asset, cf * CFrame.new((i - (count + 1) / 2) * step, 0, 0), settings)
	end
end

-- Makes a colliding part unseen without making it transparent. Roblox's camera goes straight
-- through anything see-through, so a pane of shop glass (and any hidden block) needs one of these
-- for the camera to stop at it. An empty mesh draws nothing.
function Meshes.unseen(part: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.Scale = Vector3.zero -- (an empty one is drawn as a small cube)
	mesh.Parent = part
	part.Transparency = 0
	part.CastShadow = false
end

-- Every invisible block in the map that collides (the road under its tiles, the box inside a
-- building's mesh) stops the camera too. Run when the map's finished. The world's edge doesn't
-- count: the sea goes on past it. Nor do the motel's railings, which are seen through.
function Meshes.stopCamera(map: Instance): number
	local count = 0
	for _, p in map:GetDescendants() do
		if p:IsA("Part") and p.CanCollide and p.Transparency > 0.95 and p.Name ~= "Boundary" and p.Name ~= "MotelRail" and not p:FindFirstChildWhichIsA("DataModelMesh") then
			Meshes.unseen(p)
			count += 1
		end
	end
	return count
end

return Meshes
