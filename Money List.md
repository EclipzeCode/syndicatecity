# Money list

Everything that pays or costs money, as of December 25, 2026. Dirty cash is what you carry. Clean money is in the bank.

To change something, write the new number in the last column, or just say it in chat.

"Setting" is where the number lives. Unless it names another file, it's in `src/shared/Config.luau`.

# What pays

## Contracts (dirty cash)

What 1,500 fresh jobs of each kind were worth, before bonuses. "Usual range" leaves out the lowest and highest 5%.
Car and van numbers include the 22% of jobs marked high-risk, which pay 1.4x.

| Job | Rank | Average | Usual range | New |
|---|---|---|---|---|
| Backpack | Courier | $325 | $200 to $500 | |
| Car, Routine | Runner | $660 | $400 to $1,050 | |
| Car, Standard | Runner | $1,620 | $850 to $2,650 | |
| Car, High-value | Runner | $3,180 | $1,800 to $5,180 | |
| Van, Standard | Hauler | $2,720 | $1,500 to $4,300 | |
| Van, High-value | Hauler | $5,370 | $3,050 to $8,750 | |
| Boat, Routine | Captain | $2,080 | $1,150 to $3,050 | |
| Boat, Standard | Captain | $4,700 | $2,700 to $6,750 | |
| Boat, High-value | Captain | $7,320 | $5,350 to $9,800 | |
| Plane, Routine | Kingpin | $2,940 | $2,100 to $3,850 | |
| Plane, Standard | Kingpin | $6,440 | $4,700 to $8,600 | |
| Plane, High-value | Kingpin | $13,700 | $10,000 to $18,300 | |

A job's pay is: tier range x kind x syndicate x distance x cargo x (Joule Junction) x (high-risk).

| Part | Now | Setting | New |
|---|---|---|---|
| Routine range | $350 to $650 | Jobs.Tiers, Payout | |
| Standard range | $650 to $1,150 | Jobs.Tiers, Payout | |
| High-value range | $1,200 to $1,950 | Jobs.Tiers, Payout | |
| Backpack / car / van / boat / plane | 0.55x / 1x / 1.7x / 3.4x / 4.8x | Jobs.Kinds, PayScale | |
| Saltline / Marlow / Ridgeback | 0.85x / 1.15x / 1.4x | `src/server/Jobs/Syndicates.luau`, generosity | |
| Long routes | up to 1.6x | Jobs.DistancePay | |
| Joule Junction | 1.3x | Jobs.Premium | |
| High-risk | 1.4x | Pvp.HighRisk.PayScale | |
| Cargo: fragile, heavy | 1.15x | Runs.Traits, PayScale | |
| Cargo: timed | 1.2x | Runs.Traits, PayScale | |
| Cargo: hot | 1.25x | Runs.Traits, PayScale | |
| Cargo: goat / piano / ice / ticking crate | 1.3x / 1.4x / 1.45x / 1.5x | Runs.Traits, PayScale | |

How it's paid:

| Terms | Now | Setting | New |
|---|---|---|---|
| Stated amount | 100% | | |
| Paid upfront | 75% | Payments.UpfrontScale | |
| Surprise amount | 70% to 125%, and 12% of the time 180% to 260% | Payments.UndisclosedPay, BigPay | |
| Paid in goods | 185% in goods; the fence keeps 30% | Payments.ItemsScale | |
| Scam | 20% to 50% of the promise, or 0% to 15% if it was a surprise amount | Payments.ShortPay, Pittance | |

## Extras on top of a contract

| Extra | Now | Setting | New |
|---|---|---|---|
| Fast, smooth and never followed | 10% each | Runs.BonusShare | |
| Hot streak (goes in a pot) | 10% on the 2nd delivery, then 5% more each, up to 30% | Runs.Streak | |
| Dropoff moves on the way | 20% | Runs.Surprises.ReroutePay | |
| Shaking off a rival's chase | 15% | Runs.Surprises.ChasePay | |
| Selling to the rival's buyer instead | 160% of the job | Runs.Surprises.OfferPay | |
| Going through a police crackdown | 25% | Events.Crackdown.PayShare | |
| Your syndicate holds the district | 10% | Pvp.Turf.PayShare | |
| Lieutenant of that syndicate | 20% | Crew.Lieutenant.PayBonus | |
| Tale endings | Marina 15%, Nadia 15%, Boone 18% more or 10% less | `src/server/Jobs/Endings.luau` | |
| Friend along: what the friend gets | 60% of the job (less with 3 or 4 of you) | Partners.PayShare | |
| Friend along: what you get on top | 10%, and 5% for each extra person | Partners.HostBonus, HostExtra | |
| Good team | 5% more each job, up to 15% | Partners.TeamStep | |
| Handing a job to the Fixer's crew | 15% of the job | Crew.Perks, fixer Cut | |
| Walking away from a police sting | 35% of the job | Stings.ThanksShare | |

