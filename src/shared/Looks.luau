--!strict
-- How a player's cars can look: finish, livery, wheels, underglow and horn (paint is the
-- dealership's own: DealershipService). Some are bought with clean money, some come from feats
-- (Shared/Feats). A look that's yours goes on any car you own. None of them changes how a car drives,
-- or how the police tell it apart: only its paint does that.
--
-- LooksService keeps what's owned and worn; `dress` puts a car's looks on its model, for the server's
-- cars and for the showroom's; `glow` lights the ground under it, on the client only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)

export type Slot = "finish" | "livery" | "wheels" | "glow" | "horn"
export type Look = {
	id: string,
	slot: Slot,
	name: string,
	-- clean money; nil for one that's free or comes from a feat
	price: number?,
	color: Color3?,
	-- which of the modeled designs it is (Livery<kind>, Wheel<kind>)
	kind: string?,
	-- another livery on top of it, in its own color
	over: { kind: string, color: Color3 }?,
}
-- slot -> look id
export type Worn = { [string]: string }

local Looks = {}

Looks.Slots = { "finish", "livery", "wheels", "glow", "horn" } :: { Slot }

local rgb = Color3.fromRGB

-- The first of each slot is what a car comes with.
Looks.List = {
	{ id = "finish.gloss", slot = "finish", name = "Gloss" },
	{ id = "finish.matte", slot = "finish", name = "Matte", price = 4000 },
	{ id = "finish.metallic", slot = "finish", name = "Metallic", price = 8000 },
	{ id = "finish.pearl", slot = "finish", name = "Pearl" },
	{ id = "finish.chrome", slot = "finish", name = "Chrome" },

	{ id = "livery.none", slot = "livery", name = "Plain" },
	{ id = "livery.Stripes", slot = "livery", name = "Racing stripes", price = 12000, kind = "Stripes" },
	{ id = "livery.TwoTone", slot = "livery", name = "Two-tone", price = 12000, kind = "TwoTone" },
	{ id = "livery.Getaway", slot = "livery", name = "Getaway", kind = "Getaway" },
	{ id = "livery.Squad", slot = "livery", name = "Squad", kind = "Squad" },
	-- the Haldens' boat's own yellow, over whatever's under it
	{ id = "livery.Marigold", slot = "livery", name = "Marigold", kind = "TwoTone", color = rgb(240, 190, 62) },
	-- Nadia's: burgundy, with a line of brass
	{ id = "livery.Halcyon", slot = "livery", name = "Halcyon", kind = "TwoTone", color = rgb(112, 26, 44), over = { kind = "Stripes", color = rgb(206, 164, 84) } },
	{ id = "livery.Sunset", slot = "livery", name = "Sunset Motel", kind = "TwoTone", color = rgb(238, 120, 104), over = { kind = "Stripes", color = rgb(92, 178, 190) } },
	{ id = "livery.Queen", slot = "livery", name = "Queen of Hearts", kind = "TwoTone", color = rgb(244, 238, 226), over = { kind = "Stripes", color = rgb(204, 48, 62) } },
	{ id = "livery.Prairie", slot = "livery", name = "Prairie '74", kind = "TwoTone", color = rgb(236, 146, 60), over = { kind = "Stripes", color = rgb(250, 236, 204) } },
	{ id = "livery.Honey", slot = "livery", name = "Honeycomb", kind = "TwoTone", color = rgb(244, 184, 60), over = { kind = "Stripes", color = rgb(96, 62, 40) } },
	-- the mill's old truck: cream over whatever's under it
	{ id = "livery.Tully", slot = "livery", name = "Tully & Briggs", kind = "TwoTone", color = rgb(236, 220, 186) },

	{ id = "wheels.stock", slot = "wheels", name = "Stock" },
	{ id = "wheels.blade", slot = "wheels", name = "Blade", price = 5000, kind = "Blade" },
	{ id = "wheels.dish", slot = "wheels", name = "Deep dish", price = 9000, kind = "Dish" },
	{ id = "wheels.mesh", slot = "wheels", name = "Mesh", price = 15000, kind = "Mesh" },
	{ id = "wheels.turbine", slot = "wheels", name = "Turbine", kind = "Turbine" },
	{ id = "wheels.vault", slot = "wheels", name = "Vault", kind = "Vault" },
	{ id = "wheels.crown", slot = "wheels", name = "Crown", kind = "Crown" },

	{ id = "glow.none", slot = "glow", name = "Off" },
	{ id = "glow.cyan", slot = "glow", name = "Cyan", price = 10000, color = rgb(60, 220, 255) },
	{ id = "glow.violet", slot = "glow", name = "Violet", price = 10000, color = rgb(160, 90, 255) },
	{ id = "glow.pink", slot = "glow", name = "Pink", price = 10000, color = rgb(255, 90, 190) },
	{ id = "glow.lime", slot = "glow", name = "Lime", price = 10000, color = rgb(140, 255, 80) },
	{ id = "glow.amber", slot = "glow", name = "Amber", price = 10000, color = rgb(255, 170, 50) },
	{ id = "glow.white", slot = "glow", name = "White", price = 10000, color = rgb(235, 240, 255) },
	{ id = "glow.ember", slot = "glow", name = "Ember", color = rgb(255, 86, 40) },
	{ id = "glow.gold", slot = "glow", name = "Rubber duck", color = rgb(255, 214, 40) },

	{ id = "horn.basic", slot = "horn", name = "Standard" },
	{ id = "horn.truck", slot = "horn", name = "Big rig", price = 2500 },
	{ id = "horn.beep", slot = "horn", name = "Beep beep", price = 2500 },
	{ id = "horn.twotone", slot = "horn", name = "Two-tone" },
	{ id = "horn.duet", slot = "horn", name = "Duet" },
	{ id = "horn.fanfare", slot = "horn", name = "Fanfare" },
	{ id = "horn.duck", slot = "horn", name = "Duck" },
} :: { Look }

