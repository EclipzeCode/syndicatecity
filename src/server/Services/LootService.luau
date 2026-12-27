--!strict
-- Lets everyone see somebody robbing or looting: when a prompt that has moves of its own
-- (Shared/Looting) starts being held, stops, or comes off, every client hears of it and
-- LootController plays it. Only for show: what's taken is decided by whoever owns the prompt.

local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Looting = require(ReplicatedStorage.Shared.Looting)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LootService = {}

local actionEvent = Remotes.event("CharacterAction")

-- (a robbery that worked leaves its prompt off, or gone, by the time this has passed)
local SETTLE = 0.05

function LootService.init()
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, player)
		local style, character = Looting.styleOf(prompt), player.Character
		if style and character then
			actionEvent:FireAllClients(character, "LootStart", { prompt = prompt, style = style, at = Looting.placeOf(prompt) })
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt, player)
		if player.Character and Looting.styleOf(prompt) then
			actionEvent:FireAllClients(player.Character, "LootStop", { prompt = prompt })
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local style, character = Looting.styleOf(prompt), player.Character
		if not style or not character then
			return
		end
		local at, pays = Looting.placeOf(prompt), Looting.pays(prompt)
		task.delay(SETTLE, function()
			local worked = not prompt.Enabled or not prompt:IsDescendantOf(workspace)
			if character.Parent then
				actionEvent:FireAllClients(character, "Looted", { prompt = prompt, style = style, at = at, pays = pays and worked })
			end
		end)
	end)
end

return LootService
