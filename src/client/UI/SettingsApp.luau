--!strict
-- The phone's Settings app: pick a wallpaper and a case color (Shared/PhoneStyles), and sliding
-- switches for the ringtone and for black-market gear the player may want off for a while (the
-- police scanner's blips on the GPS, the hidden compartment) and the map's pin in the world at
-- the destination. Each change is sent to the server (SettingsService),
-- which saves it, and handed to PhoneController to show straight away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PhoneStyles = require(ReplicatedStorage.Shared.PhoneStyles)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpeedController = require(script.Parent.Parent.Controllers.SpeedController)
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
-- each on/off setting's switch and its knob
local speedChoices: { TextButton } = {}
local switches: { [string]: { button: TextButton, knob: Frame } } = {}
-- the switch's color when it's on
local SWITCH_ON = Color3.fromRGB(48, 209, 88)

-- Rings the chosen swatches, and labels the ringtone switch.
local function paint()
	for i, ring in wallpaperRings do
		ring.Transparency = if i == settings.wallpaper then 0 else 1
	end
	for i, ring in caseRings do
		ring.Transparency = if i == settings.case then 0 else 1
	end
	-- each switch slides its knob across and fills in green when on
	local quick = TweenInfo.new(0.2, Enum.EasingStyle.Quint)
	for key, switch in switches do
		local on = (settings :: any)[key] ~= false
		if key == "subtitles" then
			-- (off unless it's been turned on)
			on = settings.subtitles == true
		end
		TweenService:Create(switch.button, quick, { BackgroundColor3 = if on then SWITCH_ON else P.Hairline }):Play()
		TweenService:Create(switch.knob, quick, { Position = UDim2.new(if on then 1 else 0, if on then -2 else 2, 0.5, 0) }):Play()
		switch.knob.AnchorPoint = Vector2.new(if on then 1 else 0, 0.5)
	end
	for i, choice in speedChoices do
		choice.BackgroundColor3 = if i == SpeedController.mode() then P.Accent else P.Hairline
	end
end

local function change(key: string, value: any)
	local before = table.clone(settings)
	;(settings :: any)[key] = value
	onChange(settings)
	paint()
	task.spawn(function()
		local ok, accepted = pcall(function()
			return setPhoneSetting:InvokeServer(key, value)
		end)
		if not (ok and accepted) then
			-- the server said no (or didn't answer): put it back
			settings = before
			onChange(settings)
			paint()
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

-- A row of round color swatches; returns their selection rings.
local function swatches(parent: Frame, colors: { { Color3 } }, pick: (number) -> ()): { UIStroke }
	local rings = {}
	for i, pair in colors do
		local swatch = Theme.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.fromOffset((i - 1) * 38 + 2, 22),
			Parent = parent,
		}, {
			Theme.corner(15),
			Theme.new("UIGradient", { Color = ColorSequence.new(pair[1], pair[2]), Rotation = 90 }),
		})
		-- the chosen one is ringed in the accent, a little way out from the swatch
		local ring = Theme.new("UIStroke", {
			Color = P.Accent,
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

-- A row with a label and an on/off switch for `key`, at `y` in `parent`.
local function switchRow(parent: Frame, label: string, key: string, y: number)
	Theme.label({ Text = label, TextSize = 13, Size = UDim2.new(1, -60, 0, 20), Position = UDim2.fromOffset(0, y + 4), Parent = parent })
	local button = Theme.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = SWITCH_ON,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(46, 28),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, y),
		Parent = parent,
	}, { Theme.corner(14) })
	local knob = Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(24, 24),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -2, 0.5, 0),
		Parent = button,
	}, { Theme.corner(12) })
	button.Activated:Connect(function()
		change(key, not (settings :: any)[key] and (key == "subtitles" or (settings :: any)[key] == false))
	end)
	switches[key] = { button = button, knob = knob }
end

function SettingsApp.build(page: Frame, changed: (PhoneStyles.Settings) -> ())
	onChange = changed
	Theme.label({ Text = "Settings", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, -28, 0, 28), Position = UDim2.fromOffset(14, 4), Parent = page })
	local list = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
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
	ring.Size = UDim2.new(1, 0, 0, 60)
	switchRow(ring, "Ring for notifications", "ringtone", 16)

	-- black-market gear, for when the player would rather do without it for a while
	local gear = section(list, "Gear", 4)
	gear.Size = UDim2.new(1, 0, 0, 96)
	switchRow(gear, "Police scanner on the GPS", "scanner", 16)
	switchRow(gear, "Hidden compartment", "compartment", 52)

	-- (v0.6) the pin in the world over where the GPS is going
	local map = section(list, "Map", 5)
	map.Size = UDim2.new(1, 0, 0, 60)
	switchRow(map, "Pin at your destination", "waypoint", 16)

	-- whether the Ranks app's search and top 100 include you (server: PublicStatsService)
	local privacy = section(list, "Privacy", 6)
	privacy.Size = UDim2.new(1, 0, 0, 132)
	switchRow(privacy, "In search and Top 100", "listed", 16)
	-- whether others can ask you along on their jobs (server: PartnerService)
	switchRow(privacy, "Job invites from players", "partners", 52)
	-- your place on your syndicate's and partners' maps (server: MatesService)
	switchRow(privacy, "Show me to my syndicate", "shareMap", 88)

	-- hot drops and the like (server: EventService)
	local events = section(list, "Server events", 7)
	events.Size = UDim2.new(1, 0, 0, 60)
	switchRow(events, "Hot drops and crackdowns", "events", 16)

	-- the blur, streaks and wide view at speed (SpeedController)
	local speed = section(list, "Speed effects", 8)
	speed.Size = UDim2.new(1, 0, 0, 66)
	for i, name in { "Full", "Light", "Off" } do
		local choice = Theme.new("TextButton", {
			Text = name,
			Font = F.Bold,
			TextSize = 13,
			TextColor3 = P.OnAccent,
			BackgroundColor3 = P.Hairline,
			BorderSizePixel = 0,
			Size = UDim2.new(1 / 3, -4, 0, 28),
			Position = UDim2.new((i - 1) / 3, (i - 1) * 2, 0, 18),
			Parent = speed,
		}, { Theme.corner(9) })
		choice.Activated:Connect(function()
			change("speedFx", i)
		end)
		speedChoices[i] = choice
	end

	-- the words in the cutscenes (SceneController)
	local scenes = section(list, "Cutscenes", 9)
	scenes.Size = UDim2.new(1, 0, 0, 60)
	switchRow(scenes, "Large subtitles", "subtitles", 16)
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
