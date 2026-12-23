--!strict
-- What going fast feels like at the wheel: the view widens, the camera drops back as a boost hits and
-- catches up again, a light shake, the picture's edges soft and streaked with the road ahead left clear,
-- and the wind. Only on this screen. The phone's Settings have it Full, Light (no blur or shake) or Off;
-- Light to start with on a phone. What other people see of a boost is BoostFx.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Fov = require(script.Parent.Fov)
local VehicleController = require(script.Parent.VehicleController)

local SpeedController = {}

local STREAKS = 38
-- how much of each thing a kind of vehicle has: a van rattles, a motorcycle's all wind
local FEEL: { [string]: { shake: number, wind: number } } = {
	Van = { shake = 1.8, wind = 0.8 },
	Motorcycle = { shake = 1.2, wind = 1.5 },
	Plane = { shake = 0.4, wind = 0.6 },
	Boat = { shake = 1.3, wind = 1.1 },
}
local PLAIN = { shake = 1, wind = 1 }

-- 1 full, 2 light, 3 off; nil until it's been picked
local chosen: number? = nil
local gui: ScreenGui
local blur: BlurEffect
local wind: Sound
type Streak = { frame: Frame, angle: number, radius: number, speed: number, long: number }
local streaks: { Streak } = {}
local rng = Random.new()

local fast, boost, kick = 0, 0, 0
local boosting = false
local lastUntil = 0

function SpeedController.setMode(mode: number?)
	chosen = mode
end

function SpeedController.mode(): number
	return chosen or (if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 2 else 1)
end

-- How far each part of it is along, for tests.
function SpeedController.state(): { [string]: any }
	return { fast = fast, boost = boost, kick = kick, extra = Fov.extra, blur = if blur.Enabled then blur.Size else 0, streaks = gui.Enabled }
end

local function reset(streak: Streak, anywhere: boolean)
	streak.angle = rng:NextNumber(0, math.pi * 2)
	streak.radius = if anywhere then rng:NextNumber(0.6, 1.3) else rng:NextNumber(0.58, 0.85)
	streak.speed = rng:NextNumber(0.9, 1.8)
	streak.long = rng:NextNumber(0.14, 0.32)
end

local function drawStreaks(dt: number, strength: number)
	gui.Enabled = strength > 0.02
	if not gui.Enabled then
		return
	end
	local view = gui.AbsoluteSize
	local reach = view.Magnitude / 2
	for i, streak in streaks do
		streak.radius += streak.speed * dt * (1 + boost * 2)
		if streak.radius > 1.25 then
			reset(streak, false)
		end
		-- (an ellipse the shape of the screen, so the middle's clear all the way round)
		local way = Vector2.new(math.cos(streak.angle) * view.X, math.sin(streak.angle) * view.Y) / 2
		local at = way * streak.radius * 1.25
		local out = math.clamp((streak.radius - 0.58) / 0.35, 0, 1)
		streak.frame.Position = UDim2.new(0.5, at.X, 0.5, at.Y)
		streak.frame.Size = UDim2.fromOffset(reach * streak.long * (0.6 + boost * 0.8), if i % 3 == 0 then 5 else 3)
		streak.frame.Rotation = math.deg(math.atan2(way.Y, way.X))
		streak.frame.BackgroundTransparency = 1 - out * strength * (if i % 3 == 0 then 0.8 else 0.55)
	end
end

local function step(dt: number)
	local mode = SpeedController.mode()
	local state = VehicleController.getState()
	local camera = workspace.CurrentCamera
	local chassis = state and state.car.PrimaryPart
	local live = state ~= nil and chassis ~= nil and camera ~= nil and camera.CameraType == Enum.CameraType.Custom
	local target, want, feel = 0, 0, PLAIN
	if live and state and chassis then
		local kind = state.car:GetAttribute("VehicleType") :: string
		feel = FEEL[kind] or PLAIN
		local tuning = Config.Vehicles.Types[kind]
		local top = if tuning then tuning.MaxSpeed else 110
		target = math.clamp((chassis.AssemblyLinearVelocity.Magnitude / top - 0.4) / 0.6, 0, 1)
		local untilTime = state.car:GetAttribute("BoostUntil")
		if typeof(untilTime) == "number" and untilTime > workspace:GetServerTimeNow() then
			want = 1
			if untilTime ~= lastUntil then
				lastUntil = untilTime
				kick = 1
				Sounds.play("Swing", SoundService, 1.2, 0.42)
			end
		end
	end
	if boosting and want == 0 and live then
		-- a sigh as it lets go
		local hiss = Sounds.play("SteamHiss", SoundService, 0.5, 1.7)
		task.delay(0.35, function()
			hiss:Destroy()
		end)
	end
	boosting = want == 1
	fast += (target - fast) * math.min(1, dt * (if live then 4 else 8))
	boost += (want - boost) * math.min(1, dt * (if want == 1 then 9 else 4))
	kick *= math.exp(-dt * 2.4)
	if kick < 0.01 or not live then
		kick = 0
	end

	-- the view: ScopeController adds this on
	Fov.extra = if mode == 3 or not live then 0 else (fast * fast * 7 + boost * 6 + kick * 8) * (if mode == 2 then 0.45 else 1)

	if mode == 1 and live and camera then
		local shake = (fast * fast * 0.05 + boost * 0.16 + kick * 0.25) * feel.shake
		local t = os.clock() * 19
		camera.CFrame *= CFrame.new(0, -fast * 0.25, kick * 2.6) * CFrame.Angles(
			math.rad(math.noise(t, 0, 7) * shake * 2),
			math.rad(math.noise(0, t, 3) * shake * 2),
			math.rad(math.noise(t, t, 0) * shake * 1.2)
		)
	end
	-- (the whole picture, so only ever a touch of it: the streaks do the rest)
	local soft = if mode == 1 and live then boost * 1.5 + kick * 3.5 else 0
	blur.Enabled = soft > 0.4
	blur.Size = soft
	drawStreaks(dt, if mode == 1 and live then math.clamp(math.max(0, fast - 0.55) * 0.9 * feel.wind + boost * 0.85, 0, 1) elseif mode == 2 and live then boost * 0.4 else 0)

	local loud = if live and mode ~= 3 then (fast * fast * 0.3 + boost * 0.3) * feel.wind else 0
	wind.Volume += (loud * 0.6 - wind.Volume) * math.min(1, dt * 5)
	wind.PlaybackSpeed = 0.9 + fast * 0.35 + boost * 0.35
	if wind.Volume > 0.01 and not wind.Playing then
		wind:Play()
	elseif wind.Volume <= 0.01 and loud == 0 and wind.Playing then
		wind:Stop()
	end
end

function SpeedController.init()
	blur = Instance.new("BlurEffect")
	blur.Name = "SpeedBlur"
	blur.Enabled = false
	blur.Parent = Lighting
	wind = Sounds.make("Wind", SoundService)
	wind.Name = "SpeedWind"
	wind.Volume = 0
	gui = Instance.new("ScreenGui")
	gui.Name = "SpeedLines"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -10
	gui.Enabled = false
	gui.Parent = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	for _ = 1, STREAKS do
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = Color3.fromRGB(255, 252, 244)
		frame.Parent = gui
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.7, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = frame
		local streak: Streak = { frame = frame, angle = 0, radius = 0, speed = 1, long = 0.2 }
		reset(streak, true)
		table.insert(streaks, streak)
	end
	-- after the camera's been put in its place (CameraSolid, Scope)
	RunService:BindToRenderStep("SpeedFx", Enum.RenderPriority.Camera.Value + 3, step)
end

return SpeedController
