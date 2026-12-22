--!strict
-- The heist's plan (server: HeistService): who does what, the getaway, the way out and paid help. A
-- panel on the left that opens once when the job's on, and from a small "Plan" button (or H) until
-- the clock starts, when the plan's set and both go away. Everyone sees it; only the host changes
-- the getaway, the route and the help, and each rider picks their own role.
--
-- Also the Muscle's spikes on the getaway: one button (or G) while they're riding with some left.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local HudController = require(script.Parent.Parent.Controllers.HudController)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local PLAN = Config.Heist.Plan
local ROLES = Config.Heist.Roles
local player = Players.LocalPlayer

local WHAT: { [string]: string } = {
	driver = "You drive. Get everyone out.",
	muscle = `Lift and carry crates faster. {ROLES.Spikes} spikes for the police behind you.`,
	lookout = "You'll see the police on your map. Call them out.",
	talker = `Keep the gate guard busy. Do the handover for {math.round(ROLES.TalkerShare * 100)}% more.`,
}

local HeistPlan = {}

local panel: Frame
local openButton: TextButton
local spikesButton: TextButton
local planContext: InputContext
local spikesContext: InputContext
local hint: TextLabel
local choices: { [string]: TextButton } = {}
local captions: { [string]: TextLabel } = {}
local plan: Types.HeistPlan? = nil
local stage: string? = nil
-- the getaway that isn't the van ("car" or "plane"), by which heist it is
local small = "car"
local open = false
local busy = false

local function send(action: string, value: string?)
	if busy then
		return
	end
	busy = true
	local ok, done, err = pcall(function()
		return Remotes.func("PlanHeist"):InvokeServer(action, value)
	end)
	busy = false
	if ok and not done and typeof(err) == "string" then
		HudController.notify("info", "Not now", `{err}.`, 4)
	end
end

local function key(name: string): string
	return if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then `  [{name}]` else ""
end

local function paint(id: string, text: string, chosen: boolean, enabled: boolean)
	local button = choices[id]
	button.Text = text
	button.BackgroundColor3 = if chosen then C.Accent else C.PanelRaised
	button.TextColor3 = if chosen then C.OnAccent else C.Text
	button.TextTransparency = if enabled or chosen then 0 else 0.5
	button.AutoButtonColor = enabled
	button.Active = enabled
end

local function refresh()
	local now = plan
	local planning = now ~= nil and not now.locked and stage ~= "getaway"
	panel.Visible = planning and open
	openButton.Visible = planning and not open
	planContext.Enabled = planning
	local role = player:GetAttribute("HeistRole")
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local throwing = now ~= nil and stage == "getaway" and role == "muscle" and now.vehicle ~= "plane" and now.spikes > 0 and humanoid ~= nil and humanoid.SeatPart ~= nil
	spikesButton.Visible = throwing
	spikesContext.Enabled = throwing
	openButton.Text = `Plan{key("H")}`
	if not now then
		return
	end
	spikesButton.Text = `Throw spikes · {now.spikes}{key("G")}`
	if not panel.Visible then
		return
	end
	local driving = role == "driver"
	for _, id in { "muscle", "lookout", "talker" } do
		local name = now.roles[id]
		local label = string.upper(string.sub(id, 1, 1)) .. string.sub(id, 2)
		paint(id, if name then `{label}\n{name}` else label, role == id, not driving)
	end
	captions.roles.Text = `{now.roles.driver or "The host"} drives`
	hint.Text = WHAT[if typeof(role) == "string" then role else ""] or "Pick what you'll do."
	paint("van", `Van\n{Config.Heist.Crates} crates`, now.vehicle == "van", driving)
	local flying = small == "plane"
	local what = if flying then `Plane\n{PLAN.PlaneCrates} crates, no roads` else `Car\n{PLAN.CarCrates} crates, fewer police`
	paint("small", if now.smallAllowed then what else `{if flying then "Plane" else "Car"}\nCrew's too big`, now.vehicle == small, driving and now.smallAllowed)
	local byAir = now.vehicle == "plane"
	paint("straight", "Straight there\nQuickest", now.route == "straight", driving)
	paint("back", if byAir then "Back roads\nNot by plane" elseif now.via then "Back roads\nLonger, loses them" else "Back roads\nNone this time", now.route == "back", driving and now.via ~= nil and not byAir)
	paint("cop", `Bent cop\n{Theme.money(PLAN.CopPrice)}`, now.cop, driving)
	paint("hired", `Hired lookout\n{Theme.money(PLAN.LookoutPrice)}`, now.lookout, driving)
end