## Tutorial (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| First delivery | $350 | Guide.Payout | |
| Losing the rival on the way | $150 | Guide.Bonus | |

## Big jobs (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| Docks or airfield heist, all 6 crates | $13,800 for the whole crew ($2,300 a crate) | Heist.PayPerCrate | |
| ...without an alarm | 10% more ($15,180) | Heist.QuietShare | |
| ...in a car or plane (4 crates) | $9,200 for the whole crew | Heist.Plan | |
| ...when the Talker makes the sale | 10% more | Heist.Roles.TalkerShare | |
| Casino vault, all 10 bags | $26,000 for the whole crew ($2,600 a bag) | `src/shared/Casino.luau`, BagWorth | |
| ...without an alarm | 15% more ($29,900) | `src/shared/Casino.luau`, QuietShare | |
| Freight train load | $6,200 | `src/shared/Rail.luau`, Pay | |
| Hot drop crate | $4,000, and $1,600 for each crewmate close by | Events.HotDrop | |

Casino groundwork pays clean money: Look It Over $1,000, Dry Cleaning $1,500, Pit Boss $2,000, Heavy Machinery $2,000 (`src/shared/Missions.luau`).

## Convoys: "shoot the van" (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| Van | $1,400 to $2,400 | Rooks.Convoy.Pay | |
| Van with a guard car | $1,950 to $3,350 (1.4x) | Rooks.Convoy.Rides | |
| Armored van | $1,800 to $3,100 (1.3x) | Rooks.Convoy.Rides | |
| Getaway car | $1,250 to $2,150 (0.9x) | Rooks.Convoy.Rides | |

## Robberies

| What | Now | Setting | New |
|---|---|---|---|
| Cashier's drawer | $800 to $1,400 | Robbery.Kinds.cash | |
| Deposit boxes | $500 to $1,000 | Robbery.Kinds.deposit | |
| Safe | $800 to $1,500 | Robbery.Kinds.safe | |
| Vault cash | $4,000 to $6,500 | Robbery.Kinds.vault | |
| Any of those with the alarm cut | 1.3x | Robbery.Quiet.CashFactor | |
| Display case or jewelry box | A hot watch or jewelry ($350 or $850 at the fence) | Robbery.Kinds | |
| Painting | A hot painting ($1,350 at the fence) | Robbery.Kinds | |

## Selling goods to the fence (dirty cash)

Values are in `src/server/Market/Goods.luau`. The fence keeps 30% (Fence.Cut), and hot goods fetch 55% of the rest (Fence.HotScale).

| Goods | Value | Clean | Hot | Fake | New |
|---|---|---|---|---|---|
| Gold watch | $900 | $630 | $350 | $60 | |
| Laptops | $1,600 | $1,120 | $620 | $110 | |
| Jewelry | $2,200 | $1,540 | $850 | $150 | |
| Painting | $3,500 | $2,450 | $1,350 | $250 | |
| Skimmed cargo, each unit: Routine | $115 | $80 | $40 | | |
| Skimmed cargo, each unit: Standard | $140 | $100 | $50 | | |
| Skimmed cargo, each unit: High-value | $185 | $130 | $70 | | |

The price drops 6% with each one you sell, and recovers. When a skim comes out, a rival may pay you 60% of what you kept.

## Stories (clean money, once each)

| Story | Now | New |
|---|---|---|
| A Favor for Mags | $1,500 | |
| Somebody Else's Van | $2,500 | |
| Eyes Open | $3,000 | |
| Slow Leak | $4,000 | |
| Tail Lights | $5,000 | |
| Loud Neighbors | $6,000 | |
| The Getaway | $8,000 | |
| Nobody Knew | $9,000 | |
| The Ledger | $10,000 | |
| Old Friends | $12,000 | |
| Say It to My Face | $12,000 (and $5,000 dirty for one choice) | |
| Rook Takes Nothing | $25,000 | |
| The Long Look, Barn Find, One Last Lap | $8,000 each | |
| Marina's tale, parts 1 to 7 | $2,500, $3,000, $3,500, $4,000, $3,000, $4,500, $9,000 | |
| Nadia's tale, parts 1 to 7 | $2,500, $3,000, $3,500, $3,500, $3,000, $5,000, $10,000 | |
| Boone's tale, parts 1 to 7 | $2,500, $3,000, $4,000, $4,000, $3,500, $4,500, $10,000 | |
| June's tale, parts 1 to 3 | $6,000, $8,000, $20,000 | |
| Ellis's chair | $6,000 | |
| The last lap at Prairie Speedway | $7,000 | |
| Mr. Pell's honey | $5,000 | |

Altogether $265,500. In `src/shared/Missions.luau` and `src/shared/Tales/`.

