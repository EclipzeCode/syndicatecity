--!strict
-- Player saves, kept with ProfileStore (Packages/ProfileStore). Profiles are session-locked, so two
-- servers can never hold the same save, and autosave every few minutes and when the player leaves.
-- Money only changes through EconomyService; other services read and write the rest of the
-- profile through get().
--
-- Studio playtests use ProfileStore's in-memory mock store (Config.Data.StudioUsesRealSaves), so
-- testing never touches real saves and every playtest starts fresh.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)
local ProfileStore = require(script.Parent.Parent.Packages.ProfileStore)
local Casino = require(ReplicatedStorage.Shared.Casino)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Tales = require(ReplicatedStorage.Shared.Tales)
local PhoneStyles = require(ReplicatedStorage.Shared.PhoneStyles)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local Fronts = require(script.Parent.Parent.Jobs.Fronts)
local Progression = require(script.Parent.Parent.Jobs.Progression)
local Tips = require(script.Parent.Parent.Tips)

-- Bump SCHEMA and add a step to migrate() whenever a field changes meaning; new fields only need
-- adding to TEMPLATE (Reconcile fills them in).
local SCHEMA = 6

export type Deposit = { at: number, amount: number, flagged: boolean }
-- `count` of item `item`, waiting with the vendor at `vendor` (a VendorSpot part's name)
-- `paid`: what the player paid for it all (older saves don't have it)
export type Order = { item: string, count: number, vendor: string, at: number, paid: number? }
-- one skim from a syndicate's cargo: when (os.time()), how many units were kept back, what they
-- were worth, and whether the collector noticed
export type Skim = { at: number, units: number, value: number, caught: boolean }
-- a syndicate's grudge against the player: how far up the retaliation ladder they are (0: no
-- grudge), the grudge score that fades over time, when it was last touched (os.time()), recent
-- skims (oldest first, capped), the bounty on the player's head, and whether they're banned for good
export type Grudge = {
	level: number,
	score: number,
	at: number,
	skims: { Skim },
	bounty: number,
	banned: boolean,
	-- os.time() the last hit squad or bounty hunters went after the player (nil: never)
	squadAt: number?,
}
-- the player's crash pad: the place rented ("" for none; a CrashPad tag's name), when the rent
-- runs out (os.time()), the dirty cash ever paid in rent (it leaves a trail), and the stash that
-- survives arrest
export type CrashPad = {
	place: string,
	paidUntil: number,
	dirtyRent: number,
	stash: { dirty: number, items: { [string]: number }, goods: { [string]: number } },
}
-- the player's own history with one black-market vendor: orders collected, and how many came up
-- short, were duds, or weren't there at all; `at` is the last order's os.time()
export type VendorRecord = {
	orders: number,
	shorted: number,
	duds: number,
	noShows: number,
	-- times they took the money and ran (the scammer; older saves don't have it)
	scams: number?,
	at: number,
}

export type Stash = { dirty: number, items: { [string]: number }, goods: { [string]: number } }
-- a hideout the player owns (HideoutService): suspicion (0 to 100), os.time() of the raid on its
-- way (0: none), and an office's till and pace
export type Hideout = {
	upgrades: { [string]: boolean },
	stash: Stash,
	suspicion: number,
	raidAt: number,
	till: number,
	pace: string,
}
export type Hideouts = {
	-- Config.Hideouts.Kinds key -> the place
	owned: { [string]: Hideout },
	-- which one they spawn at ("" for the crash pad, or the motel lot)
	home: string,
	-- StashSpot name -> the small stash kept there
	caches: { [string]: { kind: string, stash: Stash } },
	-- os.time() these were last brought up to date, and of the last alibi
	at: number,
	alibiAt: number,
}

export type Data = {
	schema: number,
	-- carried on the player: contract payouts, fence sales; bust fines take a share of it
	dirtyCash: number,
	-- in the bank: safe from the police
	cleanCash: number,
	-- item id -> count (black market gear)
	inventory: { [string]: number },
	-- stolen goods from item payments, for the fence: Market/Goods key -> count
	goods: { [string]: number },
	-- syndicate id -> reputation score
	reputation: { [string]: number },
	-- syndicate id -> what the player owes them (abandoned paid-upfront jobs)
	debts: { [string]: number },
	-- recent bank deposits, oldest first; flagged ones become evidence in v0.3
	deposits: { Deposit },
	-- cars bought at the dealership (type -> true; free ones aren't listed), and the paint the
	-- player picked (an index into Palette.CarColors; 0 for the default)
	cars: { [string]: boolean },
	paint: number,
	-- car type -> its own paint, if it's been painted since that was done a car at a time
	paints: { [string]: number },
	-- looks bought (Shared/Looks id -> true), and what each type of car has on (car type -> slot ->
	-- look id): LooksService
	looks: { [string]: boolean },
	worn: { [string]: { [string]: string } },
	-- what each one's plate says, as typed (vehicle type -> words): only ever shown through the filter
	plates: { [string]: string },
	-- gun finishes bought (Shared/GunFinishes id -> true), and which each gun has on (Shared/Weapons id
	-- -> finish id): GunShopService. `carried`: the guns they've picked to have on them (Shared/GunCarry;
	-- nil until they pick)
	guns: { finishes: { [string]: boolean }, worn: { [string]: string }, carried: { string }? },
	-- the investigation file (EvidenceService): its pieces, and os.time() when it was last faded
	-- (what it fades by while the player is away is worked out from that when they come back)
	evidence: { Evidence.Piece },
	evidenceAt: number,
	-- recent jobs, for spotting a player who keeps using the same car or places (EvidenceService)
	runs: { Evidence.Run },
	-- fuel left in the player's last car of each type (VehicleService)
	fuel: { [string]: number },
	-- black-market orders paid for but not collected yet (MarketService)
	orders: { Order },
	-- when the player's bent cop's retainer runs out (os.time(); 0 for none: InsiderService)
	insiderUntil: number,
	-- how the player has set up their phone (SettingsService)
	phone: PhoneStyles.Settings,
	-- car type -> the illegal mods fitted to it (DealershipService): { boost = true }
	mods: { [string]: { [string]: boolean } },
	-- v0.6 boats and planes that were wrecked and need repairing before they go out again
	wrecked: { [string]: boolean },
	-- seconds of jail the player still owes (online time; InterrogationService hands it out,
	-- the jail serves it), and how many times they've been sentenced
	sentence: number,
	convictions: number,
	-- online seconds left until the search for a jail escapee is called off (0: not on the run;
	-- JailService). While it runs, the sentence above is still owed
	escaped: number,
	-- whether this account's one-time testers' bankroll has been paid into it (live servers only;
	-- Config.Debug.TestBankroll)
	bankrollGranted: boolean,
	-- v0.4 solo progression (ProgressionService): Street Rep from every job, and the highest
	-- smuggler rank ever reached (a Config.Progression.Ranks id; ranks are never taken away)
	streetRep: number,
	rank: string,
	-- contracts delivered, ever (the leaderboard)
	contractsDone: number,
	-- syndicate id -> what that syndicate holds against the player for skimming (v0.4 M1-M2)
	grudges: { [string]: Grudge },
	-- when they last emptied each rival's stash in Slackwater, os.time() (RivalYardService)
	yards: { [string]: number },
	-- the rented motel room or apartment the player spawns at, with its stash (v0.4 M5)
	crashPad: CrashPad,
	-- the hideouts, front business and small stashes (HideoutService)
	hideouts: Hideouts,
	-- the player syndicate they're in (OutfitService; "" for none), and whether they spawn at its
	-- headquarters. The syndicate itself is saved on its own (OutfitStore) and has the last word
	outfit: { id: string, spawn: boolean },
	-- the business they own, if any (FrontService)
	front: Fronts.Front,
	-- the story, the hands they've hired and the ducks they've found (StoryService, HandService, DuckService)
	story: Missions.State,
	-- the tales: how far along each is, and what they've found in it (StoryService)
	tales: Tales.State,
	-- trips left on each smuggling route they've paid for (RouteService), and how far along they are with
	-- the casino (CasinoService)
	routes: { [string]: number },
	casino: Casino.State,
	-- perk id -> true for the perks the player has earned (v0.4 M5), and the syndicate they've
	-- sworn to as a lieutenant ("" for none)
	perks: { [string]: boolean },
	lieutenant: string,
	-- VendorSpot name -> how the player's orders with that vendor have gone (v0.4 M3)
	vendorTrust: { [string]: VendorRecord },
	-- the guided first job (GuideService): "" until it's finished ("done") or skipped ("skipped")
	guide: string,
	-- tip id -> true for the first-time tips the player has had (TipService)
	tips: { [string]: boolean },
	-- the hot streak (StreakService): deliveries in a row, and the pot still to collect
	streak: { count: number, pot: number },
	-- street races and stunts (RaceService, StuntService): best time per route in tenths of a second,
	-- best on each stunt (Shared/Street key), and which targets have paid out
	street: { races: { [string]: number }, stunts: { [string]: number }, paid: { [string]: boolean }, wins: number },
	-- best scores at the Backlot (ArcadeService): darts, getaway, stack
	games: { [string]: number },
	-- personal bests (BestsService): best time per route (Shared/Bests key -> tenths of a second),
	-- the routes driven last, newest first, the biggest payout, the longest streak, and the
	-- fastest escape from a rival chase (tenths; 0 for none yet)
	bests: { routes: { [string]: number }, recent: { string }, payout: number, streak: number, escape: number },
	-- clean money wired to and from other players on `day` (days since 1970, UTC), for the daily
	-- caps (BankService)
	wires: { day: number, sent: number, received: number },
	-- how many times knocking out each player (by user id) has paid on `day` (PvpService)
	pvpPaid: { day: number, counts: { [string]: number } },
	-- feats (Shared/Feats, FeatService): how far along each is, when the finished ones were done
	-- (os.time()), the title being worn and the one pinned ("" for none)
	feats: Feats.State,
}

local TEMPLATE: Data = {
	schema = SCHEMA,
	dirtyCash = 0,
	cleanCash = 0,
	inventory = {},
	goods = {},
	reputation = {},
	debts = {},
	deposits = {},
	cars = {},
	paint = 0,
	paints = {},
	looks = {},
	worn = {},
	plates = {},
	guns = { finishes = {}, worn = {} },
	evidence = {},
	evidenceAt = 0,
	runs = {},
	fuel = {},
	orders = {},
	insiderUntil = 0,
	phone = PhoneStyles.defaults(),
	mods = {},
	wrecked = {},
	sentence = 0,
	convictions = 0,
	escaped = 0,
	bankrollGranted = false,
	streetRep = 0,
	rank = "courier",
	contractsDone = 0,
	grudges = {},
	yards = {},
	crashPad = { place = "", paidUntil = 0, dirtyRent = 0, stash = { dirty = 0, items = {}, goods = {} } },
	hideouts = { owned = {}, home = "", caches = {}, at = 0, alibiAt = 0 },
	outfit = { id = "", spawn = true },
	front = Fronts.new(),
	story = Missions.new(),
	tales = Tales.new(),
	routes = {},
	casino = Casino.new(),
	perks = {},
	lieutenant = "",
	vendorTrust = {},
	guide = "",
	tips = {},
	streak = { count = 0, pot = 0 },
	games = {},
	street = { races = {}, stunts = {}, paid = {}, wins = 0 },
	bests = { routes = {}, recent = {}, payout = 0, streak = 0, escape = 0 },
	wires = { day = 0, sent = 0, received = 0 },
	pvpPaid = { day = 0, counts = {} },
	feats = Feats.new(),
}

type Profile = {
	Data: Data,
	OnSessionEnd: { Connect: (self: any, () -> ()) -> any },
	Reconcile: (self: Profile) -> (),
	EndSession: (self: Profile) -> (),
	AddUserId: (self: Profile, userId: number) -> (),
	IsActive: (self: Profile) -> boolean,
}

local PlayerDataService = {}

local profiles: { [Player]: Profile } = {}
local loadedCallbacks: { (Player, Data) -> () } = {}
local leavingCallbacks: { (Player, Data) -> () } = {}
local leftCallbacks: { (Player) -> () } = {}

local useMock = RunService:IsStudio() and not Config.Data.StudioUsesRealSaves
-- the tests switch the testers' bankroll off while they run (debugPauseBankroll)
local bankrollPaused = false
local baseStore = (ProfileStore :: any).New(Config.Data.StoreName, TEMPLATE)
local store = if useMock then baseStore.Mock else baseStore

local function migrate(data: Data)
	if data.schema < 2 then
		-- v0.3: deposits the bank flagged before evidence existed go into the file, faded at the
		-- offline rate for the time since they were made
		local now = os.time()
		for _, deposit in data.deposits do
			if deposit.flagged then
				local strength = Evidence.depositStrength(deposit.amount, Config.Evidence.Strength)
				Evidence.insert(data.evidence, {
					kind = "deposit",
					strength = Evidence.fade(strength, now - deposit.at, Config.Evidence.OfflineHalfLife),
					createdAt = deposit.at,
					place = "Island Savings Bank",
				}, Config.Evidence.MaxPieces)
			end
		end
		Evidence.fadeAll(data.evidence, 0, Config.Evidence.OfflineHalfLife, Config.Evidence.DropBelow)
		data.evidenceAt = now
	end
	if data.schema < 3 and data.phone then
		-- v0.3: the phone's default wallpaper and case changed (White and Black, now first)
		PhoneStyles.migrate(data.phone)
	end
	if data.schema < 4 then
		-- v0.4: Street Rep starts from the reputation already earned, and anyone who had worked a
		-- job before keeps doing car jobs (Runner) instead of starting over on foot
		-- (Reconcile has filled in any missing fields on a real save; the tests' saves may lack them)
		local reputation = data.reputation or {}
		local worked = #(data.runs or {}) > 0 or (data.convictions or 0) > 0
		for _, score in reputation do
			worked = worked or score ~= 0
		end
		data.streetRep = math.max(data.streetRep or 0, Progression.seed(reputation))
		if worked then
			data.rank = Progression.higher(data.rank, Config.Progression.VeteranRank)
		end
		data.rank = Progression.current(data.streetRep, data.rank).Id
	end
	if data.schema < 5 then
		-- the guided first job is for newcomers: anyone who has ever worked a job has had theirs
		local played = (data.contractsDone or 0) > 0 or (data.streetRep or 0) > 0 or #(data.runs or {}) > 0 or (data.convictions or 0) > 0
		data.guide = if played then "done" else ""
	end
	if data.schema < 6 then
		-- the first-time tips are for people still finding their feet
		data.tips = {}
		if Tips.isVeteran(data.contractsDone or 0, data.streetRep or 0, data.convictions or 0) then
			for _, tip in Tips.List do
				data.tips[tip.id] = true
			end
		end
	end
	data.schema = SCHEMA
end

-- The testers' bankroll (Config.Debug.TestBankroll), paid into `data` as it loads for the account
-- `userId`: in a live server once, into the real save (it remembers); in Studio, whose saves
-- start fresh every playtest, every time (unless the tests have paused it). Returns whether it
-- paid.
local function payBankroll(data: Data, userId: number, live: boolean): boolean
	local bankroll = Config.Debug.TestBankroll
	if not table.find(bankroll.UserIds, userId) then
		return false
	end
	if (live and data.bankrollGranted) or (not live and bankrollPaused) then
		return false
	end
	data.dirtyCash = math.max(data.dirtyCash, bankroll.Amount)
	data.cleanCash = math.max(data.cleanCash, bankroll.Amount)
	data.bankrollGranted = data.bankrollGranted or live
	return true
end

-- payBankroll on a save of the tests' own, as if in a live server (`live`) or in Studio. Tests only.
function PlayerDataService.debugPayBankroll(data: Data, userId: number, live: boolean): boolean
	return payBankroll(data, userId, live)
end

-- Stops (or restarts) topping up the testers' bankroll when a save loads. Tests only.
function PlayerDataService.debugPauseBankroll(paused: boolean)
	bankrollPaused = paused
end

-- Runs the save migrations on `data` as if it had just loaded. Tests only.
function PlayerDataService.debugMigrate(data: Data)
	migrate(data)
end

local function load(player: Player)
	local profile = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	}) :: Profile?
	if not profile then
		-- another server held the save for too long, or the DataStore is down
		if player.Parent == Players then
			player:Kick("Your save couldn't be loaded. Please rejoin in a minute.")
		end
		return
	end
	profile:AddUserId(player.UserId)
	profile:Reconcile()
	migrate(profile.Data)
	payBankroll(profile.Data, player.UserId, not RunService:IsStudio())
	profile.OnSessionEnd:Connect(function()
		-- sessions this server ends itself are let go of first; anything else was taken over
		if profiles[player] ~= profile then
			return
		end
		profiles[player] = nil
		if player.Parent == Players then
			player:Kick("Your save was opened on another server. Please rejoin.")
		end
	end)
	if player.Parent ~= Players then
		-- left while the save was loading
		profile:EndSession()
		return
	end
	profiles[player] = profile
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile.Data)
	end
	player:SetAttribute("DataLoaded", true)