-- The heist as the server last told it (nil: there isn't one).
function HeistPlan.set(update: Types.HeistUpdate?)
	local first = plan == nil
	plan = update and update.plan
	stage = update and update.stage
	small = if update and update.where then (Config.Heist :: any)[update.where].Small else "car"
	if not plan then
		open = false
	elseif first and not plan.locked then
		open = true
	end
	refresh()
end

local function action(name: string, keys: { Enum.KeyCode }, parent: InputContext, pressed: () -> ())
	local inputAction = Instance.new("InputAction")
	inputAction.Name = name
	inputAction.Type = Enum.InputActionType.Bool
	for _, code in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = code
		binding.Parent = inputAction
	end
	inputAction.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() then
			pressed()
		end
	end)
	inputAction.Parent = parent
end

local function toggle()
	open = not open
	refresh()
end

function HeistPlan.init()
	local gui = Theme.new("ScreenGui", {
		Name = "HeistPlan",
		ResetOnSpawn = false,
		DisplayOrder = 3,
		Parent = player:WaitForChild("PlayerGui"),
	})
	panel = Theme.panel({
		Name = "Panel",
		Visible = false,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(330, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Theme.padding(12, 10).Parent = panel
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = panel })
	-- (on a phone there isn't the height for all of it)
	local scale = Theme.new("UIScale", { Parent = panel })
	local function fit()
		scale.Scale = if Theme.shortScreen() then 0.72 else 1
	end
	fit()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	local head = Theme.new("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 1, Parent = panel })
	Theme.label({ Text = "The plan", Font = F.Bold, TextSize = 18, TextColor3 = C.Accent, Size = UDim2.new(1, -36, 1, 0), Parent = head })
	local close = Theme.closeButton({ Name = "Close", Size = UDim2.fromOffset(28, 28), AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Parent = head })
	close.Activated:Connect(toggle)

	local order = 1
	local function row(name: string, caption: string, buttons: { { id: string, action: string, value: string? } })
		order += 1
		captions[name] = Theme.caption(caption, { Name = `{name}Caption`, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = order, Parent = panel })
		order += 1
		local line = Theme.new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = order, Parent = panel })
		Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = line })
		for i, spec in buttons do
			local button = Theme.button({
				Name = spec.id,
				Text = "",
				TextSize = 13,
				TextWrapped = true,
				LayoutOrder = i,
				Size = UDim2.new(1 / #buttons, -8 * (#buttons - 1) / #buttons, 1, 0),
				Parent = line,
			})
			choices[spec.id] = button
			button.Activated:Connect(function()
				if button.Active then
					send(spec.action, spec.value or small)
				end
			end)
		end
	end
	row("roles", "Roles", {
		{ id = "muscle", action = "role", value = "muscle" },
		{ id = "lookout", action = "role", value = "lookout" },
		{ id = "talker", action = "role", value = "talker" },
	})
	order += 1
	hint = Theme.label({
		Name = "Hint",
		TextSize = 13,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Size = UDim2.new(1, 0, 0, 14),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = panel,
	})
	row("getaway", "Getaway", { { id = "van", action = "vehicle", value = "van" }, { id = "small", action = "vehicle" } })
	row("route", "Way out", { { id = "straight", action = "route", value = "straight" }, { id = "back", action = "route", value = "back" } })
	row("help", "Paid help", { { id = "cop", action = "help", value = "cop" }, { id = "hired", action = "help", value = "lookout" } })

	openButton = Theme.button({
		Name = "Open",
		Visible = false,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(96, 34),
		Parent = gui,
	})
	openButton.Activated:Connect(toggle)
	spikesButton = Theme.button({
		Name = "Spikes",
		Visible = false,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(170, 40),
		BackgroundColor3 = C.Accent,
		TextColor3 = C.OnAccent,
		Parent = gui,
	})
	spikesButton.Activated:Connect(function()
		send("spikes")
	end)

	planContext = Instance.new("InputContext")
	planContext.Name = "HeistPlan"
	planContext.Enabled = false
	action("Toggle", { Enum.KeyCode.H }, planContext, toggle)
	planContext.Parent = gui
	spikesContext = Instance.new("InputContext")
	spikesContext.Name = "HeistSpikes"
	spikesContext.Enabled = false
	action("Throw", { Enum.KeyCode.G, Enum.KeyCode.ButtonX }, spikesContext, function()
		send("spikes")
	end)
	spikesContext.Parent = gui

	player:GetAttributeChangedSignal("HeistRole"):Connect(refresh)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	-- getting in and out of the getaway
	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid:GetPropertyChangedSignal("SeatPart"):Connect(refresh)
		refresh()
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return HeistPlan
