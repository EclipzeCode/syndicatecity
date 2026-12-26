--!strict
-- Life in the air round the camera, on each client: pollen and dust drifting in the sun by day,
-- turning gold in the evening light, and fireflies over the grass at night, away from the city.
-- A box of air follows the camera and gives them off; they stay where they're made, so they
-- drift past as you move, and the wind (Workspace.GlobalWind) carries them. Round Slackwater there's
-- none of that: a low mist drifts over the ground there instead. Nothing replicates.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Mood = require(game:GetService("ReplicatedStorage").Shared.Mood)

local AmbientController = {}

local SPARK = "rbxasset://textures/particles/fire_sparks_main.dds"
local UPDATE_EVERY = 0.25
-- higher than this over the ground, there's nothing near enough to see
local TOO_HIGH = 140
-- motes a second, by day and in the golden hour; fireflies a second at night
-- and puffs of mist
local MIST = 5
local MOTES_DAY, MOTES_GOLDEN, FIREFLIES = 7, 13, 9

local GRASSY: { [Enum.Material]: boolean } = {
	[Enum.Material.LeafyGrass] = true,
	[Enum.Material.Grass] = true,
	[Enum.Material.Ground] = true,
	[Enum.Material.Mud] = true,
}

local MOTE_DAY = Color3.fromRGB(255, 252, 236)
local MOTE_GOLDEN = Color3.fromRGB(255, 206, 136)
local MOTE_DAWN = Color3.fromRGB(255, 214, 220)

local function air(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	return p
end

-- How much of `from`..`to` hours (with soft `edge`s) the clock is in, 0 to 1.
local function within(clock: number, from: number, to: number, edge: number): number
	return math.clamp(math.min(clock - from, to - clock) / edge + 0.5, 0, 1)
end

function AmbientController.init()
	local box = air("AmbientAir", Vector3.new(110, 28, 110))
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "Motes"
	motes.Texture = SPARK
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Rate = 0
	motes.Lifetime = NumberRange.new(6, 10)
	motes.Speed = NumberRange.new(0.2, 0.8)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Acceleration = Vector3.new(0, 0.06, 0)
	motes.Drag = 0.6
	motes.WindAffectsDrag = true
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.16), NumberSequenceKeypoint.new(0.7, 0.13), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.3), NumberSequenceKeypoint.new(0.75, 0.45), NumberSequenceKeypoint.new(1, 1) })
	motes.LightEmission = 0.7
	motes.LightInfluence = 0.3
	motes.Rotation = NumberRange.new(0, 360)
	motes.RotSpeed = NumberRange.new(-30, 30)
	motes.Parent = box

	-- fireflies keep low, over the grass
	local low = air("FireflyAir", Vector3.new(100, 8, 100))
	local flies = Instance.new("ParticleEmitter")
	flies.Name = "Fireflies"
	flies.Texture = SPARK
	flies.Shape = Enum.ParticleEmitterShape.Box
	flies.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	flies.Rate = 0
	flies.Lifetime = NumberRange.new(4, 7)
	flies.Speed = NumberRange.new(0.5, 1.4)
	flies.SpreadAngle = Vector2.new(180, 180)
	flies.Drag = 0.8
	flies.Color = ColorSequence.new(Color3.fromRGB(214, 255, 120), Color3.fromRGB(255, 236, 120))
	flies.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.1, 0.3), NumberSequenceKeypoint.new(0.9, 0.26), NumberSequenceKeypoint.new(1, 0) })
	-- (they blink as they go)
	flies.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.05),
		NumberSequenceKeypoint.new(0.32, 0.85),
		NumberSequenceKeypoint.new(0.5, 0.05),
		NumberSequenceKeypoint.new(0.68, 0.9),
		NumberSequenceKeypoint.new(0.85, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	flies.LightEmission = 1
	flies.LightInfluence = 0
	flies.Brightness = 3
	flies.Parent = low

	local bank = air("MistAir", Vector3.new(170, 3, 170))
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "Mist"
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Shape = Enum.ParticleEmitterShape.Box
	mist.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	mist.Rate = 0
	mist.Lifetime = NumberRange.new(8, 12)
	mist.Speed = NumberRange.new(0.6, 1.8)
	mist.SpreadAngle = Vector2.new(90, 4)
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 14), NumberSequenceKeypoint.new(1, 30) })
	mist.Squash = NumberSequence.new(-0.8)
	mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.9), NumberSequenceKeypoint.new(0.7, 0.91), NumberSequenceKeypoint.new(1, 1) })
	mist.Color = ColorSequence.new(Color3.fromRGB(176, 186, 194))
	mist.LightInfluence = 1
	mist.RotSpeed = NumberRange.new(-3, 3)
	mist.Parent = bank

	local down = RaycastParams.new()
	down.FilterType = Enum.RaycastFilterType.Include
	down.FilterDescendantsInstances = { Workspace.Terrain }
	down.IgnoreWater = true

	local timer = math.huge
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer < UPDATE_EVERY then
			return
		end
		timer = 0
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		if box.Parent ~= camera then
			box.Parent, low.Parent, bank.Parent = camera, camera, camera
		end
		local at = camera.CFrame.Position
		local hit = Workspace:Raycast(at + Vector3.new(0, 20, 0), Vector3.new(0, -(TOO_HIGH + 60), 0), down)
		local groundY = if hit then hit.Position.Y else at.Y - TOO_HIGH
		local near = at.Y - groundY < TOO_HIGH
		-- the city is paved: no fireflies over it, and less drifting about
		local country = hit ~= nil and GRASSY[hit.Material] == true

		local clock = Lighting.ClockTime
		local day = within(clock, 6.4, 18.2, 1.2)
		local golden = within(clock, 16.4, 18.6, 0.8)
		local dawn = within(clock, 5.4, 7.4, 0.8)
		local night = 1 - within(clock, 5.4, 19.4, 0.8)

		box.CFrame = CFrame.new(at + camera.CFrame.LookVector * 20)
		low.CFrame = CFrame.new(Vector3.new(at.X, groundY + 4.5, at.Z) + camera.CFrame.LookVector * 18)
		local rate = (MOTES_DAY * day + (MOTES_GOLDEN - MOTES_DAY) * golden) * (if country then 1 else 0.45)
		local gloom = Mood.amounts(at).gloom
		motes.Rate = if near then rate * (1 - gloom) else 0
		motes.Color = ColorSequence.new(MOTE_DAY:Lerp(MOTE_GOLDEN, golden):Lerp(MOTE_DAWN, dawn * 0.7))
		flies.Rate = if near and country then FIREFLIES * night * (1 - gloom) else 0
		bank.CFrame = CFrame.new(Vector3.new(at.X, groundY + 3, at.Z) + camera.CFrame.LookVector * Vector3.new(50, 0, 50))
		mist.Rate = if near then MIST * gloom else 0
	end)
end

return AmbientController
