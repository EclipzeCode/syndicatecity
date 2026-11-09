--!strict
-- The phone's Settings app: pick a wallpaper and a case colour (Shared/PhoneStyles) and turn the
-- ringtone on or off. Each change is sent to the server (SettingsService), which saves it, and
-- handed to PhoneController to show straight away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PhoneStyles = require(ReplicatedStorage.Shared.PhoneStyles)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local setPhoneSetting = Remotes.func("SetPhoneSetting")

local SettingsApp = {}

local settings: PhoneStyles.Settings = PhoneStyles.defaults()
local onChange: (PhoneStyles.Settings) -> () = function() end
local wallpaperRings: { UIStroke } = {}
local caseRings: { UIStroke } = {}
local ringtoneButton: TextButton

-- Rings the chosen swatches, and labels the ringtone switch.
local function paint()
	for i, ring in wallpaperRings do
		ring.Transparency = if i == settings.wallpaper then 0 else 1
	end
	for i, ring in caseRings do
		ring.Transparency = if i == settings.case then 0 else 1
	end
	ringtoneButton.Text = if settings.ringtone then "On" else "Off"
	ringtoneButton.BackgroundColor3 = if settings.ringtone then P.Accent else P.Hairline
	ringtoneButton.TextColor3 = if settings.ringtone then P.Screen else C.TextDim
end

local function change(key: string, value: any)
	local before = table.clone(settings)
	;(settings :: any)[key] = value
	paint()
	onChange(settings)
	task.spawn(function()
		local ok, accepted = pcall(function()
			return setPhoneSetting:InvokeServer(key, value)
		end)
		if not (ok and accepted) then
			-- the server said no (or didn't answer): put it back
			settings = before
			paint()
			onChange(settings)
		end
	end)
end

local function section(parent: Instance, title: string, order: number): Frame
	local frame = Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 74),
		Parent = parent,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.caption(title, { Size = UDim2.new(1, 0, 0, 12), Parent = frame })
	return frame
end

-- A row of round colour swatches; returns their selection rings.
local function swatches(parent: Frame, colors: { { Color3 } }, pick: (number) -> ()): { UIStroke }
	local rings = {}
	for i, pair in colors do
		local swatch = Theme.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(34, 34),
			Position = UDim2.fromOffset((i - 1) * 46, 20),
			Parent = parent,
		}, {
			Theme.corner(17),
			Theme.new("UIGradient", { Color = ColorSequence.new(pair[1], pair[2]), Rotation = 90 }),
		})
		local ring = Theme.new("UIStroke", {
			Color = C.Text,
			Thickness = 2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = swatch,
		})
		table.insert(rings, ring)
		swatch.Activated:Connect(function()
			pick(i)
		end)
	end
	return rings
end

function SettingsApp.build(page: Frame, changed: (PhoneStyles.Settings) -> ())
	onChange = changed
	Theme.label({ Text = "Settings", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, -28, 0, 28), Position = UDim2.fromOffset(14, 4), Parent = page })
	local list = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -28, 1, -48),
		Position = UDim2.fromOffset(14, 44),
		Parent = page,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = list })

	local wallpapers = {}
	for _, w in PhoneStyles.Wallpapers do
		table.insert(wallpapers, { w.top, w.bottom })
	end
	wallpaperRings = swatches(section(list, "Wallpaper", 1), wallpapers, function(i)
		change("wallpaper", i)
	end)
	local cases = {}
	for _, c in PhoneStyles.Cases do
		table.insert(cases, { c.body, c.edge })
	end
	caseRings = swatches(section(list, "Case", 2), cases, function(i)
		change("case", i)
	end)

	local ring = section(list, "Ringtone", 3)
	ring.Size = UDim2.new(1, 0, 0, 52)
	Theme.label({ Text = "Ring for notifications", TextSize = 13, Size = UDim2.new(1, -70, 0, 20), Position = UDim2.fromOffset(0, 14), Parent = ring })
	ringtoneButton = Theme.button({
		TextSize = 13,
		Size = UDim2.fromOffset(60, 26),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 10),
		Parent = ring,
	})
	ringtoneButton.Activated:Connect(function()
		change("ringtone", not settings.ringtone)
	end)
	paint()
end

-- The settings as the server has them (when the phone starts up).
function SettingsApp.set(current: PhoneStyles.Settings)
	settings = current
	paint()
end

-- The icon, drawn from plain shapes inside `holder` (20 x 18): two slider bars with knobs.
function SettingsApp.drawIcon(holder: Frame): { GuiObject }
	local shapes: { GuiObject } = {}
	for row = 0, 1 do
		local bar = Theme.new("Frame", {
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(16, 2),
			Position = UDim2.fromOffset(2, 4 + row * 8),
			Parent = holder,
		}, { Theme.corner(1) })
		local knob = Theme.new("Frame", {
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(6, 6),
			Position = UDim2.fromOffset(if row == 0 then 4 else 11, 2 + row * 8),
			Parent = holder,
		}, { Theme.corner(3) })
		table.insert(shapes, bar)
		table.insert(shapes, knob)
	end
	return shapes
end

return SettingsApp
