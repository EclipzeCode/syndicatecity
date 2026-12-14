--!strict
-- v0.6 boat routes: the shortest way by water between two points, over the water grid MapBuilder
-- writes (Workspace.Map.WaterGrid: a StringValue of "1" for open water and "0" for land,
-- shallows, docks and piers, one character per Cell-stud square, Width per row, Height rows,
-- the first square centered on (OriginX, OriginZ)).
--
-- A* over the squares (eight ways), dearer next to the shore so routes keep to the middle of the
-- river and away from the beach, then pulled straight wherever open water allows. Used by the
-- phone's GPS and the boat's buoys on the client, and by the tests on the server.

local WaterRoute = {}

export type Grid = {
	cells: buffer,
	near: buffer,
	width: number,
	height: number,
	cell: number,
	x0: number,
	z0: number,
}

local SHORE_COST = 2.5
local DIAGONAL = math.sqrt(2)
-- how far (in squares) to look for open water from a point on land or a dock
local SEARCH_RADIUS = 14

local cached: Grid? = nil
local cachedFrom: StringValue? = nil

-- The water grid, read once from Workspace.Map.WaterGrid; nil until it's there.
function WaterRoute.grid(): Grid?
	local map = workspace:FindFirstChild("Map")
	local value = map and map:FindFirstChild("WaterGrid") :: StringValue?
	if not value then
		return nil
	end
	if cached and cachedFrom == value then
		return cached
	end
	local width = value:GetAttribute("Width") :: number
	local height = value:GetAttribute("Height") :: number
	local text = value.Value
	if typeof(width) ~= "number" or typeof(height) ~= "number" or #text ~= width * height then
		return nil
	end
	local cells = buffer.fromstring(text)
	-- open squares with land beside them
	local near = buffer.create(width * height)
	for z = 0, height - 1 do
		for x = 0, width - 1 do
			local i = z * width + x
			if buffer.readu8(cells, i) == 49 then
				local shore = false
				for dz = -1, 1 do
					for dx = -1, 1 do
						local nx, nz = x + dx, z + dz
						if nx < 0 or nz < 0 or nx >= width or nz >= height or buffer.readu8(cells, nz * width + nx) ~= 49 then
							shore = true
						end
					end
				end
				buffer.writeu8(near, i, if shore then 1 else 0)
			end
		end
	end
	cached = {
		cells = cells,
		near = near,
		width = width,
		height = height,
		cell = value:GetAttribute("Cell") :: number,
		x0 = value:GetAttribute("OriginX") :: number,
		z0 = value:GetAttribute("OriginZ") :: number,
	}
	cachedFrom = value
	return cached
end

local function isOpen(g: Grid, x: number, z: number): boolean
	return x >= 0 and z >= 0 and x < g.width and z < g.height and buffer.readu8(g.cells, z * g.width + x) == 49
end

local function toCell(g: Grid, p: Vector3): (number, number)
	return math.floor((p.X - g.x0) / g.cell + 0.5), math.floor((p.Z - g.z0) / g.cell + 0.5)
end

local function toWorld(g: Grid, x: number, z: number, y: number): Vector3
	return Vector3.new(g.x0 + x * g.cell, y, g.z0 + z * g.cell)
end

-- Whether a point is on open water.
function WaterRoute.isWater(p: Vector3): boolean
	local g = WaterRoute.grid()
	if not g then
		return false
	end
	local x, z = toCell(g, p)
	return isOpen(g, x, z)
end

-- The open-water square nearest a point (within SEARCH_RADIUS squares), if any.
local function nearestOpen(g: Grid, p: Vector3): (number?, number?)
	local cx, cz = toCell(g, p)
	if isOpen(g, cx, cz) then
		return cx, cz
	end
	local best: number? = nil
	local bx, bz = 0, 0
	for r = 1, SEARCH_RADIUS do
		for dz = -r, r do
			for dx = -r, r do
				if math.max(math.abs(dx), math.abs(dz)) == r and isOpen(g, cx + dx, cz + dz) then
					local d = dx * dx + dz * dz
					if not best or d < best then
						best, bx, bz = d, cx + dx, cz + dz
					end
				end
			end
		end
		if best then
			return bx, bz
		end
	end
	return nil, nil
end

-- Whether a straight line between two squares stays on open water: walks every square the line
-- passes through (squares are centered on whole numbers), and where it slips exactly through a
-- corner, both squares beside the corner must be open.
local function clearLine(g: Grid, ax: number, az: number, bx: number, bz: number): boolean
	local dx, dz = bx - ax, bz - az
	local stepX, stepZ = if dx > 0 then 1 elseif dx < 0 then -1 else 0, if dz > 0 then 1 elseif dz < 0 then -1 else 0
	-- how far along the line (0..1) the next square edge is, across and down, and between edges
	local deltaX = if dx ~= 0 then 1 / math.abs(dx) else math.huge
	local deltaZ = if dz ~= 0 then 1 / math.abs(dz) else math.huge
	local nextX, nextZ = deltaX / 2, deltaZ / 2
	local x, z = ax, az
	while true do
		if not isOpen(g, x, z) then
			return false
		end
		if x == bx and z == bz then
			return true
		end
		if nextX < nextZ then
			x += stepX
			nextX += deltaX
		elseif nextZ < nextX then
			z += stepZ
			nextZ += deltaZ
		else
			if not isOpen(g, x + stepX, z) or not isOpen(g, x, z + stepZ) then
				return false
			end
			x += stepX
			z += stepZ
			nextX += deltaX
			nextZ += deltaZ
		end
	end
