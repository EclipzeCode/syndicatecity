# Money list

Everything that pays or costs money, as of December 25, 2026. Dirty cash is what you carry. Clean money is in the bank.

To change something, write the new number in the last column, or just say it in chat.

"Setting" is where the number lives. Unless it names another file, it's in `src/shared/Config.luau`.

# What pays

## Contracts (dirty cash)

What 300 fresh jobs of each kind were worth, before bonuses. "Usual range" leaves out the lowest and highest 5%.
Car and van numbers include the 22% of jobs marked high-risk, which pay 1.4x.

| Job | Rank | Average | Usual range | New |
|---|---|---|---|---|
| Backpack | Courier | $650 | $400 to $950 | |
| Car, Routine | Runner | $1,300 | $750 to $1,950 | |
| Car, Standard | Runner | $3,280 | $1,700 to $5,550 | |
| Car, High-value | Runner | $9,820 | $5,300 to $15,800 | |
| Van, Standard | Hauler | $5,380 | $3,000 to $8,500 | |
| Van, High-value | Hauler | $16,090 | $8,950 to $24,450 | |
| Boat, Routine | Captain | $8,450 | $4,500 to $12,100 | |
| Boat, Standard | Captain | $19,260 | $10,450 to $27,800 | |
| Boat, High-value | Captain | $28,900 | $21,100 to $37,850 | |
| Plane, Routine | Kingpin | $12,010 | $8,450 to $15,550 | |
| Plane, Standard | Kingpin | $25,750 | $18,550 to $35,400 | |
| Plane, High-value | Kingpin | $55,170 | $40,200 to $75,050 | |

A job's pay is: tier range x kind x syndicate x distance x cargo x (Joule Junction) x (high-risk).

| Part | Now | Setting | New |
|---|---|---|---|
| Routine range | $700 to $1,300 | Jobs.Tiers, Payout | |
| Standard range | $1,300 to $2,300 | Jobs.Tiers, Payout | |
| High-value range | $3,600 to $5,850 | Jobs.Tiers, Payout | |
| Backpack / car / van / boat / plane | 0.55x / 1x / 1.7x / 6.8x / 9.6x (boat and plane High-value: two thirds of that) | Jobs.Kinds, PayScale and HighValueScale | |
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
| Fast, smooth | 10% each | Runs.BonusShares | |
| Never followed by the police | 50% | Runs.BonusShares | |
| Hot streak (goes in a pot) | 30% on the 2nd delivery, then 10% more each, up to 60% | Runs.Streak | |
| Dropoff moves on the way | 20% | Runs.Surprises.ReroutePay | |
| Shaking off a rival's chase | 15% | Runs.Surprises.ChasePay | |
| Selling to the rival's buyer instead | 200% of the job | Runs.Surprises.OfferPay | |
| Going through a police crackdown | 25% | Events.Crackdown.PayShare | |
| Your syndicate holds the district | 20% | Pvp.Turf.PayShare | |
| Lieutenant of that syndicate | 20% | Crew.Lieutenant.PayBonus | |
| Tale endings | Marina 15%, Nadia 15%, Boone 18% more or 10% less | `src/server/Jobs/Endings.luau` | |
| Friend along: what the friend gets | 200% of the job (170% with 3 of you, 140% with 4) | Partners.PayShare | |
| Friend along: what you get on top | 100% (so 200% in all), and 5% for each extra person | Partners.HostBonus, HostExtra | |
| Good team | 5% more each job, up to 15% | Partners.TeamStep | |
| Handing a job to the Fixer's crew | 15% of the job | Crew.Perks, fixer Cut | |
| Walking away from a police sting | 35% of the job | Stings.ThanksShare | |

## Tutorial (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| First delivery | $700 | Guide.Payout | |
| Losing the rival on the way | $300 | Guide.Bonus | |

## Big jobs (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| Docks or airfield heist, all 6 crates | $69,000 for the whole crew ($11,500 a crate) | Heist.PayPerCrate | |
| ...without an alarm | 10% more ($75,900) | Heist.QuietShare | |
| ...in a car or plane (4 crates) | $46,000 for the whole crew | Heist.Plan | |
| ...when the Talker makes the sale | 10% more | Heist.Roles.TalkerShare | |
| Casino vault, all 10 bags | $130,000 for the whole crew ($13,000 a bag) | `src/shared/Casino.luau`, BagWorth | |
| ...without an alarm | 15% more ($149,500) | `src/shared/Casino.luau`, QuietShare | |
| Freight train load | $31,000 | `src/shared/Rail.luau`, Pay | |
| Hot drop crate | $20,000, and $8,000 for each crewmate close by | Events.HotDrop | |

