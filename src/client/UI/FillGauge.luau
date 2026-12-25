--!strict
-- The little tank that shows beside a vehicle (or the pump, on foot) while it's filling up: the fuel rises in it, with arrows
-- drifting up through it, and it gives a small hop when it's done. FuelController says when.

local Theme = require(script.Parent.Theme)

local FillGauge = {}

local C = Theme.Colors
local ARROWS = 3
-- how long an arrow takes to go up, how fast the gauge comes and goes, and how long it stays at the end
local RISE = 1.1
local FADE = 7
local STAY = 0.9

type Arrow = { holder: Frame, bars: { Frame } }

local gui: BillboardGui
local tank: Frame
local level: UIGradient
local percent: TextLabel
local tankScale: UIScale
local strokes: { UIStroke } = {}
local arrows: { Arrow } = {}

-- (what's drawn, following what's so)
local alpha = 0
local drawn = 0
local clock = 0
local on = false
local hopAt = -10
local leaveAt = 0

local function arrow(): Arrow
	local holder = Theme.new("Frame", { Name = "Arrow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.6, 0.6), SizeConstraint = Enum.SizeConstraint.RelativeXX, ZIndex = 3, Parent = tank })
	local bars = {}
	for _, side in { -1, 1 } do
		table.insert(bars, Theme.new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = side * 42, ZIndex = 3,
			Position = UDim2.fromScale(0.5 + side * 0.2, 0.5), Size = UDim2.fromScale(0.68, 0.2), Parent = holder,
		}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) }))
	end
	return { holder = holder, bars = bars }
end

local function build(parent: Instance)
	gui = Theme.new("BillboardGui", {
		Name = "FillGauge", Enabled = false, ResetOnSpawn = false, AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 120,
		-- (no bigger than it is from behind the wheel, however close the camera gets)
		Size = UDim2.new(1.5, 14, 3.9, 36), DistanceLowerLimit = 24, Parent = parent,
	}) :: BillboardGui
	tank = Theme.new("Frame", { Name = "Tank", BackgroundColor3 = C.Track, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.78), Size = UDim2.fromScale(0.7, 0.72), Parent = gui }, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	tankScale = Theme.new("UIScale", { Parent = tank })
	-- (the tank's own shape in green, clear above the level: a shorter one would stick out of the round bottom)
	level = Theme.new("UIGradient", { Rotation = 90 })
	Theme.new("Frame", { Name = "Level", BackgroundColor3 = C.Cash, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = tank }, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), level })
	table.insert(strokes, Theme.new("UIStroke", { Color = C.Ink, Thickness = 3, Parent = tank }))
	percent = Theme.new("TextLabel", { Name = "Percent", BackgroundTransparency = 1, Font = Theme.Fonts.Bold, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(1.4, 0.17), Text = "", Parent = gui })
	table.insert(strokes, Theme.new("UIStroke", { Color = C.Ink, Thickness = 2, Parent = percent }))
	for _ = 1, ARROWS do
		table.insert(arrows, arrow())
	end
end

-- Shows it beside `by`, that far off to its right as it's seen, starting from `fuel` percent.
function FillGauge.show(parent: Instance, by: BasePart, right: number, fuel: number)
	if not gui then
		build(parent)
	end
	leaveAt = math.huge
	if on and gui.Adornee == by then
		return
	end
	on, clock, hopAt = true, 0, -10
	if not gui.Enabled or gui.Adornee ~= by then
		alpha, drawn = 0, fuel
	end
	gui.Adornee = by
	gui.StudsOffset = Vector3.new(right, 2.4, 0)
	gui.Enabled = true
end

-- That's all that's going in: it stays a moment and goes (at once if nothing went in).
function FillGauge.finish(some: boolean)
	if on then
		on = false
		leaveAt = if some then os.clock() + STAY else 0
		hopAt = if some then os.clock() else -10
	end
end

-- Whether it's up, and the percent it reads.
function FillGauge.reading(): (boolean, number)
	return gui ~= nil and gui.Enabled, drawn
end

function FillGauge.step(dt: number, fuel: number?)
	if not gui or not gui.Enabled then
		return
	end
	local now = os.clock()
	local there = gui.Adornee ~= nil and gui.Adornee:IsDescendantOf(workspace)
	local want = if there and (on or now < leaveAt) then 1 else 0
	alpha += (want - alpha) * math.min(1, dt * FADE)
	if not there or (want == 0 and alpha < 0.02) then
		gui.Enabled = false
		on = false
		return
	end
	if fuel then
		-- (what's bought at a pump goes in all at once: seen to rise all the same)
		drawn += math.min((fuel - drawn) * math.min(1, dt * 6), dt * 75)
	end
	clock += dt
	local clear = 1 - alpha
	tank.BackgroundTransparency = 1 - alpha * 0.75
	local top = math.clamp(1 - drawn / 100, 0.002, 0.996)
	level.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(top, 1),
		NumberSequenceKeypoint.new(top + 0.002, clear),
		NumberSequenceKeypoint.new(1, clear),
	})
	percent.Text = `{math.floor(drawn + 0.5)}%`
	percent.TextTransparency = clear
	for _, stroke in strokes do
		stroke.Transparency = clear
	end
	local since = now - hopAt
	tankScale.Scale = 1 + (if since < 0.3 then math.sin(since / 0.3 * math.pi) * 0.12 else 0)
	for i, a in arrows do
		-- (evenly spaced on their way up, fading in at the bottom and out at the top)
		local t = (clock / RISE + (i - 1) / ARROWS) % 1
		a.holder.Position = UDim2.fromScale(0.5, 0.86 - t * 0.72)
		local seen = if on then math.sin(t * math.pi) * alpha else 0
		for _, bar in a.bars do
			bar.BackgroundTransparency = 1 - seen * 0.95
		end
	end
end

return FillGauge
