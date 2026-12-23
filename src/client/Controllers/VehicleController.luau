--!strict
-- Simulates the car the local player is driving (the server hands the driver network ownership,
-- so impulses applied here move the car for everyone) and owns the in-car controls:
--   Space  handbrake (driver)      L  headlights (driver)      F  get out (any seat)
--   B      boost (driver, with the boost mod fitted)
--   Q      drop spikes      V  set off an EMP (driver, with one bought)
-- In a plane (v0.4) W/S move the throttle (S from a standstill backs up), A/D bank, Space or E
-- climbs, Shift or Q dives and G
-- drops the cargo over the drop zone; boats drive like cars.
-- Those keys are only bound while seated, so on foot F still triggers the Drive prompt and
-- Space still jumps.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Radio = require(ReplicatedStorage.Shared.Radio)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local PlanePhysics = require(ReplicatedStorage.Shared.PlanePhysics)
local VehiclePhysics = require(ReplicatedStorage.Shared.VehiclePhysics)

local HornController = require(script.Parent.HornController)

local player = Players.LocalPlayer
local toggleHeadlights = Remotes.event("ToggleHeadlights")
local boostEvent = Remotes.event("Boost")
local dropEvent = Remotes.event("DropCargo")
local gadgetEvent = Remotes.event("Gadget")
local radioEvent = Remotes.event("Radio")
local BOOST = Config.Dealership.Boost

local VehicleController = {}

-- driver seat, when the local player is driving
local currentSeat: VehicleSeat? = nil
-- any seat in a car (driver or passenger)
local carSeat: BasePart? = nil
local handbrakeHeld = false
-- plane pitch keys held: climb and dive
local climbHeld, diveHeld = false, false

-- Prompts put out of reach (on this client only) while the player is in a car, with the distance
-- each goes back to. A prompt on screen takes its key before CarExit can, so one on F, like the
-- car's own "Ride along" or the next car's "Drive", would leave the player stuck in their seat.
local quieted: { [ProximityPrompt]: number } = {}

local function quiet(prompt: Instance)
	if prompt:IsA("ProximityPrompt") and prompt.KeyboardKeyCode == Enum.KeyCode.F and not quieted[prompt] then
		quieted[prompt] = prompt.MaxActivationDistance
		prompt.MaxActivationDistance = 0
	end
end

-- above the default jump binding, so Space brakes instead of bailing out of the car
local PRIORITY = Enum.ContextActionPriority.High.Value

export type State = {
	car: Model,
	seat: BasePart,
	isDriver: boolean,
	handbrake: boolean,
}

-- What the local player is sitting in, for the car HUD; nil on foot.
function VehicleController.getState(): State?
	local seat = carSeat
	if not seat or not seat.Parent then
		return nil
	end
	return {
		car = seat.Parent :: Model,
		seat = seat,
		isDriver = currentSeat ~= nil,
		handbrake = handbrakeHeld,
	}
end

-- What the keys do, for a touch screen's buttons too (UI/Dash.buttons).
function VehicleController.getOut()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if carSeat and humanoid then
		humanoid.Sit = false
	end
end

function VehicleController.setHandbrake(held: boolean)
	handbrakeHeld = held and currentSeat ~= nil
end

function VehicleController.lights()
	if currentSeat then
		toggleHeadlights:FireServer()
	end
end

-- (the server decides whether the boost goes off: the mod, fuel, a rest since the last)
function VehicleController.boost()
	if currentSeat then
		boostEvent:FireServer()
	end
end

