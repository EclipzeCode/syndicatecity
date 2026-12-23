--!strict
-- v0.6 the full-screen map: the whole island north-up, drawn like the GPS's map (GpsApp.drawBase).
-- Drag to move it, scroll, pinch or use + and - to zoom. The places worth knowing show as pins:
-- tap one to go there. Tap anywhere else to drop a waypoint the GPS (and the pin in the world,
-- UI.WaypointPin) takes you to; Clear goes back to the job. Center brings the map back to you.
-- Opens from the phone's Map icon, the GPS's Full map button, or M; Escape or the cross closes it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GpsApp = require(script.Parent.GpsApp)
local MateBlips = require(script.Parent.MateBlips)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local FullMap = {}

local SCALE = GpsApp.SCALE
-- how far the map zooms in (UIScale on top of SCALE) and the zoom it opens at
local MAX_ZOOM = 4
local OPEN_ZOOM = 0.5
-- the island plus the sea around it, in studs, for the farthest zoom out
local WORLD_SPAN = Vector2.new(8600, 5600)
-- a press that moves less than this (pixels) is a tap, not a drag
local TAP_SLOP = 8
-- route line width, in pixels at any zoom
local ROUTE_PIXELS = 5

local gui: ScreenGui
local panel: Frame
local mapArea: Frame
local world: Frame
local zoomScale: UIScale
local baseLayer: Frame
local routeLayer: Frame
local zoneLayer: Frame
local zonesShown: { GpsApp.Zone }? = nil
local pinLayer: Frame
local mates: MateBlips.Layer
local arrow: TextLabel
local targetPin: Frame
local subtitle: TextLabel
local clearButton: TextButton
local noSignal: TextLabel
local placePins: { Frame } = {}
-- GpsApp's marks (a heist's guards and cameras), drawn small
local markPins: { Frame } = {}
local built = false
local isOpen = false

local focus = Vector2.zero
local zoom = OPEN_ZOOM
local routeKey = ""
local routeTimer = math.huge
local hint: string? = nil
local hintUntil = 0

local function myPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position else nil
end

local function toMap(p: Vector3): UDim2
	return UDim2.fromOffset(p.X * SCALE, p.Z * SCALE)
end

local function minZoom(): number
	local size = mapArea.AbsoluteSize
	local fit = math.min(size.X / WORLD_SPAN.X, size.Y / WORLD_SPAN.Y) / SCALE
	return math.max(0.02, fit)
end

local function center(): Vector2
	return mapArea.AbsolutePosition + mapArea.AbsoluteSize / 2
end

-- The world point (X, Z) under a screen position.
local function toWorld(screen: Vector2): Vector2
	return focus + (screen - center()) / (SCALE * zoom)
end

local function place()
	zoom = math.clamp(zoom, minZoom(), MAX_ZOOM)
	zoomScale.Scale = zoom
	world.Position = UDim2.new(0.5, -focus.X * SCALE * zoom, 0.5, -focus.Y * SCALE * zoom)
end

-- Zooms by `factor` keeping the point under `screen` where it is.
local function zoomAt(factor: number, screen: Vector2)
	local before = toWorld(screen)
	zoom = math.clamp(zoom * factor, minZoom(), MAX_ZOOM)
	place()
	focus += before - toWorld(screen)
	place()
end

local function showHint(text: string)
	hint = text
	hintUntil = os.clock() + 3
end

-- the ground under a spot, for the waypoint's height (the pin in the world stands on it)
local function groundAt(x: number, z: number): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local hit = workspace:Raycast(Vector3.new(x, 800, z), Vector3.new(0, -1600, 0), params)
	return Vector3.new(x, if hit then hit.Position.Y else 1, z)
end

local function drawRoute()
	routeLayer:ClearAllChildren()
	local here = myPosition()
	local target, _, color = GpsApp.destination()
	if not here or not target then
		return
	end
	local path = GpsApp.routeBetween(here, target)
	local width = ROUTE_PIXELS / zoom
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		Theme.new("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = toMap((a + b) / 2),
			Size = UDim2.fromOffset(flat.Magnitude * SCALE + width, width),
			Rotation = math.deg(math.atan2(flat.Z, flat.X)),
			Parent = routeLayer,
		}, { Theme.corner(math.floor(width / 2)) })
	end
end

local function build()
	if built or not GpsApp.ensureMap() then
		return
	end
	built = true
	noSignal.Visible = false
	GpsApp.drawBase(baseLayer)
	for _, info in GpsApp.places() do
		local style = GpsApp.PLACE_STYLE[info.kind]
		local pinButton = Theme.new("TextButton", {
			Name = info.name,
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = style.color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = toMap(info.position),
			ZIndex = 2,
			Parent = pinLayer,
		}, { Theme.corner(100), Theme.new("UIStroke", { Color = Color3.fromRGB(20, 22, 30), Thickness = 2 }) })
		Theme.label({
			Text = style.glyph,
			Font = F.Heavy,
			TextScaled = true,
			TextColor3 = Color3.fromRGB(20, 22, 30),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(0.8, 0.8),
			Position = UDim2.fromScale(0.1, 0.1),
			ZIndex = 2,
			Parent = pinButton,
		})
		pinButton.MouseEnter:Connect(function()
			showHint(`{info.name} · {style.label}`)
		end)
		pinButton.Activated:Connect(function()
			GpsApp.choosePlace(info)
			showHint(`Going to {info.name}`)
			routeTimer = math.huge
		end)
		table.insert(placePins, pinButton)
	end
