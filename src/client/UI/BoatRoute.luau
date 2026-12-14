--!strict
-- v0.6 the way by water to wherever the GPS is going, while the local player is driving a boat:
-- WaterRoute finds it, this keeps it current (corners drop off as the boat passes them, and it
-- reroutes when the boat strays or the destination changes), hands it to the GPS app, and floats
-- buoys along the way (on the corners, and every BUOY_SPACING studs down long straights) with a
-- beam over the destination. Drawn on this client only and
-- only from a boat's seat, so nobody else sees them and they're gone on foot or in a car.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local WaterRoute = require(ReplicatedStorage.Shared.WaterRoute)
local GpsApp = require(script.Parent.GpsApp)

local player = Players.LocalPlayer

local BoatRoute = {}

local SURFACE_Y = Config.Vehicles.Water.SurfaceY
-- this many buoys ahead, on the corners and every BUOY_SPACING studs between them
local BUOYS_AHEAD = 4
local BUOY_SPACING = 300
-- a corner counts as passed this close, or once the boat is past it along the next leg
local PASS_DISTANCE = 60
local PASS_REACH = 220
-- further than this off the route and it's worked out again (at most every REROUTE_SECONDS)
local OFF_ROUTE = 90
local REROUTE_SECONDS = 4
local BEAM_HEIGHT = 300

-- the corners still ahead (the last is the destination), and where the boat left the one before
local corners: { Vector3 } = {}
local legStart: Vector3? = nil
local routedTo: Vector3? = nil
local lastRoute = -math.huge
local model: Model? = nil
local drawnKey = ""

local function flat(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- How far p is from the segment a-b, flat.
local function offSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector2.new(b.X - a.X, b.Z - a.Z)
	local ap = Vector2.new(p.X - a.X, p.Z - a.Z)
	local length = ab.Magnitude
	if length < 1 then
		return ap.Magnitude
	end
	local t = math.clamp(ap:Dot(ab) / (length * length), 0, 1)
	return (ap - ab * t).Magnitude
end

local function boatSeat(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local vehicle = seat and seat.Parent
	if vehicle and vehicle:GetAttribute("VehicleType") == "Boat" then
		return seat
	end
	return nil
end

local function marker(parent: Instance, name: string, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function clearMarkers()
	if model then
		model:Destroy()
		model = nil
	end
	drawnKey = ""
end

-- Where the next buoys float: down each leg from where the boat left the last corner, one every
-- BUOY_SPACING studs and one on each corner, skipping what's behind the boat; the destination
-- itself (the dock) gets the beam instead. Spaced from the leg's start, not the boat, so they
-- stay put as it moves.
local function buoysAhead(position: Vector3): { Vector3 }
	local points: { Vector3 } = {}
	local from = legStart or position
	for i = 1, #corners - 1 do
		local corner = corners[i]
		local leg = Vector3.new(corner.X - from.X, 0, corner.Z - from.Z)
		local length = leg.Magnitude
		local along = if i == 1 and length > 0 then leg.Unit:Dot(Vector3.new(position.X - from.X, 0, position.Z - from.Z)) else -math.huge
		if length > 0 then
			local d = BUOY_SPACING
			-- no buoy right before a corner: it would crowd the corner's own
			while d < length - BUOY_SPACING * 0.4 do
				if d > along + 20 then
					table.insert(points, from + leg.Unit * d)
				end
				d += BUOY_SPACING
			end
		end
		table.insert(points, corner)
		if #points >= BUOYS_AHEAD then
			break
		end
		from = corner
	end
	while #points > BUOYS_AHEAD do
		table.remove(points)
	end
	return points
end

-- The buoys and the beam over the destination, rebuilt only when they change.
local function drawMarkers(position: Vector3, color: Color3)
	local points = buoysAhead(position)
	local goal = corners[#corners]
	local key = `{color:ToHex()}:{math.floor(goal.X)},{math.floor(goal.Z)}`
	for _, point in points do
		key ..= `:{math.floor(point.X)},{math.floor(point.Z)}`
	end
	if key == drawnKey and model and model.Parent then
		return
	end
	clearMarkers()
	drawnKey = key
	local m = Instance.new("Model")
	m.Name = "BoatRouteMarkers"
	for i, point in points do
		local at = Vector3.new(point.X, SURFACE_Y, point.Z)
		-- the next buoy stands out; the ones after are fainter
		local fade = if i == 1 then 0 else 0.35
		marker(m, "Buoy", {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3, 4, 4),
			CFrame = CFrame.new(at + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(240, 240, 235),
			Transparency = fade,
		})
		marker(m, "BuoyTop", {
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(3, 3, 3),
			Position = at + Vector3.new(0, 3.6, 0),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = fade,
		})
		marker(m, "BuoyPole", {
			Size = Vector3.new(0.4, 10, 0.4),
			Position = at + Vector3.new(0, 7, 0),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = fade,
		})
	end
	marker(m, "DestinationBeam", {
		Size = Vector3.new(3, BEAM_HEIGHT, 3),
		Position = Vector3.new(goal.X, goal.Y + BEAM_HEIGHT / 2, goal.Z),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.55,
	})
	m.Parent = workspace.CurrentCamera
	model = m
end

local function reset()
	corners = {}
	legStart = nil
	routedTo = nil
	clearMarkers()
	GpsApp.setWaterRoute(nil)
end

local function reroute(from: Vector3, to: Vector3)
	lastRoute = os.clock()
	routedTo = to
	local path = WaterRoute.find(from, to)
	if not path then
		corners = {}
		legStart = nil
		return
	end
	-- path is { from, the water squares..., to }: keep what lies ahead
	corners = {}
	for i = 2, #path do
		table.insert(corners, path[i])
	end
	legStart = from
end

local function step()
	local seat = boatSeat()
	local target, _, color = GpsApp.destination()
	if not seat or not target then
		if routedTo or model then
			reset()
		end
		return
	end
	local position = seat.Position
	local now = os.clock()
	if routedTo ~= target then
		reroute(position, target)
	end
	-- pass corners: close by, or past one along the leg after it
	while #corners >= 2 do
		local corner, after = corners[1], corners[2]
		local d = flat(position, corner)
		local past = d < PASS_REACH
			and Vector2.new(position.X - corner.X, position.Z - corner.Z):Dot(Vector2.new(after.X - corner.X, after.Z - corner.Z)) > 0
		if d >= PASS_DISTANCE and not past then
			break
		end
		legStart = corner
		table.remove(corners, 1)
	end
	if #corners > 0 and legStart and now - lastRoute > REROUTE_SECONDS and offSegment(position, legStart, corners[1]) > OFF_ROUTE then
		reroute(position, target)
	elseif #corners == 0 and now - lastRoute > REROUTE_SECONDS * 2 then
		-- no way found (no water grid yet, or the boat's ashore): try again now and then
		reroute(position, target)
	end
	if #corners == 0 then
		clearMarkers()
		GpsApp.setWaterRoute(nil)
		return
	end
	local path = { position }
	for _, c in corners do
		table.insert(path, c)
	end
	GpsApp.setWaterRoute(path)
	drawMarkers(position, color)
end

-- The corners still ahead, the destination last (tests).
function BoatRoute.corners(): { Vector3 }
	return table.clone(corners)
end

-- Whether the buoys are in the world right now (tests).
function BoatRoute.shown(): boolean
	return model ~= nil and model.Parent ~= nil
end

function BoatRoute.init()
	local tick = 0
	RunService.Heartbeat:Connect(function(dt)
		tick += dt
		if tick < 0.2 then
			return
		end
		tick = 0
		step()
	end)
end

return BoatRoute
