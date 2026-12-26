--!strict
-- What a hit of yours did, right where it landed: four strokes snapping in round the spot (white on
-- somebody, gold to the head, amber on a car, red when that finished it) and the damage popping out of it and
-- dropping away. TargetController and PvpController say when.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

local HitMarks = {}

local C = Theme.Colors
local WHITE = Color3.new(1, 1, 1)
local COLORS: { [string]: Color3 } = { person = WHITE, car = C.HeatLow, down = C.HeatHigh, head = Color3.fromRGB(255, 214, 64) }
local MARK_SECONDS, DOWN_SECONDS = 0.26, 0.5
local NUMBER_SECONDS = 0.85
-- most numbers up at once
local MOST = 14

type Mark = { holder: Frame, strokes: { Frame }, inks: { UIStroke }, at: Vector3?, born: number, down: boolean }
type Number = { label: TextLabel, ink: UIStroke, scale: UIScale, at: Vector3, born: number, side: number, big: boolean }

local gui: ScreenGui
local mark: Mark
local numbers: { Number } = {}
local rng = Random.new()

local function build()
	gui = Theme.new("ScreenGui", { Name = "HitMarks", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") })
	local holder = Theme.new("Frame", { Name = "Mark", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, Visible = false, Parent = gui })
	local strokes, inks = {}, {}
	for i, spot in { Vector2.new(0.5, 0.14), Vector2.new(0.86, 0.5), Vector2.new(0.5, 0.86), Vector2.new(0.14, 0.5) } do
		local ink = Theme.new("UIStroke", { Color = C.Ink, Thickness = 1.5 })
		table.insert(inks, ink)
		table.insert(strokes, Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(spot.X, spot.Y), BorderSizePixel = 0,
			Size = if i % 2 == 1 then UDim2.new(0, 4, 0.28, 0) else UDim2.new(0.28, 0, 0, 4), Parent = holder,
		}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), ink }))
	end
	mark = { holder = holder, strokes = strokes, inks = inks, at = nil, born = -10, down = false }
end

-- Where on the screen that is, if it's in front of the camera.
local function onScreen(at: Vector3): Vector2?
	local camera = workspace.CurrentCamera
	local spot = camera and camera:WorldToViewportPoint(at)
	return if spot and spot.Z > 0 then Vector2.new(spot.X, spot.Y) else nil
end

-- The strokes, at `at` in the world (nil: at the pointer). `kind`: "person" | "head" | "car".
function HitMarks.mark(at: Vector3?, kind: string, down: boolean)
	if not gui then
		build()
	end
	local now = os.clock()
	-- (the hit that finished it isn't covered up by another in the same burst)
	if mark.down and not down and now - mark.born < DOWN_SECONDS * 0.6 then
		return
	end
	mark.at, mark.born, mark.down = at, now, down
	for _, stroke in mark.strokes do
		stroke.BackgroundColor3 = if down then COLORS.down else COLORS[kind] or WHITE
	end
end

-- `text` popping out of `at`.
function HitMarks.number(at: Vector3, text: string, kind: string, big: boolean)
	if not gui then
		build()
	end
	if #numbers >= MOST then
		table.remove(numbers, 1).label:Destroy()
	end
	local ink = Theme.new("UIStroke", { Color = C.Ink, Thickness = 2.5, LineJoinMode = Enum.LineJoinMode.Round })
	local scale = Theme.new("UIScale", { Scale = 0.4 })
	local label = Theme.new("TextLabel", {
		Name = "Damage", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(120, 34),
		Font = Theme.Fonts.Display, Text = text, TextSize = if big then 34 else 25,
		TextColor3 = if big then COLORS.down else COLORS[kind] or WHITE, Rotation = rng:NextNumber(-8, 8), Visible = false, Parent = gui,
	}, { ink, scale })
	table.insert(numbers, { label = label, ink = ink, scale = scale, at = at, born = os.clock(), side = rng:NextNumber(0.5, 1) * (if rng:NextNumber() < 0.5 then -1 else 1), big = big })
end

local function update()
	if not gui then
		return
	end
	local now = os.clock()
	local age = (now - mark.born) / (if mark.down then DOWN_SECONDS else MARK_SECONDS)
	local spot = if age < 1 then (if mark.at then onScreen(mark.at) else UserInputService:GetMouseLocation()) else nil
	mark.holder.Visible = spot ~= nil
	if spot then
		-- (snaps in from wide, then fades)
		local size = (if mark.down then 46 else 30) * (1 + 0.7 * math.max(0, 1 - age * 4))
		mark.holder.Position = UDim2.fromOffset(spot.X, spot.Y)
		mark.holder.Size = UDim2.fromOffset(size, size)
		local clear = math.clamp((age - 0.45) / 0.55, 0, 1)
		for i, stroke in mark.strokes do
			stroke.BackgroundTransparency = clear
			mark.inks[i].Transparency = clear
		end
	end
	for i = #numbers, 1, -1 do
		local n = numbers[i]
		local t = (now - n.born) / (NUMBER_SECONDS * (if n.big then 1.35 else 1))
		if t >= 1 then
			n.label:Destroy()
			table.remove(numbers, i)
			continue
		end
		local where = onScreen(n.at)
		n.label.Visible = where ~= nil
		if where then
			-- (up and off to one side, then down)
			n.label.Position = UDim2.fromOffset(where.X + n.side * (18 + 46 * t), where.Y - 26 - 92 * t + 96 * t * t)
			n.scale.Scale = if t < 0.12 then 0.4 + t / 0.12 * 0.9 elseif t < 0.24 then 1.3 - (t - 0.12) / 0.12 * 0.3 else 1
			local clear = math.clamp((t - 0.6) / 0.4, 0, 1)
			n.label.TextTransparency, n.ink.Transparency = clear, clear
		end
	end
end

function HitMarks.init()
	build()
	RunService.PreRender:Connect(update)
end

return HitMarks
