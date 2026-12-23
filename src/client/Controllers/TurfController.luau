--!strict
-- Turf (server: TurfService): held districts tinted on the map in their syndicate's color, and for the
-- two sides of a fight, where it is, the score, and the ring drawn on the ground.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local C = Theme.Colors
local OVER_SECONDS = 6
local PIECES = 40

local TurfController = {}

local ring: Folder? = nil
local ringAt: Vector3? = nil

local function clearRing()
	if ring then
		ring:Destroy()
	end
	ring, ringAt = nil, nil
end

-- Short strokes in a circle, each lying on whatever ground is under it.
local function drawRing(center: Vector3, radius: number)
	if ringAt == center then
		return
	end
	clearRing()
	ringAt = center
	local folder = Instance.new("Folder")
	folder.Name = "TurfRing"
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local vehicles = workspace:FindFirstChild("Vehicles")
	params.FilterDescendantsInstances = if vehicles then { vehicles } else {}
	local length = 2 * math.pi * radius / PIECES * 0.62
	for i = 1, PIECES do
		local angle = i / PIECES * math.pi * 2
		local at = center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local ground = workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0), params)
		local piece = Instance.new("Part")
		piece.Anchored = true
		piece.CanCollide, piece.CanTouch, piece.CanQuery = false, false, false
		piece.CastShadow = false
		piece.Size = Vector3.new(1.2, 0.3, length)
		piece.Color = C.Accent
		piece.Material = Enum.Material.SmoothPlastic
		piece.CFrame = CFrame.new((if ground then ground.Position else at) + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, -angle, 0)
		piece.Parent = folder
	end
	folder.Parent = workspace
	ring = folder
end

local function finish()
	clearRing()
	HudController.setEventLine(nil, "turf")
	GpsApp.setMarks({}, "turf")
	GpsApp.setEventTarget(nil, nil, nil, "turf")
end

local stage = ""
local function onFight(fight: Types.TurfFight)
	if fight.stage == "over" then
		if stage ~= "over" then
			stage = "over"
			finish()
			HudController.notify("info", "Turf", fight.text, OVER_SECONDS)
		end
		return
	end
	if stage ~= fight.stage then
		if fight.stage == "gather" then
			HudController.notify(
				"danger",
				if fight.defending then `{fight.rival} wants {fight.district}` else `Take {fight.district}`,
				`Get to {fight.place}. Whoever has more people in the ring wins it.`,
				8
			)
		else
			HudController.notify("danger", "It's on", "In the ring, their side can hurt you. Outside it, the usual rules.", 5)
		end
		GpsApp.setMarks({ { position = fight.position, color = C.Accent, label = fight.place, size = 24 } }, "turf")
		GpsApp.setEventTarget(fight.position, fight.place, C.Accent, "turf")
	end
	stage = fight.stage
	local character = game:GetService("Players").LocalPlayer.Character
	-- (drawn once the ground there has loaded)
	if character and (character:GetPivot().Position - fight.position).Magnitude < 500 then
		drawRing(fight.position, fight.radius)
	else
		clearRing()
	end
	local left = RunRules.clock(math.max(0, fight.endsAt - workspace:GetServerTimeNow()))
	HudController.setEventLine(
		if fight.stage == "gather" then `Get to {fight.place} · {left}` else `Hold the ring · You {fight.mine}, them {fight.theirs} (first to {fight.of}) · {left}`,
		"turf"
	)
end

function TurfController.init()
	Remotes.event("TurfUpdate").OnClientEvent:Connect(function(kind: string, value: any)
		if kind == "map" then
			local zones = {}
			for _, zone: Types.TurfZone in value do
				table.insert(zones, { center = zone.center, size = zone.size, color = zone.color, faint = true })
			end
			GpsApp.setZones(zones, "turf")
		elseif kind == "fight" and value then
			onFight(value)
		end
	end)
end

return TurfController
