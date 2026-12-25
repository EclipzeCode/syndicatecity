--!strict
-- What makes one run different from the next (Config.Runs): the cargo's rule, the target time and
-- the optional bonuses. Pure (no state), so the server (JobService) and the on-screen tracker
-- (RunTrackerController) work the same numbers out, and the tests can check them directly.
--
--   fragile  each hard crash cuts the pay
--   hot      the police notice it from further off, and sooner (its risk is higher)
--   timed    the pay drops for every second past the target time
--   heavy    the car speeds up and brakes more slowly
--   lively, melting, ticking, sliding: the odd ones, on the roof (OddCargoService). `harm` is how
--            often something's happened to one
--
-- A rule belongs to the cargo, so players learn what they're carrying, and it pays more. The
-- bonuses (fast, smooth, unseen) each add a share of the job's pay; missing one costs nothing.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local CFG = Config.Runs

export type Trait = typeof(CFG.Traits[1])
export type Bonus = "fast" | "smooth" | "unseen"

local RunRules = {}

function RunRules.get(id: string?): Trait?
	for _, trait in CFG.Traits do
		if trait.Id == id then
			return trait
		end
	end
	return nil
end

-- Whether it's one of the odd ones, that ride on the roof.
function RunRules.isOdd(id: string?): boolean
	local trait = RunRules.get(id)
	return trait ~= nil and (trait :: any).Load ~= nil
end

-- Whether crashes mean anything for this kind of job: it's driven on the road.
function RunRules.isDriven(kind: string?): boolean
	return kind == nil or table.find(CFG.DrivenKinds, kind) ~= nil
end

-- The rule `cargo` comes with on a job of this kind and terms, if any. Upfront and goods jobs have
-- no cash on delivery to cut, so nothing that cuts the pay comes on those.
function RunRules.traitFor(cargo: string, kind: string?, terms: string?): Trait?
	if not CFG.CargoRules then
		return nil
	end
	for _, trait in CFG.Traits do
		if table.find(trait.Cargo, cargo) then
			local noCash = terms == "upfront" or terms == "items"
			if (trait.DrivenOnly and not RunRules.isDriven(kind)) or (trait.CutsPay and noCash) then
				return nil
			end
			return trait
		end
	end
	return nil
end

-- The time to beat for a route estimated at `routeSeconds`, in whole steps of five seconds.
function RunRules.targetSeconds(kind: string?, routeSeconds: number): number
	local scale = CFG.Target.Scale[kind or "car"] or 1
	return math.ceil((routeSeconds * scale + CFG.Target.Grace) / 5) * 5
end

-- The share of the pay the cargo is still worth, 1 down to the rule's Min.
function RunRules.condition(traitId: string?, crashes: number, elapsed: number, target: number, harm: number?): number
	local trait = RunRules.get(traitId)
	if not trait then
		return 1
	end
	local lost = 0
	if trait.Id == "fragile" then
		lost = crashes * trait.Cut
	elseif trait.Id == "sliding" then
		lost = (crashes + (harm or 0)) * trait.Cut
	elseif trait.Id == "lively" or trait.Id == "ticking" then
		lost = (harm or 0) * trait.Cut
	elseif trait.Id == "melting" then
		lost = math.floor(elapsed) * trait.Cut
	elseif trait.Id == "timed" then
		lost = math.max(0, math.floor(elapsed - target)) * trait.Cut
	end
	return math.max(trait.Min, 1 - lost)
end

-- How long the run has taken at `now` (it stops once the player has reached the dropoff).
function RunRules.elapsed(run: Types.RunView, now: number): number
	return math.max(0, (run.arrivedAt or now) - run.startedAt)
end

-- The bonuses a run still has coming at `now`, in the order they're shown.
function RunRules.earned(run: Types.RunView, now: number): { Bonus }
	local list: { Bonus } = {}
	if not CFG.Bonuses then
		return list
	end
	if RunRules.elapsed(run, now) <= run.target then
		table.insert(list, "fast")
	end
	if RunRules.isDriven(run.kind) and run.crashes == 0 then
		table.insert(list, "smooth")
	end
	if not run.spotted then
		table.insert(list, "unseen")
	end
	return list
end

-- One bonus on a job paying `pay`.
function RunRules.bonusPay(pay: number, bonus: Bonus): number
	return math.max(0, math.round(pay * CFG.BonusShares[bonus] / 10) * 10)
end

-- All of `bonuses` on it.
function RunRules.bonusesPay(pay: number, bonuses: { Bonus }): number
	local total = 0
	for _, bonus in bonuses do
		total += RunRules.bonusPay(pay, bonus)
	end
	return total
end

-- The share of its pay that delivery number `count` in a row adds to the streak's pot.
function RunRules.streakShare(count: number): number
	local S = CFG.Streak
	if not S.Enabled or count < S.FromDelivery then
		return 0
	end
	return math.min(S.MaxShare, S.FirstShare + (count - S.FromDelivery) * S.Step)
end

-- And what that comes to on a job paying `pay`.
function RunRules.streakPay(count: number, pay: number): number
	return math.max(0, math.round(pay * RunRules.streakShare(count) / 10) * 10)
end

-- What a delivery's cargo lost of its `pay` on the way.
function RunRules.lost(pay: number, condition: number): number
	return pay - math.round(pay * condition)
end

-- 95 -> "1:35"
function RunRules.clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

return RunRules
