--!strict
-- The inside of a syndicate's headquarters (HqService): one big room under its door, with whatever the
-- treasury has added to it. The models are art/blender/front.py's; plain parts until they're in. Set out
-- round the middle of the floor, the way out in the -Z wall.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Outfits = require(script.Parent.Parent.Jobs.Outfits)
local PropKit = require(script.Parent.PropKit)

local HQ = Config.Outfits.HQ
local part, rod, put, words = PropKit.part, PropKit.rod, PropKit.put, PropKit.words

local HqRooms = {}

local rgb = Color3.fromRGB
local WALL, TRIM, WOOD, DARK = rgb(92, 98, 128), rgb(58, 62, 86), rgb(168, 118, 82), rgb(44, 46, 58)
local CREAM, STEEL, CONCRETE = rgb(240, 232, 216), rgb(170, 174, 184), rgb(150, 150, 158)
local CUPS = { rgb(196, 124, 76), rgb(206, 212, 222), rgb(248, 196, 84) }
local WIDE, DEEP, HIGH = 72, 48, 15

export type Car = { type: string, color: Color3, owner: string }
export type Room = { model: Model, inside: CFrame, exit: ProximityPrompt, kiosk: BasePart? }

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. (string.gsub(text, "^,", ""))
end

local TURN = CFrame.Angles(0, math.rad(90), 0)
local ABOUT = CFrame.Angles(0, math.rad(180), 0)

-- A sheet of plans on the wall where something could go.
local function plans(model: Model, at: CFrame, id: string)
	local upgrade = Outfits.hqUpgrade(id)
	part(model, "Plans", Vector3.new(8, 4.4, 0.15), at, rgb(64, 104, 158))
	words(model, Vector3.new(7.2, 1.7, 0.1), at * CFrame.new(0, 0.9, -0.14), string.upper(upgrade.Name), CREAM)
	words(model, Vector3.new(7.2, 1.1, 0.1), at * CFrame.new(0, -1, -0.14), `{money(upgrade.Price)} from the treasury`, rgb(190, 212, 240))
end

local function shell(model: Model, base: CFrame, color: Color3, garage: boolean)
	local split = 6
	part(model, "Floor", Vector3.new(WIDE / 2 + split, 1, DEEP), base * CFrame.new(-(WIDE / 2 - split) / 2, -0.5, 0), WOOD, nil, Enum.Material.WoodPlanks)
	part(model, "Floor", Vector3.new(WIDE / 2 - split, 1, DEEP), base * CFrame.new((WIDE / 2 + split) / 2, -0.5, 0), if garage then CONCRETE else WOOD, nil, if garage then Enum.Material.Concrete else Enum.Material.WoodPlanks)
	part(model, "Ceiling", Vector3.new(WIDE + 2, 1, DEEP + 2), base * CFrame.new(0, HIGH + 0.5, 0), TRIM)
	for _, s in { -1, 1 } do
		part(model, "Wall", Vector3.new(WIDE + 2, HIGH, 1), base * CFrame.new(0, HIGH / 2, s * (DEEP / 2 + 0.5)), WALL)
		part(model, "Wall", Vector3.new(1, HIGH, DEEP), base * CFrame.new(s * (WIDE / 2 + 0.5), HIGH / 2, 0), WALL)
		-- a dark skirting and a stripe in the syndicate's color
		part(model, "Skirting", Vector3.new(WIDE, 1.2, 0.2), base * CFrame.new(0, 0.6, s * (DEEP / 2 - 0.1)), TRIM)
		part(model, "Skirting", Vector3.new(0.2, 1.2, DEEP - 0.4), base * CFrame.new(s * (WIDE / 2 - 0.1), 0.6, 0), TRIM)
		part(model, "Stripe", Vector3.new(WIDE, 0.7, 0.12), base * CFrame.new(0, 11.6, s * (DEEP / 2 - 0.06)), color)
		part(model, "Stripe", Vector3.new(0.12, 0.7, DEEP - 0.24), base * CFrame.new(s * (WIDE / 2 - 0.06), 11.6, 0), color)
	end
	for _, x in { -24, 0, 24 } do
		part(model, "Beam", Vector3.new(1, 0.9, DEEP), base * CFrame.new(x, HIGH - 0.45, 0), DARK)
	end
	for _, x in { -30, -12, 12, 30 } do
		for _, z in { -12, 12 } do
			local lamp = part(model, "Lamp", Vector3.new(4, 0.25, 1.2), base * CFrame.new(x, HIGH - 1.4, z), rgb(255, 240, 214), nil, Enum.Material.Neon)
			part(model, "Shade", Vector3.new(4.4, 0.3, 1.6), base * CFrame.new(x, HIGH - 1.12, z), DARK)
			part(model, "Rod", Vector3.new(0.15, 1, 0.15), base * CFrame.new(x, HIGH - 0.5, z), DARK)
			PropKit.light(lamp, rgb(255, 226, 184), 30, 0.75)
		end
	end
