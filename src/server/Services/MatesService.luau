--!strict
-- Where the people you work with are, for the map: everyone in your player syndicate
-- (OutfitService) and everyone on the job with you (PartnerService) who's in this server. Sent
-- about once a second ("MatesUpdate") to them and nobody else, so a rival's game never has it to
-- find. Anyone can turn theirs off in Settings (shareMap).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local JailService = require(script.Parent.JailService)
local OutfitService = require(script.Parent.OutfitService)
local PartnerService = require(script.Parent.PartnerService)
local SettingsService = require(script.Parent.SettingsService)

export type Mate = {
	userId: number,
	name: string,
	position: Vector3,
	-- compass bearing, degrees (0 north, 90 east)
	heading: number,
	jailed: boolean?,
	color: Color3,
}

local MatesService = {}

local update = Remotes.event("MatesUpdate")
local PARTNER_COLOR = Color3.fromRGB(255, 204, 51)
-- who was sent someone last time (they're told once when there's nobody any more)
local had: { [Player]: boolean } = {}

function MatesService.matesOf(player: Player): { Mate }
	local list, seen = {}, { [player] = true }
	local function add(other: Player, color: Color3)
		if seen[other] or other:GetAttribute("Arena") or not SettingsService.enabled(other, "shareMap") then
			return
		end
		local character = other.Character
		if not character then
			return
		end
		seen[other] = true
		local pivot = character:GetPivot()
		local look = pivot.LookVector
		table.insert(list, {
			userId = other.UserId,
			name = other.DisplayName,
			position = pivot.Position,
			heading = math.deg(math.atan2(look.X, -look.Z)),
			jailed = JailService.isJailed(other) or nil,
			color = color,
		})
	end
	local host = PartnerService.hostOf(player)
	if host then
		add(host, PARTNER_COLOR)
		for _, member in PartnerService.membersOf(host) do
			add(member, PARTNER_COLOR)
		end
	end
	local outfit = OutfitService.of(player)
	if outfit then
		for _, member in OutfitService.members(player) do
			add(member, Config.Outfits.Colors[outfit.color] or PARTNER_COLOR)
		end
	end
	return list
end

function MatesService.init()
	Players.PlayerRemoving:Connect(function(player)
		had[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Config.Outfits.MapSeconds)
			for _, player in Players:GetPlayers() do
				local mates = MatesService.matesOf(player)
				if #mates > 0 or had[player] then
					had[player] = #mates > 0 or nil
					update:FireClient(player, mates)
				end
			end
		end
	end)
end

return MatesService