## Small things

| What | Now | Setting | New |
|---|---|---|---|
| Hitchhiker | $400 to $1,200 by distance | `src/shared/Roadside.luau` | |
| ...who's in a band | $600 to $1,900 | same | |
| ...who's on the run | $1,150 to $3,550 | same | |
| ...who's an off-duty officer | $250 to $700 | same | |
| Fixing a breakdown | $700 | same | |
| Taking the tools instead | $900 | same | |
| Keeping the dropped crate | $1,300 | same | |
| Returning it | $500 | same | |
| Fast Freddy's bet | Put in $500, get $1,500 back | same | |
| Stunt jump, drift area or speed trap | $500 each, once (14 of them) | Stunts.Pay | |
| Car meet win | $300 clean, every 20 minutes at most | Backlot.MeetPrize | |
| Police shift: each call | $220 clean | Patrol.CallPay | |
| Police shift: arresting a player | $250 to $650 clean | Patrol.ArrestPay | |

Ducks, feats, pool, darts, the arcade machines and the arena pay nothing.

## Street races (dirty cash)

Racing three computer-run racers. Prizes include your own buy-in, and the pot is 25% bigger at night.

| Your rank | Buy-in | First | Second | New |
|---|---|---|---|---|
| Courier | $100 | $180 | $70 | |
| Runner | $200 | $350 | $150 | |
| Hauler | $500 | $880 | $370 | |
| Captain | $1,000 | $1,750 | $750 | |
| Kingpin | $2,000 | $3,500 | $1,500 | |

Settings: Races.BuyIn, HouseShare, Second, NightBonus.

## Other players (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| Knocking someone out | 10% of their dirty cash, $2,500 at most | Pvp.CashShare, CashMax | |
| Delivering a load you robbed | 50% of its worth | Pvp.StolenShare | |
| Price on a head | $1,500, up $1,000 each time, $6,000 at most | Pvp.Price | |
| Outlasting a price on your own head | 50% of it | Pvp.Price.SurviveShare | |
| Breaking into a till | 30% of it, $15,000 at most (15% with a floor safe) | Fronts.Break | |
| Stopping a Rooks shakedown | $700 | Fronts.Shakedown.Reward | |
| Informing on your syndicate | $2,000, $4,000 or $6,000 clean | Outfits.Notoriety | |

## Player syndicates

A load is worth an ordinary car job times the size of the operation. The driver gets 40%, 55% or 70%, and the rest goes to the treasury after running costs.

| Operation | Loads | Load worth | Driver gets | Bonus for a clean sweep | New |
|---|---|---|---|---|---|
| Small shipment | 3 | about $3,100 (1.9x) | $1,250 to $2,200 | about $1,400 | |
| Big shipment | 6 | about $3,800 (2.3x) | $1,500 to $2,650 | about $3,400 | |
| Major operation | 10 | about $4,600 (2.8x) | $1,850 to $3,250 | about $6,900 | |
| Player convoy | 1 | about $7,300 (2.2x a van job) | all of it | Each escort gets 35% on top (about $2,550) | |

Settings: Outfits.Ops, PayShares, SweepBonus and Pvp.Convoy.

## Your own businesses

| Business | Customers leave (clean) | Dirty cash it cleans | Its cut | New |
|---|---|---|---|---|
| Car wash | $40 a minute, stops at $1,600 | $450 a minute | 10% | |
| Diner | $75 a minute, stops at $3,000 | $850 a minute | 10% | |
| Arcade | $120 a minute, stops at $4,800 | $1,500 a minute | 10% | |
| Office hideout | none | $300 a minute, or $900 if busy | 10%, or 20% | |

"Flat out" cleans 1.8x as fast for a 15% cut. Settings: Fronts.Kinds, Fronts.Paces and Hideouts.Front.

# What things cost

## Vehicles (clean)

| Vehicle | Now | New |
|---|---|---|
| Sedan | Free | |
| Motorcycle | $6,500 | |
| Van | $8,000 | |
| Kestrel | $45,000 | |
| Seraph | $75,000 | |
| Voltaic | $120,000 | |
| Boat | $45,000 (repair $4,500) | |
| Plane | $160,000 (repair $14,000) | |
| Gas | $1 for each 1% | |

Settings: Dealership.Cars, Dealership.Craft and Vehicles.Fuel.

## Car parts (dirty, for each car)

| Part | Now | New |
|---|---|---|
| Boost | $2,500 | |
| Improved brakes | $2,000 | |
| Off-road tires | $3,000 | |
| Sports tires | $3,500 | |
| Run-flat tires | $4,000 | |
| Lowered or lifted | $4,000 | |
| Torque engine | $4,500 | |
| Light shell | $5,000 | |
| Race engine | $6,000 | |
| Aero kit (supercars) | $6,000 | |
| Engine tune (supercars) | $7,500 | |
| Armor plates | $8,000 | |

