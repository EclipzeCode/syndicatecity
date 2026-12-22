--!strict
-- v0.10 Finds overlapping faces: two flat Parts whose faces lie in the same plane, look the same way
-- and overlap, which flickers on screen. Only what shows counts: parts of the same color and
-- material can't be told apart, and a face buried inside something solid isn't seen.
--
-- FaceScan.scan(root) returns the pairs. Plain block Parts only (meshes are checked in Blender).

local FaceScan = {}

export type Hit = { a: BasePart, b: BasePart, at: Vector3, area: number }

type Face = { part: BasePart, center: Vector3, normal: Vector3, u: Vector3, v: Vector3, hu: number, hv: number }

local PLANE = 0.012 -- faces closer than this fight
local MIN_AREA = 0.15
local AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }

-- How far the two faces' rectangles overlap, and the middle of it, in a's frame. (Faces turned to
-- each other by something other than a right angle are measured by b's bounds: near enough.)
local function overlap(a: Face, b: Face): (number, Vector3)
	local d = b.center - a.center
	local du, dv = d:Dot(a.u), d:Dot(a.v)
	local bu = math.abs(b.u:Dot(a.u)) * b.hu + math.abs(b.v:Dot(a.u)) * b.hv
	local bv = math.abs(b.u:Dot(a.v)) * b.hu + math.abs(b.v:Dot(a.v)) * b.hv
	local u0, u1 = math.max(-a.hu, du - bu), math.min(a.hu, du + bu)
	local v0, v1 = math.max(-a.hv, dv - bv), math.min(a.hv, dv + bv)
	if u1 - u0 <= 0.05 or v1 - v0 <= 0.05 then
		return 0, a.center
	end
	return (u1 - u0) * (v1 - v0), a.center + a.u * ((u0 + u1) / 2) + a.v * ((v0 + v1) / 2)
end

function FaceScan.scan(root: Instance): { Hit }
	local groups: { [string]: { Face } } = {}
	local n = 0
	for _, d in root:GetDescendants() do
		if not (d:IsA("Part") and d.Shape == Enum.PartType.Block and d.Transparency < 0.95) or d:FindFirstChildOfClass("SpecialMesh") then
			continue
		end
		n += 1
		if n % 4000 == 0 then
			task.wait()
		end
		local part = d :: Part
		local half = part.Size / 2
		local halves = { half.X, half.Y, half.Z }
		for i = 1, 3 do
			local j, k = i % 3 + 1, (i + 1) % 3 + 1
			if halves[j] * halves[k] * 4 < MIN_AREA then
				continue
			end
			local axis = part.CFrame:VectorToWorldSpace(AXES[i])
			for s = -1, 1, 2 do
				local normal = axis * s
				local center = part.Position + normal * halves[i]
				local face: Face = {
					part = part,
					center = center,
					normal = normal,
					u = part.CFrame:VectorToWorldSpace(AXES[j]),
					v = part.CFrame:VectorToWorldSpace(AXES[k]),
					hu = halves[j],
					hv = halves[k],
				}
				local key = string.format(
					"%d %d %d %d",
					math.round(normal.X * 200),
					math.round(normal.Y * 200),
					math.round(normal.Z * 200),
					math.round(center:Dot(normal) * 20)
				)
				local group = groups[key]
				if not group then
					group = {}
					groups[key] = group
				end
				table.insert(group, face)
			end
		end
	end

	local hits: { Hit } = {}
	local tests = 0
	for _, group in groups do
		-- along one axis, so each face is only compared with the ones near it
		local u = group[1].u
		local reach = {}
		for _, face in group do
			reach[face] = math.abs(face.u:Dot(u)) * face.hu + math.abs(face.v:Dot(u)) * face.hv
		end
		table.sort(group, function(a, b)
			return a.center:Dot(u) - reach[a] < b.center:Dot(u) - reach[b]
		end)
		for i, a in group do
			local far = a.center:Dot(u) + reach[a]
			for j = i + 1, #group do
				local b = group[j]
				if b.center:Dot(u) - reach[b] > far then
					break
				end
				tests += 1
				if tests % 50000 == 0 then
					task.wait()
				end
				if math.abs((b.center - a.center):Dot(a.normal)) > PLANE then
					continue
				end
				if a.part.Color == b.part.Color and a.part.Material == b.part.Material and a.part.Transparency == b.part.Transparency then
					continue
				end
				local area, at = overlap(a, b)
				if area < MIN_AREA then
					continue
				end
				-- covered by something solid in front of it?
				local hidden = false
				for _, over in workspace:GetPartBoundsInRadius(at + a.normal * 0.06, 0.02) do
					if over ~= a.part and over ~= b.part and over.Transparency < 0.05 and over:IsA("Part") then
						hidden = true
						break
					end
				end
				if not hidden and a.normal.Y > -0.9 then
					table.insert(hits, { a = a.part, b = b.part, at = at, area = area })
				end
			end
		end
	end
	return hits
end

return FaceScan
