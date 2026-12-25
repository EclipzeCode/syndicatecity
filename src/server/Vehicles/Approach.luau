--!strict
-- A way in from a road: it leaves the road square on with a flared mouth, goes round its bends in curves,
-- follows the ground, and opens the highway's curb where it crosses it. Used for the tales' places, the
-- business lots, and (Tools/Lanes) lanes in the finished map.

local Approach = {}

export type Look = "dirt" | "asphalt" | "gravel"
export type Spec = {
	wide: number,
	look: Look?,
	-- how far it widens on each side where it meets the road (none: it joins something square)
	flare: number?,
	-- the road's top where it starts, and how far it runs on in under it
	roadTop: number?,
	under: number?,
	-- what it comes to: the height there, and whether it's finished with a round end
	endTop: number?,
	round: boolean?,
	-- a hair up or down, for one that crosses or joins another
	lift: number?,
	name: string?,
}

local COLORS: { [string]: Color3 } = {
	dirt = Color3.new(0.745098, 0.580392, 0.4),
	asphalt = Color3.fromRGB(74, 76, 86),
	gravel = Color3.fromRGB(222, 206, 174),
}
local SURFACE: { [string]: string } = { dirt = "dirt", asphalt = "paved", gravel = "paved" }
local RUTS = Color3.new(0.627451, 0.470588, 0.337255)
local CURB = Color3.new(0.666667, 0.643137, 0.603922)
local THICK = 1
local RISE = 0.2

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
params.IgnoreWater = true

local function groundY(at: Vector3): number
	local hit = workspace:Raycast(Vector3.new(at.X, 140, at.Z), Vector3.new(0, -260, 0), params)
	return if hit then hit.Position.Y else at.Y
end

local function dress(p: BasePart, parent: Instance, name: string, color: Color3, surface: string?)
	p.Name = name
	p.Anchored = true
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CastShadow = false
	p.CanTouch = false
	if surface then
		p:SetAttribute("Surface", surface)
	else
		p.CanCollide, p.CanQuery = false, false
	end
	p.Parent = parent
end

-- A triangle with its top face through a, b and c, `thick` deep, out of two wedges.
function Approach.triangle(parent: Instance, a: Vector3, b: Vector3, c: Vector3, thick: number, name: string, color: Color3, surface: string?)
	local ab, ac, bc = (b - a).Magnitude, (c - a).Magnitude, (c - b).Magnitude
	if ab >= ac and ab >= bc then
		a, c = c, a
	elseif ac >= ab and ac >= bc then
		a, b = b, a
	end
	if (c - b).Magnitude < 0.05 then
		return
	end
	local along = (c - b).Unit
	local foot = b + along * (a - b):Dot(along)
	local height = (a - foot).Magnitude
	if height < 0.05 then
		return
	end
	local up = (a - foot).Unit
	local normal = up:Cross(along)
	if normal.Y < 0 then
		normal = -normal
	end
	for _, corner in { b, c } do
		local length = (corner - foot).Magnitude
		if length > 0.05 then
			local back = (foot - corner).Unit
			local w = Instance.new("WedgePart")
			w.Size = Vector3.new(thick, height, length)
			w.CFrame = CFrame.fromMatrix((foot + corner) / 2 + up * height / 2 - normal * thick / 2, up:Cross(back), up, back)
			dress(w, parent, name, color, surface)
		end
	end
end

