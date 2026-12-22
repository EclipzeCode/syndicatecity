--!strict
-- Road joins: the asphalt, curbs and paint where roads meet at anything but a plain crossroads
-- or a right-angle curve (MapBuilder's "patch" joints). It lives here because MapBuilder is near
-- Studio's 200,000-character script limit.
--
-- A join is drawn as:
--   * the asphalt: every road's end out to where its tiles start, plus a rounded corner between
--     each pair of neighboring roads (a fillet of radius CORNER, tangent to both road edges), so a
--     car turning sweeps round a curb rather than a sharp notch of grass
--   * a curb along each corner, the road's own style: the highway's tall concrete curb, or a
--     street's low gutter band
--   * the white edge line, carried round each corner at the road's own inset
--   * a stop bar across the incoming lane of every road that doesn't run straight through
--   * the highway's double yellow line carried across, where it runs straight through
-- Where the shape can't be rounded cleanly (a very sharp fork, a dirt road, an edge too short for
-- both ends), the join falls back to the plain flat patch it always had.
--
-- Nothing here overlaps: the asphalt is a fan of triangles meeting edge to edge; curb and paint
-- pieces round a bend alternate a hair in height so no two top faces ever share a plane.

local RoadJoins = {}

export type Mouth = {
	key: any, -- the caller's handle for the road (MapBuilder's edge)
	dir: Vector3, -- flat unit direction from the node out along the road
	width: number,
	kind: string, -- "street", "wide", "highway" or "dirt"
	trim: number, -- how far back its tiles must stop at least (clear of the other roads)
}

export type Plan = {
	trims: { [any]: number },
	draw: (parent: Instance, top: number, color: Color3) -> (),
}

-- corner radius at the curb, by whether a highway is in the corner
local CORNER = { street = 10, highway = 14 }
-- the most a corner may push a road's tiles back past where the roads' edges cross
local MAX_TANGENT = 40
-- roads closer than this (degrees) aren't rounded: the fork's too sharp
local MIN_ANGLE = 25
-- neighbors this far apart (degrees) or more are one road's straight side, not a corner
local STRAIGHT = 170
local ARC_STEPS = 6
-- the widest a nearly flat corner may be drawn
local MAX_RADIUS = 90

local COLORS = {
	white = Color3.new(0.92549, 0.917647, 0.878431),
	yellow = Color3.new(0.941176, 0.768627, 0.25098),
	curb = Color3.new(0.666667, 0.643137, 0.603922),
	gutter = Color3.new(0.611765, 0.596078, 0.564706),
}

-- the edge line's inset from the road's edge, and the curb's width and height, by kind (a wide
-- road is a street tile stretched sideways, so its marks are too)
local function style(kind: string): (number, number, number, Color3)
	if kind == "highway" then
		return 4.15, 1.8, 0.8, COLORS.curb
	end
	local stretch = if kind == "wide" then 48 / 36 else 1
	return 2.65 * stretch, 1.6 * stretch, 0.22, COLORS.gutter
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- the left-hand normal (toward the next road counter-clockwise, seen from above)
local function leftOf(d: Vector3): Vector3
	return Vector3.new(-d.Z, 0, d.X)
end

local function cross2(a: Vector3, b: Vector3): number
	return a.X * b.Z - a.Z * b.X
end

-- Where the lines p + u t and q + v s cross: (t, s), or nil if they're parallel.
local function intersect(p: Vector3, u: Vector3, q: Vector3, v: Vector3): (number?, number?)
	local den = cross2(u, v)
	if math.abs(den) < 1e-6 then
		return nil, nil
	end
	local w = q - p
	return cross2(w, v) / den, cross2(w, u) / den
end

local function basePart(class: string, props: { [string]: any }): BasePart
	local p = Instance.new(class) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.CastShadow = false
	p.CanTouch = false
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- A flat triangle a, b, c (all at the height of its top face), 1 stud thick, out of two wedges
-- split along its height onto its longest side.
function RoadJoins.triangle(parent: Instance, a: Vector3, b: Vector3, c: Vector3, props: { [string]: any }): { BasePart }
	local made = {}
	local ab, ac, bc = (b - a).Magnitude, (c - a).Magnitude, (c - b).Magnitude
	if ab >= ac and ab >= bc then
		a, c = c, a
	elseif ac >= ab and ac >= bc then
		a, b = b, a
	end
	local along = (c - b).Unit
	local foot = b + along * (a - b):Dot(along)
	local height = (a - foot).Magnitude
	if height < 0.05 then
		return made
	end
	local up = (a - foot).Unit
	for _, corner in { b, c } do
		local length = (corner - foot).Magnitude
		if length > 0.05 then
			-- a wedge's sloped face runs from its top-back edge (+Y, +Z) down to its bottom-front
			-- edge (-Y, -Z): here "up" is toward a and "back" is toward the foot
			local back = (foot - corner).Unit
			local right = up:Cross(back)
			local w = basePart("WedgePart", props)
			w.Size = Vector3.new(1, height, length)
			w.CFrame = CFrame.fromMatrix((foot + corner) / 2 + up * height / 2 + Vector3.new(0, -0.5, 0), right, up, back)
			w.Parent = parent
			table.insert(made, w)
		end
	end
	return made
