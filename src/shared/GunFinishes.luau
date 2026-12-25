--!strict
-- Gun finishes: a gun's metal, its wood and its stripe in other colors, and nothing else. Bought at the
-- gun shop (Config.GunShop.FinishPrices), once, for every gun there is.
--
-- Works on a Tool (Combat/GearTools) and on a gun on show (UI/ShowroomStage), by the names of their parts;
-- each part remembers its own color, so taking a finish off puts it back.

local Config = require(script.Parent.Config)

local GunFinishes = {}

export type Finish = { id: string, name: string, price: number, body: Color3?, wood: Color3?, stripe: Color3?, shine: number? }

local rgb = Color3.fromRGB
local PRICES = Config.GunShop.FinishPrices

GunFinishes.List = {
	{ id = "stock", name = "As it comes", price = 0 },
	{ id = "night", name = "Night shift", price = PRICES.night, body = rgb(34, 35, 41), wood = rgb(48, 48, 56), stripe = rgb(214, 62, 58) },
	{ id = "bone", name = "Bone", price = PRICES.bone, body = rgb(226, 218, 200), wood = rgb(62, 52, 48), stripe = rgb(40, 40, 46) },
	{ id = "tide", name = "Low tide", price = PRICES.tide, body = rgb(44, 122, 128), wood = rgb(198, 176, 140), stripe = rgb(255, 128, 96) },
	{ id = "oxblood", name = "Oxblood", price = PRICES.oxblood, body = rgb(128, 34, 42), wood = rgb(40, 34, 36), stripe = rgb(226, 184, 98) },
	{ id = "gold", name = "Last bribe", price = PRICES.gold, body = rgb(232, 180, 66), wood = rgb(38, 32, 32), stripe = rgb(246, 240, 224), shine = 0.16 },
} :: { Finish }

local byId: { [string]: Finish } = {}
for _, finish in GunFinishes.List do
	byId[finish.id] = finish
end

function GunFinishes.get(id: unknown): Finish?
	return if typeof(id) == "string" then byId[id] else nil
end

-- what each part is made of (the meshes' names, and the part-built guns')
local ROLE: { [string]: string } = {
	Body = "body", Handle = "body", Slide = "body", Receiver = "body",
	Wood = "wood", SlideWood = "wood", Stock = "wood",
	Stripe = "stripe", SlideStripe = "stripe", Brass = "stripe",
}
-- and the few that aren't what their name says: a wooden pump, dark barrels
local ODD: { [string]: { [string]: string } } = {
	Shotgun = { Slide = "wood", SlideDark = "groove", Groove = "groove" },
	DoubleBarrel = { Slide = "barrel" },
}

-- Puts a finish on a gun, or takes it off (nil or "stock").
function GunFinishes.apply(gun: Instance, weaponId: string, id: string?)
	local finish = GunFinishes.get(id)
	for _, p in gun:GetChildren() do
		if not p:IsA("BasePart") then
			continue
		end
		local name = string.gsub(p.Name, "^Mesh", "")
		local role = (ODD[weaponId] and ODD[weaponId][name]) or ROLE[name]
		if not role then
			continue
		end
		local own = p:GetAttribute("Stock") :: Color3?
		if not own then
			own = p.Color
			p:SetAttribute("Stock", own)
		end
		local color: Color3? = nil
		if finish then
			color = if role == "body" then finish.body
				elseif role == "stripe" then finish.stripe
				elseif role == "barrel" then finish.body and finish.body:Lerp(Color3.new(), 0.35)
				elseif role == "groove" then finish.wood and finish.wood:Lerp(Color3.new(), 0.3)
				else finish.wood
		end
		p.Color = color or own :: Color3
		p.Reflectance = if color and finish and finish.shine and (role == "body" or role == "barrel") then finish.shine else 0
	end
end

return GunFinishes