end

function FullMap.open()
	if isOpen then
		return
	end
	isOpen = true
	gui.Enabled = true
	build()
	local here = myPosition()
	if here then
		focus = Vector2.new(here.X, here.Z)
	end
	zoom = OPEN_ZOOM
	place()
	routeTimer = math.huge
end

function FullMap.close()
	isOpen = false
	gui.Enabled = false
end

function FullMap.toggle()
	if isOpen then
		FullMap.close()
	else
		FullMap.open()
	end
end

function FullMap.isOpen(): boolean
	return isOpen
end

local function update(dt: number)
	if not built then
		build()
		if not built then
			return
		end
	end
	place()
	local here = myPosition()
	-- the player's arrow, pointing where they face (or drive)
	if here then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		local look = if seat then seat.CFrame.LookVector else (workspace.CurrentCamera :: Camera).CFrame.LookVector
		arrow.Visible = true
		arrow.Position = toMap(here)
		arrow.Size = UDim2.fromOffset(30 / zoom, 30 / zoom)
		arrow.TextSize = math.max(1, math.floor(28 / zoom))
		arrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
	else
		arrow.Visible = false
	end
	for _, pinButton in placePins do
		pinButton.Size = UDim2.fromOffset(24 / zoom, 24 / zoom)
	end
	mates.update(zoom, 0)
	local areas = GpsApp.zones()
	if areas ~= zonesShown then
		zonesShown = areas
		zoneLayer:ClearAllChildren()
		for _, area in areas do
			GpsApp.drawZone(zoneLayer, area)
		end
	end
	local marks = GpsApp.marks()
	for i, mark in marks do
		local m = markPins[i]
		if not m then
			m = Theme.new("Frame", {
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 3,
				Parent = pinLayer,
			}, { Theme.corner(100), Theme.new("UIStroke", { Color = Color3.fromRGB(20, 22, 30), Thickness = 2 }) })
			markPins[i] = m
		end
		m.Visible = true
		m.BackgroundColor3 = mark.color
		m.Position = toMap(mark.position)
		m.Size = UDim2.fromOffset((mark.size or 12) / zoom, (mark.size or 12) / zoom)
	end
	for i = #marks + 1, #markPins do
		markPins[i].Visible = false
	end
	-- where the GPS is going, and the way there
	local target, name, color = GpsApp.destination()
	targetPin.Visible = target ~= nil
	if target then
		targetPin.Position = toMap(target)
		targetPin.Size = UDim2.fromOffset(22 / zoom, 22 / zoom)
		targetPin.BackgroundColor3 = color
	end
	routeTimer += dt
	local key = `{target}|{math.floor(math.log(zoom) * 8)}`
	if key ~= routeKey or routeTimer > 1 then
		routeKey = key
		routeTimer = 0
		drawRoute()
	end
	clearButton.Visible = GpsApp.hasChoice()
	if hint and os.clock() < hintUntil then
		subtitle.Text = hint
	elseif target and here then
		subtitle.Text = `Going to {name} · {Theme.distance(Vector3.new(target.X - here.X, 0, target.Z - here.Z).Magnitude)}`
	else
		subtitle.Text = "Tap the map to drop a waypoint, or a pin to go there"
	end
end

