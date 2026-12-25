--!nocheck
-- Gives every parked and display car on the map the car models in use now (ServerStorage.Assets.Vehicles),
-- where it stands and in its own paint, without building the map again. Run it after importing vehicles:
--
--   require(game.ServerStorage.Tools.ParkedCars).refresh()

local ServerStorage = game:GetService("ServerStorage")

local ParkedCars = {}

-- What was built before cars said what they are (their "Car" attribute): by the size of the body.
local BODIES = {
	{ "Sedan", Vector3.new(8.35, 5.8, 15.1) },
	{ "Van", Vector3.new(9.35, 7.8, 17.05) },
	{ "Kestrel", Vector3.new(9.23, 4.15, 15.5) },
	{ "Seraph", Vector3.new(8.69, 4.35, 16.5) },
	{ "Voltaic", Vector3.new(9.46, 4.05, 16.1) },
}
-- not shown: things bought or earned for a car
local EXTRA = { "AeroWing", "Livery" }
-- what stops people and cars (the rest is trim, inside those or lying on them)
local SOLID = { Body = true, Windows = true }

function ParkedCars.kindOf(car: Model): string?
	local named = car:GetAttribute("Car")
	if named then
		return named
	elseif car:FindFirstChild("SirenRed") or car:FindFirstChild("PoliceNavy") then
		return "Police"
	end
	local body = car:FindFirstChild("Body")
	local best, off = nil, 1
	for _, def in body and BODIES or {} do
		local d = (body.Size - def[2]).Magnitude
		if d < off then
			best, off = def[1], d
		end
	end
	return best
end

-- How far a car's lowest point is below its middle.
local function foot(car: Model): number
	local pivot, low = car:GetPivot(), 0
	for _, p in car:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Blocker" then
			low = math.min(low, pivot:PointToObjectSpace(p.Position).Y - p.Size.Y / 2)
		end
	end
	return -low
end

-- A parked car, its wheels on `floor` and its front to -Z.
function ParkedCars.make(kind: string, floor: CFrame, color: Color3): Model?
	local template = ServerStorage.Assets.Vehicles:FindFirstChild(kind)
	if not template then
		return nil
	end
	local car = template:Clone()
	car.Name = "DisplayCar"
	car:SetAttribute("Car", kind)
	for _, p in car:GetDescendants() do
		if p:IsA("BasePart") then
			for _, extra in EXTRA do
				if string.sub(p.Name, 1, #extra) == extra then
					p:Destroy()
				end
			end
			p.Anchored = true
			p.CanTouch = false
			p.CanCollide = SOLID[p.Name] == true
			p.CanQuery = p.CanCollide
			-- (the body's and the wheels' shadows are all there is to see)
			p.CastShadow = p.Name == "Body" or string.sub(p.Name, 1, 5) == "Wheel"
		end
	end
	if car:FindFirstChild("Body") and kind ~= "Police" then
		car.Body.Color = color
	end
	car:PivotTo(floor * CFrame.new(0, foot(car), 0))
	return car
end

-- `choose` (kind, car): another kind to put there instead.
function ParkedCars.refresh(root: Instance?, choose: ((string, Model) -> string?)?): string
	local old, count, odd = {}, {}, 0
	for i, d in (root or workspace.Map):GetDescendants() do
		if d:IsA("Model") and (d.Name == "DisplayCar" or d.Name == "OldCar") then
			table.insert(old, d)
		end
		if i % 20000 == 0 then
			task.wait()
		end
	end
	for i, was in old do
		local kind = ParkedCars.kindOf(was)
		if not kind then
			odd += 1
			continue
		end
		kind = choose and choose(kind, was) or kind
		local car = ParkedCars.make(kind, was:GetPivot() * CFrame.new(0, -foot(was), 0), was.Body.Color)
		if was.Name == "OldCar" then
			ParkedCars.age(car)
		end
		local blocker = was:FindFirstChild("Blocker")
		car.Parent = was.Parent
		if blocker then
			blocker.Parent = car
		end
		was:Destroy()
		count[kind] = (count[kind] or 0) + 1
		if i % 10 == 0 then
			task.wait()
		end
	end
	local text = {}
	for kind, n in count do
		table.insert(text, `{n} {kind}`)
	end
	table.sort(text)
	return `Parked cars: {table.concat(text, ", ")}{if odd > 0 then `; {odd} not recognized` else ""}`
end

-- A car nobody has driven in years: rusted trim and lamps gone dead.
function ParkedCars.age(car: Model)
	car.Name = "OldCar"
	for _, piece in car:GetDescendants() do
		if not piece:IsA("BasePart") then
			continue
		elseif piece.Name == "Body" then
			piece.Color = Color3.fromRGB(150, 128, 104)
		elseif string.find(piece.Name, "Chrome") or string.find(piece.Name, "Hub") then
			piece.Color = Color3.fromRGB(140, 112, 92)
		elseif string.find(piece.Name, "light") then
			piece.Material = Enum.Material.SmoothPlastic
			piece.Color = if string.find(piece.Name, "Tail") then Color3.fromRGB(110, 40, 38) else Color3.fromRGB(170, 164, 150)
		end
	end
end

return ParkedCars
