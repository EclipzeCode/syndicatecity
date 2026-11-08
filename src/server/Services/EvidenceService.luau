--!strict
-- Each player's investigation file: the long-term layer under heat. Heat is what the police are
-- paying attention to right now; evidence is what they can prove later. Every piece (a camera
-- still, a witness, an abandoned car...) is saved in the player's profile and fades on its own,
-- more slowly while the player is offline (Config.Evidence). The rules are in Police/Evidence.
--
-- Players never see the pieces or the numbers, only the band their file is in, through the
-- "CaseBand" Player attribute (the phone shows it): Quiet, Noticed, Open case, Warrant. Other
-- services add evidence with add(), destroy it with remove(), and react to a file crossing a
-- band (warrants) with onBandChanged().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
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
}

type BandListener = (player: Player, band: string, index: number, previous: number) -> ()

local EvidenceService = {}

local notice = Remotes.event("Notice")

-- players whose file has had its offline fade applied this session
local ready: { [Player]: boolean } = {}
-- the band each player was last told about (its index in Config.Evidence.Bands)
local shownBand: { [Player]: number } = {}
local bandListeners: { BandListener } = {}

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
	player:SetAttribute("CaseBand", name)
	local previous = shownBand[player]
	shownBand[player] = index
	if previous == nil or previous == index then
		return
	end
	if not quiet then
		local text = if index > previous then RISING[name] else FALLING[name]
		if text then
			notice:FireClient(player, "caseBand", text)
		end
	end
	for _, listener in bandListeners do
		task.spawn(listener, player, name, index, previous)
	end
end

-- Fades the file up to now: at the online rate while the player is here, the offline rate for the
-- time since it was last faded when they've just come back.
local function fadeFile(player: Player, offline: boolean)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	local t = now()
	local elapsed = if data.evidenceAt > 0 then t - data.evidenceAt else 0
	local halfLife = if offline then EVIDENCE.OfflineHalfLife else EVIDENCE.OnlineHalfLife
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
	}
	local kept = Evidence.insert(data.evidence, piece, EVIDENCE.MaxPieces)
	refresh(player)
	return kept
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

-- The file's strength now (the sum of every piece).
function EvidenceService.total(player: Player): number
	local data = PlayerDataService.get(player)
	return if data then Evidence.total(data.evidence) else 0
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

-- Runs `listener` when a player's file moves into a different band (not when it's first shown on
-- joining).
function EvidenceService.onBandChanged(listener: BandListener)
	table.insert(bandListeners, listener)
end

-- Fades a player's file as if `seconds` had passed, online or offline. Tests only.
function EvidenceService.debugFade(player: Player, seconds: number, offline: boolean?)
	local data = PlayerDataService.get(player)
	if data then
		local halfLife = if offline then EVIDENCE.OfflineHalfLife else EVIDENCE.OnlineHalfLife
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
