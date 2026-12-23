--!strict
-- v0.6 the flight display, shown instead of the car HUD while the local player sits in a plane:
--   * all in one panel, bottom left (the top of the screen is the job's: who to meet, the clock)
--   * a heading tape, with a marker for where the GPS (or the drop zone) is
--   * under it: airspeed in a ring like a car's (UI/Dash), red where it stalls, with height over the
--     ground and climb rate; the throttle; the fuel; where the target is (an arrow turned to it
--     and how far); and one status line (taxiing, cruising, landing help, stall, pull up, or the
--     drop window)
--   * the pilot's keys beside it for a few seconds, or buttons on a touch screen
-- Heights are over whatever is straight below (PlanePhysics.heightAboveGround), so they read the
-- same over a hill as over the runway. Distances use Theme.distance (studs as meters).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlanePhysics = require(ReplicatedStorage.Shared.PlanePhysics)
local Dash = require(script.Parent.Parent.UI.Dash)
local Theme = require(script.Parent.Parent.UI.Theme)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local DropZoneMarker = require(script.Parent.Parent.UI.DropZoneMarker)
local VehicleController = require(script.Parent.VehicleController)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local TUNING = Config.Vehicles.Types.Plane
local DROP = Config.Jobs.Drop
local MPH = Config.Vehicles.MphPerStud

local FlightHudController = {}

local TAPE_WIDTH = 306
local PX_PER_DEG = 3
local SCALE = 0.78
local TOP_MPH = math.ceil(TUNING.MaxSpeed * MPH * 1.05 / 10) * 10
local HEADINGS = { [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }
-- throttle open but standing still this long (seconds): something's in the way
local STUCK_AFTER = 1
-- seconds of flight ahead checked for anything to hit (the pull-up warning)
local LOOKAHEAD = 2.5

-- Compass bearing (degrees, 0 = north = -Z, 90 = east = +X) of a flat direction.
local function bearing(direction: Vector3): number
	return math.deg(math.atan2(direction.X, -direction.Z)) % 360
end

-- Signed difference a - b in degrees, in -180..180.
local function turn(a: number, b: number): number
	return (a - b + 540) % 360 - 180
end

-- A number under a caption (height, climb).
local function readout(parent: Instance, caption: string, order: number): (TextLabel, TextLabel)
	local box = Theme.new("Frame", {
		BackgroundColor3 = C.Track,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0.5, -4),
		LayoutOrder = order,
		Parent = parent,
	}, { Theme.corner(10) })
	Theme.caption(caption, { Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 6), TextXAlignment = Enum.TextXAlignment.Center, Parent = box })
	local value = Theme.label({
		Font = F.Heavy,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.fromOffset(0, 18),
		Parent = box,
	})
	local unit = Theme.label({
		TextSize = 11,
		TextColor3 = C.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.fromOffset(0, 47),
		Parent = box,
	})
	return value, unit
end

local HINTS: { Dash.Hint } = {
	{ key = "W S", pad = "L stick ↕", text = "Throttle" },
	{ key = "A D", pad = "L stick ↔", text = "Bank" },
	{ key = "Space", pad = "RT", text = "Climb" },
	{ key = "Shift", pad = "LT", text = "Dive" },
	{ key = "G", pad = "X", text = "Drop the cargo" },
	{ key = "F", pad = "Y", text = "Get out" },
}
local RIDER_HINTS: { Dash.Hint } = { { key = "F", pad = "Y", text = "Get out" } }

local function once(run: () -> ()): (boolean) -> ()
	return function(down)
		if down then
			run()
		end
	end
end
local GET_OUT: Dash.Press = { icon = "door", text = "Get out", press = once(VehicleController.getOut) }
local BUTTONS: { Dash.Press } = {
	{ icon = "down", text = "Dive", big = true, press = VehicleController.setDive },
	{ icon = "up", text = "Climb", big = true, press = VehicleController.setClimb },
	GET_OUT,
	{ icon = "crate", text = "Drop", press = once(VehicleController.dropCargo) },
}

-- What the display shows on its status line, and in what color.
type Status = { text: string, color: Color3, flash: boolean? }

