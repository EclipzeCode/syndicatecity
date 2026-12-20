--!strict
-- What a partner earns for riding along on someone else's job, pure (no state) so the tests can
-- check it directly. The numbers are in Config.Partners; PartnerService keeps the pairs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local JobKinds = require(script.Parent.JobKinds)
local Progression = require(script.Parent.Progression)

local CFG = Config.Partners

local Partners = {}

local function round10(amount: number): number
	return math.max(0, math.floor(amount / 10 + 0.5) * 10)
end

-- The size of job a partner of `rankId` is paid for on a `kindId` job: the job's own, or one size
-- above what their rank can take if it's bigger than that (a newcomer in a Kingpin's plane doesn't
-- get a Kingpin's pay).
function Partners.paidAs(kindId: string?, rankId: string?): JobKinds.Kind
	local kind = JobKinds.of(kindId)
	local index, limit = 1, 1
	for i, each in Config.Jobs.Kinds do
		if each.Id == kind.Id then
			index = i
		end
		if Progression.atLeast(rankId, each.Rank) then
			limit = i + 1
		end
	end
	return Config.Jobs.Kinds[math.min(index, limit)] or kind
end

-- The partner's cut of a job that paid `jobPay`. It's on top of what the host gets.
function Partners.pay(jobPay: number, kindId: string?, rankId: string?): number
	return round10(jobPay * CFG.PayShare * Partners.paidAs(kindId, rankId).PayScale / JobKinds.of(kindId).PayScale)
end

-- What the host makes on top for bringing someone.
function Partners.hostBonus(jobPay: number): number
	return round10(jobPay * CFG.HostBonus)
end

function Partners.streetRep(kindId: string?, tier: string?, rankId: string?): number
	return math.max(1, math.floor(JobKinds.streetRep(Partners.paidAs(kindId, rankId), tier) * CFG.RepShare + 0.5))
end

-- Why a partner isn't paid for a delivery, or nil if they are: not there at the handover, not
-- along for enough of the trip (`ridden` of `trip` seconds), or over the hour's limit.
function Partners.unpaid(near: boolean, ridden: number, trip: number, paidThisHour: number): ("away" | "ride" | "limit")?
	if not near then
		return "away"
	elseif ridden < trip * CFG.RideShare then
		return "ride"
	elseif paidThisHour >= CFG.MaxPerHour then
		return "limit"
	end
	return nil
end

return Partners
