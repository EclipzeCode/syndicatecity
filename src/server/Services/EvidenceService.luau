--!strict
-- Each player's investigation file: the long-term layer under heat. Heat is what the police are
-- paying attention to right now; evidence is what they can prove later. Every piece (a camera
-- still, a witness, an abandoned car...) is saved in the player's profile and fades on its own,
-- more slowly while the player is offline (Config.Evidence). The rules are in Police/Evidence.
--
-- Players never see the pieces or the numbers. With a bent cop on their payroll (InsiderService,
-- see setVisibility) they see the band their file is in, through the "CaseBand" Player attribute
-- (the phone shows it), and hear when it moves: Quiet, Noticed, Open case, Warrant. Without one
-- they're in the dark. Other services add evidence with add(), destroy it with remove(), and
-- react to a file crossing a band (warrants) with onBandChanged().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local PlayerDataService = require(script.Parent.PlayerDataService)

local EVIDENCE = Config.Evidence

-- What a service hands add(): a piece without the bookkeeping.
export type NewPiece = {
	kind: string,
	strength: number,
	job: string?,
	car: string?,
	place: string?,
	route: string?,
	source: string?,
}

-- What a piece of evidence says about the player, taken when it happened (fake plates come off
-- and disguises wear off, but what was seen stays seen). See EvidenceService.sight.
export type Sighting = {
	-- the car it describes (its CarKey attribute), and whether that car had fake plates on
	car: string?,
	fakePlates: boolean?,
	-- whether it describes the player themselves, and whether they were in disguise
	face: boolean?,
	disguised: boolean?,
	job: string?,
	place: string?,
	route: string?,
	source: string?,
}

type BandListener = (player: Player, band: string, index: number, previous: number) -> ()

local EvidenceService = {}

local notice = Remotes.event("Notice")

-- players whose file has had its offline fade applied this session
local ready: { [Player]: boolean } = {}
-- the band each player was last told about (its index in Config.Evidence.Bands)
local shownBand: { [Player]: number } = {}
local bandListeners: { BandListener } = {}
-- whether a player gets to see their band (set by InsiderService; nobody does without it)
local canSee: (Player) -> boolean = function()
	return false
end

-- what the phone says when the file moves up into a band, or back down into one
local RISING: { [string]: string } = {
	Noticed = "Your name has come up. The police are starting to notice you.",
	["Open case"] = "Detectives have opened a case on you. Lay low and clean up after yourself.",
	Warrant = "There's a warrant out for you. Any patrol that knows you will try to arrest you.",
}
local FALLING: { [string]: string } = {
	Quiet = "Your file has gone quiet.",
	Noticed = "The case on you is going cold. You're only noticed now.",
	["Open case"] = "The warrant has lapsed, but the case is still open.",
}

local function now(): number
	return os.time()
end

-- Shows the file's band on the player and, if it changed since they were last told, tells them
-- and the listeners.
local function refresh(player: Player, quiet: boolean?)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	local name, index = Evidence.band(Evidence.total(data.evidence), EVIDENCE.Bands)
	local visible = canSee(player)
	player:SetAttribute("CaseBand", if visible then name else nil)
	local previous = shownBand[player]
	shownBand[player] = index
	if previous == nil or previous == index then
		return
	end
	if not quiet and visible then
		local text = if index > previous then RISING[name] else FALLING[name]
		if text then
			notice:FireClient(player, "caseBand", text)
		end
	end
	Analytics.event(player, "CaseBand", index, { name })
	for _, listener in bandListeners do
		task.spawn(listener, player, name, index, previous)
	end
end

-- Fades the file up to now: at the online rate while the player is here, the offline rate for the
-- time since it was last faded when they've just come back.
-- v0.4 M5 Ghost perk: evidence on them fades faster (a shorter half-life).
local function ghostFactor(data: any): number
	if data.perks and data.perks.ghost then
		for _, perk in Config.Crew.Perks do
			if perk.Id == "ghost" then
				return (perk :: any).HalfLifeFactor
			end
		end
	end
	return 1
