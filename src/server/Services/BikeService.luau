--!strict
-- Motorcycles (Config.Vehicles.Types, Class "bike"): whoever's on one holds the bars and has their
-- feet on the pegs, and a hard enough knock throws them off to tumble down the road (ImpactService's
-- knockdown: cartoonish, a little damage). VehicleService and CarFactory do the rest.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CarFactory = require(script.Parent.Parent.Vehicles.CarFactory)
local ImpactService = require(script.Parent.ImpactService)
local VehicleService = require(script.Parent.VehicleService)

local BikeService = {}

local CHAINS = { LeftHand = "LeftUpperArm", RightHand = "RightUpperArm", LeftFoot = "LeftUpperLeg", RightFoot = "RightUpperLeg" }

local function tuningOf(car: Instance): any
	return Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
end

local function isBike(car: Instance): boolean
	local tuning = tuningOf(car)
	return tuning ~= nil and tuning.Class == "bike"
end

local function hold(seat: BasePart, who: string)
	local lean = seat.Parent and seat.Parent:FindFirstChild("Lean")
	local held: { Instance } = {}
	local function changed()
		for _, control in held do
			control:Destroy()
		end
		table.clear(held)
		local humanoid = (seat :: any).Occupant :: Humanoid?
		local character = humanoid and humanoid.Parent
		if not humanoid or not character or not lean then
			return
		end
		for limb, root in CHAINS do
			local tip, start, to = character:FindFirstChild(limb), character:FindFirstChild(root), lean:FindFirstChild(who .. limb)
			if tip and start and to then
				local control = Instance.new("IKControl")
				control.Name = "Ride" .. limb
				control.Type = Enum.IKControlType.Position
				control.ChainRoot = start
				control.EndEffector = tip
				control.Target = to
				control.SmoothTime = 0.05
				control.Parent = humanoid
				table.insert(held, control)
			end
		end
	end
	seat:GetPropertyChangedSignal("Occupant" :: any):Connect(changed)
	changed()
	-- (gone with the bike, if it goes from under them)
	seat.Destroying:Connect(function()
		for _, control in held do
			control:Destroy()
		end
	end)
end

local function setUp(car: Instance)
	if not isBike(car) then
		return
	end
	for name, who in { DriverSeat = "Driver", PassengerSeat = "Passenger" } do
		local seat = car:FindFirstChild(name)
		if seat and seat:IsA("BasePart") then
			hold(seat, who)
		end
	end
end

-- Throws everyone off, the way the bike was going.
function BikeService.throw(car: Model, velocity: Vector3)
	for _, name in { "DriverSeat", "PassengerSeat" } do
		local seat = car:FindFirstChild(name) :: any
		local humanoid = seat and seat.Occupant :: Humanoid?
		local player = humanoid and game:GetService("Players"):GetPlayerFromCharacter(humanoid.Parent)
		if humanoid and player then
			task.spawn(function()
				humanoid.Sit = false
				for _ = 1, 20 do
					task.wait(0.05)
					if not humanoid.SeatPart then
						break
					end
				end
				-- (their own game puts them down beside it first)
				task.wait(0.15)
				if car.Parent and car.PrimaryPart then
					ImpactService.knockDown(player, car, velocity)
				end
			end)
		end
	end
end

function BikeService.init()
	CollectionService:GetInstanceAddedSignal("Vehicle"):Connect(setUp)
	for _, car in CollectionService:GetTagged("Vehicle") do
		setUp(car)
	end
	VehicleService.onKnock(function(_, car, change, before)
		if isBike(car) and change >= tuningOf(car).ThrowSpeed then
			BikeService.throw(car, before)
		end
	end)
end

return BikeService
