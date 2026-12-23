--!strict
-- What the driving displays are made of, so a car's, a boat's and a plane's match
-- (CarHudController, FlightHudController): a speed gauge, bars with an icon, little lights, the
-- strip of key hints, and the buttons for a touch screen.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

local Dash = {}

export type Icon = "fuel" | "bolt" | "lamp" | "brake" | "throttle" | "door" | "up" | "down" | "crate" | "speed" | "horn" | "radio" | "spikes" | "emp"

-- An icon in a `size` square, drawn from plain shapes. Returns it, and how to color it.
function Dash.icon(parent: Instance, kind: Icon, size: number, props: { [string]: any }?): (Frame, (Color3) -> ())
	local holder = Theme.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Parent = parent })
	for key, value in props or {} do
		(holder :: any)[key] = value
	end
	local solid: { GuiObject } = {}
	local lines: { UIStroke } = {}
	-- (in twentieths of the icon)
	local u = size / 20
	local function bar(x: number, y: number, w: number, h: number, turn: number?, round: number?): Frame
		local f = Theme.new("Frame", {
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x * u, y * u),
			Size = UDim2.fromOffset(w * u, h * u),
			Rotation = turn or 0,
			Parent = holder,
		}, { Theme.corner(math.ceil((round or 1) * u)) })
		table.insert(solid, f)
		return f
	end
	local function ring(x: number, y: number, across: number, thick: number)
		local f = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x * u, y * u), Size = UDim2.fromOffset(across * u, across * u), Parent = holder }, { Theme.corner(100) })
		table.insert(lines, Theme.new("UIStroke", { Thickness = thick * u, Parent = f }))
	end
	if kind == "fuel" then
		-- a pump: its body with a window, its foot, and the hose
		bar(8, 10, 10, 15, 0, 2)
		bar(8, 18.5, 13, 2)
		bar(15.5, 11, 1.8, 10)
		bar(14.2, 5.5, 4, 1.8, 45)
		local window = bar(8, 6.5, 6, 4)
		window.BackgroundColor3 = C.Track
		table.remove(solid, table.find(solid, window :: GuiObject) :: number)
	elseif kind == "bolt" then
		bar(11.5, 6, 4, 11, 28)
		bar(10, 10, 9, 3)
		bar(8.5, 14, 4, 11, 28)
	elseif kind == "lamp" then
		-- a headlight and its beams
		bar(13.5, 10, 8, 13, 0, 4)
		for i = -1, 1 do
			bar(4.5, 10 + i * 4.5, 6, 1.8, -10)
		end
	elseif kind == "brake" then
		ring(10, 10, 14, 2)
		bar(10, 8.5, 2.4, 7)
		bar(10, 14, 2.4, 2.4)
	elseif kind == "radio" then
		-- a set with its aerial up
		bar(10, 12, 17, 10, 0, 2)
		bar(13, 4.5, 1.6, 8, 40)
	elseif kind == "horn" then
		-- a trumpet and what comes out of it
		bar(4.5, 10, 5, 5, 0, 1)
		bar(8.5, 10, 4, 8)
		bar(11.5, 10, 2.5, 13, 0, 1)
		bar(16.5, 10, 4, 1.8)
		bar(16, 5, 4, 1.8, -35)
		bar(16, 15, 4, 1.8, 35)
	elseif kind == "spikes" then
		-- three points on a strip
		bar(10, 16, 18, 3)
		for i = -1, 1 do
			bar(10 + i * 5.5 - 0.9, 10, 1.8, 9, 12)
			bar(10 + i * 5.5 + 0.9, 10, 1.8, 9, -12)
		end
	elseif kind == "emp" then
		ring(10, 10, 17, 1.6)
		bar(11, 7.4, 2.4, 6.4, 28)
		bar(10, 10, 5.6, 2)
		bar(9, 12.6, 2.4, 6.4, 28)
	elseif kind == "throttle" then
		ring(10, 10, 14, 2)
		bar(12, 8, 2.4, 8, 45)
	elseif kind == "speed" then
		for i = 0, 2 do
			bar(5 + i * 5, 10, 3, 6 + i * 4)
		end
	elseif kind == "door" then
		bar(7, 10, 9, 16)
		bar(14.5, 10, 8, 2.4)
		bar(16.4, 7.9, 6, 2.4, 45)
		bar(16.4, 12.1, 6, 2.4, -45)
	elseif kind == "up" or kind == "down" then
		local s = if kind == "up" then 1 else -1
		bar(6.6, 10 + s, 10, 3, -45 * s)
		bar(13.4, 10 + s, 10, 3, 45 * s)
	elseif kind == "crate" then
		ring(10, 10, 14, 2)
		bar(10, 10, 14, 2.2)
		bar(10, 10, 2.2, 14)
	end
	local function tint(color: Color3)
		for _, shape in solid do
			shape.BackgroundColor3 = color
		end
		for _, line in lines do
			line.Color = color
		end
	end
	tint(C.TextDim)
	return holder, tint
