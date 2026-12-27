--!strict
-- What a player could do next (Shared/Ideas): works out how things stand for them and answers
-- GetIdeas, for the "What now?" button (client: WhatNowController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Ideas = require(ReplicatedStorage.Shared.Ideas)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local CasinoService = require(script.Parent.CasinoService)
local ConvoyService = require(script.Parent.ConvoyService)
local EconomyService = require(script.Parent.EconomyService)
local EventService = require(script.Parent.EventService)
local HuntService = require(script.Parent.HuntService)
local OutfitService = require(script.Parent.OutfitService)
local PatrolService = require(script.Parent.PatrolService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local StoryService = require(script.Parent.StoryService)
local TrainService = require(script.Parent.TrainService)
local TurfService = require(script.Parent.TurfService)

local IdeasService = {}

function IdeasService.state(player: Player): Ideas.State?
	local data = PlayerDataService.get(player)
	if not data then
		return nil
	end
	local outfit = OutfitService.of(player) ~= nil
	local hunts = {}
	for _, hunt in HuntService.known(player) do
		table.insert(hunts, { id = hunt.id, name = hunt.name or "", amount = hunt.amount or 0, kind = hunt.kind })
	end
	-- the first one that isn't theirs, whoever's it is
	local turf: string? = nil
	for _, row in if outfit then TurfService.view(player) else {} do
		if not row.mine and not turf then
			turf = row.name
		end
	end
	local rank = ProgressionService.rank(player).Id
	local car = nil
	for _, entry: any in Config.Dealership.Cars do
		if entry.Price > 0 and not data.cars[entry.Type] and not car and Unlocks.allows(rank, entry.Rank) then
			car = { name = string.lower(entry.Type), price = entry.Price, shop = entry.Shop or Config.Dealership.DefaultShop }
			car.name = if entry.Shop then entry.Type else car.name
		end
	end
	local hideout = nil
	for _, id in Config.Hideouts.Order do
		local kind = (Config.Hideouts.Kinds :: any)[id]
		if not data.hideouts.owned[id] and not hideout and Unlocks.allows(rank, kind.Rank) then
			hideout = { name = kind.Name, price = kind.Price }
		end
	end
	return {
		rank = rank,
		streetRep = ProgressionService.streetRep(player),
		contracts = data.contractsDone,
		dirtyCash = EconomyService.balance(player, "dirty"),
		cleanCash = EconomyService.balance(player, "clean"),
		others = #Players:GetPlayers() - 1,
		pot = data.streak.pot,
		outfit = outfit,
		turf = turf,
		convoy = (ConvoyService.mayStart(player)),
		hunts = hunts,
		crackdown = EventService.crackdownAt(),
		car = car,
		hideout = hideout,
		front = if Config.Fronts.Enabled and data.front.kind == "" and Unlocks.allows(rank, Config.Fronts.Kinds.wash.Rank) then { name = Config.Fronts.Kinds.wash.Name, price = Config.Fronts.Kinds.wash.Price } else nil,
		story = StoryService.idea(player),
		casino = CasinoService.idea(player),
		train = TrainService.isRunning() and TrainService.qualifies(player),
		patrol = data.contractsDone > 4 and (data.feats.progress.officer or 0) == 0 and not data.feats.done.officer and not PatrolService.isOn(player),
		hangout = Config.Backlot.Enabled and data.contractsDone > 2 and next(data.games) == nil,
		race = if data.street.wins == 0 and data.contractsDone > 1 then Config.Races.Routes[1].Name else nil,
	}
end

function IdeasService.list(player: Player): { Ideas.Idea }
	local state = IdeasService.state(player)
	return if state then Ideas.list(state) else {}
end

function IdeasService.init()
	Remotes.func("GetIdeas").OnServerInvoke = IdeasService.list
end

return IdeasService
