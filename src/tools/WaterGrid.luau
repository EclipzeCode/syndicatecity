--!strict
-- v0.6 the water grid for boat routes, split out of Tools.MapBuilder (Studio caps a script's
-- source at 200,000 characters). MapBuilder.buildWaterGrid calls build() with the map's
-- dimensions after the waterways are built.

local WaterGrid = {}

export type World = {
	-- the grass rectangle (x0..coastX, z0..z1) and how far past it the sea is sampled
	x0: number,
	z0: number,
	z1: number,
	coastX: number,
	reach: number,
	-- where the river runs through the grass
	riverX0: number,
	riverX1: number,
	waterTop: number,
}

-- The squares of the grid, in studs: small enough that the river is several squares wide
local WATER_CELL = 24
-- a square is open water when the sea bed is at least this far under the surface
local WATER_MIN_DEPTH = 3

-- Samples the sea, the river and the harbor into Workspace.Map.WaterGrid, the StringValue
-- WaterRoute reads (shared/WaterRoute.luau): "1" for open water, "0" for land, shallows, docks,
-- piers and bridge piers. Run after buildWaterways, since the docks block water too.
function WaterGrid.build(world: World): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local terrain = workspace.Terrain
	local reach = world.reach
	local x0, x1 = world.x0 - reach, world.coastX + reach
	local z0, z1 = world.z0 - reach, world.z1 + reach
	local WATER_TOP = world.waterTop
	local width = math.floor((x1 - x0) / WATER_CELL) + 1
	local height = math.floor((z1 - z0) / WATER_CELL) + 1

	local surfaceRay = RaycastParams.new()
	surfaceRay.FilterType = Enum.RaycastFilterType.Include
	surfaceRay.FilterDescendantsInstances = { terrain }
	surfaceRay.IgnoreWater = false
	local bedRay = RaycastParams.new()
	bedRay.FilterType = Enum.RaycastFilterType.Include
	bedRay.FilterDescendantsInstances = { terrain }
	bedRay.IgnoreWater = true
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { terrain }
	overlap.RespectCanCollide = true
	local box = Vector3.new(WATER_CELL * 0.8, 3, WATER_CELL * 0.8)

	local rows = table.create(height)
	local open = 0
	for zi = 0, height - 1 do
		local z = z0 + zi * WATER_CELL
		local row = table.create(width)
		for xi = 0, width - 1 do
			local x = x0 + xi * WATER_CELL
			local water = false
			-- the grass rectangle is land, except where the river runs through it
			local inside = x > world.x0 and x < world.coastX and z > world.z0 and z < world.z1
			if not inside or (x > world.riverX0 and x < world.riverX1) then
				local top = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -120, 0), surfaceRay)
				if top and top.Material == Enum.Material.Water and math.abs(top.Position.Y - WATER_TOP) < 3 then
					local bed = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -120, 0), bedRay)
					if not bed or bed.Position.Y <= WATER_TOP - WATER_MIN_DEPTH then
						water = #workspace:GetPartBoundsInBox(CFrame.new(x, WATER_TOP + 1.5, z), box, overlap) == 0
					end
				end
			end
			row[xi + 1] = if water then "1" else "0"
			if water then
				open += 1
			end
		end
		rows[zi + 1] = table.concat(row)
		if zi % 8 == 0 then
			task.wait()
		end
	end

	local old = map:FindFirstChild("WaterGrid")
	if old then
		old:Destroy()
	end
	local value = Instance.new("StringValue")
	value.Name = "WaterGrid"
	value.Value = table.concat(rows)
	value:SetAttribute("Width", width)
	value:SetAttribute("Height", height)
	value:SetAttribute("Cell", WATER_CELL)
	value:SetAttribute("OriginX", x0)
	value:SetAttribute("OriginZ", z0)
	value.Parent = map
	return `Water grid built: {width}x{height} squares of {WATER_CELL}, {open} open`
end

return WaterGrid
