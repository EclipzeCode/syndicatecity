--!strict
-- A map somebody drew for you: a legend's (Shared/Tales), on a scrap of paper. There's no marker for those;
-- this is all there is to go by. Comes up when the legend's started, and again from the Tales app.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

local F = Theme.Fonts
local PAPER, EDGE, INK, PEN = Color3.fromRGB(246, 232, 200), Color3.fromRGB(206, 180, 134), Color3.fromRGB(66, 52, 48), Color3.fromRGB(176, 66, 54)
local SHEET, DRAWN = Vector2.new(560, 440), Vector2.new(520, 310)
local SIGNS = { chair = "🪑", sun = "☀", cactus = "🌵", rock = "⛰", arrow = "➜", stand = "▤", wrench = "🔧", flag = "⚑", house = "⌂", jar = "🍯", hive = "🐝" }

export type Map = { title: string, note: string, lines: { { { number } } }, marks: { { any } } }

local HandMap = {}
local gui: ScreenGui? = nil

function HandMap.close()
	if gui then
		gui:Destroy()
		gui = nil
	end
end

function HandMap.show(map: Map)
	HandMap.close()
	local screen = Theme.new("ScreenGui", { Name = "HandMap", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") }) :: ScreenGui
	gui = screen
	Theme.new("TextButton", { Name = "Shade", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Modal = true, Parent = screen }).Activated:Connect(HandMap.close)
	local sheet = Theme.new("Frame", {
		Name = "Paper", BackgroundColor3 = PAPER, BorderSizePixel = 0, Active = true, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = -1.5,
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(SHEET.X, SHEET.Y), ZIndex = 2, Parent = screen,
	}, { Theme.corner(6), Theme.new("UIStroke", { Color = EDGE, Thickness = 3 }) })
	local area = (workspace.CurrentCamera :: Camera).ViewportSize
	Theme.new("UIScale", { Scale = math.min((area.X - 30) / SHEET.X, (area.Y - 60) / SHEET.Y, 1.2), Parent = sheet })
	Theme.label({ Text = map.title, Font = F.Bold, TextSize = 22, TextColor3 = INK, Position = UDim2.fromOffset(20, 10), Size = UDim2.new(1, -90, 0, 28), ZIndex = 5, Parent = sheet })
	local cross = Theme.closeButton({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), ZIndex = 8, Parent = sheet })
	cross.Activated:Connect(HandMap.close)
	local page = Theme.new("Frame", { Name = "Drawn", BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 46), Size = UDim2.fromOffset(DRAWN.X, DRAWN.Y), ZIndex = 3, Parent = sheet })
	-- a pen line, dashed like a track
	for _, line in map.lines do
		for i = 2, #line do
			local a, b = Vector2.new(line[i - 1][1], line[i - 1][2]) * DRAWN, Vector2.new(line[i][1], line[i][2]) * DRAWN
			local long, angle = (b - a).Magnitude, math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
			local dashes = math.max(1, math.floor(long / 17))
			for d = 0, dashes - 1 do
				local at = a:Lerp(b, (d + 0.5) / dashes)
				Theme.new("Frame", { Name = "Dash", BackgroundColor3 = INK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y), Rotation = angle, Size = UDim2.fromOffset(11, 3), ZIndex = 3, Parent = page }, { Theme.corner(2) })
			end
		end
	end
	for _, mark in map.marks do
		local at = Vector2.new(mark[1], mark[2]) * DRAWN
		Theme.label({ Text = SIGNS[mark[3]] or "✕", TextSize = 28, TextColor3 = PEN, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(40, 34), ZIndex = 5, Parent = page })
		Theme.label({ Text = mark[4], TextSize = 14, TextColor3 = INK, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(math.clamp(at.X, 66, DRAWN.X - 66), at.Y + 16), Size = UDim2.fromOffset(132, 34), ZIndex = 5, Parent = page })
	end
	Theme.label({ Text = map.note, TextSize = 15, TextColor3 = INK, TextWrapped = true, Position = UDim2.new(0, 20, 1, -72), Size = UDim2.new(1, -40, 0, 58), ZIndex = 5, Parent = sheet })
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = cross
	end
end

UserInputService.InputBegan:Connect(function(input)
	if gui and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
		HandMap.close()
	end
end)

return HandMap
