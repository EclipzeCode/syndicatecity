--!strict
-- How a player's cars can look: finish, livery, wheels, underglow and horn (paint is the
-- dealership's own: DealershipService). Some are bought with clean money, some come from feats
-- (Shared/Feats). The ones with shop = "body" are sold nowhere but Slackwater's body shop, for dirty
-- cash: wraps, window tint, tire smoke, exhaust flames, moving underglow and plates; and that's where
-- boats and planes get theirs. A look that's yours goes on anything you own that takes it. None of
-- them changes how a car drives, or how the police tell it apart: only its paint does that.
--
-- LooksService keeps what's owned and worn; `dress` puts a car's looks on its model, for the server's
-- cars and for the showroom's; `glow` lights the ground under it, on the client only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)

export type Slot = "finish" | "livery" | "wheels" | "glow" | "horn" | "tint" | "smoke" | "flame" | "plate"
export type Look = {
	id: string,
	slot: Slot,
	name: string,
	-- clean money; nil for one that's free or comes from a feat
	price: number?,
	-- what it takes to buy it (nil: nothing)
	rank: string?,
	color: Color3?,
	-- which of the modeled designs it is (Livery<kind>, Wheel<kind>)
	kind: string?,
	-- another livery on top of it, in its own color
	over: { kind: string, color: Color3 }?,
	-- "body": only the body shop sells it (for dirty cash)
	shop: string?,
	-- a patterned wrap (art/blender/wraps.py), cut for each vehicle; `second` is its other color
	wrap: boolean?,
	second: Color3?,
	-- a light that breathes from `color` to this and back, once every `period` seconds; or goes
	-- slowly round every color there is
	pulse: Color3?,
	period: number?,
	cycle: boolean?,
	-- how much a tint reflects
	shine: number?,
}
-- slot -> look id
export type Worn = { [string]: string }

local Looks = {}

Looks.Slots = { "finish", "livery", "wheels", "glow", "horn", "tint", "smoke", "flame", "plate" } :: { Slot }

local rgb = Color3.fromRGB

-- What a boat and a plane take (their liveries: only the wraps). Cars take everything.
local CRAFT: { [string]: { string } } = {
	Boat = { "finish", "livery", "tint", "glow", "plate" },
	Plane = { "finish", "livery", "tint", "smoke", "plate" },
}
local NOT_BIKES = { "livery", "wheels", "tint", "plate" }

