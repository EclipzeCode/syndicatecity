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
			ParkedCars.age(car, ParkedCars.seedAt(car:GetPivot()))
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

local rgb = Color3.fromRGB
local RUST = { rgb(142, 78, 44), rgb(124, 68, 42), rgb(156, 90, 50), rgb(112, 62, 44) }
-- what's left of the paint
local FADED = { rgb(120, 136, 138), rgb(150, 138, 108), rgb(104, 122, 104), rgb(96, 122, 142), rgb(112, 118, 134), rgb(158, 152, 138) }
local BLOCK = rgb(136, 132, 126)

-- A car nobody has driven in years, `seed` for which one: what paint is left has faded, rust has
-- eaten through it in patches (the body shop's camo wrap, cut for that car, in rust), the trim and the
-- rims have gone, the glass is grimy and the lamps are dead.
function ParkedCars.age(car: Model, seed: number?)
	local rng = Random.new(seed or 1)
	local kind = car:GetAttribute("Car")
	local rust, deep = RUST[rng:NextInteger(1, #RUST)], RUST[rng:NextInteger(1, #RUST)]:Lerp(Color3.new(), 0.3)
	car.Name = "OldCar"
	for _, piece in car:GetDescendants() do
		local name = piece.Name
		if not piece:IsA("BasePart") then
			continue
		elseif name == "Body" then
			piece.Color = FADED[rng:NextInteger(1, #FADED)]
			piece.Reflectance = 0
		elseif name == "Windows" then
			piece.Material, piece.Transparency, piece.Reflectance = Enum.Material.SmoothPlastic, 0, 0
			piece.Color = rgb(74, 78, 74)
		elseif string.find(name, "Chrome") or string.find(name, "Hub") or name == "Rim" then
			piece.Material, piece.Reflectance = Enum.Material.CorrodedMetal, 0
			piece.Color = deep:Lerp(rgb(150, 120, 100), 0.35)
		elseif string.find(name, "light") or name == "Amber" then
			piece.Material = Enum.Material.SmoothPlastic
			piece.Color = if string.find(name, "Tail") then rgb(96, 38, 36) else rgb(150, 144, 128)
			for _, light in piece:GetDescendants() do
				if light:IsA("Light") then
					light:Destroy()
				end
			end
		elseif name == "Plate" then
			piece.Color = rgb(150, 140, 116)
		end
	end
	local body, wraps = car:FindFirstChild("Body"), ServerStorage.Assets.Vehicles:FindFirstChild("Wraps")
	-- (every vehicle's parts, its wraps' too, are kept laid out round the same middle)
	local template = ServerStorage.Assets.Vehicles:FindFirstChild(kind)
	local center = body and template and template.Body.CFrame:Inverse()
	for suffix, color in { [""] = rust, B = deep } do
		local source = center and wraps and wraps:FindFirstChild(`{kind}Camo{suffix}`)
		if source then
			local patch = source:Clone()
			patch.Name = "RustPatch"
			patch.Material, patch.Color, patch.Reflectance, patch.Transparency = Enum.Material.CorrodedMetal, color, 0, 0
			patch.Anchored, patch.CanCollide, patch.CanTouch, patch.CanQuery, patch.CastShadow = true, false, false, false, false
			patch.CFrame = body.CFrame * center * source.CFrame
			patch.Parent = car
		end
	end
end

-- A stripped wreck on `floor` (its front to -Z): one of the cars people drive, rusted out, sitting low
-- with a wheel or two gone and that corner up on blocks. `seed` picks which car and what's gone.
local HULKS = { "Sedan", "Van", "Sedan", "Kestrel" }
function ParkedCars.wreck(parent: Instance, floor: CFrame, seed: number): Model?
	local rng = Random.new(seed)
	local kind = HULKS[seed % #HULKS + 1]
	local car = ParkedCars.make(kind, floor, Color3.new())
	if not car then
		return nil
	end
	ParkedCars.age(car, seed)
	car.Name = "RustyCar"
	-- the tires are flat
	local drop, corners = 0.35, { "FL", "FR", "RL", "RR" }
	local gone = { [corners[rng:NextInteger(1, 4)]] = true }
	if rng:NextNumber() < 0.5 then
		gone[corners[rng:NextInteger(1, 4)]] = true
	end
	car:PivotTo(CFrame.new(0, -drop, 0) * car:GetPivot())
	for _, corner in corners do
		local tire = car:FindFirstChild("Wheel" .. corner)
		if not tire then
			continue
		end
		if gone[corner] then
			local at = floor:PointToObjectSpace(tire.Position)
			local top = at.Y - tire.Size.Y * 0.12
			for _, name in { "Wheel", "Hubcap", "HubcapNut" } do
				local piece = car:FindFirstChild(name .. corner)
				if piece then
					piece:Destroy()
				end
			end
			for k = 0, 1 do -- two cinder blocks, one across the other
				local block = Instance.new("Part")
				block.Name = "Block"
				block.Anchored, block.CastShadow, block.CanTouch = true, false, false
				block.TopSurface, block.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
				block.Material = Enum.Material.Concrete
				block.Color = BLOCK
				block.Size = if k == 0 then Vector3.new(1.1, top / 2, 2) else Vector3.new(1.7, top / 2, 1.1)
				block.CFrame = floor * CFrame.new(at.X * 0.9, top * (0.25 + k / 2), at.Z)
				block.Parent = car
			end
		else
			-- (the body's down on its springs, not the wheels in the ground)
			local up = floor.Y + 0.03 - (tire.Position.Y - tire.Size.Y / 2)
			for _, name in { "Wheel", "Hubcap", "HubcapNut" } do
				local piece = car:FindFirstChild(name .. corner)
				if piece then
					piece.CFrame += Vector3.new(0, up, 0)
				end
			end
		end
	end
	car.Parent = parent
	return car
end

-- Puts a real wreck where each of the old made-up ones (and each stash's old car) stands on the map.
function ParkedCars.rust(root: Instance?): string
	local wrecks, old = {}, {}
	for i, d in (root or workspace.Map):GetDescendants() do
		if d:IsA("Model") and (d.Name == "SlackWreck" or d.Name == "RustyCar") then
			table.insert(wrecks, d)
		elseif d:IsA("Model") and d.Name == "OldCar" then
			table.insert(old, d)
		end
		if i % 20000 == 0 then
			task.wait()
		end
	end
	for _, was in wrecks do
		local at = was:GetAttribute("Floor") or was:GetPivot()
		local car = ParkedCars.wreck(was.Parent, at, ParkedCars.seedAt(at))
		if car then
			car:SetAttribute("Floor", at)
			was:Destroy()
		end
	end
	for _, was in old do
		local floor = was:GetPivot() * CFrame.new(0, -foot(was), 0)
		local car = ParkedCars.make(ParkedCars.kindOf(was) or "Sedan", floor, Color3.new())
		if car then
			ParkedCars.age(car, ParkedCars.seedAt(floor))
			car.Parent = was.Parent
			was:Destroy()
		end
	end
	return `{#wrecks} wrecks, {#old} old cars`
end

function ParkedCars.seedAt(at: CFrame): number
	return math.floor(math.abs(at.X) * 7 + math.abs(at.Z) * 5)
end

return ParkedCars
