--!strict
-- Who has which of the walled lots south of Slackwater (Tools.SlackForts). A compound is one player's
-- (HideoutService), a stronghold a syndicate's (OutfitService); both are given a lot of their own in each
-- server for as long as they're in it. With every lot taken, whoever's left shares the gatehouse up the
-- road, and moves in when one comes free. Only the bookkeeping: CompoundService does the gates and signs.

local Compounds = {}

export type Kind = "compound" | "stronghold"
export type Owner = {
	-- "p" and a user id, or a syndicate's id
	id: string,
	kind: Kind,
	name: string,
	-- the syndicate's color
	color: Color3?,
	vault: boolean,
	lookout: boolean,
	-- the police are nearly there, so the gate's open
	raided: boolean,
	-- whoever it opens for
	players: { Player },
}

-- lot number -> who has it; 0 stands for the gatehouse
local held: { [number]: string } = {}
local lotOf: { [string]: number } = {}
local sources: { () -> { Owner } } = {}
local count = 0

-- How many lots there are.
function Compounds.setCount(n: number)
	count = n
end

-- `list` says who should have one, each time they're gone over.
function Compounds.addSource(list: () -> { Owner })
	table.insert(sources, list)
end

-- The lot `id` has, 0 being the gatehouse. Whoever has none gets the first that's free.
function Compounds.claim(id: string): number
	local mine = lotOf[id]
	if mine and mine > 0 then
		return mine
	end
	for i = 1, count do
		if not held[i] then
			held[i], lotOf[id] = id, i
			return i
		end
	end
	lotOf[id] = 0
	return 0
end

function Compounds.release(id: string)
	local mine = lotOf[id]
	if mine then
		lotOf[id] = nil
		if mine > 0 then
			held[mine] = nil
		end
	end
end

-- Goes over everyone: lots nobody's here for come free, and those at the gatehouse move in. Returns who
-- has each lot, and whoever has just got one after waiting.
function Compounds.settle(): ({ [number]: Owner }, { Owner })
	local owners: { Owner } = {}
	local here = {}
	for _, list in sources do
		for _, owner in list() do
			if not here[owner.id] then
				here[owner.id] = true
				table.insert(owners, owner)
			end
		end
	end
	for id in table.clone(lotOf) do
		if not here[id] then
			Compounds.release(id)
		end
	end
	local lots, moved = {}, {}
	for _, owner in owners do
		local waited = lotOf[owner.id] == 0
		local lot = Compounds.claim(owner.id)
		if lot > 0 then
			lots[lot] = owner
			if waited then
				table.insert(moved, owner)
			end
		end
	end
	return lots, moved
end

-- The door part's name, for a lot.
function Compounds.doorName(kind: Kind, lot: number): string
	return if lot == 0 then `{kind}Shared` else `{kind}{lot}`
end

return Compounds