end

local function lounge(model: Model, base: CFrame, color: Color3)
	part(model, "Rug", Vector3.new(15, 0.08, 14), base * CFrame.new(-27, 0.04, -8), color:Lerp(DARK, 0.35), nil, Enum.Material.Fabric)
	part(model, "RugTrim", Vector3.new(13, 0.05, 12), base * CFrame.new(-27, 0.105, -8), color:Lerp(CREAM, 0.45), nil, Enum.Material.Fabric)
	local function sofa(at: CFrame)
		put(model, "HqSofa", at, { Accent = color }, function(m)
			part(m, "Accent", Vector3.new(8, 1.4, 3.2), at * CFrame.new(0, 0.9, 0.1), color)
			part(m, "Accent", Vector3.new(8, 2.4, 0.9), at * CFrame.new(0, 2.7, 1.35), color)
			for _, s in { -1, 1 } do
				part(m, "Accent", Vector3.new(0.9, 1.2, 2.4), at * CFrame.new(s * 3.55, 2.1, -0.35), color)
			end
		end)
	end
	-- (their backs to the wall and to the way in)
	sofa(base * CFrame.new(-33.6, 0.1, -8) * CFrame.Angles(0, math.rad(-90), 0))
	sofa(base * CFrame.new(-26, 0.1, -16.4) * ABOUT)
	part(model, "Low table", Vector3.new(4.4, 0.35, 3), base * CFrame.new(-26, 1.5, -8), WOOD)
	for _, s in { -1, 1 } do
		part(model, "Low table", Vector3.new(0.4, 1.3, 2.4), base * CFrame.new(-26 + s * 1.7, 0.7, -8), DARK)
	end
end

local function trophies(model: Model, base: CFrame, outfit: Outfits.Outfit)
	for i, trophy in Outfits.trophies(outfit) do
		local at = base * CFrame.new(-21 + i * 5.6, 0, DEEP / 2 - 1.8)
		part(model, "Plinth", Vector3.new(3, 3.6, 3), at * CFrame.new(0, 1.8, 0), CREAM)
		part(model, "PlinthTop", Vector3.new(3.4, 0.3, 3.4), at * CFrame.new(0, 3.75, 0), TRIM)
		if trophy.tier > 0 then
			local on = at * CFrame.new(0, 3.9, 0)
			local cup = CUPS[trophy.tier]
			put(model, "HqTrophy", on, { Cup = cup }, function(m)
				part(m, "Base", Vector3.new(1.5, 0.5, 1.5), on * CFrame.new(0, 0.25, 0), DARK)
				rod(m, "Cup", 1, 0.4, on * CFrame.new(0, 0.5, 0), cup)
				rod(m, "Cup", 1.4, 1.8, on * CFrame.new(0, 1.5, 0), cup)
			end)
		end
		local function figure(n: number): string
			return if trophy.money then money(n) else tostring(math.floor(n))
		end
		words(model, Vector3.new(2.8, 0.9, 0.1), at * CFrame.new(0, 2.7, -1.56), trophy.name, DARK)
		words(model, Vector3.new(2.8, 0.8, 0.1), at * CFrame.new(0, 1.7, -1.56), if trophy.have >= trophy.goal then figure(trophy.have) else `{figure(trophy.have)} / {figure(trophy.goal)}`, rgb(96, 92, 104))
	end
end

