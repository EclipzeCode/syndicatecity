--!strict
-- The people you work with on the maps (GpsApp and FullMap): an arrow pointing the way they face,
-- in the syndicate's color, with their name under it. In jail it's a square with bars instead.
-- Each map has its own set of blips over the same list.

local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

export type Mate = { userId: number, name: string, position: Vector3, heading: number, jailed: boolean?, color: Color3 }

local MateBlips = {}

-- the last word on each of them, and where they were before it (blips slide from one to the other)
type Known = { mate: Mate, from: Vector3, at: number }
local known: { [number]: Known } = {}
-- about how long there is between updates (seconds)
local SLIDE = 1
local STALE = 6
-- blips sizes, in pixels on screen
local ARROW = 22

local function place(entry: Known): Vector3
	return entry.from:Lerp(entry.mate.position, math.clamp((os.clock() - entry.at) / SLIDE, 0, 1))
end

function MateBlips.set(list: { Mate })
	local now, still = os.clock(), {}
	for _, mate in list do
		still[mate.userId] = true
		local before = known[mate.userId]
		-- (someone who's just come out of jail, or woken up at the motel, doesn't slide across town)
		local from = if before and (before.mate.position - mate.position).Magnitude < 400 then place(before) else mate.position
		known[mate.userId] = { mate = mate, from = from, at = now }
	end
	for id in known do
		if not still[id] then
			known[id] = nil
		end
	end
end

export type Layer = { update: (scale: number, turn: number) -> () }

-- Blips on `parent`, a map drawn at `perStud` pixels to the stud. update(scale, turn): the map's zoom,
-- and how far it's turned (degrees, undone for the names).
function MateBlips.layer(parent: Instance, perStud: number): Layer
	type Blip = { root: Frame, inner: UIScale, arrow: TextLabel, cell: Frame, name: TextLabel }
	local blips: { [number]: Blip } = {}

	local function make(): Blip
		local root = Theme.new("Frame", { Name = "Mate", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), ZIndex = 5, Parent = parent })
		local inner = Theme.new("UIScale", { Parent = root })
		local arrow = Theme.label({
			Name = "Arrow",
			Text = "▲",
			Font = F.Heavy,
			TextSize = ARROW,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextStrokeTransparency = 0,
			TextStrokeColor3 = C.Ink,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(ARROW + 4, ARROW + 4),
			ZIndex = 5,
			Parent = root,
		})
		local cell = Theme.new("Frame", {
			Name = "Jailed",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(18, 18),
			ZIndex = 5,
			Parent = root,
		}, { Theme.corner(4), Theme.new("UIStroke", { Color = C.Ink, Thickness = 2 }) })
		for i = -1, 1 do
			Theme.new("Frame", {
				BackgroundColor3 = C.Ink,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, i * 5, 0, 0),
				Size = UDim2.new(0, 2, 1, 0),
				ZIndex = 6,
				Parent = cell,
			})
		end
		local name = Theme.label({
			Name = "Name",
			Font = F.Bold,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextStrokeTransparency = 0,
			TextStrokeColor3 = C.Ink,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(0, 11),
			Size = UDim2.fromOffset(140, 16),
			ZIndex = 5,
			Parent = root,
		})
		return { root = root, inner = inner, arrow = arrow, cell = cell, name = name }
	end

	return {
		update = function(scale: number, turn: number)
			local now = os.clock()
			for id, entry in known do
				if now - entry.at > STALE then
					known[id] = nil
				end
			end
			for id, blip in blips do
				if not known[id] then
					blip.root:Destroy()
					blips[id] = nil
				end
			end
			for id, entry in known do
				local blip = blips[id]
				if not blip then
					blip = make()
					blips[id] = blip
				end
				local mate, at = entry.mate, place(entry)
				blip.root.Position = UDim2.fromOffset(at.X * perStud, at.Z * perStud)
				blip.root.Rotation = turn
				blip.inner.Scale = 1 / math.max(scale, 0.001)
				blip.arrow.Visible = not mate.jailed
				blip.arrow.TextColor3 = mate.color
				blip.arrow.Rotation = mate.heading - turn
				blip.cell.Visible = mate.jailed == true
				blip.cell.BackgroundColor3 = mate.color
				blip.name.Text = if mate.jailed then `{mate.name} (jail)` else mate.name
			end
		end,
	}
end

return MateBlips
