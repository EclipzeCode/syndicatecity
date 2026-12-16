--!strict
-- Keeps the camera out of everything solid. Roblox's own camera only treats a wall as solid when
-- the far side of it is hidden too: it lets itself through one it could see round (a facade's
-- thin shell, a garden wall, the road from below). This runs just after it each frame and, when
-- something solid stands between the player and the camera, brings the camera in to this side of it.
--
-- What counts is anything anchored that collides and is wide enough not to be a post: lamp posts,
-- tree trunks, people and cars passing by would only make the camera jump. See-through things are
-- looked through, as in Roblox's camera.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CameraSolidController = {}

-- nothing thinner than this both ways across stops the camera
local POST = 3
-- how far short of the wall the camera stays
local GAP = 0.6
-- never closer to the focus than this
local NEAREST = 0.5
-- a hit on something that doesn't count is stepped past; at most this many a ray
local STEPS = 8

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true

local function stops(hit: BasePart): boolean
	if hit:IsA("Terrain") then
		return true
	end
	if not hit.Anchored or hit.Transparency >= 0.25 or hit.LocalTransparencyModifier >= 0.25 then
		return false
	end
	local s = hit.Size
	-- the middle one of its three sizes: small for a post, large for a wall or a slab
	local middle = s.X + s.Y + s.Z - math.max(s.X, s.Y, s.Z) - math.min(s.X, s.Y, s.Z)
	return middle >= POST
end

-- How far along `direction` (its length is how far to look) the first solid thing is.
local function solidAt(from: Vector3, direction: Vector3): number?
	local length = direction.Magnitude
	local unit = direction.Unit
	local done = 0
	local ignored: { Instance } = {}
	local character = Players.LocalPlayer.Character
	if character then
		table.insert(ignored, character)
	end
	for _ = 1, STEPS do
		params.FilterDescendantsInstances = ignored
		local result = workspace:Raycast(from + unit * done, unit * (length - done), params)
		if not result then
			return nil
		end
		local hit = result.Instance :: BasePart
		if stops(hit) then
			return (result.Position - from).Magnitude
		end
		table.insert(ignored, hit)
	end
	return nil
end

-- How far from `focus` a camera at `cf` may sit: the middle of the view and the corners of its
-- near plane all have to be clear.
function CameraSolidController.clearDistance(focus: Vector3, cf: CFrame, halfWidth: number, halfHeight: number): number
	local back = cf.Position - focus
	local wanted = back.Magnitude
	if wanted < NEAREST then
		return wanted
	end
	local nearest = wanted
	for _, o in { { 0, 0 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
		local aside = cf.RightVector * o[1] * halfWidth + cf.UpVector * o[2] * halfHeight
		local at = solidAt(focus, back + aside)
		if at then
			nearest = math.min(nearest, math.max(NEAREST, at - GAP))
		end
	end
	return nearest
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local focus, cf = camera.Focus.Position, camera.CFrame
	local wanted = (cf.Position - focus).Magnitude
	local halfHeight = math.tan(math.rad(camera.FieldOfView / 2)) * -camera.NearPlaneZ
	local halfWidth = halfHeight * camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
	local distance = CameraSolidController.clearDistance(focus, cf, halfWidth, halfHeight)
	if distance < wanted - 0.01 then
		camera.CFrame = cf - cf.Position + focus + (cf.Position - focus).Unit * distance
	end
end

function CameraSolidController.init()
	RunService:BindToRenderStep("CameraSolid", Enum.RenderPriority.Camera.Value + 1, step)
end

return CameraSolidController
