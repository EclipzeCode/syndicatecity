--!strict
-- The fifty rubber ducks (Shared/Ducks): keeps track of which a player's found, and what that's worth
-- (Shared/Feats). The clients draw them (DuckController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ducks = require(ReplicatedStorage.Shared.Ducks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local StoryProps = require(script.Parent.Parent.Vehicles.StoryProps)
local FeatService = require(script.Parent.FeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local FEATS = { "ducks5", "ducks10", "ducks20", "ducks30", "ducks40", "ducks50" }

local DuckService = {}

-- Which ones they've found, by number as text (nil until their save's in).
function DuckService.found(player: Player): { [string]: boolean }?
	local data = PlayerDataService.get(player)
	return if data then data.story.ducks else nil
end

-- Picks one up. Returns how many that makes, or nil if it wasn't there to pick up.
function DuckService.take(player: Player, index: unknown): number?
	local data = PlayerDataService.get(player)
	local duck = if typeof(index) == "number" then Ducks.List[index] else nil
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not data or not duck or not root or data.story.ducks[tostring(index)] or (root.Position - duck.at).Magnitude > Ducks.Reach + 8 then
		return nil
	end
	data.story.ducks[tostring(index)] = true
	local count = Ducks.count(data.story.ducks)
	Analytics.event(player, "Duck", count, { tostring(index) })
	for _, id in FEATS do
		FeatService.reach(player, id, count)
	end
	return count
end

function DuckService.view(player: Player): any
	local found = DuckService.found(player) or {}
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local nearest = if root then Ducks.nearest(found, root.Position) else nil
	return { found = Ducks.count(found), of = #Ducks.List, near = if nearest then Ducks.List[nearest].near else nil }
end

function DuckService.init()
	StoryProps.publishDuck()
	Remotes.func("GetDucks").OnServerInvoke = DuckService.found
	Remotes.func("TakeDuck").OnServerInvoke = DuckService.take
end

return DuckService
