--!strict
-- People other players can go after: someone with a price on their head (PriceService), or a
-- syndicate's convoy (ConvoyService). This tells everyone who could take it on, keeps them posted on
-- where it is, and tells them when it's over. Whether they do anything about it is up to them: the
-- phone asks once, and only those who say yes see it on their map (HuntController).
--
-- Told: Runners and up who have server events on, aren't on the same side, and aren't in the arena.
-- Remote: HuntUpdate (server -> client): a hunt's view, and once more with `over`.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local PvpRules = require(script.Parent.Parent.Combat.PvpRules)
local EventService = require(script.Parent.EventService)
local ProgressionService = require(script.Parent.ProgressionService)
local PvpService = require(script.Parent.PvpService)

export type Hunt = {
	-- (nil: nobody's playing them)
	owner: Player?,
	view: Types.HuntView,
	-- who's heard about it
	told: { [Player]: boolean },
}

local HuntService = {}

local update = Remotes.event("HuntUpdate")
local hunts: { [string]: Hunt } = {}

local function able(player: Player): boolean
	return PvpRules.rankIndex(ProgressionService.rank(player).Id) >= PvpRules.rankIndex(Config.Pvp.MinRank)
		and EventService.joins(player)
		and not player:GetAttribute("Jailed")
		and not player:GetAttribute("Arena")
end

function HuntService.hunters(owner: Player?): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player ~= owner and able(player) and not (owner and PvpService.allies(player, owner)) then
			table.insert(list, player)
		end
	end
	return list
end

-- Tells everyone about it, or what's changed. `view.id` says which one it is.
function HuntService.show(owner: Player?, view: Types.HuntView)
	local hunt = hunts[view.id]
	if not hunt then
		hunt = { owner = owner, view = view, told = {} }
		hunts[view.id] = hunt
	end
	hunt.view = view
	local still = {}
	for _, player in HuntService.hunters(owner) do
		still[player] = true
		hunt.told[player] = true
		update:FireClient(player, view)
	end
	-- (jailed since, or on their side now)
	for player in hunt.told do
		if not still[player] then
			hunt.told[player] = nil
			if player.Parent == Players then
				update:FireClient(player, { id = view.id, kind = view.kind, over = true })
			end
		end
	end
end

function HuntService.close(id: string, text: string?)
	local hunt = hunts[id]
	if not hunt then
		return
	end
	hunts[id] = nil
	for player in hunt.told do
		if player.Parent == Players then
			update:FireClient(player, { id = id, kind = hunt.view.kind, over = true, text = text })
		end
	end
end

-- The ones the player has heard about.
function HuntService.known(player: Player): { Types.HuntView }
	local list = {}
	for _, hunt in hunts do
		if hunt.told[player] then
			table.insert(list, hunt.view)
		end
	end
	return list
end

function HuntService.get(id: string): Hunt?
	return hunts[id]
end

return HuntService
