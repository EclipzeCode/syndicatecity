--!strict
-- Player syndicates in play (rules: Jobs/Outfits; storage: OutfitStore; numbers: Config.Outfits;
-- the phone's Syndicate app shows it all). This keeps a copy of each outfit with a member in this
-- server, runs every change through the store, and connects outfits to the rest of the game:
--   * their loads go up on the contract board here, for members or for anyone, and are ordinary
--     jobs from there on (JobService)
--   * members carrying a load draw what the police know about the outfit, and an arrested member
--     who confesses gives up everyone they can be tied to (InterrogationService)
--   * selling a load to a rival, or skimming it, is held against whoever did it, if anyone finds out
--   * members spawn at the headquarters if they like (CrewService)
--
-- Money crosses between a save and the treasury in two steps, and always leaves the payer first, so
-- a failure in between can be put right and never makes money.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local UserService = game:GetService("UserService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Analytics = require(script.Parent.Parent.Analytics)
local ContactLines = require(script.Parent.Parent.Jobs.ContactLines)
local Compounds = require(script.Parent.Parent.Jobs.Compounds)
local Outfits = require(script.Parent.Parent.Jobs.Outfits)
local CrewService = require(script.Parent.CrewService)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local GoodsService = require(script.Parent.GoodsService)
local HeatService = require(script.Parent.HeatService)
local InterrogationService = require(script.Parent.InterrogationService)
local JobService = require(script.Parent.JobService)
local OutfitStore = require(script.Parent.OutfitStore)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local PoliceService = require(script.Parent.PoliceService)

type Outfit = Outfits.Outfit

local CFG = Config.Outfits
local CHECK_SECONDS = 60
local ACTION_GAP = 0.25
local OFFER_SECONDS = 600
local VAULT_REACH = 14
local LOAD_PREFIX = "load:"
local NO_SIGNAL = "No signal. Try again."

local OutfitService = {}

local rng = Random.new()
local notice = Remotes.event("Notice")

-- the outfits with a member here, as last saved
local known: { [string]: Outfit } = {}
-- outfits being changed right now, one change at a time
local changing: { [string]: boolean } = {}
-- offers to join, by player: outfit id -> who made it
type Offer = { name: string, color: number, by: string, formal: boolean, expires: number }
local offers: { [Player]: { [string]: Offer } } = {}
-- the load each player is on
-- (`crew`: the members who were on when they took it, who are all paid what they are)
local working: { [Player]: { outfit: string, load: string, member: boolean, picked: boolean, crew: { Player } } } = {}
-- an outside driver's chance to say how they were treated
local mayRate: { [Player]: { outfit: string, name: string } } = {}
local lastAction: { [Player]: number } = {}
local lastName: { [Player]: number } = {}
local acting: { [Player]: boolean } = {}

local function uidOf(player: Player): string
	return tostring(player.UserId)
end

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. (string.gsub(text, "^,", ""))
end

---------------------------------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------------------------------

local names: { [string]: string } = {}

-- Looks up the display names of these user ids, a batch at a time. Yields the first time.
local function learnNames(uids: { [string]: boolean })
	local missing = {}
	for uid in uids do
		local id = tonumber(uid)
		local here = id and Players:GetPlayerByUserId(id)
		if here then
			names[uid] = here.DisplayName
		elseif not names[uid] and id and id > 0 then
			table.insert(missing, id)
		end
	end
	for from = 1, #missing, 50 do
		local batch = table.move(missing, from, math.min(#missing, from + 49), 1, {})
		local ok, infos = pcall(function()
			return UserService:GetUserInfosByUserIdsAsync(batch)
		end)
		if ok then
			for _, info in infos do
				names[tostring(info.Id)] = info.DisplayName
			end
		end
	end
end

local function nameOf(uid: string): string
	return names[uid] or "A member"
end

-- What everyone may see of a name `userId` typed: nil if the filter didn't like it, or couldn't
-- say (then nothing is shown).
local function filtered(text: string, userId: number): string?
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync()
	end)
	return if ok and result == text then result else nil
end

-- Checks a name a player typed. Returns it tidied up, or nil and why not. Yields.
local function checkName(player: Player, text: unknown): (string?, string?)
	if typeof(text) ~= "string" or #text > 200 then
		return nil, "Bad request"
	end
	local name = string.gsub(string.gsub(text, "%s+", " "), "^%s*(.-)%s*$", "%1")
	local low, high = CFG.NameLength[1], CFG.NameLength[2]
	if #name < low or #name > high then
		return nil, `Use {low} to {high} letters`
	elseif not string.match(name, "^[%w '%-%.]+$") then
		return nil, "Letters and numbers only"
	end
	local now = os.clock()
	local since = now - (lastName[player] or -math.huge)
	if since < CFG.NameSeconds then
		return nil, `Try another name in {math.ceil(CFG.NameSeconds - since)}s`
	end
	lastName[player] = now
	local shown = filtered(name, player.UserId)
	if not shown then
		return nil, "That name isn't allowed. Pick another."
	end
	return shown, nil
end

---------------------------------------------------------------------------------------------------
-- Keeping up with outfits
---------------------------------------------------------------------------------------------------

function OutfitService.idOf(player: Player): string
	local data = PlayerDataService.get(player)
	return if data then data.outfit.id else ""
end

-- The player's outfit, if they're in one and it's loaded.
function OutfitService.of(player: Player): Outfit?
	local outfit = known[OutfitService.idOf(player)]
	return if outfit and outfit.members[uidOf(player)] then outfit else nil
end

local function membersHere(id: string): { Player }
	local out = {}
	for _, player in Players:GetPlayers() do
		if OutfitService.idOf(player) == id then
			table.insert(out, player)
		end
	end
	return out
end

-- Everyone in the player's outfit who's in this server, them included.
function OutfitService.members(player: Player): { Player }
	local outfit = OutfitService.of(player)
	local out = {}
	for _, other in if outfit then membersHere(outfit.id) else {} do
		if (outfit :: Outfit).members[uidOf(other)] then
			table.insert(out, other)
		end
	end
	return out
end

local function tell(id: string, text: string, leadersOnly: boolean?, except: Player?)
	local outfit = known[id]
	for _, player in membersHere(id) do
		if player ~= except and (not leadersOnly or (outfit and Outfits.isLeader(outfit, uidOf(player)))) then
			notice:FireClient(player, "outfit", text)
		end
	end
end

local change: (id: string, action: (Outfit) -> (boolean, string?, any?), quiet: boolean?) -> (boolean, string?, any?)

-- What an outfit has waiting for the members who are here: money that's been approved, and evidence
-- from someone who talked. Also lets go of anyone who's been thrown out.
local function tend(id: string)
	local outfit = known[id]
	for _, player in membersHere(id) do
		local uid = uidOf(player)
		if not outfit or not outfit.members[uid] then
			local data = PlayerDataService.get(player)
			if data and data.outfit.id == id then
				data.outfit.id = ""
				player:SetAttribute("Outfit", nil)
				notice:FireClient(player, "outfit", if outfit then `You're out of {outfit.name}.` else "Your syndicate is no more.")
			end
			continue
		end
		if (outfit.owed[uid] or 0) > 0 then
			local ok, _, amount = change(id, function(o)
				return true, nil, Outfits.collect(o, uid)
			end, true)
			if ok and amount and amount > 0 then
				if EconomyService.grant(player, "dirty", amount, "outfit") then
					notice:FireClient(player, "outfitMoney", `{money(amount)} from the treasury. A second leader agreed.`)
				else
					change(id, function(o)
						o.owed[uid] = (o.owed[uid] or 0) + amount
						return true
					end, true)
				end
			end
		end
		if (outfit.exposed[uid] or 0) > 0 then
			local ok, _, strength = change(id, function(o)
				return true, nil, Outfits.takeExposure(o, uid)
			end, true)
			if ok and strength and strength > 0 then
				EvidenceService.record(player, "link", strength)
				notice:FireClient(player, "outfit", "Somebody told the police about you. It's on your file.")
			end
		end
	end
end

local function remember(id: string, outfit: Outfit?)
	known[id] = if outfit and #membersHere(id) > 0 then outfit else nil
	if outfit then
		for _, player in membersHere(id) do
			player:SetAttribute("Outfit", if outfit.members[uidOf(player)] then outfit.name else nil)
		end
	end
end

-- Runs `action` on the saved outfit, brought up to date first. Returns what it returned; nothing is
-- saved if it said no. Yields.
function change(id: string, action: (Outfit) -> (boolean, string?, any?), quiet: boolean?): (boolean, string?, any?)
	local waited = os.clock()
	while changing[id] do
		task.wait()
		if os.clock() - waited > 20 then
			return false, NO_SIGNAL
		end
	end
	changing[id] = true
	local ok, why, extra, saved: Outfit? = false, "It's gone", nil, nil
	local reached, err = pcall(OutfitStore.update, id, function(outfit)
		ok, why, extra, saved = false, "It's gone", nil, nil
		if not outfit then
			return nil
		end
		Outfits.settle(outfit, os.time(), rng)
		ok, why, extra = action(outfit)
		if not ok then
			return nil
		end
		saved = outfit
		return outfit
	end)
	changing[id] = nil
	if not reached then
		warn("[OutfitService]", err)
		return false, NO_SIGNAL
	end
	if saved then
		remember(id, if saved.gone then nil else saved)
		if not quiet then
			OutfitStore.tell(id)
			tend(id)
		end
	end
	return ok, why, extra
end

-- Brings this server's copy up to date (another server changed it).
local function refresh(id: string)
	if not known[id] or changing[id] then
		return
	end
	local ok, outfit = pcall(OutfitStore.read, id)
	if ok then
		remember(id, outfit)
		tend(id)
	end
end

---------------------------------------------------------------------------------------------------
-- Loads
---------------------------------------------------------------------------------------------------

-- An open load as a contract card for `player`.
local function card(outfit: Outfit, load: Outfits.Load, member: boolean): Types.Contract
	local op = outfit.op :: Outfits.Op
	local contract = table.clone(load.contract)
	contract.id = LOAD_PREFIX .. load.id
	contract.syndicate = outfit.name
	contract.syndicateColor = CFG.Colors[outfit.color] or CFG.Colors[1]
	contract.terms = "disclosed"
	contract.payout = Outfits.payFor(op, load)
	contract.outfit = if member then "member" else "outside"
	-- (cheating an outsider shows, like any scam)
	if op.stiff and not member then
		local notes = ContactLines.Notes.shady
		contract.note = notes[string.byte(load.id, #load.id) % #notes + 1]
	end
	local up, down = outfit.rating.up, outfit.rating.down
	if not member and up + down > 0 then
		contract.rating = `{up} of {up + down} outside drivers were treated right`
	end
	return contract :: any
end

-- The loads this player could take, for the contract board.
local function loadsFor(player: Player): { Types.Contract }
	local out = {}
	local uid = uidOf(player)
	for _, outfit in known do
		local member = outfit.members[uid] ~= nil
		local op = outfit.op
		if op and (member or op.public) then
			local shown = 0
			for _, load in op.loads do
				if load.state == "open" and shown < (if member then 3 else 2) then
					shown += 1
					table.insert(out, card(outfit, load, member))
				end
			end
		end
	end
	return out
end

local function outfitWith(loadId: string): Outfit?
	for _, outfit in known do
		if Outfits.findLoad(outfit, loadId) then
			return outfit
		end
	end
	return nil
end

-- The player takes a load off the board. Returns the contract to work and whether they'll be paid
-- short, or nil and why not. Yields.
local function claim(player: Player, contractId: string): (Types.Contract?, string?, boolean?)
	local loadId = string.sub(contractId, #LOAD_PREFIX + 1)
	local outfit = outfitWith(loadId)
	if not outfit then
		return nil, "That contract is no longer available"
	end
	local uid = uidOf(player)
	local ok, why, load = change(outfit.id, function(o)
		return Outfits.take(o, uid, loadId, os.time())
	end)
	local now = known[outfit.id] or outfit
	if not ok or not load then
		return nil, why
	end
	local contract = table.clone(card(now, load, not load.outside))
	contract.payout = load.pay
	working[player] = { outfit = outfit.id, load = loadId, member = not load.outside, picked = false, crew = if load.outside then {} else OutfitService.members(player) }
	return contract, nil, load.stiff == true
end

-- The player couldn't start the load after all.
local function unclaim(player: Player)
	local job = working[player]
	working[player] = nil
	if job then
		change(job.outfit, function(o)
			return Outfits.giveBack(o, uidOf(player), job.load)
		end)
	end
end

-- A member picks up a load: what the police know about the outfit goes along with it.
local function drawAttention(player: Player, outfit: Outfit)
	local tier = Outfits.tier(outfit)
	if tier.Heat > 0 then
		HeatService.add(player, tier.Heat)
	end
	if tier.Cars > 0 and rng:NextNumber() < tier.Chance and player.Character then
		PoliceService.swarm(player.Character:GetPivot().Position, tier.Cars, 45)
		notice:FireClient(player, "taskForce", if tier.Name == "Untouchable" then "The federal task force knows this pickup. Get moving!" else `The police are watching {outfit.name}. Get moving!`)
	end
end

-- A member's load got there: everyone who was on for it is paid as much as whoever drove.
local function payCrew(driver: Player, id: string, crew: { Player }, pay: number)
	for _, member in crew do
		if member ~= driver and member.Parent == Players and OutfitService.idOf(member) == id and pay > 0 then
			if EconomyService.grant(member, "dirty", pay, "outfit") then
				notice:FireClient(member, "outfitMoney", `{driver.DisplayName} got a load through. {money(pay)} each.`)
			end
		end
	end
end

local function onJob(player: Player, status: string, contract: Types.Contract?, details: Types.ContractDetails?)
	local job = working[player]
	if not job or not contract then
		return
	end
	local uid = uidOf(player)
	if status == "pickedUp" then
		job.picked = true
		local outfit = OutfitService.of(player)
		if job.member and outfit then
			drawAttention(player, outfit)
		end
	elseif status == "delivered" then
		working[player] = nil
		local riders = {}
		for _, mate in PartnerService.membersOf(player) do
			if mate ~= player and OutfitService.idOf(mate) == job.outfit then
				table.insert(riders, uidOf(mate))
			end
		end
		local kept = if details and details.skimmed then details.skimmed else 0
		local caught = details ~= nil and details.caught == true
		local ok, _, raid = change(job.outfit, function(o)
			return Outfits.delivered(o, uid, job.load, riders, kept, caught, os.time(), rng:NextNumber())
		end)
		if ok and raid then
			tell(job.outfit, `The police will be at the headquarters in {(if known[job.outfit] then Outfits.raidWarning(known[job.outfit]) else CFG.HQ.RaidWarning) // 60} minutes. Clear the vault!`)
		end
		if ok and job.member then
			payCrew(player, job.outfit, job.crew, contract.payout)
		end
		if ok and not job.member then
			mayRate[player] = { outfit = job.outfit, name = contract.syndicate }
			if player.Parent == Players then
				notice:FireClient(player, "outfit", `Tell people how {contract.syndicate} treated you, in the Syndicate app.`)
			end
		end
		Analytics.event(player, "OutfitLoad", contract.payout, { if job.member then "member" else "outside", if ok then "done" else "late" })
	elseif status == "busted" and details and details.finishedBy then
		-- (a partner still has it)
		return
	elseif status == "failed" or status == "busted" or status == "canceled" or (status == "rerouted" and details and details.buyer) then
		working[player] = nil
		if not job.picked then
			change(job.outfit, function(o)
				return Outfits.giveBack(o, uid, job.load)
			end)
			return
		end
		local how: "lost" | "busted" | "sold" = if status == "busted" then "busted" elseif status == "rerouted" then "sold" else "lost"
		change(job.outfit, function(o)
			return Outfits.lost(o, uid, job.load, how, os.time())
		end)
		tell(job.outfit, if how == "sold" then "A rival got to one of the loads first." elseif how == "busted" then "The police have one of the loads." else "One of the loads didn't make it.", false, player)
	end
end

---------------------------------------------------------------------------------------------------
-- The headquarters
---------------------------------------------------------------------------------------------------

-- An outfit's headquarters is always the same one of the city's doors of its kind.
local function hqDoor(outfit: Outfit): BasePart?
	-- (a stronghold's is on a lot of its own: Jobs/Compounds)
	local named = if outfit.hq == "stronghold" then Compounds.doorName("stronghold", Compounds.claim(outfit.id)) else nil
	local doors = {}
	for _, part in CollectionService:GetTagged(Config.Tags.HideoutDoor) do
		if part:IsA("BasePart") and part:GetAttribute("Kind") == outfit.hq then
			if part.Name == named then
				return part
			end
			table.insert(doors, part)
		end
	end
	table.sort(doors, function(a, b)
		return a.Name < b.Name
	end)
	local sum = 0
	for i = 1, #outfit.id do
		sum += string.byte(outfit.id, i)
	end
	return doors[if #doors > 0 then sum % #doors + 1 else 1]
end

local function home(player: Player): CFrame?
	local data = PlayerDataService.get(player)
	local outfit = OutfitService.of(player)
	if not data or not data.outfit.spawn or not outfit or outfit.hq == "" then
		return nil
	end
	local door = hqDoor(outfit)
	if not door then
		return nil
	end
	local out = door.CFrame.LookVector
	local at = door.Position + out * 5 + Vector3.new(0, 3, 0)
	pcall(function()
		player:RequestStreamAroundAsync(at, 3)
	end)
	return CFrame.lookAt(at, at + out)
end

-- whether a player's inside their headquarters (HqService)
local insideHq: ((Player) -> boolean)? = nil
function OutfitService.setInside(check: (Player) -> boolean)
	insideHq = check
end

-- The door of the player's headquarters, if their syndicate has one.
function OutfitService.hqDoor(player: Player): BasePart?
	local outfit = OutfitService.of(player)
	return if outfit and outfit.hq ~= "" then hqDoor(outfit) else nil
end

-- Counts something toward a syndicate's trophies (TurfService).
function OutfitService.tally(id: string, stat: string, amount: number)
	if known[id] then
		task.spawn(change, id, function(o)
			Outfits.tally(o, stat, amount)
			return true
		end, true)
	end
end

local function atHq(player: Player, outfit: Outfit): boolean
	if insideHq and insideHq(player) then
		return true
	end
	local door = hqDoor(outfit)
	local character = player.Character
	return door ~= nil and character ~= nil and (character:GetPivot().Position - door.Position).Magnitude <= VAULT_REACH
end

---------------------------------------------------------------------------------------------------
-- What members can do
---------------------------------------------------------------------------------------------------

local function newId(): string
	return string.sub(HttpService:GenerateGUID(false), 1, 8)
end

local function found(player: Player, text: unknown, color: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	elseif data.outfit.id ~= "" then
		return false, "You're already in one"
	elseif not Unlocks.allows(ProgressionService.rank(player).Id, CFG.Rank) then
		return false, Unlocks.why(ProgressionService.rank(player).Id, CFG.Rank)
	elseif EconomyService.balance(player, "clean") < CFG.Fee then
		return false, `It takes {money(CFG.Fee)} in the bank`
	end
	local pick = if typeof(color) == "number" and CFG.Colors[color] then color else 1
	local name, why = checkName(player, text)
	if not name then
		return false, why
	end
	-- (the filter takes a moment)
	if data.outfit.id ~= "" or not EconomyService.spend(player, "clean", CFG.Fee, "outfit") then
		return false, `It takes {money(CFG.Fee)} in the bank`
	end
	local id = HttpService:GenerateGUID(false)
	local uid = uidOf(player)
	local ok = pcall(OutfitStore.update, id, function(old)
		return if old then nil else Outfits.new(id, name, pick, uid, os.time())
	end)
	if not ok then
		EconomyService.grant(player, "clean", CFG.Fee, "outfit")
		return false, NO_SIGNAL
	end
	data.outfit.id = id
	offers[player] = nil
	remember(id, Outfits.new(id, name, pick, uid, os.time()))
	Analytics.event(player, "OutfitFounded", CFG.Fee)
	return true, nil
end

local function invite(player: Player, outfit: Outfit, userId: unknown, formal: unknown): (boolean, string?)
	local target = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	local ok, why = Outfits.mayInvite(outfit, uidOf(player), formal == true)
	if not ok then
		return false, why
	elseif not target or target == player then
		return false, "They're not around"
	elseif OutfitService.idOf(target) ~= "" then
		return false, "They're with a syndicate already"
	end
	local theirs = offers[target] or {}
	offers[target] = theirs
	local last = theirs[outfit.id]
	if last and last.expires > os.clock() and last.formal == (formal == true) then
		return false, "They already have your offer"
	end
	theirs[outfit.id] = { name = outfit.name, color = outfit.color, by = uidOf(player), formal = formal == true, expires = os.clock() + OFFER_SECONDS }
	notice:FireClient(target, "outfit", `{outfit.name} wants you{if formal then ", as a full member" else ""}. Answer in the Syndicate app.`)
	return true, nil
end

local function accept(player: Player, id: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local mine = offers[player]
	local offer = if mine and typeof(id) == "string" then mine[id] else nil
	if not data or not offer or offer.expires < os.clock() then
		return false, "That offer's gone"
	elseif data.outfit.id ~= "" then
		return false, "You're already in one"
	elseif working[player] then
		return false, "Finish the job you're on first"
	end
	local uid = uidOf(player)
	-- (set first, so this server keeps the outfit it's about to load)
	data.outfit.id = id :: string
	local ok, why = change(id :: string, function(o)
		return Outfits.join(o, uid, offer.by, offer.formal, os.time())
	end)
	if not ok then
		data.outfit.id = ""
		return false, why
	end
	offers[player] = nil
	tell(id :: string, `{player.DisplayName} joined.`, false, player)
	Analytics.event(player, "OutfitJoined", 1, { if offer.formal then "formal" else "plain" })
	return true, nil
end

local function put(player: Player, id: string, amount: number): (boolean, string?)
	if not EconomyService.spend(player, "dirty", amount, "outfit") then
		return false, "You don't have that much cash"
	end
	local ok, why = change(id, function(o)
		return Outfits.put(o, uidOf(player), amount, os.time())
	end)
	if not ok then
		EconomyService.grant(player, "dirty", amount, "outfit")
	end
	return ok, why
end

local function take(player: Player, id: string, amount: number): (boolean, string?)
	local uid = uidOf(player)
	local ok, why, now = change(id, function(o)
		return Outfits.withdraw(o, uid, amount, os.time(), newId())
	end)
	if ok and now then
		if not EconomyService.grant(player, "dirty", now, "outfit") then
			change(id, function(o)
				o.owed[uid] = (o.owed[uid] or 0) + now
				return true
			end)
		end
	elseif ok then
		tell(id, `{player.DisplayName} wants to take out {money(amount)}. It needs a second leader.`, true, player)
	end
	return ok, why
end

-- `target`'s bail, out of the treasury (BailService). Yields.
function OutfitService.payBail(player: Player, target: Player, amount: number): (boolean, string?)
	local id = OutfitService.idOf(player)
	local ok, why = change(id, function(o)
		return Outfits.bail(o, uidOf(player), uidOf(target), amount, Config.Jail.Bail.Allowance, os.time())
	end)
	if ok then
		tell(id, `{player.DisplayName} bailed out {target.DisplayName} with {money(amount)} from the treasury.`, false, player)
	end
	return ok, why
end

-- The same money back again, when it wasn't needed after all.
function OutfitService.returnBail(player: Player, amount: number)
	change(OutfitService.idOf(player), function(o)
		o.treasury += amount
		return true
	end)
end

local function start(player: Player, outfit: Outfit, kindId: unknown): (boolean, string?)
	local uid = uidOf(player)
	local ok, why = Outfits.mayStart(outfit, uid, kindId)
	if not ok then
		return false, why
	end
	local kind = Outfits.opKind(kindId)
	local loads = {}
	for _ = 1, kind.Loads * 3 do
		local contract, worth = JobService.makeLoad()
		if contract and #loads < kind.Loads then
			table.insert(loads, { contract = contract, value = math.round(worth * kind.Value / 10) * 10 })
		end
	end
	if #loads < kind.Loads then
		return false, "Nothing's moving right now"
	end
	local org = CFG.Orgs[rng:NextInteger(1, #CFG.Orgs)]
	ok, why = change(outfit.id, function(o)
		return Outfits.start(o, uid, kindId :: string, newId() .. newId(), org, loads, os.time())
	end)
	if ok then
		tell(outfit.id, `{#loads} loads for {org}. They're on your contract board.`, false, player)
		Analytics.event(player, "OutfitOp", #loads, { kindId :: string })
	end
	return ok, why
end

local function store(player: Player, outfit: Outfit): (boolean, string?)
	local data = PlayerDataService.get(player)
	if not data or not atHq(player, outfit) then
		return false, "Come to the headquarters"
	elseif not Outfits.can(outfit, uidOf(player), "vault") then
		return false, "Your role can't use the vault"
	end
	local goods, any = {}, false
	for key, count in table.clone(data.goods) do
		goods[key] = GoodsService.take(player, key, count)
		any = any or goods[key] > 0
	end
	if not any then
		return false, "You're not holding any goods"
	end
	local ok, why, back = change(outfit.id, function(o)
		return Outfits.store(o, uidOf(player), goods, os.time())
	end)
	for key, count in if ok then back or {} else goods do
		GoodsService.add(player, key, count)
	end
	return ok, why
end

local function empty(player: Player, outfit: Outfit): (boolean, string?)
	if not atHq(player, outfit) then
		return false, "Come to the headquarters"
	end
	local ok, why, goods = change(outfit.id, function(o)
		return Outfits.empty(o, uidOf(player), os.time())
	end)
	for key, count in if ok then goods or {} else {} do
		GoodsService.add(player, key, count)
	end
	return ok, why
end

local function leave(player: Player, id: string, ending: boolean): (boolean, string?)
	local data = PlayerDataService.get(player)
	if working[player] then
		return false, "Finish the job you're on first"
	end
	local uid = uidOf(player)
	local ok, why, left = change(id, function(o)
		if ending then
			return Outfits.dissolve(o, uid)
		end
		return Outfits.leave(o, uid, os.time())
	end)
	if not ok then
		return false, why
	end
	if data then
		data.outfit.id = ""
		player:SetAttribute("Outfit", nil)
	end
	if ending then
		if left and left > 0 then
			EconomyService.grant(player, "dirty", left, "outfit")
		end
		tend(id)
		pcall(OutfitStore.remove, id)
	else
		tell(id, `{player.DisplayName} left.`)
	end
	remember(id, if ending then nil else known[id])
	Analytics.event(player, "OutfitLeft", 1, { if ending then "dissolved" else "left" })
	return true, nil
end

-- One press of a button in the Syndicate app. `a` and `b` come from the client and are checked by
-- whatever uses them.
function OutfitService.act(player: Player, action: unknown, a: any, b: any): (boolean, string?)
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	elseif player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	elseif action == "found" then
		return found(player, a, b)
	elseif action == "accept" then
		return accept(player, a)
	elseif action == "decline" then
		if offers[player] and typeof(a) == "string" then
			offers[player][a] = nil
		end
		return true, nil
	elseif action == "rate" then
		local rating = mayRate[player]
		mayRate[player] = nil
		if not rating or typeof(a) ~= "boolean" then
			return false, "You've had your say"
		end
		return change(rating.outfit, function(o)
			return Outfits.rate(o, a)
		end)
	end

	local outfit = OutfitService.of(player)
	if not outfit then
		return false, if data.outfit.id ~= "" then NO_SIGNAL else "You're not in a syndicate"
	end
	local id, uid, now = outfit.id, uidOf(player), os.time()
	local target = if typeof(a) == "string" and #a <= 40 then a else ""

	if action == "put" or action == "take" then
		if typeof(a) ~= "number" or a ~= a or a % 1 ~= 0 or a <= 0 or a > 1e9 then
			return false, "Bad request"
		end
		if action == "put" then
			return put(player, id, a)
		end
		return take(player, id, a)
	elseif action == "invite" then
		return invite(player, outfit, a, b)
	elseif action == "start" then
		return start(player, outfit, a)
	elseif action == "store" then
		return store(player, outfit)
	elseif action == "empty" then
		return empty(player, outfit)
	elseif action == "leave" or action == "dissolve" then
		return leave(player, id, action == "dissolve")
	elseif action == "spawn" then
		data.outfit.spawn = not data.outfit.spawn
		return true, nil
	elseif action == "addRole" then
		if not Outfits.isLeader(outfit, uid) then
			return false, "That's for the leaders"
		end
		local name, why = checkName(player, a)
		if not name then
			return false, why
		end
		return change(id, function(o)
			local roleId = newId()
			local ok, err = Outfits.addRole(o, uid, roleId, name)
			if ok then
				(o.roles[roleId] :: any).by = uid
			end
			return ok, err
		end)
	elseif action == "investigate" then
		local ok, why, who = change(id, function(o)
			return Outfits.investigate(o, uid, now, rng:NextNumber())
		end)
		if ok then
			return true, if who then `It points to {nameOf(who)}` else why
		end
		return false, why
	end

	local simple: { [string]: (Outfit) -> (boolean, string?) } = {
		answer = function(o)
			return Outfits.answer(o, uid, target, b == true, now)
		end,
		role = function(o)
			return Outfits.setRole(o, uid, target, if typeof(b) == "string" then b else "", now)
		end,
		transfer = function(o)
			return Outfits.transfer(o, uid, target, now)
		end,
		heir = function(o)
			return Outfits.heir(o, uid, target)
		end,
		kick = function(o)
			return Outfits.ask(o, uid, "kick", target, now, newId())
		end,
		sellHq = function(o)
			return Outfits.ask(o, uid, "sellHq", nil, now, newId())
		end,
		buyHq = function(o)
			return Outfits.buyHq(o, uid, target, now)
		end,
		upgradeHq = function(o)
			return Outfits.upgradeHq(o, uid, target, now)
		end,
		editRole = function(o)
			return Outfits.editRole(o, uid, target, if typeof(b) == "string" then b else "")
		end,
		dropRole = function(o)
			return Outfits.dropRole(o, uid, target)
		end,
		vote = function(o)
			return Outfits.vote(o, uid, target, now)
		end,
		terms = function(o)
			return Outfits.terms(o, uid, target)
		end,
		abandon = function(o)
			return Outfits.abandon(o, uid, now)
		end,
		hire = function(o)
			return Outfits.hire(o, uid, target, now)
		end,
		letGo = function(o)
			return Outfits.letGo(o, uid, target)
		end,
		check = function(o)
			return Outfits.check(o, uid, target)
		end,
		send = function(o)
			return Outfits.send(o, uid, target, now)
		end,
	}
	local run = if typeof(action) == "string" then simple[action] else nil
	if not run then
		return false, "Bad request"
	end
	if action == "buyHq" then
		local place = if typeof(target) == "string" then (CFG.HQ :: any)[target] else nil
		local locked = Unlocks.why(ProgressionService.rank(player).Id, if typeof(place) == "table" then place.Rank else nil)
		if locked then
			return false, locked
		end
	end
	local ok, why = change(id, run)
	if ok and (action == "kick" or action == "sellHq") and known[id] and #known[id].pending > 0 then
		tell(id, `{player.DisplayName} is asking for a second leader's word.`, true, player)
	end
	return ok, why
end

---------------------------------------------------------------------------------------------------
-- What the phone shows
---------------------------------------------------------------------------------------------------

local function shownText(text: string): string
	return (string.gsub(text, "<@(%-?%d+)>", nameOf))
end

local function offersFor(player: Player): { any }
	local out = {}
	for id, offer in offers[player] or {} do
		if offer.expires > os.clock() then
			table.insert(out, { id = id, name = offer.name, color = CFG.Colors[offer.color], by = nameOf(offer.by), formal = offer.formal })
		end
	end
	return out
end

function OutfitService.view(player: Player): any
	local rating = mayRate[player]
	local view: any = { rate = if rating then rating.name else nil, offers = {} }
	local outfit = OutfitService.of(player)
	local wanted: { [string]: boolean } = {}
	if not outfit then
		for _, offer in offers[player] or {} do
			wanted[offer.by] = true
		end
		learnNames(wanted)
		view.offers = offersFor(player)
		view.loading = OutfitService.idOf(player) ~= ""
		return view
	end
	for uid in outfit.members do
		wanted[uid] = true
	end
	for _, entry in outfit.log do
		for uid in string.gmatch(entry.text, "<@(%-?%d+)>") do
			wanted[uid] = true
		end
	end
	learnNames(wanted)

	local now, me = os.time(), uidOf(player)
	local mine = outfit.members[me]
	if not mine then
		return view
	end
	local leader, boss = Outfits.isLeader(outfit, me), mine.role == "boss"
	local tier, tierAt = Outfits.tier(outfit)
	local perms = {}
	for _, perm in CFG.Perms do
		perms[perm.Id] = Outfits.can(outfit, me, perm.Id)
	end
	local links = 0
	for _ in Outfits.linksOf(outfit, me) do
		links += 1
	end
	local places = Outfits.count(outfit)
	view.outfit = {
		id = outfit.id,
		name = outfit.name,
		color = CFG.Colors[outfit.color],
		me = me,
		role = Outfits.roleName(outfit, mine.role),
		probation = if mine.role == "prospect" then CFG.ProbationLoads - mine.loads else nil,
		leader = leader,
		boss = boss,
		perms = perms,
		treasury = outfit.treasury,
		limit = Outfits.limit(outfit, me),
		taken = Outfits.takenToday(mine, now),
		alone = places == 1,
		count = places,
		upkeep = Outfits.upkeep(places, tier),
		tier = { name = tier.Name, text = tier.Text, at = tierAt, of = #CFG.Notoriety.Tiers, share = outfit.notoriety / CFG.Notoriety.Max },
		links = links,
		rating = if outfit.rating.up + outfit.rating.down > 0 then { up = outfit.rating.up, of = outfit.rating.up + outfit.rating.down } else nil,
		members = {},
		roles = {},
		pending = {},
		log = {},
		hires = {},
		candidates = {},
		invitable = {},
		vote = Outfits.needsVote(outfit, now),
	}
	local o = view.outfit

	local suspects: { [string]: boolean } = {}
	if leader then
		for _, found in outfit.leaks do
			suspects[found.by] = suspects[found.by] or found.found
		end
	end
	for uid, member in outfit.members do
		local id = tonumber(uid)
		table.insert(o.members, {
			uid = uid,
			name = nameOf(uid),
			role = Outfits.roleName(outfit, member.role),
			roleId = member.role,
			loads = member.loads,
			here = id ~= nil and Players:GetPlayerByUserId(id) ~= nil,
			away = math.floor((now - member.seen) / (24 * 3600)),
			heir = table.find(outfit.heirs, uid),
			suspect = suspects[uid] or nil,
			joined = member.joined,
		})
	end
	local rankOf = { boss = 1, under = 2 }
	table.sort(o.members, function(x, y)
		local a, b = rankOf[x.roleId] or 3, rankOf[y.roleId] or 3
		if a ~= b then
			return a < b
		end
		return if x.joined ~= y.joined then x.joined < y.joined else x.uid < y.uid
	end)
	for id, role in outfit.roles do
		table.insert(o.roles, { id = id, name = role.name, perms = role.perms, limit = role.limit })
	end
	table.sort(o.roles, function(x, y)
		return x.name < y.name
	end)
	for _, request in if leader then outfit.pending else {} do
		table.insert(o.pending, {
			id = request.id,
			mine = request.by == me,
			text = if request.kind == "withdraw"
				then `{nameOf(request.by)} wants to take out {money(request.amount or 0)}`
				elseif request.kind == "kick" then `{nameOf(request.by)} wants {nameOf(request.target or "")} out`
				else `{nameOf(request.by)} wants to sell the headquarters`,
		})
	end
	for i, entry in outfit.log do
		if i <= 15 then
			table.insert(o.log, { ago = now - entry.at, text = shownText(entry.text) })
		end
	end
	local op = outfit.op
	if op then
		local states = { open = 0, taken = 0, hired = 0, done = 0, lost = 0 }
		local value = 0
		for _, load in op.loads do
			states[load.state] += 1
			value += load.value
		end
		o.op = { org = op.org, name = Outfits.opKind(op.kind).Name, total = #op.loads, states = states, value = value, public = op.public, stiff = op.stiff, share = op.share }
	end
	if perms.hire then
		for _, hire in outfit.hires do
			local back = nil
			for _, load in if op then op.loads else {} do
				if load.state == "hired" and load.by == hire.id then
					back = math.max(0, CFG.Hires.RunSeconds - (now - (load.at or now)))
				end
			end
			table.insert(o.hires, {
				id = hire.id,
				name = hire.name,
				skill = hire.skill,
				wage = hire.wage,
				jobs = hire.jobs,
				back = back,
				-- (only what's been found out)
				loyalty = if hire.checked then hire.loyalty else nil,
				greed = if hire.checked then hire.greed else nil,
				nerve = if hire.checked then hire.nerve else nil,
			})
		end
		if #outfit.hires < CFG.Hires.Max then
			for _, hire in Outfits.candidates(outfit, now) do
				table.insert(o.candidates, { id = hire.id, name = hire.name, skill = hire.skill, wage = hire.wage })
			end
		end
	end
	if perms.invite then
		for _, other in Players:GetPlayers() do
			if other ~= player and PlayerDataService.get(other) and OutfitService.idOf(other) == "" and #o.invitable < 8 then
				table.insert(o.invitable, { id = other.UserId, name = other.DisplayName })
			end
		end
	end
	if outfit.hq ~= "" then
		local door = hqDoor(outfit)
		local data = PlayerDataService.get(player)
		o.hq = {
			kind = outfit.hq,
			where = if door then (door:GetAttribute("DisplayName") :: string?) or door.Name else "",
			position = if door then door.Position else nil,
			near = atHq(player, outfit),
			goods = Outfits.vaultCount(outfit),
			slots = Outfits.slots(outfit),
			up = outfit.hqUp,
			trophies = Outfits.trophies(outfit),
			worth = Outfits.hqWorth(outfit),
			raidIn = if outfit.raidAt > 0 then math.max(0, outfit.raidAt - now) else nil,
			spawn = data ~= nil and data.outfit.spawn,
		}
	end
	return view
end

---------------------------------------------------------------------------------------------------

-- A member is here: the outfit is loaded, and knows they've been around.
local function arrive(player: Player)
	local id, uid = OutfitService.idOf(player), uidOf(player)
	if id == "" then
		return
	end
	local ok, why = change(id, function(o)
		local member = o.members[uid]
		if not member then
			return false, "gone"
		end
		member.seen = os.time()
		return true
	end)
	if not ok and why ~= NO_SIGNAL then
		-- thrown out, or it was dissolved, while they were away
		local data = PlayerDataService.get(player)
		if data and data.outfit.id == id then
			data.outfit.id = ""
			notice:FireClient(player, "outfit", "You're not with your syndicate any more.")
		end
		return
	end
	-- names are filtered again as whoever typed them, now that they're here
	local outfit = known[id]
	if outfit then
		local bad: { [string]: boolean } = {}
		if outfit.namedBy == uid and not filtered(outfit.name, player.UserId) then
			bad.name = true
		end
		for roleId, role in outfit.roles do
			if (role :: any).by == uid and not filtered(role.name, player.UserId) then
				bad[roleId] = true
			end
		end
		if next(bad) then
			change(id, function(o)
				if bad.name then
					o.name = "Unnamed syndicate"
				end
				for roleId, role in o.roles do
					if bad[roleId] then
						role.name = "Crew"
					end
				end
				return true
			end)
		end
	end
end

function OutfitService.init()
	OutfitStore.onTold(refresh)
	JobService.setLoads({ list = loadsFor, claim = claim, unclaim = unclaim, prefix = LOAD_PREFIX })
	JobService.onStatus(onJob)
	CrewService.setHome(home)
	Compounds.addSource(function()
		local list: { Compounds.Owner } = {}
		for id, outfit in known do
			local here = if outfit.hq == "stronghold" then membersHere(id) else {}
			if #here > 0 then
				table.insert(list, {
					id = id,
					kind = "stronghold" :: "stronghold",
					name = outfit.name,
					color = Config.Outfits.Colors[outfit.color],
					vault = outfit.hqUp.vault == true,
					lookout = outfit.hqUp.lookout == true,
					raided = outfit.raidAt > 0 and outfit.raidAt - os.time() <= 30,
					players = here,
				})
			end
		end
		return list
	end)
	InterrogationService.onSettled(function(player, choice)
		if choice ~= "confess" then
			return
		end
		local id = OutfitService.idOf(player)
		if id == "" then
			return
		end
		local ok, _, reward = change(id, function(o)
			return Outfits.confessed(o, uidOf(player), os.time())
		end)
		if ok and reward and reward > 0 and EconomyService.grant(player, "clean", reward, "informant") then
			notice:FireClient(player, "outfitMoney", `The detective slides over {money(reward)}. Nobody has to know.`)
		end
		if ok then
			tell(id, "The police know more than they should. Somebody's been talking.")
			Analytics.event(player, "OutfitConfession", reward or 0)
		end
	end)

	PlayerDataService.onLoaded(function(player)
		arrive(player)
	end)
	PlayerDataService.onLeft(function(player)
		offers[player], mayRate[player], working[player] = nil, nil, nil
		lastAction[player], lastName[player], acting[player] = nil, nil, nil
		for id, outfit in table.clone(known) do
			remember(id, outfit)
		end
	end)

	Remotes.func("GetOutfit").OnServerInvoke = OutfitService.view
	Remotes.func("OutfitAction").OnServerInvoke = function(player: Player, action: unknown, a: any, b: any)
		local now = os.clock()
		if acting[player] or now - (lastAction[player] or -math.huge) < ACTION_GAP then
			return false, "One thing at a time"
		end
		lastAction[player] = now
		acting[player] = true
		local ok, done, why = pcall(OutfitService.act, player, action, a, b)
		acting[player] = nil
		if not ok then
			warn("[OutfitService]", done)
			return false, NO_SIGNAL
		end
		return done, why
	end

	-- what happens by itself (hires coming back, raids, a new boss) is worked out as it's saved
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			for id in table.clone(known) do
				task.spawn(change, id, function(o)
					for _, player in membersHere(id) do
						local member = o.members[uidOf(player)]
						if member then
							member.seen = os.time()
						end
					end
					return true
				end)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsOutfits)
---------------------------------------------------------------------------------------------------

-- Changes the player's outfit directly.
function OutfitService.debugChange(player: Player, action: (Outfit) -> ()): boolean
	return (change(OutfitService.idOf(player), function(o)
		action(o)
		return true
	end))
end

-- Lets the player send in another name straight away.
function OutfitService.debugName(player: Player)
	lastName[player] = nil
end

function OutfitService.debugLoads(player: Player): { Types.Contract }
	return loadsFor(player)
end

function OutfitService.debugHome(player: Player): CFrame?
	return home(player)
end

function OutfitService.debugConfess(player: Player): boolean
	return (change(OutfitService.idOf(player), function(o)
		return Outfits.confessed(o, uidOf(player), os.time())
	end))
end

function OutfitService.debugArrive(player: Player)
	arrive(player)
end

return OutfitService