end

local function fadeFile(player: Player, offline: boolean)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	local t = now()
	local elapsed = if data.evidenceAt > 0 then t - data.evidenceAt else 0
	local halfLife = (if offline then EVIDENCE.OfflineHalfLife else EVIDENCE.OnlineHalfLife) * ghostFactor(data)
	Evidence.fadeAll(data.evidence, elapsed, halfLife, EVIDENCE.DropBelow)
	data.evidenceAt = t
end

-- Adds a piece of evidence to the player's file. Returns false if their save isn't loaded, the
-- piece is worthless, or it was too weak to make the file's cut.
function EvidenceService.add(player: Player, new: NewPiece): boolean
	local data = PlayerDataService.get(player)
	if not data or not ready[player] or not (new.strength >= EVIDENCE.DropBelow) then
		return false
	end
	local piece: Evidence.Piece = {
		kind = new.kind,
		strength = new.strength,
		createdAt = now(),
		job = new.job,
		car = new.car,
		place = new.place,
		route = new.route,
		source = new.source,
	}
	local kept = Evidence.insert(data.evidence, piece, EVIDENCE.MaxPieces)
	refresh(player)
	return kept
end

-- Whether the player is wearing the market's disguise right now.
function EvidenceService.isDisguised(player: Player): boolean
	local untilTime = player:GetAttribute("DisguiseUntil")
	return typeof(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
end

-- What someone (or something) sees of the player right now: `car` if they're in it or it's what
-- was seen, and their face if `face` (witnesses, cameras that see them on foot).
function EvidenceService.sight(player: Player, car: Model?, face: boolean): Sighting
	local key = car and car:GetAttribute("CarKey")
	return {
		car = if typeof(key) == "string" then key else nil,
		fakePlates = car ~= nil and car:GetAttribute("FakePlates") == true,
		face = face,
		disguised = face and EvidenceService.isDisguised(player),
	}
end

-- Adds a piece of evidence of `kind` worth `strength`, less what fake plates and a disguise cut
-- from it (Config.Evidence), pointing at what `sighting` describes.
function EvidenceService.record(player: Player, kind: string, strength: number, sighting: Sighting?): boolean
	local seen: Sighting = sighting or {}
	local value = Evidence.cut(strength, seen.fakePlates == true, seen.disguised == true, EVIDENCE.FakePlatesFactor, EVIDENCE.DisguiseFactor)
	return EvidenceService.add(player, {
		kind = kind,
		strength = value,
		job = seen.job,
		car = seen.car,
		place = seen.place,
		route = seen.route,
		source = seen.source,
	})
end

-- A job picked up: compared with the player's recent runs (kept in the save), using the same car
-- again or the same pickup or dropoff is a pattern the police can follow. Returns the evidence
-- added for it.
function EvidenceService.noteRun(player: Player, car: Model?, pickup: string, dropoff: string, job: string?): number
	local data = PlayerDataService.get(player)
	if not data then
		return 0
	end
	local S = EVIDENCE.Strength
	local t = now()
	local key = car and car:GetAttribute("CarKey")
	local run: Evidence.Run = { at = t, car = if typeof(key) == "string" then key else nil, pickup = pickup, dropoff = dropoff }
	Evidence.pruneRuns(data.runs, S.ReuseWindow, t)
	local sameCar, samePlaces = Evidence.repeats(data.runs, run, S.ReuseWindow, t, S.MaxRepeats)
	table.insert(data.runs, run)
	local route = `{pickup}>{dropoff}`
	local added = 0
	if sameCar > 0 then
		local sighting = EvidenceService.sight(player, car, false)
		sighting.job, sighting.route = job, route
		if EvidenceService.record(player, "sameCar", S.SameCar * sameCar, sighting) then
			added += S.SameCar * sameCar
		end
	end
	if samePlaces > 0 then
		if EvidenceService.add(player, { kind = "samePlace", strength = S.SamePlace * samePlaces, job = job, place = pickup, route = route }) then
			added += S.SamePlace * samePlaces
		end
	end
	return added
end

-- Destroys every piece `matches` picks (burning a car, wiping a phone). Returns the strength
-- removed.
function EvidenceService.remove(player: Player, matches: (Evidence.Piece) -> boolean): number
	local data = PlayerDataService.get(player)
	if not data then
		return 0
	end
	local removed = Evidence.remove(data.evidence, matches)
	if removed > 0 then
		refresh(player)
	end
	return removed
end

-- Multiplies every piece's strength by `factor` (0 closes the case: the file is emptied), and
-- forgets the ones that drop too low. The band is shown again without a notice.
function EvidenceService.weaken(player: Player, factor: number)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	for i = #data.evidence, 1, -1 do
		local piece = data.evidence[i]
		piece.strength *= math.max(factor, 0)
		if piece.strength < EVIDENCE.DropBelow then
			table.remove(data.evidence, i)
		end
	end
	refresh(player, true)
end

-- The file's strength now (the sum of every piece).
function EvidenceService.total(player: Player): number
	local data = PlayerDataService.get(player)
	return if data then Evidence.total(data.evidence) else 0
end

-- Whether anything on file describes the car with this CarKey.
function EvidenceService.knowsCar(player: Player, carKey: string): boolean
	local data = PlayerDataService.get(player)
	if data then
		for _, piece in data.evidence do
			if piece.car == carKey then
				return true
			end
		end
	end
	return false
end

-- The file's band: its name and its index in Config.Evidence.Bands (1 is Quiet).
function EvidenceService.band(player: Player): (string, number)
	return Evidence.band(EvidenceService.total(player), EVIDENCE.Bands)
end

-- A copy of the file's pieces, for the server only (interrogation's evidence cards). Never send
-- this to the client.
function EvidenceService.pieces(player: Player): { Evidence.Piece }
	local data = PlayerDataService.get(player)
	local copy: { Evidence.Piece } = {}
	if data then
		for _, piece in data.evidence do
			table.insert(copy, table.clone(piece))
		end
	end
	return copy