Settings: Dealership.Boost and Dealership.Parts.

## Car looks (clean)

| Look | Now | New |
|---|---|---|
| Paint | $1,500 | |
| Horns | $2,500 | |
| Matte / metallic finish | $4,000 / $8,000 | |
| Blade / deep dish / mesh wheels | $5,000 / $9,000 / $15,000 | |
| Underglow | $10,000 | |
| Racing stripes or two-tone | $12,000 | |

In `src/shared/Looks.luau` (paint: Dealership.PaintPrice).

## Black market (dirty)

Prices rise a little as people buy, and by up to 30% with heat.

| Item | Now | New |
|---|---|---|
| Smoke | $250 | |
| Disguise | $450 | |
| Spikes | $500 | |
| Jerrycan | $600 | |
| Fake plates | $700 | |
| Vest | $900 | |
| Burner phone | $900 | |
| Baton | $1,200 | |
| EMP | $1,500 | |
| Police scanner | $2,500 | |
| Hidden compartment | $4,000 | |
| Shotgun | $6,500 | |
| Rifle | $14,000 | |
| Marksman rifle | $30,000 | |

Setting: Market.Items.

## Places to stay and stash

| Place | Now | Paid in | New |
|---|---|---|---|
| Motel room | $1,500 a day | either | |
| Downtown apartment | $7,500 a day | either | |
| Buried cache / locker / car trunk | $300 / $1,000 / $2,500 | dirty | |
| Woods cabin | $25,000 (vault $10,000, lookout $8,000) | clean | |
| Warehouse | $90,000 (vault $35,000, lookout $25,000) | clean | |
| Office | $220,000 (vault $60,000, lookout $30,000) | clean | |

Settings: Crew.CrashPads, Hideouts.Kinds and Hideouts.Caches. Hideouts sell back for 50%.

## Businesses (clean)

| What | Now | New |
|---|---|---|
| Car wash | $80,000 | |
| Diner | $180,000 | |
| Arcade | $340,000 | |
| Floor safe / doorman / more staff | 20% / 25% / 30% of the business's price | |
| Planters / string lights / tables | $2,000 / $4,000 / $5,000 | |
| Wobbly man / roof star | $8,000 / $12,000 | |
| Golden fish / fountain | $20,000 / $30,000 | |
| Repainting | $1,000 | |

Setting: Fronts. Businesses sell back for 60%.

## Player syndicate

| What | Now | New |
|---|---|---|
| Founding one | $100,000 clean | |
| Cabin / warehouse / office headquarters | $60,000 / $180,000 / $300,000 | |
| Lounge / trophy room / lookout | $25,000 / $40,000 / $45,000 | |
| Bigger vault / garage / workshop | $50,000 / $60,000 / $70,000 | |
| Hired driver's wage | $470 to $1,350 a load, by skill | |
| Background check | $1,500 | |
| Finding out who talked | $10,000 | |

Setting: Outfits. All but the founding fee comes out of the treasury.

## Services and trouble

| What | Now | Paid in | Setting | New |
|---|---|---|---|---|
| Smuggling routes, by rank | $1,500 (8 trips), $4,000 (8), $9,000 (6) | dirty | `src/shared/Routes.luau` | |
| Bent cop on the payroll | $1,500 for 20 minutes | dirty | Insider.HirePrice | |
| Making evidence disappear | $300 and up | dirty | Insider.KillBase | |
| Bribing a patrol | $300 to $1,800, double in a chase | dirty | Bribe | |
| Alibi from the office staff | $3,000 | clean | Hideouts.Front.AlibiPrice | |
| Heist help: bent cop / lookout | $1,200 / $600 | dirty | Heist.Plan | |
| Blowing the jail wall | $600 | dirty | Jail.Blast.Cost | |
| Bail | $10 for each second left, $500 or more | clean | Jail.Bail | |
| Breakout by a syndicate | $12 for each second left, $1,000 or more | clean | Jail.BreakoutFeePerSecond | |
| Arrested | 25% of your dirty cash | dirty | Police.BustFinePercent | |
| Sent to jail | All the dirty cash you carry | dirty | | |
| Caught by a hit squad | 40% of your dirty cash | dirty | Retaliation.RobShare | |
| Caught skimming | A fine of 3x what you kept, $300 or more | next payouts | Retaliation.FineMultiplier | |
| Bounty on you | 6x what you kept, $1,500 or more | dirty | Retaliation.BountyMultiplier | |

## Cleaning dirty cash at the bank

Free, but more than $5,000 in 30 minutes, any deposit of $3,000 or more, or more than 4 deposits gets flagged and brings heat. Settings: Bank.Threshold, LargeDeposit and MaxDeposits.
