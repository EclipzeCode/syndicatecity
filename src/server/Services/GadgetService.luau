--!strict
-- What a driver can let go from the wheel (Config.Pvp.Gadgets; bought on the black market): a strip
-- of spikes across the lane behind them, or an EMP that charges for a moment and then stalls the
-- cars around it. Both have a way out: off-road tires roll over spikes, and the EMP's ring gives
-- everyone time to drive clear.
--
-- They catch the police after the driver, a syndicate's hunters, and players the driver could shoot
-- at (PvpService.canHurt). Anyone else drives on as if there was nothing there.
--
-- For the clients: the player attributes Spikes and Emps (how many they have on them), the car
-- attributes Flat (VehiclePhysics slows it) and EmpAt (server time it goes off), and the "Gadget"
-- event when a car's caught.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local PvpService = require(script.Parent.PvpService)
local RetaliationService = require(script.Parent.RetaliationService)
local VehicleService = require(script.Parent.VehicleService)

local CFG = Config.Pvp.Gadgets
local TICK = 0.1

local GadgetService = {}

local gadget = Remotes.event("Gadget")
local notice = Remotes.event("Notice")

export type Strip = { owner: Player, model: Model, at: CFrame, untilTime: number, left: number, caught: { [Model]: boolean } }
-- others whose cars spikes and an EMP should catch (RookService): whether one was within `reach`
local catchers: { (player: Player, position: Vector3, reach: number) -> boolean } = {}
local strips: { Strip } = {}
local charging: { [Model]: { owner: Player, at: number } } = {}
local lastUsed: { [Player]: number } = {}
-- spikes that come with the job (PatrolService): used before any of their own
local issued: { [Player]: number } = {}
-- when each car's tires are good again
local flats: { [Model]: number } = {}
-- where each car was at the last look, to catch one that crossed a strip in between
local before: { [Model]: Vector3 } = {}

-- Whether going from one point to the other crosses a strip `width` wide lying across `at`, for a car
-- that reaches `half` studs in front of its middle and behind it.
function GadgetService.crosses(at: CFrame, width: number, from: Vector3, to: Vector3, half: number): boolean
	local a, b = at:PointToObjectSpace(from), at:PointToObjectSpace(to)
	if math.abs(b.Y) > 9 or math.min(a.Z, b.Z) - half > 0 or math.max(a.Z, b.Z) + half < 0 then
		return false
	end
	-- (where it was when its middle went over)
	local along = b.Z - a.Z
	local t = if math.abs(along) > 0.01 then math.clamp(-a.Z / along, 0, 1) else 1
	return math.abs(a.X + (b.X - a.X) * t) <= width / 2 + 2
end

local function catchOthers(player: Player, position: Vector3, reach: number): boolean
	for _, catcher in catchers do
		if catcher(player, position, reach) then
			return true
		end
	end
	return false
end

function GadgetService.onCaught(catcher: (player: Player, position: Vector3, reach: number) -> boolean)
	table.insert(catchers, catcher)
end

local function show(player: Player)
	local data = PlayerDataService.get(player)
	player:SetAttribute("Spikes", if issued[player] then issued[player] elseif data then data.inventory.spikes else nil)
	player:SetAttribute("Emps", if data then data.inventory.emp else nil)
end

-- Gives an officer their strips for the shift (0: it's over).
function GadgetService.issue(player: Player, count: number)
	issued[player] = if count > 0 then count else nil
	show(player)
end

local function spend(player: Player, item: string): boolean
	if item == "spikes" and issued[player] then
		if issued[player] < 1 then
			return false
		end
		issued[player] -= 1
		show(player)
		return true
	end
	local data = PlayerDataService.get(player)
	local left = if data then data.inventory[item] or 0 else 0
	if not data or left < 1 then
		return false
	end
	data.inventory[item] = if left > 1 then left - 1 else nil
	show(player)
	Analytics.event(player, "ItemUsed", 1, { item })
	return true
end

-- The players in the car who the owner could hurt: the driver first.
local function targetIn(owner: Player, car: Model): Player?
	-- (an officer's catch whoever's wanted, and nobody else)
	local officer = owner:GetAttribute("OnDuty") ~= nil
	local found: Player? = nil
	for _, seat in car:GetChildren() do
		local occupant = if seat:IsA("Seat") or seat:IsA("VehicleSeat") then seat.Occupant else nil
		local rider = occupant and Players:GetPlayerFromCharacter(occupant.Parent :: Model)
		if rider and (not found or seat:IsA("VehicleSeat")) and (if officer then rider ~= owner and HeatService.isWanted(rider) else PvpService.canHurt(owner, rider)) then
			found = rider
		end
	end
	return found
end

-- Everyone in the owner's car, for whom the police are after.
local function crewOf(owner: Player, car: Model?): { Player }
	local crew = { owner }
	for _, seat in if car then car:GetChildren() else {} do
		local occupant = if seat:IsA("Seat") or seat:IsA("VehicleSeat") then seat.Occupant else nil
		local rider = occupant and Players:GetPlayerFromCharacter(occupant.Parent :: Model)
		if rider and rider ~= owner then
			table.insert(crew, rider)
		end
	end
	return crew
end

---------------------------------------------------------------------------------------------------
-- Spikes
---------------------------------------------------------------------------------------------------

local function stripModel(at: CFrame): Model
	local width = CFG.Spikes.Width
	local model = Instance.new("Model")
	model.Name = "SpikeStrip"
	local function part(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, wedge: boolean?): BasePart
		local p: BasePart = if wedge then Instance.new("WedgePart") else Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.Size = size
		p.CFrame = at * offset
		p.Color = color
		p.Material = material
		p.Parent = model
		return p
	end
	model.PrimaryPart = part(Vector3.new(width, 0.16, 1.7), CFrame.new(0, 0.08, 0), Color3.fromRGB(38, 40, 48), Enum.Material.SmoothPlastic)
	for _, side in { -1, 1 } do
		part(Vector3.new(0.9, 0.24, 1.9), CFrame.new(side * (width / 2 + 0.45), 0.12, 0), Color3.fromRGB(255, 176, 48), Enum.Material.SmoothPlastic)
	end
	local count = math.floor(width / 1.25)
	for i = 1, count do
		local x = (i - (count + 1) / 2) * 1.25
		for _, side in { -1, 1 } do
			part(Vector3.new(0.2, 0.62, 0.42), CFrame.new(x, 0.47, side * 0.42) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0), Color3.fromRGB(206, 210, 220), Enum.Material.Metal, true)
		end
	end
	model.Parent = workspace
	return model
