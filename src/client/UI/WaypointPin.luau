--!strict
-- v0.6 a pin in the world over wherever the GPS is going (a job's pickup or dropoff, a place or a
-- waypoint picked on the map): a colored marker and the distance, drawn over everything so it
-- shows through buildings, with a thin beam down to the spot. It hides once you're close, and
-- the phone's Settings can switch it off. It also tells the GPS when you've got to a place you
-- picked, phone open or not.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local F = Theme.Fonts

local WaypointPin = {}

-- hidden this close (studs, flat): you're there
local HIDE_WITHIN = 35
-- how high over the spot the marker floats
local LIFT = 14

local enabled = true
local anchor: Part
local billboard: BillboardGui
local marker: Frame
local point: Frame
local distanceLabel: TextLabel
local beam: Part

function WaypointPin.setEnabled(on: boolean)
	enabled = on
end

function WaypointPin.shown(): boolean
	return billboard ~= nil and billboard.Enabled
end

function WaypointPin.init()
	anchor = Instance.new("Part")
	anchor.Name = "WaypointPin"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	beam = Instance.new("Part")
	beam.Name = "WaypointBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Transparency = 0.6
	beam.Shape = Enum.PartType.Cylinder
	billboard = Theme.new("BillboardGui", {
		Name = "Pin",
		Enabled = false,
		AlwaysOnTop = true,
		LightInfluence = 0,
		Size = UDim2.fromOffset(120, 70),
		SizeOffset = Vector2.new(0, 0.5),
		Adornee = anchor,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- a round marker with a point under it, like a map pin
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(30, 40),
		Parent = billboard,
	})
	point = Theme.new("Frame", {
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(15, 25),
		Size = UDim2.fromOffset(16, 16),
		Rotation = 45,
		Parent = holder,
	}, { Theme.corner(3), Theme.ink(2) })
	marker = Theme.new("Frame", {
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(30, 30),
		Parent = holder,
	}, { Theme.corner(15), Theme.ink(2.5) })
	Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(11, 11),
		Parent = marker,
	}, { Theme.corner(6) })
	distanceLabel = Theme.label({
		Font = F.Bold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = billboard,
	})

	local tick = 0
	RunService.Heartbeat:Connect(function(dt)
		tick += dt
		if tick < 0.1 then
			return
		end
		tick = 0
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			GpsApp.checkArrival(root.Position)
		end
		local target, _, color = GpsApp.destination()
		local away = if root and target then Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z).Magnitude else 0
		local show = enabled and root ~= nil and target ~= nil and away > HIDE_WITHIN
		billboard.Enabled = show
		if not show or not target then
			anchor.Parent = nil
			beam.Parent = nil
			return
		end
		anchor.Position = target + Vector3.new(0, LIFT, 0)
		anchor.Parent = workspace.CurrentCamera
		marker.BackgroundColor3 = color
		point.BackgroundColor3 = color
		distanceLabel.Text = Theme.distance(away)
		-- a thin beam from the ground up to the marker
		beam.Color = color
		beam.Size = Vector3.new(LIFT + 2, 0.6, 0.6)
		beam.CFrame = CFrame.new(target + Vector3.new(0, LIFT / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		beam.Parent = workspace.CurrentCamera
	end)
end

return WaypointPin
