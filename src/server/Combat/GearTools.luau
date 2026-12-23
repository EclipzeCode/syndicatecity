--!strict
-- The weapons as Tools, built from parts: chunky and a little toy-like, in one family of dark metal
-- with an amber stripe. What each one does is in Shared/Weapons; CombatService hands them out.
-- A mesh from ServerStorage.Assets.Gear (named after the weapon) takes a tool's place once it's
-- imported: its parts are welded to the handle, which keeps the grip and the muzzle where they are.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Weapons = require(ReplicatedStorage.Shared.Weapons)

local GearTools = {}

local AMBER = Color3.fromRGB(255, 176, 48)
local METAL = Color3.fromRGB(58, 60, 70)
local DARK = Color3.fromRGB(34, 35, 42)

local function newHandle(tool: Tool, size: Vector3, color: Color3): Part
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = size
	handle.Color = color
	handle.Material = Enum.Material.SmoothPlastic
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Parent = tool
	return handle
end

local function point(handle: BasePart, name: string, position: Vector3)
	local at = Instance.new("Attachment")
	at.Name = name
	at.Position = position
	at.Parent = handle
end

-- `moves`: on a Weld, whose C0 can be animated, rather than fixed in place.
local function gunPart(tool: Tool, handle: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, moves: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CFrame = handle.CFrame * offset
	if moves then
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = p
		weld.C0 = offset
		weld.Parent = p
	else
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = p
		weld.Parent = p
	end
	p.Parent = tool
	return p
end

-- Chunky, slightly toy-like pistol built from parts (a Blender mesh replaces it later).
local function buildPistol(tool: Tool)
	tool.Grip = CFrame.new(0, -0.45, 0.35)

	local body = Color3.fromRGB(58, 60, 70)
	local dark = Color3.fromRGB(34, 35, 42)
	-- the frame, with everything else welded to it
	local handle = newHandle(tool, Vector3.new(0.4, 0.28, 1.75), body)

	local rake = CFrame.Angles(math.rad(-15), 0, 0)
	gunPart(tool, handle, "Grip", Vector3.new(0.4, 1.05, 0.55), CFrame.new(0, -0.62, 0.55) * rake, body)
	gunPart(tool, handle, "GripPanel", Vector3.new(0.46, 0.7, 0.36), CFrame.new(0, -0.6, 0.55) * rake, dark)
	gunPart(tool, handle, "Mag", Vector3.new(0.34, 0.16, 0.5), CFrame.new(0, -0.62, 0.55) * rake * CFrame.new(0, -0.58, 0), dark)
	gunPart(tool, handle, "Guard", Vector3.new(0.14, 0.1, 0.5), CFrame.new(0, -0.46, 0.02), body)
	gunPart(tool, handle, "GuardFront", Vector3.new(0.14, 0.36, 0.1), CFrame.new(0, -0.3, -0.25), body)
	gunPart(tool, handle, "Trigger", Vector3.new(0.1, 0.24, 0.1), CFrame.new(0, -0.24, 0.1) * CFrame.Angles(math.rad(20), 0, 0), dark)
	gunPart(tool, handle, "Barrel", Vector3.new(0.22, 0.22, 0.5), CFrame.new(0, 0.22, -0.8), dark)
	-- the slide, and what rides on it, are on Welds: clients run it back with each shot
	-- (ShootingAnimation)
	local slide = gunPart(tool, handle, "Slide", Vector3.new(0.46, 0.36, 1.9), CFrame.new(0, 0.28, 0), body:Lerp(Color3.new(1, 1, 1), 0.08), true)
	gunPart(tool, slide, "Stripe", Vector3.new(0.48, 0.12, 1.3), CFrame.new(0, -0.02, -0.25), Color3.fromRGB(255, 176, 48), true)
	gunPart(tool, slide, "Serrations", Vector3.new(0.49, 0.26, 0.3), CFrame.new(0, 0, 0.7), dark, true)
	gunPart(tool, slide, "FrontSight", Vector3.new(0.08, 0.1, 0.12), CFrame.new(0, 0.22, -0.85), Color3.fromRGB(255, 176, 48), true)
	gunPart(tool, slide, "RearSight", Vector3.new(0.3, 0.1, 0.12), CFrame.new(0, 0.22, 0.82), dark, true)

	point(handle, "Muzzle", Vector3.new(0, 0.22, -1.08))
	-- where spent casings come out
	point(handle, "Port", Vector3.new(0.25, 0.4, 0.1))
end

-- Two hands' worth: a long barrel over a tube, with a wooden pump that runs back with each shot.
local function buildShotgun(tool: Tool)
	tool.Grip = CFrame.new(0, -0.4, 0.55)
	local wood = Color3.fromRGB(134, 88, 52)
	local handle = newHandle(tool, Vector3.new(0.42, 0.5, 1.7), METAL)
	local rake = CFrame.Angles(math.rad(-18), 0, 0)
	gunPart(tool, handle, "Grip", Vector3.new(0.38, 0.95, 0.5), CFrame.new(0, -0.6, 0.65) * rake, wood)
	gunPart(tool, handle, "Stock", Vector3.new(0.36, 0.62, 1.5), CFrame.new(0, -0.2, 1.5) * CFrame.Angles(math.rad(-8), 0, 0), wood)
	gunPart(tool, handle, "Butt", Vector3.new(0.4, 0.8, 0.14), CFrame.new(0, -0.32, 2.28) * CFrame.Angles(math.rad(-8), 0, 0), DARK)
	gunPart(tool, handle, "Barrel", Vector3.new(0.26, 0.26, 2.9), CFrame.new(0, 0.16, -2.2), DARK)
	gunPart(tool, handle, "Tube", Vector3.new(0.24, 0.24, 2.3), CFrame.new(0, -0.14, -1.95), METAL)
	gunPart(tool, handle, "Ring", Vector3.new(0.34, 0.6, 0.14), CFrame.new(0, 0.01, -3.05), DARK)
	gunPart(tool, handle, "Stripe", Vector3.new(0.44, 0.12, 1.2), CFrame.new(0, 0.1, -0.1), AMBER)
	gunPart(tool, handle, "Sight", Vector3.new(0.08, 0.12, 0.12), CFrame.new(0, 0.34, -3.5), AMBER)
	gunPart(tool, handle, "Guard", Vector3.new(0.14, 0.1, 0.55), CFrame.new(0, -0.5, 0.1), DARK)
	for i = -1, 1 do
		gunPart(tool, handle, "Shell", Vector3.new(0.1, 0.2, 0.2), CFrame.new(-0.25, 0.02, i * 0.32 - 0.1), Color3.fromRGB(196, 62, 54))
	end
	local pump = gunPart(tool, handle, "Slide", Vector3.new(0.44, 0.42, 1), CFrame.new(0, -0.16, -1.9), wood, true)
	for i = -1, 1 do
		gunPart(tool, pump, "Groove", Vector3.new(0.46, 0.44, 0.08), CFrame.new(0, 0, i * 0.28), wood:Lerp(Color3.new(), 0.35), true)
	end
	point(handle, "Muzzle", Vector3.new(0, 0.16, -3.72))
	point(handle, "Port", Vector3.new(0.3, 0.16, 0))
end

-- Short and boxy: a straight magazine ahead of the grip, a handle over the top.
local function buildRifle(tool: Tool)
	tool.Grip = CFrame.new(0, -0.45, 0.5)
	local green = Color3.fromRGB(84, 98, 78)
	local handle = newHandle(tool, Vector3.new(0.46, 0.56, 2.1), green)
	local rake = CFrame.Angles(math.rad(-16), 0, 0)
	gunPart(tool, handle, "Grip", Vector3.new(0.36, 0.95, 0.46), CFrame.new(0, -0.66, 0.6) * rake, DARK)
	gunPart(tool, handle, "Mag", Vector3.new(0.3, 1.05, 0.62), CFrame.new(0, -0.72, -0.45) * CFrame.Angles(math.rad(10), 0, 0), DARK)
	gunPart(tool, handle, "Guard", Vector3.new(0.14, 0.1, 0.5), CFrame.new(0, -0.5, 0.18), DARK)
	gunPart(tool, handle, "Stock", Vector3.new(0.34, 0.3, 1.1), CFrame.new(0, 0, 1.55), DARK)
	gunPart(tool, handle, "Butt", Vector3.new(0.42, 0.9, 0.24), CFrame.new(0, -0.14, 2.18), green)
	gunPart(tool, handle, "Fore", Vector3.new(0.42, 0.44, 1.3), CFrame.new(0, 0.02, -1.68), DARK)
	for i = -1, 1 do
		gunPart(tool, handle, "Vent", Vector3.new(0.46, 0.12, 0.2), CFrame.new(0, 0.06, -1.68 + i * 0.36), METAL)
	end
	gunPart(tool, handle, "Barrel", Vector3.new(0.18, 0.18, 0.9), CFrame.new(0, 0.06, -2.76), METAL)
	gunPart(tool, handle, "Brake", Vector3.new(0.28, 0.28, 0.32), CFrame.new(0, 0.06, -3.2), DARK)
	gunPart(tool, handle, "Stripe", Vector3.new(0.48, 0.12, 1.1), CFrame.new(0, 0.1, 0.3), AMBER)
	for _, z in { -0.55, 0.45 } do
		gunPart(tool, handle, "Post", Vector3.new(0.16, 0.24, 0.16), CFrame.new(0, 0.4, z), DARK)
	end
	gunPart(tool, handle, "Carry", Vector3.new(0.2, 0.14, 1.3), CFrame.new(0, 0.58, -0.05), DARK)
	gunPart(tool, handle, "Slide", Vector3.new(0.14, 0.14, 0.34), CFrame.new(0.3, 0.12, -0.5), METAL, true)
	point(handle, "Muzzle", Vector3.new(0, 0.06, -3.4))
	point(handle, "Port", Vector3.new(0.3, 0.14, -0.2))
end

-- Long, wooden, with a big scope and a bolt that's worked after each shot.
local function buildMarksman(tool: Tool)
	tool.Grip = CFrame.new(0, -0.4, 0.55)
	local wood = Color3.fromRGB(122, 78, 48)
	local handle = newHandle(tool, Vector3.new(0.4, 0.46, 2), METAL)
	local rake = CFrame.Angles(math.rad(-20), 0, 0)
	gunPart(tool, handle, "Grip", Vector3.new(0.36, 0.9, 0.48), CFrame.new(0, -0.55, 0.75) * rake, wood)
	gunPart(tool, handle, "Stock", Vector3.new(0.34, 0.56, 1.6), CFrame.new(0, -0.18, 1.72) * CFrame.Angles(math.rad(-6), 0, 0), wood)
	gunPart(tool, handle, "Cheek", Vector3.new(0.3, 0.2, 0.8), CFrame.new(0, 0.2, 1.7), DARK)
	gunPart(tool, handle, "Butt", Vector3.new(0.38, 0.78, 0.14), CFrame.new(0, -0.28, 2.56) * CFrame.Angles(math.rad(-6), 0, 0), DARK)
	gunPart(tool, handle, "Fore", Vector3.new(0.38, 0.32, 1.9), CFrame.new(0, -0.12, -1.9), wood)
	gunPart(tool, handle, "Barrel", Vector3.new(0.2, 0.2, 3.4), CFrame.new(0, 0.12, -2.7), DARK)
	gunPart(tool, handle, "Brake", Vector3.new(0.3, 0.3, 0.44), CFrame.new(0, 0.12, -4.5), METAL)
	gunPart(tool, handle, "Mag", Vector3.new(0.28, 0.4, 0.62), CFrame.new(0, -0.4, -0.35), DARK)
	gunPart(tool, handle, "Guard", Vector3.new(0.14, 0.1, 0.5), CFrame.new(0, -0.46, 0.25), DARK)
	gunPart(tool, handle, "Stripe", Vector3.new(0.42, 0.1, 1), CFrame.new(0, 0.06, -0.3), AMBER)
	for _, z in { -0.45, 0.35 } do
		gunPart(tool, handle, "Mount", Vector3.new(0.2, 0.26, 0.18), CFrame.new(0, 0.34, z), DARK)
	end
	gunPart(tool, handle, "Scope", Vector3.new(0.32, 0.32, 1.5), CFrame.new(0, 0.6, -0.05), DARK)
	gunPart(tool, handle, "Bell", Vector3.new(0.46, 0.46, 0.42), CFrame.new(0, 0.6, -0.98), DARK)
	gunPart(tool, handle, "Lens", Vector3.new(0.34, 0.34, 0.04), CFrame.new(0, 0.6, -1.21), Color3.fromRGB(120, 200, 255))
	gunPart(tool, handle, "Slide", Vector3.new(0.42, 0.14, 0.16), CFrame.new(0.36, 0.14, 0.45), Color3.fromRGB(206, 210, 220), true)
	point(handle, "Muzzle", Vector3.new(0, 0.12, -4.76))
	point(handle, "Port", Vector3.new(0.26, 0.16, 0))
	-- where the glint is (PvpController)
	point(handle, "Glint", Vector3.new(0, 0.6, -1.26))
end

-- A ribbed grip and two prongs with something blue between them.
local function buildBaton(tool: Tool)
	tool.Grip = CFrame.new(0, 0, 0.1) * CFrame.Angles(math.rad(-80), 0, 0)
	local handle = newHandle(tool, Vector3.new(0.42, 0.42, 1.3), DARK)
	for i = -1, 1 do
		gunPart(tool, handle, "Rib", Vector3.new(0.48, 0.48, 0.12), CFrame.new(0, 0, i * 0.34), METAL)
	end
	gunPart(tool, handle, "Collar", Vector3.new(0.62, 0.62, 0.18), CFrame.new(0, 0, -0.72), AMBER)
	gunPart(tool, handle, "Shaft", Vector3.new(0.36, 0.36, 1.7), CFrame.new(0, 0, -1.6), METAL)
	for _, x in { -0.13, 0.13 } do
		gunPart(tool, handle, "Prong", Vector3.new(0.09, 0.09, 0.34), CFrame.new(x, 0, -2.6), Color3.fromRGB(206, 210, 220))
	end
	local arc = gunPart(tool, handle, "Arc", Vector3.new(0.2, 0.08, 0.1), CFrame.new(0, 0, -2.66), Color3.fromRGB(120, 200, 255))
	arc.Material = Enum.Material.Neon
	point(handle, "Muzzle", Vector3.new(0, 0, -2.7))
end

-- A can with a pull ring.
local function buildSmoke(tool: Tool)
	tool.Grip = CFrame.new(0, -0.1, 0)
	local handle = newHandle(tool, Vector3.new(0.72, 1.2, 0.72), Color3.fromRGB(92, 108, 92))
	handle.Shape = Enum.PartType.Block
	gunPart(tool, handle, "Band", Vector3.new(0.76, 0.24, 0.76), CFrame.new(0, 0.1, 0), AMBER)
	gunPart(tool, handle, "Cap", Vector3.new(0.52, 0.24, 0.52), CFrame.new(0, 0.7, 0), DARK)
	gunPart(tool, handle, "Lever", Vector3.new(0.16, 0.8, 0.1), CFrame.new(0, 0.42, 0.42) * CFrame.Angles(math.rad(-6), 0, 0), METAL)
	gunPart(tool, handle, "Ring", Vector3.new(0.34, 0.34, 0.07), CFrame.new(0.38, 0.78, 0), Color3.fromRGB(206, 210, 220))
	point(handle, "Muzzle", Vector3.new(0, 0.8, 0))
end

local BUILD: { [string]: (Tool) -> () } = {
	Pistol = buildPistol,
	Shotgun = buildShotgun,
	Rifle = buildRifle,
	Marksman = buildMarksman,
	Baton = buildBaton,
	Smoke = buildSmoke,
}

-- The imported mesh over the parts: they stay as they were (the slide still moves them), unseen.
local function dress(tool: Tool, weapon: string)
	local assets = ServerStorage:FindFirstChild("Assets")
	local gear = assets and assets:FindFirstChild("Gear")
	local template = gear and gear:FindFirstChild(weapon)
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	if not template or not handle then
		return
	end
	for _, p in tool:GetChildren() do
		if p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
	for _, source in template:GetChildren() do
		if source:IsA("BasePart") then
			local p = source:Clone()
			-- (what the slide carries is named Slide… in the mesh too)
			local onto = if string.sub(p.Name, 1, 5) == "Slide" then (tool:FindFirstChild("Slide") :: BasePart?) or handle else handle
			p.Name = `Mesh{p.Name}`
			p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, false, true
			p.CFrame = handle.CFrame * source.CFrame
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1 = onto, p
			weld.C0 = onto.CFrame:ToObjectSpace(p.CFrame)
			weld.Parent = p
			p.Parent = tool
		end
	end
end

function GearTools.build(weapon: Weapons.Def): Tool
	local tool = Instance.new("Tool")
	tool.Name = weapon.Id
	tool.ToolTip = weapon.Name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("Weapon", weapon.Id)
	BUILD[weapon.Id](tool)
	if weapon.Kind == "gun" then
		tool:SetAttribute("Ammo", weapon.MagazineSize)
		tool:SetAttribute("MagazineSize", weapon.MagazineSize)
	end
	dress(tool, weapon.Id)
	return tool
end

return GearTools
