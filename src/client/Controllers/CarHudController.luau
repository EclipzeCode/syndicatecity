--!strict
-- The driving display for cars and boats, bottom left while the local player's in one: the speed in a
-- ring of marks (red past the limit), the gear, fuel, the boost if it's fitted, and lights for the
-- headlights, the handbrake and the limit. What the keys do shows beside it for a few seconds
-- (UI/Dash). Planes have their own, in the same style: FlightHudController.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Dash = require(script.Parent.Parent.UI.Dash)
local Theme = require(script.Parent.Parent.UI.Theme)
local VehicleController = require(script.Parent.VehicleController)

local player = Players.LocalPlayer
local C = Theme.Colors
local BOOST = Config.Dealership.Boost
local MPH = Config.Vehicles.MphPerStud
local LIMIT_MPH = math.floor(Config.Heat.SpeedingThreshold * MPH + 0.5)

local CarHudController = {}

local WIDTH, SCALE = 228, 0.9

-- The top of the gauge: as fast as it goes, boosting too if it can, and a little over.
local function topOf(car: Model, boost: boolean): number
	local tuning = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
	local max = (if tuning then tuning.MaxSpeed else 110) * MPH * (if boost then BOOST.SpeedMultiplier else 1)
	return math.ceil(max * 1.05 / 10) * 10
end

