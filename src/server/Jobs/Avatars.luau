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
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Avatars = {}

local IDLE_ANIMATION = "rbxassetid://507766388"
-- how many ready-made avatars of each kind to keep
local VARIANTS = 3
local COLLECTOR_VARIANTS = 6

-- Free, Roblox-made catalog items. (Not the long red hair: that's Mags', and there's only one of her.)
local HAIR = {
	"376524487", -- Blonde Spiked Hair
	"376548738", -- Brown Charmer Hair
	"1103003368", -- Orange Beanie with Black Hair
	"7193454569", -- Braided Hair - Black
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
-- `dye`: one plain color for the hair, rather than its own.
-- `wear`: the tales' own clothes and hair on top (Server/Tales/CastParts).
type Outfit = { hair: string, shirt: number, pants: number, skin: Color3, tall: number?, dye: Color3?, wear: { string }? }
local CAST: { [string]: Outfit } = {
	mags = { hair = "2956239660", shirt = 398634295, pants = 382537569, skin = SKIN[2], tall = 0.98 },
	june = { hair = "7193454569", shirt = 382537702, pants = 398635338, skin = SKIN[5], tall = 1 },
	benny = { hair = "1103003368", shirt = 398635081, pants = 144076760, skin = SKIN[3], tall = 1.05 },
	tino = { hair = "376548738", shirt = 144076358, pants = 398633812, skin = SKIN[4], tall = 1 },
	lou = { hair = "62234425", shirt = 144076436, pants = 382538503, skin = SKIN[1], tall = 0.95 },
	corvina = { hair = "376526888", shirt = 4047884046, pants = 382537569, skin = SKIN[1], tall = 1.05 },
	-- the tales' (Shared/Tales)
	marina = { hair = "", shirt = 382537702, pants = 382537569, skin = SKIN[2], tall = 0.98, wear = { "MarinaHair", "Raincoat" } },
	voss = { hair = "", shirt = 4047884046, pants = 382537569, skin = SKIN[1], tall = 1.05, wear = { "VossCap", "VossBeard", "VossCoat" } },
	pete = { hair = "", shirt = 398635081, pants = 144076760, skin = SKIN[2], tall = 0.94, wear = { "PeteCap", "PeteBeard" } },
	danny = { hair = "", shirt = 382537702, pants = 398635338, skin = SKIN[2], tall = 1.04, wear = { "DannyCap" } },
	marinaYoung = { hair = "", shirt = 382537702, pants = 398635338, skin = SKIN[2], tall = 0.92, wear = { "RainHood", "Raincoat" } },
	nadia = { hair = "", shirt = 4047884046, pants = 382537569, skin = SKIN[3], tall = 1, wear = { "NadiaHair", "NadiaSuit" } },
	vincent = { hair = "376548738", dye = Color3.fromRGB(206, 208, 214), shirt = 4047884046, pants = 382537569, skin = SKIN[1], tall = 1.04, wear = { "VincentSuit" } },
	marlowOld = { hair = "", shirt = 398634295, pants = 382537569, skin = SKIN[1], tall = 0.94, wear = { "MarlowHead", "Cardigan" } },
	rosa = { hair = "", shirt = 398634295, pants = 382537569, skin = SKIN[3], tall = 0.95, wear = { "RosaHead" } },
	rosaYoung = { hair = "", shirt = 398634295, pants = 382537569, skin = SKIN[3], tall = 0.97, wear = { "RosaYoung" } },
	nadiaYoung = { hair = "", shirt = 398634295, pants = 398634487, skin = SKIN[3], tall = 0.8, wear = { "ChildHair" } },
	sal = { hair = "62234425", shirt = 144076436, pants = 382538503, skin = SKIN[2], tall = 0.96, wear = { "Cardigan" } },
	teddy = { hair = "376548738", shirt = 4047884046, pants = 382537569, skin = SKIN[1], tall = 1 },
	officer = { hair = "", shirt = 382537702, pants = 382537569, skin = SKIN[4], tall = 1.05, wear = { "OfficerCap" } },
	guard = { hair = "376548738", shirt = 4047884046, pants = 382537569, skin = SKIN[3], tall = 1.05 },
	waiter = { hair = "62234425", shirt = 4047884046, pants = 382537569, skin = SKIN[4], tall = 1, wear = { "WaiterJacket" } },
	judge = { hair = "62234425", shirt = 4047884046, pants = 382537569, skin = SKIN[4], tall = 0.98 },
	guestA = { hair = "7193454569", shirt = 398634295, pants = 382537569, skin = SKIN[2], tall = 0.97 },
	guestB = { hair = "1103003368", shirt = 4047884046, pants = 382537569, skin = SKIN[5], tall = 1.03 },
	crispin = { hair = "376526888", shirt = 144076358, pants = 382538503, skin = SKIN[1], tall = 1.02 },
	boone = { hair = "", shirt = 398633584, pants = 398634487, skin = SKIN[1], tall = 1.05, wear = { "BooneCap", "BooneBeard", "PlaidShirt" } },
	jolene = { hair = "", shirt = 398633584, pants = 398634487, skin = SKIN[1], tall = 1, wear = { "JoleneHair", "DenimJacket" } },
	cutter = { hair = "", shirt = 382538059, pants = 144076760, skin = SKIN[2], tall = 1.04, wear = { "CutterHat", "CutterBeard", "Glove", "Glove" } },
	ada = { hair = "", shirt = 382538059, pants = 398634487, skin = SKIN[3], tall = 0.98, wear = { "AdaScarf" } },
	gambler = { hair = "", shirt = 4047884046, pants = 382537569, skin = SKIN[2], tall = 1, wear = { "GamblerHat" } },
	frankie = { hair = "1103003368", shirt = 4047884046, pants = 382537569, skin = SKIN[4], tall = 1, wear = { "WaiterJacket" } },
	ellis = { hair = "", shirt = 398634295, pants = 382537569, skin = SKIN[3], tall = 0.94, wear = { "GamblerHat", "Cardigan" } },
	rae = { hair = "7193454569", shirt = 398633584, pants = 398634487, skin = SKIN[5], tall = 1, wear = { "DenimJacket" } },
	pell = { hair = "62234425", shirt = 144076436, pants = 382538503, skin = SKIN[1], tall = 0.95, wear = { "Cardigan" } },
	hester = { hair = "62234425", shirt = 398635081, pants = 382538503, skin = SKIN[2], tall = 0.93, wear = { "Cardigan" } },
	gil = { hair = "1103003368", shirt = 144076358, pants = 382537569, skin = SKIN[4], tall = 1.05, wear = { "WaiterJacket" } },
	sabine = { hair = "9244150641", shirt = 4047884046, pants = 382537569, skin = SKIN[5], tall = 1.03, wear = { "VossCoat" } },
	keeper = { hair = "", shirt = 398634295, pants = 398634487, skin = SKIN[1], tall = 0.95, wear = { "BeeHat" } },
}

-- The tales' clothes that go on the chest; gloves go on hands, and everything else on the head.
local CHEST = { Raincoat = true, VossCoat = true, NadiaSuit = true, VincentSuit = true, Cardigan = true, WaiterJacket = true, DenimJacket = true, PlaidShirt = true }

-- Hair's worn a touch bigger than it's drawn: a head's squarer than the one it was drawn round, and its
-- corners showed through.
local HAIR_ROOM = 1.06
local WORN_HAIR = { MarinaHair = true, NadiaHair = true, ChildHair = true, JoleneHair = true, RosaHead = true, RosaYoung = true, DannyCap = true, AdaScarf = true }
-- and some a touch higher, clear of the eyes
Avatars.Lift = { AdaScarf = 0.11, DannyCap = 0.05 } :: { [string]: number }

-- Puts the tales' clothes on somebody (ReplicatedStorage.TaleProps has them once TaleService has
-- started). A second glove goes on the other hand.
function Avatars.wear(model: Model, names: { string })
	local props = ReplicatedStorage:WaitForChild("TaleProps", 30)
	local hand = "RightHand"
	for _, name in names do
		local source = props and props:FindFirstChild(name)
		local on = model:FindFirstChild(if name == "Glove" then hand elseif CHEST[name] then "UpperTorso" else "Head")
		if name == "Glove" then
			hand = "LeftHand"
		end
		if not source or not source:IsA("Model") or not on or not on:IsA("BasePart") then
			continue
		end
		local piece = source:Clone()
		-- (as big as whoever's wearing it: they're drawn for a head 1.2 across, a chest 2 and a hand 1)
		piece:ScaleTo(if on.Name == "Head" then math.max(on.Size.X, on.Size.Y) / 1.2 * (if WORN_HAIR[name] then HAIR_ROOM else 1) elseif CHEST[name] then on.Size.X / 2 else on.Size.X)
		piece:PivotTo(on.CFrame * CFrame.new(0, Avatars.Lift[name] or 0, 0))
		piece:SetAttribute("TaleWear", true)
		for _, p in piece:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored, p.Massless = false, true
				p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
			end
		end
		-- (not a WeldConstraint: that keeps whatever gap there is when a part's moved, and the body's still
		-- being made its proper height about now, which left hair and hats beside the head they were put on)
		local weld = Instance.new("Weld")
		weld.Name = "Worn"
		weld.Part0, weld.Part1 = on, piece.PrimaryPart
		weld.C0 = on.CFrame:ToObjectSpace((piece.PrimaryPart :: BasePart).CFrame)
		weld.Parent = piece.PrimaryPart
		piece.Parent = model
	end
end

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
	local own = CAST[kind]
	if own and own.dye then
		for _, d in model:GetDescendants() do
			if d.Parent and d:FindFirstAncestorWhichIsA("Accessory") then
				if d:IsA("SurfaceAppearance") then
					d:Destroy()
				elseif d:IsA("MeshPart") then
					d.TextureID, d.Color = "", own.dye
				elseif d:IsA("SpecialMesh") then
					d.TextureId, d.VertexColor = "", Vector3.one
				elseif d:IsA("BasePart") then
					d.Color = own.dye
				end
			end
		end
	end
	if own and own.wear then
		Avatars.wear(model, own.wear)
	end
	prepare(model)
	return model
end

-- How somebody in the cast looks, for a player who's them for a while (Story/TaleSets).
function Avatars.look(kind: string): (HumanoidDescription, { string })
	local own = CAST[kind]
	return describe(kind), own and own.wear or {}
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

-- Marks a story person who's out with one player (`who`, in Shared/Missions' People): only they and whoever's
-- with them see this one, and the one at their usual place isn't there meanwhile (client: StoryController).
function Avatars.belongs(model: Model, who: string, player: Player)
	model:SetAttribute("Who", who)
	model:SetAttribute("ForUserId", player.UserId)
end

-- Whether there's somebody by that name.
function Avatars.known(kind: string): boolean
	return CAST[kind] ~= nil
end

-- Studio test hook: how many avatars of `kind` are ready.
function Avatars.readyCount(kind: string): number
	return #(templates[kind] or {})
end

function Avatars.init(syndicateIds: { string })
	folder = Instance.new("Folder")
	folder.Name = "AvatarTemplates"
	folder.Parent = ServerStorage
	local cast = Instance.new("Folder")
	cast.Name = "TaleCast"
	cast.Parent = ReplicatedStorage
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
					-- (where clients can copy them for the cutscenes)
					if CAST[kind] then
						model:Clone().Parent = cast
					end
				end
			end)
		end
	end
end

return Avatars
