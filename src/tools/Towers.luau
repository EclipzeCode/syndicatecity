--!nocheck
-- v0.8 Syndicate City's other skyscrapers: eight designs modeled in Blender (art/blender/towers.py),
-- each in a small-lot and a whole-block size, dealt out so the skyline isn't the same few buildings
-- over and over. Their lit rooms at night are real windows of the mesh (MapBuilder.nightWindows),
-- and each collides by a solid Core inside its walls.
--
-- Towers.dealer(kit, seedOrRng).build(parent, base, width, height, wall, facing): `base` is the middle
-- of the footprint on the ground and `facing` the street its door is on. `kit` needs MapBuilder's
-- buildingTemplate, placeTemplate and building.

local CollectionService = game:GetService("CollectionService")

local Towers = {}

Towers.STYLES = { "Deco", "Drum", "Twist", "Twin", "Slant", "Copper", "Terrace", "Fins" }

local rgb = Color3.fromRGB

-- brick and stone for the copper-roofed ones, whatever the lot's wall color
local BRICK = { rgb(178, 100, 72), rgb(150, 84, 70), rgb(196, 140, 104), rgb(206, 186, 156), rgb(122, 94, 92) }
-- glass tints (a style's own glass is one more)
local GLASS = { rgb(62, 98, 132), rgb(56, 108, 120), rgb(66, 76, 98), rgb(86, 130, 160), rgb(74, 88, 92) }
local METAL = { rgb(206, 164, 88), rgb(98, 164, 144), rgb(206, 212, 220), rgb(188, 116, 82) }
local GLASS_PARTS = { "Windows", "WindowsLitA", "WindowsLitB", "WindowsLitC", "WindowsShop" }
-- how far a mesh may be stretched up or down before its windows look wrong
local SHORTEST, TALLEST = 0.88, 1.14

local function recolor(model: Model, name: string, color: Color3)
	local p = model:FindFirstChild(name)
	if p then
		p.Color = color
		if p:GetAttribute("DayColor") then
			p:SetAttribute("DayColor", color)
		end
	end
end

-- Stretches a placed mesh building upward about its base.
local function stretchUp(model: Model, baseY: number, by: number)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			p.Size *= Vector3.new(1, by, 1)
			p.CFrame += Vector3.new(0, (p.Position.Y - baseY) * (by - 1), 0)
		end
	end
end

-- Deals out the styles in a shuffled order, so neighbors never match. `seed`: the caller can share
-- its Random.
function Towers.dealer(kit, seed: number | Random)
	local rng = if typeof(seed) == "Random" then seed else Random.new(seed)
	local deck = {}
	local function pick(list)
		return list[rng:NextInteger(1, #list)]
	end
	return {
		rng = rng,
		build = function(parent: Instance, base: Vector3, width: number, height: number, wall: Color3, facing: Vector3): Model
			if #deck == 0 then
				deck = table.clone(Towers.STYLES)
				rng:Shuffle(deck)
			end
			local style = table.remove(deck)
			local brick, glass, metal, tinted = pick(BRICK), pick(GLASS), pick(METAL), rng:NextNumber() < 0.6
			local template = kit.buildingTemplate("Tower" .. style .. (if width > 70 then "Big" else ""))
			if not template then
				return kit.building(parent, base, Vector3.new(width, height, width), wall, facing)
			end
			local model = kit.placeTemplate(parent, template, base, facing, if style == "Copper" then brick else wall, "Building")
			model:SetAttribute("Style", style)
			if tinted then
				for _, name in GLASS_PARTS do
					recolor(model, name, glass)
				end
			end
			if style ~= "Copper" then
				recolor(model, "Accent", metal)
			end
			-- the roof lamps come on with the street lights
			local lamp = model:FindFirstChild("Lamp")
			if lamp then
				lamp.Material = Enum.Material.SmoothPlastic
				CollectionService:AddTag(lamp, "StreetLight")
			end
			local tall = template:GetExtentsSize().Y
			stretchUp(model, base.Y, math.clamp(height / tall, SHORTEST, TALLEST))
			return model
		end,
	}
end

return Towers