end

-- The plain flat patch: the outline round every road's square end (a convex hull), for joins
-- that can't be rounded.
function RoadJoins.patch(parent: Instance, center: Vector3, mouths: { Mouth }, trims: { [any]: number }, top: number, color: Color3)
	local points: { Vector2 } = {}
	for _, m in mouths do
		local side = leftOf(m.dir) * m.width / 2
		local t = trims[m.key] or m.trim
		for _, corner in { center + m.dir * t + side, center + m.dir * t - side } do
			table.insert(points, Vector2.new(corner.X, corner.Z))
		end
	end
	table.sort(points, function(p, q)
		return p.X < q.X or (p.X == q.X and p.Y < q.Y)
	end)
	local function turn(o: Vector2, p: Vector2, q: Vector2): number
		return (p.X - o.X) * (q.Y - o.Y) - (p.Y - o.Y) * (q.X - o.X)
	end
	local hull: { Vector2 } = {}
	for pass = 1, 2 do
		local start = #hull
		local from, to, step = 1, #points, 1
		if pass == 2 then
			from, to, step = #points, 1, -1
		end
		for i = from, to, step do
			local p = points[i]
			while #hull >= start + 2 and turn(hull[#hull - 1], hull[#hull], p) <= 0 do
				table.remove(hull)
			end
			table.insert(hull, p)
		end
		table.remove(hull)
	end
	if #hull < 3 then
		return
	end
	local props = { Name = "JunctionTop", Color = color, CanCollide = false, CanQuery = false }
	local mid = Vector3.zero
	for _, p in hull do
		mid += Vector3.new(p.X, top, p.Y)
	end
	mid /= #hull
	for i = 1, #hull do
		local p, q = hull[i], hull[i % #hull + 1]
		RoadJoins.triangle(parent, mid, Vector3.new(p.X, top, p.Y), Vector3.new(q.X, top, q.Y), props)
	end
end

-- A strip along the polyline `points` (flat, at height `y` for its center), `width` wide and
-- `height` tall, offset `inset` to the inner side (`inward[i]` at each point). Pieces alternate
-- a hundredth in height, and stretch just enough to close the gap on the outside of each bend.
local function strip(parent: Instance, name: string, points: { Vector3 }, inward: { Vector3 }, inset: { number }, width: number, height: number, y: number, color: Color3)
	local line: { Vector3 } = {}
	for i, p in points do
		local q = p + inward[i] * inset[i]
		-- (points can land on each other once they're moved in: no direction between them, and a
		-- bend worked out from one would be NaN)
		if #line == 0 or (q - line[#line]).Magnitude > 0.05 then
			table.insert(line, q)
		end
	end
	for i = 1, #line - 1 do
		local a, b = line[i], line[i + 1]
		local length = (b - a).Magnitude
		if length > 0.05 then
			-- the bend at each end: overlap the neighbor by half the width times its tangent
			local function bend(j: number): number
				local prev, nxt = line[j - 1], line[j + 1]
				if not prev or not nxt then
					return 0
				end
				local u, v = (line[j] - prev).Unit, (nxt - line[j]).Unit
				local angle = math.acos(math.clamp(u:Dot(v), -1, 1))
				return width / 2 * math.tan(angle / 2)
			end
			local extraA, extraB = bend(i), bend(i + 1)
			local dir = (b - a) / length
			local h = height + (i % 2) * 0.01
			local mid = (a + b) / 2 + dir * (extraB - extraA) / 2
			local piece = basePart("Part", { Name = name, Color = color, CanCollide = false, CanQuery = false })
			piece.Size = Vector3.new(width, h, length + extraA + extraB)
			piece.CFrame = CFrame.lookAt(Vector3.new(mid.X, y + h / 2, mid.Z), Vector3.new(mid.X + dir.X, y + h / 2, mid.Z + dir.Z))
			piece.Parent = parent
		end
	end
end

-- Plans the join at `center` for `mouths`: how far back each road's tiles stop, and how to draw
-- the rest. Nil and why if it can't be rounded (draw it with RoadJoins.patch). `cap` (default
-- MAX_TANGENT) limits how far any corner pushes the tiles back past where the edges cross, for a
-- join on a short road.
function RoadJoins.plan(center: Vector3, mouths: { Mouth }, cap: number?): (Plan?, string?)
	local maxTangent = cap or MAX_TANGENT
	if #mouths < 2 then
		return nil, "dead end"
	end
	for _, m in mouths do
		if m.kind == "dirt" then
			return nil, "dirt"
		end
	end
	local order = table.clone(mouths)
	table.sort(order, function(a, b)
		return math.atan2(a.dir.Z, a.dir.X) < math.atan2(b.dir.Z, b.dir.X)
	end)
	local n = #order
	local trims: { [any]: number } = {}
	for _, m in order do
		trims[m.key] = m.trim
	end

	-- the corners, one between each road and the next counter-clockwise
	-- (`back`: where every road leaves on one side, the point on the empty side the outline
	-- goes round by, so it never doubles back past the node)
	type Corner = { a: Mouth, b: Mouth, straight: boolean, x: Vector3?, ta: number, tb: number, c: Vector3?, r: number, back: Vector3? }
	local corners: { Corner } = {}
	for i, a in order do
		local b = order[i % n + 1]
		local angle = math.atan2(cross2(a.dir, b.dir), a.dir:Dot(b.dir))
		if angle <= 0 then
			angle += 2 * math.pi
		end
		local deg = math.deg(angle)
		if deg < MIN_ANGLE then
			return nil, "sharp fork"
		end
		local corner: Corner = { a = a, b = b, straight = deg >= STRAIGHT, x = nil, ta = 0, tb = 0, c = nil, r = 0, back = nil }
		if deg > 180 then
			local half = angle / 2
			local mid = a.dir * math.cos(half) + leftOf(a.dir) * math.sin(half)
			corner.back = center + mid * math.min(a.width, b.width) / 2
		end
		if not corner.straight then
			-- where a's left edge and b's right edge cross
			local pa = center + leftOf(a.dir) * a.width / 2
			local pb = center - leftOf(b.dir) * b.width / 2
			local t, s = intersect(pa, a.dir, pb, b.dir)
			if not t or not s then
				return nil, "parallel edges"
			end
			local r = if a.kind == "highway" or b.kind == "highway" then CORNER.highway else CORNER.street
			local cot = 1 / math.tan(angle / 2)
			-- a sharp fork pushes the tangent points far out: shrink the corner to fit
			r = math.min(r, maxTangent / cot)
			local g = r * cot
			-- a narrow road meeting a wide one at a slant: its edge can cross the other's behind the
			-- node, so widen the (nearly flat) corner until the curb starts out in front of it
			if t + g < 1 or s + g < 1 then
				g = 1 - math.min(t, s)
				r = g / cot
				if r > MAX_RADIUS then
					return nil, `edges cross behind the node ({t}, {s})`
				end
			end
			corner.x = pa + a.dir * t
			corner.ta, corner.tb = t + g, s + g
			corner.c = corner.x + (a.dir + b.dir).Unit * (r / math.sin(angle / 2))
			corner.r = r
			trims[a.key] = math.max(trims[a.key], t + g)
			trims[b.key] = math.max(trims[b.key], s + g)
		end
		table.insert(corners, corner)
	end

	-- the asphalt's outline seen from the node: each road's two corners, then the point its edge
	-- meets the next road's; it must go round the node one way only, or the shape folds over
	local outline: { Vector3 } = {}
	for i, m in order do
		local t = trims[m.key]
		local side = leftOf(m.dir) * m.width / 2
		table.insert(outline, center + m.dir * t - side)
		table.insert(outline, center + m.dir * t + side)
		local corner = corners[i]
		if corner.x or corner.back then
			table.insert(outline, (corner.x or corner.back) :: Vector3)
		end
	end
	for i, p in outline do
		local q = outline[i % #outline + 1]
		if cross2(p - center, q - center) <= 0.01 then
			return nil, `outline folds at {i} of {#outline}`
		end
	end

	local function draw(parent: Instance, top: number, color: Color3)
		local fill = { Name = "JunctionTop", Color = color, CanCollide = true, CanQuery = true }
		local function at(p: Vector3): Vector3
			return Vector3.new(p.X, top, p.Z)
		end
		-- (drivable, like the road: a car cutting the corner stays on asphalt)
		local function triangle(a: Vector3, b: Vector3, c: Vector3)
			for _, w in RoadJoins.triangle(parent, at(a), at(b), at(c), fill) do
				w:SetAttribute("Surface", "asphalt")
			end
		end
		for i, p in outline do
			triangle(center, p, outline[i % #outline + 1])
		end
		-- paint sits clear above the asphalt; curbs stand on it
		local paintY = top + 0.075
		for _, corner in corners do
			local a, b = corner.a, corner.b
			local la, lb = leftOf(a.dir), leftOf(b.dir)
			local startA = center + a.dir * trims[a.key] + la * a.width / 2
			local endB = center + b.dir * trims[b.key] - lb * b.width / 2
			-- the corner's edge, from where a's tiles end round to where b's start, with the
			-- inside (toward the asphalt) at each point
			local points, inward = { startA }, { -la }
			if corner.x then
				local x, c = corner.x :: Vector3, corner.c :: Vector3
				local t1 = center + la * a.width / 2 + a.dir * corner.ta
				local t2 = center - lb * b.width / 2 + b.dir * corner.tb
				-- round the fillet: the asphalt lies outside its circle
				local fillet: { Vector3 } = { t1 }
				local u1, u2 = flat(t1 - c), flat(t2 - c)
				local p1, p2 = math.atan2(u1.Z, u1.X), math.atan2(u2.Z, u2.X)
				local sweep = (p2 - p1 + math.pi) % (2 * math.pi) - math.pi
				for k = 1, ARC_STEPS - 1 do
					local phi = p1 + sweep * k / ARC_STEPS
					table.insert(fillet, c + Vector3.new(math.cos(phi), 0, math.sin(phi)) * corner.r)
				end
				table.insert(fillet, t2)
				for k = 1, #fillet - 1 do
					triangle(x, fillet[k], fillet[k + 1])
				end
				table.insert(points, t1)
				table.insert(inward, -la)
				for k = 2, #fillet - 1 do
					table.insert(points, fillet[k])
					table.insert(inward, flat(fillet[k] - c).Unit)
				end
				table.insert(points, t2)
				table.insert(inward, lb)
				table.insert(points, endB)
				table.insert(inward, lb)
			else
				-- one road's straight side: inward is toward the node all along
				local toward = leftOf(flat(endB - startA).Unit)
				if toward:Dot(center - startA) < 0 then
					toward = -toward
				end
				inward[1] = toward
				if corner.back then
					-- round the empty side by the back point, each leg facing the node
					local back = corner.back :: Vector3
					local function facing(p: Vector3, q: Vector3): Vector3
						local n = leftOf(flat(q - p).Unit)
						return if n:Dot(center - p) < 0 then -n else n
					end
					inward[1] = facing(startA, back)
					table.insert(points, back)
					table.insert(inward, (facing(startA, back) + facing(back, endB)).Unit)
					toward = facing(back, endB)
				end
				table.insert(points, endB)
				table.insert(inward, toward)
			end
			-- drop repeats (a corner whose tiles end right at the fillet)
			local ps, ins = {}, {}
			for k, p in points do
				if #ps == 0 or (p - ps[#ps]).Magnitude > 0.05 then
					table.insert(ps, at(p))
					table.insert(ins, inward[k])
				end
			end
			if #ps >= 2 then
				local insetA, insetB = style(a.kind), style(b.kind)
				local major = if b.kind == "highway" then b.kind else a.kind
				local _, curbW, curbH, curbColor = style(major)
				local half, lines = {}, {}
				for k = 1, #ps do
					local f = if #ps > 1 then (k - 1) / (#ps - 1) else 0
					table.insert(half, curbW / 2)
					table.insert(lines, insetA + (insetB - insetA) * f)
				end
				strip(parent, "JunctionCurb", ps, ins, half, curbW, curbH + 0.08, top, curbColor)
				strip(parent, "JunctionLine", ps, ins, lines, 0.9, 0.08, paintY - 0.04, COLORS.white)
			end
		end
		-- roads running straight through, and the rest that stop for them
		local through: { [Mouth]: boolean } = {}
		for i = 1, n do
			for j = i + 1, n do
				local a, b = order[i], order[j]
				if a.dir:Dot(b.dir) < -0.97 and a.kind == b.kind then
					through[a], through[b] = true, true
					if a.kind == "highway" then
						local pa, pb = at(center + a.dir * trims[a.key]), at(center + b.dir * trims[b.key])
						local along = flat(pb - pa).Unit
						local side = leftOf(along)
						for _, off in { -0.6, 0.6 } do
							local q1, q2 = pa + side * off, pb + side * off
							strip(parent, "JunctionLine", { q1, q2 }, { side, side }, { 0, 0 }, 0.5, 0.08, paintY - 0.04, COLORS.yellow)
						end
					end
				end
			end
		end
		if n >= 3 then
			for _, m in order do
				if not through[m] then
					-- across the incoming (right-hand) lane, just inside the join (a little thicker
					-- than the edge line it meets, so their tops never share a plane)
					local inset = style(m.kind)
					local right = -m.dir:Cross(Vector3.yAxis)
					local base = center + m.dir * (trims[m.key] - 1.2)
					local from, to = base + right * 0.9, base + right * (m.width / 2 - inset)
					local along = flat(to - from).Unit
					strip(parent, "JunctionLine", { at(from), at(to) }, { along, along }, { 0, 0 }, 1.6, 0.1, paintY - 0.04, COLORS.white)
				end
			end
		end
	end

	return { trims = trims, draw = draw }
end

return RoadJoins
