--!strict
-- The rules of a heist (Config.Heist), apart from the world: what it pays and how it's split, when
-- the next call comes, who notices a crate going by, and where the buyer waits. HeistService runs
-- it; the tests check these on their own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Payments = require(script.Parent.Payments)
local Progression = require(script.Parent.Progression)

local CFG = Config.Heist

local Heists = {}

-- What the whole crew makes for `crates` delivered.
function Heists.total(crates: number): number
	return math.max(0, math.floor(crates)) * CFG.PayPerCrate
end

-- Each one's share of `crates`, split evenly between `crewSize` people (the host included), with
-- the buyer's extra if they came away `quiet`ly.
function Heists.share(crates: number, crewSize: number, quiet: boolean?): number
	local total = Heists.total(crates) * (if quiet then 1 + CFG.QuietShare else 1)
	return Payments.round(total / math.max(1, crewSize))
end

-- What a rider can be, in the order they're handed out to a new crew.
Heists.Roles = { "muscle", "lookout", "talker" }

-- How many crates the getaway takes.
function Heists.capacity(vehicle: string): number
	local small = { car = CFG.Plan.CarCrates, plane = CFG.Plan.PlaneCrates } :: { [string]: number }
	return math.min(small[vehicle] or CFG.Crates, CFG.Crates)
end

-- The heist after `last` (a name in Config.Heist.Sites): the next in turn, or with none before it,
-- whichever `roll` in [0, 1) picks.
function Heists.nextSite(last: string?, roll: number): string
	local sites = CFG.Sites
	local at = if last then table.find(sites, last) else nil
	if at then
		return sites[at % #sites + 1]
	end
	return sites[math.clamp(math.floor(roll * #sites) + 1, 1, #sites)]
end

-- What the help on a plan costs.
function Heists.helpPrice(cop: boolean, lookout: boolean): number
	return (if cop then CFG.Plan.CopPrice else 0) + (if lookout then CFG.Plan.LookoutPrice else 0)
end

-- `player` takes `role` (role -> who has it), swapping with whoever had it.
function Heists.assign(roles: { [string]: any }, player: any, role: string)
	local had = nil
	for name, who in roles do
		if who == player then
			had = name
		end
	end
	local other = roles[role]
	if had then
		roles[had] = nil
	end
	roles[role] = player
	if had and other ~= nil and other ~= player then
		roles[had] = other
	end
end

-- How good a way round is: how far its length is from the middle of what's allowed, or nil if it's
-- too short a detour to matter or too long to be worth it.
function Heists.detour(direct: number, around: number): number?
	local ratio = around / math.max(1, direct)
	if ratio < CFG.Plan.DetourMin or ratio > CFG.Plan.DetourMax then
		return nil
	end
	return math.abs(ratio - (CFG.Plan.DetourMin + CFG.Plan.DetourMax) / 2)
end

-- Seconds of play until the next call (`roll` in [0, 1)).
function Heists.nextCall(roll: number): number
	local low, high = CFG.CallMinutes[1], CFG.CallMinutes[2]
	return (low + (high - low) * roll) * 60
end

-- Why a host can't be called right now, or nil if they can.
function Heists.whyNot(rankId: string?, crewSize: number, busy: boolean): string?
	if not CFG.Enabled then
		return "off"
	elseif not Progression.atLeast(rankId, CFG.Rank) then
		return "rank"
	elseif crewSize < CFG.MinCrew then
		return "crew"
	elseif busy then
		return "busy"
	end
	return nil
end

-- Whether something at `eye` (looking along its LookVector) sees `point`, within `range` and
-- `fieldOfView` degrees. (Line of sight is the caller's.)
function Heists.inView(eye: CFrame, point: Vector3, range: number, fieldOfView: number): boolean
	local offset = point - eye.Position
	local distance = offset.Magnitude
	if distance > range then
		return false
	elseif distance < 1 then
		return true
	end
	return eye.LookVector:Dot(offset / distance) >= math.cos(math.rad(fieldOfView / 2))
end

-- Whether a guard sees a crate at `point`: never while the crew has cover.
function Heists.guardSees(eye: CFrame, point: Vector3, covered: boolean): boolean
	return not covered and Heists.inView(eye, point, CFG.GuardSight, CFG.GuardFieldOfView)
end

-- Whether a working camera sees a crate at `point` (cover or not).
function Heists.cameraSees(eye: CFrame, point: Vector3, working: boolean): boolean
	return working and Heists.inView(eye, point, CFG.CameraRange, CFG.CameraFieldOfView)
end

-- How hot the getaway starts.
function Heists.heat(alarm: boolean): number
	return if alarm then CFG.Heat.Loud else CFG.Heat.Quiet
end

-- A buyer for the goods: one of `dropoffs` (name -> position) at least BuyerDistance from `site`,
-- picked with `roll` in [0, 1); the farthest there is if none are that far.
function Heists.buyer(dropoffs: { [string]: Vector3 }, site: Vector3, roll: number): string?
	local far, farthest, best = {}, nil, -1
	for name, position in dropoffs do
		local distance = Vector2.new(position.X - site.X, position.Z - site.Z).Magnitude
		if distance >= CFG.BuyerDistance then
			table.insert(far, name)
		end
		if distance > best then
			farthest, best = name, distance
		end
	end
	if #far == 0 then
		return farthest
	end
	-- (sorted, so the same roll picks the same buyer)
	table.sort(far)
	return far[math.clamp(math.floor(roll * #far) + 1, 1, #far)]
end

return Heists