Casino groundwork pays clean money: Look It Over $5,000, Dry Cleaning $7,500, Pit Boss $10,000, Heavy Machinery $10,000 (`src/shared/Missions.luau`).

## Convoys: "shoot the van" (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| Van | $7,000 to $12,000 | Rooks.Convoy.Pay | |
| Van with a guard car | $9,800 to $16,800 (1.4x) | Rooks.Convoy.Rides | |
| Armored van | $9,100 to $15,600 (1.3x) | Rooks.Convoy.Rides | |
| Getaway car | $6,300 to $10,800 (0.9x) | Rooks.Convoy.Rides | |

## Robberies

| What | Now | Setting | New |
|---|---|---|---|
| Cashier's drawer | $4,000 to $7,000 | Robbery.Kinds.cash | |
| Deposit boxes | $2,500 to $5,000 | Robbery.Kinds.deposit | |
| Safe | $4,000 to $7,500 | Robbery.Kinds.safe | |
| Vault cash | $20,000 to $32,500 | Robbery.Kinds.vault | |
| Any of those with the alarm cut | 1.3x | Robbery.Quiet.CashFactor | |
| Display case or jewelry box | A hot tray of watches or box of jewels ($1,750 or $4,250 at the fence) | Robbery.Kinds | |
| Painting | A hot old master ($6,750 at the fence) | Robbery.Kinds | |

## Selling goods to the fence (dirty cash)

Values are in `src/server/Market/Goods.luau`. The fence keeps 30% (Fence.Cut), and hot goods fetch 55% of the rest (Fence.HotScale).

| Goods | Value | Clean | Hot | Fake | New |
|---|---|---|---|---|---|
| Gold watch | $900 | $630 | $350 | $60 | |
| Laptops | $1,600 | $1,120 | $620 | $110 | |
| Jewelry | $2,200 | $1,540 | $850 | $150 | |
| Painting | $3,500 | $2,450 | $1,350 | $250 | |
| Tray of watches | $4,500 | $3,150 | $1,750 | $300 | |
| Box of jewels | $11,000 | $7,700 | $4,250 | $750 | |
| Old master | $17,500 | $12,250 | $6,750 | $1,200 | |
| Gold bars | $36,000 | $25,200 | $13,850 | $2,500 | |
| Skimmed cargo, each unit: Routine | $230 | $160 | $90 | | |
| Skimmed cargo, each unit: Standard | $280 | $200 | $110 | | |
| Skimmed cargo, each unit: High-value | $370 | $260 | $140 | | |

The price drops 6% with each one you sell, and recovers. When a skim comes out, a rival may pay you 60% of what you kept.

## Stories (clean money, once each)

| Story | Now | New |
|---|---|---|
| A Favor for Mags | $7,500 | |
| Somebody Else's Van | $12,500 | |
| Eyes Open | $15,000 | |
| Slow Leak | $20,000 | |
| Tail Lights | $25,000 | |
| Loud Neighbors | $30,000 | |
| The Getaway | $40,000 | |
| Nobody Knew | $45,000 | |
| The Ledger | $50,000 | |
| Old Friends | $60,000 | |
| Say It to My Face | $60,000 (and $25,000 dirty for one choice) | |
| Rook Takes Nothing | $125,000 | |
| The Long Look, Barn Find, One Last Lap | $40,000 each | |
| Marina's tale, parts 1 to 7 | $12,500 $15,000 $17,500 $20,000 $15,000 $22,500 $45,000 | |
| Nadia's tale, parts 1 to 7 | $12,500 $15,000 $17,500 $17,500 $15,000 $25,000 $50,000 | |
| Boone's tale, parts 1 to 7 | $12,500 $15,000 $20,000 $20,000 $17,500 $22,500 $50,000 | |
| June's tale, parts 1 to 3 | $30,000 $40,000 $100,000 | |
| Ellis's chair | $30,000 | |
| The last lap at Prairie Speedway | $35,000 | |
| Mr. Pell's honey | $25,000 | |

Altogether $1,327,500. In `src/shared/Missions.luau` and `src/shared/Tales/`.

## Small things

