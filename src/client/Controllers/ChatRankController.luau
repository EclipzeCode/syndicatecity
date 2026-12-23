--!strict
-- Smuggler ranks in text chat: every message starts with its sender's rank in the rank's color,
-- "[Courier] Rudolph: Sup". The colors get hotter up the ranks, and the top rank is in bold
-- capitals (Config.Progression.Ranks: Color, Shout). A title they've earned and wear (Title:
-- FeatService) follows it: "[Courier] [Clean Hands] Rudolph: Sup". The rank is the Rank player attribute
-- (server: ProgressionService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)

local ChatRankController = {}

-- The label in front of the name (rich text), or nil for no known rank.
function ChatRankController.label(rankId: unknown): string?
	for _, rank in Config.Progression.Ranks do
		if rank.Id == rankId then
			local text = if rank.Shout then `<b>[{string.upper(rank.Name)}]</b>` else `[{rank.Name}]`
			return `<font color="#{rank.Color:ToHex()}">{text}</font>`
		end
	end
	return nil
end

function ChatRankController.init()
	TextChatService.OnIncomingMessage = function(message: TextChatMessage): TextChatMessageProperties?
		local source = message.TextSource
		local player = source and Players:GetPlayerByUserId(source.UserId)
		local label = player and ChatRankController.label(player:GetAttribute("Rank"))
		local title = player and player:GetAttribute("Title")
		if label and typeof(title) == "string" then
			label = `{label} <font color="#FFC850">[{title}]</font>`
		end
		-- (a message comes by again once it's been sent: don't label it twice)
		if not label or string.find(message.PrefixText, label, 1, true) then
			return nil
		end
		local properties = Instance.new("TextChatMessageProperties")
		properties.PrefixText = `{label} {message.PrefixText}`
		return properties
	end
end

return ChatRankController