local function garage(model: Model, base: CFrame, cars: { Car }, bays: { CFrame }): BasePart
	-- a low wall between it and the rest, with a way through
	for _, z in { -15.5, 15.5 } do
		part(model, "Divider", Vector3.new(0.8, 3.4, 17), base * CFrame.new(6.4, 1.7, z), TRIM)
		part(model, "DividerTop", Vector3.new(1.2, 0.3, 17.2), base * CFrame.new(6.4, 3.55, z), STEEL)
	end
	local show = ReplicatedStorage:FindFirstChild("Showroom")
	for i = 1, 3 do
		local at = base * CFrame.new(25, 0, -26 + i * 12.5)
		for _, s in { -1, 1 } do
			part(model, "Line", Vector3.new(19, 0.05, 0.4), at * CFrame.new(0, 0.025, s * 5.4), rgb(244, 208, 96))
		end
		local car = cars[i]
		local source = car and show and show:FindFirstChild(car.type)
		if car and source and source:IsA("Model") then
			local copy = source:Clone()
			for _, p in copy:GetDescendants() do
				if p:IsA("BasePart") then
					if p.Name == "Body" or p.Color == rgb(200, 60, 60) then
						p.Color = car.color
					end
					p.CanCollide = true
				end
			end
			copy:PivotTo(at * TURN)
			copy.Parent = model
			words(model, Vector3.new(8, 1.1, 0.1), base * CFrame.new(WIDE / 2 - 0.2, 6.6, -26 + i * 12.5) * CFrame.Angles(0, math.rad(90), 0), `{car.owner}'s {car.type}`, CREAM)
		end
	end
	-- the roller door, and the screen beside it to take one out
	local door = base * CFrame.new(27, 0, -DEEP / 2)
	for i = 0, 8 do
		part(model, "Shutter", Vector3.new(13, 1.05, 0.3), door * CFrame.new(0, 0.6 + i * 1.15, 0.2), STEEL)
	end
	for _, s in { -1, 1 } do
		part(model, "ShutterRail", Vector3.new(0.6, 10.6, 0.6), door * CFrame.new(s * 6.8, 5.3, 0.3), DARK)
	end
	part(model, "Post", Vector3.new(1, 3.2, 0.8), base * CFrame.new(14, 1.6, -DEEP / 2 + 1.2), DARK)
	local screen = part(model, "Screen", Vector3.new(2.6, 1.8, 0.3), base * CFrame.new(14, 4, -DEEP / 2 + 1.2), rgb(70, 170, 220))
	screen:SetAttribute("Lot", "Headquarters garage")
	screen:SetAttribute("Inside", true)
	words(model, Vector3.new(2.3, 1.2, 0.1), screen.CFrame * ABOUT * CFrame.new(0, 0, -0.2), "TAKE ONE OUT", CREAM)
	for _, bay in bays do
		PropKit.hidden(screen, "Bay", Vector3.new(10, 0.2, 18), bay)
	end
	CollectionService:AddTag(screen, Config.Tags.CarKiosk)
	return screen
end