local function hintsFor(driver: boolean, boost: boolean, shooter: boolean, boat: boolean, spikes: number, emps: number): { Dash.Hint }
	local list: { Dash.Hint } = {}
	if driver then
		table.insert(list, { key = "W A S D", pad = "L stick", text = if boat then "Steer the boat" else "Drive" })
		table.insert(list, { key = "Space", pad = "X", text = if boat then "Slow down" else "Handbrake" })
		if boost then
			table.insert(list, { key = "B", pad = "LB", text = "Boost" })
		end
		if spikes > 0 then
			table.insert(list, { key = "Q", pad = "RB", text = `Spikes ({spikes})` })
		end
		if emps > 0 then
			table.insert(list, { key = "V", pad = "B", text = `EMP ({emps})` })
		end
		table.insert(list, { key = "L", pad = "D-pad ↑", text = "Lights" })
		table.insert(list, { key = "H", pad = "LS", text = "Horn" })
	elseif shooter then
		-- (only the pistol's any use from a seat, and it may have been put away)
		local character, backpack = player.Character, player:FindFirstChildOfClass("Backpack")
		if (character and character:FindFirstChild("Pistol")) or (backpack and backpack:FindFirstChild("Pistol")) then
			table.insert(list, { key = "1", text = "Pistol" })
			table.insert(list, { key = "R", text = "Reload" })
		end
	end
	table.insert(list, { key = "X", pad = "D-pad ↓", text = "Radio" })
	table.insert(list, { key = "F", pad = "Y", text = "Get out" })
	return list
end

local function buttonsFor(driver: boolean, boost: boolean, spikes: number, emps: number): { Dash.Press }
	local list: { Dash.Press } = {}
	local function once(run: () -> ()): (boolean) -> ()
		return function(down)
			if down then
				run()
			end
		end
	end
	if driver then
		table.insert(list, { icon = "brake", text = "Brake", big = true, press = VehicleController.setHandbrake })
		if boost then
			table.insert(list, { icon = "bolt", text = "Boost", big = true, press = once(VehicleController.boost) })
		end
		if spikes > 0 then
			table.insert(list, { icon = "spikes", text = "Spikes", press = once(function()
				VehicleController.gadget("spikes")
			end) })
		end
		if emps > 0 then
			table.insert(list, { icon = "emp", text = "EMP", press = once(function()
				VehicleController.gadget("emp")
			end) })
		end
		table.insert(list, { icon = "lamp", text = "Lights", press = once(VehicleController.lights) })
		table.insert(list, { icon = "horn", text = "Horn", press = once(VehicleController.horn) })
	end
	table.insert(list, { icon = "radio", text = "Radio", press = once(VehicleController.radio) })
	table.insert(list, { icon = "door", text = "Get out", press = once(VehicleController.getOut) })
	return list
end

function CarHudController.init()
	local gui, panel = Dash.panel("CarHud", WIDTH, SCALE)
	local top = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 144), LayoutOrder = 1, Parent = panel })
	local gauge = Dash.gauge(top, 148)
	local lights = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0, 34, 1, -8),
		Parent = top,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 12), Parent = lights })
	local sign, setOver = Dash.limitSign(lights, LIMIT_MPH, 1)
	local setLamp = Dash.light(lights, "lamp", 2)
	local setBrake = Dash.light(lights, "brake", 3)
	local fuelBar = Dash.bar(panel, "fuel", 2)
	local boostBar = Dash.bar(panel, "bolt", 3)
	local hints = Dash.hints(gui, 16 + WIDTH * SCALE + 14, 0.9)
	local buttons = Dash.buttons(gui)

	local shownIn: Model? = nil
	RunService.RenderStepped:Connect(function(dt)
		local state = VehicleController.getState()
		local chassis = state and state.car.PrimaryPart
		local kind = state and state.car:GetAttribute("VehicleType")
		if not state or not chassis or kind == "Plane" then
			if gui.Enabled then
				gui.Enabled = false
				shownIn = nil
				hints.clear()
				buttons.clear()
			end
			return
		end
		gui.Enabled = true
		local car = state.car
		local boat = kind == "Boat"
		local hasBoost = car:GetAttribute("Boost") == true
		local shooter = not state.isDriver and SeatShooting.seatOf(player) ~= nil
		if shownIn ~= car then
			-- (the next car's hints come up again, even if they're the same)
			shownIn = car
			hints.clear()
		end
		local spikes = if boat then 0 else (player:GetAttribute("Spikes") :: number?) or 0
		local emps = if boat then 0 else (player:GetAttribute("Emps") :: number?) or 0
		local id = `{kind}{state.isDriver}{hasBoost}{shooter}{spikes}/{emps}`
		hints.set(id, hintsFor(state.isDriver, hasBoost, shooter, boat, spikes, emps))
		hints.update(dt)
		buttons.set(id, buttonsFor(state.isDriver, hasBoost, spikes, emps))

		-- horizontal only: a parked car's suspension jitters up and down a little
		local velocity = chassis.AssemblyLinearVelocity
		local ground = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local forward = velocity:Dot(chassis.CFrame.LookVector)
		-- (no limit on the water)
		gauge.scale(topOf(car, hasBoost), if boat then nil else LIMIT_MPH)
		gauge.set(if ground < 0.4 then 0 else ground * MPH, dt)
		local throttle = if state.seat:IsA("VehicleSeat") then state.seat.ThrottleFloat else 0
		gauge.letter.Text = if forward < -1 or (throttle < 0 and forward < 1) then "R"
			elseif math.abs(forward) < 0.5 and throttle == 0 then (if boat then "N" else "P")
			else "D"

		local fuel = car:GetAttribute("Fuel")
		fuelBar.row.Visible = typeof(fuel) == "number"
		if typeof(fuel) == "number" then
			fuelBar.set(fuel / 100, `{math.floor(fuel)}%`, if fuel <= Config.Vehicles.Fuel.LowAt then C.Wanted else C.Cash)
		end
		boostBar.row.Visible = hasBoost
		if hasBoost then
			-- it empties while it fires, then fills again until it's ready
			local untilTime = car:GetAttribute("BoostUntil")
			local left = if typeof(untilTime) == "number" then untilTime - workspace:GetServerTimeNow() else -math.huge
			local rest = left - BOOST.Seconds + BOOST.Cooldown
			if left > 0 then
				boostBar.set(left / BOOST.Seconds, "GO!", C.Wanted)
			elseif rest > 0 then
				boostBar.set(1 - rest / (BOOST.Cooldown - BOOST.Seconds), `{math.ceil(rest)}s`, C.TextDim)
			else
				boostBar.set(1, "Ready", C.Pickup)
			end
		end
		setLamp(car:GetAttribute("Headlights") == true, C.Pickup)
		setBrake(state.handbrake, C.Wanted)
		sign.Visible = not boat
		setOver(not boat and ground > Config.Heat.SpeedingThreshold)
	end)
end

return CarHudController