end

---------------------------------------------------------------------------------------------------
-- The speed gauge
---------------------------------------------------------------------------------------------------

local SWEEP = 250 -- degrees, centered on straight up
local SEGMENTS = 41

export type Gauge = {
	-- the top of the scale, and where the color changes: past `limit`, and under `floor` (a stall)
	scale: (max: number, limit: number?, floor: number?) -> (),
	-- eases toward it, like a real one
	set: (speed: number, dt: number) -> (),
	letter: TextLabel,
	frame: Frame,
}

-- A ring of marks that light up with the speed, the number big in the middle.
function Dash.gauge(parent: Instance, size: number): Gauge
	local dial = Theme.new("Frame", { Name = "Speed", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Parent = parent })
	local marks: { Frame } = {}
	for i = 1, SEGMENTS do
		local spoke = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Rotation = -SWEEP / 2 + (i - 1) / (SEGMENTS - 1) * SWEEP,
			Parent = dial,
		})
		marks[i] = Theme.new("Frame", {
			BackgroundColor3 = C.Track,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(5, 14),
			Parent = spoke,
		}, { Theme.corner(3) })
	end
	local number = Theme.label({
		Name = "Number",
		Text = "0",
		Font = F.Heavy,
		TextSize = 46,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.fromOffset(100, 46),
		Parent = dial,
	})
	Theme.caption("mph", {
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.63),
		Size = UDim2.fromOffset(60, 13),
		Parent = dial,
	})
	local letter = Theme.label({
		Name = "Gear",
		Text = "P",
		Font = F.Heavy,
		TextSize = 22,
		TextColor3 = C.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.97),
		Size = UDim2.fromOffset(40, 22),
		Parent = dial,
	})
	local top, over, under = 100, math.huge, 0
	local shown = 0
	-- what each mark's showing, so only the ones that change are touched
	local painted: { Color3? } = {}
	local function paint()
		local reach = shown / top * (SEGMENTS - 1)
		local slow = shown < under
		for i, mark in marks do
			local at = (i - 1) / (SEGMENTS - 1) * top
			local red = at > over or (slow and at <= under)
			local lit = i - 1 <= reach and shown > 0.5
			local color = if lit then (if red then C.Wanted else C.HeatLow) elseif at > over or at < under then C.Wanted:Lerp(C.Track, 0.72) else C.Track
			if painted[i] ~= color then
				painted[i] = color
				mark.BackgroundColor3 = color
			end
		end
		number.Text = tostring(math.floor(shown + 0.5))
		number.TextColor3 = if shown > over or slow then C.Wanted else C.Text
	end
	return {
		scale = function(max: number, limit: number?, floor: number?)
			if max ~= top or (limit or math.huge) ~= over or (floor or 0) ~= under then
				top, over, under = max, limit or math.huge, floor or 0
				paint()
			end
		end,
		set = function(speed: number, dt: number)
			local before = shown
			shown += (speed - shown) * math.min(1, dt * 10)
			if math.abs(speed - shown) < 0.05 then
				shown = speed
			end
			if shown ~= before then
				paint()
			end
		end,
		letter = letter,
		frame = dial,
	}
end

---------------------------------------------------------------------------------------------------
-- Bars and lights
---------------------------------------------------------------------------------------------------

export type Bar = { row: Frame, track: Frame, set: (share: number, text: string, color: Color3) -> () }

-- An icon, a bar that fills, and what it says at the end.
function Dash.bar(parent: Instance, kind: Icon, order: number): Bar
	local row = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = order, Parent = parent })
	local _, tint = Dash.icon(row, kind, 18)
	local track, fill = Theme.bar({ Size = UDim2.new(1, -78, 0, 10), Position = UDim2.fromOffset(28, 4), Parent = row }, C.Cash)
	local text = Theme.label({
		Font = F.Bold,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.None,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 18),
		Parent = row,
	})
	return {
		row = row,
		track = track,
		set = function(share: number, words: string, color: Color3)
			fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
			fill.BackgroundColor3 = color
			text.Text = words
			tint(color)
		end,
	}
end

