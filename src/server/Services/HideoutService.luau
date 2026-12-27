--!strict
-- Hideouts, small stashes and the front business (rules in Jobs/Hideouts, numbers in
-- Config.Hideouts; the phone's Hideouts app).
--
-- A hideout is bought once, with clean money. What's owned is the kind of place, not a plot: in
-- each server the owner is given one of the map's lots of that kind (parts tagged HideoutDoor),
-- the one with the fewest owners, so there's always a door. Its stash is theirs alone, even at a
-- shared door. They can choose to spawn there instead of at their crash pad.
--
-- Suspicion grows with careless visits, arrests and laundering in a hurry. At 100 the police are
-- on their way, and the owner has a few minutes to clear the place out. A raid that's on its way
-- when they leave happens without them.
--
-- An office is a front: cash put in its till comes out as clean money in the bank, less a cut,
-- and its staff will swear to an alibi. Small stashes (StashSpot parts) are cheap and can be
-- found at any time; time away counts for little, and not for more than a few hours.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Compounds = require(script.Parent.Parent.Jobs.Compounds)
local Hideouts = require(script.Parent.Parent.Jobs.Hideouts)
local Analytics = require(script.Parent.Parent.Analytics)
local CrewService = require(script.Parent.CrewService)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local HeatService = require(script.Parent.HeatService)
local JailService = require(script.Parent.JailService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local PoliceService = require(script.Parent.PoliceService)
local StashMoves = require(script.Parent.StashMoves)

local CFG = Config.Hideouts
local FRONT = CFG.Front

local HideoutService = {}

local notice = Remotes.event("Notice")
local rng = Random.new()

-- which lot each owner has in this server: kind -> the door
local lots: { [Player]: { [string]: BasePart } } = {}
local friends: ((Player) -> { Player })? = nil
-- raids whose cars have been sent
local swarmed: { [Player]: { [string]: boolean } } = {}
local lastAction: { [Player]: number } = {}
local paused = false
local ACTION_GAP = 0.25

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. text:gsub("^,", "")
end

local function doors(kindId: string): { BasePart }
	local list = {}
	for _, part in CollectionService:GetTagged(Config.Tags.HideoutDoor) do
		if part:IsA("BasePart") and part:GetAttribute("Kind") == kindId then
			table.insert(list, part)
		end
	end
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	return list
end

-- The door of the player's place of this kind in this server.
local function lotOf(player: Player, kindId: string): BasePart?
	if kindId == "compound" then
		-- (a lot to themselves, or the gatehouse once they're all taken)
		local all = doors(kindId)
		local data = PlayerDataService.get(player)
		if #all == 0 or not data or not data.hideouts.owned.compound then
			return all[1]
		end
		local name = Compounds.doorName("compound", Compounds.claim(`p{player.UserId}`))
		for _, door in all do
			if door.Name == name then
				return door
			end
		end
		return all[1]
	end
	local mine = lots[player]
	if mine and mine[kindId] and mine[kindId].Parent then
		return mine[kindId]
	end
	local used: { [BasePart]: number } = {}
	for _, theirs in lots do
		local door = theirs[kindId]
		if door then
			used[door] = (used[door] or 0) + 1
		end
	end
	local best: BasePart? = nil
	local fewest = math.huge
	for _, door in doors(kindId) do
		if (used[door] or 0) < fewest then
			best, fewest = door, used[door] or 0
		end
	end
	if best then
		lots[player] = lots[player] or {}
		lots[player][kindId] = best
	end
	return best
end

local function distanceTo(player: Player, part: BasePart?): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not part or not root or not root:IsA("BasePart") then
		return math.huge
	end
	return (root.Position - part.Position).Magnitude
end

local function spotPart(name: string): BasePart?
	for _, part in CollectionService:GetTagged(Config.Tags.StashSpot) do
		if part:IsA("BasePart") and part.Name == name then
			return part
		end
	end
	return nil
end

local function displayName(part: BasePart?): string
	return if part then (part:GetAttribute("DisplayName") :: string?) or part.Name else ""
end

-- Adds suspicion to a place; at 100 the police set off.
local function suspect(player: Player, kindId: string, place: Hideouts.Hideout, amount: number)
	if amount <= 0 then
		return
	end
	place.suspicion = math.min(100, place.suspicion + Hideouts.noticed(kindId, place, amount))
	if place.suspicion >= 100 and place.raidAt == 0 then
		local warning = Hideouts.warning(place)
		place.raidAt = os.time() + warning
		Analytics.event(player, "HideoutRaidComing", warning, { kindId })
		notice:FireClient(player, "raidSoon", `The police will be at your {string.lower(Hideouts.kind(kindId).Name)} in {math.floor(warning / 60)} minutes. Clear it out!`)
	end
end

-- The raid: what's there goes, with evidence if they found anything.
local function raid(player: Player, kindId: string, place: Hideouts.Hideout)
	place.raidAt = 0
	if swarmed[player] then
		swarmed[player][kindId] = nil
	end
	local share = if place.upgrades.vault then CFG.VaultLoss else 1
	local cash, units = Hideouts.seize(place.stash, share)
	local till = math.floor(place.till * share)
	place.till -= till
	local name = string.lower(Hideouts.kind(kindId).Name)
	Analytics.event(player, "HideoutRaid", cash + till, { kindId, if cash + till + units > 0 then "found" else "empty" })
	if cash + till + units == 0 then
		place.suspicion = 0
		notice:FireClient(player, "info", `The police went through your {name} and found nothing. They're not coming back soon.`)
		return
	end
	place.suspicion = CFG.AfterRaid
	EvidenceService.add(player, { kind = "raid", strength = CFG.RaidEvidence, place = Hideouts.kind(kindId).Name })
	notice:FireClient(player, "raid", `The police raided your {name}: {money(cash + till)} and {units} {if units == 1 then "thing" else "things"} gone.`)
end

local function pay(player: Player, clean: number)
	if clean > 0 then
		EconomyService.grant(player, "clean", clean, "front")
	end
end

-- Whoever finds a small stash has it all, and the spot is no good any more.
local function found(player: Player, spot: string, cache: any)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	local kind = (CFG.Caches :: any)[cache.kind]
	data.hideouts.caches[spot] = nil
	local cash, units = Hideouts.seize(cache.stash, 1)
	Analytics.event(player, "StashFound", cash, { cache.kind, kind.Finder })
	local where = displayName(spotPart(spot))
	if where == "" then
		where = kind.Name
	end
	local what = if cash + units > 0 then ` {money(cash)} and {units} {if units == 1 then "thing" else "things"} gone.` else " It was empty."
	if kind.Finder == "police" then
		if cash + units > 0 then
			EvidenceService.add(player, { kind = "raid", strength = kind.Evidence, place = where })
		end
		notice:FireClient(player, "hideout", `The police opened {where}.{what}`)
	else
		notice:FireClient(player, "hideout", `Somebody found {where}.{what}`)
	end
end

-- Whether anyone came across the player's places in the last `seconds`.
local function rollFinds(player: Player, data: PlayerDataService.Data, seconds: number)
	for kindId, place in data.hideouts.owned do
		local kind = Hideouts.kind(kindId)
		if kind and kind.StumblePerHour > 0 and place.stash.dirty + StashMoves.units(place.stash) > 0 and rng:NextNumber() < Hideouts.chance(kind.StumblePerHour, seconds) then
			local cash, units = Hideouts.seize(place.stash, kind.StumbleShare)
			Analytics.event(player, "StashFound", cash, { kindId, "thief" })
			notice:FireClient(player, "hideout", `A hiker found your {string.lower(kind.Name)}: {money(cash)} and {units} {if units == 1 then "thing" else "things"} gone.`)
		end
	end
	for spot, cache in table.clone(data.hideouts.caches) do
		if rng:NextNumber() < Hideouts.chance((CFG.Caches :: any)[cache.kind].FindPerHour, seconds) then
			found(player, spot, cache)
		end
	end
end

-- What happened while the player was away.
local function catchUp(player: Player, data: PlayerDataService.Data, away: number)
	for kindId, place in data.hideouts.owned do
		local kind = Hideouts.kind(kindId)
		if not kind then
			continue
		end
		if kind.Front then
			-- (nobody runs it hard with the boss away)
			local pace = place.pace
			place.pace = "quiet"
			local clean = Hideouts.launder(place, away, FRONT.OfflineShare)
			place.pace = pace
			if clean > 0 then
				pay(player, clean)
				notice:FireClient(player, "info", `Your office laundered {money(clean)} while you were away.`)
			end
		end
		if place.raidAt > 0 and place.raidAt <= os.time() then
			raid(player, kindId, place)
		end
		place.suspicion = Hideouts.drift(kindId, place, away)
	end
	rollFinds(player, data, Hideouts.awayRisk(away))
end

---------------------------------------------------------------------------------------------------
-- What the player can do
---------------------------------------------------------------------------------------------------



local function owned(player: Player, kindId: unknown): Hideouts.Hideout?
	local data = PlayerDataService.get(player)
	return if data and typeof(kindId) == "string" then data.hideouts.owned[kindId] else nil
end

function HideoutService.buy(player: Player, kindId: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local kind = Hideouts.kind(kindId)
	if not data or not kind then
		return false, "Bad request"
	end
	local id = kindId :: string
	if data.hideouts.owned[id] then
		return false, "You already own one"
	end
	if not lotOf(player, id) then
		return false, "Nothing like that is for sale here"
	end
	local locked = Unlocks.why(ProgressionService.rank(player).Id, kind.Rank)
	if locked then
		return false, locked
	end
	if not EconomyService.spend(player, "clean", kind.Price, "hideout") then
		return false, `You need {money(kind.Price)} in the bank`
	end
	data.hideouts.owned[id] = Hideouts.new()
	Analytics.event(player, "HideoutBought", kind.Price, { id })
	return true, nil
end

function HideoutService.sell(player: Player, kindId: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local place = owned(player, kindId)
	if not data or not place then
		return false, "You don't own that"
	end
	if place.stash.dirty + place.till + StashMoves.units(place.stash) > 0 then
		return false, "Empty it first"
	end
	if place.raidAt > 0 then
		return false, "Nobody's buying with the police on the way"
	end
	local id = kindId :: string
	local price = Hideouts.sellPrice(id, place)
	data.hideouts.owned[id] = nil
	if data.hideouts.home == id then
		data.hideouts.home = ""
	end
	if lots[player] then
		lots[player][id] = nil
	end
	if id == "compound" then
		Compounds.release(`p{player.UserId}`)
	end
	EconomyService.grant(player, "clean", price, "hideout")
	Analytics.event(player, "HideoutSold", price, { id })
	return true, nil
end

function HideoutService.upgrade(player: Player, kindId: unknown, upgradeId: unknown): (boolean, string?)
	local place = owned(player, kindId)
	if not place or typeof(upgradeId) ~= "string" then
		return false, "You don't own that"
	end
	local price = Hideouts.kind(kindId).Upgrades[upgradeId]
	if not price then
		return false, "Bad request"
	end
	if place.upgrades[upgradeId] then
		return false, "It has one already"
	end
	if not EconomyService.spend(player, "clean", price, "hideout") then
		return false, `You need {money(price)} in the bank`
	end
	place.upgrades[upgradeId] = true
	Analytics.event(player, "HideoutUpgrade", price, { kindId :: string, upgradeId })
	return true, nil
end

-- Where the player spawns: a hideout they own, or "" for their crash pad.
function HideoutService.setHome(player: Player, kindId: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	if not data or (kindId ~= "" and not owned(player, kindId)) then
		return false, "You don't own that"
	end
	data.hideouts.home = kindId :: string
	return true, nil
end

-- Moves everything in ("put") or out ("take") of a hideout's stash, at its door.
function HideoutService.stash(player: Player, kindId: string, action: "put" | "take"): (boolean, string)
	local place = owned(player, kindId)
	if not place then
		return false, "That isn't yours"
	end
	local door = lotOf(player, kindId)
	if distanceTo(player, door) > CFG.Reach then
		return false, "Get to your door first"
	end
	local text: string
	if action == "put" then
		local cash, slots = Hideouts.room(kindId, place)
		local _, line = StashMoves.put(player, place.stash, cash, slots)
		text = line
	else
		local _, line = StashMoves.take(player, place.stash)
		text = line
	end
	-- (once they're on their way, nobody's counting)
	if place.raidAt == 0 then
		local seen = Hideouts.visit(HeatService.getHeat(player), HeatService.isWanted(player), PoliceService.near((door :: BasePart).Position, CFG.PoliceReach))
		suspect(player, kindId, place, seen)
		if seen >= 5 and place.raidAt == 0 then
			text ..= " Somebody saw you."
		end
	end
	return true, text
end

-- Puts dirty cash in the office's till, at its door.
function HideoutService.fillTill(player: Player, amount: unknown): (boolean, string?)
	local place = owned(player, "office")
	if not place then
		return false, "You need an office first"
	end
	if typeof(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < FRONT.MinDrop or amount > 1e9 then
		return false, `Put in at least {money(FRONT.MinDrop)}`
	end
	if distanceTo(player, lotOf(player, "office")) > CFG.Reach then
		return false, "Bring the cash to your office"
	end
	if HeatService.isWanted(player) then
		return false, "Not with the police after you"
	end
	if place.raidAt > 0 then
		return false, "The police are on their way there"
	end
	local value = math.min(amount :: number, FRONT.Till - place.till)
	if value <= 0 then
		return false, "The till is full"
	end
	if not EconomyService.spend(player, "dirty", value, "front") then
		return false, "You don't have that much cash"
	end
	place.till += value
	Analytics.event(player, "FrontFilled", value, { place.pace })
	return true, nil
end

function HideoutService.setPace(player: Player, pace: unknown): (boolean, string?)
	local place = owned(player, "office")
	if not place or typeof(pace) ~= "string" or not (FRONT.Paces :: any)[pace] then
		return false, "Bad request"
	end
	place.pace = pace
	return true, nil
end

-- The staff swear the player was at the office: the strongest sighting on file is dropped.
function HideoutService.alibi(player: Player): (boolean, string?)
	local data = PlayerDataService.get(player)
	if not data or not owned(player, "office") then
		return false, "You need an office first"
	end
	local wait = data.hideouts.alibiAt + FRONT.AlibiCooldown - os.time()
	if wait > 0 then
		return false, `They can't do that again for {math.ceil(wait / 60)} minutes`
	end
	local best: any = nil
	for _, piece in data.evidence do
		if table.find(FRONT.AlibiKinds, piece.kind) and (not best or piece.strength > best.strength) then
			best = piece
		end
	end
	if not best then
		return false, "Nobody has seen you do anything"
	end
	if not EconomyService.spend(player, "clean", FRONT.AlibiPrice, "alibi") then
		return false, `You need {money(FRONT.AlibiPrice)} in the bank`
	end
	data.hideouts.alibiAt = os.time()
	EvidenceService.remove(player, function(piece)
		return piece == best
	end)
	Analytics.event(player, "Alibi", FRONT.AlibiPrice)
	return true, nil
end

-- Takes over the small stash at `spot`, standing at it.
function HideoutService.rentSpot(player: Player, spot: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local part = if typeof(spot) == "string" then spotPart(spot) else nil
	if not data or not part then
		return false, "Bad request"
	end
	if data.hideouts.caches[part.Name] then
		return false, "That's yours already"
	end
	if distanceTo(player, part) > CFG.Reach then
		return false, "You're too far from it"
	end
	local count = 0
	for _ in data.hideouts.caches do
		count += 1
	end
	if count >= CFG.MaxCaches then
		return false, `{CFG.MaxCaches} is as many as you can keep track of`
	end
	local kindId = part:GetAttribute("Kind") :: string
	local kind = (CFG.Caches :: any)[kindId]
	if not EconomyService.spend(player, "dirty", kind.Price, "stash") then
		return false, `You need {money(kind.Price)} in cash`
	end
	data.hideouts.caches[part.Name] = { kind = kindId, stash = StashMoves.empty() }
	Analytics.event(player, "StashRented", kind.Price, { kindId })
	return true, nil
end

function HideoutService.dropSpot(player: Player, spot: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local cache = if data and typeof(spot) == "string" then data.hideouts.caches[spot] else nil
	if not data or not cache then
		return false, "That isn't yours"
	end
	if cache.stash.dirty + StashMoves.units(cache.stash) > 0 then
		return false, "Empty it first"
	end
	data.hideouts.caches[spot :: string] = nil
	return true, nil
end

function HideoutService.useSpot(player: Player, spot: string, action: "put" | "take"): (boolean, string)
	local data = PlayerDataService.get(player)
	local cache = data and data.hideouts.caches[spot]
	if not cache then
		return false, "That isn't yours"
	end
	if distanceTo(player, spotPart(spot)) > CFG.Reach then
		return false, "You're too far from it"
	end
	local kind = (CFG.Caches :: any)[cache.kind]
	local text: string
	if action == "put" then
		local _, line = StashMoves.put(player, cache.stash, kind.Cash, kind.Slots)
		text = line
	else
		local _, line = StashMoves.take(player, cache.stash)
		text = line
	end
	return true, text
end

---------------------------------------------------------------------------------------------------
-- The phone's view
---------------------------------------------------------------------------------------------------

function HideoutService.view(player: Player): any
	local data = PlayerDataService.get(player)
	if not data then
		return nil
	end
	local H = data.hideouts
	local places = {}
	for _, id in CFG.Order do
		local kind = Hideouts.kind(id)
		local place = H.owned[id]
		local entry: any = { id = id, name = kind.Name, price = kind.Price, rank = kind.Rank, cash = kind.StashCash, slots = kind.StashSlots, owned = place ~= nil }
		if place then
			local door = lotOf(player, id)
			entry.cash, entry.slots = Hideouts.room(id, place)
			entry.where = displayName(door)
			entry.position = if door then door.Position else nil
			entry.near = distanceTo(player, door) <= CFG.Reach
			entry.dirty = place.stash.dirty
			entry.units = StashMoves.units(place.stash)
			entry.suspicion = place.suspicion
			entry.raidIn = if place.raidAt > 0 then math.max(0, place.raidAt - os.time()) else nil
			entry.home = H.home == id
			entry.sells = Hideouts.sellPrice(id, place)
			entry.upgrades = {}
			for _, upgradeId in CFG.UpgradeOrder do
				local upgrade = (CFG.Upgrades :: any)[upgradeId]
				table.insert(entry.upgrades, { id = upgradeId, name = upgrade.Name, text = upgrade.Text, price = kind.Upgrades[upgradeId], owned = place.upgrades[upgradeId] == true })
			end
			if kind.Front then
				entry.till = place.till
				entry.pace = place.pace
				entry.alibiIn = math.max(0, H.alibiAt + FRONT.AlibiCooldown - os.time())
			end
		end
		table.insert(places, entry)
	end
	local caches = {}
	for spot, cache in H.caches do
		local kind = (CFG.Caches :: any)[cache.kind]
		local part = spotPart(spot)
		table.insert(caches, {
			id = spot,
			name = if part then displayName(part) else kind.Name,
			position = if part then part.Position else nil,
			dirty = cache.stash.dirty,
			units = StashMoves.units(cache.stash),
			cash = kind.Cash,
			slots = kind.Slots,
		})
	end
	table.sort(caches, function(a, b)
		return a.name < b.name
	end)
	-- the free spot they're standing at, and the nearest one otherwise
	local nearest: BasePart? = nil
	local best = math.huge
	for _, part in CollectionService:GetTagged(Config.Tags.StashSpot) do
		if part:IsA("BasePart") and not H.caches[part.Name] then
			local distance = distanceTo(player, part)
			if distance < best then
				nearest, best = part, distance
			end
		end
	end
	local spot: any = nil
	if nearest then
		local kind = (CFG.Caches :: any)[nearest:GetAttribute("Kind") :: string]
		spot = { id = nearest.Name, name = displayName(nearest), kind = kind.Name, price = kind.Price, cash = kind.Cash, slots = kind.Slots, position = nearest.Position, near = best <= CFG.Reach }
	end
	return { places = places, caches = caches, maxCaches = CFG.MaxCaches, spot = spot, home = H.home }
end

---------------------------------------------------------------------------------------------------

local function addPrompts(part: BasePart, object: string, use: (Player, "put" | "take") -> string)
	for _, spec in { { action = "put" :: "put" | "take", text = "Stash", key = Enum.KeyCode.E, pad = Enum.KeyCode.ButtonX }, { action = "take" :: "put" | "take", text = "Empty stash", key = Enum.KeyCode.R, pad = Enum.KeyCode.ButtonY } } do
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = if spec.action == "put" then "StashPut" else "StashTake"
		prompt.ActionText = spec.text
		prompt.ObjectText = object
		prompt.KeyboardKeyCode = spec.key
		prompt.GamepadKeyCode = spec.pad
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, if spec.action == "put" then 0 else 72)
		prompt.Parent = part
		prompt.Triggered:Connect(function(player)
			notice:FireClient(player, "info", use(player, spec.action))
		end)
	end
end

local function setupDoor(part: BasePart)
	local kindId = part:GetAttribute("Kind") :: string
	local kind = Hideouts.kind(kindId)
	if not kind then
		return
	end
	addPrompts(part, displayName(part), function(player, action)
		if not owned(player, kindId) then
			return `This {string.lower(kind.Name)} is for sale in your phone's Hideouts app.`
		end
		local mine = lotOf(player, kindId)
		if mine ~= part and mine then
			return `Yours is {displayName(mine)}.`
		end
		local _, text = HideoutService.stash(player, kindId, action)
		return text
	end)
end

local function setupSpot(part: BasePart)
	addPrompts(part, displayName(part), function(player, action)
		local data = PlayerDataService.get(player)
		if not data or not data.hideouts.caches[part.Name] then
			return "Take this spot in your phone's Hideouts app to use it."
		end
		local _, text = HideoutService.useSpot(player, part.Name, action)
		return text
	end)
end

local function home(player: Player): CFrame?
	local data = PlayerDataService.get(player)
	if not data or data.hideouts.home == "" or not data.hideouts.owned[data.hideouts.home] then
		return nil
	end
	local door = lotOf(player, data.hideouts.home)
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

-- Brings the player's places up to date after `seconds` in the game.
local function step(player: Player, data: PlayerDataService.Data, seconds: number)
	for kindId, place in data.hideouts.owned do
		if place.raidAt > 0 then
			local left = place.raidAt - os.time()
			swarmed[player] = swarmed[player] or {}
			if left <= 0 then
				raid(player, kindId, place)
			elseif left <= CFG.SwarmLead and not swarmed[player][kindId] then
				swarmed[player][kindId] = true
				local door = lotOf(player, kindId)
				if door then
					task.spawn(PoliceService.swarm, door.Position, CFG.RaidCars, CFG.SwarmLead + 20)
				end
			end
		else
			place.suspicion = Hideouts.drift(kindId, place, seconds)
		end
	end
	rollFinds(player, data, seconds)
end

-- Runs the front businesses for `seconds`.
local function runFronts(player: Player, data: PlayerDataService.Data, seconds: number)
	for kindId, place in data.hideouts.owned do
		local kind = Hideouts.kind(kindId)
		if kind and kind.Front and place.till > 0 and place.raidAt == 0 then
			local clean, seen = Hideouts.launder(place, seconds)
			pay(player, clean)
			suspect(player, kindId, place, seen)
			if place.till == 0 then
				notice:FireClient(player, "info", "Your office's till is empty: it's all in the bank.")
			end
		end
	end
end

local ACTIONS: { [string]: (Player, unknown, unknown) -> (boolean, string?) } = {
	buy = HideoutService.buy,
	sell = HideoutService.sell,
	upgrade = HideoutService.upgrade,
	home = HideoutService.setHome,
	till = HideoutService.fillTill,
	pace = HideoutService.setPace,
	alibi = HideoutService.alibi :: any,
	rentSpot = HideoutService.rentSpot,
	dropSpot = HideoutService.dropSpot,
}

-- Who a player's gate opens for besides them (Main: the people they're working with).
function HideoutService.setFriends(list: (Player) -> { Player })
	friends = list
end

-- The door of the best place they own in this server, if they've got one.
function HideoutService.doorOf(player: Player): BasePart?
	local data = PlayerDataService.get(player)
	local best, price = nil :: string?, -1
	for kindId in if data then data.hideouts.owned else {} do
		local kind = Hideouts.kind(kindId)
		if kind and (kind.Price or 0) > price then
			best, price = kindId, kind.Price or 0
		end
	end
	return if best then lotOf(player, best) else nil
end

function HideoutService.init()
	for tag, setup in { [Config.Tags.HideoutDoor] = setupDoor, [Config.Tags.StashSpot] = setupSpot } do
		for _, part in CollectionService:GetTagged(tag) do
			if part:IsA("BasePart") then
				setup(part)
			end
		end
	end
	CrewService.setHome(home)
	Compounds.addSource(function()
		local list: { Compounds.Owner } = {}
		for _, player in Players:GetPlayers() do
			local data = PlayerDataService.get(player)
			local place = data and data.hideouts.owned.compound
			if place then
				table.insert(list, {
					id = `p{player.UserId}`,
					kind = "compound" :: "compound",
					name = player.DisplayName,
					vault = place.upgrades.vault == true,
					lookout = place.upgrades.lookout == true,
					raided = place.raidAt > 0 and place.raidAt - os.time() <= CFG.SwarmLead,
					players = if friends then friends(player) else { player },
				})
			end
		end
		return list
	end)
	PlayerDataService.onLoaded(function(player, data)
		local now = os.time()
		local away = if data.hideouts.at > 0 then math.max(0, now - data.hideouts.at) else 0
		data.hideouts.at = now
		-- (after the player can see a notice about it)
		task.wait(8)
		if PlayerDataService.get(player) == data and not paused then
			catchUp(player, data, away)
		end
	end)
	PlayerDataService.onLeft(function(player)
		lots[player] = nil
		swarmed[player] = nil
		lastAction[player] = nil
	end)
	JailService.onJailed(function(player)
		local data = PlayerDataService.get(player)
		if data then
			for kindId, place in data.hideouts.owned do
				suspect(player, kindId, place, CFG.JailAdd)
			end
		end
	end)

	Remotes.func("GetHideouts").OnServerInvoke = HideoutService.view
	Remotes.func("HideoutAction").OnServerInvoke = function(player: Player, action: unknown, arg: unknown, extra: unknown)
		local run = if typeof(action) == "string" then ACTIONS[action] else nil
		if not run then
			return false, "Bad request"
		end
		if player:GetAttribute("Jailed") then
			return false, "Not from a jail cell"
		end
		local clock = os.clock()
		if clock - (lastAction[player] or -math.huge) < ACTION_GAP then
			return false, "Slow down"
		end
		lastAction[player] = clock
		return run(player, arg, extra)
	end

	task.spawn(function()
		local sinceLaunder = 0
		while true do
			local waited = task.wait(CFG.TickSeconds)
			if paused then
				continue
			end
			sinceLaunder += waited
			local launder = sinceLaunder >= CFG.LaunderSeconds
			for _, player in Players:GetPlayers() do
				local data = PlayerDataService.get(player)
				if data then
					data.hideouts.at = os.time()
					step(player, data, waited)
					if launder then
						runFronts(player, data, sinceLaunder)
					end
				end
			end
			if launder then
				sinceLaunder = 0
			end
		end
	end)
end

-- Test hooks.
function HideoutService.debugPause(value: boolean)
	paused = value
end

function HideoutService.debugStep(player: Player, seconds: number)
	local data = PlayerDataService.get(player)
	if data then
		step(player, data, seconds)
		runFronts(player, data, seconds)
	end
end

function HideoutService.debugAway(player: Player, seconds: number)
	local data = PlayerDataService.get(player)
	if data then
		catchUp(player, data, seconds)
	end
end

function HideoutService.debugFound(player: Player, spot: string)
	local data = PlayerDataService.get(player)
	local cache = data and data.hideouts.caches[spot]
	if cache then
		found(player, spot, cache)
	end
end

function HideoutService.debugLot(player: Player, kindId: string): BasePart?
	return lotOf(player, kindId)
end

return HideoutService
