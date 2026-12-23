--!strict
-- v0.6 fitting the map to its roads, after the districts are built (MapBuilder calls it; it lives
-- here because MapBuilder is near Studio's 200,000-character script limit).
--
-- Curves: a block's sidewalk is a square slab, but where two streets meet at a curve (RoadCurve)
-- the road's inner edge is an arc, so the slab's corner sat on the road. roundCorners rounds the
-- corner of every flat slab that reaches past a curve's inner edge (the slab becomes two
-- rectangles and a cylinder, the same color and material), and lists anything else still on a
-- curve so it can be moved in MapBuilder.
--
-- Hills: Pinehaven and its roads were laid out after the outskirts' hills, so a hill could rise
-- through a street. dropHills takes the hills that reach somewhere out of the list, rewrites the
-- terrain there, and lowers whatever stood on them (trees, rocks) onto the new ground.

local RoadFit = {}

-- (`inner` and `outer`: this one's own radii, for a join's small corner)
export type Curve = { center: Vector3, u: Vector3, v: Vector3, inner: number?, outer: number? }

-- a slab: a flat block part whose top is at sidewalk height
local function isSlab(p: Instance): boolean
	return p:IsA("Part") and p.Shape == Enum.PartType.Block and p.Transparency < 1 and p.Size.Y <= 2.5 and p.Position.Y + p.Size.Y / 2 > 0.4 and p.Position.Y + p.Size.Y / 2 < 3
end

-- A slab's extent along `dir`, if one of its flat axes runs along it.
local function extentAlong(p: BasePart, dir: Vector3): number?
	if math.abs(p.CFrame.RightVector:Dot(dir)) > 0.999 then
		return p.Size.X
	elseif math.abs(p.CFrame.LookVector:Dot(dir)) > 0.999 then
		return p.Size.Z
	end
	return nil
end

-- A copy of `p` as the flat rectangle [x0, x1] by [y0, y1], measured from `corner` inward along
-- u and v.
local function piece(p: Part, corner: Vector3, u: Vector3, v: Vector3, x0: number, x1: number, y0: number, y1: number): Part?
	if x1 - x0 < 0.05 or y1 - y0 < 0.05 then
		return nil
	end
	local copy = p:Clone()
	copy.Size = Vector3.new(x1 - x0, p.Size.Y, y1 - y0)
	copy.CFrame = CFrame.fromMatrix(corner + u * (x0 + x1) / 2 + v * (y0 + y1) / 2, u, Vector3.yAxis)
	copy.Parent = p.Parent
	return copy
end

