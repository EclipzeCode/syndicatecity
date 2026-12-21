--!strict
-- Shooting from a passenger seat (Config.Partners.SeatShooting): who may, and where the shots come
-- from. Only for a player riding in their partner's car (PartnerService sets the PartnerId
-- attribute), so a stranger who hops in can't bring the police down on the driver.
--
-- Shared, so the client shows what the server will allow.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local SeatShooting = {}

local SEAT = Config.Weapons.Pistol.Seat

-- The seat the player can shoot from, and its car, if they're in one.
function SeatShooting.seatOf(player: Player): (BasePart?, Model?)
	if not Config.Partners.Enabled or not Config.Partners.SeatShooting then
		return nil, nil
	end
	local mate = player:GetAttribute("PartnerId")
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local car = seat and seat.Parent
	if mate == nil or not seat or (seat.Name ~= "PassengerSeat" and seat.Name ~= "RearSeat") or not car or not car:IsA("Model") or not car.PrimaryPart then
		return nil, nil
	end
	if car:GetAttribute("OwnerUserId") ~= mate then
		return nil, nil
	end
	return seat, car
end

-- How far the player leans out of their window to shoot, from the seat, in its car's space.
function SeatShooting.lean(seat: BasePart, car: Model): Vector3
	local chassis = car.PrimaryPart :: BasePart
	local at = chassis.CFrame:PointToObjectSpace(seat.Position)
	local side = if at.X < 0 then -1 else 1
	return Vector3.new(side * math.max(0, chassis.Size.X / 2 + SEAT.LeanOut - math.abs(at.X)), SEAT.LeanUp, 0)
end

-- Where shots leave from: beside the window, at the shoulder of someone leaning out of it.
function SeatShooting.origin(seat: BasePart, car: Model): Vector3
	local chassis = car.PrimaryPart :: BasePart
	local at = chassis.CFrame:PointToObjectSpace(seat.Position)
	return chassis.CFrame:PointToWorldSpace(at + SeatShooting.lean(seat, car) + Vector3.new(0, SEAT.Shoulder, 0))
end

-- What a shot doesn't hit: the shooter, the car they're in and everyone in it.
function SeatShooting.ignored(character: Model, car: Model): { Instance }
	local ignore: { Instance } = { character, car }
	for _, seat in car:GetChildren() do
		if seat:IsA("Seat") or seat:IsA("VehicleSeat") then
			local occupant = seat.Occupant
			if occupant and occupant.Parent then
				table.insert(ignore, occupant.Parent)
			end
		end
	end
	return ignore
end

-- How far off a shot can go, in degrees: steady when parked, worse the faster the car's going.
function SeatShooting.spread(speed: number): number
	return SEAT.Spread + SEAT.MovingSpread * math.clamp(speed / SEAT.FullSpeed, 0, 1)
end

-- `direction` sent off by up to `degrees`, evenly over the circle that makes.
function SeatShooting.scatter(direction: Vector3, degrees: number, rng: Random): Vector3
	local off = math.rad(degrees) * math.sqrt(rng:NextNumber())
	local frame = CFrame.lookAlong(Vector3.zero, direction) * CFrame.Angles(0, 0, rng:NextNumber() * math.pi * 2) * CFrame.Angles(off, 0, 0)
	return frame.LookVector * direction.Magnitude
end

return SeatShooting