-- The line through `points` with its corners rounded off.
function Approach.curve(points: { Vector3 }): { Vector3 }
	local out = { flat(points[1]) }
	local function to(p: Vector3)
		local from = out[#out]
		local steps = math.max(1, math.ceil((p - from).Magnitude / 12))
		for i = 1, steps do
			table.insert(out, from:Lerp(p, i / steps))
		end
	end
	for i = 2, #points - 1 do
		local a, b, c = flat(points[i - 1]), flat(points[i]), flat(points[i + 1])
		local cut = math.min((b - a).Magnitude * 0.48, (c - b).Magnitude * 0.48, 34)
		local p, q = b + (a - b).Unit * cut, b + (c - b).Unit * cut
		if (p - out[#out]).Magnitude > 0.5 then
			to(p)
		end
		for k = 1, 6 do
			local t = k / 6
			table.insert(out, p:Lerp(b, t):Lerp(b:Lerp(q, t), t))
		end
	end
	to(flat(points[#points]))
	return out
end

type Rib = { at: Vector3, side: Vector3, half: number, top: number, along: number }

local function ribs(points: { Vector3 }, spec: Spec): { Rib }
	local line = Approach.curve(points)
	local flare = spec.flare or 0
	-- the mouth's own ribs, close together
	if flare > 0 and #line > 1 then
		local d = (line[2] - line[1]).Unit
		local room = (line[2] - line[1]).Magnitude
		local extra = {}
		for _, s in { 0.12, 0.3, 0.6, 1 } do
			if s * flare < room - 0.3 then
				table.insert(extra, line[1] + d * s * flare)
			end
		end
		for i = #extra, 1, -1 do
			table.insert(line, 2, extra[i])
		end
	end
	if (spec.under or 0) > 0 then
		table.insert(line, 1, line[1] - (line[2] - line[1]).Unit * (spec.under :: number))
	end
	local whole = 0
	for i = 2, #line do
		whole += (line[i] - line[i - 1]).Magnitude
	end
	local out: { Rib } = {}
	local along = -(spec.under or 0)
	whole += along
	for i, p in line do
		if i > 1 then
			along += (p - line[i - 1]).Magnitude
		end
		local before = if i > 1 then (p - line[i - 1]).Unit else (line[2] - p).Unit
		local after = if i < #line then (line[i + 1] - p).Unit else before
		local d = (before + after).Unit
		local half = spec.wide / 2
		if flare > 0 and along < flare then
			local t = 1 - math.max(along, 0) / flare
			half += flare * (1 - math.sqrt(math.max(0, 1 - t * t)))
		end
		local top = groundY(p) + RISE
		if spec.roadTop then
			local t = math.clamp(along / 12, 0, 1)
			top = (spec.roadTop - 0.03) * (1 - t) + top * t
			if along < 0 then
				top = spec.roadTop - 0.08
			end
		end
		if spec.endTop then
			local t = math.clamp((whole - along) / 12, 0, 1)
			top = spec.endTop * (1 - t) + top * t
		end
		table.insert(out, { at = p, side = Vector3.new(-d.Z, 0, d.X), half = half / math.max(0.7, before:Dot(d)), top = top + (spec.lift or 0), along = along })
	end
	return out
end

local function quad(parent: Instance, a: Rib, b: Rib, from: number?, to: number?, up: number, thick: number, name: string, color: Color3, surface: string?)
	local function edge(r: Rib, s: number, x: number?): Vector3
		local out = if x then x else s * r.half
		return r.at + r.side * out + Vector3.new(0, r.top + up, 0)
	end
	local al, ar, bl, br = edge(a, -1, from), edge(a, 1, to), edge(b, -1, from), edge(b, 1, to)
	local mid, tip = (al + ar) / 2, (bl + br) / 2
	local d = tip - mid
	if d.Magnitude < 0.05 then
		return
	end
	if a.side:Dot(b.side) > 0.9999 and math.abs(flat(d).Unit:Dot(a.side)) < 0.01 and math.abs((ar - al).Magnitude - (br - bl).Magnitude) < 0.05 then
		local p = Instance.new("Part")
		p.Size = Vector3.new((ar - al).Magnitude, thick, d.Magnitude)
		p.CFrame = CFrame.lookAt(mid, tip) * CFrame.new(0, -thick / 2, -d.Magnitude / 2)
		dress(p, parent, name, color, surface)
		return
	end
	Approach.triangle(parent, al, ar, br, thick, name, color, surface)
	Approach.triangle(parent, al, br, bl, thick, name, color, surface)
end

-- Lays one along `points`, the first of them at the road's edge.
function Approach.lay(parent: Instance, points: { Vector3 }, spec: Spec)
	local look = spec.look or "dirt"
	local name, color, surface = spec.name or "Track", COLORS[look], SURFACE[look]
	local list = ribs(points, spec)
	for i = 1, #list - 1 do
		quad(parent, list[i], list[i + 1], nil, nil, 0, THICK, name, color, surface)
	end
	local last = list[#list]
	if spec.round then
		local cap = Instance.new("Part")
		cap.Shape = Enum.PartType.Cylinder
		cap.Size = Vector3.new(THICK, last.half * 2, last.half * 2)
		cap.CFrame = CFrame.new(last.at.X, last.top - THICK / 2 - 0.02, last.at.Z) * CFrame.Angles(0, 0, math.rad(90))
		dress(cap, parent, name, color, surface)
	end
	if look == "dirt" and spec.wide >= 10 then
		-- two worn lines, as the dirt roads have
		local off, wide = spec.wide * 0.21, spec.wide * 0.06
		for i = 1, #list - 1 do
			if list[i].along >= (spec.flare or 0) - 0.5 then
				for _, s in { -1, 1 } do
					quad(parent, list[i], list[i + 1], s * off - wide, s * off + wide, 0.04, 0.12, "Ruts", RUTS, nil)
				end
			end
		end
	end
end

local function curbPiece(parent: Instance, frame: CFrame, size: Vector3, from: number, to: number, color: Color3)
	if to - from < 0.3 then
		return
	end
	local p = Instance.new("Part")
	p.Size = Vector3.new(size.X, size.Y, to - from)
	p.CFrame = frame * CFrame.new(0, 0, (from + to) / 2)
	dress(p, parent, "JunctionCurb", color, "paved")
	p.CastShadow = false
end

-- Opens the highway's curb at `at` (on its edge), `wide` across.
function Approach.openCurb(at: Vector3, wide: number)
	local map = workspace:FindFirstChild("Map")
	local roads = map and map:FindFirstChild("Roads")
	if not roads then
		return
	end
	-- (a tile's curb can't be queried, so they're looked for by where they are)
	local near: { BasePart } = {}
	for _, child in roads:GetChildren() do
		local p = if child.Name == "RoadHighway" then child:FindFirstChild("Curb") elseif child.Name == "JunctionCurb" then child else nil
		if p and p:IsA("BasePart") and flat(p.Position - at).Magnitude < 90 then
			table.insert(near, p)
		end
	end
	for _, p in near do
		local here = p.CFrame:PointToObjectSpace(at)
		-- a tile's has both sides of the road in one; a join's is one straight piece
		local sides = if p.Name == "Curb" then { -1, 1 } else { 0 }
		local thin = if p.Name == "Curb" then 1.2 else p.Size.X
		if p.Name == "JunctionCurb" and p.Size.Y > p.Size.X * 2 then
			continue
		end
		local cut = false
		for _, s in sides do
			local x = s * (p.Size.X - thin) / 2
			cut = cut or (math.abs(here.X - x) < 4 and here.Z - wide / 2 < p.Size.Z / 2 and here.Z + wide / 2 > -p.Size.Z / 2)
		end
		if not cut then
			continue
		end
		for _, s in sides do
			local x = s * (p.Size.X - thin) / 2
			local frame, size, long = p.CFrame * CFrame.new(x, 0, 0), Vector3.new(thin, p.Size.Y, 0), p.Size.Z / 2
			if math.abs(here.X - x) < 4 then
				curbPiece(p.Parent :: Instance, frame, size, -long, math.min(long, here.Z - wide / 2), CURB)
				curbPiece(p.Parent :: Instance, frame, size, math.max(-long, here.Z + wide / 2), long, CURB)
			else
				curbPiece(p.Parent :: Instance, frame, size, -long, long, CURB)
			end
		end
		p:Destroy()
	end
end

-- A sloped way up onto something: from its foot to the edge it meets, with grassed banks.
function Approach.ramp(parent: Instance, foot: Vector3, top: Vector3, wide: number, look: Look?)
	local kind = look or "dirt"
	local d = flat(top - foot).Unit
	local side = Vector3.new(-d.Z, 0, d.X) * wide / 2
	local color, surface = COLORS[kind], SURFACE[kind]
	Approach.triangle(parent, foot - side, foot + side, top + side, THICK, "Ramp", color, surface)
	Approach.triangle(parent, foot - side, top + side, top - side, THICK, "Ramp", color, surface)
	local grass = Color3.fromRGB(122, 178, 72)
	for _, s in { -1, 1 } do
		local edge, out = side * s, side.Unit * s * (top.Y - foot.Y) * 1.3
		local low = Vector3.new(top.X, foot.Y - 0.3, top.Z) + edge + out
		-- (its slope, and the face at its end against what it meets)
		Approach.triangle(parent, foot + edge - Vector3.new(0, 0.02, 0), top + edge - Vector3.new(0, 0.02, 0), low, 0.6, "Bank", grass, "grass")
	end
	if kind == "dirt" then
		local rise = Vector3.new(0, 0.04, 0)
		for _, s in { -1, 1 } do
			local x = side.Unit * s * wide * 0.21
			local a, b = foot + x + rise, top + x + rise
			local p = Instance.new("Part")
			p.Size = Vector3.new(wide * 0.12, 0.12, (b - a).Magnitude)
			p.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.06, 0)
			dress(p, parent, "Ruts", RUTS, nil)
		end
	end
end

return Approach
