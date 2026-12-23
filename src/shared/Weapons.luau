--!strict
-- Every weapon a character can hold: what it's called, how it's used, and its numbers
-- (Config.Weapons). Shared, so the client shows what the server will allow. Each one is a Tool named
-- after it, with a Weapon attribute.
--
-- Kinds:
--   "gun"     hitscan: a shot, or Pellets of them, from a magazine
--   "melee"   whoever's in front, within Range
--   "throw"   one use each, landing where it's aimed

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Kind = "gun" | "melee" | "throw"

export type Def = {
	Id: string,
	Name: string,
	Kind: Kind,
	-- the market item that gives it (nil: everyone has it)
	Item: string?,
	Damage: number,
	FireInterval: number,
	Range: number,
	MagazineSize: number,
	ReloadSeconds: number,
	-- shotguns: how many pellets, how far they spread (degrees), and where the damage starts to
	-- fall off
	Pellets: number,
	Spread: number,
	Near: number,
	-- how many hits on a car one shot counts as
	CarHits: number,
	HeatPerShot: number,
	-- usable from a partner's passenger seat
	FromSeat: boolean,
	-- melee: how long whoever's hit is slowed
	StunSeconds: number,
}

local Weapons = {}

local function def(id: string, name: string, kind: Kind, item: string?): Def
	local cfg = (Config.Weapons :: any)[id]
	return {
		Id = id,
		Name = name,
		Kind = kind,
		Item = item,
		Damage = cfg.Damage or 0,
		FireInterval = cfg.FireInterval,
		Range = cfg.Range,
		MagazineSize = cfg.MagazineSize or 0,
		ReloadSeconds = cfg.ReloadSeconds or 0,
		Pellets = cfg.Pellets or 1,
		Spread = cfg.Spread or 0,
		Near = cfg.Near or cfg.Range,
		CarHits = cfg.CarHits or 1,
		HeatPerShot = cfg.HeatPerShot or 0,
		FromSeat = cfg.Seat ~= nil,
		StunSeconds = cfg.StunSeconds or 0,
	}
end

-- in the order they sit in the backpack
Weapons.List = {
	def("Pistol", "Pistol", "gun"),
	def("Baton", "Stun baton", "melee", "baton"),
	def("Shotgun", "Shotgun", "gun", "shotgun"),
	def("Smoke", "Smoke", "throw", "smoke"),
} :: { Def }

local byId: { [string]: Def } = {}
for _, weapon in Weapons.List do
	byId[weapon.Id] = weapon
end

function Weapons.get(id: unknown): Def?
	return if typeof(id) == "string" then byId[id] else nil
end

-- What this character is holding, if it's one of these.
function Weapons.held(character: Instance?): (Tool?, Def?)
	if character then
		for _, child in character:GetChildren() do
			if child:IsA("Tool") then
				local weapon = Weapons.get(child:GetAttribute("Weapon"))
				if weapon then
					return child, weapon
				end
			end
		end
	end
	return nil, nil
end

-- What one pellet does from `distance` away: all of it up close, a quarter at the end of its range.
function Weapons.damageAt(weapon: Def, distance: number): number
	if weapon.Near >= weapon.Range then
		return weapon.Damage
	end
	return weapon.Damage * (1 - 0.75 * math.clamp((distance - weapon.Near) / (weapon.Range - weapon.Near), 0, 1))
end

return Weapons
