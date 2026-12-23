--!strict
-- Hands the map (UI.MateBlips) where your syndicate and your partners are, as the server says
-- ("MatesUpdate", about once a second: MatesService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MateBlips = require(script.Parent.Parent.UI.MateBlips)

local MatesController = {}

function MatesController.init()
	Remotes.event("MatesUpdate").OnClientEvent:Connect(function(list: unknown)
		if typeof(list) == "table" then
			MateBlips.set(list :: any)
		end
	end)
end

return MatesController
