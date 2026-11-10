--!strict
-- The interview room, on screen: the camera looks across the table, the file sits face down
-- (one card per piece of evidence), and a panel shows what the detective says and the choices
-- (Confess / Play dumb / Stay silent, then Deny / Explain for each claim, then the outcome). The
-- server decides everything (InterrogationService); this only shows the view it sends and sends
-- back which button was pressed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local interrogate = Remotes.func("Interrogate")

local InterrogationController = {}

type Outcome = { choice: string, released: boolean, seconds: number, rep: number, debt: number, bounty: number?, syndicate: string?, line: string }
type View = {
	stage: string,
	line: string,
	cards: number,
	claim: { index: number, total: number, text: string }?,
	outcome: Outcome?,
	camera: CFrame?,
}

local panel: Frame
local quote: TextLabel
local caption: TextLabel
local cardRow: Frame
local buttons: Frame
local busy = false
local open = false

local CHOICES = {
	{ "confess", "Confess", "A lighter sentence. Your syndicate won't like it." },
	{ "dumb", "Play dumb", "Answer their claims. Some are bluffs." },
	{ "silent", "Stay silent", "Only the evidence matters." },
}

local function clearButtons()
	for _, child in buttons:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local render: (view: View?) -> ()

local function send(action: string, value: string)
	if busy then
		return
	end
	busy = true
	local ok, view = pcall(function()
		return interrogate:InvokeServer(action, value)
	end)
	busy = false
	if ok then
		render(view :: View?)
	end
end

local function choiceButton(order: number, text: string, hint: string?, action: string, value: string, accent: boolean?)
	local holder = Theme.new("Frame", { BackgroundTransparency = 1, LayoutOrder = order, Size = UDim2.fromOffset(150, if hint then 62 else 36), Parent = buttons })
	local button = Theme.button({
		Text = text,
		Font = F.Bold,
		TextSize = 15,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = if accent then P.Accent else C.PanelRaised,
		TextColor3 = if accent then P.OnAccent else C.Text,
		Parent = holder,
	})
	if hint then
		Theme.label({
			Text = hint,
			TextSize = 11,
			TextColor3 = C.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.fromOffset(0, 36),
			Parent = holder,
		})
	end
	button.Activated:Connect(function()
		send(action, value)
	end)
end

local function showCards(count: number)
	for _, child in cardRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for i = 1, count do
		Theme.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(226, 214, 186),
			BorderSizePixel = 0,
			LayoutOrder = i,
			Size = UDim2.fromOffset(22, 30),
			Rotation = (i % 3 - 1) * 4,
			Parent = cardRow,
		}, { Theme.corner(3), Theme.stroke(0.6, Color3.fromRGB(120, 100, 70)) })
	end
end

local function outcomeText(outcome: Outcome): string
	local parts = {}
	if outcome.released then
		table.insert(parts, "You walk.")
	else
		table.insert(parts, string.format("Sentenced to %d:%02d.", outcome.seconds // 60, outcome.seconds % 60))
	end
	if outcome.syndicate and outcome.rep ~= 0 then
		table.insert(parts, `{outcome.rep > 0 and "+" or ""}{outcome.rep} rep with {outcome.syndicate}.`)
	end
	if outcome.syndicate and outcome.debt > 0 then
		table.insert(parts, `You owe {outcome.syndicate} {Theme.money(outcome.debt)}.`)
	end
	if outcome.syndicate and (outcome.bounty or 0) > 0 then
		table.insert(parts, `{outcome.syndicate} put a {Theme.money(outcome.bounty or 0)} bounty on you.`)
	end
	return table.concat(parts, " ")
end

render = function(view: View?)
	if not view then
		open = false
		panel.Visible = false
		local camera = workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
		end
		return
	end
	open = true
	panel.Visible = true
	local camera = workspace.CurrentCamera
	if camera and view.camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = view.camera
	end
	showCards(view.cards)
	if quote:GetAttribute("Said") ~= view.line then
		quote:SetAttribute("Said", view.line)
		Theme.typewrite(quote, `“{view.line}”`)
	end
	clearButtons()
	if view.stage == "choose" then
		caption.Text = `INTERVIEW ROOM · {view.cards} {if view.cards == 1 then "thing" else "things"} on the table`
		for i, choice in CHOICES do
			choiceButton(i, choice[2], choice[3], "choose", choice[1])
		end
	elseif view.stage == "claim" and view.claim then
		caption.Text = `CLAIM {view.claim.index} OF {view.claim.total} · deny it, or explain it away`
		choiceButton(1, "Deny", "If it's real, they'll know you lied.", "answer", "deny")
		choiceButton(2, "Explain", "Owning up to a bluff costs you.", "answer", "explain")
	elseif view.stage == "outcome" and view.outcome then
		caption.Text = outcomeText(view.outcome)
		choiceButton(1, "Continue", nil, "done", "", true)
	end
end

function InterrogationController.isOpen(): boolean
	return open
end

function InterrogationController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "Interrogation",
		ResetOnSpawn = false,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})
	panel = Theme.panel({
		Name = "Panel",
		Visible = false,
		Size = UDim2.fromOffset(540, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Parent = gui,
	})
	Theme.padding(18).Parent = panel
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = panel })
	-- the detective's name plate
	local plate, setPlate = Theme.namePlate(panel)
	plate.LayoutOrder = 0
	setPlate("Detective Hale", "Interview room", C.Police)
	caption = Theme.label({ Font = F.Bold, TextSize = 12, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Size = UDim2.new(1, 0, 0, 16), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = panel })
	cardRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 2, Parent = panel })
	Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = cardRow })
	quote = Theme.label({ Font = F.Bold, TextSize = 19, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 24), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = panel })
	buttons = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 62), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Parent = panel })
	Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = buttons })

	Remotes.event("Interrogation").OnClientEvent:Connect(function(view: View?)
		render(view)
	end)
end

return InterrogationController
