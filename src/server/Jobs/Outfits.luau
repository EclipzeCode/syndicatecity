--!strict
-- Player syndicates, pure: what one is, and every rule about changing it, so ServerTests can check
-- them directly. Numbers live in Config.Outfits. In code a player syndicate is an "outfit", since
-- "syndicate" already means the game's own (Jobs/Syndicates).
--
-- An outfit is one table, saved whole. Every function here that changes one takes it, who's asking
-- (a user id as text) and the time, changes it in place and returns whether it was allowed, why
-- not, and sometimes a result. OutfitService runs them inside one data store update, so two
-- servers can't disagree: nothing here may wait, or touch anything but the table.
--
-- Members are kept as user ids and never by name; "<@123>" in the log stands for member 123's name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Outfits
local HIRES = CFG.Hires
local NOTORIETY = CFG.Notoriety
local LINKS = CFG.Links
local DAY = 24 * 3600

export type Member = {
	-- "boss", "under", "member", "prospect" or a custom role's id
	role: string,
	joined: number,
	seen: number,
	loads: number,
	-- withdrawals in the last day
	taken: { { at: number, amount: number } },
}
-- `by`: who typed the name
export type Role = { name: string, perms: { [string]: boolean }, limit: number, by: string? }
export type Load = {
	id: string,
	state: "open" | "taken" | "hired" | "done" | "lost",
	-- the run itself (JobService's contract, less what can't be saved), and what it brings in
	contract: any,
	value: number,
	by: string?,
	at: number?,
	-- fixed when it's taken, so changing the terms can't change a job someone's on
	pay: number?,
	outside: boolean?,
	stiff: boolean?,
}
export type Op = {
	id: string,
	org: string,
	kind: string,
	loads: { Load },
	-- who may take a load, the share of its value each member who's on is paid, and whether outsiders get cheated
	public: boolean,
	share: number,
	stiff: boolean,
}
export type Hire = {
	id: string,
	name: string,
	skill: number,
	wage: number,
	loyalty: number,
	greed: number,
	nerve: number,
	jobs: number,
	-- a background check has been done
	checked: boolean?,
}
export type Pending = { id: string, kind: "withdraw" | "kick" | "sellHq", by: string, at: number, amount: number?, target: string? }
export type Leak = { by: string, at: number, kind: "police" | "route" | "skim", found: boolean }
export type Outfit = {
	id: string,
	name: string,
	-- who typed the name: it's filtered again as theirs
	namedBy: string,
	color: number,
	founded: number,
	-- (for alliances, one day)
	networkId: string,
	members: { [string]: Member },
	heirs: { string },
	votes: { [string]: string },
	roles: { [string]: Role },
	treasury: number,
	-- approved money waiting for its member to be around
	owed: { [string]: number },
	pending: { Pending },
	log: { { at: number, text: string } },
	op: Op?,
	hires: { Hire },
	hired: { [string]: boolean },
	notoriety: number,
	at: number,
	-- "a|b" (sorted) -> how closely the two can be tied together
	links: { [string]: number },
	-- evidence waiting for members named by someone who talked
	exposed: { [string]: number },
	leaks: { Leak },
	hq: string,
	vault: { [string]: number },
	raidAt: number,
	-- what's been added to the headquarters (Config.Outfits.HQ.Upgrades), and what the trophies count
	-- (older saves have neither until they're next settled)
	hqUp: { [string]: boolean },
	stats: { [string]: number },
	rating: { up: number, down: number },
	gone: boolean?,
}

local Outfits = {}

local LEADERS: { [string]: boolean } = { boss = true, under = true }
local ROLE_NAMES: { [string]: string } = { boss = "Boss", under = "Underboss", member = "Member", prospect = "On probation" }

---------------------------------------------------------------------------------------------------
-- Who's who
---------------------------------------------------------------------------------------------------

function Outfits.new(id: string, name: string, color: number, founder: string, now: number): Outfit
	return {
		id = id,
		name = name,
		namedBy = founder,
		color = color,
		founded = now,
		networkId = "",
		members = { [founder] = { role = "boss", joined = now, seen = now, loads = 0, taken = {} } },
		heirs = {},
		votes = {},
		roles = {},
		treasury = 0,
		owed = {},
		pending = {},
		log = { { at = now, text = `<@{founder}> founded the syndicate.` } },
		op = nil,
		hires = {},
		hired = {},
		notoriety = 0,
		at = now,
		links = {},
		exposed = {},
		leaks = {},
		hq = "",
		vault = {},
		raidAt = 0,
		hqUp = {},
		stats = {},
		rating = { up = 0, down = 0 },
	}
end

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. (string.gsub(text, "^,", ""))
end

function Outfits.note(outfit: Outfit, now: number, text: string)
	table.insert(outfit.log, 1, { at = now, text = text })
	while #outfit.log > CFG.LogSize do
		table.remove(outfit.log)
	end
end

function Outfits.count(outfit: Outfit): number
	local n = 0
	for _ in outfit.members do
		n += 1
	end
	return n
end

function Outfits.boss(outfit: Outfit): string?
	for uid, member in outfit.members do
		if member.role == "boss" then
			return uid
		end
	end
	return nil
end

function Outfits.isLeader(outfit: Outfit, uid: string): boolean
	local member = outfit.members[uid]
	return member ~= nil and LEADERS[member.role] == true
end

local function leaders(outfit: Outfit): number
	local n = 0
	for _, member in outfit.members do
		n += if LEADERS[member.role] then 1 else 0
	end
	return n
end

function Outfits.roleName(outfit: Outfit, role: string): string
	return ROLE_NAMES[role] or (outfit.roles[role] and outfit.roles[role].name) or "Member"
end

-- Whether a member may do something (Config.Outfits.Perms). Leaders may do all of it.
function Outfits.can(outfit: Outfit, uid: string, perm: string): boolean
	local member = outfit.members[uid]
	if not member then
		return false
	end
	local role = outfit.roles[member.role]
	return LEADERS[member.role] == true or (role ~= nil and role.perms[perm] == true)
end

-- What a member may take out of the treasury in a day without asking (leaders: up to the point
-- where a second one has to agree).
function Outfits.limit(outfit: Outfit, uid: string): number
	local member = outfit.members[uid]
	if not member then
		return 0
	elseif LEADERS[member.role] then
		return CFG.TwoKeyAt
	end
	local role = outfit.roles[member.role]
	return if role then math.min(role.limit, CFG.TwoKeyAt) else 0
end

function Outfits.takenToday(member: Member, now: number): number
	local total = 0
	for _, entry in member.taken do
		if now - entry.at < DAY then
			total += entry.amount
		end
	end
	return total
end

local function active(member: Member, now: number): boolean
	return now - member.seen < CFG.InactiveDays * DAY
end

---------------------------------------------------------------------------------------------------
-- What the police know
---------------------------------------------------------------------------------------------------

function Outfits.tier(outfit: Outfit): (any, number)
	local found, at = NOTORIETY.Tiers[1], 1
	for i, tier in NOTORIETY.Tiers do
		if outfit.notoriety >= tier.Min then
			found, at = tier, i
		end
	end
	return found, at
end

local function noticed(outfit: Outfit, amount: number)
	outfit.notoriety = math.clamp(outfit.notoriety + amount, 0, NOTORIETY.Max)
end

-- The share of what a load brings in that goes on running costs.
function Outfits.upkeep(members: number, tier: any): number
	local U = CFG.Upkeep
	return math.min(U.Max, U.Base + U.PerMember * math.max(0, members - 1) ^ U.Power + tier.Upkeep)
end

local function linkKey(a: string, b: string): string
	return if a < b then `{a}|{b}` else `{b}|{a}`
end

function Outfits.link(outfit: Outfit, a: string, b: string, amount: number)
	if a == b or not outfit.members[a] or not outfit.members[b] then
		return
	end
	local key = linkKey(a, b)
	outfit.links[key] = math.min(LINKS.Max, (outfit.links[key] or 0) + amount)
end

-- Everyone a member could give up: user id -> how closely they're tied.
function Outfits.linksOf(outfit: Outfit, uid: string): { [string]: number }
	local out = {}
	for key, strength in outfit.links do
		local a, b = string.match(key, "^(.-)|(.+)$")
		if a == uid or b == uid then
			out[(if a == uid then b else a) :: string] = strength
		end
	end
	return out
end

local function forget(outfit: Outfit, uid: string)
	for other in Outfits.linksOf(outfit, uid) do
		outfit.links[linkKey(uid, other)] = nil
	end
	outfit.exposed[uid] = nil
	outfit.owed[uid] = nil
	outfit.votes[uid] = nil
	for voter, choice in table.clone(outfit.votes) do
		if choice == uid then
			outfit.votes[voter] = nil
		end
	end
	local at = table.find(outfit.heirs, uid)
	if at then
		table.remove(outfit.heirs, at)
	end
end

local function leak(outfit: Outfit, uid: string, kind: "police" | "route" | "skim", now: number, found: boolean?)
	table.insert(outfit.leaks, 1, { by = uid, at = now, kind = kind, found = found == true })
	while #outfit.leaks > CFG.Investigate.Keep do
		table.remove(outfit.leaks)
	end
end

---------------------------------------------------------------------------------------------------
-- Money
---------------------------------------------------------------------------------------------------

function Outfits.put(outfit: Outfit, uid: string, amount: number, now: number): (boolean, string?)
	if not outfit.members[uid] then
		return false, "You're not in this syndicate"
	end
	outfit.treasury += amount
	Outfits.note(outfit, now, `<@{uid}> put in {money(amount)}.`)
	return true, nil
end

-- Taking money out: straight away within the member's limit, otherwise (leaders only) it waits for
-- a second one. The third result is what to hand over now.
function Outfits.withdraw(outfit: Outfit, uid: string, amount: number, now: number, id: string): (boolean, string?, number?)
	local member = outfit.members[uid]
	if not member then
		return false, "You're not in this syndicate"
	elseif amount <= 0 or outfit.treasury < amount then
		return false, "There isn't that much in there"
	end
	local limit = Outfits.limit(outfit, uid)
	if limit <= 0 then
		return false, "Your role doesn't handle the money"
	end
	local last = member.taken[#member.taken]
	if last and now - last.at < CFG.WithdrawCooldown then
		return false, "You just took some. Give it a few minutes."
	end
	local alone = Outfits.count(outfit) == 1
	if not alone and Outfits.takenToday(member, now) + amount > limit then
		if not LEADERS[member.role] then
			return false, `Your role can take {money(limit)} a day`
		end
		for _, request in outfit.pending do
			if request.kind == "withdraw" and request.by == uid then
				return false, "You already have one waiting"
			end
		end
		table.insert(outfit.pending, { id = id, kind = "withdraw", by = uid, at = now, amount = amount })
		Outfits.note(outfit, now, `<@{uid}> asked to take out {money(amount)}.`)
		return true, "It needs a second leader", nil
	end
	outfit.treasury -= amount
	table.insert(member.taken, { at = now, amount = amount })
	while #member.taken > 24 do
		table.remove(member.taken, 1)
	end
	Outfits.note(outfit, now, `<@{uid}> took out {money(amount)}.`)
	return true, nil, amount
end

-- Pays `target`'s bail out of the treasury on `uid`'s word. It comes out of what they may take in a
-- day; anyone can spend `allowance` this way, whatever their role.
function Outfits.bail(outfit: Outfit, uid: string, target: string, amount: number, allowance: number, now: number): (boolean, string?)
	local member = outfit.members[uid]
	if not member or not outfit.members[target] then
		return false, "They're not in your syndicate"
	elseif amount <= 0 or outfit.treasury < amount then
		return false, "The treasury doesn't have that much"
	elseif Outfits.takenToday(member, now) + amount > math.max(allowance, Outfits.limit(outfit, uid)) then
		return false, "That's more than you can spend in a day"
	end
	outfit.treasury -= amount
	table.insert(member.taken, { at = now, amount = amount })
	while #member.taken > 24 do
		table.remove(member.taken, 1)
	end
	Outfits.note(outfit, now, `<@{uid}> bailed out <@{target}> for {money(amount)}.`)
	return true, nil
end

-- Hands over what a member is owed (an approved withdrawal). Returns how much.
function Outfits.collect(outfit: Outfit, uid: string): number
	local owed = outfit.owed[uid] or 0
	outfit.owed[uid] = nil
	return if outfit.members[uid] then owed else 0
end

local function pay(outfit: Outfit, amount: number): boolean
	if outfit.treasury < amount then
		return false
	end
	outfit.treasury -= amount
	return true
end

---------------------------------------------------------------------------------------------------
-- Things that need two leaders
---------------------------------------------------------------------------------------------------

local function drop(outfit: Outfit, uid: string)
	outfit.members[uid] = nil
	forget(outfit, uid)
	for i = #outfit.pending, 1, -1 do
		if outfit.pending[i].by == uid or outfit.pending[i].target == uid then
			table.remove(outfit.pending, i)
		end
	end
	-- (a load they were on goes back up)
	if outfit.op then
		for _, load in outfit.op.loads do
			if load.state == "taken" and load.by == uid then
				load.state, load.by, load.at = "open", nil, nil
			end
		end
	end
end

local function carryOut(outfit: Outfit, request: Pending, now: number, second: string?): (boolean, string?)
	if request.kind == "withdraw" then
		local amount = request.amount or 0
		local member = outfit.members[request.by]
		if not member or not pay(outfit, amount) then
			return false, "There isn't that much in there any more"
		end
		table.insert(member.taken, { at = now, amount = amount })
		outfit.owed[request.by] = (outfit.owed[request.by] or 0) + amount
		Outfits.note(outfit, now, `<@{request.by}> took out {money(amount)}{if second then `. <@{second}> agreed` else ""}.`)
		if second then
			Outfits.link(outfit, request.by, second, LINKS.Money)
		end
	elseif request.kind == "kick" then
		local target = request.target or ""
		if not outfit.members[target] or outfit.members[target].role == "boss" then
			return false, "They're out of reach"
		end
		drop(outfit, target)
		Outfits.note(outfit, now, `<@{target}> was thrown out.`)
	elseif request.kind == "sellHq" then
		local place = (CFG.HQ :: any)[outfit.hq]
		if not place then
			return false, "There's nothing to sell"
		end
		local back = Outfits.hqWorth(outfit)
		outfit.treasury += back
		outfit.hq, outfit.raidAt, outfit.hqUp = "", 0, {}
		Outfits.note(outfit, now, `The headquarters was sold for {money(back)}.`)
	end
	return true, nil
end

-- Asks for something that takes two leaders: throwing a member out, or selling the headquarters.
-- On their own in the syndicate, a boss needs nobody's word.
function Outfits.ask(outfit: Outfit, uid: string, kind: "kick" | "sellHq", target: string?, now: number, id: string): (boolean, string?)
	if not Outfits.isLeader(outfit, uid) then
		return false, "That's for the leaders"
	end
	if kind == "kick" then
		local member = outfit.members[target or ""]
		if not member or target == uid then
			return false, "Pick someone else"
		elseif member.role == "boss" then
			return false, "Nobody throws out the boss"
		end
		-- (someone still on probation can be let go by one leader)
		if member.role == "prospect" then
			return carryOut(outfit, { id = id, kind = "kick", by = uid, at = now, target = target }, now)
		end
	elseif outfit.hq == "" then
		return false, "There's nothing to sell"
	elseif next(outfit.vault) then
		return false, "Empty the vault first"
	end
	local request: Pending = { id = id, kind = kind, by = uid, at = now, target = target }
	if Outfits.count(outfit) == 1 then
		return carryOut(outfit, request, now)
	end
	for _, other in outfit.pending do
		if other.kind == kind and other.target == target then
			return false, "Already waiting for a second leader"
		end
	end
	table.insert(outfit.pending, request)
	Outfits.note(outfit, now, if kind == "kick" then `<@{uid}> wants <@{target or ""}> out.` else `<@{uid}> wants to sell the headquarters.`)
	return true, nil
end

-- A second leader agrees to a request, or any leader (or whoever asked) calls it off.
function Outfits.answer(outfit: Outfit, uid: string, id: string, agree: boolean, now: number): (boolean, string?)
	for i, request in outfit.pending do
		if request.id == id then
			if not Outfits.isLeader(outfit, uid) then
				return false, "That's for the leaders"
			elseif not agree then
				table.remove(outfit.pending, i)
				Outfits.note(outfit, now, `<@{uid}> called off a request.`)
				return true, nil
			elseif request.by == uid then
				return false, "It has to be someone else"
			elseif request.target == uid then
				return false, "Not that one"
			end
			table.remove(outfit.pending, i)
			return carryOut(outfit, request, now, uid)
		end
	end
	return false, "That's been dealt with"
end

---------------------------------------------------------------------------------------------------
-- Members and roles
---------------------------------------------------------------------------------------------------

-- `formal`: a leader's offer, which skips probation.
function Outfits.mayInvite(outfit: Outfit, uid: string, formal: boolean): (boolean, string?)
	if formal and not Outfits.isLeader(outfit, uid) then
		return false, "Formal offers are for the leaders to make"
	elseif not Outfits.can(outfit, uid, "invite") then
		return false, "Your role can't invite people"
	elseif Outfits.count(outfit) >= CFG.MaxMembers then
		return false, "The syndicate is full"
	end
	return true, nil
end

function Outfits.join(outfit: Outfit, uid: string, by: string, formal: boolean, now: number): (boolean, string?)
	if outfit.members[uid] then
		return false, "You're already in"
	end
	local ok, why = Outfits.mayInvite(outfit, by, formal)
	if not ok then
		return false, if why == "The syndicate is full" then why else "That offer's gone"
	end
	outfit.members[uid] = { role = if formal then "member" else "prospect", joined = now, seen = now, loads = 0, taken = {} }
	Outfits.note(outfit, now, `<@{uid}> joined. <@{by}> brought them in.`)
	return true, nil
end

function Outfits.leave(outfit: Outfit, uid: string, now: number): (boolean, string?)
	local member = outfit.members[uid]
	if not member then
		return true, nil
	elseif member.role == "boss" then
		return false, "Hand it to someone else first, or dissolve it"
	end
	drop(outfit, uid)
	Outfits.note(outfit, now, `<@{uid}> left.`)
	return true, nil
end

function Outfits.setRole(outfit: Outfit, uid: string, target: string, role: string, now: number): (boolean, string?)
	local me, them = outfit.members[uid], outfit.members[target]
	if not me or not them or not LEADERS[me.role] then
		return false, "That's for the leaders"
	elseif target == uid or them.role == "boss" then
		return false, "Pick someone else"
	elseif role ~= "under" and role ~= "member" and not outfit.roles[role] then
		return false, "There's no such role"
	elseif (LEADERS[them.role] or role == "under") and me.role ~= "boss" then
		return false, "Only the boss picks the leaders"
	end
	them.role = role
	Outfits.note(outfit, now, `<@{target}> is {if role == "under" then "an underboss" elseif role == "member" then "a full member" else `now {Outfits.roleName(outfit, role)}`}.`)
	return true, nil
end

function Outfits.transfer(outfit: Outfit, uid: string, target: string, now: number): (boolean, string?)
	local me, them = outfit.members[uid], outfit.members[target]
	if not me or me.role ~= "boss" then
		return false, "Only the boss can do that"
	elseif not them or target == uid then
		return false, "Pick someone else"
	end
	me.role, them.role = "under", "boss"
	local at = table.find(outfit.heirs, target)
	if at then
		table.remove(outfit.heirs, at)
	end
	Outfits.note(outfit, now, `<@{uid}> stepped down. <@{target}> is the boss now.`)
	return true, nil
end

-- Puts a member at the end of the heir list, or takes them off it.
function Outfits.heir(outfit: Outfit, uid: string, target: string): (boolean, string?)
	local me = outfit.members[uid]
	if not me or me.role ~= "boss" then
		return false, "Only the boss can do that"
	elseif target == uid or not outfit.members[target] then
		return false, "Pick someone else"
	end
	local at = table.find(outfit.heirs, target)
	if at then
		table.remove(outfit.heirs, at)
	else
		table.insert(outfit.heirs, target)
	end
	return true, nil
end

function Outfits.addRole(outfit: Outfit, uid: string, id: string, name: string): (boolean, string?)
	if not Outfits.isLeader(outfit, uid) then
		return false, "That's for the leaders"
	end
	local count = 0
	for _, role in outfit.roles do
		count += 1
		if string.lower(role.name) == string.lower(name) then
			return false, "There's one by that name"
		end
	end
	if count >= CFG.MaxRoles then
		return false, `{CFG.MaxRoles} roles is the most`
	end
	outfit.roles[id] = { name = name, perms = {}, limit = 0 }
	return true, nil
end

-- Switches one of a role's permissions, or moves its daily limit on to the next one ("limit").
function Outfits.editRole(outfit: Outfit, uid: string, id: string, what: string): (boolean, string?)
	local role = outfit.roles[id]
	if not Outfits.isLeader(outfit, uid) or not role then
		return false, "That's for the leaders"
	end
	if what == "limit" then
		local at = table.find(CFG.Limits, role.limit) or 0
		role.limit = CFG.Limits[at % #CFG.Limits + 1]
		return true, nil
	end
	for _, perm in CFG.Perms do
		if perm.Id == what then
			role.perms[what] = if role.perms[what] then nil else true
			return true, nil
		end
	end
	return false, "Bad request"
end

function Outfits.dropRole(outfit: Outfit, uid: string, id: string): (boolean, string?)
	if not Outfits.isLeader(outfit, uid) or not outfit.roles[id] then
		return false, "That's for the leaders"
	end
	outfit.roles[id] = nil
	for _, member in outfit.members do
		if member.role == id then
			member.role = "member"
		end
	end
	return true, nil
end

-- Ends the syndicate. Only its boss can, and not while the others have money in it. The third
-- result is what's left for the boss.
function Outfits.dissolve(outfit: Outfit, uid: string): (boolean, string?, number?)
	local me = outfit.members[uid]
	if not me or me.role ~= "boss" then
		return false, "Only the boss can do that"
	elseif Outfits.count(outfit) > 1 and outfit.treasury >= 1000 then
		return false, "Pay everyone out first: the treasury isn't empty"
	elseif next(outfit.owed) and Outfits.count(outfit) > 1 then
		return false, "Someone's still owed money"
	end
	outfit.gone = true
	local left = outfit.treasury + (outfit.owed[uid] or 0)
	outfit.treasury = 0
	return true, nil, left
end

-- With no active leaders and no heirs, the members choose: more than half of those still around.
function Outfits.needsVote(outfit: Outfit, now: number): boolean
	for _, member in outfit.members do
		if LEADERS[member.role] and active(member, now) then
			return false
		end
	end
	return true
end

function Outfits.vote(outfit: Outfit, uid: string, target: string, now: number): (boolean, string?)
	if not outfit.members[uid] or not outfit.members[target] then
		return false, "Pick someone in the syndicate"
	elseif not Outfits.needsVote(outfit, now) then
		return false, "There's a boss already"
	end
	outfit.votes[uid] = target
	return true, nil
end

local function crown(outfit: Outfit, uid: string, now: number, why: string)
	local old = Outfits.boss(outfit)
	if old then
		outfit.members[old].role = "under"
	end
	outfit.members[uid].role = "boss"
	local at = table.find(outfit.heirs, uid)
	if at then
		table.remove(outfit.heirs, at)
	end
	outfit.votes = {}
	Outfits.note(outfit, now, `<@{uid}> is the boss now. {why}`)
end

local function succession(outfit: Outfit, now: number)
	local boss = Outfits.boss(outfit)
	if boss and active(outfit.members[boss], now) then
		return
	end
	for _, uid in outfit.heirs do
		if outfit.members[uid] and active(outfit.members[uid], now) then
			crown(outfit, uid, now, "They were next in line.")
			return
		end
	end
	local best: string?, since = nil, math.huge
	for uid, member in outfit.members do
		if member.role == "under" and active(member, now) and (member.joined < since or (member.joined == since and best and uid < best)) then
			best, since = uid, member.joined
		end
	end
	if best then
		crown(outfit, best, now, "They've served the longest.")
		return
	end
	local voters, tally = 0, {} :: { [string]: number }
	for uid, member in outfit.members do
		if active(member, now) then
			voters += 1
			local choice = outfit.votes[uid]
			if choice and outfit.members[choice] then
				tally[choice] = (tally[choice] or 0) + 1
			end
		end
	end
	for uid, votes in tally do
		if votes * 2 > voters then
			crown(outfit, uid, now, "The members voted.")
			return
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Work
---------------------------------------------------------------------------------------------------

function Outfits.opKind(id: unknown): any
	for _, kind in CFG.Ops do
		if kind.Id == id then
			return kind
		end
	end
	return nil
end

-- Whether a member may sign the syndicate up for a big job of this kind.
function Outfits.mayStart(outfit: Outfit, uid: string, kindId: unknown): (boolean, string?)
	local kind = Outfits.opKind(kindId)
	if not kind then
		return false, "Bad request"
	elseif not Outfits.can(outfit, uid, "post") then
		return false, "Your role can't run jobs"
	elseif outfit.op then
		return false, "Finish the one you're on first"
	elseif Outfits.count(outfit) < kind.Members then
		return false, `They only deal with syndicates of {kind.Members} or more`
	end
	return true, nil
end

-- `loads`: each run (JobService's contract) and what it brings in.
function Outfits.start(outfit: Outfit, uid: string, kindId: string, id: string, org: string, loads: { { contract: any, value: number } }, now: number): (boolean, string?)
	local ok, why = Outfits.mayStart(outfit, uid, kindId)
	if not ok then
		return false, why
	end
	local op: Op = { id = id, org = org, kind = kindId, loads = {}, public = false, share = CFG.PayShares[2], stiff = false }
	for i, load in loads do
		table.insert(op.loads, { id = `{id}:{i}`, state = "open", contract = load.contract, value = load.value })
	end
	outfit.op = op
	Outfits.note(outfit, now, `<@{uid}> signed up for {#loads} loads for {org}.`)
	return true, nil
end

-- The terms the open loads go out on: "public", "stiff" (both switch over) or "share" (the next one).
function Outfits.terms(outfit: Outfit, uid: string, what: string): (boolean, string?)
	local op = outfit.op
	if not op then
		return false, "There's nothing on"
	elseif not Outfits.can(outfit, uid, "post") then
		return false, "Your role can't run jobs"
	end
	if what == "public" then
		op.public = not op.public
	elseif what == "stiff" then
		op.stiff = not op.stiff
	elseif what == "share" then
		op.share = CFG.PayShares[(table.find(CFG.PayShares, op.share) or 0) % #CFG.PayShares + 1]
	else
		return false, "Bad request"
	end
	return true, nil
end

function Outfits.payFor(op: Op, load: Load): number
	return math.round(load.value * op.share / 10) * 10
end

local function findLoad(outfit: Outfit, loadId: string): Load?
	for _, load in if outfit.op then outfit.op.loads else {} do
		if load.id == loadId then
			return load
		end
	end
	return nil
end
Outfits.findLoad = findLoad

-- A driver takes an open load. The third result is the load.
function Outfits.take(outfit: Outfit, uid: string, loadId: string, now: number): (boolean, string?, Load?)
	local op, load = outfit.op, findLoad(outfit, loadId)
	if not op or not load or load.state ~= "open" then
		return false, "Somebody else has that one"
	end
	local outside = outfit.members[uid] == nil
	if outside and not op.public then
		return false, "That one's for members"
	end
	load.state, load.by, load.at = "taken", uid, now
	load.pay, load.outside, load.stiff = Outfits.payFor(op, load), outside, outside and op.stiff
	return true, nil, load
end

-- Where a driver's load stands when they give it up before picking it up.
function Outfits.giveBack(outfit: Outfit, uid: string, loadId: string): (boolean, string?)
	local load = findLoad(outfit, loadId)
	if not load or load.state ~= "taken" or load.by ~= uid then
		return false, "That's not yours"
	end
	load.state, load.by, load.at, load.pay = "open", nil, nil, nil
	return true, nil
end

local function finishOp(outfit: Outfit, now: number)
	local op = outfit.op
	if not op then
		return
	end
	local done, value = 0, 0
	for _, load in op.loads do
		if load.state ~= "done" and load.state ~= "lost" then
			return
		end
		done += if load.state == "done" then 1 else 0
		value += load.value
	end
	outfit.op = nil
	if done == #op.loads then
		Outfits.tally(outfit, "sweeps", 1)
		local bonus = math.round(value * CFG.SweepBonus / 10) * 10
		outfit.treasury += bonus
		Outfits.note(outfit, now, `{op.org} got every load. They added {money(bonus)}.`)
	else
		Outfits.note(outfit, now, `The job for {op.org} is over: {done} of {#op.loads} loads made it.`)
	end
end

-- What a finished load leaves in the treasury, after one share of it and the running costs.
function Outfits.income(outfit: Outfit, value: number, cost: number): number
	local share = Outfits.upkeep(Outfits.count(outfit), (Outfits.tier(outfit)))
	return math.max(0, math.floor(value * (1 - share)) - cost)
end

-- A driver delivered their load. `riders`: members who rode along. `kept`: units they skimmed, and
-- whether they were caught at it. The third result is whether the headquarters has a raid coming.
function Outfits.delivered(outfit: Outfit, uid: string, loadId: string, riders: { string }, kept: number, caught: boolean, now: number, roll: number): (boolean, string?, boolean?)
	local load = findLoad(outfit, loadId)
	if not load or load.state ~= "taken" or load.by ~= uid then
		return false, "That load isn't on the books"
	end
	load.state = "done"
	local cost = math.floor((load.pay or 0) * (if load.stiff then CFG.StiffShare else 1))
	local income = Outfits.income(outfit, load.value, cost)
	outfit.treasury += income
	Outfits.tally(outfit, "loads", 1)
	Outfits.tally(outfit, "earned", income)
	local member = outfit.members[uid]
	if member then
		member.loads += 1
		if member.role == "prospect" and member.loads >= CFG.ProbationLoads then
			member.role = "member"
			Outfits.note(outfit, now, `<@{uid}> is off probation.`)
		end
		for i, rider in riders do
			Outfits.link(outfit, uid, rider, LINKS.Ride)
			for j = i + 1, #riders do
				Outfits.link(outfit, rider, riders[j], LINKS.Ride)
			end
		end
		if kept > 0 then
			leak(outfit, uid, "skim", now, caught)
		end
		noticed(outfit, NOTORIETY.MemberLoad)
	else
		noticed(outfit, NOTORIETY.OutsideLoad + (if load.stiff then NOTORIETY.Stiffed else 0))
	end
	Outfits.note(outfit, now, `{if member then `<@{uid}>` else "An outside driver"} delivered a load: {money(income)}{if caught then ". It came up light" else ""}.`)
	local raid = false
	if outfit.hq ~= "" and outfit.raidAt == 0 and next(outfit.vault) and roll < (Outfits.tier(outfit)).Raids then
		outfit.raidAt = now + Outfits.raidWarning(outfit)
		Outfits.note(outfit, now, "Word is the police are coming for the headquarters. Clear the vault.")
		raid = true
	end
	finishOp(outfit, now)
	return true, nil, raid
end

-- A load didn't make it: "lost", "busted" (its driver was arrested with it) or "sold" (they took a
-- rival's money for it: nobody's told who).
function Outfits.lost(outfit: Outfit, uid: string, loadId: string, how: "lost" | "busted" | "sold", now: number): (boolean, string?)
	local load = findLoad(outfit, loadId)
	if not load or load.state ~= "taken" or load.by ~= uid then
		return false, "That load isn't on the books"
	end
	load.state = "lost"
	if outfit.members[uid] then
		if how == "busted" then
			noticed(outfit, NOTORIETY.Arrest)
		elseif how == "sold" then
			leak(outfit, uid, "route", now)
		end
	end
	Outfits.note(outfit, now, if how == "busted" then "The police have one of the loads." elseif how == "sold" then "A rival got to one of the loads first." else "One of the loads didn't make it.")
	finishOp(outfit, now)
	return true, nil
end

-- Walks away from the big job. Loads already out are lost with it.
function Outfits.abandon(outfit: Outfit, uid: string, now: number): (boolean, string?)
	if not outfit.op then
		return false, "There's nothing on"
	elseif not Outfits.can(outfit, uid, "post") then
		return false, "Your role can't run jobs"
	end
	for _, load in outfit.op.loads do
		if load.state == "taken" or load.state == "hired" then
			return false, "Someone's still out on a load"
		end
	end
	Outfits.note(outfit, now, `<@{uid}> walked away from the job for {outfit.op.org}.`)
	outfit.op = nil
	return true, nil
end

-- An outside driver's word on how they were treated.
function Outfits.rate(outfit: Outfit, up: boolean): (boolean, string?)
	outfit.rating[if up then "up" else "down"] += 1
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- People for hire
---------------------------------------------------------------------------------------------------

-- Who's looking for work right now: the same faces for everyone until the hour's up.
function Outfits.candidates(outfit: Outfit, now: number): { Hire }
	local hour = now // HIRES.Refresh
	local seed = hour
	for i = 1, #outfit.id do
		seed = (seed * 31 + string.byte(outfit.id, i)) % 2147483647
	end
	local rng = Random.new(seed)
	local out = {}
	-- (nobody's got the same name as somebody else looking, or already working for them)
	local used: { [string]: boolean } = {}
	for id, hired in outfit.hired do
		if string.match(id, "^%d+") ~= tostring(hour) then
			used[hired.name] = true
		end
	end
	local function named(at: number): string
		for i = 0, #HIRES.Names - 1 do
			local name = HIRES.Names[(at + i - 1) % #HIRES.Names + 1]
			if not used[name] then
				used[name] = true
				return name
			end
		end
		return HIRES.Names[at]
	end
	for i = 1, HIRES.Candidates do
		local skill = rng:NextInteger(1, 5)
		local hire: Hire = {
			id = `{hour}:{i}`,
			name = named(rng:NextInteger(1, #HIRES.Names)),
			skill = skill,
			wage = math.round((HIRES.WageBase + HIRES.WagePerSkill * skill) * rng:NextNumber(0.85, 1.2) / 10) * 10,
			loyalty = rng:NextInteger(1, 4),
			greed = rng:NextInteger(1, 5),
			nerve = rng:NextInteger(1, 5),
			jobs = 0,
		}
		if not outfit.hired[hire.id] then
			table.insert(out, hire)
		end
	end
	return out
end

local function hireOf(outfit: Outfit, id: string): (Hire?, number?)
	for i, hire in outfit.hires do
		if hire.id == id then
			return hire, i
		end
	end
	return nil, nil
end

function Outfits.hire(outfit: Outfit, uid: string, id: string, now: number): (boolean, string?)
	if not Outfits.can(outfit, uid, "hire") then
		return false, "Your role can't hire people"
	elseif #outfit.hires >= HIRES.Max then
		return false, `{HIRES.Max} is as many as you can keep track of`
	end
	for _, hire in Outfits.candidates(outfit, now) do
		if hire.id == id then
			-- (only this hour's faces need remembering)
			for old in table.clone(outfit.hired) do
				if tonumber(string.match(old, "^(%d+)")) ~= now // HIRES.Refresh then
					outfit.hired[old] = nil
				end
			end
			outfit.hired[id] = true
			table.insert(outfit.hires, hire)
			Outfits.note(outfit, now, `<@{uid}> took on {hire.name}.`)
			return true, nil
		end
	end
	return false, "They found other work"
end

function Outfits.isBusy(outfit: Outfit, hireId: string): boolean
	for _, load in if outfit.op then outfit.op.loads else {} do
		if load.state == "hired" and load.by == hireId then
			return true
		end
	end
	return false
end

function Outfits.letGo(outfit: Outfit, uid: string, id: string): (boolean, string?)
	local _, at = hireOf(outfit, id)
	if not Outfits.can(outfit, uid, "hire") then
		return false, "Your role can't hire people"
	elseif not at or Outfits.isBusy(outfit, id) then
		return false, "They're out on a load"
	end
	table.remove(outfit.hires, at)
	return true, nil
end

function Outfits.check(outfit: Outfit, uid: string, id: string): (boolean, string?)
	local hire = hireOf(outfit, id)
	if not Outfits.can(outfit, uid, "hire") or not hire then
		return false, "Your role can't hire people"
	elseif hire.checked then
		return false, "You've already had them looked into"
	elseif not pay(outfit, HIRES.CheckPrice) then
		return false, "The treasury can't cover that"
	end
	hire.checked = true
	return true, nil
end

-- Sends someone for hire out on the next open load; their wage is paid up front.
function Outfits.send(outfit: Outfit, uid: string, id: string, now: number): (boolean, string?)
	local op, hire = outfit.op, hireOf(outfit, id)
	if not Outfits.can(outfit, uid, "hire") or not hire then
		return false, "Your role can't hire people"
	elseif not op then
		return false, "There's nothing to send them on"
	elseif Outfits.isBusy(outfit, id) then
		return false, "They're already out"
	end
	for _, load in op.loads do
		if load.state == "open" then
			if not pay(outfit, hire.wage) then
				return false, "The treasury can't cover their wage"
			end
			load.state, load.by, load.at = "hired", id, now
			return true, nil
		end
	end
	return false, "Every load is spoken for"
end

function Outfits.successChance(hire: Hire): number
	return math.min(0.97, HIRES.SuccessBase + HIRES.SuccessPerSkill * hire.skill)
end

local function resolveHires(outfit: Outfit, now: number, rng: Random)
	local op = outfit.op
	if not op then
		return
	end
	for _, load in op.loads do
		if load.state ~= "hired" or now - (load.at or now) < HIRES.RunSeconds then
			continue
		end
		local hire, at = hireOf(outfit, load.by or "")
		if not hire or not at then
			load.state = "lost"
		elseif rng:NextNumber() < Outfits.successChance(hire) then
			load.state = "done"
			local value = load.value
			local light = rng:NextNumber() < HIRES.SkimPerGreed * hire.greed * (1 - math.min(hire.loyalty, 5) / 8)
			if light then
				value = math.floor(value * (1 - HIRES.SkimShare))
			end
			-- (the wage went out with them)
			local income = Outfits.income(outfit, value, 0)
			outfit.treasury += income
			noticed(outfit, NOTORIETY.HiredLoad)
			hire.jobs += 1
			hire.loyalty = math.min(5, hire.loyalty + HIRES.LoyaltyPerJob)
			Outfits.note(outfit, now, `{hire.name} delivered a load: {money(income)}{if light then ". It came up light" else ""}.`)
		else
			load.state = "lost"
			table.remove(outfit.hires, at)
			local talks = rng:NextNumber() < HIRES.TalkBase - 0.12 * hire.nerve - 0.05 * hire.loyalty
			if talks then
				noticed(outfit, NOTORIETY.HireTalks)
			end
			Outfits.note(outfit, now, `{hire.name} was arrested with a load. {if talks then "They talked." else "They kept quiet."}`)
		end
	end
	finishOp(outfit, now)
end

---------------------------------------------------------------------------------------------------
-- Talking, and finding out who did
---------------------------------------------------------------------------------------------------

-- A member talked to the police: everyone they can be tied to has it on file, and the syndicate is
-- better known. Nobody's told who it was. The third result is what the police pay for it.
function Outfits.confessed(outfit: Outfit, uid: string, now: number): (boolean, string?, number?)
	if not outfit.members[uid] then
		return false, "Not a member"
	end
	local reward = (Outfits.tier(outfit)).Reward
	for other, strength in Outfits.linksOf(outfit, uid) do
		outfit.exposed[other] = (outfit.exposed[other] or 0) + strength * LINKS.Evidence
		-- (they've got what there was to get)
		outfit.links[linkKey(uid, other)] = nil
	end
	noticed(outfit, NOTORIETY.Confession)
	leak(outfit, uid, "police", now)
	Outfits.note(outfit, now, "The police know more than they should. Somebody's been talking.")
	return true, nil, reward
end

function Outfits.takeExposure(outfit: Outfit, uid: string): number
	local amount = outfit.exposed[uid] or 0
	outfit.exposed[uid] = nil
	return amount
end

-- Pays to look into who's been talking, skimming or selling routes. The third result is the member
-- it points to, if it does.
function Outfits.investigate(outfit: Outfit, uid: string, now: number, roll: number): (boolean, string?, string?)
	if not Outfits.isLeader(outfit, uid) then
		return false, "That's for the leaders"
	elseif not pay(outfit, CFG.Investigate.Price) then
		return false, "The treasury can't cover that"
	end
	Outfits.note(outfit, now, `<@{uid}> had someone ask around.`)
	for _, found in outfit.leaks do
		if not found.found and outfit.members[found.by] and now - found.at < CFG.Investigate.Days * DAY and found.by ~= uid then
			if roll < CFG.Investigate.Chance then
				found.found = true
				return true, nil, found.by
			end
			return true, "Somebody's hiding something, but nobody will say who", nil
		end
	end
	return true, "Everyone's story checks out", nil
end

---------------------------------------------------------------------------------------------------
-- The headquarters
---------------------------------------------------------------------------------------------------

function Outfits.buyHq(outfit: Outfit, uid: string, kind: string, now: number): (boolean, string?)
	local place = (CFG.HQ :: any)[kind]
	if not Outfits.isLeader(outfit, uid) then
		return false, "That's for the leaders"
	elseif typeof(place) ~= "table" then
		return false, "Bad request"
	elseif outfit.hq ~= "" then
		return false, "Sell the one you have first"
	elseif not pay(outfit, place.Price) then
		return false, "The treasury can't cover that"
	end
	outfit.hq = kind
	Outfits.note(outfit, now, `<@{uid}> bought a headquarters.`)
	return true, nil
end

function Outfits.hqUpgrade(id: unknown): any
	for _, upgrade in CFG.HQ.Upgrades do
		if upgrade.Id == id then
			return upgrade
		end
	end
	return nil
end

-- Adds something to the headquarters, out of the treasury.
function Outfits.upgradeHq(outfit: Outfit, uid: string, id: string, now: number): (boolean, string?)
	local upgrade = Outfits.hqUpgrade(id)
	if not Outfits.isLeader(outfit, uid) then
		return false, "That's for the leaders"
	elseif not upgrade or outfit.hq == "" then
		return false, "Bad request"
	elseif outfit.hqUp[id] then
		return false, "You have that"
	elseif not pay(outfit, upgrade.Price) then
		return false, "The treasury can't cover that"
	end
	outfit.hqUp[id] = true
	Outfits.note(outfit, now, `<@{uid}> added to the headquarters: {string.lower(upgrade.Name)}.`)
	return true, nil
end

-- What selling it brings in.
function Outfits.hqWorth(outfit: Outfit): number
	local place = (CFG.HQ :: any)[outfit.hq]
	local paid = if place then place.Price else 0
	for id in outfit.hqUp do
		local upgrade = Outfits.hqUpgrade(id)
		paid += if upgrade then upgrade.Price else 0
	end
	return math.floor(paid * CFG.HQ.SellShare)
end

function Outfits.raidWarning(outfit: Outfit): number
	return CFG.HQ.RaidWarning * (if outfit.hqUp.lookout then 2 else 1)
end

-- How many goods the vault holds.
function Outfits.slots(outfit: Outfit): number
	local place = (CFG.HQ :: any)[outfit.hq]
	return if place then math.floor(place.Slots * (if outfit.hqUp.vault then CFG.HQ.VaultRoom else 1)) else 0
end

-- Counts something toward the trophies.
function Outfits.tally(outfit: Outfit, stat: string, amount: number)
	outfit.stats[stat] = (outfit.stats[stat] or 0) + math.max(0, amount)
end

export type Trophy = { id: string, name: string, have: number, goal: number, tier: number, money: boolean }

-- The trophies: how far along each is, and its cup (0 for none yet, 1 bronze, 2 silver, 3 gold).
function Outfits.trophies(outfit: Outfit): { Trophy }
	local list = {}
	for _, def in CFG.HQ.Trophies do
		local have = if def.Id == "members" then Outfits.count(outfit) else outfit.stats[def.Id] or 0
		local tier = 0
		for i, goal in def.Goals do
			tier = if have >= goal then i else tier
		end
		table.insert(list, { id = def.Id, name = def.Name, have = have, goal = def.Goals[math.min(tier + 1, #def.Goals)], tier = tier, money = (def :: any).Money == true })
	end
	return list
end

function Outfits.vaultCount(outfit: Outfit): number
	local n = 0
	for _, count in outfit.vault do
		n += count
	end
	return n
end

-- Puts goods in the vault. The third result is what didn't fit.
function Outfits.store(outfit: Outfit, uid: string, goods: { [string]: number }, now: number): (boolean, string?, { [string]: number }?)
	local place = (CFG.HQ :: any)[outfit.hq]
	if not place or not Outfits.can(outfit, uid, "vault") then
		return false, "Your role can't use the vault"
	end
	local room = Outfits.slots(outfit) - Outfits.vaultCount(outfit)
	local stored, back = 0, {}
	for key, count in goods do
		local fits = math.clamp(count, 0, room)
		if fits > 0 then
			outfit.vault[key] = (outfit.vault[key] or 0) + fits
			room -= fits
			stored += fits
		end
		if count > fits then
			back[key] = count - fits
		end
	end
	if stored == 0 then
		return false, "The vault's full"
	end
	Outfits.note(outfit, now, `<@{uid}> put {stored} goods in the vault.`)
	return true, nil, back
end

-- Takes everything out of the vault. The third result is what there was.
function Outfits.empty(outfit: Outfit, uid: string, now: number): (boolean, string?, { [string]: number }?)
	if not Outfits.can(outfit, uid, "vault") then
		return false, "Your role can't use the vault"
	elseif not next(outfit.vault) then
		return false, "The vault's empty"
	end
	local goods = outfit.vault
	Outfits.note(outfit, now, `<@{uid}> took {Outfits.vaultCount(outfit)} goods out of the vault.`)
	outfit.vault = {}
	return true, nil, goods
end

local function raid(outfit: Outfit, now: number)
	if outfit.raidAt == 0 or now < outfit.raidAt then
		return
	end
	outfit.raidAt = 0
	local gone = 0
	for key, count in table.clone(outfit.vault) do
		local taken = math.ceil(count * CFG.HQ.RaidShare * (if outfit.hqUp.lookout then 0.5 else 1))
		gone += taken
		outfit.vault[key] = if count > taken then count - taken else nil
	end
	Outfits.note(outfit, now, if gone > 0 then `The police raided the headquarters and took {gone} goods.` else "The police raided the headquarters. There was nothing to find.")
end

---------------------------------------------------------------------------------------------------

-- Brings an outfit up to date: everything that happens by itself. Run before every change.
function Outfits.settle(outfit: Outfit, now: number, rng: Random)
	outfit.hqUp, outfit.stats = outfit.hqUp or {}, outfit.stats or {}
	local hours = math.max(0, now - outfit.at) / 3600
	outfit.notoriety = math.max(0, outfit.notoriety - hours * NOTORIETY.FadePerHour)
	outfit.at = math.max(outfit.at, now)
	if outfit.op then
		for _, load in outfit.op.loads do
			if load.state == "taken" and now - (load.at or now) > CFG.LoadSeconds then
				load.state, load.by, load.at, load.pay = "open", nil, nil, nil
			end
		end
	end
	resolveHires(outfit, now, rng)
	raid(outfit, now)
	succession(outfit, now)
	for i = #outfit.pending, 1, -1 do
		local request = outfit.pending[i]
		if not request then
			continue
		end
		if now - request.at > CFG.PendingLife then
			table.remove(outfit.pending, i)
		elseif leaders(outfit) == 1 and Outfits.isLeader(outfit, request.by) and now - request.at > CFG.SoloWait then
			table.remove(outfit.pending, i)
			carryOut(outfit, request, now)
		end
	end
end

return Outfits
