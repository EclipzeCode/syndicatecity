--!strict
-- The vote at a car meet (server: MeetService): a card with every car in the line-up while it's on.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local meet = Remotes.event("Meet")

local MeetController = {}

function MeetController.init()
	local gui = Theme.new("ScreenGui", { Name = "Meet", ResetOnSpawn = false, Enabled = false, DisplayOrder = 5, Parent = player:WaitForChild("PlayerGui") })
	local panel = Theme.panel({ Name = "Panel", Active = true, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.42, 0), Size = UDim2.fromOffset(280, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = gui })
	Theme.padding(14, 12).Parent = panel
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = panel })
	local head = Theme.label({ Text = "Best car here?", Font = F.Bold, TextSize = 17, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 0, Parent = panel })
	local rows: { TextButton } = {}
	local ends = 0
	meet.OnClientEvent:Connect(function(info: any)
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		gui.Enabled = info ~= nil
		if not info then
			return
		end
		ends = info.ends
		for i, car in info.cars do
			local mine = car.userId == player.UserId
			local picked = info.voted == car.userId
			local b = Theme.button({
				Text = `{car.name}'s {car.car}{if mine then " (yours)" elseif picked then " · your vote" else ""}`,
				TextSize = 14,
				Size = UDim2.new(1, 0, 0, 34),
				LayoutOrder = i,
				BackgroundColor3 = if picked then C.Accent else C.PanelRaised,
				TextColor3 = if picked then C.Ink elseif mine or info.voted then C.TextDim else C.Text,
				Parent = panel,
			})
			b.Activated:Connect(function()
				if not mine and not info.voted then
					meet:FireServer(car.userId)
				end
			end)
			table.insert(rows, b)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			if gui.Enabled then
				local left = math.max(0, math.ceil(ends - workspace:GetServerTimeNow()))
				head.Text = `Best car here?  {left}s`
			end
		end
	end)
end

return MeetController
