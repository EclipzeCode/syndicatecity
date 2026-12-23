--!strict
-- Front businesses, pure (Config.Fronts): what one is and the sums behind it, so ServerTests can check
-- them. FrontService runs them; the phone's Hideouts app shows them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CFG = Config.Fronts

export type Front = {
	-- "" for none
	kind: string,
	-- dirty cash waiting to go through, and clean money waiting to be picked up
	till: number,
	takings: number,
	pace: string,
	-- how much the tax inspector has noticed, 0 to 100, and until when (os.time()) they have it shut
	notice: number,
	shutUntil: number,
	up: { [string]: boolean },
	-- owned: true if it's out, false if it's put away
	decor: { [string]: boolean },
	paint: number,
	sign: number,
	name: number,
	at: number,
}

local Fronts = {}

function Fronts.new(): Front
	return { kind = "", till = 0, takings = 0, pace = "steady", notice = 0, shutUntil = 0, up = {}, decor = {}, paint = 1, sign = 3, name = 1, at = 0 }
end

function Fronts.kind(id: unknown): any
	return if typeof(id) == "string" then (CFG.Kinds :: any)[id] else nil
end

function Fronts.upgrade(id: unknown): any
	for _, upgrade in CFG.Upgrades do
		if upgrade.Id == id then
			return upgrade
		end
	end
	return nil
end

function Fronts.decor(id: unknown): any
	for _, thing in CFG.Decor do
		if thing.Id == id then
			return thing
		end
	end
	return nil
end

function Fronts.upgradePrice(kindId: string, id: string): number
	return math.floor(Fronts.kind(kindId).Price * Fronts.upgrade(id).Share)
end

-- What's standing outside it, in style points.
function Fronts.style(front: Front): number
	local points = 0
	for _, thing in CFG.Decor do
		points += if front.decor[thing.Id] then thing.Style else 0
	end
	return points
end

local function pull(front: Front): number
	return 1 + Fronts.style(front) * CFG.StyleEach
end

function Fronts.perMinute(front: Front): number
	local kind = Fronts.kind(front.kind)
	local pace = (CFG.Paces :: any)[front.pace] or CFG.Paces.steady
	return math.floor(kind.PerMinute * pace.Share * pull(front) * (if front.up.staff then Fronts.upgrade("staff").Speed else 1))
end

function Fronts.takingsPerMinute(front: Front): number
	return math.floor(Fronts.kind(front.kind).Takings * pull(front))
end

function Fronts.isShut(front: Front, now: number): boolean
	return front.shutUntil > now
end

-- Runs it for `seconds` at `share` of its pace. Returns the clean money it makes, and whether that
-- brought the tax inspector (then it's shut, and `lost` of the till is gone).
function Fronts.run(front: Front, seconds: number, now: number, share: number?): (number, boolean, number)
	if front.kind == "" or seconds <= 0 or Fronts.isShut(front, now) then
		return 0, false, 0
	end
	local part = share or 1
	local pace = (CFG.Paces :: any)[front.pace] or CFG.Paces.steady
	local minutes = seconds / 60
	local done = math.min(front.till, math.floor(Fronts.perMinute(front) * minutes * part))
	front.till -= done
	front.takings = math.min(Fronts.takingsPerMinute(front) * CFG.TakingsMinutes, front.takings + Fronts.takingsPerMinute(front) * minutes * part)
	front.notice = math.max(0, front.notice - CFG.NoticeFadePerHour * seconds / 3600) + done / 1000 * pace.Notice
	if front.notice < 100 then
		return math.floor(done * (1 - pace.Cut)), false, 0
	end
	front.notice = 0
	front.shutUntil = now + CFG.AuditSeconds
	local lost = math.floor(front.till * CFG.AuditShare)
	front.till -= lost
	return math.floor(done * (1 - pace.Cut)), true, lost
end

-- How long its till takes to break into, and what a thief gets out of it now.
function Fronts.breakSeconds(front: Front): number
	return if front.up.safe then CFG.Break.SafeSeconds else CFG.Break.Seconds
end

function Fronts.breakLoot(front: Front): number
	return math.min(CFG.Break.Most, math.floor(front.till * (if front.up.safe then CFG.Break.SafeShare else CFG.Break.Share)))
end

function Fronts.sellPrice(front: Front): number
	local kind = Fronts.kind(front.kind)
	local paid = kind.Price
	for id in front.up do
		paid += Fronts.upgradePrice(front.kind, id)
	end
	return math.floor(paid * CFG.SellShare)
end

return Fronts