-- A round light with an icon in it, dark until it's on.
function Dash.light(parent: Instance, kind: Icon, order: number): (on: boolean, color: Color3) -> ()
	local chip = Theme.new("Frame", {
		BackgroundColor3 = C.Track,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(34, 34),
		LayoutOrder = order,
		Parent = parent,
	}, { Theme.corner(17) })
	local _, tint = Dash.icon(chip, kind, 18, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	local was: boolean? = nil
	return function(on: boolean, color: Color3)
		if was ~= on then
			was = on
			chip.BackgroundColor3 = if on then color else C.Track
			tint(if on then C.Ink else C.TextDim)
		end
	end
end

-- The speed limit as a road sign; it glows red past it.
function Dash.limitSign(parent: Instance, mph: number, order: number): (Frame, (over: boolean) -> ())
	local sign = Theme.new("Frame", { Name = "Limit", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromOffset(34, 34), LayoutOrder = order, Parent = parent }, { Theme.corner(17) })
	local rim = Theme.new("UIStroke", { Color = C.TextDim, Thickness = 3, Parent = sign })
	local text = Theme.label({ Text = tostring(mph), Font = F.Heavy, TextSize = 16, TextColor3 = C.Ink, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = sign })
	return sign, function(over: boolean)
		rim.Color = if over then C.Wanted else C.TextDim
		text.TextColor3 = if over then C.Wanted else C.Ink
	end
end

---------------------------------------------------------------------------------------------------
-- What the keys do
---------------------------------------------------------------------------------------------------

-- What to press, for the way the player's playing.
function Dash.key(key: string, pad: string, touch: string): string
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Touch then touch elseif input == Enum.PreferredInput.Gamepad then pad else key
end

export type Hint = { key: string, pad: string?, text: string }
export type Hints = { set: (id: string, list: { Hint }) -> (), update: (dt: number) -> (), clear: () -> () }

-- how long the hints stay up after getting in, and how long they take to go
local HINT_SECONDS = 7
local FADE_SECONDS = 0.35

-- A column of hints beside the display, `left` pixels in. They go after a few seconds; holding C (or
-- the right stick in) brings them back. None on a touch screen: its buttons say what they do.
function Dash.hints(gui: ScreenGui, left: number, scale: number): Hints
	local group = Theme.new("CanvasGroup", {
		Name = "Hints",
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, left, 1, -14),
		AutomaticSize = Enum.AutomaticSize.XY,
		Parent = gui,
	})
	Theme.new("UIScale", { Scale = scale, Parent = group })
	Theme.padding(4).Parent = group
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 5), Parent = group })

	local held = false
	local context = Instance.new("InputContext")
	context.Name = "DashHints"
	context.Enabled = false
	local action = Instance.new("InputAction")
	action.Name = "ShowControls"
	action.Type = Enum.InputActionType.Bool
	for _, key in { Enum.KeyCode.C, Enum.KeyCode.ButtonR3 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Parent = context
	action.Pressed:Connect(function()
		held = not UserInputService:GetFocusedTextBox()
	end)
	action.Released:Connect(function()
		held = false
	end)
	context.Parent = gui

	local shownId, list = "", {} :: { Hint }
	local left_, alpha = 0, 0

	local function build()
		for _, child in group:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		local rows = table.clone(list)
		table.insert(rows, { key = "C", pad = "RS", text = "Hold to see these" })
		for i, hint in rows do
			local key = if pad then hint.pad else hint.key
			if not key then
				continue
			end
			local row = Theme.new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), LayoutOrder = i, Parent = group })
			Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = row })
			local chip = Theme.label({
				Text = key,
				Font = F.Bold,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundColor3 = C.PanelRaised,
				BackgroundTransparency = 0,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(24, 22),
				LayoutOrder = 1,
				Parent = row,
			})
			Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7), Parent = chip })
			Theme.corner(7).Parent = chip
			Theme.ink(2).Parent = chip
			Theme.label({
				Text = hint.text,
				TextSize = 14,
				TextColor3 = if i == #rows then C.TextDim else C.Text,
				TextStrokeColor3 = C.Ink,
				TextStrokeTransparency = 0.25,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 22),
				LayoutOrder = 2,
				Parent = row,
			})
		end
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if shownId ~= "" then
			build()
			left_ = HINT_SECONDS
		end
	end)
	return {
		-- `id`: the same one again changes nothing
		set = function(id: string, now: { Hint })
			if id ~= shownId then
				shownId, list = id, now
				left_ = HINT_SECONDS
				context.Enabled = true
				build()
			end
		end,
		update = function(dt: number)
			left_ = math.max(0, left_ - dt)
			local on = (held or left_ > 0) and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch
			local want = if on then 1 else 0
			if alpha ~= want then
				local step = dt / FADE_SECONDS
				alpha = if want > alpha then math.min(want, alpha + step) else math.max(want, alpha - step)
				group.GroupTransparency = 1 - alpha
				group.Visible = alpha > 0
			end
		end,
		clear = function()
			if shownId ~= "" then
				shownId, held, alpha, left_ = "", false, 0, 0
				context.Enabled = false
				group.Visible = false
			end
		end,
	}