end

-- Decides who gets to see their band (the CaseBand attribute and the band notices). Call
-- showBand(player) when it changes for someone.
function EvidenceService.setVisibility(visible: (Player) -> boolean)
	canSee = visible
end

-- Shows (or hides) the player's band now, without a notice.
function EvidenceService.showBand(player: Player)
	refresh(player, true)
end

-- Runs `listener` when a player's file moves into a different band (not when it's first shown on
-- joining).
function EvidenceService.onBandChanged(listener: BandListener)
	table.insert(bandListeners, listener)
end

-- Fades a player's file as if `seconds` had passed, online or offline. Tests only.
function EvidenceService.debugFade(player: Player, seconds: number, offline: boolean?)
	local data = PlayerDataService.get(player)
	if data then
		local halfLife = (if offline then EVIDENCE.OfflineHalfLife else EVIDENCE.OnlineHalfLife) * ghostFactor(data)
		Evidence.fadeAll(data.evidence, seconds, halfLife, EVIDENCE.DropBelow)
		refresh(player)
	end
end

-- Empties a player's file without telling them. Tests only.
function EvidenceService.debugClear(player: Player)
	local data = PlayerDataService.get(player)
	if data then
		table.clear(data.evidence)
		refresh(player, true)
	end
end

function EvidenceService.init()
	PlayerDataService.onLoaded(function(player)
		-- what faded while they were away, then their band, without a notification
		fadeFile(player, true)
		ready[player] = true
		shownBand[player] = nil
		refresh(player, true)
	end)
	-- the online fade up to the moment they leave; the offline rate takes over from there
	PlayerDataService.onLeaving(function(player)
		fadeFile(player, false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		ready[player] = nil
		shownBand[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(EVIDENCE.TickSeconds)
			for player in ready do
				if player.Parent == Players then
					fadeFile(player, false)
					refresh(player)
				end
			end
		end
	end)
end

return EvidenceService
