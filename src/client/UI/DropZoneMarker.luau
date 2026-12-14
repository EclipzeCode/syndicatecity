--!strict
-- The drop zone of the local player's plane drop (v0.4): an orange ring on the ground and a tall
-- beam to aim for. Drawn on this client only, and only while the player is sitting in a plane,
-- so nobody else sees it and it doesn't clutter the fields on foot or in a car.
-- PhoneController sets the zone when the cargo's loaded and clears it when the job ends.

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local DropZoneMarker = {}

local RING_COLOR = Color3.fromRGB(255, 140, 60)
local BEAM_COLOR = Color3.fromRGB(255, 160, 80)
local BEAM_HEIGHT = 400

local target: Vector3? = nil
local model: Model? = nil
local seatConnection: RBXScriptConnection? = nil

local function marker(name: string, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

local function inPlane(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local vehicle = seat and seat.Parent
	return vehicle ~= nil and vehicle:GetAttribute("VehicleType") == "Plane"
end

local function refresh()
	local show = target ~= nil and inPlane()
	if not show then
		if model then
			model:Destroy()
			model = nil
		end
		return
	end
	local at = target :: Vector3
	if model and model:GetAttribute("At") == at then
		return
	end
	if model then
		model:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "DropZoneMarker"
	m:SetAttribute("At", at)
	marker("DropRing", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 40, 40),
		CFrame = CFrame.new(at + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = RING_COLOR,
	}).Parent = m
	marker("DropBeam", {
		Size = Vector3.new(3, BEAM_HEIGHT, 3),
		Position = at + Vector3.new(0, BEAM_HEIGHT / 2, 0),
		Color = BEAM_COLOR,
		Transparency = 0.55,
	}).Parent = m
	m.Parent = workspace.CurrentCamera
	model = m
end

local function watch(character: Model)
	if seatConnection then
		seatConnection:Disconnect()
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	seatConnection = humanoid:GetPropertyChangedSignal("SeatPart"):Connect(refresh)
	refresh()
end

-- Shows the drop zone at `position` (on the ground) while flying; nil takes it away.
function DropZoneMarker.set(position: Vector3?)
	target = position
	refresh()
end

-- The drop zone the player is flying to, if they have one (v0.6: the flight display).
function DropZoneMarker.target(): Vector3?
	return target
end

-- Whether the marker is in the world right now (tests).
function DropZoneMarker.shown(): boolean
	return model ~= nil and model.Parent ~= nil
end

function DropZoneMarker.init()
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end

return DropZoneMarker
