--!strict

export type Contract = {
	id: string,
	-- who the job is for: display name, id and colour (server: Jobs/Syndicates)
	syndicate: string,
	syndicateId: string?,
	syndicateColor: Color3?,
	pickupName: string,
	dropoffName: string,
	-- what the card promises (0 for undisclosed terms)
	payout: number,
	-- "upfront" | "disclosed" | "undisclosed" (server: Jobs/Payments)
	terms: string?,
	-- the syndicate's message on the card, if any
	note: string?,
	-- on "items" terms: what the job pays with (Market/Goods; payout is their street value)
	goodsName: string?,
	goodsCount: number?,
	-- what kind of job it is (Config.Jobs.Tiers): "Routine", "Standard" or "High-value"
	tier: string?,
	-- what's in the crate; flavour text
	cargo: string?,
	-- how much police attention the cargo draws (Config.Police.Detection scales by this)
	risk: number?,
	-- estimated drive from pickup to dropoff, in seconds
	routeSeconds: number?,
	-- reputation with the syndicate needed to take it (Config.Jobs.Tiers MinReputation)
	minReputation: number?,
	-- set only in the copy sent to one player: they don't have the reputation for it yet
	locked: boolean?,
}

-- Sent only to the player who accepted the contract, with the "accepted" update.
export type ContractDetails = {
	-- the code word the pickup contact asks for (with "accepted")
	passcode: string?,
	-- how the player's reputation with the syndicate changed (with "delivered", "failed", "busted")
	reputation: number?,
	-- money paid to the player now: upfront with "pickedUp", on delivery with "delivered"
	paid: number?,
	-- what went to paying off a debt to the syndicate instead (with "delivered")
	repaid: number?,
	-- set with "delivered" when the syndicate paid less than it promised
	scammed: boolean?,
	-- what the player now owes the syndicate (with "failed" and "busted" after upfront pay)
	debt: number?,
	-- on "items" terms, with "delivered": how many units of goodsName were handed over, and how
	-- many of them are hot
	goods: number?,
	hot: number?,
}

-- "accepted" | "pickedUp" | "delivered" | "failed" | "busted"
export type JobStatus = string

export type VehicleTuning = {
	Size: Vector3,
	CabinHeight: number,
	RideHeight: number,
	SpringTravel: number,
	WheelRadius: number,
	MaxSpeed: number,
	ReverseSpeed: number,
	Acceleration: number,
	Brake: number,
	TurnRate: number,
	Grip: number,
}

return {}
