--!strict
-- A shift with the police, on screen (server: PatrolService): what to do now in the line at the top,
-- and the suspect, anyone wanted who's been seen, and your own car on the map, with the GPS set
-- for whichever matters most.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local HudController = require(script.Parent.HudController)

type Mark = { id: string, name: string, position: Vector3, color: Color3 }
type View = { line: string, marks: { Mark }, arrests: number, earned: number, endsAt: number }

local PatrolController = {}

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function show(view: View?)
	if not view then
		HudController.setEventLine(nil, "patrol")
		GpsApp.setMarks({}, "patrol")
		GpsApp.setEventTarget(nil, nil, nil, "patrol")
		return
	end
	HudController.setEventLine(`{view.line} · {clock(view.endsAt - workspace:GetServerTimeNow())}`, "patrol")
	local marks = {}
	for _, mark in view.marks do
		table.insert(marks, { position = mark.position, color = mark.color, size = 16 })
	end
	GpsApp.setMarks(marks :: any, "patrol")
	-- (your car first if you're out of it, else the first one to go after)
	local first = view.marks[1]
	for _, mark in view.marks do
		if mark.id == "car" then
			first = mark
		end
	end
	if first then
		GpsApp.setEventTarget(first.position, first.name, first.color, "patrol")
	else
		GpsApp.setEventTarget(nil, nil, nil, "patrol")
	end
end

function PatrolController.init()
	Remotes.event("PatrolUpdate").OnClientEvent:Connect(show)
end

return PatrolController
