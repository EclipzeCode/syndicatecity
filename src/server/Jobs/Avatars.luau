--!strict
-- Roblox avatars for the people players meet on a job: the contact at the pickup (Jobs/Handoff)
-- and the collector at the dropoff (Jobs/Collectors).
--
-- Avatars are built from HumanoidDescriptions using free catalog clothing and hair made by Roblox.
-- Building one loads assets and takes a moment, so init() builds a few of each kind in the
-- background and make() clones a ready one instantly. Until one is ready (the first seconds of a
-- server, or if the catalog can't be reached), make() falls back to a plain blocky figure.
--
-- Contacts dress for their syndicate: Saltline in blues, Marlow in dark jackets, Ridgeback in
-- denim and green. Collectors wear anything.
--
-- Every avatar is anchored in place, plays the standard idle animation, and is marked with the
-- Npc attribute: gunfire passes over them (CombatService) and they never die. They're tagged
-- "Witness" too: they see what players do (WitnessService).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Avatars = {}

local IDLE_ANIMATION = "rbxassetid://507766388"
-- how many ready-made avatars of each kind to keep
local VARIANTS = 3
local COLLECTOR_VARIANTS = 6

-- Free, Roblox-made catalog items.
local HAIR = {
	"376524487", -- Blonde Spiked Hair
	"376548738", -- Brown Charmer Hair
	"1103003368", -- Orange Beanie with Black Hair
	"7193454569", -- Braided Hair - Black
	"2956239660", -- Belle Of Belfast Long Red Hair
	"62234425", -- Brown Hair
	"9244148336", -- Braided Hair - Blonde
	"376526888", -- Straight Blonde Hair
	"9244150641", -- Braided Hair - Cool Brown
}
local SHIRTS: { [string]: { number } } = {
	saltline = {
		398635081, -- Blue Plaid Shirt
		382537702, -- Teal Shirt
		144076358, -- Blue and Black Motorcycle Shirt
	},
	marlow = {
		4047884046, -- Guitar Tee with Black Jacket
		144076436, -- Grey Striped Shirt with Denim Jacket
		398634295, -- Pastel Starburst Top with Gray Jacket
	},
	ridgeback = {
		398633584, -- Denim Jacket with White Hoodie
		382538059, -- Green Jersey
		144076436, -- Grey Striped Shirt with Denim Jacket
	},
	any = {
		398635081, 382537702, 144076358, 4047884046, 144076436, 398634295, 398633584, 382538059,
		3670737444, -- Roblox Shirt - Simple Pattern
	},
}
local PANTS = {
	398633812, -- Black Jeans with White Shoes
	398635338, -- Ripped Skater Pants
	144076760, -- Dark Green Jeans
	382538503, -- Black Jeans with Sneakers
	382537569, -- Black Jeans
	398634487, -- Beautiful You Jeans
}
local SKIN = {
	Color3.fromRGB(255, 220, 190),
	Color3.fromRGB(234, 184, 146),
	Color3.fromRGB(204, 142, 105),
	Color3.fromRGB(160, 104, 72),
	Color3.fromRGB(120, 76, 52),
	Color3.fromRGB(86, 56, 40),
}

-- People who always look the same (the story's: Shared/Missions), by kind.
type Outfit = { hair: string, shirt: number, pants: number, skin: Color3, tall: number? }
local CAST: { [string]: Outfit } = {
	mags = { hair = "2956239660", shirt = 398634295, pants = 382537569, skin = SKIN[2], tall = 0.98 },
	june = { hair = "7193454569", shirt = 382537702, pants = 398635338, skin = SKIN[5], tall = 1 },
	benny = { hair = "1103003368", shirt = 398635081, pants = 144076760, skin = SKIN[3], tall = 1.05 },
	tino = { hair = "376548738", shirt = 144076358, pants = 398633812, skin = SKIN[4], tall = 1 },
	lou = { hair = "62234425", shirt = 144076436, pants = 382538503, skin = SKIN[1], tall = 0.95 },
	corvina = { hair = "376526888", shirt = 4047884046, pants = 382537569, skin = SKIN[1], tall = 1.05 },
}

local rng = Random.new()
local templates: { [string]: { Model } } = {}
local folder: Folder

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function describe(kind: string): HumanoidDescription
	local d = Instance.new("HumanoidDescription")
	local own = CAST[kind]
	if own then
		d.HairAccessory, d.Shirt, d.Pants = own.hair, own.shirt, own.pants
		d.HeightScale = own.tall or 1
		d.HeadColor, d.TorsoColor = own.skin, own.skin
		d.LeftArmColor, d.RightArmColor, d.LeftLegColor, d.RightLegColor = own.skin, own.skin, own.skin, own.skin
		return d
	end
	d.HairAccessory = pick(HAIR)
	d.Shirt = pick(SHIRTS[kind] or SHIRTS.any)
	d.Pants = pick(PANTS)
	local skin = pick(SKIN)
	d.HeadColor, d.TorsoColor = skin, skin
	d.LeftArmColor, d.RightArmColor, d.LeftLegColor, d.RightLegColor = skin, skin, skin, skin
	return d
end

-- Readies a fresh model as a still, unkillable NPC.
local function prepare(model: Model)
	model:SetAttribute("Npc", true)
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = d.Name == "HumanoidRootPart"
			d.CanCollide = d.Name == "HumanoidRootPart"
			d.CanTouch = false
			d.CastShadow = d.Name ~= "HumanoidRootPart"
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	end
end

local function build(kind: string): Model?
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(describe(kind), Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn(`[Avatars] couldn't build a {kind} avatar: {model}`)
		return nil
	end
	model.Name = kind
	prepare(model)
	return model
end

-- The old stand-in: a blocky figure in the given color, for when no avatar is ready.
local function blocky(jacket: Color3?): Model
	local model = Instance.new("Model")
	local coat = jacket or Color3.fromRGB(46, 50, 60)
	local legs = Color3.fromRGB(30, 32, 38)
	local skin = SKIN[2]
	local function add(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(offset)
		p.Color = color
		p.Anchored = true
		p.CanCollide = name == "HumanoidRootPart"
		p.CanTouch = false
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local root = add("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), coat)
	root.Transparency = 1
	add("Torso", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), coat)
	add("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.6, 0), skin)
	add("Left Arm", Vector3.new(1, 2, 1), Vector3.new(-1.5, 3, 0), coat)
	add("Right Arm", Vector3.new(1, 2, 1), Vector3.new(1.5, 3, 0), coat)
	add("Left Leg", Vector3.new(1, 2, 1), Vector3.new(-0.5, 1, 0), legs)
	add("Right Leg", Vector3.new(1, 2, 1), Vector3.new(0.5, 1, 0), legs)
	model.PrimaryPart = root
	model:SetAttribute("Npc", true)
	return model
end

-- A person of `kind` (a syndicate id, or "collector"), standing on `ground` (a CFrame at their
-- feet, facing the way they look), in `parent`. Plays their idle once parented.
-- `jacket` colors the blocky fallback.
function Avatars.make(kind: string, ground: CFrame, parent: Instance, jacket: Color3?): Model
	local ready = templates[kind]
	local model = if ready and #ready > 0 then pick(ready):Clone() else blocky(jacket)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	-- an R15 rig stands with its root HipHeight + half its height above the ground
	local lift = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	model:PivotTo(ground * CFrame.new(0, lift, 0))
	CollectionService:AddTag(model, "Witness")
	model.Parent = parent
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = IDLE_ANIMATION
		local ok, track = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		if ok and track then
			track.Looped = true
			track:Play(0)
		end
	end
	return model
end

-- Studio test hook: how many avatars of `kind` are ready.
function Avatars.readyCount(kind: string): number
	return #(templates[kind] or {})
end

function Avatars.init(syndicateIds: { string })
	folder = Instance.new("Folder")
	folder.Name = "AvatarTemplates"
	folder.Parent = ServerStorage
	local kinds: { [string]: number } = { collector = COLLECTOR_VARIANTS }
	for _, id in syndicateIds do
		kinds[id] = VARIANTS
	end
	for kind in CAST do
		kinds[kind] = 1
	end
	for kind, count in kinds do
		templates[kind] = {}
		for _ = 1, count do
			task.spawn(function()
				local model = build(if kind == "collector" then "any" else kind)
				if model then
					model.Name = kind
					model.Parent = folder
					table.insert(templates[kind], model)
				end
			end)
		end
	end
end

return Avatars
