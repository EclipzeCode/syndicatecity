--!strict
-- What each rank opens up: every item, place and job with a Rank in Config (and the modules beside it),
-- gathered in one place for the phone's Ranks app and for the shops, so both always say what the server
-- goes by. Pure (no state). Whatever a player owned or had started before it was locked stays theirs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Casino = require(Shared.Casino)
local Config = require(Shared.Config)
local Goals = require(Shared.Goals)
local Looks = require(Shared.Looks)
local Rail = require(Shared.Rail)
local Routes = require(Shared.Routes)
local Tales = require(Shared.Tales)
local Weapons = require(Shared.Weapons)

local RANKS = Config.Progression.Ranks
local FIRST = RANKS[1].Id

local Unlocks = {}

export type Line = { title: string, text: string }

function Unlocks.allows(rankId: unknown, need: string?): boolean
	return need == nil or Goals.index(rankId) >= Goals.index(need)
end

function Unlocks.name(rankId: unknown): string
	return RANKS[Goals.index(rankId)].Name
end

function Unlocks.color(rankId: unknown): Color3
	return RANKS[Goals.index(rankId)].Color
end

-- Why someone of this rank can't have it yet, or nil if they can.
function Unlocks.why(rankId: unknown, need: string?): string?
	return if Unlocks.allows(rankId, need) then nil else `That takes a {Unlocks.name(need)}. You're a {Unlocks.name(rankId)}.`
end

