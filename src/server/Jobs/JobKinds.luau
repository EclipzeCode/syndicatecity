--!strict
-- v0.4 job sizes, pure (no state) so ServerTests can check them directly. Every contract is one
-- kind (Config.Jobs.Kinds): a Courier's backpack, a Runner's car boot, a Hauler's van, a
-- Captain's boat or a Kingpin's plane drop. A kind needs its rank (Jobs/Progression), may need a
-- particular vehicle at the pickup, runs between its own points, and scales the tier's payout,
-- units, police risk and Street Rep.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Progression = require(script.Parent.Progression)

export type Kind = typeof(Config.Jobs.Kinds[1])

local JobKinds = {}

function JobKinds.get(id: string?): Kind?
	for _, kind in Config.Jobs.Kinds do
		if kind.Id == id then
			return kind
		end
	end
	return nil
end

-- A contract with no kind (from before v0.4) is a car job.
function JobKinds.of(id: string?): Kind
	return JobKinds.get(id) or (JobKinds.get("car") :: Kind)
end

-- Whether someone holding `rankId` may take jobs of kind `kindId`.
function JobKinds.allows(rankId: string?, kindId: string?): boolean
	return Progression.atLeast(rankId, JobKinds.of(kindId).Rank)
end

-- The kinds a rank can take, in order.
function JobKinds.forRank(rankId: string?): { Kind }
	local open = {}
	for _, kind in Config.Jobs.Kinds do
		if Progression.atLeast(rankId, kind.Rank) then
			table.insert(open, kind)
		end
	end
	return open
end

-- Whether the kind comes in tier `tierName`.
function JobKinds.hasTier(kind: Kind, tierName: string): boolean
	local tiers = (kind :: any).Tiers :: { string }?
	return tiers == nil or table.find(tiers, tierName) ~= nil
end

-- The vehicle type the contact loads the cargo into (nil: anything, even on foot).
function JobKinds.vehicle(kind: Kind): string?
	return (kind :: any).Vehicle
end

-- Which points a pickup or dropoff part belongs to: its Kind attribute, else "road".
function JobKinds.pointsOf(part: Instance): string
	local kind = part:GetAttribute("Kind")
	return if typeof(kind) == "string" and kind ~= "" then kind else "road"
end

-- What a job of this kind pays, carries, risks and earns, from its tier's numbers. (Some kinds make
-- less of a High-value job's own, much bigger, range: HighValueScale.)
function JobKinds.payout(kind: Kind, base: number, tierName: string?): number
	local scale = kind.PayScale * (if tierName == "High-value" then (kind :: any).HighValueScale or 1 else 1)
	return math.max(50, math.floor(base * scale / 50 + 0.5) * 50)
end

-- How much more a route pays for its length (Config.Jobs.DistancePay).
function JobKinds.distancePay(seconds: number): number
	local pay = Config.Jobs.DistancePay
	return math.clamp(1 + (seconds - pay.FromSeconds) * pay.PerSecond, 1, pay.Max)
end

function JobKinds.units(kind: Kind, tierUnits: number): number
	return math.max(1, math.floor(tierUnits * kind.UnitScale + 0.5))
end

function JobKinds.risk(kind: Kind, tierRisk: number): number
	return tierRisk * kind.RiskScale
end

function JobKinds.streetRep(kind: Kind, tierName: string?): number
	return math.max(1, math.floor(Progression.gainFor(tierName) * kind.RepScale + 0.5))
end

-- v0.7 A route to or from a premium district (Config.Jobs.Premium, by the points' District
-- attribute): the tier it's always in and how much more it pays. Nil for any other route.
function JobKinds.premium(pickup: Instance, dropoff: Instance): { Tier: string, PayScale: number }?
	for _, point in { pickup, dropoff } do
		local district = point:GetAttribute("District")
		local premium = if typeof(district) == "string" then Config.Jobs.Premium[district] else nil
		if premium then
			return premium
		end
	end
	return nil
end

-- The estimated time of a route with no roads (boats and planes): straight-line distance at the
-- kind's speed.
function JobKinds.openRouteSeconds(points: string, distance: number): number
	local speed = if points == "plane" then Config.Jobs.AirRouteSpeed else Config.Jobs.WaterRouteSpeed
	return distance / speed
end

-- The next kind the board should deal: one below its MinOnBoard first (in order), then by
-- Weight with `roll` in [0, 1). `onBoard` counts the board's contracts by kind; `available`
-- says which kinds have routes at all. Nil when no kind is available.
function JobKinds.pick(onBoard: { [string]: number }, available: { [string]: boolean }, roll: number): Kind?
	local total = 0
	for _, kind in Config.Jobs.Kinds do
		if available[kind.Id] then
			if (onBoard[kind.Id] or 0) < kind.MinOnBoard then
				return kind
			end
			total += kind.Weight
		end
	end
	if total <= 0 then
		return nil
	end
	local left = roll * total
	local last
	for _, kind in Config.Jobs.Kinds do
		if available[kind.Id] then
			last = kind
			left -= kind.Weight
			if left < 0 then
				return kind
			end
		end
	end
	return last
end

-- Where a plane drop lands relative to its zone: whether a crate let go at `from` (the plane)
-- counts for a zone at `zone`, and how far off it was (flat studs).
function JobKinds.dropHits(from: Vector3, zone: Vector3): (boolean, number)
	local flat = Vector3.new(from.X - zone.X, 0, from.Z - zone.Z).Magnitude
	local height = from.Y - zone.Y
	return flat <= Config.Jobs.Drop.Radius and height <= Config.Jobs.Drop.MaxHeight and height > -5, flat
end

return JobKinds
