--!strict
-- The odd loads (Config.Runs.Traits with a Load), which ride on the roof where everyone can see
-- them, and the police helicopter. From ServerStorage.Assets.Environment (art/blender/odd.py) once
-- those are in; plain parts until then. Each has a middle ("Root") everything's welded to: a load's is
-- at its feet, the helicopter's in the middle of its cabin, front toward -Z.

local ServerStorage = game:GetService("ServerStorage")

local OddProps = {}

local rgb = Color3.fromRGB

local function join(model: Model, root: BasePart, p: BasePart)
	p.Anchored = false
	p.Massless = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	local weld = Instance.new("Weld")
	weld.Name = "Hold"
	weld.Part0, weld.Part1 = root, p
	weld.C0 = root.CFrame:ToObjectSpace(p.CFrame)
	weld.Parent = p
	p.Parent = model
end

type Block = { name: string, size: Vector3, at: CFrame, color: Color3, shape: Enum.PartType?, material: Enum.Material?, clear: number? }

local function b(name: string, sx: number, sy: number, sz: number, x: number, y: number, z: number, color: Color3, turn: CFrame?): Block
	return { name = name, size = Vector3.new(sx, sy, sz), at = CFrame.new(x, y, z) * (turn or CFrame.new()), color = color }
end

local HIDE, HORN, DARK = rgb(238, 230, 214), rgb(140, 118, 92), rgb(52, 48, 50)
local WOOD, IVORY = rgb(58, 38, 34), rgb(246, 242, 232)
local NAVY, WHITE = rgb(42, 62, 118), rgb(240, 242, 246)

local PLAIN: { [string]: { Block } } = {
	Goat = {
		b("Body", 1.3, 1.4, 2.7, 0, 1.9, 0, HIDE),
		b("Head", 0.8, 0.9, 1.1, 0, 3, -1.6, HIDE),
		b("Beard", 0.3, 0.6, 0.3, 0, 2.4, -1.9, HORN),
		b("Leg", 0.35, 1.3, 0.35, -0.4, 0.65, -0.9, HIDE),
		b("Leg", 0.35, 1.3, 0.35, 0.4, 0.65, -0.9, HIDE),
		b("Leg", 0.35, 1.3, 0.35, -0.4, 0.65, 0.9, HIDE),
		b("Leg", 0.35, 1.3, 0.35, 0.4, 0.65, 0.9, HIDE),
		b("Horn", 0.2, 0.8, 0.2, -0.25, 3.7, -1.35, HORN, CFrame.Angles(0.5, 0, 0)),
		b("Horn", 0.2, 0.8, 0.2, 0.25, 3.7, -1.35, HORN, CFrame.Angles(0.5, 0, 0)),
	},
	Piano = {
		b("Body", 5, 1.1, 4.6, 0, 2.2, 0.2, WOOD),
		b("Lid", 5.1, 0.2, 4.4, 0, 3.6, 0.6, WOOD, CFrame.Angles(0, 0, 0.35)),
		b("Keys", 4.4, 0.2, 0.8, 0, 2.5, -2.4, IVORY),
		b("Leg", 0.4, 1.7, 0.4, -2, 0.85, -1.6, WOOD),
		b("Leg", 0.4, 1.7, 0.4, 2, 0.85, -1.6, WOOD),
		b("Leg", 0.4, 1.7, 0.4, 0, 0.85, 2, WOOD),
	},
	IceBlock = {
		{ name = "Ice", size = Vector3.new(3.6, 2.6, 3.6), at = CFrame.new(0, 1.5, 0), color = rgb(176, 222, 246), material = Enum.Material.Ice, clear = 0.25 },
		b("Pallet", 4.2, 0.3, 4.2, 0, 0.15, 0, rgb(168, 122, 82)),
	},
	TickingCrate = {
		b("Crate", 3, 2.4, 3, 0, 1.2, 0, rgb(150, 108, 64)),
		b("Band", 3.1, 0.35, 3.1, 0, 1.2, 0, rgb(240, 180, 40)),
		b("Clock", 1.6, 0.9, 0.3, 0, 1.75, 1.6, DARK),
	},
	PoliceHelicopter = {
		b("Body", 4.6, 4.2, 9, 0, 0, 0, NAVY),
		b("Glass", 4, 2.6, 2.4, 0, 0.6, -5, rgb(54, 74, 98)),
		b("Boom", 1.2, 1.4, 10, 0, 0.9, 9, WHITE),
		b("Fin", 0.4, 4, 2.4, 0, 2.6, 13.2, NAVY),
		b("Mast", 0.7, 1.6, 0.7, 0, 2.8, 0, DARK),
		b("Rotor", 22, 0.2, 1.1, 0, 3.7, 0, DARK),
		b("TailRotor", 0.2, 4.2, 0.5, 0.5, 2.4, 13.6, DARK),
		b("Skid", 0.4, 0.4, 9, -2.3, -3.2, 0, DARK),
		b("Skid", 0.4, 0.4, 9, 2.3, -3.2, 0, DARK),
		b("Lamp", 1, 0.8, 1, 0, -2.3, -3.4, WHITE),
	},
}

function OddProps.make(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one
	root.Transparency = 1
	root.CanCollide, root.CanTouch, root.CanQuery = false, false, false
	root.Massless = true
	root.Parent = model
	model.PrimaryPart = root
	local assets = ServerStorage:FindFirstChild("Assets")
	local category = assets and assets:FindFirstChild("Environment")
	local template = category and category:FindFirstChild(name)
	if template then
		for _, source in template:GetChildren() do
			if source:IsA("BasePart") then
				local p = source:Clone()
				join(model, root, p)
			end
		end
	else
		for _, block in PLAIN[name] do
			local p = Instance.new("Part")
			p.Name = block.name
			p.Size = block.size
			p.CFrame = block.at
			p.Color = block.color
			p.Material = block.material or Enum.Material.SmoothPlastic
			p.Transparency = block.clear or 0
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			join(model, root, p)
		end
	end
	return model
end

-- Makes everything on a load `scale` times the size it was made (ice, melting).
function OddProps.scale(model: Model, scale: number)
	for _, p in model:GetChildren() do
		local weld = p:FindFirstChild("Hold")
		if p:IsA("BasePart") and weld and weld:IsA("Weld") and p.Name ~= "Pallet" then
			local size = p:GetAttribute("Full") or p.Size
			local at = p:GetAttribute("FullAt") or weld.C0
			p:SetAttribute("Full", size)
			p:SetAttribute("FullAt", at)
			p.Size = (size :: Vector3) * scale
			local full = at :: CFrame
			weld.C0 = full.Rotation + full.Position * scale
		end
	end
end

return OddProps
