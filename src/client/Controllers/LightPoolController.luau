--!strict
-- Pools of light on the ground under the street lamps, on each client. Roblox only draws a real
-- light's glow on the ground near the camera (how near depends on the player's graphics quality,
-- and nothing can change it), so far off a lit street goes dark under its glowing bulbs. Each
-- lamp gets a soft, unlit circle painted on the ground below it instead: faint up close, where
-- the real light does the work, and stronger with distance, where the real light has faded.
-- They follow the lamp's light, so they come on at dusk with the street lights (WorldService).
-- Lamps tagged "StreetLight" that have a roof over them (canopies, rooms) get none.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LightPoolController = {}

local POOL_IMAGE = "rbxassetid://131090869933375"
local UPDATE_EVERY = 0.2
-- up close the real light shows, so the painted pool only warms it a little; it takes over with
-- distance, between these two
local NEAR, FAR = 70, 240
local NEAR_SEE_THROUGH, FAR_SEE_THROUGH = 0.86, 0.5
-- how far down to look for the ground, and up for a roof
local DROP, ROOF = 40, 80

type Pool = { lamp: BasePart, light: Light, part: Part, gui: SurfaceGui, image: ImageLabel }

local pools: { [BasePart]: Pool } = {}
local folder: Folder

local function ignoreList(lamp: BasePart): { Instance }
	local list: { Instance } = { folder, lamp }
	local character = game:GetService("Players").LocalPlayer.Character
	if character then
		table.insert(list, character)
	end
	return list
end

-- The first thing big enough to be a roof or the ground along `ray` from `from`: passes through
-- thin things (the lamp's own post, an arm, a sign), adding them to `params`' list.
local function solid(from: Vector3, ray: Vector3, params: RaycastParams): RaycastResult?
	for _ = 1, 6 do
		local hit = Workspace:Raycast(from, ray, params)
		if not hit then
			return nil
		end
		local thing = hit.Instance
		if thing:IsA("Terrain") or not thing:IsA("BasePart") then
			return hit
		end
		local size = thing.Size
		if math.max(size.X, size.Z) >= 6 and math.min(size.X, size.Z) >= 2 then
			return hit
		end
		params:AddToFilter(thing)
	end
	return nil
end

local function add(lamp: Instance)
	if pools[lamp :: BasePart] or not lamp:IsA("BasePart") then
		return
	end
	local light = lamp:FindFirstChildWhichIsA("Light")
	if not light then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoreList(lamp)
	params.IgnoreWater = false
	-- (only solid things count: a roof, the ground; not leaves or signs)
	params.RespectCanCollide = true
	local from = lamp.Position
	-- (from a little above the lamp, past the arm it hangs from)
	if solid(from + Vector3.new(0, 2.5, 0), Vector3.new(0, ROOF, 0), params) then
		return
	end
	local hit = solid(from, Vector3.new(0, -DROP, 0), params)
	if not hit then
		return
	end

	local height = from.Y - hit.Position.Y
	local radius = math.clamp(light.Range * (if light:IsA("SpotLight") then 0.62 else 0.5), 6, 30)
	-- a high lamp spreads its light wider
	radius = math.min(radius, 8 + height * 1.3)

	local part = Instance.new("Part")
	part.Name = "LightPool"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(radius * 2, 0.05, radius * 2)
	local up = hit.Normal
	local across = if math.abs(up.Y) > 0.99 then Vector3.xAxis else up:Cross(Vector3.yAxis).Unit
	part.CFrame = CFrame.fromMatrix(hit.Position + up * 0.12, across, up)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(64, 64)
	gui.MaxDistance = 0
	gui.ResetOnSpawn = false
	gui.Adornee = part
	-- (off by day: an unlit one costs as much to draw as any other)
	gui.Enabled = false
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = POOL_IMAGE
	image.ImageColor3 = light.Color
	image.ImageTransparency = 1
	image.Parent = gui
	gui.Parent = part
	part.Parent = folder

	pools[lamp] = { lamp = lamp, light = light, part = part, gui = gui, image = image }
end

local function remove(lamp: Instance)
	local pool = pools[lamp :: BasePart]
	if pool then
		pool.part:Destroy()
		pools[lamp :: BasePart] = nil
	end
end

local function update()
	local eye = (Workspace.CurrentCamera :: Camera).CFrame.Position
	for lamp, pool in pools do
		if not lamp.Parent or not pool.light.Parent then
			remove(lamp)
			continue
		end
		local see = 1
		if pool.light.Enabled then
			local t = math.clamp(((pool.part.Position - eye).Magnitude - NEAR) / (FAR - NEAR), 0, 1)
			see = NEAR_SEE_THROUGH + (FAR_SEE_THROUGH - NEAR_SEE_THROUGH) * t
		end
		if pool.gui.Enabled ~= pool.light.Enabled then
			pool.gui.Enabled = pool.light.Enabled
		end
		if math.abs(pool.image.ImageTransparency - see) > 0.01 then
			pool.image.ImageTransparency = see
		end
	end
end

function LightPoolController.init()
	folder = Instance.new("Folder")
	folder.Name = "LightPools"
	folder.Parent = Workspace

	-- (lamps stream in and out; give each a moment to have its light before looking)
	CollectionService:GetInstanceAddedSignal("StreetLight"):Connect(function(lamp)
		task.delay(0.5, add, lamp)
	end)
	CollectionService:GetInstanceRemovedSignal("StreetLight"):Connect(remove)
	task.spawn(function()
		for i, lamp in CollectionService:GetTagged("StreetLight") do
			add(lamp)
			if i % 100 == 0 then
				task.wait()
			end
		end
	end)

	local timer = 0
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer >= UPDATE_EVERY then
			timer = 0
			update()
		end
	end)
end

return LightPoolController