-- What each horn plays: a sound (Shared/Sounds) at a pitch, `at` seconds in, for `length` seconds.
export type Note = { sound: string, at: number, pitch: number, length: number }
Looks.Horns = {
	["horn.basic"] = { { sound = "Horn", at = 0, pitch = 1, length = 0.5 } },
	["horn.truck"] = { { sound = "HornTruck", at = 0, pitch = 1, length = 0.75 } },
	["horn.beep"] = {
		{ sound = "Horn", at = 0, pitch = 1.5, length = 0.13 },
		{ sound = "Horn", at = 0.2, pitch = 1.5, length = 0.2 },
	},
	["horn.twotone"] = {
		{ sound = "Horn", at = 0, pitch = 1.26, length = 0.3 },
		{ sound = "Horn", at = 0.32, pitch = 0.94, length = 0.45 },
	},
	["horn.fanfare"] = {
		{ sound = "Horn", at = 0, pitch = 1, length = 0.13 },
		{ sound = "Horn", at = 0.15, pitch = 1, length = 0.13 },
		{ sound = "Horn", at = 0.3, pitch = 1.26, length = 0.18 },
		{ sound = "Horn", at = 0.5, pitch = 1.5, length = 0.55 },
		{ sound = "Horn", at = 0.5, pitch = 1, length = 0.55 },
	},
	["horn.duck"] = {
		{ sound = "Squeak", at = 0, pitch = 0.9, length = 0.5 },
		{ sound = "Squeak", at = 0.32, pitch = 1.1, length = 0.6 },
	},
	-- two that answer each other, then finish together
	["horn.duet"] = {
		{ sound = "Horn", at = 0, pitch = 1, length = 0.17 },
		{ sound = "Horn", at = 0.2, pitch = 1.26, length = 0.17 },
		{ sound = "Horn", at = 0.4, pitch = 1, length = 0.4 },
		{ sound = "Horn", at = 0.4, pitch = 1.5, length = 0.3 },
	},
} :: { [string]: { Note } }

local byId: { [string]: Look } = {}
local first: { [string]: Look } = {}
for _, look in Looks.List do
	byId[look.id] = look
	first[look.slot] = first[look.slot] or look
end

function Looks.get(id: unknown): Look?
	return if typeof(id) == "string" then byId[id] else nil
end

-- What a car comes with in this slot.
function Looks.stock(slot: string): Look
	return first[slot]
end

-- The one a car has on in this slot.
function Looks.on(worn: Worn?, slot: string): Look
	local look = worn and byId[worn[slot] or ""]
	return if look and look.slot == slot then look else first[slot]
end

-- Whether it takes neither money nor a feat.
function Looks.isFree(look: Look): boolean
	return look.price == nil and Feats.forLook(look.id) == nil
end

---------------------------------------------------------------------------------------------------
-- Putting them on
---------------------------------------------------------------------------------------------------

