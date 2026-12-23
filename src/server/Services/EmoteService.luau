--!strict
-- Dances and hand signals (Shared/Emotes): which one a character's doing is its Emote attribute (and
-- EmoteAt, when it began by the server's clock), and every client moves them (EmoteController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Emotes = require(ReplicatedStorage.Shared.Emotes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local EmoteService = {}

local EVERY = 0.3
local last: { [Player]: number } = {}

local function clear(character: Model)
	character:SetAttribute("Emote", nil)
	character:SetAttribute("EmoteAt", nil)
end

-- Starts one, or stops with nil. Returns whether they're doing it.
function EmoteService.play(player: Player, id: unknown): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local emote = Emotes.get(id)
	if not emote or (humanoid.SeatPart and not emote.upper) then
		clear(character)
		return false
	end
	local now = workspace:GetServerTimeNow()
	character:SetAttribute("EmoteAt", now)
	character:SetAttribute("Emote", emote.id)
	if emote.lasts then
		task.delay(emote.lasts, function()
			if character:GetAttribute("EmoteAt") == now then
				clear(character)
			end
		end)
	end
	return true
end

function EmoteService.init()
	Remotes.event("Emote").OnServerEvent:Connect(function(player: Player, id: unknown)
		if id ~= nil and id ~= "" and os.clock() - (last[player] or -1) < EVERY then
			return
		end
		last[player] = os.clock()
		EmoteService.play(player, id)
	end)
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

return EmoteService
