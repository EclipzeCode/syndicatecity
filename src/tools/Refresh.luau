--!nocheck
-- Swaps a model that's been remade in Blender into the map, wherever the old one stands, without
-- building the map again: every copy keeps its place, its size, its paint and what's been put on it
-- (signs' lettering, windows that light at night), and gets the new shapes.
--
--   Refresh.adopt(list, imported)   puts the old templates by and makes new ones of an imported bundle
--   Refresh.swap(workspace.Map)     changes the copies over, then forgets the old templates
--
-- `list` is the bundle's manifest (art/export/bundles/<name>.json, decoded), `imported` the model
-- File > Import 3D made of its FBX. Adopt as many bundles as there are, then swap once.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local MeshImporter = require(script.Parent.MeshImporter)
local Optimize = require(script.Parent.Optimize)

local Refresh = {}

local STASH = "OldTemplates"
-- what a copy may have been given that its template hasn't
local LOOKS = { "Color", "Transparency", "Reflectance", "Material", "CanCollide", "CanQuery" }

local function stash(): Folder
	local folder = ServerStorage:FindFirstChild(STASH)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = STASH
		folder.Parent = ServerStorage
	end
	return folder
end

local function template(name: string): Model?
	for _, category in { "Buildings", "Nature" } do
		local folder = ServerStorage.Assets:FindFirstChild(category)
		local found = folder and folder:FindFirstChild(name)
		if found then
			return found
		end
	end
	return nil
end

-- Puts a copy of a template by, before a new one takes its name.
function Refresh.keep(name: string)
	local old = template(name)
	if old and not stash():FindFirstChild(name) then
		old:Clone().Parent = stash()
	end
end

function Refresh.adopt(list, imported: Instance): { string }
	for _, data in list do
		Refresh.keep(data.name)
	end
	if table.find(MeshImporter.Nature, list[1].name) then
		return MeshImporter.adoptNamed(list, imported)
	end
	return MeshImporter.adoptBundle(list, imported)
end

-- Where a placed part's model has its origin, and how far it's been scaled along each axis.
local function standing(p: BasePart, old: BasePart): (CFrame, Vector3)
	local scale = p.Size / old.Size
	return p.CFrame * CFrame.new(-old.Position * scale), scale
end

local function volume(p: BasePart): number
	return p.Size.X * p.Size.Y * p.Size.Z
end

type Copy = {
	name: string,
	frame: CFrame,
	scale: Vector3,
	main: Model,
	detail: Model?,
	parts: { [string]: BasePart },
}

-- Every copy of the old templates under `root`.
local function copies(root: Instance): { Copy }
	local shapes: { [string]: { [string]: BasePart } } = {}
	for _, old in stash():GetChildren() do
		for _, p in old:GetChildren() do
			if p:IsA("MeshPart") then
				shapes[p.MeshId] = shapes[p.MeshId] or {}
				shapes[p.MeshId][old.Name] = p
			end
		end
	end
	local models: { [Instance]: { BasePart } } = {}
	for i, p in root:GetDescendants() do
		if p:IsA("MeshPart") and shapes[p.MeshId] then
			models[p.Parent] = models[p.Parent] or {}
			table.insert(models[p.Parent], p)
		end
		if i % 20000 == 0 then
			task.wait()
		end
	end
	local found, details = {}, {}
	for model, parts in models do
		-- (some assets share a door or a plinth: it's the one most of its parts belong to)
		local score, name = {}, nil
		for _, p in parts do
			for asset in shapes[p.MeshId] do
				score[asset] = (score[asset] or 0) + 1
			end
		end
		for asset, n in score do
			if not name or n > score[name] or (n == score[name] and asset < name) then
				name = asset
			end
		end
		local byName, biggest = {}, nil
		for _, p in parts do
			local old = shapes[p.MeshId][name]
			if old then
				byName[old.Name] = p
				if not biggest or volume(old) > volume(shapes[biggest.MeshId][name]) then
					biggest = p
				end
			end
		end
		local frame, scale = standing(biggest, shapes[biggest.MeshId][name])
		local copy = { name = name, frame = frame, scale = scale, main = model, parts = byName }
		-- a tall building's street-level parts stand in a model of their own (Tools.Optimize)
		table.insert(if string.sub(model.Name, -6) == "Detail" then details else found, copy)
	end
	for _, detail in details do
		local whole
		for _, copy in found do
			if not copy.detail and copy.name == detail.name and (copy.frame.Position - detail.frame.Position).Magnitude < 1 then
				whole = copy
				break
			end
		end
		if whole then
			whole.detail = detail.main
			for name, p in detail.parts do
				whole.parts[name] = p
			end
		else
			table.insert(found, detail)
		end
	end
	return found
end

-- Gives a new part what the copy's old one had that its template didn't.
local function dress(new: BasePart, was: BasePart, old: BasePart)
	for _, look in LOOKS do
		if was[look] ~= old[look] then
			new[look] = was[look]
		end
	end
	new.CastShadow = was.CastShadow
	for key, value in was:GetAttributes() do
		if old:GetAttribute(key) == nil then
			-- (what glass looks like by day is the new model's business, unless it was painted)
			new:SetAttribute(key, if key == "DayColor" and value == old.Color then new.Color else value)
		end
	end
	for _, tag in CollectionService:GetTags(was) do
		CollectionService:AddTag(new, tag)
	end
	for _, child in was:GetChildren() do
		child.Parent = new
	end
end

local function change(copy: Copy)
	local old, new = stash()[copy.name], template(copy.name)
	local primary = copy.main.PrimaryPart
	local fresh = {}
	for _, piece in new:GetChildren() do
		local was = copy.parts[piece.Name]
		local before = old:FindFirstChild(piece.Name)
		-- (a part that was taken off this copy stays off: a rock's moss, a small fountain's top bowl. What
		-- the rest stands on is put back)
		if before and not was and piece.Name ~= "Trunk" and piece.Name ~= "Rock" then
			continue
		end
		local p = piece:Clone()
		p.Size = piece.Size * copy.scale
		p.CFrame = copy.frame * CFrame.new(piece.Position * copy.scale)
		p.PivotOffset = if piece == new.PrimaryPart then CFrame.new(-piece.Position * copy.scale) else CFrame.identity
		if was then
			dress(p, was, before)
		end
		p.CanTouch = false
		table.insert(fresh, { p, if copy.detail and Optimize.isStreetLevel(p.Name) then copy.detail else copy.main, was ~= nil })
	end
	for _, p in copy.parts do
		p:Destroy()
	end
	for _, item in fresh do
		item[1].Parent = item[2]
		Optimize.trim(item[1], item[3])
		if primary and item[1].Name == new.PrimaryPart.Name then
			copy.main.PrimaryPart = item[1]
		end
	end
end

-- Changes over every copy under `root`. `keepOld`: hold on to the old templates (to swap another root).
function Refresh.swap(root: Instance, keepOld: boolean?): string
	local count: { [string]: number } = {}
	local list = copies(root)
	for i, copy in list do
		change(copy)
		count[copy.name] = (count[copy.name] or 0) + 1
		if i % 60 == 0 then
			task.wait()
		end
	end
	if not keepOld then
		stash():Destroy()
	end
	local names = {}
	for name, n in count do
		table.insert(names, `{name} {n}`)
	end
	table.sort(names)
	return `Refresh: {#list} copies changed ({table.concat(names, ", ")})`
end

return Refresh