-- Where they stand on the way to it: "You're a Runner · 240 Street Rep to go" (`brief`, for the
-- phone: only what's to go).
function Unlocks.gap(rankId: unknown, streetRep: unknown, need: string, brief: boolean?): string
	local short = RANKS[Goals.index(need)].StreetRep - (if typeof(streetRep) == "number" then streetRep else 0)
	if brief and short > 0 then
		return `{short} Street Rep to go`
	end
	return `You're a {Unlocks.name(rankId)}{if short > 0 then ` · {short} Street Rep to go` else ""}`
end

-- What each thing needs (nil: nothing).
function Unlocks.car(vehicleType: string): string?
	for _, car: any in Config.Dealership.Cars do
		if car.Type == vehicleType then
			return car.Rank
		end
	end
	return (Config.Vehicles.Types :: any)[vehicleType] and (Config.Vehicles.Types :: any)[vehicleType].Rank
end

function Unlocks.part(id: string): string?
	local part = (Config.Dealership.Parts :: any)[id]
	return part and part.Rank
end

function Unlocks.tale(id: string): string?
	local first = Tales.mission(id, 1)
	return first and first.rank
end

-- How many guns a rank carries at once, and the next one up that carries more (nil: that's the most).
function Unlocks.guns(rankId: unknown): number
	return (Config.GunShop.Carry :: any)[RANKS[Goals.index(rankId)].Id]
end
function Unlocks.moreGuns(rankId: unknown): (string?, number?)
	local now = Unlocks.guns(rankId)
	for i = Goals.index(rankId) + 1, #RANKS do
		local n = Unlocks.guns(RANKS[i].Id)
		if n > now then
			return RANKS[i].Name, n
		end
	end
	return nil, nil
end

-- "a", "a and b", "a, b and c"
local function joined(names: { string }): string
	return if #names < 2 then names[1] or "" else `{table.concat(names, ", ", 1, #names - 1)} and {names[#names]}`
end

local function plural(n: number): string
	return `{n} {if n == 1 then "gun" else "guns"}`
end

local LEADS = { saltline = "Marina's", marlow = "Nadia's", ridgeback = "Boone's" } :: { [string]: string }

-- What reaching the rank opens, a line for each kind of thing.
function Unlocks.list(rankId: string): { Line }
	local lines: { Line } = {}
	local function add(title: string, names: { string })
		if #names > 0 then
			table.insert(lines, { title = title, text = joined(names) })
		end
	end
	-- (things nobody needs a rank for go with the first one)
	local function is(need: string?): boolean
		return (need or FIRST) == rankId
	end
	add("Jobs", { Goals.unlocks(rankId) })

	local names: { string } = {}
	for _, car: any in Config.Dealership.Cars do
		if is(car.Rank) then
			table.insert(names, car.Type)
		end
	end
	for _, craft in { "Boat", "Plane" } do
		if is((Config.Vehicles.Types :: any)[craft].Rank) then
			table.insert(names, craft)
		end
	end
	add("Vehicles", names)

	local guns, gear = {}, {}
	for _, weapon in Weapons.List do
		local item = (Config.Market.Items :: any)[weapon.Item or ""]
		if weapon.Kind == "gun" and is(item and item.Rank) then
			table.insert(guns, weapon.Name)
		elseif weapon.Kind ~= "gun" and is(item and item.Rank) then
			table.insert(gear, weapon.Name)
		end
	end
	add("Guns", guns)
	local at = Goals.index(rankId)
	if at == 1 or Unlocks.guns(rankId) > Unlocks.guns(RANKS[at - 1].Id) then
		add("Carry", { `{plural(Unlocks.guns(rankId))} at a time` })
	end
	for _, extra in { { "vest", "Vest" }, { "spikes", "Spikes" }, { "emp", "EMP" } } do
		if is((Config.Market.Items :: any)[extra[1]].Rank) then
			table.insert(gear, extra[2])
		end
	end
	add("Gear", gear)

	names = {}
	for _, tale in Tales.List do
		-- (nobody's told about the hidden ones, or whose the last one is)
		if not tale.legend and is(Unlocks.tale(tale.id)) then
			table.insert(names, if LEADS[tale.id] then `{LEADS[tale.id]} tale` else "One last tale, once the others are done")
		end
	end
	add("Tales", names)

	names = {}
	for _, id in Config.Hideouts.Order do
		local kind = (Config.Hideouts.Kinds :: any)[id]
		if is(kind.Rank) then
			table.insert(names, kind.Name)
		end
	end
	for _, id in Config.Fronts.Order do
		local kind = (Config.Fronts.Kinds :: any)[id]
		if is(kind.Rank) then
			table.insert(names, kind.Name)
		end
	end
	if is((Config.Outfits.HQ.stronghold :: any).Rank) then
		table.insert(names, "Syndicate stronghold")
	end
	add("Property", names)

	names = {}
	if is(Config.Outfits.Rank) then
		table.insert(names, "Founding a syndicate")
	end
	if is(Config.Heist.Rank) then
		table.insert(names, "Heists")
	end
	if is(Rail.Rank) then
		table.insert(names, "Freight train")
	end
	if is(Config.RivalYards.Rank) then
		table.insert(names, "Rival yards")
	end
	if is(Casino.Rank) then
		table.insert(names, "Casino vault")
	end
	add("Big jobs", names)

	names = {}
	for _, route in Routes.List do
		if is(route.rank) then
			table.insert(names, route.name)
		end
	end
	add("Routes", names)

	names = {}
	for _, slot in Config.Dealership.Slots do
		for _, id in slot.Parts do
			local need = Unlocks.part(id)
			if need and is(need) then
				table.insert(names, (Config.Dealership.Parts :: any)[id].Name)
			end
		end
	end
	for _, look in Looks.List do
		if look.rank and is(look.rank) then
			table.insert(names, `{look.name} wrap`)
		end
	end
	add("Garage", names)

	local bonus = (Config.Progression.PayBonus :: any)[rankId]
	if bonus > 0 then
		add("Pay", { `{math.floor(bonus * 100 + 0.5)}% more on every contract` })
	end
	return lines
end

-- What to tell someone who just reached it: its best few, and where the rest is.
function Unlocks.news(rankId: string): string
	local best = {}
	for _, line in Unlocks.list(rankId) do
		if line.title == "Vehicles" or line.title == "Guns" then
			table.insert(best, line.text)
		end
	end
	return `Now open to you: {table.concat(best, ", ")} and more. It's all in the Ranks app.`
end

return Unlocks