function VehicleController.horn()
	-- (H opens the plan while there's a heist on)
	if currentSeat and currentSeat.Parent and not Players.LocalPlayer:GetAttribute("HeistRole") then
		HornController.sound(currentSeat.Parent :: Model)
	end
end

-- On to the next station, and off after the last (RadioService; anyone aboard can).
function VehicleController.radio()
	local seat = carSeat
	if seat and seat.Parent then
		radioEvent:FireServer(Radio.after(seat.Parent:GetAttribute("Radio") :: string?))
	end
end

-- Lets a gadget go, if they've got one (GadgetService decides).
function VehicleController.gadget(kind: "spikes" | "emp")
	if currentSeat and (player:GetAttribute(if kind == "spikes" then "Spikes" else "Emps") or 0) :: number > 0 then
		gadgetEvent:FireServer(kind)
	end
end

function VehicleController.setClimb(held: boolean)
	climbHeld = held and currentSeat ~= nil
end

function VehicleController.setDive(held: boolean)
	diveHeld = held and currentSeat ~= nil
end

function VehicleController.dropCargo()
	if currentSeat then
		dropEvent:FireServer()
	end
end

local function sink(_: string, _: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	return Enum.ContextActionResult.Sink
end

local function holdKey(set: (boolean) -> ())
	return function(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
		if state == Enum.UserInputState.Begin then
			set(true)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			set(false)
		end
		return Enum.ContextActionResult.Sink
	end
end

local function onPress(run: () -> ())
	return function(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
		if state == Enum.UserInputState.Begin then
			run()
		end
		return Enum.ContextActionResult.Sink
	end
end

local function bindCarControls(isDriver: boolean, vehicleType: string?)
	ContextActionService:BindActionAtPriority("CarExit", onPress(VehicleController.getOut), false, PRIORITY, Enum.KeyCode.F, Enum.KeyCode.ButtonY)
	ContextActionService:BindActionAtPriority("CarRadio", onPress(VehicleController.radio), false, PRIORITY, Enum.KeyCode.X, Enum.KeyCode.DPadDown)
	if isDriver and vehicleType == "Plane" then
		ContextActionService:BindActionAtPriority("PlaneClimb", holdKey(VehicleController.setClimb), false, PRIORITY, Enum.KeyCode.Space, Enum.KeyCode.E, Enum.KeyCode.ButtonR2)
		ContextActionService:BindActionAtPriority("PlaneDive", holdKey(VehicleController.setDive), false, PRIORITY, Enum.KeyCode.LeftShift, Enum.KeyCode.Q, Enum.KeyCode.ButtonL2)
		ContextActionService:BindActionAtPriority("PlaneDrop", onPress(VehicleController.dropCargo), false, PRIORITY, Enum.KeyCode.G, Enum.KeyCode.ButtonX)
	elseif isDriver then
		ContextActionService:BindActionAtPriority("CarHandbrake", holdKey(VehicleController.setHandbrake), false, PRIORITY, Enum.KeyCode.Space, Enum.KeyCode.ButtonX)
		ContextActionService:BindActionAtPriority("CarHeadlights", onPress(VehicleController.lights), false, PRIORITY, Enum.KeyCode.L, Enum.KeyCode.DPadUp)
		ContextActionService:BindActionAtPriority("CarBoost", onPress(VehicleController.boost), false, PRIORITY, Enum.KeyCode.B, Enum.KeyCode.ButtonL1)
		if vehicleType ~= "Boat" then
			ContextActionService:BindActionAtPriority("CarSpikes", onPress(function()
				VehicleController.gadget("spikes")
			end), false, PRIORITY, Enum.KeyCode.Q, Enum.KeyCode.ButtonR1)
			ContextActionService:BindActionAtPriority("CarEmp", onPress(function()
				VehicleController.gadget("emp")
			end), false, PRIORITY, Enum.KeyCode.V, Enum.KeyCode.ButtonB)
		end
		ContextActionService:BindActionAtPriority("CarHorn", function(_: string, state: Enum.UserInputState)
			if state == Enum.UserInputState.Begin then
				VehicleController.horn()
			end
			return Enum.ContextActionResult.Pass
		end, false, PRIORITY, Enum.KeyCode.H, Enum.KeyCode.ButtonL3)
	else
		-- passengers can't drive, but Space still shouldn't throw them out of the car
		ContextActionService:BindActionAtPriority("CarHandbrake", sink, false, PRIORITY, Enum.KeyCode.Space)
	end
end

local function unbindCarControls()
	for _, name in { "CarExit", "CarRadio", "CarHandbrake", "CarHeadlights", "CarBoost", "CarHorn", "CarSpikes", "CarEmp", "PlaneClimb", "PlaneDive", "PlaneDrop" } do
		ContextActionService:UnbindAction(name)
	end
	handbrakeHeld = false
	climbHeld, diveHeld = false, false
	for prompt, distance in quieted do
		prompt.MaxActivationDistance = distance
	end
	table.clear(quieted)
end

-- The car's chassis if the local player is in its driver seat.
function VehicleController.getDrivenCar(): (Model?, BasePart?)
	local seat = currentSeat
	if not seat or not seat.Parent then
		return nil, nil
	end
	local car = seat.Parent :: Model
	return car, car.PrimaryPart
end

-- Jumping out of a seat leaves the character inside the car's solid chassis and cabin, and
-- physics then flings it out (the ragdoll on exit). The client owns its character, so it steps
-- out beside the seat's door instead: the same side if there's room, else the other side, else
-- onto the roof.
local function stepOut(character: Model, humanoid: Humanoid, seat: BasePart)
	local car = seat.Parent
	if not car or not car:IsA("Model") or not CollectionService:HasTag(car, "Vehicle") then
		return
	end
	local chassis = car.PrimaryPart
	local root = humanoid.RootPart
	if not chassis or not root then
		return
	end
	local seatLocal = chassis.CFrame:PointToObjectSpace(seat.Position)
	local side = if seatLocal.X < 0 then -1 else 1
	local _, yaw, _ = chassis.CFrame:ToOrientation()
	local standHeight = humanoid.HipHeight + root.Size.Y / 2

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { car, character }
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = { car, character }
	overlapParams.RespectCanCollide = true

	local target: CFrame? = nil
	for _, s in { side, -side } do
		local beside = chassis.CFrame:PointToWorldSpace(Vector3.new(s * (chassis.Size.X / 2 + 2.5), 0, seatLocal.Z))
		local hit = workspace:Raycast(beside + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), rayParams)
		if hit then
			local spot = CFrame.new(hit.Position + Vector3.new(0, standHeight + 0.1, 0)) * CFrame.Angles(0, yaw, 0)
			-- room to stand: a body-sized box from the feet up, clear of anything solid
			local body = spot * CFrame.new(0, 2.5 - standHeight, 0)
			if #workspace:GetPartBoundsInBox(body, Vector3.new(2, 4.5, 2), overlapParams) == 0 then
				target = spot
				break
			end
		end
	end
	if not target then
		local top = chassis.CFrame:PointToWorldSpace(Vector3.new(0, chassis.Size.Y / 2 + 6, 0))
		target = CFrame.new(top + Vector3.new(0, standHeight, 0)) * CFrame.Angles(0, yaw, 0)
	end
	character:PivotTo(target :: CFrame)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	humanoid:ChangeState(Enum.HumanoidStateType.Running)
end

local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local lastSeat: BasePart? = nil
	humanoid.Seated:Connect(function(active, seatPart)
		if not active then
			local seat = lastSeat
			lastSeat = nil
			currentSeat = nil
			carSeat = nil
			unbindCarControls()
			-- a car that was impounded or despawned under the player is already gone
			if seat and seat.Parent then
				stepOut(character, humanoid, seat)
			end
			return
		end
		lastSeat = seatPart
		currentSeat = nil
		carSeat = nil
		local car = seatPart and seatPart.Parent
		if seatPart and car and CollectionService:HasTag(car, "Vehicle") then
			carSeat = seatPart
			if seatPart:IsA("VehicleSeat") then
				currentSeat = seatPart
				if car:GetAttribute("VehicleType") == "Plane" and car.PrimaryPart then
					PlanePhysics.takeControls(car, car.PrimaryPart, Config.Vehicles.Types.Plane)
				end
			end
			for _, thing in car:GetDescendants() do
				quiet(thing)
			end
			bindCarControls(currentSeat ~= nil, car:GetAttribute("VehicleType") :: string?)
		end
	end)
	humanoid.Died:Connect(unbindCarControls)
end

function VehicleController.init()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	-- (the ones the car passes on its way)
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if carSeat then
			quiet(prompt)
		end
	end)

	RunService.PreSimulation:Connect(function(dt)
		local car, chassis = VehicleController.getDrivenCar()
		local seat = currentSeat
		-- a flooded car belongs to the server until it's gone
		if not car or not chassis or not seat or car:GetAttribute("Sinking") then
			return
		end
		local tuning = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
		if tuning then
			tuning = VehiclePhysics.withParts(car, tuning)
		end
		if tuning and player:GetAttribute("HeavyCargo") and player:GetAttribute("HasCargo") then
			local heavy = RunRules.get("heavy")
			if heavy then
				tuning = VehiclePhysics.withLoad(tuning, heavy.Acceleration, heavy.Brake)
			end
		end
		-- while the boost the server granted lasts: a faster, punchier car
		local boostUntil = car:GetAttribute("BoostUntil")
		if tuning and typeof(boostUntil) == "number" and boostUntil > workspace:GetServerTimeNow() then
			local boosted = table.clone(tuning)
			boosted.MaxSpeed *= BOOST.SpeedMultiplier
			boosted.Acceleration *= BOOST.AccelMultiplier
			tuning = boosted
		end
		if tuning then
			-- an empty tank: the engine's dead, so no gas and no reverse (it still rolls and steers)
			local fuel = car:GetAttribute("Fuel")
			-- (or one shot to pieces by another player, until it starts again: PvpService)
			local empty = (typeof(fuel) == "number" and fuel <= 0) or car:GetAttribute("BrokenDown") == true
			-- (held on a race's grid until the off: RaceService)
			local held = car:GetAttribute("HoldUntil")
			VehiclePhysics.stepAny(car, chassis, tuning, {
				parked = typeof(held) == "number" and held > workspace:GetServerTimeNow(),
				throttle = if empty then 0 else seat.ThrottleFloat,
				steer = seat.SteerFloat,
				handbrake = handbrakeHeld,
				cut = empty,
				pitch = (if climbHeld then 1 else 0) - (if diveHeld then 1 else 0),
			}, dt)
		end
	end)
end

return VehicleController