end

local function layStrip(player: Player, car: Model): (boolean, string?)
	local chassis = car.PrimaryPart :: BasePart
	local tuning = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
	local look = chassis.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.3 then
		return false, "Not like this"
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local vehicles = workspace:FindFirstChild("Vehicles")
	params.FilterDescendantsInstances = if vehicles then { vehicles, car } else { car }
	local behind = chassis.Position - look.Unit * (tuning.Size.Z / 2 + 3)
	local ground = workspace:Raycast(behind + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), params)
	if not ground or ground.Material == Enum.Material.Water then
		return false, "There's no ground to drop them on"
	elseif PvpService.isSafe(ground.Position) then
		return false, "Not around here"
	elseif not spend(player, "spikes") then
		return false, "You're out of spikes"
	end
	local flat = (look - ground.Normal * look:Dot(ground.Normal)).Unit
	local at = CFrame.lookAlong(ground.Position, flat, ground.Normal)
	local strip: Strip = {
		owner = player,
		model = stripModel(at),
		at = at,
		untilTime = os.clock() + CFG.Spikes.Seconds,
		left = CFG.Spikes.Catches,
		-- (never the car it came from)
		caught = { [car] = true },
	}
	table.insert(strips, strip)
	return true, nil
end

-- Bursts a car's tires, unless they're off-road or run-flat ones. Returns whether they went.
function GadgetService.flatten(car: Model): boolean
	local tires = car:GetAttribute("Tires")
	if tires == "offroad" or tires == "runflat" then
		return false
	end
	flats[car] = os.clock() + CFG.Spikes.FlatSeconds
	car:SetAttribute("Flat", true)
	gadget:FireAllClients("flat", car)
	return true
end

-- Puts new tires on a car (HandService). Returns whether it needed them.
function GadgetService.mend(car: Model): boolean
	local was = flats[car] ~= nil
	flats[car] = nil
	car:SetAttribute("Flat", nil)
	return was
end

local function playerCars(): { Model }
	local list = {}
	for _, player in Players:GetPlayers() do
		local car = VehicleService.getOccupiedCar(player)
		local tuning = car and Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
		if car and car.PrimaryPart and tuning and not tuning.Kind and not table.find(list, car) then
			table.insert(list, car)
		end
	end
	return list
end

local function updateStrips(now: number, cars: { Model })
	for i = #strips, 1, -1 do
		local strip = strips[i]
		if now >= strip.untilTime or strip.left <= 0 or strip.owner.Parent ~= Players then
			strip.model:Destroy()
			table.remove(strips, i)
			continue
		end
		for _, car in cars do
			local chassis = car.PrimaryPart
			if strip.caught[car] or not chassis or strip.left <= 0 then
				continue
			end
			local size = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string].Size
			if GadgetService.crosses(strip.at, CFG.Spikes.Width, before[car] or chassis.Position, chassis.Position, size.Z / 2) then
				local target = targetIn(strip.owner, car)
				if target then
					strip.caught[car] = true
					if not strip.owner:GetAttribute("OnDuty") then
						PvpService.provoke(strip.owner, target)
					end
					if GadgetService.flatten(car) then
						strip.left -= 1
						notice:FireClient(target, "spiked", `{strip.owner.DisplayName}'s spikes got your tires. They'll hold up again in a moment.`)
						notice:FireClient(strip.owner, "gadgetHit", `{target.DisplayName} drove over your spikes.`)
					end
				end
			end
		end
		if strip.left > 0 then
			local crew = crewOf(strip.owner, VehicleService.getOccupiedCar(strip.owner))
			if PoliceService.spike(crew, strip.at.Position, CFG.Spikes.Width / 2 + 3) or RetaliationService.disable(crew, strip.at.Position, CFG.Spikes.Width / 2 + 3) or catchOthers(strip.owner, strip.at.Position, CFG.Spikes.Width / 2 + 3) then
				strip.left -= 1
			end
		end
	end
	table.clear(before)
	for _, car in cars do
		before[car] = (car.PrimaryPart :: BasePart).Position
	end
	for car, untilTime in flats do
		if not car.Parent then
			flats[car] = nil
		elseif now >= untilTime then
			flats[car] = nil
			car:SetAttribute("Flat", nil)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- The EMP
