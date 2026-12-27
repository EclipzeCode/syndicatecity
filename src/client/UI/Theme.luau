--!strict
-- One cartoon look for every screen: chunky rounded panels in a deep plum with thick dark ink
-- outlines, round Fredoka One text (Luckiest Guy for big headlines), and a few bright accent
-- colors that mean the same thing everywhere (green = money, orange-to-red = heat, blue =
-- police, amber/cyan = pickup/dropoff from the map Palette).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Palette = require(ReplicatedStorage.Shared.Palette)

local Theme = {}

Theme.Colors = {
	Panel = Color3.fromRGB(44, 36, 78),
	PanelRaised = Color3.fromRGB(72, 62, 120),
	-- light outlines and separators (used faint); Ink is the cartoon outline around everything
	Outline = Color3.fromRGB(255, 255, 255),
	Ink = Color3.fromRGB(20, 14, 36),
	Track = Color3.fromRGB(26, 20, 48),
	Text = Color3.fromRGB(255, 250, 240),
	TextDim = Color3.fromRGB(196, 186, 226),
	Cash = Color3.fromRGB(96, 232, 118),
	HeatLow = Color3.fromRGB(255, 184, 48),
	HeatHigh = Color3.fromRGB(255, 72, 88),
	Police = Color3.fromRGB(72, 152, 255),
	Wanted = Color3.fromRGB(255, 72, 88),
	Pickup = Palette.Pickup,
	Dropoff = Palette.Dropoff,
	Danger = Color3.fromRGB(255, 108, 108),
	-- the bright button color (Theme.button { BackgroundColor3 = C.Accent }) and text on it
	Accent = Color3.fromRGB(255, 204, 51),
	OnAccent = Color3.fromRGB(32, 22, 48),
}

-- Notification kinds: accent color and the glyph in the icon chip.
Theme.Notices = {
	cash = { color = Theme.Colors.Cash, icon = "$" },
	pickup = { color = Theme.Colors.Pickup, icon = "◆" },
	dropoff = { color = Theme.Colors.Dropoff, icon = "◎" },
	danger = { color = Theme.Colors.Danger, icon = "!" },
	police = { color = Theme.Colors.Police, icon = "★" },
	info = { color = Theme.Colors.Text, icon = "i" },
	tip = { color = Theme.Colors.Accent, icon = "?" },
} :: { [string]: { color: Color3, icon: string } }

Theme.Fonts = {
	Body = Enum.Font.FredokaOne,
	Bold = Enum.Font.FredokaOne,
	Heavy = Enum.Font.FredokaOne,
	-- big headlines (BUSTED, a notice's title, a speaker's name)
	Display = Enum.Font.LuckiestGuy,
	Mono = Enum.Font.FredokaOne,
}

-- The phone's own colors, after a smartphone in dark mode: apps on black with grouped cards a
-- step lighter, one blue accent for what can be tapped (white text on it), and a black handset
-- (the player can pick another case and wallpaper: Shared/PhoneStyles).
Theme.Phone = {
	Body = Color3.fromRGB(26, 26, 28),
	Edge = Color3.fromRGB(58, 58, 62),
	-- an app's background, and the strip a step above it
	Screen = Color3.fromRGB(0, 0, 0),
	ScreenTop = Color3.fromRGB(18, 18, 20),
	-- a grouped card, a control raised on a card, and a separator or a control that's off
	Card = Color3.fromRGB(28, 28, 30),
	Raised = Color3.fromRGB(44, 44, 46),
	Hairline = Color3.fromRGB(58, 58, 62),
	Accent = Color3.fromRGB(10, 132, 255),
	OnAccent = Color3.fromRGB(255, 255, 255),
}

Theme.PanelTransparency = 0.04
Theme.Radius = 16
-- the ink outline's thickness on panels and buttons
Theme.InkThickness = 3

type Props = { [string]: any }

