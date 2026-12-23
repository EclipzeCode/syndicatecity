--!strict
-- A curb round the paving that stands out in the grass: the airfields' lots and aprons, the docks'
-- yards, the rest stop, Ironhold. It follows each paved part's edge wherever there's grass on the
-- other side and leaves a gap wherever a road, a driveway or more paving joins it.
--
-- Paving gets one if it's called one of NAMES, or has a Curb attribute (false keeps one off).
-- Curbs don't collide: a car rolls over them rather than catching on a corner.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)

local Curbs = {}

local NAMES = { Lot = true, RestStopLot = true, MotelLot = true, GasLot = true, Apron = true, Layby = true }
local WIDTH = 1.4
local RISE = 0.45
local DEPTH = 0.9
local STEP = 2
-- shorter than this isn't worth one
local SHORTEST = 5

-- Whether what's just outside the edge at `at` is grass (or a thing standing on it).
local function isGrass(at: Vector3, params: RaycastParams): boolean
	local hit = workspace:Raycast(at + Vector3.new(0, 1.4, 0), Vector3.new(0, -6, 0), params)
	if not hit then
		return false -- (over water: a quay's edge)
	end
	local on = hit.Instance
	if on == workspace.Terrain then
		return hit.Material ~= Enum.Material.Water
	end
	if on:FindFirstAncestor("Roads") or on:FindFirstAncestor("Driveways") then
		return false
	end
	return math.min(on.Size.X, on.Size.Z) < 4
end

local function round(folder: Instance, lot: BasePart, params: RaycastParams): number
	local count = 0
	local size = lot.Size
	local top = lot.CFrame * CFrame.new(0, size.Y / 2, 0)
	for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local alongX = side[1] == 0
		local length = if alongX then size.X else size.Z
		local out = if alongX then size.Z / 2 else size.X / 2
		local function spot(t: number, reach: number): CFrame
			return top * (if alongX then CFrame.new(t, 0, side[2] * (out + reach)) else CFrame.new(side[1] * (out + reach), 0, t))
		end
		local steps = math.max(1, math.round(length / STEP))
		local from: number? = nil
		for i = 0, steps do
			local a = -length / 2 + i / steps * length
			-- (a sliver of grass before a road's own curb doesn't need another)
			local mid = a + length / steps / 2
			local grass = i < steps and isGrass(spot(mid, 1).Position, params) and isGrass(spot(mid, 6).Position, params)
			if grass and not from then
				from = a
			elseif not grass and from then
				local x0, x1 = from, a
				from = nil
				if x1 - x0 < SHORTEST then
					continue
				end
				-- (the ones along X take the corners)
				if alongX then
					x0 -= if x0 <= -length / 2 + 0.01 then WIDTH else 0
					x1 += if x1 >= length / 2 - 0.01 then WIDTH else 0
				end
				local curb = Instance.new("Part")
				curb.Name = "LotCurb"
				curb.Anchored = true
				curb.CanCollide, curb.CanTouch, curb.CanQuery, curb.CastShadow = false, false, false, false
				curb.Material = Enum.Material.SmoothPlastic
				curb.Color = Palette.Curb
				curb.Size = if alongX then Vector3.new(x1 - x0, RISE + DEPTH, WIDTH) else Vector3.new(WIDTH, RISE + DEPTH, x1 - x0)
				curb.CFrame = spot((x0 + x1) / 2, WIDTH / 2) * CFrame.new(0, (RISE - DEPTH) / 2, 0)
				curb.Parent = folder
				count += 1
			end
		end
	end
	return count
end

-- Builds them all into map.Curbs (replacing what's there). Returns how many pieces.
function Curbs.build(map: Instance): number
	local old = map:FindFirstChild("Curbs")
	if old then
		old:Destroy()
	end
	local params = RaycastParams.new()
	params.IgnoreWater = false
	local folder = Instance.new("Folder")
	folder.Name = "Curbs"
	local count = 0
	for i, d in map:GetDescendants() do
		if not d:IsA("Part") or d.Transparency > 0.5 then
			continue
		end
		local wants = d:GetAttribute("Curb")
		if wants == nil then
			wants = NAMES[d.Name] and d:GetAttribute("Surface") ~= "dirt" and d.Size.X >= 14 and d.Size.Z >= 14
		end
		if wants then
			count += round(folder, d, params)
			if i % 20 == 0 then
				task.wait()
			end
		end
	end
	folder.Parent = map
	return count
end

return Curbs
