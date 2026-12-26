--!strict
-- The bar of what the player's carrying, along the bottom: a picture of each thing, turned the same
-- way, in its own finish, with a small count (rounds left, or how many). It takes the place of
-- Roblox's own bar, which can only write their names. Number keys, a click or a tap take one out and
-- put it away again; the bumpers go through them on a gamepad.
--
-- The pictures are the tools themselves, seen by a ViewportFrame, and are only drawn again when one
-- changes, so they cost next to nothing.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Stage = require(script.Parent.Parent.UI.Stage)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors

local HotbarController = {}

local SLOT, GAP = 62, 6
-- from the bottom of the screen: the heat panel stands just above
local MARGIN = 8
-- narrower than this, everything's drawn smaller to fit
local FULL_WIDTH = 1000
-- on a touch screen it keeps between the thumbstick and the phone's button (PhoneController): how much
-- each takes of its side
local TOUCH_LEFT, TOUCH_RIGHT, TOUCH_SCALE = 112, 228, 0.8
-- which way a thing points in its picture: up to the right
local TILT = math.rad(40)
-- behind the pictures: light enough for dark metal to show, and brighter for what's in hand
local TILE, TILE_OUT = Color3.fromRGB(122, 110, 178), Color3.fromRGB(168, 152, 232)

local NUMBERS = {
	Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five,
	Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine, Enum.KeyCode.Zero,
}

local order: { [string]: number } = {}
for i, weapon in Weapons.List do
	order[weapon.Id] = i
end

type Slot = {
	tool: Tool,
	button: TextButton,
	scale: UIScale,
	edge: UIStroke,
	view: ViewportFrame,
	key: TextLabel,
	count: TextLabel,
	connections: { RBXScriptConnection },
	stale: boolean,
}

local gui: ScreenGui
local bar: Frame
local slots: { Slot } = {}
local dirty = true

---------------------------------------------------------------------------------------------------
-- Pictures
---------------------------------------------------------------------------------------------------

