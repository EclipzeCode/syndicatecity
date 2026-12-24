--!strict
-- The weather where this player is (server: WeatherService; the rules: Shared/Weather). It comes in and
-- goes out over a few seconds: the light (LightingController asks for `amounts`), the clouds
-- (SkyController), rain or dust in the air round the camera, its sound, and slick roads for the car
-- this player's driving. Under a roof it stays outside.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)
local Weather = require(ReplicatedStorage.Shared.Weather)

local CFG = Config.Weather
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local ROOF = 60

local WeatherController = {}

-- how much of each there is here, 0 to 1
WeatherController.amounts = { rain = 0, fog = 0, dust = 0 } :: { [string]: number }

-- Weather held for a while, whatever it's really doing (as LightingController.hold).
local held: { [string]: string? } = {}
function WeatherController.hold(by: string, kind: string?)
	held[by] = kind
end

local function air(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Transparency = 1
	p.Size = size
	return p
end

local function emitter(parent: BasePart, name: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = SMOKE
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.Parent = parent
	return e
end

function WeatherController.init()
	local amounts = WeatherController.amounts
	local above = air("RainAir", Vector3.new(80, 2, 80))
	local rain = emitter(above, "Rain")
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	rain.Speed = NumberRange.new(105, 125)
	rain.Lifetime = NumberRange.new(0.5, 0.62)
	rain.SpreadAngle = Vector2.new(2, 2)
	rain.Size = NumberSequence.new(0.5)
	rain.Squash = NumberSequence.new(3)
	rain.Color = ColorSequence.new(Color3.fromRGB(206, 224, 246))
	rain.Transparency = NumberSequence.new(0.15)
	rain.LightEmission = 0.4
	rain.LightInfluence = 0.7
	-- little splashes on the ground
	local floor = air("SplashAir", Vector3.new(70, 0.2, 70))
	local splash = emitter(floor, "Splash")
	splash.EmissionDirection = Enum.NormalId.Top
	splash.Speed = NumberRange.new(2, 5)
	splash.SpreadAngle = Vector2.new(40, 40)
	splash.Lifetime = NumberRange.new(0.14, 0.26)
	splash.Acceleration = Vector3.new(0, -20, 0)
	splash.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.42) })
	splash.Color = rain.Color
	splash.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	splash.LightInfluence = 0.8
	-- sand going by on the wind, low over the ground
	local sand = air("DustAir", Vector3.new(110, 26, 110))
	local dust = emitter(sand, "Dust")
	dust.EmissionDirection = Enum.NormalId.Right
	dust.Speed = NumberRange.new(34, 58)
	dust.SpreadAngle = Vector2.new(6, 10)
	dust.Lifetime = NumberRange.new(1.4, 2.2)
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 5), NumberSequenceKeypoint.new(0.5, 12), NumberSequenceKeypoint.new(1, 16) })
	dust.Color = ColorSequence.new(Color3.fromRGB(226, 178, 122), Color3.fromRGB(206, 152, 98))
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.8), NumberSequenceKeypoint.new(1, 1) })
	dust.Rotation = NumberRange.new(0, 360)
	dust.RotSpeed = NumberRange.new(-20, 20)
	dust.LightInfluence = 1

	local rainSound = Sounds.make("Rain", SoundService)
	local windSound = Sounds.make("Wind", SoundService)
	local loud, windy = rainSound.Volume, windSound.Volume
	rainSound.Volume, windSound.Volume = 0, 0

	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.IgnoreWater = false
	local covered = 0
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local here = Weather.at(held.scene or held.set or workspace:GetAttribute("Weather"), eye)
		for kind, amount in amounts do
			local goal = if kind == here then 1 else 0
			amounts[kind] = if amount < goal then math.min(goal, amount + dt / CFG.BlendSeconds) else math.max(goal, amount - dt / CFG.BlendSeconds)
		end
		local wet, dusty = amounts.rain, amounts.dust
		above.CFrame = CFrame.new(eye + camera.CFrame.LookVector * 26 + Vector3.new(0, 34, 0))
		sand.CFrame = CFrame.new(eye + camera.CFrame.LookVector * 30 + Vector3.new(-20, 4, 0))
		since += dt
		if since < 0.2 then
			return
		end
		since = 0
		for _, p in { above, floor, sand } do
			if p.Parent ~= camera then
				p.Parent = camera
			end
		end
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		local car = seat and seat:FindFirstAncestorOfClass("Model")
		if wet > 0 or dusty > 0 then
			params.FilterDescendantsInstances = { character or camera, car or camera }
			local roof = workspace:Raycast(eye, Vector3.new(0, ROOF, 0), params) ~= nil
			covered = if roof then 1 else 0
			local down = workspace:Raycast(eye, Vector3.new(0, -60, 0), params)
			if down then
				floor.CFrame = CFrame.new(eye.X, down.Position.Y + 0.15, eye.Z) + camera.CFrame.LookVector * Vector3.new(24, 0, 24)
			end
			splash.Rate = if down and not roof then wet * 110 else 0
		else
			splash.Rate = 0
		end
		rain.Rate = wet * 900 * (1 - covered)
		dust.Rate = dusty * 46 * (1 - covered)
		for sound, volume in { [rainSound] = loud * wet * (1 - covered * 0.65), [windSound] = windy * math.max(dusty, wet * 0.15) * (1 - covered * 0.6) } do
			sound.Volume += (volume - sound.Volume) * 0.35
			if volume > 0 and not sound.IsPlaying then
				sound:Play()
			elseif volume <= 0 and sound.IsPlaying and sound.Volume < 0.01 then
				sound:Stop()
			end
		end
		-- the road under this player's car
		local grip, brake = Weather.road(here)
		local much = if here == "clear" then 0 else amounts[here]
		VehiclePhysics.setRoad(1 + (grip - 1) * much, 1 + (brake - 1) * much)
	end)
end

return WeatherController
