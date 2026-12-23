--!strict
-- The police helicopter as each player sees it (server: HelicopterService flies it): its rotors turn,
-- it can be heard, and after dark its light follows whoever it's after.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Sounds = require(ReplicatedStorage.Shared.Sounds)

local HelicopterController = {}

type Shown = {
	rotor: Weld?,
	tail: Weld?,
	rotorAt: CFrame,
	tailAt: CFrame,
	aim: Vector3?,
	lamp: Attachment,
	spot: Part,
	beam: Beam,
	sound: Sound,
}

local shown: { [Model]: Shown } = {}
local LIGHT = Color3.fromRGB(232, 242, 255)

local function weldOf(model: Model, name: string): Weld?
	local p = model:FindFirstChild(name)
	local weld = p and p:FindFirstChild("Hold")
	return if weld and weld:IsA("Weld") then weld else nil
end

local function add(instance: Instance)
	local model = instance :: Model
	local root = model:WaitForChild("Root", 10)
	if not root or shown[model] then
		return
	end
	model:WaitForChild("Rotor", 5)
	model:WaitForChild("TailRotor", 5)
	local lamp = Instance.new("Attachment")
	lamp.Position = Vector3.new(0, -2.9, -3.4)
	lamp.Parent = root
	-- the pool of light on the ground, from a lamp held over it: one on the helicopter wouldn't reach
	local spot = Instance.new("Part")
	spot.Name = "SearchLight"
	spot.Anchored = true
	spot.CanCollide, spot.CanTouch, spot.CanQuery, spot.CastShadow = false, false, false, false
	spot.Transparency = 1
	spot.Size = Vector3.one
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 62
	light.Range = 46
	light.Brightness = 7
	light.Color = LIGHT
	light.Shadows = false
	light.Parent = spot
	local foot = Instance.new("Attachment")
	foot.Position = Vector3.new(0, -30, 0)
	foot.Parent = spot
	spot.Parent = workspace.CurrentCamera
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = lamp, foot
	beam.Width0, beam.Width1 = 0.8, 30
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Color = ColorSequence.new(LIGHT)
	beam.LightEmission = 0.8
	beam.LightInfluence = 0
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.62), NumberSequenceKeypoint.new(1, 0.95) })
	beam.Parent = spot
	local rotor, tail = weldOf(model, "Rotor"), weldOf(model, "TailRotor")
	local sound = Sounds.make("Helicopter", root)
	sound:Play()
	shown[model] = {
		rotor = rotor,
		tail = tail,
		rotorAt = if rotor then rotor.C0 else CFrame.new(),
		tailAt = if tail then tail.C0 else CFrame.new(),
		aim = nil,
		lamp = lamp,
		spot = spot,
		beam = beam,
		sound = sound,
	}
end

local function remove(model: Instance)
	local s = shown[model :: Model]
	shown[model :: Model] = nil
	if s then
		s.spot:Destroy()
	end
end

function HelicopterController.init()
	CollectionService:GetInstanceAddedSignal("PoliceHelicopter"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("PoliceHelicopter"):Connect(remove)
	for _, model in CollectionService:GetTagged("PoliceHelicopter") do
		task.spawn(add, model)
	end
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local clock = Lighting.ClockTime
		local night = clock >= 18.3 or clock < 6.2
		for model, s in shown do
			if s.rotor then
				s.rotor.C0 = s.rotorAt * CFrame.Angles(0, now * 26 % (math.pi * 2), 0)
			end
			if s.tail then
				s.tail.C0 = s.tailAt * CFrame.Angles(now * 34 % (math.pi * 2), 0, 0)
			end
			local aim = model:GetAttribute("Aim")
			local lit = night and typeof(aim) == "Vector3"
			s.beam.Enabled = lit
			local light = s.spot:FindFirstChildOfClass("SpotLight")
			if light then
				light.Enabled = lit
			end
			if typeof(aim) == "Vector3" then
				local at: Vector3 = if s.aim then s.aim:Lerp(aim, 1 - math.exp(-6 * dt)) else aim
				s.aim = at
				s.spot.CFrame = CFrame.new(at + Vector3.new(0, 28, 0))
			end
		end
	end)
end

return HelicopterController
