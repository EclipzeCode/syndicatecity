--!strict
-- A first-time tip on a phone's screen. There the burner phone's notifications are too small to
-- read at length and sit under the jump button, so tips get a card of their own at the top left,
-- clear of the controls. Tapping it opens the app it's about, if it names one, and puts it away.
-- (Bigger screens show tips on the burner phone: PhoneController.)

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

local TipCard = {}

local WIDTH = 250

local gui: ScreenGui? = nil

-- Shows the tip for `seconds`, in place of any before it. `link` is the app's name, and `open`
-- opens it.
function TipCard.show(title: string, body: string, seconds: number, ring: boolean, link: string?, open: (() -> ())?)
	local screen = gui
	if not screen then
		screen = Theme.new("ScreenGui", {
			Name = "Tip",
			ResetOnSpawn = false,
			DisplayOrder = 5,
			Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
		}) :: ScreenGui
		gui = screen
	end
	assert(screen)
	screen:ClearAllChildren()
	if ring then
		Sounds.play("PhoneRing", SoundService, 1)
	end
	local card = Theme.new("TextButton", {
		Name = "Card",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = Theme.PanelTransparency,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = screen,
	}, { Theme.corner(), Theme.ink(), Theme.padding(12, 9) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3), Parent = card })
	local function line(order: number, text: string, size: number, color: Color3, font: Enum.Font)
		Theme.label({
			Text = text,
			Font = font,
			TextSize = size,
			TextColor3 = color,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, size),
			LayoutOrder = order,
			Parent = card,
		})
	end
	line(1, title, 15, C.Accent, F.Bold)
	line(2, body, 13, C.Text, F.Body)
	line(3, if link then `Tap to open {link}` else "Tap to close", 12, C.TextDim, F.Bold)
	local scale = Theme.new("UIScale", { Scale = 0.85, Parent = card })
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	-- (a touch screen's driving display makes room for it: UI/Dash)
	local me = Players.LocalPlayer
	me:SetAttribute("TipUp", true)
	card.Destroying:Connect(function()
		-- (unless another tip took its place)
		local now = screen:FindFirstChild("Card")
		if not now or now == card then
			me:SetAttribute("TipUp", nil)
		end
	end)
	card.Activated:Connect(function()
		card:Destroy()
		if open then
			open()
		end
	end)
	task.delay(seconds, function()
		card:Destroy()
	end)
end

return TipCard
