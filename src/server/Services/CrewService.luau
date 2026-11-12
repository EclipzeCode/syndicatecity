--!strict
-- v0.4 M5 solo life (rules in Jobs/Crew, numbers in Config.Crew; the phone's Crew app):
--
-- Crash pads: a motel room or a downtown apartment the player rents from the phone, in clean or
-- dirty cash. While it's rented they spawn at its door, and the door keeps a stash (dirty cash,
-- goods and black-market gear) that an arrest doesn't touch. Dirty rent leaves a trail: evidence
-- when it's paid, and an arrest may end in a raid that empties the stash.
--
-- Perks: earned for good from reputation across several syndicates (checked every few
-- seconds); the effects live where they act (JobService, EvidenceService).
--
-- Lieutenants: a syndicate the player is close to offers a position; the player accepts or
-- quits from the phone (JobService applies the pay bonus and the rival penalty).
--
-- The Perks attribute ("trusted,ghost") and Lieutenant attribute (syndicate id) mirror the save
-- for the phone; CrashPad and CrashPadUntil mirror the rented pad.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Crew = require(script.Parent.Parent.Jobs.Crew)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local Analytics = require(script.Parent.Parent.Analytics)
local PlayerDataService = require(script.Parent.PlayerDataService)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local GoodsService = require(script.Parent.GoodsService)
local ReputationService = require(script.Parent.ReputationService)
local ProgressionService = require(script.Parent.ProgressionService)
local JailService = require(script.Parent.JailService)

local CFG = Config.Crew

local CrewService = {}

local notice = Remotes.event("Notice")
local rng = Random.new()
-- the tests decide the next raid roll
local raidOverride: { [Player]: boolean } = {}
-- offers the player turned down this session
local declined: { [Player]: { [string]: boolean } } = {}

local function door(placeId: string): BasePart?
	for _, part in CollectionService:GetTagged(Config.Tags.CrashPad) do
		if part:IsA("BasePart") and part.Name == placeId then
			return part
		end
	end
	return nil
end

local function mirror(player: Player)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	local pad = data.crashPad
	local rented = Crew.rented(pad, os.time())
	player:SetAttribute("CrashPad", if rented then pad.place else nil)
	player:SetAttribute("CrashPadUntil", if rented then pad.paidUntil else nil)
	local perks = {}
	for _, perk in CFG.Perks do
		if data.perks[perk.Id] then
			table.insert(perks, perk.Id)
		end
	end
	player:SetAttribute("Perks", table.concat(perks, ","))
	player:SetAttribute("Lieutenant", if data.lieutenant ~= "" then data.lieutenant else nil)
end

-- Whether the player has earned the perk `id`.
function CrewService.hasPerk(player: Player, id: string): boolean
	local data = PlayerDataService.get(player)
	return data ~= nil and data.perks[id] == true
end

-- The syndicate the player is sworn to as a lieutenant ("" for none).
function CrewService.sworn(player: Player): string
	local data = PlayerDataService.get(player)
	return if data then data.lieutenant else ""
end

-- Hands out any perks the player's reputation has reached. Returns the new ones.
function CrewService.checkPerks(player: Player): { Crew.Perk }
	local data = PlayerDataService.get(player)
	if not data then
		return {}
	end
	local new = Crew.newPerks(data.reputation, data.perks)
	for _, perk in new do
		data.perks[perk.Id] = true
		notice:FireClient(player, "perk", `{perk.Name}: open the Crew app to see what it does.`)
		Analytics.event(player, "perk", 1, { perk.Id })
	end
	if #new > 0 then
		mirror(player)
	end
	return new
end

---------------------------------------------------------------------------------------------------
-- Crash pads
---------------------------------------------------------------------------------------------------