end

---------------------------------------------------------------------------------------------------
-- A touch screen's buttons
---------------------------------------------------------------------------------------------------

export type Press = { icon: Icon, text: string, big: boolean?, press: (down: boolean) -> () }
export type Buttons = { set: (id: string, list: { Press }) -> (), clear: () -> () }

-- Round buttons up the right-hand side, over the jump button, in two columns from the bottom. The
-- big ones are held (a brake, climb and dive).
function Dash.buttons(gui: ScreenGui): Buttons
	local holder = Theme.new("Frame", {
		Name = "Buttons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -112),
		Size = UDim2.fromOffset(190, 230),
		Visible = false,
		Parent = gui,
	})
	local shownId = ""
	local wanted = false
	local me = Players.LocalPlayer
	-- (beside the phone while it's out)
	local function shift()
		local phone = me:GetAttribute("PhoneWidth")
		holder.Position = if typeof(phone) == "number" then UDim2.new(1, -8 - phone, 1, -146) else UDim2.new(1, -14, 1, -112)
	end
	me:GetAttributeChangedSignal("PhoneWidth"):Connect(shift)
	shift()
	local function refresh()
		holder.Visible = wanted and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	return {
		set = function(id: string, list: { Press })
			if id == shownId then
				return
			end
			shownId = id
			for _, child in holder:GetChildren() do
				child:Destroy()
			end
			local down = { 0, 0 }
			for i, press in list do
				local column = (i - 1) % 2 + 1
				local size = if press.big then 76 else 62
				local button = Theme.new("TextButton", {
					Name = press.text,
					Text = "",
					AutoButtonColor = true,
					BackgroundColor3 = C.Panel,
					BackgroundTransparency = 0.15,
					BorderSizePixel = 0,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(1, -40 - (column - 1) * 88, 1, -down[column]),
					Size = UDim2.fromOffset(size, size),
					Parent = holder,
				}, { Theme.corner(size), Theme.ink(2.5) })
				down[column] += size + 10
				local _, tint = Dash.icon(button, press.icon, 24, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4) })
				tint(C.Text)
				Theme.label({
					Text = press.text,
					Font = F.Bold,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Center,
					TextTruncate = Enum.TextTruncate.None,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.76),
					Size = UDim2.fromOffset(size, 14),
					Parent = button,
				})
				local finger: InputObject? = nil
				button.InputBegan:Connect(function(input)
					if not finger and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) then
						finger = input
						press.press(true)
					end
				end)
				-- (wherever the finger's got to by the time it's lifted)
				local ended = UserInputService.InputEnded:Connect(function(input)
					if input == finger then
						finger = nil
						press.press(false)
					end
				end)
				button.Destroying:Connect(function()
					ended:Disconnect()
					if finger then
						finger = nil
						press.press(false)
					end
				end)
			end
			wanted = true
			refresh()
		end,
		clear = function()
			if shownId ~= "" then
				shownId = ""
				wanted = false
				for _, child in holder:GetChildren() do
					child:Destroy()
				end
				refresh()
			end
		end,
	}
end

---------------------------------------------------------------------------------------------------

-- The panel the instruments sit in, bottom left; on a touch screen it's at the top left, out of the
-- way of the thumb.
function Dash.panel(name: string, width: number, scale: number): (ScreenGui, Frame)
	local gui = Theme.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local panel = Theme.panel({
		Name = "Panel",
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Theme.padding(14, 12).Parent = panel
	local sizer = Theme.new("UIScale", { Parent = panel })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 9), Parent = panel })
	local me = Players.LocalPlayer
	local function place()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		sizer.Scale = if touch then scale * 0.62 else scale
		panel.AnchorPoint = if touch then Vector2.zero else Vector2.new(0, 1)
		panel.Position = if touch then UDim2.fromOffset(12, 8) else UDim2.new(0, 16, 1, -16)
		-- (tips come up in the same corner there, for a few seconds: UI/TipCard)
		panel.Visible = not (touch and me:GetAttribute("TipUp"))
	end
	me:GetAttributeChangedSignal("TipUp"):Connect(place)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place)
	place()
	return gui, panel
end

return Dash
