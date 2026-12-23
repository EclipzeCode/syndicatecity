--!strict
-- Stunts (Config.Stunts): ramps to jump, places to drift and speed traps, each with a target that
-- pays out once, your own best, and the best on this server (which its sign shows). The server
-- measures all of it from where the cars are.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Street = require(ReplicatedStorage.Shared.Street)
local Analytics = require(script.Parent.Parent.Analytics)
local StreetProps = require(script.Parent.Parent.Vehicles.StreetProps)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local VehicleService = require(script.Parent.VehicleService)

local CFG = Config.Stunts
local RAMP = CFG.Ramp
local INTERVAL = 0.05
local FEATS = { jump = "jumps", drift = "drifts", trap = "traps" }

local StuntService = {}

type Record = { name: string, value: number }
-- a car that's on its way over a ramp
type Flight = { stunt: Street.Stunt, foot: CFrame, since: number, air: number }
type Drift = { stunt: Street.Stunt, score: number, going: number, idle: number, told: number }
type Pass = { stunt: Street.Stunt, best: number }

local notice = Remotes.event("Notice")
local update = Remotes.event("StuntUpdate")
local records: { [string]: Record } = {}
local boards: { [string]: TextLabel } = {}
local feet: { [string]: CFrame } = {}
local flights: { [Model]: Flight } = {}
local drifts: { [Model]: Drift } = {}
local passes: { [Model]: Pass } = {}

local function paintBoard(stunt: Street.Stunt)
	local label = boards[stunt.key]
	local record = records[stunt.key]
	if label then
		label.Text = `Beat {Street.score(stunt.kind, stunt.target)}\n{if record then `{record.name}: {Street.score(stunt.kind, record.value)}` else "Nobody's tried it today"}`
	end
end

-- `player` managed `value` on a stunt.
function StuntService.score(player: Player, stunt: Street.Stunt, value: number)
	local data = PlayerDataService.get(player)
	if not data or value <= 0 then
		return
	end
	local street = data.street
	local best = street.stunts[stunt.key] or 0
	local record = records[stunt.key]
	if not record or value > record.value then
		records[stunt.key] = { name = player.DisplayName, value = value }
		paintBoard(stunt)
	end
	local text = Street.score(stunt.kind, value)
	if value > best then
		street.stunts[stunt.key] = value
	end
	if value >= stunt.target and not street.paid[stunt.key] then
		street.paid[stunt.key] = true
		EconomyService.grant(player, "dirty", CFG.Pay, "stunt")
		local done = 0
		for _, other in Street.Stunts do
			done += if other.kind == stunt.kind and street.paid[other.key] then 1 else 0
		end
		FeatService.reach(player, FEATS[stunt.kind], done)
		Analytics.event(player, "StuntBeaten", value, { stunt.key })
		notice:FireClient(player, "stuntPay", `{stunt.name}: {text}. That beats it, and it's worth ${CFG.Pay}.`)
	elseif value > best then
		notice:FireClient(player, "stunt", `{stunt.name}: {text}. Your best yet{if value < stunt.target then `; {Street.score(stunt.kind, stunt.target)} beats it` else ""}.`)
	else
		notice:FireClient(player, "stunt", `{stunt.name}: {text}. Your best is {Street.score(stunt.kind, best)}.`)
	end
end

local rayParams = RaycastParams.new()
rayParams.RespectCanCollide = true
rayParams.CollisionGroup = "WheelRay"

local function clearance(car: Model, chassis: BasePart): number
	rayParams.FilterDescendantsInstances = { car }
	local hit = workspace:Raycast(chassis.Position, Vector3.new(0, -60, 0), rayParams)
	return if hit then hit.Distance - chassis.Size.Y / 2 else 60
end

local function jump(player: Player, car: Model, chassis: BasePart, dt: number)
	local flight = flights[car]
	if not flight then
		for _, stunt in Street.Stunts do
			local foot = feet[stunt.key]
			if stunt.kind == "jump" and foot then
				local rel = foot:PointToObjectSpace(chassis.Position)
				if math.abs(rel.X) < RAMP.Width / 2 + 1 and rel.Z < -RAMP.Length * 0.4 and rel.Z > -RAMP.Length - 2 and rel.Y > 2 and chassis.AssemblyLinearVelocity:Dot(foot.LookVector) > 25 then
					flights[car] = { stunt = stunt, foot = foot, since = os.clock(), air = 0 }
				end
			end
		end
		return
	end
	local rel = flight.foot:PointToObjectSpace(chassis.Position)
	local past = -rel.Z - RAMP.Length
	local up = clearance(car, chassis) > (Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string] :: any).RideHeight + 1.2
	if past > 0 and up then
		flight.air += dt
	elseif (past > 6 and not up) or os.clock() - flight.since > 7 then
		flights[car] = nil
		if flight.air > 0.2 and past > 6 then
			StuntService.score(player, flight.stunt, Street.feet(past))
		end
	end
end

local function endDrift(player: Player, car: Model)
	local drift = drifts[car]
	drifts[car] = nil
	if drift then
		update:FireClient(player, nil)
		if drift.score >= 60 then
			StuntService.score(player, drift.stunt, math.floor(drift.score / 10) * 10)
		end
	end
end