-- Rounds `p`'s corner at the curve if it reaches past the road's inner edge (radius `inner`
-- round the curve's center). Returns the pieces it became, or nil if it was left alone.
local function round(p: Part, curve: Curve, inner: number): { Part }?
	local lu, lv = extentAlong(p, curve.u), extentAlong(p, curve.v)
	if not lu or not lv then
		return nil
	end
	-- how far the slab reaches toward the corner node, along each road, from the curve's center
	local rel = Vector3.new(p.Position.X - curve.center.X, 0, p.Position.Z - curve.center.Z)
	local a = -rel:Dot(curve.u) + lu / 2
	local b = -rel:Dot(curve.v) + lv / 2
	-- not this corner's slab: it doesn't reach past the arc, or it's on the far side of the center
	if a <= 0 or b <= 0 or math.sqrt(a * a + b * b) <= inner + 0.3 or a - lu > 0 or b - lv > 0 then
		return nil
	end
	-- reaching out onto a straight road isn't a corner to round (a little slack: a block's
	-- sidewalk corner is exactly on the road's edge, give or take rounding)
	if a > inner + 0.05 or b > inner + 0.05 then
		return nil
	end
	a, b = math.min(a, inner), math.min(b, inner)
	-- the corner's radius: its arc touches the road's inner edge on the diagonal
	local s = a + b - inner
	local disc = s * s - (a * a + b * b - inner * inner)
	if disc < 0 then
		return nil
	end
	local rho = s - math.sqrt(disc)
	if rho <= 0.05 or rho > lu or rho > lv then
		return nil
	end
	-- the corner, at the slab's middle height; inward is +u and +v from it
	local y = p.Position.Y
	local corner = Vector3.new(curve.center.X, y, curve.center.Z) - curve.u * a - curve.v * b
	local pieces = {}
	for _, r in { { rho, lu, 0, lv }, { 0, rho, rho, lv } } do
		local made = piece(p, corner, curve.u, curve.v, r[1], r[2], r[3], r[4])
		if made then
			table.insert(pieces, made)
		end
	end
	-- the round corner: a cylinder a hair lower, so its top doesn't flicker against the slabs'
	local disk = p:Clone()
	disk.Name = p.Name .. "Corner"
	disk:ClearAllChildren()
	disk.Shape = Enum.PartType.Cylinder
	disk.Size = Vector3.new(p.Size.Y - 0.02, rho * 2, rho * 2)
	disk.CFrame = CFrame.new(corner + (curve.u + curve.v) * rho - Vector3.new(0, 0.01, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	disk.Parent = p.Parent
	p:Destroy()
	return pieces
end

-- Rounds every slab under `roots` that reaches onto one of `curves` (road inner edge `inner`
-- round each center). Returns what else is still on a curve (anything solid near the ground), one
-- line each.
function RoadFit.roundCorners(roots: { Instance }, curves: { Curve }, inner: number, outer: number): { string }
	local queue: { Part } = {}
	local solids: { BasePart } = {}
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if isSlab(d) then
				table.insert(queue, d :: Part)
			elseif d:IsA("BasePart") and d.Transparency < 1 and d.Position.Y - d.Size.Y / 2 < 14 then
				table.insert(solids, d)
			end
		end
	end
	local function near(p: BasePart, curve: Curve): boolean
		local flat = Vector3.new(p.Position.X - curve.center.X, 0, p.Position.Z - curve.center.Z)
		return flat.Magnitude < (curve.outer or outer) + math.max(p.Size.X, p.Size.Z)
	end
	local rounded = 0
	while #queue > 0 do
		local p = table.remove(queue) :: Part
		for _, curve in curves do
			if near(p, curve) then
				local pieces = round(p, curve, curve.inner or inner)
				if pieces then
					rounded += 1
					for _, made in pieces do
						table.insert(queue, made)
					end
					break
				end
			end
		end
	end
	-- what's left on a curve: sample each solid part's footprint
	local report = {}
	for _, p in solids do
		if not p.Parent then
			continue
		end
		for _, curve in curves do
			if near(p, curve) then
				local worst = 0
				local inner, outer = curve.inner or inner, curve.outer or outer
				for i = -5, 5 do
					for j = -5, 5 do
						local w = p.CFrame:PointToWorldSpace(Vector3.new(i / 10 * p.Size.X, 0, j / 10 * p.Size.Z))
						local rel = Vector3.new(w.X - curve.center.X, 0, w.Z - curve.center.Z)
						local s, t = -rel:Dot(curve.u), -rel:Dot(curve.v)
						local d = rel.Magnitude
						if s > 0 and t > 0 and d > inner and d < outer then
							worst = math.max(worst, d - inner)
						end
					end
				end
				if worst > 0.5 then
					table.insert(report, string.format("%s on the curve at (%d, %d), %.1f studs past the curb", p:GetFullName(), curve.center.X, curve.center.Z, worst))
				end
			end
		end
	end
	table.insert(report, 1, `{rounded} corners rounded`)
	return report
end

-- Brings the street lamps that stood in the corners cut off by roundCorners back onto the sidewalk:
-- a pole with its arm and lamp (MapBuilder's streetLight), or a JouleLamp model. Returns how many.
function RoadFit.tuckLamps(roots: { Instance }, curves: { Curve }, inner: number): number
	local EDGE = 2.5 -- from the curb to the middle of the post
	local function shiftFor(at: Vector3): Vector3?
		for _, curve in curves do
			local r = curve.inner or inner
			local rel = Vector3.new(at.X - curve.center.X, 0, at.Z - curve.center.Z)
			local s, t, d = -rel:Dot(curve.u), -rel:Dot(curve.v), rel.Magnitude
			if s > 0 and t > 0 and s < r + 1 and t < r + 1 and d > r - EDGE + 0.1 then
				return rel.Unit * (r - EDGE - d)
			end
		end
		return nil
	end
	local moved = 0
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if d:IsA("Model") and d.Name == "JouleLamp" then
				local shift = shiftFor(d:GetPivot().Position)
				if shift then
					d:PivotTo(d:GetPivot() + shift)
					moved += 1
				end
			elseif d:IsA("Part") and d.Name == "Pole" and d.Size.Y == 18 then
				local shift = shiftFor(d.Position)
				if shift then
					local at = d.Position
					for _, name in { "Arm", "Lamp" } do
						local best, nearest = nil, 6
						for _, p in (d.Parent :: Instance):GetChildren() do
							if p.Name == name and p:IsA("BasePart") then
								local gap = Vector3.new(p.Position.X - at.X, 0, p.Position.Z - at.Z).Magnitude
								if gap < nearest then
									best, nearest = p, gap
								end
							end
						end
						if best then
							(best :: BasePart).Position += shift
						end
					end
					d.Position += shift
					moved += 1
				end
			end
		end
	end
	return moved
end

export type Hill = { center: Vector3, radius: number, height: number }

-- Takes every hill `reaches` says yes to out of `hills`, rewrites the terrain over each with
-- `writeHill` (which merges in the hills left), and moves everything under `roots` named in
-- `onGround` that stood on one down (or up) by the change in `groundHeight`. Returns how many it
-- took.
function RoadFit.dropHills(
	hills: { Hill },
	reaches: (Hill) -> boolean,
	groundHeight: (number, number) -> number,
	writeHill: (Hill) -> (),
	roots: { Instance },
	onGround: { [string]: boolean }
): number
	local dropped: { Hill } = {}
	for i = #hills, 1, -1 do
		if reaches(hills[i]) then
			table.insert(dropped, table.remove(hills, i) :: Hill)
		end
	end
	if #dropped == 0 then
		return 0
	end
	-- what stood on them, and the ground under it with the hills still there
	local before: { [Instance]: number } = {}
	local function under(p: Vector3): boolean
		for _, hill in dropped do
			if Vector3.new(p.X - hill.center.X, 0, p.Z - hill.center.Z).Magnitude < hill.radius then
				return true
			end
		end
		return false
	end
	table.move(dropped, 1, #dropped, #hills + 1, hills)
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if onGround[d.Name] and (d:IsA("Model") or (d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Model"))) then
				local p = if d:IsA("Model") then d:GetPivot().Position else (d :: BasePart).Position
				if under(p) then
					before[d] = groundHeight(p.X, p.Z)
				end
			end
		end
	end
	for _ = 1, #dropped do
		table.remove(hills)
	end
	for _, hill in dropped do
		writeHill(hill)
	end
	for d, y in before do
		local p = if d:IsA("Model") then d:GetPivot().Position else (d :: BasePart).Position
		local shift = Vector3.new(0, groundHeight(p.X, p.Z) - y, 0)
		if d:IsA("Model") then
			d:PivotTo(d:GetPivot() + shift)
		else
			(d :: BasePart).Position += shift
		end
	end
	return #dropped
end

return RoadFit