---------------------------------------------------------------------------------------------------

local function charge(player: Player, car: Model): (boolean, string?)
	if PvpService.isSafe((car.PrimaryPart :: BasePart).Position) then
		return false, "Not around here"
	elseif charging[car] then
		return false, nil
	elseif not spend(player, "emp") then
		return false, "You haven't got an EMP"
	end
	charging[car] = { owner = player, at = os.clock() + CFG.Emp.ChargeSeconds }
	car:SetAttribute("EmpAt", workspace:GetServerTimeNow() + CFG.Emp.ChargeSeconds)
	return true, nil
end

local function goOff(owner: Player, car: Model, cars: { Model })
	local center = (car.PrimaryPart :: BasePart).Position
	local stalled = 0
	for _, other in cars do
		local chassis = other.PrimaryPart
		local target = if other ~= car and chassis and (chassis.Position - center).Magnitude <= CFG.Emp.Radius then targetIn(owner, other) else nil
		if target then
			PvpService.provoke(owner, target)
			PvpService.stall(other, CFG.Emp.StallSeconds)
			gadget:FireAllClients("stalled", other)
			notice:FireClient(target, "stalled", `{owner.DisplayName}'s EMP cut your engine. It'll start again in a moment.`)
			stalled += 1
		end
	end
	local crew = crewOf(owner, car)
	for _ = 1, CFG.Emp.Police do
		local cop = PoliceService.spike(crew, center, CFG.Emp.Radius)
		if not cop then
			break
		end
		gadget:FireAllClients("stalled", cop)
		stalled += 1
	end
	if RetaliationService.disable(crew, center, CFG.Emp.Radius) or catchOthers(owner, center, CFG.Emp.Radius) then
		stalled += 1
	end
	if owner.Parent == Players then
		notice:FireClient(owner, "gadgetHit", if stalled == 0 then "The EMP caught nobody." elseif stalled == 1 then "The EMP stalled one car." else `The EMP stalled {stalled} cars.`)
	end
end

local function updateEmps(now: number, cars: { Model })
	for car, state in charging do
		if not car.Parent or not car.PrimaryPart then
			charging[car] = nil
		elseif now >= state.at then
			charging[car] = nil
			car:SetAttribute("EmpAt", nil)
			goOff(state.owner, car, cars)
		end
	end
end

---------------------------------------------------------------------------------------------------

-- The driver lets one go. Returns whether they did, and why not.
function GadgetService.use(player: Player, kind: unknown): (boolean, string?)
	if not Config.Pvp.Enabled or (kind ~= "spikes" and kind ~= "emp") or player:GetAttribute("Jailed") then
		return false, nil
	end
	local car = VehicleService.getOccupiedCar(player)
	local tuning = car and Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
	if not car or not car.PrimaryPart or not tuning or tuning.Kind or VehicleService.getDriver(car) ~= player then
		return false, nil
	end
	local now = os.clock()
	if now - (lastUsed[player] or -math.huge) < CFG.Cooldown then
		return false, "Give it a second"
	end
	local ok, why
	if kind == "spikes" then
		ok, why = layStrip(player, car)
	else
		ok, why = charge(player, car)
	end
	if ok then
		lastUsed[player] = now
	end
	return ok, why
end

local function tick()
	local now = os.clock()
	if #strips > 0 or next(charging) or next(flats) then
		local cars = playerCars()
		updateEmps(now, cars)
		updateStrips(now, cars)
	end
end

function GadgetService.init()
	gadget.OnServerEvent:Connect(function(player, kind: unknown)
		local ok, why = GadgetService.use(player, kind)
		if not ok and why then
			Remotes.event("PvpUpdate"):FireClient(player, "gadget", why)
		end
	end)
	PlayerDataService.onLeft(function(player)
		lastUsed[player], issued[player] = nil, nil
	end)
	task.spawn(function()
		local shown = 0
		while true do
			shown += task.wait(TICK)
			local ok, err = pcall(tick)
			if not ok then
				warn("[GadgetService]", err)
			end
			if shown > 1 then
				shown = 0
				for _, player in Players:GetPlayers() do
					show(player)
				end
			end
		end
	end)
end

-- No rest needed before the next, and nothing left lying about. Tests only.
function GadgetService.debugReset(player: Player?)
	if player then
		lastUsed[player] = nil
		return
	end
	for _, strip in strips do
		strip.model:Destroy()
	end
	table.clear(strips)
end

function GadgetService.debugStrips(): { Strip }
	return strips
end

return GadgetService
