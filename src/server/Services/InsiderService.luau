--!strict
-- A bent cop on the inside. Players can't see their police file on their own; they can pay a
-- cop to keep them posted (Config.Insider). While one is on the payroll:
--   * the phone shows the case's band (EvidenceService's CaseBand attribute) and the band notices
--   * the Insider app lists the strongest leads, described in words (never numbers)
--   * the cop can make a lead disappear, for a price that grows with how strong it is. Each time
--     there's a chance they're caught: the lead stays, they're off the payroll, and the bribe
--     itself goes on file.
-- The retainer is saved (insiderUntil, os.time()), so it keeps running while the player is away.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local INSIDER = Config.Insider

export type Lead = {
	-- what to send back to kill it
	id: string,
	text: string,
	-- "strong", "solid" or "thin": how much it matters, roughly
	weight: string,
	price: number,
}

export type InsiderView = {
	hired: boolean,
	-- seconds of retainer left
	left: number,
	hirePrice: number,
	retainer: number,
	band: string?,
	leads: { Lead },
}

local InsiderService = {}

local rng = Random.new()
local notice = Remotes.event("Notice")
-- the players whose insider was on the payroll at the last check, to notice it running out
local wasHired: { [Player]: boolean } = {}

function InsiderService.isHired(player: Player): boolean
	local data = PlayerDataService.get(player)
	return data ~= nil and data.insiderUntil > os.time()
end

local function leadId(piece: Evidence.Piece): string
	return `{piece.kind}|{piece.createdAt}|{piece.source or ""}|{piece.car or ""}|{piece.place or ""}`
end

local function weightOf(strength: number): string
	return if strength >= 20 then "strong" elseif strength >= 8 then "solid" else "thin"
end

function InsiderService.killPrice(strength: number): number
	return math.floor((INSIDER.KillBase + INSIDER.KillPerStrength * strength) / 10 + 0.5) * 10
end

-- The strongest pieces on file, as leads.
local function topPieces(player: Player): { Evidence.Piece }
	local pieces = EvidenceService.pieces(player)
	table.sort(pieces, function(a, b)
		return a.strength > b.strength
	end)
	local top = {}
	for i = 1, math.min(INSIDER.Leads, #pieces) do
		top[i] = pieces[i]
	end
	return top
end

function InsiderService.view(player: Player): InsiderView
	local data = PlayerDataService.get(player)
	local hired = InsiderService.isHired(player)
	local leads = {}
	if hired then
		for _, piece in topPieces(player) do
			table.insert(leads, {
				id = leadId(piece),
				text = Evidence.describe(piece),
				weight = weightOf(piece.strength),
				price = InsiderService.killPrice(piece.strength),
			})
		end
	end
	return {
		hired = hired,
		left = if hired and data then data.insiderUntil - os.time() else 0,
		hirePrice = INSIDER.HirePrice,
		retainer = INSIDER.RetainerSeconds,
		band = if hired then (EvidenceService.band(player)) else nil,
		leads = leads,
	}
end

-- Puts a cop on the payroll for Config.Insider.RetainerSeconds.
function InsiderService.hire(player: Player): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	if InsiderService.isHired(player) then
		return false, "You already have someone inside"
	end
	if not EconomyService.spend(player, "dirty", INSIDER.HirePrice, "insider") then
		return false, "Not enough dirty cash"
	end
	data.insiderUntil = os.time() + INSIDER.RetainerSeconds
	wasHired[player] = true
	EvidenceService.showBand(player)
	Analytics.event(player, "InsiderHired", INSIDER.HirePrice)
	return true, nil
end

-- Has the cop make a lead disappear. Returns ok and what happened: "gone", or "caught" (they
-- were found out: the lead stays and they're off the payroll); or false and why not.
function InsiderService.kill(player: Player, id: unknown, roll: number?): (boolean, string)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(id) ~= "string" then
		return false, "Bad request"
	end
	local data = PlayerDataService.get(player)
	if not data or not InsiderService.isHired(player) then
		return false, "Nobody inside to ask"
	end
	local target: Evidence.Piece? = nil
	for _, piece in topPieces(player) do
		if leadId(piece) == id then
			target = piece
		end
	end
	if not target then
		return false, "That lead's gone already"
	end
	local piece = target :: Evidence.Piece
	local price = InsiderService.killPrice(piece.strength)
	if not EconomyService.spend(player, "dirty", price, "insider") then
		return false, "Not enough dirty cash"
	end
	local caughtChance = INSIDER.CaughtChance + INSIDER.CaughtPerStrength * piece.strength
	if (roll or rng:NextNumber()) < caughtChance then
		data.insiderUntil = 0
		wasHired[player] = nil
		EvidenceService.add(player, { kind = "bribery", strength = INSIDER.Bribery })
		EvidenceService.showBand(player)
		Analytics.event(player, "LeadKilled", price, { "caught" })
		return true, "caught"
	end
	EvidenceService.remove(player, function(p)
		return leadId(p) == id
	end)
	Analytics.event(player, "LeadKilled", price, { "gone" })
	return true, "gone"
end

function InsiderService.init()
	EvidenceService.setVisibility(InsiderService.isHired)
	Remotes.func("GetInsider").OnServerInvoke = function(player: Player)
		return InsiderService.view(player)
	end
	Remotes.func("HireInsider").OnServerInvoke = function(player: Player)
		return InsiderService.hire(player)
	end
	Remotes.func("KillLead").OnServerInvoke = function(player: Player, id: unknown)
		return InsiderService.kill(player, id)
	end
	PlayerDataService.onLoaded(function(player)
		wasHired[player] = InsiderService.isHired(player) or nil
		EvidenceService.showBand(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		wasHired[player] = nil
	end)
	-- a retainer running out: the band goes dark, and they're told
	task.spawn(function()
		while true do
			task.wait(5)
			for player in wasHired do
				if player.Parent == Players and not InsiderService.isHired(player) then
					wasHired[player] = nil
					EvidenceService.showBand(player)
					notice:FireClient(player, "insider", "Your contact at the station has stopped answering. Pay them again to keep them on.")
				end
			end
		end
	end)
end

-- Studio test hooks: put a cop on the payroll (or take them off) without paying.
function InsiderService.debugHire(player: Player, on: boolean)
	local data = PlayerDataService.get(player)
	if data then
		data.insiderUntil = if on then os.time() + INSIDER.RetainerSeconds else 0
		wasHired[player] = on or nil
		EvidenceService.showBand(player)
	end
end

return InsiderService