-- The tool from its right side, filling the picture whatever its size.
local function draw(slot: Slot)
	slot.stale = false
	local view = slot.view
	view:ClearAllChildren()
	local handle = slot.tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	-- the picture's own way up: across is the way it points
	local across = CFrame.Angles(TILT, 0, 0)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in slot.tool:GetDescendants() do
		if not part:IsA("BasePart") or part.Transparency >= 1 then
			continue
		end
		local copy = part:Clone()
		for _, child in copy:GetChildren() do
			if not child:IsA("DataModelMesh") and not child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		copy.Anchored = true
		copy.LocalTransparencyModifier = 0
		copy.CFrame = across * handle.CFrame:ToObjectSpace(part.CFrame)
		copy.Parent = view
		local half = part.Size / 2
		for x = -1, 1, 2 do
			for y = -1, 1, 2 do
				for z = -1, 1, 2 do
					local corner = copy.CFrame * Vector3.new(half.X * x, half.Y * y, half.Z * z)
					low, high = low:Min(corner), high:Max(corner)
				end
			end
		end
	end
	if low.X > high.X then
		return
	end
	local middle, size = (low + high) / 2, high - low
	local camera = Instance.new("Camera")
	-- (from far off, so nothing's stretched)
	camera.FieldOfView = 8
	local span = math.max(size.Y, size.Z) * 1.03
	local away = span / 2 / math.tan(math.rad(4)) + size.X / 2
	camera.CFrame = CFrame.lookAt(middle + Vector3.new(away, 0, 0), middle)
	camera.Parent = view
	view.CurrentCamera = camera
end

---------------------------------------------------------------------------------------------------
-- Slots
---------------------------------------------------------------------------------------------------

local function humanoidOf(): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

-- At the wheel both hands are busy, and the dashboard's where the bar goes.
local function driving(): boolean
	local humanoid = humanoidOf()
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and seat:IsA("VehicleSeat")
end

local function usable(): boolean
	return gui.Enabled and bar.Visible and not Stage.active() and not GuiService.MenuIsOpen and UserInputService:GetFocusedTextBox() == nil
end

-- Takes it out, or puts it away if it's out already.
local function choose(slot: Slot?)
	local humanoid = humanoidOf()
	if not slot or not humanoid or not usable() then
		return
	end
	if slot.tool.Parent == player.Character then
		humanoid:UnequipTools()
	else
		humanoid:EquipTool(slot.tool)
	end
end

-- The next one along, with empty hands between the last and the first.
local function cycle(by: number)
	local humanoid = humanoidOf()
	if not humanoid or not usable() or #slots == 0 then
		return
	end
	local now = 0
	for i, slot in slots do
		if slot.tool.Parent == player.Character then
			now = i
		end
	end
	local to = (now + by) % (#slots + 1)
	if to == 0 then
		humanoid:UnequipTools()
	else
		humanoid:EquipTool(slots[to].tool)
	end
end

local function showCount(slot: Slot)
	local tool = slot.tool
	local ammo, left = tool:GetAttribute("Ammo") :: number?, tool:GetAttribute("Left") :: number?
	slot.count.Text = if ammo then tostring(ammo) elseif left then `x{left}` else ""
	slot.count.TextColor3 = if ammo == 0 then C.Danger else C.Text
end

local function showOut(slot: Slot)
	local out = slot.tool.Parent == player.Character
	slot.edge.Color = if out then C.Accent else C.Ink
	slot.button.BackgroundColor3 = if out then TILE_OUT else TILE
	slot.scale.Scale = if out then 1.08 else 1
	slot.button.ZIndex = if out then 2 else 1
end

local function newSlot(tool: Tool): Slot
	local button = Theme.new("TextButton", {
		Name = tool.Name,
		Text = "",
		AutoButtonColor = true,
		BackgroundColor3 = TILE,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(SLOT, SLOT),
		Parent = bar,
	}, {
		Theme.corner(14),
		-- lighter at the top, so what's in it stands out
		Theme.new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(176, 170, 196)), Rotation = 90 }),
	})
	local edge = Theme.ink(2.5)
	edge.Parent = button
	local scale = Theme.new("UIScale", { Parent = button })
	local view = Theme.new("ViewportFrame", {
		Name = "Picture",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -4, 1, -4),
		Ambient = Color3.fromRGB(206, 202, 216),
		LightColor = Color3.fromRGB(255, 248, 234),
		LightDirection = Vector3.new(-1, -1.4, -0.4),
		Parent = button,
	})
	local function small(name: string, props: { [string]: any }): TextLabel
		props.Name = name
		props.TextSize = 13
		props.Size = UDim2.fromOffset(30, 14)
		props.ZIndex = 3
		props.Parent = button
		local label = Theme.label(props)
		Theme.new("UIStroke", { Color = C.Ink, Thickness = 2, Parent = label })
		return label
	end
	local slot: Slot = {
		tool = tool,
		button = button,
		scale = scale,
		edge = edge,
		view = view,
		key = small("Key", { Position = UDim2.fromOffset(6, 4), TextColor3 = C.Text }),
		count = small("Count", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -6, 1, -4), TextXAlignment = Enum.TextXAlignment.Right }),
		connections = {},
		stale = true,
	}
	table.insert(slot.connections, button.Activated:Connect(function()
		choose(slot)
	end))
	for _, name in { "Ammo", "Left" } do
		table.insert(slot.connections, tool:GetAttributeChangedSignal(name):Connect(function()
			showCount(slot)
		end))
	end
	-- (a new finish arrives as an attribute and new colors, in no set order)
	table.insert(slot.connections, tool:GetAttributeChangedSignal("Finish"):Connect(function()
		task.delay(0.4, function()
			slot.stale = true
		end)
	end))
	-- (its parts can come in after it)
	table.insert(slot.connections, tool.DescendantAdded:Connect(function(child)
		if child:IsA("BasePart") then
			slot.stale = true
		end
	end))
	showCount(slot)
	return slot
end

local function dropSlot(slot: Slot)
	for _, connection in slot.connections do
		connection:Disconnect()
	end
	slot.button:Destroy()
end

