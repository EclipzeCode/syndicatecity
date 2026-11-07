--!strict
-- Black market prices (pure, so ServerTests can check them). Each item has a server-wide drift:
-- every unit bought raises it by DriftPerPurchase (up to MaxDrift) and it eases back towards 0,
-- halving every DriftHalfLifeSeconds. A player's heat adds a premium on top: dealers charge more
-- to someone the police are looking at.
--
--   unit price = base x (1 + drift) x (1 + HeatPremium x heat fraction), rounded to RoundTo

export type Config = {
	DriftPerPurchase: number,
	MaxDrift: number,
	DriftHalfLifeSeconds: number,
	HeatPremium: number,
	RoundTo: number,
}

local Pricing = {}

local function round(value: number, step: number): number
	return math.max(step, math.floor(value / step + 0.5) * step)
end

-- One unit at this drift and heat (heat as a fraction of max heat, 0..1).
function Pricing.unit(base: number, drift: number, heatFraction: number, cfg: Config): number
	local d = math.clamp(drift, 0, cfg.MaxDrift)
	local h = math.clamp(heatFraction, 0, 1)
	return round(base * (1 + d) * (1 + cfg.HeatPremium * h), cfg.RoundTo)
end

-- `quantity` units bought together: each one after the first costs what it will cost once the
-- ones before it have pushed the price up.
function Pricing.total(base: number, drift: number, heatFraction: number, quantity: number, cfg: Config): number
	local total = 0
	for i = 0, quantity - 1 do
		total += Pricing.unit(base, drift + i * cfg.DriftPerPurchase, heatFraction, cfg)
	end
	return total
end

-- The drift after `quantity` more units are bought.
function Pricing.bump(drift: number, quantity: number, cfg: Config): number
	return math.min(cfg.MaxDrift, math.max(0, drift) + quantity * cfg.DriftPerPurchase)
end

-- The drift `elapsed` seconds later.
function Pricing.decay(drift: number, elapsed: number, cfg: Config): number
	if elapsed <= 0 then
		return drift
	end
	local value = drift * 0.5 ^ (elapsed / cfg.DriftHalfLifeSeconds)
	-- snap the long tail to nothing so prices settle back exactly
	return if value < 0.001 then 0 else value
end

return Pricing