local FINISH: { [string]: { material: Enum.Material, shine: number } } = {
	["finish.gloss"] = { material = Enum.Material.SmoothPlastic, shine = 0.08 },
	["finish.matte"] = { material = Enum.Material.Rubber, shine = 0 },
	["finish.metallic"] = { material = Enum.Material.Metal, shine = 0.3 },
	["finish.pearl"] = { material = Enum.Material.SmoothPlastic, shine = 0.32 },
	["finish.chrome"] = { material = Enum.Material.Metal, shine = 0.62 },
}
local LIGHT, DARK = rgb(244, 244, 240), rgb(34, 34, 40)

-- Whether the models have the parts for this slot's designs (they came with the 2026 vehicles).
function Looks.modeled(slot: string, car: Instance?, rims: Instance?): boolean
	if slot == "livery" then
		return car ~= nil and car:FindFirstChild("LiveryStripes") ~= nil
	elseif slot == "wheels" then
		return rims ~= nil and rims:FindFirstChild("WheelBlade") ~= nil
	end
	return true
end

-- Draws a car template's rims in behind the tires' outer walls, wherever they stand out past them (the
-- cars modeled before December 2026: the ones since sit right already, and aren't touched).
function Looks.tuck(template: Instance)
	for _, corner in { "FL", "FR", "RL", "RR" } do
		local tire, rim = template:FindFirstChild("Wheel" .. corner), template:FindFirstChild("Hubcap" .. corner)
		if not (tire and rim and tire:IsA("BasePart") and rim:IsA("BasePart")) then
			continue
		end
		local side = math.sign(tire.Position.X)
		local over = (side * rim.Position.X + rim.Size.X / 2) - (side * tire.Position.X + tire.Size.X / 2 - 0.1)
		if over > 0 then
			for _, name in { "Hubcap" .. corner, "HubcapNut" .. corner } do
				local p = template:FindFirstChild(name)
				if p and p:IsA("BasePart") then
					p.CFrame += Vector3.new(-side * over, 0, 0)
				end
			end
		end
	end
end

-- Puts right what's wrong with the cars modeled in December 2026 (models made since aren't changed by it).
-- Their tires, rims and pipes have the faces of everything round turned inward, so they're drawn from
-- both sides; and the Voltaic's front lamps, laid over a fold in its nose, came out ragged: each is a
-- plain bar instead. Before anything clones a template: Studio's tools and CarFactory run it.
local RAGGED = Vector3.new(2.654, 0.218, 0.432)
function Looks.mend(template: Instance)
	for _, p in template:GetChildren() do
		if p:IsA("MeshPart") and (string.find(p.Name, "^Wheel") or string.find(p.Name, "^Hubcap") or p.Name == "Chrome") then
			(p :: any).DoubleSided = true
		end
	end
	for _, name in { "HeadlightL", "HeadlightR" } do
		local old = template:FindFirstChild(name)
		if old and old:IsA("MeshPart") and (old.Size - RAGGED).Magnitude < 0.02 then
			local side = math.sign(old.Position.X)
			local lamp = Instance.new("Part")
			lamp.Name = name
			lamp.Size = Vector3.new(2.5, 0.13, 0.3)
			-- (under the lip of the nose, and swept back with it)
			lamp.CFrame = CFrame.new(side * 1.4, -0.2, -7.62) * CFrame.Angles(0, math.rad(-10 * side), 0)
			lamp.Color, lamp.Material = old.Color, old.Material
			lamp.TopSurface, lamp.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			lamp.Anchored, lamp.CastShadow = old.Anchored, false
			lamp.CanCollide, lamp.CanTouch, lamp.CanQuery = false, false, false
			lamp.Parent = template
			old:Destroy()
		end
	end
end