end

-- The player's save, or nil until it has loaded (and after they leave). Changes to the table
-- are saved; don't hold on to it across yields without calling get() again.
function PlayerDataService.get(player: Player): Data?
	local profile = profiles[player]
	return if profile and profile:IsActive() then profile.Data else nil
end

-- A copy of someone's save to read, whichever server they're in or if they're offline; nil if they
-- have never played. Nothing done to it is saved. Yields; errors if it can't be read in time.
function PlayerDataService.peek(userId: number): Data?
	local done, save = false, nil :: Profile?
	local reading = task.spawn(function()
		save = store:GetAsync(`Player_{userId}`)
		done = true
	end)
	-- (the store keeps trying for as long as it can't be reached)
	local started = os.clock()
	while not done do
		if os.clock() - started > 10 then
			pcall(task.cancel, reading)
			error("the save couldn't be read", 0)
		end
		task.wait(0.1)
	end
	if not save then
		return nil
	end
	save:Reconcile()
	migrate(save.Data)
	return save.Data
end

-- Runs `callback` for every player whose save loads, including ones already loaded.
function PlayerDataService.onLoaded(callback: (Player, Data) -> ())
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile.Data)
	end
end

-- Runs `callback` when a player leaves, before their save is written for the last time, so
-- what it changes in the save (an abandoned job's reputation loss) still counts.
function PlayerDataService.onLeaving(callback: (Player, Data) -> ())
	table.insert(leavingCallbacks, callback)
end

-- Runs `callback` once a player has left and everything in onLeaving is done: where a service
-- forgets them. Use this, not Players.PlayerRemoving: Roblox runs the newest connection first, so
-- a service would forget them before the onLeaving callbacks could ask it anything.
function PlayerDataService.onLeft(callback: (Player) -> ())
	table.insert(leftCallbacks, callback)
end

-- Ends a player's session and starts it again, as if they had rejoined. Tests only.
function PlayerDataService.debugReload(player: Player): Data?
	local profile = profiles[player]
	if profile then
		profiles[player] = nil
		profile:EndSession()
	end
	player:SetAttribute("DataLoaded", nil)
	load(player)
	return PlayerDataService.get(player)
end

function PlayerDataService.isMock(): boolean
	return useMock
end

function PlayerDataService.init()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			for _, callback in leavingCallbacks do
				local ok, err = pcall(callback, player, profile.Data)
				if not ok then
					warn("[PlayerDataService] leaving callback failed:", err)
				end
			end
		end
		for _, callback in leftCallbacks do
			task.spawn(callback, player)
		end
		if profile then
			profiles[player] = nil
			profile:EndSession()
		end
	end)
end

return PlayerDataService
