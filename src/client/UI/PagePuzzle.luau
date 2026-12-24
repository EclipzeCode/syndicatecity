--!strict
-- A page of lines, one of which is what's wanted: two books that don't quite match, or a sum with its
-- answers (server: Story/TaleSteps). Walking away puts it down.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Theme)

local F = Theme.Fonts
local PAPER, INK, RULE = Color3.fromRGB(250, 244, 230), Color3.fromRGB(52, 44, 44), Color3.fromRGB(196, 178, 150)
local WRONG = Color3.fromRGB(236, 176, 166)

local PagePuzzle = {}

local gui: ScreenGui? = nil
local answer = Remotes.func("TalePuzzleAnswer")

function PagePuzzle.close()
	if gui then
		gui:Destroy()
		gui = nil
	end
end

function PagePuzzle.show(page: { title: string, ask: string, rows: { { string } }, round: number, of: number })
	PagePuzzle.close()
	local wide = #page.rows[1] > 1
	local high = 118 + #page.rows * 44
	local screen = Theme.new("ScreenGui", { Name = "PagePuzzle", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 12, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") })
	gui = screen
	local sheet = Theme.new("Frame", {
		Name = "Page", BackgroundColor3 = PAPER, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(380, high), Parent = screen,
	}, { Theme.corner(8), Theme.new("UIStroke", { Color = RULE, Thickness = 2 }) })
	-- (small screens)
	local fit = Theme.new("UIScale", { Parent = sheet })
	local camera = workspace.CurrentCamera
	fit.Scale = math.min(1, (camera.ViewportSize.Y - 90) / high, (camera.ViewportSize.X - 24) / 380)
	Theme.label({ Text = page.title, Font = F.Bold, TextSize = 19, TextColor3 = INK, Position = UDim2.fromOffset(18, 12), Size = UDim2.new(1, -90, 0, 24), Parent = sheet })
	Theme.label({ Text = `{page.round} of {page.of}`, TextSize = 14, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(1, -78, 0, 14), Size = UDim2.fromOffset(60, 20), Parent = sheet })
	Theme.label({ Text = page.ask, TextSize = if wide then 14 else 24, Font = if wide then F.Body else F.Bold, TextColor3 = INK, TextWrapped = true, Position = UDim2.fromOffset(18, 40), Size = UDim2.new(1, -36, 0, 34), Parent = sheet })
	local busy = false
	for i, row in page.rows do
		local line = Theme.new("TextButton", {
			Name = `Row{i}`, Text = "", AutoButtonColor = true, BackgroundColor3 = PAPER, BorderSizePixel = 0,
			Position = UDim2.fromOffset(14, 84 + (i - 1) * 44), Size = UDim2.new(1, -28, 0, 40), Parent = sheet,
		}, { Theme.corner(6), Theme.new("UIStroke", { Color = RULE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
		for k, text in row do
			Theme.label({
				Text = text, Font = Enum.Font.RobotoMono, TextSize = 21, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromScale((k - 1) / #row, 0), Size = UDim2.fromScale(1 / #row, 1), Parent = line,
			})
		end
		line.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local ok, right = pcall(function()
				return answer:InvokeServer(i)
			end)
			busy = false
			if ok and not right and line.Parent then
				line.BackgroundColor3 = WRONG
			end
		end)
		if i == 1 and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = line
		end
	end
end

function PagePuzzle.init()
	Remotes.event("TalePuzzle").OnClientEvent:Connect(function(page: any)
		if page then
			PagePuzzle.show(page)
		else
			PagePuzzle.close()
		end
	end)
end

return PagePuzzle