-- Swaps the four rims for a kind out of `rims` (nil: back to its own). They're modeled facing right,
-- for a tire 3 studs across, 0.3 in from its outer edge.
local function fitWheels(model: Model, kind: string?, rims: Instance?)
	for _, p in model:GetChildren() do
		if p.Name == "RimPart" then
			p:Destroy()
		end
	end
	local sources: { BasePart } = {}
	if kind and rims then
		for _, name in { "Wheel" .. kind, "Wheel" .. kind .. "Dark" } do
			local source = rims:FindFirstChild(name)
			if source and source:IsA("BasePart") then
				table.insert(sources, source)
			end
		end
	end
	for _, corner in { "FL", "FR", "RL", "RR" } do
		local tire = model:FindFirstChild("Wheel" .. corner)
		if not tire or not tire:IsA("BasePart") then
			continue
		end
		for _, name in { "Hubcap" .. corner, "HubcapNut" .. corner } do
			local own = model:FindFirstChild(name)
			if own and own:IsA("BasePart") then
				own.Transparency = if #sources > 0 then 1 else 0
			end
		end
		local left = string.sub(corner, 2) == "L"
		local scale = tire.Size.Y / 3
		local out = tire.Size.X / 2 - 0.3 * scale
		for _, source in sources do
			local rim = source:Clone()
			rim.Name = "RimPart"
			rim.Size = source.Size * scale
			local at = CFrame.new(if left then -out else out, 0, 0)
				* CFrame.Angles(0, if left then math.pi else 0, 0)
				* CFrame.new(source.Position.X * scale, source.Position.Y * scale, 0)
			rim.CFrame = tire.CFrame * at
			rim.Massless = true
			rim.CanCollide, rim.CanTouch, rim.CanQuery = false, false, false
			rim.Anchored = tire.Anchored
			if not tire.Anchored then
				-- (to the tire, so it rolls and steers with it)
				local weld = Instance.new("Weld")
				weld.Part0, weld.Part1, weld.C0 = tire, rim, at
				weld.Parent = rim
			end
			rim.Parent = model
		end
	end
end

-- Puts everything in `worn` on a car painted `color`. The glow and horn are only written on it, as
-- the attributes Glow and Horn, along with its Finish and Paint.
function Looks.dress(model: Model, worn: Worn?, color: Color3, rims: Instance?)
	local finish = Looks.on(worn, "finish")
	local livery = Looks.on(worn, "livery")
	local wheels = Looks.on(worn, "wheels")
	local how = FINISH[finish.id]
	-- (white on a dark car, dark on a light one)
	local _, _, value = color:ToHSV()
	local pale = value > 0.85 and color.R + color.G + color.B > 2.2
	for _, p in model:GetChildren() do
		if not p:IsA("BasePart") then
			continue
		elseif p.Name == "Body" then
			p.Material, p.Reflectance = how.material, how.shine
		elseif string.sub(p.Name, 1, 6) == "Livery" then
			local over = if livery.over and p.Name == "Livery" .. livery.over.kind then livery.over else nil
			local on = over ~= nil or (livery.kind ~= nil and p.Name == "Livery" .. livery.kind)
			p.Transparency = if on then 0 else 1
			p.CastShadow = false
			p.Color = if over then over.color else livery.color or (if pale then DARK else LIGHT)
		end
	end
	local was = model:GetAttribute("Wheels")
	if was ~= wheels.id and (was ~= nil or wheels.kind) then
		fitWheels(model, wheels.kind, rims)
	end
	model:SetAttribute("Wheels", wheels.id)
	model:SetAttribute("Finish", finish.id)
	model:SetAttribute("Paint", color)
	model:SetAttribute("Glow", Looks.on(worn, "glow").id)
	model:SetAttribute("Horn", Looks.on(worn, "horn").id)
end

-- Lights the ground under a car (client): four soft lights along its sills, or none. `body` is its
-- main part, `ground` how far below its middle the tires stand.
function Looks.glow(body: BasePart, ground: number, id: string?)
	for _, child in body:GetChildren() do
		if child.Name == "GlowPoint" then
			child:Destroy()
		end
	end
	local look = Looks.get(id)
	local color = look and look.color
	if not color then
		return
	end
	for _, x in { -1, 1 } do
		for _, z in { -0.24, 0.24 } do
			local point = Instance.new("Attachment")
			point.Name = "GlowPoint"
			point.Position = Vector3.new(x * body.Size.X * 0.4, -ground + 0.7, z * body.Size.Z)
			local light = Instance.new("PointLight")
			light.Color = color
			light.Brightness = 2.4
			light.Range = 8.5
			light.Shadows = false
			light.Parent = point
			point.Parent = body
		end
	end
end

-- A pearl's color, seen from `angle` (0 along the car, 1 across it): it drifts as you go round.
function Looks.pearl(color: Color3, angle: number): Color3
	local h, s, v = color:ToHSV()
	local turned = Color3.fromHSV((h + 0.12) % 1, math.clamp(s * 0.75, 0, 1), math.clamp(v * 1.1 + 0.05, 0, 1))
	return color:Lerp(turned, math.clamp(angle, 0, 1))
end

Looks.Enabled = Config.Looks.Enabled

return Looks