function FlightHudController.init()
	local gui, panel = Dash.panel("FlightHud", TAPE_WIDTH + 28, SCALE)
	local hints = Dash.hints(gui, 16 + (TAPE_WIDTH + 28) * SCALE + 14, 0.9)
	local buttons = Dash.buttons(gui)

	-- the heading tape
	local tape = Theme.new("Frame", {
		Name = "Heading",
		BackgroundColor3 = C.Track,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(TAPE_WIDTH, 44),
		LayoutOrder = 0,
		ClipsDescendants = true,
		Parent = panel,
	}, { Theme.corner(8) })
	local ticks: { { label: TextLabel, deg: number } } = {}
	for deg = 0, 345, 15 do
		local name = HEADINGS[deg]
		local label = Theme.label({
			Text = name or "|",
			Font = if name then F.Heavy else F.Bold,
			TextSize = if name then 16 else 10,
			TextColor3 = if name then C.Text else C.TextDim,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromOffset(30, 20),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(0, 4),
			Parent = tape,
		})
		table.insert(ticks, { label = label, deg = deg })
	end
	local headingText = Theme.label({
		Font = F.Mono,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(60, 14),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Parent = tape,
	})
	Theme.new("Frame", {
		BackgroundColor3 = C.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(2, 44),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		ZIndex = 3,
		Parent = tape,
	})
	local targetCaret = Theme.label({
		Text = "▼",
		Font = F.Heavy,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(20, 16),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(0, -2),
		ZIndex = 4,
		Parent = tape,
	})

	-- airspeed in the ring (red where it stalls), height and climb beside it
	local top = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 148), LayoutOrder = 1, Parent = panel })
	local gauge = Dash.gauge(top, 148)
	gauge.letter.Visible = false
	local readouts = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(1, -164, 1, 0),
		Parent = top,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = readouts })
	local altValue, altUnit = readout(readouts, "Height", 1)
	local climbValue, climbUnit = readout(readouts, "Climb", 2)
	local throttleBar = Dash.bar(panel, "throttle", 3)
	local fuelBar = Dash.bar(panel, "fuel", 4)

	-- where to: an arrow turned toward the target, its name and distance
	local targetRow = Theme.new("Frame", {
		BackgroundColor3 = C.Track,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 38),
		LayoutOrder = 5,
		Parent = panel,
	}, { Theme.corner(8) })
	local arrow = Theme.label({
		Text = "▲",
		Font = F.Heavy,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.fromOffset(6, 4),
		Parent = targetRow,
	})
	local targetName = Theme.label({
		Font = F.Bold,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -110, 0, 16),
		Position = UDim2.fromOffset(42, 4),
		Parent = targetRow,
	})
	local targetSub = Theme.label({
		TextSize = 11,
		TextColor3 = C.TextDim,
		Size = UDim2.new(1, -110, 0, 13),
		Position = UDim2.fromOffset(42, 21),
		Parent = targetRow,
	})
	local targetDistance = Theme.label({
		Font = F.Heavy,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(64, 30),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 4),
		Parent = targetRow,
	})

	local status = Theme.label({
		Font = F.Heavy,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = C.PanelRaised,
		BackgroundTransparency = 0,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 6,
		Parent = panel,
	})
	Theme.corner(6).Parent = status

	local lookParams = RaycastParams.new()
	lookParams.FilterType = Enum.RaycastFilterType.Exclude
	lookParams.IgnoreWater = true
	local clock = 0
	local stuckFor = 0

	RunService.RenderStepped:Connect(function(dt)
		clock += dt
		local state = VehicleController.getState()
		local plane = state and state.car
		local chassis = plane and plane.PrimaryPart
		if not state or not plane or not chassis or plane:GetAttribute("VehicleType") ~= "Plane" then
			if gui.Enabled then
				gui.Enabled = false
				hints.clear()
				buttons.clear()
			end
			return
		end
		gui.Enabled = true
		hints.set(tostring(state.isDriver), if state.isDriver then HINTS else RIDER_HINTS)
		hints.update(dt)
		buttons.set(tostring(state.isDriver), if state.isDriver then BUTTONS else { GET_OUT })

		local velocity = chassis.AssemblyLinearVelocity
		local flat = Vector3.new(velocity.X, 0, velocity.Z)
		local look = chassis.CFrame.LookVector
		local heading = bearing(Vector3.new(look.X, 0, look.Z))
		local speed = flat.Magnitude
		gauge.set(if speed < 0.4 then 0 else speed * MPH, dt)
		local height = PlanePhysics.heightAboveGround(plane, chassis, TUNING)
		local airborne = height == nil or height > 1.5
		-- (nothing's stalling on the ground)
		gauge.scale(TOP_MPH, nil, if airborne then (TUNING.StallSpeed or 60) * MPH else 0)

		-- readouts
		altValue.Text = if height then tostring(math.floor(height + 0.5)) else "—"
		altUnit.Text = `m · sea {math.max(0, math.floor(chassis.Position.Y - Config.Vehicles.Water.SurfaceY))}`
		local climb = velocity.Y
		climbValue.Text = (if climb > 0.5 then "▲" elseif climb < -0.5 then "▼" else "") .. tostring(math.floor(math.abs(climb) + 0.5))
		climbValue.TextColor3 = if climb < -25 then C.Wanted else C.Text
		climbUnit.Text = "m/s"
		local throttle = PlanePhysics.throttle(plane)
		throttleBar.set(throttle, `{math.floor(throttle * 100 + 0.5)}%`, C.Pickup)
		local fuel = plane:GetAttribute("Fuel")
		local tank = if typeof(fuel) == "number" then fuel else 100
		fuelBar.set(tank / 100, `{math.floor(tank)}%`, if tank <= Config.Vehicles.Fuel.LowAt then C.Wanted else C.Cash)
		stuckFor = if state.isDriver and not airborne and throttle > 0.1 and speed < 2 then stuckFor + dt else 0

		-- the target: the drop zone once the crate's aboard, else wherever the GPS is going
		local zone = DropZoneMarker.target()
		local target, name, color = GpsApp.destination()
		if zone then
			target, name, color = zone, "Drop zone", Color3.fromRGB(255, 150, 70)
		end
		local inWindow = false
		if target then
			local offset = Vector3.new(target.X - chassis.Position.X, 0, target.Z - chassis.Position.Z)
			local distance = offset.Magnitude
			local toTarget = turn(bearing(offset), heading)
			arrow.Rotation = toTarget
			arrow.TextColor3 = color
			targetName.Text = name
			targetDistance.Text = Theme.distance(distance)
			local above = chassis.Position.Y - target.Y
			if zone then
				inWindow = distance <= DROP.Radius and above <= DROP.MaxHeight
				targetSub.Text = if inWindow then `In range: {Dash.key("press G", "press X", "tap Drop")}`
					elseif above > DROP.MaxHeight and distance <= DROP.Radius * 2 then `Too high: below {DROP.MaxHeight}m over it`
					else `Within {DROP.Radius}m, below {DROP.MaxHeight}m up`
			else
				targetSub.Text = if math.abs(toTarget) < 10 then "Dead ahead" else `Turn {if toTarget > 0 then "right" else "left"} {math.floor(math.abs(toTarget))}°`
			end
			targetCaret.Visible = math.abs(toTarget) < TAPE_WIDTH / 2 / PX_PER_DEG
			targetCaret.Position = UDim2.new(0.5, toTarget * PX_PER_DEG, 0, -2)
			targetCaret.TextColor3 = color
		else
			arrow.Rotation = 0
			arrow.TextColor3 = C.TextDim
			targetName.Text = "No destination"
			targetSub.Text = "Pick a place on the phone's GPS"
			targetDistance.Text = ""
			targetCaret.Visible = false
		end

		-- the heading tape
		headingText.Text = string.format("%03d°", math.floor(heading + 0.5) % 360)
		for _, tick in ticks do
			local d = turn(tick.deg, heading)
			tick.label.Position = UDim2.new(0.5, d * PX_PER_DEG, 0, 4)
			tick.label.Visible = math.abs(d) * PX_PER_DEG < TAPE_WIDTH / 2 + 15
		end

		-- the status line: the most urgent thing first
		local s: Status
		lookParams.FilterDescendantsInstances = { plane, player.Character or plane }
		local ahead = if airborne and speed > 20 then workspace:Raycast(chassis.Position, velocity * LOOKAHEAD, lookParams) else nil
		local flare = TUNING.FlareHeight or 0
		-- something steep in the way (a hillside, a building); flat ground ahead is just a landing
		if ahead and ahead.Normal.Y < 0.7 then
			s = { text = `PULL UP · {Dash.key("SPACE", "RT", "CLIMB")}`, color = C.Wanted, flash = true }
		elseif tank <= 0 then
			s = { text = if airborne then "OUT OF FUEL · GLIDE DOWN" else "OUT OF FUEL", color = C.Wanted }
		elseif stuckFor > STUCK_AFTER then
			s = { text = `BLOCKED · {Dash.key("HOLD S", "PULL BACK", "PULL BACK")} TO BACK UP`, color = C.Pickup }
		elseif airborne and speed < (TUNING.StallSpeed or 60) and (height == nil or height > flare) then
			s = { text = `STALL · THROTTLE UP{Dash.key(" (W)", "", "")}`, color = C.Wanted, flash = true }
		elseif inWindow then
			s = { text = `DROP NOW · {Dash.key("PRESS G", "PRESS X", "TAP DROP")}`, color = Color3.fromRGB(255, 150, 70), flash = true }
		elseif not airborne then
			s = if speed < 3
				then { text = `ON THE GROUND · {Dash.key("W", "PUSH UP", "PUSH UP")} FOR THROTTLE`, color = C.PanelRaised }
				elseif speed >= (TUNING.TakeoffSpeed or 85) then { text = `{Dash.key("SPACE", "RT", "CLIMB")} TO LIFT OFF`, color = C.Cash }
				else { text = `TAXI · TAKEOFF AT {math.floor((TUNING.TakeoffSpeed or 85) * MPH)} MPH`, color = C.PanelRaised }
		elseif height and height < flare then
			s = { text = "LANDING HELP ON · EASE THE THROTTLE", color = C.Police }
		else
			s = { text = "CRUISE", color = C.PanelRaised }
		end
		status.Text = s.text
		local on = not s.flash or (clock % 0.8) < 0.5
		status.BackgroundColor3 = if on then s.color else C.PanelRaised
		status.TextColor3 = if on and s.color ~= C.PanelRaised then Color3.fromRGB(16, 16, 20) else C.Text
	end)
end

return FlightHudController
