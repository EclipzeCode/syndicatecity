--!strict
-- The harbor light's beam, sweeping the bay all night: once round every nine seconds. The server says
-- where the lamps are (parts tagged HarborLamp: the tower's own, and the one in a memory); how
-- Saltline's tale ended says whether the tower's is lit, for each player.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local ROUND = 9
local FAR = 520
local WARM = Color3.fromRGB(255, 226, 168)

local HarborController = {}

type Lamp = { lamp: BasePart, head: Part, beam: Beam, glow: SpotLight }
local lamps: { [Instance]: Lamp } = {}
-- a scene has the say while it's playing
local forced: boolean? = nil
local flowers: Model? = nil

function HarborController.force(on: boolean?)
	forced = on
end

local function add(lamp: Instance)
	if lamps[lamp] or not lamp:IsA("BasePart") then
		return
	end
	local head = Instance.new("Part")
	head.Name = "HarborBeam"
	head.Size = Vector3.one * 0.2
	head.Transparency = 1
	head.Anchored, head.CanCollide, head.CanQuery, head.CanTouch, head.CastShadow = true, false, false, false, false
	head.CFrame = CFrame.new(lamp.Position)
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	to.Position = Vector3.new(0, -14, -FAR)
	from.Parent, to.Parent = head, head
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = from, to
	beam.Width0, beam.Width1 = 3, 74
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightEmission, beam.LightInfluence = 1, 0
	beam.Color = ColorSequence.new(WARM)
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.35, 0.8), NumberSequenceKeypoint.new(1, 1) })
	beam.Enabled = false
	beam.Parent = head
	local glow = Instance.new("SpotLight")
	glow.Face = Enum.NormalId.Front
	glow.Angle, glow.Range, glow.Brightness = 40, 60, 5
	glow.Color = WARM
	glow.Enabled = false
	glow.Parent = head
	head.Parent = workspace
	lamps[lamp] = { lamp = lamp, head = head, beam = beam, glow = glow }
end

local function remove(lamp: Instance)
	local mine = lamps[lamp]
	if mine then
		mine.head:Destroy()
		lamps[lamp] = nil
	end
end

local function lit(lamp: BasePart): boolean
	if forced ~= nil then
		return forced
	elseif lamp:GetAttribute("Memory") then
		return lamp:GetAttribute("Lit") == true
	end
	local clock = Lighting.ClockTime
	return (clock > 18.2 or clock < 6) and not player:GetAttribute("TaleDark") and player:GetAttribute("Ending_saltline") ~= "dark"
end

-- Somebody leaves flowers at the door, if it was left dark.
local function lay()
	local on = player:GetAttribute("Ending_saltline") == "dark"
	if not on then
		if flowers then
			flowers:Destroy()
			flowers = nil
		end
		return
	elseif flowers then
		return
	end
	local props = ReplicatedStorage:WaitForChild("TaleProps", 30)
	local source = props and props:FindFirstChild("Flowers")
	for _, lamp in CollectionService:GetTagged("HarborLamp") do
		local at = lamp:GetAttribute("Flowers")
		if source and source:IsA("Model") and typeof(at) == "CFrame" and not flowers then
			local copy = source:Clone()
			if copy.PrimaryPart then
				copy.PrimaryPart.Anchored = true
			end
			copy:PivotTo(at)
			copy.Parent = workspace
			flowers = copy
		end
	end
end

function HarborController.init()
	for _, lamp in CollectionService:GetTagged("HarborLamp") do
		add(lamp)
	end
	CollectionService:GetInstanceAddedSignal("HarborLamp"):Connect(function(lamp)
		add(lamp)
		lay()
	end)
	CollectionService:GetInstanceRemovedSignal("HarborLamp"):Connect(remove)
	player:GetAttributeChangedSignal("Ending_saltline"):Connect(lay)
	task.spawn(lay)
	RunService.PreRender:Connect(function()
		local turn = CFrame.Angles(0, -workspace:GetServerTimeNow() % ROUND / ROUND * math.pi * 2, 0)
		for _, one in lamps do
			local on = lit(one.lamp)
			if one.beam.Enabled ~= on then
				one.beam.Enabled, one.glow.Enabled = on, on
			end
			if on then
				one.head.CFrame = CFrame.new(one.lamp.Position) * turn
			end
		end
	end)
end

return HarborController