-- Pays a period of rent on `placeId` in `currency` ("clean" or "dirty"). Moving to another place
-- takes the stash along. Returns ok, or false and why not.
function CrewService.rent(player: Player, placeId: unknown, currency: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	if typeof(placeId) ~= "string" or not Crew.place(placeId) or (currency ~= "clean" and currency ~= "dirty") then
		return false, "Bad request"
	end
	if JailService.isJailed(player) then
		return false, "Not from a jail cell"
	end
	local place = Crew.place(placeId) :: any
	-- a smaller place can't hold a bigger stash
	if data.crashPad.place ~= placeId then
		local cash, slots = data.crashPad.stash.dirty, Crew.units(data.crashPad.stash)
		if cash > place.StashCash or slots > place.StashSlots then
			return false, `Your stash won't fit in the {string.lower(place.Name)}. Empty it first.`
		end
	end
	if not EconomyService.spend(player, currency :: any, place.Rent, "rent") then
		return false, `You need ${place.Rent} {if currency == "dirty" then "in cash" else "in the bank"}`
	end
	local dirty = currency == "dirty"
	Crew.payRent(data.crashPad, placeId, os.time(), dirty)
	if dirty then
		-- cash in an envelope: the landlord remembers, and so does the file
		EvidenceService.record(player, "rent", Config.Evidence.Strength.DirtyRent, { source = "rent" })
	end
	Analytics.event(player, "rent", place.Rent, { placeId, currency :: string })
	mirror(player)
	return true, nil
end

-- Where the player stands when they spawn at their pad: just outside its door.
function CrewService.spawnCFrame(placeId: string): CFrame?
	local part = door(placeId)
	if not part then
		return nil
	end
	local out = part.CFrame.LookVector
	local at = part.Position + out * 5 + Vector3.new(0, 3, 0)
	return CFrame.lookAt(at, at + out)
end

-- Moves everything the player carries that fits into the stash ("put") or everything in the
-- stash back onto them ("take"). They have to be at their pad's door. Returns ok and a summary,
-- or false and why not.
function CrewService.stash(player: Player, action: unknown): (boolean, string)
	local data = PlayerDataService.get(player)
	if not data or (action ~= "put" and action ~= "take") then
		return false, "Bad request"
	end
	local pad = data.crashPad
	if not Crew.rented(pad, os.time()) then
		return false, "You don't rent a place"
	end
	local part = door(pad.place)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not part or not root or (root.Position - part.Position).Magnitude > CFG.StashReach then
		return false, "Get to your door first"
	end
	local stash = pad.stash
	if action == "put" then
		local cashRoom, slots = Crew.room(stash, pad.place)
		local cash = math.min(cashRoom, EconomyService.balance(player, "dirty"))
		if cash > 0 then
			EconomyService.take(player, "dirty", cash, "stash")
			stash.dirty += cash
		end
		local units = 0
		for key, count in table.clone(data.goods) do
			local n = GoodsService.take(player, key, math.min(count, slots - units))
			if n > 0 then
				stash.goods[key] = (stash.goods[key] or 0) + n
				units += n
			end
		end
		for key, count in table.clone(data.inventory) do
			local n = math.min(count, slots - units)
			if n > 0 then
				data.inventory[key] = if count - n > 0 then count - n else nil
				stash.items[key] = (stash.items[key] or 0) + n
				units += n
			end
		end
		Analytics.event(player, "stash", cash, { "put" })
		return true, `Stashed {if cash > 0 then "$" .. cash else "no cash"} and {units} {if units == 1 then "thing" else "things"}.`
	end
	local cash = stash.dirty
	if cash > 0 then
		EconomyService.grant(player, "dirty", cash, "stash")
	end
	local units = 0
	for key, count in stash.goods do
		GoodsService.add(player, key, count)
		units += count
	end
	for key, count in stash.items do
		data.inventory[key] = (data.inventory[key] or 0) + count
		units += count
	end
	pad.stash = { dirty = 0, items = {}, goods = {} }
	Analytics.event(player, "stash", cash, { "take" })
	return true, `Took {if cash > 0 then "$" .. cash else "no cash"} and {units} {if units == 1 then "thing" else "things"}.`
end

-- An arrest: if the landlord talks (the dirty rent they remember), the police raid the pad and
-- take everything in the stash. Returns whether there was a raid.
local function onJailed(player: Player): boolean
	local data = PlayerDataService.get(player)
	if not data or data.crashPad.place == "" then
		return false
	end
	local pad = data.crashPad
	local override = raidOverride[player]
	raidOverride[player] = nil
	local raided = if override ~= nil then override else rng:NextNumber() < Crew.raidChance(pad)
	if not raided then
		return false
	end
	local lost = pad.stash.dirty
	pad.stash = { dirty = 0, items = {}, goods = {} }
	pad.dirtyRent = 0
	Analytics.event(player, "raid", lost)
	notice:FireClient(player, "raid", `Your landlord talked. The police raided your place and took the stash{if lost > 0 then " ($" .. lost .. ")" else ""}.`)
	return true
end

---------------------------------------------------------------------------------------------------
-- Lieutenants
---------------------------------------------------------------------------------------------------

-- Swears the player to `syndicateId` ("accept"), or quits the position they hold ("quit").
function CrewService.lieutenant(player: Player, action: unknown, syndicateId: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	if action == "quit" then
		if data.lieutenant == "" then
			return false, "You're not anyone's lieutenant"
		end
		local was = data.lieutenant
		data.lieutenant = ""
		ReputationService.add(player, was, CFG.Lieutenant.QuitRep)
		Analytics.event(player, "lieutenant", 0, { was, "quit" })
		mirror(player)
		return true, nil
	end
	if typeof(syndicateId) ~= "string" then
		return false, "Bad request"
	end
	if action == "decline" then
		declined[player] = declined[player] or {}
		;(declined[player] :: any)[syndicateId] = true
		return true, nil
	end
	if action ~= "accept" then
		return false, "Bad request"
	end
	local offers = Crew.offers(data.reputation, ProgressionService.rank(player).Id, data.lieutenant)
	if not table.find(offers, syndicateId) then
		return false, "That offer isn't on the table"
	end
	data.lieutenant = syndicateId
	Analytics.event(player, "lieutenant", 1, { syndicateId, "sworn" })
	mirror(player)
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- The phone's view
---------------------------------------------------------------------------------------------------

function CrewService.view(player: Player): any
	local data = PlayerDataService.get(player)
	if not data then
		return nil
	end
	local now = os.time()
	local pad = data.crashPad
	local rented = Crew.rented(pad, now)
	local places = {}
	for id, place in CFG.CrashPads :: any do
		table.insert(places, { id = id, name = place.Name, rent = place.Rent, cash = place.StashCash, slots = place.StashSlots })
	end
	table.sort(places, function(a, b)
		return a.rent < b.rent
	end)
	local perks = {}
	for _, perk in CFG.Perks do
		table.insert(perks, {
			id = perk.Id,
			name = perk.Name,
			earned = data.perks[perk.Id] == true,
			need = `{perk.Reputation} rep with {perk.Syndicates} syndicates`,
			have = Crew.standing(data.reputation, perk.Reputation),
			of = perk.Syndicates,
		})
	end
	local offers = {}
	for _, id in Crew.offers(data.reputation, ProgressionService.rank(player).Id, data.lieutenant) do
		local syndicate = Syndicates.get(id)
		if syndicate and not (declined[player] and (declined[player] :: any)[id]) then
			table.insert(offers, { id = id, name = syndicate.name, color = syndicate.color })
		end
	end
	local sworn = Syndicates.get(data.lieutenant)
	return {
		pad = if rented
			then {
				place = pad.place,
				name = (Crew.place(pad.place) :: any).Name,
				left = pad.paidUntil - now,
				dirty = pad.stash.dirty,
				units = Crew.units(pad.stash),
				cash = (Crew.place(pad.place) :: any).StashCash,
				slots = (Crew.place(pad.place) :: any).StashSlots,
				raid = Crew.raidChance(pad),
			}
			else nil,
		places = places,
		perks = perks,
		sworn = if sworn then { id = sworn.id, name = sworn.name, color = sworn.color } else nil,
		offers = offers,
		lieutenantRank = CFG.Lieutenant.Rank,
		lieutenantRep = CFG.Lieutenant.Reputation,
	}
end

---------------------------------------------------------------------------------------------------

local function setupDoor(part: BasePart)
	for _, spec in { { action = "put", text = "Stash", key = Enum.KeyCode.E }, { action = "take", text = "Empty stash", key = Enum.KeyCode.R } } do
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = if spec.action == "put" then "StashPut" else "StashTake"
		prompt.ActionText = spec.text
		prompt.ObjectText = (part:GetAttribute("DisplayName") :: string?) or "Crash pad"
		prompt.KeyboardKeyCode = spec.key
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, if spec.action == "put" then 0 else 72)
		prompt.Parent = part
		prompt.Triggered:Connect(function(player)
			local data = PlayerDataService.get(player)
			if not data or data.crashPad.place ~= part.Name or not Crew.rented(data.crashPad, os.time()) then
				notice:FireClient(player, "info", `Rent the {string.lower((part:GetAttribute("DisplayName") :: string?) or "place")} in your phone's Crew app first.`)
				return
			end
			local _, text = CrewService.stash(player, spec.action)
			notice:FireClient(player, "info", text)
		end)
	end
end

local function onCharacter(player: Player)
	-- the character starts at the spawn; then out to the pad, unless they're going to jail
	task.wait(0.15)
	local data = PlayerDataService.get(player)
	if not data or player:GetAttribute("Jailed") or JailService.isJailed(player) or not Crew.rented(data.crashPad, os.time()) then
		return
	end
	local at = CrewService.spawnCFrame(data.crashPad.place)
	local character = player.Character
	if at and character then
		character:PivotTo(at)
	end
end

function CrewService.init()
	for _, part in CollectionService:GetTagged(Config.Tags.CrashPad) do
		if part:IsA("BasePart") then
			setupDoor(part)
		end
	end
	PlayerDataService.onLoaded(function(player)
		CrewService.checkPerks(player)
		mirror(player)
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		declined[player] = nil
		raidOverride[player] = nil
	end)
	JailService.onJailed(onJailed)

	Remotes.func("GetCrew").OnServerInvoke = CrewService.view
	Remotes.func("CrewAction").OnServerInvoke = function(player: Player, action: unknown, arg: unknown, extra: unknown)
		if action == "rent" then
			return CrewService.rent(player, arg, extra)
		elseif action == "accept" or action == "decline" or action == "quit" then
			return CrewService.lieutenant(player, action, arg)
		end
		return false, "Bad request"
	end

	-- perks follow reputation; rent runs out
	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in Players:GetPlayers() do
				CrewService.checkPerks(player)
				mirror(player)
			end
		end
	end)
end

-- Test hooks.
function CrewService.debugRaid(player: Player, raided: boolean?)
	raidOverride[player] = raided
end

function CrewService.debugJailed(player: Player): boolean
	return onJailed(player)
end

function CrewService.debugCharacter(player: Player)
	onCharacter(player)
end

return CrewService
