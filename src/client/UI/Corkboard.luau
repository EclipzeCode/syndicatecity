--!strict
-- The corkboard: a tale's clues pinned up, each with a picture and what it says, and red string between
-- the ones that go together. Clues still to find are blank cards. Opens from the Tales app; the cross,
-- Escape or gamepad B closes it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Tales = require(ReplicatedStorage.Shared.Tales)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

local Corkboard = {}

local CORK, FRAME = Color3.fromRGB(196, 150, 104), Color3.fromRGB(104, 70, 46)
local PAPER, INK = Color3.fromRGB(250, 244, 230), Color3.fromRGB(52, 44, 44)
local STRING = Color3.fromRGB(206, 52, 52)
-- the board's own size, scaled to fit the screen; a card's; and where each of six goes (its middle), and
-- how crooked it hangs
local BOARD = Vector2.new(900, 540)
local CARD = Vector2.new(236, 186)
local SPOTS = {
	{ 150, 152, -3 }, { 452, 134, 2 }, { 752, 158, -1.5 },
	{ 162, 400, 2.5 }, { 462, 386, -2 }, { 744, 404, 1.5 },
}

local gui: ScreenGui?

function Corkboard.close()
	if gui then
		gui:Destroy()
		gui = nil
	end
end

function Corkboard.isOpen(): boolean
	return gui ~= nil
end

-- A picture of one of the props (server: TaleService puts them in ReplicatedStorage).
local function picture(parent: GuiObject, name: string)
	local props = ReplicatedStorage:FindFirstChild("TaleProps")
	local source = props and props:FindFirstChild(name)
	if not source or not source:IsA("Model") then
		return
	end
	local view = Theme.new("ViewportFrame", {
		BackgroundColor3 = Color3.fromRGB(226, 214, 192),
		BorderSizePixel = 0,
		Size = UDim2.new(1, -16, 0, 84),
		Position = UDim2.fromOffset(8, 14),
		Ambient = Color3.fromRGB(190, 186, 180),
		LightColor = Color3.fromRGB(255, 246, 230),
		LightDirection = Vector3.new(-1, -2, 1),
		ZIndex = 3,
		Parent = parent,
	})
	local model = source:Clone()
	model.Parent = view
	local box, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	-- (flat things from above, tall ones from in front)
	local up = if size.Y < math.max(size.X, size.Z) * 0.35 then 1.5 else 0.45
	local from = Vector3.new(0.35, up, -1).Unit * math.max(size.Magnitude * 1.75, 0.5)
	camera.CFrame = CFrame.lookAt(box.Position + from, box.Position)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function strand(parent: Instance, a: Vector2, b: Vector2)
	local d = b - a
	local middle = (a + b) / 2
	Theme.new("Frame", {
		Name = "String",
		BackgroundColor3 = STRING,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(middle.X, middle.Y),
		Size = UDim2.fromOffset(d.Magnitude, 3),
		Rotation = math.deg(math.atan2(d.Y, d.X)),
		ZIndex = 5,
		Parent = parent,
	})
end

-- `found`: the ids of the clues they have.
function Corkboard.open(taleId: string, found: { string })
	Corkboard.close()
	local tale = Tales.get(taleId)
	if not tale then
		return
	end
	local screen = Theme.new("ScreenGui", {
		Name = "Corkboard",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 40,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	}) :: ScreenGui
	gui = screen
	Theme.new("TextButton", { Name = "Shade", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Modal = true, Parent = screen }).Activated:Connect(Corkboard.close)
	local board = Theme.new("Frame", {
		Name = "Board",
		BackgroundColor3 = CORK,
		BorderSizePixel = 0,
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(BOARD.X, BOARD.Y),
		ZIndex = 2,
		Parent = screen,
	}, { Theme.corner(10), Theme.new("UIStroke", { Color = FRAME, Thickness = 12 }) })
	local area = (workspace.CurrentCamera :: Camera).ViewportSize
	Theme.new("UIScale", { Scale = math.min((area.X - 60) / (BOARD.X + 24), (area.Y - 60) / (BOARD.Y + 24), 1.25), Parent = board })
	Theme.label({ Text = tale.name, Font = F.Bold, TextSize = 26, TextColor3 = INK, Size = UDim2.new(1, -90, 0, 34), Position = UDim2.fromOffset(24, 10), ZIndex = 6, Parent = board })
	local cross = Theme.closeButton({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), ZIndex = 8, Parent = board })
	cross.Activated:Connect(Corkboard.close)

	local pins: { [string]: Vector2 } = {}
	local at = 0
	for _, chapter in tale.chapters do
		local clue = chapter.clue
		if not clue then
			continue
		end
		at += 1
		local spot = SPOTS[at]
		local have = table.find(found, clue.id) ~= nil
		local turn = math.rad(spot[3])
		-- (the pin's at the middle of the card's top edge, wherever that's turned to)
		if have then
			pins[clue.id] = Vector2.new(spot[1], spot[2]) + Vector2.new(math.sin(turn), -math.cos(turn)) * (CARD.Y / 2 - 8) + Vector2.new(0, 14)
		end
		local card = Theme.new("Frame", {
			Name = clue.id,
			BackgroundColor3 = if have then PAPER else CORK:Lerp(Color3.new(0, 0, 0), 0.12),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(spot[1], spot[2] + 14),
			Size = UDim2.fromOffset(CARD.X, CARD.Y),
			Rotation = spot[3],
			ZIndex = 3,
			Parent = board,
		}, { Theme.corner(4) })
		if not have then
			Theme.label({ Text = "?", Font = F.Bold, TextSize = 48, TextColor3 = CORK:Lerp(Color3.new(0, 0, 0), 0.35), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = card })
			continue
		end
		picture(card, clue.prop)
		Theme.label({ Text = clue.name, Font = F.Bold, TextSize = 15, TextColor3 = INK, Size = UDim2.new(1, -18, 0, 20), Position = UDim2.fromOffset(9, 101), ZIndex = 4, Parent = card })
		Theme.label({ Text = clue.text, TextSize = 13, TextColor3 = INK, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -18, 0, 62), Position = UDim2.fromOffset(9, 121), ZIndex = 4, Parent = card })
	end
	for _, chapter in tale.chapters do
		local clue = chapter.clue
		for _, other in if clue and pins[clue.id] then clue.links or {} else {} do
			if pins[other] then
				strand(board, pins[(clue :: any).id], pins[other])
			end
		end
	end
	for _, pin in pins do
		Theme.new("Frame", { Name = "Pin", BackgroundColor3 = STRING, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(pin.X, pin.Y), Size = UDim2.fromOffset(14, 14), ZIndex = 7, Parent = board }, { Theme.corner(7), Theme.ink(1.5) })
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = cross
	end
end

UserInputService.InputBegan:Connect(function(input)
	if gui and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
		Corkboard.close()
	end
end)

return Corkboard