local function slide(player: Player, car: Model, chassis: BasePart, dt: number)
	local at: Street.Stunt? = nil
	for i, stunt in Street.Stunts do
		local zone = stunt.kind == "drift" and ((stunt.at - chassis.Position) * Vector3.new(1, 0, 1)).Magnitude < 72
		if zone and math.abs(stunt.at.Y - chassis.Position.Y) < 16 then
			at = Street.Stunts[i]
		end
	end
	local drift = drifts[car]
	if not at then
		if drift then
			endDrift(player, car)
		end
		return
	end
	local velocity = chassis.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local look = (chassis.CFrame.LookVector * Vector3.new(1, 0, 1))
	local angle = if velocity.Magnitude > 1 and look.Magnitude > 0.2 then math.deg(math.acos(math.clamp(velocity.Unit:Dot(look.Unit), -1, 1))) else 0
	local worth = Street.driftScore(angle, velocity.Magnitude, if drift then drift.going else 0, dt)
	if worth <= 0 then
		if drift then
			drift.idle += dt
			if drift.idle > CFG.Drift.Hold then
				endDrift(player, car)
			end
		end
		return
	end
	local on: Drift = drift or { stunt = at, score = 0, going = 0, idle = 0, told = 0 }
	drifts[car] = on
	on.score += worth
	on.going += dt
	on.idle = 0
	if os.clock() - on.told > 0.2 then
		on.told = os.clock()
		update:FireClient(player, math.floor(on.score / 10) * 10)
	end
end

local function clock(player: Player, car: Model, chassis: BasePart)
	local speed = (chassis.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	local pass = passes[car]
	for _, stunt in Street.Stunts do
		if stunt.kind == "trap" and ((stunt.at - chassis.Position) * Vector3.new(1, 0, 1)).Magnitude < CFG.Trap.Reach and math.abs(stunt.at.Y - chassis.Position.Y) < 14 then
			-- (nothing on the road goes faster than this)
			local tuning: any = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
			speed = math.min(speed, tuning.MaxSpeed * 1.65)
			if pass then
				pass.best = math.max(pass.best, speed)
			else
				passes[car] = { stunt = stunt, best = speed }
			end
			return
		end
	end
	if pass then
		passes[car] = nil
		if Street.mph(pass.best) >= CFG.Trap.MinSpeed then
			StuntService.score(player, pass.stunt, Street.mph(pass.best))
		end
	end
end

local function step(dt: number)
	for _, instance in CollectionService:GetTagged("Vehicle") do
		local car = instance :: Model
		local chassis = car.PrimaryPart
		local player = chassis and VehicleService.getDriver(car)
		local tuning: any = Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
		if chassis and player and tuning and not tuning.Kind and not player:GetAttribute("Arena") then
			jump(player, car, chassis, dt)
			slide(player, car, chassis, dt)
			clock(player, car, chassis)
		elseif flights[car] or passes[car] or drifts[car] then
			flights[car], passes[car], drifts[car] = nil, nil, nil
		end
	end
end

export type StuntView = { key: string, kind: string, name: string, at: Vector3, target: number, best: number?, record: Record?, beaten: boolean }
function StuntService.view(player: Player): { StuntView }
	local data = PlayerDataService.get(player)
	local list = {}
	for _, stunt in Street.Stunts do
		table.insert(list, {
			key = stunt.key,
			kind = stunt.kind,
			name = stunt.name,
			at = stunt.at,
			target = stunt.target,
			best = if data then data.street.stunts[stunt.key] else nil,
			record = records[stunt.key],
			beaten = data ~= nil and data.street.paid[stunt.key] == true,
		})
	end
	return list
end

function StuntService.init()
	if not CFG.Enabled then
		return
	end
	for _, entry in CFG.Jumps do
		local foot = StreetProps.jump(entry.At, entry.Direction)
		feet[`jump:{entry.Id}`] = foot
		local _, label = StreetProps.sign(foot * CFrame.new(RAMP.Track / 2 + 9, 0, 34) * CFrame.Angles(0, math.rad(200), 0), entry.Name, StreetProps.Orange)
		boards[`jump:{entry.Id}`] = label
	end
	for _, entry in CFG.Drifts do
		if entry.Pit then
			StreetProps.pit(entry.At, entry.Radius)
		end
		local side = StreetProps.ground(entry.At + Vector3.new(0, 0, -entry.Radius - 14))
		local _, label = StreetProps.sign(CFrame.lookAlong(side, Vector3.zAxis), entry.Name, Color3.fromRGB(255, 92, 150))
		boards[`drift:{entry.Id}`] = label
	end
	for _, entry in CFG.Traps do
		local way = CFrame.lookAlong(entry.At, entry.Direction)
		local spot = StreetProps.ground((way * CFrame.new(31, 0, -8)).Position)
		StreetProps.trap(CFrame.lookAt(spot, Vector3.new(entry.At.X, spot.Y, entry.At.Z) - way.LookVector * 40))
	end
	for _, stunt in Street.Stunts do
		paintBoard(stunt)
	end
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= INTERVAL then
			step(elapsed)
			elapsed = 0
		end
	end)
	CollectionService:GetInstanceRemovedSignal("Vehicle"):Connect(function(car)
		flights[car :: Model], passes[car :: Model], drifts[car :: Model] = nil, nil, nil
	end)
end

-- Studio test hook: where a jump's ramp starts, facing the way it's taken.
function StuntService.debugFoot(key: string): CFrame?
	return feet[key]
end

return StuntService