-- The first of each slot is what a car comes with.
Looks.List = {
	{ id = "finish.gloss", slot = "finish", name = "Gloss" },
	{ id = "finish.matte", slot = "finish", name = "Matte", price = 4000 },
	{ id = "finish.metallic", slot = "finish", name = "Metallic", price = 8000 },
	{ id = "finish.pearl", slot = "finish", name = "Pearl" },
	{ id = "finish.chrome", slot = "finish", name = "Chrome" },
	{ id = "finish.rust", slot = "finish", name = "Rust bucket", price = 6000, shop = "body" },
	{ id = "finish.plate", slot = "finish", name = "Tread plate", price = 9000, shop = "body" },
	{ id = "finish.foil", slot = "finish", name = "Foil", price = 14000, shop = "body" },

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
	-- the body shop's wraps
	{ id = "livery.NightCamo", slot = "livery", name = "Night camo", price = 28000, shop = "body", wrap = true, kind = "Camo", color = rgb(46, 50, 58), second = rgb(122, 130, 140) },
	{ id = "livery.DuneCamo", slot = "livery", name = "Dune camo", price = 28000, shop = "body", wrap = true, kind = "Camo", color = rgb(182, 146, 100), second = rgb(92, 72, 54) },
	{ id = "livery.Shatter", slot = "livery", name = "Shattered", price = 30000, shop = "body", wrap = true, kind = "Shatter", color = rgb(238, 240, 246) },
	{ id = "livery.Dazzle", slot = "livery", name = "Dazzle ship", price = 32000, shop = "body", wrap = true, kind = "Dazzle", color = rgb(30, 32, 40) },
	{ id = "livery.Ooze", slot = "livery", name = "Ooze", price = 32000, shop = "body", wrap = true, kind = "Drip", color = rgb(112, 214, 84) },
	{ id = "livery.Spill", slot = "livery", name = "Pink spill", price = 32000, shop = "body", wrap = true, kind = "Drip", color = rgb(255, 96, 172) },
	{ id = "livery.Hotrod", slot = "livery", name = "Hot rod", price = 36000, shop = "body", wrap = true, kind = "Flames", color = rgb(236, 92, 38), second = rgb(255, 204, 72) },
	{ id = "livery.Ghost", slot = "livery", name = "Ghost flames", price = 36000, shop = "body", wrap = true, kind = "Flames", color = rgb(72, 186, 236), second = rgb(232, 248, 255) },
	{ id = "livery.Riptide", slot = "livery", name = "Riptide", price = 40000, shop = "body", wrap = true, kind = "Riptide", color = rgb(24, 116, 138), second = rgb(216, 244, 240) },
	{ id = "livery.Kraken", slot = "livery", name = "Kraken", price = 50000, rank = "kingpin", shop = "body", wrap = true, kind = "Kraken", color = rgb(24, 92, 92) },
	{ id = "livery.RedKraken", slot = "livery", name = "Red kraken", price = 50000, rank = "kingpin", shop = "body", wrap = true, kind = "Kraken", color = rgb(170, 40, 48) },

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
	{ id = "glow.heartbeat", slot = "glow", name = "Heartbeat", price = 36000, shop = "body", color = rgb(255, 56, 60), pulse = rgb(70, 8, 14), period = 2.6 },
	{ id = "glow.deep", slot = "glow", name = "Deep water", price = 36000, shop = "body", color = rgb(40, 110, 255), pulse = rgb(50, 236, 214), period = 5 },
	{ id = "glow.dusk", slot = "glow", name = "Dusk", price = 36000, shop = "body", color = rgb(255, 150, 50), pulse = rgb(226, 60, 190), period = 5 },
	{ id = "glow.spectrum", slot = "glow", name = "Spectrum", price = 60000, shop = "body", color = rgb(150, 120, 255), cycle = true, period = 12 },

	{ id = "tint.stock", slot = "tint", name = "As it comes" },
	{ id = "tint.limo", slot = "tint", name = "Limo black", price = 6000, shop = "body", color = rgb(12, 12, 16), shine = 0.12 },
	{ id = "tint.amber", slot = "tint", name = "Amber", price = 10000, shop = "body", color = rgb(204, 128, 40), shine = 0.18 },
	{ id = "tint.ruby", slot = "tint", name = "Ruby", price = 10000, shop = "body", color = rgb(142, 26, 40), shine = 0.18 },
	{ id = "tint.violet", slot = "tint", name = "Violet", price = 10000, shop = "body", color = rgb(104, 58, 168), shine = 0.18 },
	{ id = "tint.sea", slot = "tint", name = "Sea glass", price = 10000, shop = "body", color = rgb(44, 146, 140), shine = 0.18 },
	{ id = "tint.mirror", slot = "tint", name = "Mirror", price = 16000, shop = "body", color = rgb(176, 184, 194), shine = 0.6 },

	{ id = "smoke.stock", slot = "smoke", name = "Plain" },
	{ id = "smoke.black", slot = "smoke", name = "Black", price = 12000, shop = "body", color = rgb(48, 46, 52) },
	{ id = "smoke.red", slot = "smoke", name = "Red", price = 12000, shop = "body", color = rgb(230, 62, 60) },
	{ id = "smoke.gold", slot = "smoke", name = "Gold", price = 12000, shop = "body", color = rgb(246, 188, 62) },
	{ id = "smoke.green", slot = "smoke", name = "Green", price = 12000, shop = "body", color = rgb(98, 210, 104) },
	{ id = "smoke.blue", slot = "smoke", name = "Blue", price = 12000, shop = "body", color = rgb(74, 150, 250) },
	{ id = "smoke.pink", slot = "smoke", name = "Pink", price = 12000, shop = "body", color = rgb(255, 116, 190) },
	{ id = "smoke.spectrum", slot = "smoke", name = "Spectrum", price = 30000, shop = "body", color = rgb(160, 130, 255), cycle = true, period = 6 },

	{ id = "flame.stock", slot = "flame", name = "As it comes" },
	{ id = "flame.orange", slot = "flame", name = "Backfire", price = 16000, shop = "body", color = rgb(255, 120, 36), second = rgb(255, 224, 130) },
	{ id = "flame.blue", slot = "flame", name = "Blue", price = 20000, shop = "body", color = rgb(46, 110, 255), second = rgb(190, 232, 255) },
	{ id = "flame.green", slot = "flame", name = "Green", price = 20000, shop = "body", color = rgb(50, 220, 90), second = rgb(220, 255, 170) },
	{ id = "flame.violet", slot = "flame", name = "Violet", price = 20000, shop = "body", color = rgb(150, 60, 255), second = rgb(236, 200, 255) },
	{ id = "flame.pink", slot = "flame", name = "Pink", price = 20000, shop = "body", color = rgb(255, 60, 160), second = rgb(255, 214, 236) },

	{ id = "plate.blank", slot = "plate", name = "Blank" },
	{ id = "plate.custom", slot = "plate", name = "Your own words", price = 24000, shop = "body" },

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

-- Whether a type of vehicle takes looks of this kind, and this one of them.
function Looks.fits(slot: string, vehicleType: string): boolean
	local tuning = Config.Vehicles.Types[vehicleType] :: any
	if not tuning then
		return false
	elseif tuning.Kind then
		return CRAFT[vehicleType] ~= nil and table.find(CRAFT[vehicleType], slot) ~= nil
	end
	return tuning.Class ~= "bike" or table.find(NOT_BIKES, slot) == nil
end
function Looks.fitsLook(look: Look, vehicleType: string): boolean
	local tuning = Config.Vehicles.Types[vehicleType] :: any
	return Looks.fits(look.slot, vehicleType) and (look.slot ~= "livery" or not tuning.Kind or look.wrap == true or look == first.livery)
end

-- The color of a look at time `t` (the same for everyone who sees it, given the server's clock).
function Looks.colorAt(look: Look, t: number): Color3?
	local color = look.color
	if look.cycle then
		return Color3.fromHSV((t / (look.period or 10)) % 1, 0.72, 1)
	elseif look.pulse and color then
		return color:Lerp(look.pulse, 0.5 - 0.5 * math.cos(t / (look.period or 4) * math.pi * 2))
	end
	return color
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
	["finish.rust"] = { material = Enum.Material.CorrodedMetal, shine = 0 },
	["finish.plate"] = { material = Enum.Material.DiamondPlate, shine = 0.1 },
	["finish.foil"] = { material = Enum.Material.Foil, shine = 0.22 },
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

-- Joins a part to a vehicle's Body, `at` this place on the body.
local function join(body: BasePart, p: BasePart, at: CFrame)
	p.CFrame = body.CFrame * at
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Massless = true
	p.Anchored = body.Anchored
	if not body.Anchored then
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = body, p, at
		weld.Parent = p
	end
	p.Parent = body.Parent
end

-- Where the middle of a vehicle's chassis is from its Body (CarFactory notes it): what everything that
-- goes on it is measured from.
function Looks.center(body: BasePart): CFrame?
	local at = body:GetAttribute("Centre")
	return if typeof(at) == "CFrame" then at else nil
end

-- Swaps the wrap for a look's out of `wraps` (nil: takes it off).
local function fitWrap(model: Model, look: Look, wraps: Instance?)
	for _, p in model:GetChildren() do
		if p.Name == "WrapPart" then
			p:Destroy()
		end
	end
	local body = model:FindFirstChild("Body")
	local center = body and body:IsA("BasePart") and Looks.center(body)
	if not look.wrap or not wraps or not center then
		return
	end
	for suffix, color in { [""] = look.color, B = look.second } do
		local source = wraps:FindFirstChild(`{model:GetAttribute("VehicleType")}{look.kind}{suffix}`)
		if source and source:IsA("BasePart") then
			local p = source:Clone()
			p.Name = "WrapPart"
			p.Color = color
			p.Material, p.Reflectance, p.Transparency = Enum.Material.SmoothPlastic, 0.05, 0
			join(body :: BasePart, p, center * source.CFrame)
		end
	end
end

-- Colors the glass, or puts it back.
local function tintGlass(model: Model, look: Look)
	local glass = model:FindFirstChild("Windows")
	if not glass or not glass:IsA("BasePart") then
		return
	end
	if look.color then
		if glass:GetAttribute("Own") == nil then
			glass:SetAttribute("Own", glass.Color)
			glass:SetAttribute("OwnShine", glass.Reflectance)
		end
		glass.Color, glass.Reflectance = look.color, look.shine or 0.15
	elseif glass:GetAttribute("Own") ~= nil then
		glass.Color, glass.Reflectance = glass:GetAttribute("Own") :: any, glass:GetAttribute("OwnShine") :: any
		glass:SetAttribute("Own", nil)
		glass:SetAttribute("OwnShine", nil)
	end
end

-- Where the words go on each vehicle: the middle of the place, which way it faces and how big it is.
-- A car's go on its number plates; a boat's name on both sides of its stern, a plane's on its tail.
type Spot = { at: Vector3, out: Vector3, size: Vector2 }
Looks.PlateSpots = {
	Sedan = {
		{ at = Vector3.new(0, -0.24, -7.45), out = Vector3.new(0, 0, -1), size = Vector2.new(1.7, 0.4) },
		{ at = Vector3.new(0, 0.26, 7.46), out = Vector3.new(0, 0, 1), size = Vector2.new(1.7, 0.4) },
	},
	Van = {
		{ at = Vector3.new(0, -0.98, -8.77), out = Vector3.new(0, 0, -1), size = Vector2.new(1.7, 0.4) },
		{ at = Vector3.new(0, 0.15, 8.57), out = Vector3.new(0, 0, 1), size = Vector2.new(1.7, 0.4) },
	},
	Kestrel = {
		{ at = Vector3.new(0, 0, 7.74), out = Vector3.new(0, 0, 1), size = Vector2.new(1.7, 0.4) },
	},
	Seraph = {
		{ at = Vector3.new(0, -0.05, 8.215), out = Vector3.new(0, 0, 1), size = Vector2.new(1.7, 0.4) },
	},
	Voltaic = {
		{ at = Vector3.new(0, 0.12, 8.03), out = Vector3.new(0, 0, 1), size = Vector2.new(1.7, 0.4) },
	},
	Boat = {
		{ at = Vector3.new(-3.87, 0.75, 7.4), out = Vector3.new(-0.97, -0.25, 0), size = Vector2.new(4.6, 0.75) },
		{ at = Vector3.new(3.87, 0.75, 7.4), out = Vector3.new(0.97, -0.25, 0), size = Vector2.new(4.6, 0.75) },
	},
	Plane = {
		{ at = Vector3.new(-2.6, 1.25, 5.2), out = Vector3.new(-0.985, 0, 0.17), size = Vector2.new(4, 0.95) },
		{ at = Vector3.new(2.6, 1.25, 5.2), out = Vector3.new(0.985, 0, 0.17), size = Vector2.new(4, 0.95) },
	},
} :: { [string]: { Spot } }

-- Writes `text` on it (nil or "": nothing). It must have been through the text filter already.
function Looks.plate(model: Model, text: string?)
	for _, p in model:GetChildren() do
		if p.Name == "PlateText" then
			p:Destroy()
		end
	end
	local kind = model:GetAttribute("VehicleType")
	local body = model:FindFirstChild("Body")
	local center = body and body:IsA("BasePart") and Looks.center(body)
	local spots = Looks.PlateSpots[kind :: string]
	if not text or text == "" or not center or not spots then
		return
	end
	local onPlate = CRAFT[kind :: string] == nil
	for _, spot in spots do
		local p = Instance.new("Part")
		p.Name = "PlateText"
		p.Size = Vector3.new(spot.size.X, spot.size.Y, 0.02)
		p.Transparency = 1
		join(body :: BasePart, p, center * CFrame.lookAlong(spot.at, spot.out))
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = if onPlate then 110 else 50
		gui.LightInfluence = 1
		gui.MaxDistance = if onPlate then 90 else 220
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
		label.TextScaled = true
		label.Text = text
		label.TextColor3 = if onPlate then rgb(30, 36, 60) else rgb(248, 248, 244)
		if not onPlate then
			-- (over whatever paint or wrap is there)
			local edge = Instance.new("UIStroke")
			edge.Color, edge.Thickness = rgb(28, 30, 38), 5
			edge.Parent = label
		end
		label.Parent = gui
		gui.Parent = p
	end
end

-- Puts everything in `worn` on a car painted `color`: `rims` and `wraps` are the models its wheels and
-- wrap come from, `words` what its plate says. The glow, horn, smoke and flames are only written on it,
-- as attributes of those names, along with its Finish and Paint.
function Looks.dress(model: Model, worn: Worn?, color: Color3, rims: Instance?, wraps: Instance?, words: string?)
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
			local on = over ~= nil or (livery.kind ~= nil and not livery.wrap and p.Name == "Livery" .. livery.kind)
			p.Transparency = if on then 0 else 1
			p.CastShadow = false
			p.Color = if over then over.color else livery.color or (if pale then DARK else LIGHT)
		end
	end
	fitWrap(model, livery, wraps)
	tintGlass(model, Looks.on(worn, "tint"))
	Looks.plate(model, if Looks.on(worn, "plate").id == "plate.custom" then words else nil)
	local was = model:GetAttribute("Wheels")
	if was ~= wheels.id and (was ~= nil or wheels.kind) then
		fitWheels(model, wheels.kind, rims)
	end
	model:SetAttribute("Wheels", wheels.id)
	model:SetAttribute("Finish", finish.id)
	model:SetAttribute("Paint", color)
	model:SetAttribute("Glow", Looks.on(worn, "glow").id)
	model:SetAttribute("Horn", Looks.on(worn, "horn").id)
	model:SetAttribute("Smoke", Looks.on(worn, "smoke").id)
	model:SetAttribute("Flame", Looks.on(worn, "flame").id)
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

-- Turns a light that's already lit to this color (one that moves: `colorAt`).
function Looks.glowColor(body: BasePart, color: Color3)
	for _, point in body:GetChildren() do
		local light = if point.Name == "GlowPoint" then point:FindFirstChildOfClass("PointLight") else nil
		if light then
			light.Color = color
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
