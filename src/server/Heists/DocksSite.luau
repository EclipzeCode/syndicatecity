--!strict
-- The docks heist's set (Config.Heist.Docks): an open container of crates on the quay beside the
-- freighter, the guard post on the road side and a fuse box for the floodlights over the container,
-- with SiteKit's guards and cameras.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local SiteKit = require(script.Parent.SiteKit)

local CFG = Config.Heist
local DOCKS = CFG.Docks
local LIGHT = Color3.fromRGB(255, 236, 200)
local part = SiteKit.part

local DocksSite = {}

-- An open container, doors swung back, `crates` stacked at the far end. Returns the doorway.
local function container(model: Model, crates: { BasePart }): BasePart
	local base = CFrame.new(DOCKS.Goods)
	local color = Palette.Containers[2] or Color3.fromRGB(180, 64, 52)
	local length, width, height = 24, 8, 8.6
	local box = Instance.new("Model")
	box.Name = "Container"
	box.Parent = model
	local function panel(name: string, size: Vector3, at: Vector3)
		part(box, { Name = name, Size = size, CFrame = base * CFrame.new(at), Color = color, Material = Enum.Material.CorrodedMetal })
	end
	panel("Floor", Vector3.new(length, 0.4, width), Vector3.new(0, 0.2, 0))
	panel("Roof", Vector3.new(length, 0.3, width), Vector3.new(0, height - 0.15, 0))
	panel("WallN", Vector3.new(length, height, 0.3), Vector3.new(0, height / 2, -width / 2 + 0.15))
	panel("WallS", Vector3.new(length, height, 0.3), Vector3.new(0, height / 2, width / 2 - 0.15))
	panel("Back", Vector3.new(0.3, height, width), Vector3.new(length / 2 - 0.15, height / 2, 0))
	-- ribs down the sides
	for x = -length / 2 + 1.5, length / 2 - 1.5, 2 do
		for _, z in { -width / 2 - 0.05, width / 2 + 0.05 } do
			part(box, { Name = "Rib", Size = Vector3.new(0.35, height - 0.4, 0.2), CFrame = base * CFrame.new(x, height / 2, z), Color = color:Lerp(Color3.new(0, 0, 0), 0.18), CanCollide = false })
		end
	end
	-- the doors, swung right back against the sides
	for _, side in { -1, 1 } do
		part(box, {
			Name = "Door",
			Size = Vector3.new(width / 2, height - 0.2, 0.25),
			CFrame = base * CFrame.new(-length / 2 - width / 4, height / 2, side * (width / 2 + 0.3)),
			Color = color,
			Material = Enum.Material.CorrodedMetal,
		})
	end
	-- the crates, two wide, stacked from the back
	for i = 1, CFG.Crates do
		local column = math.floor((i - 1) / 4)
		local within = (i - 1) % 4
		local crate = part(box, {
			Name = "Crate",
			Size = Vector3.new(2.6, 2.4, 2.8),
			CFrame = base * CFrame.new(length / 2 - 2 - column * 3, 0.4 + 1.2 + math.floor(within / 2) * 2.45, (within % 2 - 0.5) * 3.2),
			Color = Palette.Wood,
			Material = Enum.Material.WoodPlanks,
		})
		table.insert(crates, crate)
	end
	local doorway = part(model, {
		Name = "Doorway",
		Size = Vector3.new(2, 4, width - 1),
		CFrame = base * CFrame.new(-length / 2 + 1.5, 2.4, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	return doorway
end

-- A floodlight mast over the container, lit.
local function floodlight(model: Model, at: Vector3, lights: { Light })
	local base = CFrame.new(at)
	part(model, { Name = "Mast", Size = Vector3.new(0.8, 18, 0.8), CFrame = base * CFrame.new(0, 9, 0), Color = Color3.fromRGB(96, 102, 110), Material = Enum.Material.Metal })
	local lamp = part(model, {
		Name = "Lamp",
		Size = Vector3.new(3, 1.2, 1.6),
		CFrame = CFrame.lookAt(at + Vector3.new(0, 18, 0), DOCKS.Goods),
		Color = LIGHT,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	local light = Instance.new("SpotLight")
	light.Range = 60
	light.Angle = 80
	light.Brightness = 3
	light.Color = LIGHT
	light.Face = Enum.NormalId.Front
	light.Parent = lamp
	table.insert(lights, light)
end

function DocksSite.build(parent: Instance): SiteKit.Site
	local model = Instance.new("Model")
	model.Name = "HeistSite"
	model.Parent = parent
	local crates: { BasePart } = {}
	local lights: { Light } = {}

	local doorway = container(model, crates)
	local takePrompt = SiteKit.prompt(doorway, "Take a crate", "Container", CFG.TakeSeconds, "TakePrompt")
	local gateGuard = SiteKit.gatePost(model, DOCKS)
	local talkPrompt = SiteKit.prompt(gateGuard.PrimaryPart :: BasePart, "Talk to the guard", "Gate", CFG.TalkSeconds, "TalkPrompt")

	local fuseBase = CFrame.new(DOCKS.Switch)
	part(model, { Name = "FusePost", Size = Vector3.new(0.5, 4, 0.5), CFrame = fuseBase * CFrame.new(0, 2, 0), Color = Color3.fromRGB(96, 102, 110) })
	local fuse = part(model, { Name = "FuseBox", Size = Vector3.new(2, 2.4, 0.8), CFrame = fuseBase * CFrame.new(0, 4, 0.5), Color = Color3.fromRGB(84, 120, 96), Material = Enum.Material.Metal })
	part(model, { Name = "Warning", Size = Vector3.new(1, 1, 0.1), CFrame = fuse.CFrame * CFrame.new(0, 0.3, 0.45), Color = Color3.fromRGB(255, 200, 40), CanCollide = false })
	local switchPrompt = SiteKit.prompt(fuse, "Cut the floodlights", "Fuse box", 2, "SwitchPrompt")

	floodlight(model, DOCKS.Goods + Vector3.new(-14, 0, 9), lights)
	floodlight(model, DOCKS.Goods + Vector3.new(6, 0, -10), lights)

	return {
		model = model,
		doorway = doorway,
		takePrompt = takePrompt,
		talkPrompt = talkPrompt,
		switchPrompt = switchPrompt,
		gateGuard = gateGuard,
		guards = SiteKit.guards(model, DOCKS),
		cameras = SiteKit.cameras(DOCKS),
		crates = crates,
		power = function(on: boolean)
			for _, light in lights do
				light.Enabled = on
				local lamp = light.Parent :: BasePart
				lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
				lamp.Color = if on then LIGHT else Color3.fromRGB(90, 90, 86)
			end
		end,
		seeThrough = { model },
	}
end

return DocksSite