-- One slot for each tool there is, in the usual order.
local function refresh()
	dirty = false
	local tools: { Tool } = {}
	for _, holder in { player.Character :: Instance?, player:FindFirstChildOfClass("Backpack") :: Instance? } do
		if holder then
			for _, tool in holder:GetChildren() do
				if tool:IsA("Tool") then
					table.insert(tools, tool)
				end
			end
		end
	end
	table.sort(tools, function(a, b)
		local x, y = order[a:GetAttribute("Weapon") :: string] or 99, order[b:GetAttribute("Weapon") :: string] or 99
		return if x ~= y then x < y else a.Name < b.Name
	end)
	local kept: { [Tool]: Slot } = {}
	for _, slot in slots do
		if table.find(tools, slot.tool) then
			kept[slot.tool] = slot
		else
			dropSlot(slot)
		end
	end
	slots = {}
	for i, tool in tools do
		local slot = kept[tool] or newSlot(tool)
		slots[i] = slot
		slot.button.LayoutOrder = i
		slot.key.Text = if i <= #NUMBERS then tostring(i % 10) else ""
		showOut(slot)
	end
end

local function watch(holder: Instance)
	local function changed(child: Instance)
		if child:IsA("Tool") then
			dirty = true
		end
	end
	holder.ChildAdded:Connect(changed)
	holder.ChildRemoved:Connect(changed)
	dirty = true
end

function HotbarController.init()
	gui = Theme.new("ScreenGui", { Name = "Hotbar", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true, Parent = player:WaitForChild("PlayerGui") })
	bar = Theme.new("Frame", {
		Name = "Bar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -MARGIN),
		Size = UDim2.fromOffset(0, SLOT),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = gui,
	}, {
		Theme.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, GAP),
		}),
	})
	local fit = Theme.new("UIScale", { Parent = bar })

	-- Roblox's own bar stays off (it isn't always ready to be told at the start)
	task.spawn(function()
		while not pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false) do
			task.wait(0.5)
		end
	end)

	local context = Instance.new("InputContext")
	context.Name = "Hotbar"
	context.Sink = false
	local function action(name: string, key: Enum.KeyCode, run: () -> ())
		local pressed = Instance.new("InputAction")
		pressed.Name = name
		pressed.Type = Enum.InputActionType.Bool
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = pressed
		pressed.Pressed:Connect(run)
		pressed.Parent = context
	end
	for i, key in NUMBERS do
		action(`Slot{i}`, key, function()
			choose(slots[i])
		end)
	end
	action("Next", Enum.KeyCode.ButtonR1, function()
		cycle(1)
	end)
	action("Previous", Enum.KeyCode.ButtonL1, function()
		cycle(-1)
	end)
	context.Parent = gui

	player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			watch(child)
		end
	end)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		watch(backpack)
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end

	RunService.Heartbeat:Connect(function()
		if dirty then
			refresh()
		end
		local shown = #slots > 0 and not driving() and humanoidOf() ~= nil
		if bar.Visible ~= shown then
			bar.Visible = shown
		end
		if not shown then
			return
		end
		local camera = workspace.CurrentCamera
		local width = if camera then camera.ViewportSize.X else FULL_WIDTH
		local size, middle = math.clamp(width / FULL_WIDTH, 0.62, 1), width / 2
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			local room = width - TOUCH_LEFT - TOUCH_RIGHT
			local full = #slots * (SLOT + GAP) - GAP
			size = math.clamp(room / full, 0.5, TOUCH_SCALE)
			-- (in the middle of the screen when it's short enough)
			local half = full * size / 2
			middle = math.clamp(middle, TOUCH_LEFT + half, math.max(TOUCH_LEFT + half, width - TOUCH_RIGHT - half))
		end
		if math.abs(bar.Position.X.Offset - middle) >= 1 then
			bar.Position = UDim2.new(0, math.round(middle), 1, -MARGIN)
		end
		if fit.Scale ~= size then
			fit.Scale = size
		end
		local keys = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		for _, slot in slots do
			slot.key.Visible = keys
			if slot.stale then
				draw(slot)
			end
		end
	end)
end

return HotbarController