-- Instance.new with properties and children in one call.
function Theme.new(className: string, props: Props?, children: { Instance }?): any
	local inst = Instance.new(className)
	if props then
		for key, value in props do
			if key ~= "Parent" then
				(inst :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Theme.corner(radius: number?): UICorner
	return Theme.new("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Radius) })
end

function Theme.stroke(transparency: number?, color: Color3?): UIStroke
	return Theme.new("UIStroke", {
		Color = color or Theme.Colors.Outline,
		Transparency = transparency or 0.9,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- The cartoon outline: thick and dark.
function Theme.ink(thickness: number?): UIStroke
	return Theme.new("UIStroke", {
		Name = "Ink",
		Color = Theme.Colors.Ink,
		Thickness = thickness or Theme.InkThickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

-- Puts the green outline on something that's the player's already (or, with `on` false, back to ink).
-- Every shop and spawn menu marks what's owned with it.
function Theme.owned(gui: GuiObject, on: boolean?)
	local mine = on ~= false
	local edge = gui:FindFirstChild("Ink") :: UIStroke?
	if not edge and mine then
		edge = Theme.ink(2.5)
		edge.Parent = gui
		edge:SetAttribute("Added", true)
	end
	if edge then
		edge.Color = if mine then Theme.Colors.Cash else Theme.Colors.Ink
		edge.Enabled = mine or not edge:GetAttribute("Added")
	end
end

function Theme.padding(x: number, y: number?): UIPadding
	return Theme.new("UIPadding", {
		PaddingLeft = UDim.new(0, x),
		PaddingRight = UDim.new(0, x),
		PaddingTop = UDim.new(0, y or x),
		PaddingBottom = UDim.new(0, y or x),
	})
end

-- A chunky cartoon panel with an ink outline.
function Theme.panel(props: Props?): Frame
	local p: Props = {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = Theme.PanelTransparency,
		BorderSizePixel = 0,
	}
	for key, value in props or {} do
		p[key] = value
	end
	return Theme.new("Frame", p, { Theme.corner(), Theme.ink() })
end

function Theme.label(props: Props?): TextLabel
	local p: Props = {
		BackgroundTransparency = 1,
		Font = Theme.Fonts.Body,
		TextColor3 = Theme.Colors.Text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		-- text that doesn't fit ends in "..." rather than running over what's beside it (labels
		-- that wrap or size to their text are never cut)
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	}
	for key, value in props or {} do
		p[key] = value
	end
	return Theme.new("TextLabel", p)
end

-- A small uppercase caption, e.g. "DIRTY CASH".
function Theme.caption(text: string, props: Props?): TextLabel
	local p: Props = {
		Text = string.upper(text),
		Font = Theme.Fonts.Bold,
		TextSize = 11,
		TextColor3 = Theme.Colors.TextDim,
	}
	for key, value in props or {} do
		p[key] = value
	end
	return Theme.label(p)
end

-- A rounded bar; returns (track, fill). Size the fill with UDim2.fromScale(fraction, 1).
function Theme.bar(props: Props?, fillColor: Color3?): (Frame, Frame)
	local p: Props = {
		BackgroundColor3 = Theme.Colors.Track,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}
	for key, value in props or {} do
		p[key] = value
	end
	local track = Theme.new("Frame", p, { Theme.corner(8), Theme.ink(2) })
	local fill = Theme.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = fillColor or Theme.Colors.Text,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = track,
	}, {
		Theme.corner(8),
		-- a light band along the top: the cartoon shine
		Theme.new("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)),
			Rotation = 90,
		}),
	})
	return track, fill
end

function Theme.button(props: Props?): TextButton
	local p: Props = {
		BackgroundColor3 = Theme.Colors.PanelRaised,
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Font = Theme.Fonts.Bold,
		TextColor3 = Theme.Colors.Text,
		TextSize = 14,
	}
	for key, value in props or {} do
		p[key] = value
	end
	return Theme.new("TextButton", p, { Theme.corner(12), Theme.ink(2.5) })
end

-- v0.6 symbols drawn from shapes: the UI font (FredokaOne) has no glyph for ✕ or ✓, so text
-- ones show up empty.

-- A cross of two rounded bars filling `holder`, `thickness` pixels thick, in `color`.
function Theme.cross(holder: GuiObject, color: Color3, thickness: number?): { Frame }
	local bars = {}
	for _, angle in { 45, -45 } do
		table.insert(bars, Theme.new("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1.2, 0, 0, thickness or 2.5),
			Rotation = angle,
			ZIndex = holder.ZIndex,
			Parent = holder,
		}, { Theme.corner(2) }))
	end
	return bars
end

-- A check mark filling `holder` (a short and a long stroke), in `color`.
function Theme.check(holder: GuiObject, color: Color3, thickness: number?): { Frame }
	local t = thickness or 2.5
	local short = Theme.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.3, 0.62),
		Size = UDim2.new(0.42, 0, 0, t),
		Rotation = 45,
		ZIndex = holder.ZIndex,
		Parent = holder,
	}, { Theme.corner(2) })
	local long = Theme.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.6, 0.48),
		Size = UDim2.new(0.72, 0, 0, t),
		Rotation = -50,
		ZIndex = holder.ZIndex,
		Parent = holder,
	}, { Theme.corner(2) })
	return { short, long }
end

-- A padlock filling `holder` (about square), in `color`: whatever needs a higher rank has one.
function Theme.lock(holder: GuiObject, color: Color3): { GuiObject }
	local shackle = Theme.new("Frame", {
		Name = "Shackle",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.08),
		Size = UDim2.fromScale(0.44, 0.7),
		ZIndex = holder.ZIndex,
		Parent = holder,
	}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), Theme.new("UIStroke", { Color = color, Thickness = 2 }) })
	local body = Theme.new("Frame", {
		Name = "Body",
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.84, 0.56),
		ZIndex = holder.ZIndex,
		Parent = holder,
	}, { Theme.corner(3) })
	return { shackle, body }