end

-- A* from square a to square b. Returns the squares (as flat indexes) start to end, or nil.
local function search(g: Grid, ax: number, az: number, bx: number, bz: number): { number }?
	local w = g.width
	local start, goal = az * w + ax, bz * w + bx
	local cost: { [number]: number } = { [start] = 0 }
	local from: { [number]: number } = {}
	local closed: { [number]: boolean } = {}
	-- binary heap of { f, index }
	local heapF: { number } = {}
	local heapI: { number } = {}
	local function push(f: number, i: number)
		local n = #heapF + 1
		heapF[n], heapI[n] = f, i
		while n > 1 do
			local parent = n // 2
			if heapF[parent] <= heapF[n] then
				break
			end
			heapF[parent], heapF[n] = heapF[n], heapF[parent]
			heapI[parent], heapI[n] = heapI[n], heapI[parent]
			n = parent
		end
	end
	local function pop(): number
		local top = heapI[1]
		local n = #heapF
		heapF[1], heapI[1] = heapF[n], heapI[n]
		heapF[n], heapI[n] = nil :: any, nil :: any
		n -= 1
		local i = 1
		while true do
			local l, r = i * 2, i * 2 + 1
			local smallest = i
			if l <= n and heapF[l] < heapF[smallest] then
				smallest = l
			end
			if r <= n and heapF[r] < heapF[smallest] then
				smallest = r
			end
			if smallest == i then
				break
			end
			heapF[smallest], heapF[i] = heapF[i], heapF[smallest]
			heapI[smallest], heapI[i] = heapI[i], heapI[smallest]
			i = smallest
		end
		return top
	end
	local function heuristic(x: number, z: number): number
		local dx, dz = math.abs(x - bx), math.abs(z - bz)
		return (dx + dz) + (DIAGONAL - 2) * math.min(dx, dz)
	end
	push(heuristic(ax, az), start)
	while #heapF > 0 do
		local i = pop()
		if i == goal then
			local path = { i }
			while from[i] do
				i = from[i]
				table.insert(path, 1, i)
			end
			return path
		end
		if not closed[i] then
			closed[i] = true
			local x, z = i % w, i // w
			local base = cost[i]
			for dz = -1, 1 do
				for dx = -1, 1 do
					if dx ~= 0 or dz ~= 0 then
						local nx, nz = x + dx, z + dz
						-- no cutting a corner of land diagonally
						if isOpen(g, nx, nz) and (dx == 0 or dz == 0 or (isOpen(g, x + dx, z) and isOpen(g, x, z + dz))) then
							local j = nz * w + nx
							if not closed[j] then
								local step = if dx ~= 0 and dz ~= 0 then DIAGONAL else 1
								if buffer.readu8(g.near, j) == 1 then
									step *= SHORE_COST
								end
								local c = base + step
								if c < (cost[j] or math.huge) then
									cost[j] = c
									from[j] = i
									push(c + heuristic(nx, nz), j)
								end
							end
						end
					end
				end
			end
		end
	end
	return nil
end

-- The way by water from `from` to `to`: { from, the first open water, the corners, the last open
-- water, to } at `from`'s height, or nil if there's no water grid or no way through.
function WaterRoute.find(from: Vector3, to: Vector3): { Vector3 }?
	local g = WaterRoute.grid()
	if not g then
		return nil
	end
	local ax, az = nearestOpen(g, from)
	local bx, bz = nearestOpen(g, to)
	if not ax or not az or not bx or not bz then
		return nil
	end
	local squares = search(g, ax, az, bx, bz)
	if not squares then
		return nil
	end
	-- pull the string: keep only the squares the line from the last kept one can't see past
	local w = g.width
	local kept = { squares[1] }
	local anchor = squares[1]
	for k = 2, #squares do
		local nextSquare = squares[k + 1]
		if nextSquare and not clearLine(g, anchor % w, anchor // w, nextSquare % w, nextSquare // w) then
			table.insert(kept, squares[k])
			anchor = squares[k]
		end
	end
	if kept[#kept] ~= squares[#squares] then
		table.insert(kept, squares[#squares])
	end
	local y = from.Y
	local path = { from }
	for _, i in kept do
		table.insert(path, toWorld(g, i % w, i // w, y))
	end
	table.insert(path, to)
	return path
end

return WaterRoute
