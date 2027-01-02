--!strict
-- The tales: the places they happen in, put up when the server starts, and the props and clothes their
-- scenes are played with, where clients can copy them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Aftermath = require(script.Parent.Parent.Story.Aftermath)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local Pieces = require(script.Parent.Parent.Tales.Pieces)
local TalePlaces = require(script.Parent.Parent.Tales.TalePlaces)
local TalesParts = require(script.Parent.Parent.Tales.TalesParts)
local CastParts = require(script.Parent.Parent.Tales.CastParts)

local TaleService = {}

local ready = false

function TaleService.ready(): boolean
	return ready
end

TaleService.spot = TalePlaces.spot
-- What a place is called, by its id.
function TaleService.nameOf(id: string): string?
	local place = TalePlaces.List[id]
	return place and place.name
end
TaleService.piece = TalePlaces.piece

function TaleService.init()
	local props = Instance.new("Folder")
	props.Name = "TaleProps"
	for _, list in { TalesParts, CastParts } :: { any } do
		for name in list do
			Pieces.prop(name, props)
		end
	end
	-- (Danny's fringe was drawn down over his eyes: most of it goes up under the cap)
	local fringe = props:FindFirstChild("DannyCap") and (props:FindFirstChild("DannyCap") :: Instance):FindFirstChild("Hair")
	if fringe and fringe:IsA("BasePart") then
		fringe.CFrame += Vector3.new(0, 0.13, 0)
	end
	-- (a boat, to scrape the paint off)
	Pieces.prop("Marigold", props)
	-- (and Rosa's desk, for a hideout)
	Pieces.prop("LedgerDesk", props)
	-- (one of the bees' hives, for another)
	local hive = Instance.new("Model")
	hive.Name = "Hive"
	local yellow, cream, dark = Color3.fromRGB(246, 204, 96), Color3.fromRGB(244, 232, 210), Color3.fromRGB(110, 76, 54)
	hive.PrimaryPart = PropKit.hidden(hive, "Handle", Vector3.one * 0.2, CFrame.new())
	for _, x in { -1.1, 1.1 } do
		PropKit.part(hive, "Leg", Vector3.new(0.4, 1.1, 2.6), CFrame.new(x, 0.55, 0), dark)
	end
	PropKit.part(hive, "Tray", Vector3.new(3, 0.24, 3.6), CFrame.new(0, 1.22, -0.3), cream)
	for i, color in { yellow, cream } do
		PropKit.part(hive, "Box", Vector3.new(2.9, 1.44, 2.9), CFrame.new(0, 0.62 + i * 1.44, 0), color)
		PropKit.part(hive, "Grip", Vector3.new(0.8, 0.22, 0.1), CFrame.new(0, 0.8 + i * 1.44, -1.5), dark)
	end
	PropKit.part(hive, "Lid", Vector3.new(3.3, 0.4, 3.3), CFrame.new(0, 4.42, 0), Color3.fromRGB(150, 156, 168))
	hive.Parent = props
	-- (Sabine's mother's kettle)
	local kettle = Instance.new("Model")
	kettle.Name = "TeaKettle"
	kettle.PrimaryPart = PropKit.hidden(kettle, "Handle", Vector3.one * 0.2, CFrame.new())
	local copper, dull = Color3.fromRGB(206, 116, 72), Color3.fromRGB(150, 82, 56)
	PropKit.rod(kettle, "Foot", 0.12, 1.02, CFrame.new(), dull)
	PropKit.part(kettle, "Body", Vector3.new(1.26, 1.26, 1.26), CFrame.new(0, 0.66, 0), copper, Enum.PartType.Ball)
	PropKit.rod(kettle, "Lid", 0.1, 0.66, CFrame.new(0, 1.2, 0), dull)
	PropKit.part(kettle, "Knob", Vector3.one * 0.22, CFrame.new(0, 1.38, 0), dark, Enum.PartType.Ball)
	PropKit.rod(kettle, "Spout", 0.72, 0.24, CFrame.new(0.5, 0.62, 0) * CFrame.Angles(0, 0, math.rad(-48)), copper)
	for _, side in { -1, 1 } do
		PropKit.rod(kettle, "Arm", 0.66, 0.1, CFrame.new(side * 0.46, 1.06, 0), dull)
	end
	PropKit.part(kettle, "Grip", Vector3.new(1.06, 0.17, 0.17), CFrame.new(0, 1.76, 0), dark, Enum.PartType.Cylinder)
	kettle.Parent = props
	props.Parent = ReplicatedStorage
	task.spawn(function()
		TalePlaces.build()
		ready = true
		Aftermath.build()
	end)
end

return TaleService