end

-- A round close button with a drawn cross.
function Theme.closeButton(props: Props?): TextButton
	local p: Props = { Text = "", Size = UDim2.fromOffset(30, 30) }
	for key, value in props or {} do
		p[key] = value
	end
	local button = Theme.button(p)
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.42, 0.42),
		ZIndex = button.ZIndex,
		Parent = button,
	})
	Theme.cross(holder, button.TextColor3)
	return button
end

-- How far above the bottom of the screen a conversation panel sits: clear of the heat bar, or low
-- over it on a phone, where there isn't the height for both.
function Theme.panelRise(): number
	return if Theme.shortScreen() then 12 else 160
end

function Theme.shortScreen(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and camera.ViewportSize.Y < 560
end

-- "$1,250"
function Theme.money(amount: number): string
	local s = tostring(math.floor(math.abs(amount)))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return (if amount < 0 then "-$" else "$") .. formatted
end

-- Shows `amount` in `label` as money, counting up (or down) to it from what the label showed
-- last, quickly: the little roll a balance does when it changes.
function Theme.rollMoney(label: TextLabel, amount: number)
	local from = label:GetAttribute("Shown")
	label:SetAttribute("Shown", amount)
	if typeof(from) ~= "number" or from == amount then
		label.Text = Theme.money(amount)
		return
	end
	local token = (label:GetAttribute("RollToken") or 0) + 1
	label:SetAttribute("RollToken", token)
	local started = os.clock()
	local seconds = 0.45
	task.spawn(function()
		while label:GetAttribute("RollToken") == token do
			local t = math.min(1, (os.clock() - started) / seconds)
			-- ease out: fast at first, settling on the number
			local eased = 1 - (1 - t) ^ 3
			label.Text = Theme.money(from + (amount - from) * eased)
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
	end)
end

-- Types `text` into `label` a few letters at a time, the way the dialogue speaks. Returns at
-- once; a later call (or Theme.typewrite(label, label.Text, math.huge)) takes over.
function Theme.typewrite(label: TextLabel, text: string, charsPerSecond: number?)
	label.Text = text
	local token = ((label:GetAttribute("TypeToken") :: number?) or 0) + 1
	label:SetAttribute("TypeToken", token)
	local total = utf8.len(text) or #text
	local cps = charsPerSecond or 60
	if cps == math.huge or total == 0 then
		label.MaxVisibleGraphemes = -1
		return
	end
	label.MaxVisibleGraphemes = 0
	local started = os.clock()
	task.spawn(function()
		while label:GetAttribute("TypeToken") == token do
			local shown = math.floor((os.clock() - started) * cps)
			if shown >= total then
				label.MaxVisibleGraphemes = -1
				break
			end
			label.MaxVisibleGraphemes = shown
			RunService.RenderStepped:Wait()
		end
	end)
end

-- A speaker's name plate for a dialogue panel: a round portrait badge with their initial in
-- `color`, their name in big headline letters, and who they speak for underneath. Sits on the
-- panel's top edge. Returns the plate and a function to change what it shows.
function Theme.namePlate(parent: GuiObject): (Frame, (name: string, caption: string?, color: Color3?) -> ())
	local plate = Theme.new("Frame", {
		Name = "NamePlate",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		Parent = parent,
	})
	local badge = Theme.new("Frame", {
		Name = "Portrait",
		BackgroundColor3 = Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(44, 44),
		Parent = plate,
	}, { Theme.corner(22), Theme.ink(3) })
	local initial = Theme.label({
		Font = Theme.Fonts.Display,
		TextSize = 24,
		TextColor3 = Theme.Colors.Ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 2),
		Parent = badge,
	})
	local nameLabel = Theme.label({
		Font = Theme.Fonts.Display,
		TextSize = 22,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = Theme.Colors.Ink,
		Size = UDim2.new(1, -120, 0, 24),
		Position = UDim2.fromOffset(54, 0),
		Parent = plate,
	})
	local captionLabel = Theme.caption("", { Size = UDim2.new(1, -120, 0, 14), Position = UDim2.fromOffset(55, 26), Parent = plate })
	local function set(name: string, caption: string?, color: Color3?)
		local tint = color or Theme.Colors.Accent
		badge.BackgroundColor3 = tint
		initial.Text = string.upper(string.sub(name, 1, 1))
		nameLabel.Text = string.upper(name)
		nameLabel.TextColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.35)
		captionLabel.Text = string.upper(caption or "")
	end
	return plate, set
end

-- "85m" / "1.2km"
function Theme.distance(studs: number): string
	if studs >= 1000 then
		return string.format("%.1fkm", studs / 1000)
	end
	return `{math.floor(studs)}m`
end

return Theme