function FullMap.init()
	gui = Theme.new("ScreenGui", {
		Name = "FullMap",
		Enabled = false,
		ResetOnSpawn = false,
		DisplayOrder = 20,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- the world dims behind it; a tap there (outside the panel) closes it. A plain frame: a frame
	-- over a button doesn't stop the button's click, so a button here would close on map taps.
	local backdrop = Theme.new("Frame", {
		Active = true,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	panel = Theme.new("Frame", {
		Name = "Panel",
		BackgroundColor3 = P.Screen,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -48, 1, -48),
		Parent = gui,
	}, { Theme.corner(18), Theme.ink(3), Theme.new("UISizeConstraint", { MaxSize = Vector2.new(1400, 900) }) })
	backdrop.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local at = Vector2.new(input.Position.X, input.Position.Y) - panel.AbsolutePosition
		local size = panel.AbsoluteSize
		if at.X < 0 or at.Y < 0 or at.X > size.X or at.Y > size.Y then
			FullMap.close()
		end
	end)
	-- the header: title, what's going on, and the buttons
	Theme.label({ Text = "Map", Font = F.Bold, TextSize = 24, Size = UDim2.fromOffset(80, 28), Position = UDim2.fromOffset(18, 10), Parent = panel })
	subtitle = Theme.label({ TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, -340, 0, 18), Position = UDim2.fromOffset(18, 38), Parent = panel })
	local close = Theme.closeButton({ Size = UDim2.fromOffset(36, 36), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Parent = panel })
	close.Activated:Connect(FullMap.close)
	local centerButton = Theme.button({
		Text = "Center",
		TextSize = 14,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(84, 36),
		Position = UDim2.new(1, -60, 0, 14),
		Parent = panel,
	})
	centerButton.Activated:Connect(function()
		local here = myPosition()
		if here then
			focus = Vector2.new(here.X, here.Z)
			place()
		end
	end)
	clearButton = Theme.button({
		Text = "Clear",
		TextSize = 14,
		Visible = false,
		BackgroundColor3 = C.Danger,
		TextColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(84, 36),
		Position = UDim2.new(1, -152, 0, 14),
		Parent = panel,
	})
	clearButton.Activated:Connect(function()
		GpsApp.choosePlace(nil)
		showHint("Back to the job")
		routeTimer = math.huge
	end)

	-- the map: the sea behind, the map's layers in a frame the UIScale zooms
	mapArea = Theme.new("Frame", {
		Name = "MapArea",
		BackgroundColor3 = Color3.fromRGB(36, 96, 148),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = true,
		Size = UDim2.new(1, -28, 1, -78),
		Position = UDim2.fromOffset(14, 64),
		Parent = panel,
	}, { Theme.corner(12) })
	world = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = mapArea })
	zoomScale = Theme.new("UIScale", { Parent = world })
	baseLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	zoneLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	routeLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	pinLayer = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Parent = world })
	mates = MateBlips.layer(pinLayer, SCALE)
	targetPin = Theme.new("Frame", {
		Visible = false,
		BackgroundColor3 = C.Dropoff,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 3,
		Parent = world,
	}, { Theme.corner(100), Theme.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3 }) })
	arrow = Theme.label({
		Text = "▲",
		Font = F.Heavy,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = Color3.fromRGB(30, 90, 200),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 4,
		Parent = world,
	})
	noSignal = Theme.label({
		Text = "Waiting for the map…",
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
		Parent = mapArea,
	})
	-- zoom buttons, bottom right of the map (for a trackpad, or no pinch)
	for i, step in { { "+", 1.5 }, { "-", 1 / 1.5 } } do
		local zoomButton = Theme.button({
			Text = step[1] :: string,
			TextSize = 22,
			AnchorPoint = Vector2.new(1, 1),
			Size = UDim2.fromOffset(40, 40),
			Position = UDim2.new(1, -10, 1, -10 - (2 - i) * 48),
			ZIndex = 6,
			Parent = mapArea,
		})
		zoomButton.Activated:Connect(function()
			zoomAt(step[2] :: number, center())
		end)
	end

	-- drag to pan; a press that doesn't move is a tap: a waypoint there
	local pressing: InputObject? = nil
	local pressStart = Vector2.zero
	local focusStart = Vector2.zero
	local moved = false
	mapArea.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if pressing then
				-- a second finger: a pinch, never a tap
				moved = true
				return
			end
			pressing = input
			pressStart = Vector2.new(input.Position.X, input.Position.Y)
			focusStart = focus
			moved = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		-- the wheel zooms where the pointer is, over the map (a frame doesn't get wheel input
		-- itself)
		if isOpen and input.UserInputType == Enum.UserInputType.MouseWheel then
			local at = Vector2.new(input.Position.X, input.Position.Y)
			local offset = at - mapArea.AbsolutePosition
			local size = mapArea.AbsoluteSize
			if offset.X >= 0 and offset.Y >= 0 and offset.X <= size.X and offset.Y <= size.Y then
				zoomAt(if input.Position.Z > 0 then 1.25 else 1 / 1.25, at)
			end
			return
		end
		local press = pressing
		if not press or not isOpen then
			return
		end
		local follows = (press.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) or input == press
		if not follows then
			return
		end
		local delta = Vector2.new(input.Position.X, input.Position.Y) - pressStart
		if delta.Magnitude > TAP_SLOP then
			moved = true
		end
		if moved then
			focus = focusStart - delta / (SCALE * zoom)
			place()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local press = pressing
		if not press or (input ~= press and input.UserInputType ~= press.UserInputType) then
			return
		end
		pressing = nil
		if not moved and isOpen then
			local spot = toWorld(Vector2.new(input.Position.X, input.Position.Y))
			GpsApp.chooseWaypoint(groundAt(spot.X, spot.Y))
			showHint("Waypoint set")
			routeTimer = math.huge
		end
	end)
	local pinchStart = zoom
	UserInputService.TouchPinch:Connect(function(positions: { Vector2 }, scale: number, _velocity: number, state: Enum.UserInputState)
		if not isOpen then
			return
		end
		moved = true
		if state == Enum.UserInputState.Begin then
			pinchStart = zoom
		elseif state == Enum.UserInputState.Change and #positions >= 2 then
			local mid = (positions[1] + positions[2]) / 2
			zoomAt(pinchStart * scale / zoom, mid)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if isOpen and input.KeyCode == Enum.KeyCode.Escape then
			FullMap.close()
		end
		local _ = gameProcessed
	end)
	RunService.RenderStepped:Connect(function(dt)
		if isOpen then
			update(dt)
		end
	end)
end

return FullMap