| What | Now | Setting | New |
|---|---|---|---|
| Hitchhiker | $800 to $2,400 by distance | `src/shared/Roadside.luau` | |
| ...who's in a band | $1,200 to $3,800 | same | |
| ...who's on the run | $2,300 to $7,100 | same | |
| ...who's an off-duty officer | $500 to $1,400 | same | |
| Fixing a breakdown | $1,400 | same | |
| Taking the tools instead | $1,800 | same | |
| Keeping the dropped crate | $2,600 | same | |
| Returning it | $1,000 | same | |
| Fast Freddy's bet | Put in $500, get $2,500 back | same | |
| Stunt jump, drift area or speed trap | $2,000 each, once (14 of them) | Stunts.Pay | |
| Car meet win | $1,200 clean, every 20 minutes at most | Backlot.MeetPrize | |
| Police shift: each call | $880 clean | Patrol.CallPay | |
| Police shift: arresting a player | $1,000 to $2,600 clean | Patrol.ArrestPay | |

Ducks, feats, pool, darts, the arcade machines and the arena pay nothing.

## Street races (dirty cash)

Racing three computer-run racers. Prizes include your own buy-in, and the pot is 25% bigger at night.

| Your rank | Buy-in | First | Second | New |
|---|---|---|---|---|
| Courier | $100 | $700 | $300 | |
| Runner | $200 | $700 | $300 | |
| Hauler | $500 | $1,750 | $750 | |
| Captain | $1,000 | $3,500 | $1,500 | |
| Kingpin | $2,000 | $7,000 | $3,000 | |

Settings: Races.BuyIn, HouseShare, Second, NightBonus.

## Other players (dirty cash)

| What | Now | Setting | New |
|---|---|---|---|
| Knocking someone out | 10% of their dirty cash, $10,000 at most | Pvp.CashShare, CashMax | |
| Delivering a load you robbed | 50% of its worth | Pvp.StolenShare | |
| Price on a head | $5,000, up $2,500 each time, $20,000 at most | Pvp.Price | |
| Outlasting a price on your own head | 50% of it | Pvp.Price.SurviveShare | |
| Breaking into a till | 30% of it, $60,000 at most (15% with a floor safe) | Fronts.Break | |
| Stopping a Rooks shakedown | $3,500 | Fronts.Shakedown.Reward | |
| Informing on your syndicate | $8,000, $16,000 or $25,000 clean | Outfits.Notoriety | |

## Player syndicates

A load is worth an ordinary car job times the size of the operation. The driver gets 40%, 55% or 70%, and the rest goes to the treasury after running costs.

| Operation | Loads | Load worth | Driver gets | Bonus for a clean sweep | New |
|---|---|---|---|---|---|
| Small shipment | 3 | about $9,700 (2.5x) | $3,900 to $6,800 | about $4,350 | |
| Big shipment | 6 | about $11,600 (3x) | $4,650 to $8,100 | about $10,450 | |
| Major operation | 10 | about $13,500 (3.5x) | $5,400 to $9,450 | about $20,300 | |
| Player convoy | 1 | about $17,200 (2.2x a van job) | all of it | Each escort gets 35% on top (about $6,000) | |

Settings: Outfits.Ops, PayShares, SweepBonus and Pvp.Convoy.

## Your own businesses

| Business | Customers leave (clean) | Dirty cash it cleans | Its cut | New |
|---|---|---|---|---|
| Car wash | $200 a minute, stops at $8,000 | $1,800 a minute | 10% | |
| Diner | $400 a minute, stops at $16,000 | $3,400 a minute | 10% | |
| Arcade | $750 a minute, stops at $30,000 | $6,000 a minute | 10% | |
| Office hideout | none | $1,200 a minute, or $3,600 if busy | 10%, or 20% | |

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
| Voltaic | $240,000 | |
| Boat | $45,000 (repair $4,500) | |
| Plane | $320,000 (repair $14,000) | |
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
| Hired driver's wage | $1,250 to $3,250 a load, by skill | |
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

Free. Going over any of these gets the deposit flagged: heat now, and a police record.

| Rank | In 30 minutes | One deposit, under | Deposits | New |
|---|---|---|---|---|
| Courier | $10,000 | $6,000 | 4 | |
| Runner | $30,000 | $16,000 | 5 | |
| Hauler | $75,000 | $40,000 | 6 | |
| Captain | $175,000 | $90,000 | 8 | |
| Kingpin | $400,000 | $200,000 | 10 | |

Setting: Bank.Limits.