-- Builds `outfit`'s room with its floor at `base`. `cars`: members' cars to show; `bays`: where ones
-- taken out in the garage go.
function HqRooms.build(home: Instance, base: CFrame, outfit: Outfits.Outfit, cars: { Car }, bays: { CFrame }): Room
	local color = Config.Outfits.Colors[outfit.color] or Config.Outfits.Colors[1]
	local up = outfit.hqUp
	local model = Instance.new("Model")
	model.Name = "Headquarters"
	shell(model, base, color, up.garage == true)
	words(model, Vector3.new(26, 2.4, 0.1), base * CFrame.new(-4, 13.2, DEEP / 2 - 0.12), string.upper(outfit.name), color:Lerp(CREAM, 0.35), "Name")

	-- the way out
	local out = base * CFrame.new(-6, 0, -DEEP / 2)
	part(model, "ExitDoor", Vector3.new(4.4, 7.6, 0.3), out * CFrame.new(0, 3.8, 0.15), DARK)
	part(model, "ExitFrame", Vector3.new(5.4, 0.5, 0.6), out * CFrame.new(0, 7.85, 0.3), color)
	for _, s in { -1, 1 } do
		part(model, "ExitFrame", Vector3.new(0.5, 7.6, 0.6), out * CFrame.new(s * 2.45, 3.8, 0.3), color)
	end
	local exit = PropKit.prompt(PropKit.hidden(model, "Exit", Vector3.one, out * CFrame.new(0, 3.5, 1)), "Leave", "Go outside", outfit.name, { reach = 9 })

	-- the vault, always there; the bigger one's a second door
	local function vault(at: CFrame)
		put(model, "HqVault", at, nil, function(m)
			part(m, "Dark", Vector3.new(10, 10, 1), at * CFrame.new(0, 5, 0.5), rgb(84, 88, 100))
			part(m, "Steel", Vector3.new(0.6, 8.4, 8.4), at * CFrame.new(0, 5, -0.2) * TURN, STEEL, Enum.PartType.Cylinder)
			part(m, "Gold", Vector3.new(0.4, 2, 2), at * CFrame.new(0, 5, -0.6) * TURN, CUPS[3], Enum.PartType.Cylinder)
		end)
	end
	vault(base * CFrame.new(-29, 0, DEEP / 2 - 1.1))
	local left = base * CFrame.new(-WIDE / 2, 0, 0) * CFrame.Angles(0, math.rad(-90), 0)
	if up.vault then
		vault(left * CFrame.new(15, 0, -1.1))
	else
		plans(model, left * CFrame.new(15, 5.5, -0.1), "vault")
	end

	-- the table everyone stands round
	local at = base * CFrame.new(-10, 0, 3)
	put(model, "HqTable", at, nil, function(m)
		part(m, "Wood", Vector3.new(11, 0.4, 5.6), at * CFrame.new(0, 2.9, 0), WOOD)
		part(m, "Paper", Vector3.new(6.4, 0.05, 3.8), at * CFrame.new(0, 3.13, 0), rgb(196, 182, 148))
		for _, s in { -1, 1 } do
			part(m, "Wood", Vector3.new(0.8, 2.7, 4), at * CFrame.new(s * 4, 1.35, 0), DARK)
		end
	end)

	if up.lounge then
		lounge(model, base, color)
	else
		plans(model, left * CFrame.new(-8, 5.5, -0.1), "lounge")
	end
	if up.trophies then
		trophies(model, base, outfit)
	else
		plans(model, base * CFrame.new(-6, 5.5, DEEP / 2 - 0.1), "trophies")
	end
	-- the lookout's screens, by the way in
	if up.lookout then
		local wall = base * CFrame.new(-16, 0, -DEEP / 2) * ABOUT
		part(model, "Desk", Vector3.new(9, 0.35, 2.6), wall * CFrame.new(0, 2.8, -1.4), DARK)
		for i = 0, 5 do
			local spot = wall * CFrame.new((i % 3 - 1) * 3, 5 + (i // 3) * 2.2, -0.3)
			part(model, "Bezel", Vector3.new(2.8, 2, 0.4), spot, DARK)
			part(model, "Monitor", Vector3.new(2.5, 1.7, 0.1), spot * CFrame.new(0, 0, -0.24), if i % 2 == 0 then rgb(96, 170, 150) else rgb(110, 150, 190))
		end
	else
		plans(model, base * CFrame.new(-16, 5.5, -DEEP / 2 + 0.1) * ABOUT, "lookout")
	end
	local kiosk: BasePart? = nil
	if up.garage then
		kiosk = garage(model, base, cars, bays)
	else
		plans(model, base * CFrame.new(WIDE / 2 - 0.1, 5.5, 0) * CFrame.Angles(0, math.rad(90), 0), "garage")
	end
	local corner = base * CFrame.new(25, 0, DEEP / 2 - 1.8)
	if up.workshop then
		put(model, "HqBench", corner, nil, function(m)
			part(m, "Wood", Vector3.new(9, 0.4, 2.8), corner * CFrame.new(0, 3.2, 0), WOOD)
			for _, s in { -1, 1 } do
				part(m, "Red", Vector3.new(2.2, 3, 2.4), corner * CFrame.new(s * 3.2, 1.5, 0), rgb(214, 88, 76))
			end
			part(m, "Dark", Vector3.new(9, 4.2, 0.2), corner * CFrame.new(0, 6.3, 1.3), DARK)
		end)
	else
		plans(model, base * CFrame.new(18, 5.5, DEEP / 2 - 0.1), "workshop")
	end
	model.Parent = home
	return { model = model, inside = out * CFrame.new(0, 3.2, 5) * ABOUT, exit = exit, kiosk = kiosk }
end

return HqRooms
