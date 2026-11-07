--!strict
-- Payment terms and scams, pure (no state; randomness comes in as a Random), so ServerTests can
-- check the rules directly. Numbers live in Config.Payments.
--
-- Terms, chosen when a contract is generated:
--   upfront      paid when the contact hands over the cargo; less money, can't be scammed, but
--                losing the cargo leaves the player owing the syndicate what they were paid
--   disclosed    a stated amount on delivery; a scam pays short
--   undisclosed  a surprise amount on delivery, sometimes big; a scam pays next to nothing
--   items        stolen goods on delivery (Market/Goods), worth more than cash but only to the
--                fence, and some of them hot; a scam's are fakes
--
-- Whether a job is a scam is decided up front, so its warning signs can match: every scam shows at
-- least one, and honest jobs now and then show one too, so it stays a read rather than a sure thing.
--   generous  the promised pay is well above what the job is worth
--   remote    the dropoff is somewhere out of the way
--   note      the syndicate's message on the contract sounds off
--   nervous   the contact at the pickup is jumpy

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PAY = Config.Payments

export type Terms = "upfront" | "disclosed" | "undisclosed" | "items"
export type Tell = "generous" | "remote" | "note" | "nervous"

local TELLS: { Tell } = { "generous", "remote", "note", "nervous" }

local Payments = {}

Payments.Tells = TELLS

-- Picks the terms a syndicate offers. Players in debt to it aren't offered upfront pay.
function Payments.pickTerms(rng: Random, inDebt: boolean): Terms
	local weights = PAY.TermWeights
	local upfront = if inDebt then 0 else weights.upfront
	local roll = rng:NextNumber() * (weights.disclosed + weights.undisclosed + weights.items + upfront)
	if roll < weights.disclosed then
		return "disclosed"
	elseif roll < weights.disclosed + weights.undisclosed then
		return "undisclosed"
	elseif roll < weights.disclosed + weights.undisclosed + weights.items then
		return "items"
	end
	return "upfront"
end

-- The chance a job is a scam: dishonest syndicates scam more, and less so the more they trust you
-- (down to MinTrustFactor of the base chance at TrustedReputation). Upfront jobs never are.
function Payments.scamChance(honesty: number, reputation: number, terms: Terms): number
	if terms == "upfront" then
		return 0
	end
	local trust = math.clamp(reputation / PAY.TrustedReputation, 0, 1)
	local factor = 1 - trust * (1 - PAY.MinTrustFactor)
	return math.clamp((1 - honesty) * PAY.ScamScale * factor, 0, 1)
end

-- The warning signs a job shows: one or two for a scam, rarely one for an honest job.
function Payments.pickTells(rng: Random, scam: boolean): { Tell }
	local pool = table.clone(TELLS)
	local count = if scam then (if rng:NextNumber() < PAY.SecondTellChance then 2 else 1) elseif rng:NextNumber() < PAY.FalseTellChance then 1 else 0
	local tells = {}
	for _ = 1, count do
		table.insert(tells, table.remove(pool, rng:NextInteger(1, #pool)) :: Tell)
	end
	return tells
end

-- What the contract card promises, from the job's base pay: upfront pays less, goods are worth
-- more (to the fence); a "generous" tell inflates the promise.
function Payments.promised(base: number, terms: Terms, generous: boolean, rng: Random): number
	local amount = base * (if terms == "upfront" then PAY.UpfrontScale elseif terms == "items" then PAY.ItemsScale else 1)
	if generous then
		amount *= rng:NextNumber(PAY.GenerousScale[1], PAY.GenerousScale[2])
	end
	return Payments.round(amount)
end

-- What's actually paid in cash on delivery (upfront jobs already paid; items jobs pay in goods).
function Payments.onDelivery(base: number, promised: number, terms: Terms, scam: boolean, rng: Random): number
	if terms == "upfront" or terms == "items" then
		return 0
	elseif terms == "disclosed" then
		return if scam then Payments.round(promised * rng:NextNumber(PAY.ShortPay[1], PAY.ShortPay[2])) else promised
	end
	if scam then
		return Payments.round(base * rng:NextNumber(PAY.Pittance[1], PAY.Pittance[2]))
	end
	-- undisclosed: usually around the base, now and then a lot more
	local scale = if rng:NextNumber() < PAY.BigPayChance
		then rng:NextNumber(PAY.BigPay[1], PAY.BigPay[2])
		else rng:NextNumber(PAY.UndisclosedPay[1], PAY.UndisclosedPay[2])
	return Payments.round(base * scale)
end

-- The board is shared, so a job's scam is rolled at the no-reputation odds; when a player with
-- more reputation takes it, the syndicate may decide to treat them straight after all.
function Payments.keepScam(rng: Random, honesty: number, reputation: number): boolean
	local base = Payments.scamChance(honesty, 0, "disclosed")
	if base <= 0 then
		return false
	end
	return rng:NextNumber() < Payments.scamChance(honesty, reputation, "disclosed") / base
end

-- Splits a payout between what the player owes the syndicate and what they keep.
function Payments.settle(amount: number, debt: number): (number, number)
	local repaid = math.min(amount, math.max(debt, 0))
	return amount - repaid, repaid
end

function Payments.round(amount: number): number
	return math.max(0, math.round(amount / 10) * 10)
end

return Payments
