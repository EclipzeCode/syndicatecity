# Money list

Everything you can buy and every way to make money, as of December 26, 2026. Dirty cash is what you carry. Clean money is in the bank.

- [What you can buy](#what-you-can-buy)
- [Ways to make money](#ways-to-make-money)
- [Losing it, and cleaning it](#losing-it-and-cleaning-it)

To change something, just say it in chat. "Setting" is where the number lives: unless it names another file, that's `src/shared/Config.luau`.

# What you can buy

Something your rank can't buy yet still shows in the shops, with the rank it needs. Anything you already own stays yours.

| Rank | Vehicles | Guns | Guns you can carry | Property | Tales | Also |
|---|---|---|---|---|---|---|
| Courier | Sedan | Pistol | 1 | Motel room, caches | Mags's work, the short tales you come across | |
| Runner | Motorcycle | Revolver | 1 | Woods cabin, car wash | Marina's | |
| Hauler | Van, Kestrel | Shotgun, lever-action | 2 | Warehouse | Nadia's | Founding a syndicate, race engine |
| Captain | Boat, Seraph | Double-barrel, burst rifle | 2 | Office, diner | Boone's | Armor plates, the casino vault |
| Kingpin | Plane, Voltaic | Compact SMG, marksman rifle | 3 | Compound, arcade | June's | Syndicate stronghold, Kraken wraps |

## Vehicles (clean)

| Vehicle | Price |
|---|---|
| Sedan | Free |
| Motorcycle (Runner) | $6,500 |
| Van (Hauler) | $8,000 |
| Kestrel (Hauler) | $65,000 |
| Seraph (Captain) | $105,000 |
| Voltaic (Kingpin) | $240,000 |
| Boat (Captain) | $45,000, and $4,500 to repair a sunk one |
| Plane (Kingpin) | $320,000, and $14,000 to repair a crashed one |
| Gas, most cars | $1 for each 1% |
| Gas, boats | $5 for each 1% |
| Gas, supercars | $10 for each 1% |
| Gas, planes | $100 for each 1% ($10,000 a tank) |

Settings: Dealership.Cars, Dealership.Craft and Vehicles.Fuel.

## Car parts (dirty, for each car)

At the repair shops in Pinehaven and Joule Junction, or under Upgrades at Midnight Body Shop in Slackwater.

| Part | Price |
|---|---|
| Improved brakes | $6,000 |
| Boost | $7,500 |
| Off-road tires | $9,000 |
| Sports tires | $10,500 |
| Run-flat tires | $12,000 |
| Lowered | $12,000 |
| Lifted | $12,000 |
| Torque engine | $13,500 |
| Light shell | $15,000 |
| Race engine (Hauler) | $18,000 |
| Aero kit (supercars) | $18,000 |
| Engine tune (supercars) | $22,500 |
| Armor plates (Captain) | $24,000 |
| Long-range tank (twice as far on a tank) | $25,000 |

Settings: Dealership.Boost and Dealership.Parts.

## Car looks at the showroom (clean)

Bought once, then free on every car they fit.

| Kind | Look | Price |
|---|---|---|
| Paint | Any color, each change | $1,500 |
| Finish | Matte | $4,000 |
| Finish | Metallic | $8,000 |
| Livery | Racing stripes | $12,000 |
| Livery | Two-tone | $12,000 |
| Wheels | Blade | $5,000 |
| Wheels | Deep dish | $9,000 |
| Wheels | Mesh | $15,000 |
| Underglow | Cyan | $10,000 |
| Underglow | Violet | $10,000 |
| Underglow | Pink | $10,000 |
| Underglow | Lime | $10,000 |
| Underglow | Amber | $10,000 |
| Underglow | White | $10,000 |
| Horn | Big rig | $2,500 |
| Horn | Beep beep | $2,500 |

In `src/shared/Looks.luau` (paint: Dealership.PaintPrice). Pearl, Chrome, Turbine and the other looks without a price are earned from feats and stories, never sold.

## Slackwater: Midnight Body Shop (dirty)

For cars, and most of it for boats and planes too. Bought once, then free on everything it fits.

| Kind | Look | Price |
|---|---|---|
| Paint | Any color, each change | $2,000 |
| Finish | Rust bucket | $6,000 |
| Finish | Tread plate | $9,000 |
| Finish | Foil | $14,000 |
| Wrap | Night camo | $28,000 |
| Wrap | Dune camo | $28,000 |
| Wrap | Shattered | $30,000 |
| Wrap | Dazzle ship | $32,000 |
| Wrap | Ooze | $32,000 |
| Wrap | Pink spill | $32,000 |
| Wrap | Hot rod | $36,000 |
| Wrap | Ghost flames | $36,000 |
| Wrap | Riptide | $40,000 |
| Wrap | Kraken (Kingpin) | $50,000 |
| Wrap | Red kraken (Kingpin) | $50,000 |
| Moving underglow | Heartbeat | $36,000 |
| Moving underglow | Deep water | $36,000 |
| Moving underglow | Dusk | $36,000 |
| Moving underglow | Spectrum | $60,000 |
| Window tint | Limo black | $6,000 |
| Window tint | Amber | $10,000 |
| Window tint | Ruby | $10,000 |
| Window tint | Violet | $10,000 |
| Window tint | Sea glass | $10,000 |
| Window tint | Mirror | $16,000 |
| Tire smoke | Black | $12,000 |
| Tire smoke | Red | $12,000 |
| Tire smoke | Gold | $12,000 |
| Tire smoke | Green | $12,000 |
| Tire smoke | Blue | $12,000 |
| Tire smoke | Pink | $12,000 |
| Tire smoke | Spectrum | $30,000 |
| Exhaust flames | Backfire | $16,000 |
| Exhaust flames | Blue | $20,000 |
| Exhaust flames | Green | $20,000 |
| Exhaust flames | Violet | $20,000 |
| Exhaust flames | Pink | $20,000 |
| Plate | Your own words | $24,000 |

In `src/shared/Looks.luau` (paint: BodyShop.PaintPrice).

## Slackwater: Dead Reckoning Arms (dirty)

| Gun | Price | Rank | Damage | Headshot | Fire rate | DPS |
|---|---|---|---|---|---|---|
| Pistol | Free, everyone has one | | 15 | 30 | 3.3 per sec | 50 |
| Revolver | $12,000 | Runner | 30 | 60 | 1.6 per sec | 48 |
| Shotgun | $15,000 | Hauler | 56 up close | 78 up close | 1.1 per sec | 59 |
| Lever-action | $45,000 | Hauler | 34 | 68 | 1.2 per sec | 40 |
| Double-barrel | $38,000 | Captain | 45 up close | 63 up close | 2.5 per sec | 113 |
| Burst rifle | $48,000 | Captain | 3 x 11 | 3 x 22 | 4.8 per sec | 53 |
| Compact SMG | $100,000 | Kingpin | 9 | 18 | 7.7 per sec | 69 |
| Marksman rifle | $120,000 | Kingpin | 60 | 120 | 0.6 per sec | 35 |

DPS is damage times fire rate, up close with every shot landing and reloading left out. The double-barrel's lasts two shots.

Couriers and Runners carry 1 gun at a time, Haulers and Captains 2, Kingpins 3. The rest wait at home: swap them in the phone's Market app or at the shop. Setting: GunShop.Carry.

A finish is bought once and goes on every gun.

| Gun finish | Price |
|---|---|
| Night shift | $5,000 |
| Bone | $8,000 |
| Low tide | $12,000 |
| Oxblood | $16,000 |
| Last bribe | $50,000 |

Settings: Market.Items and GunShop.FinishPrices.

## Black market, on the phone (dirty)

Prices rise a little as people buy, and by up to 30% with heat.

| Item | Price | Rank | Most you can hold |
|---|---|---|---|
| Smoke | $500 | Runner | 4 |
| Disguise | $900 | | 3 |
| Spikes | $1,000 | Captain | 4 |
| Jerrycan | $1,200 | | 2 |
| Fake plates | $1,400 | | 3 |
| Vest | $1,800 | Hauler | 2 |
| Burner phone | $1,800 | | 2 |
| Baton | $2,400 | Runner | 1 |
| EMP | $3,000 | Kingpin | 2 |
| Police scanner | $5,000 | | 1 |
| Hidden compartment | $8,000 | | 1 |

Setting: Market.Items.

## Slackwater: the night market (dirty)

Four stalls on the quay, from dusk to dawn, with two things from the list above on each. Everything's 10% under the phone's list price, and one thing a night is 30% under. Demand and heat don't change it, and you get it on the spot. The same ranks and limits apply. Setting: Slackwater.NightMarket.

## Places to stay and stash

| Place | Price | Paid in |
|---|---|---|
| Motel room | $1,500 a day | either |
| Downtown apartment | $7,500 a day | either |
| Buried cache | $300 | dirty |
| Locker | $1,000 | dirty |
| Car trunk stash | $2,500 | dirty |
| Woods cabin (Runner) | $25,000 | clean |
| ...its vault | $10,000 | clean |
| ...its lookout | $8,000 | clean |
| Warehouse (Hauler) | $90,000 | clean |
| ...its vault | $35,000 | clean |
| ...its lookout | $25,000 | clean |
| Office (Captain) | $220,000 | clean |
| ...its vault | $60,000 | clean |
| ...its lookout | $30,000 | clean |
| Compound (Kingpin; its own walled lot by Slackwater; holds $1,500,000 and 300 items) | $600,000 | clean |
| ...its vault | $150,000 | clean |
| ...its lookout | $90,000 | clean |

Settings: Crew.CrashPads, Hideouts.Kinds and Hideouts.Caches. Hideouts sell back for 50%.

## Businesses (clean)

| What | Price |
|---|---|
| Car wash (Runner) | $80,000 |
| Diner (Captain) | $180,000 |
| Arcade (Kingpin) | $340,000 |
| Floor safe | 20% of the business's price ($16,000, $36,000 or $68,000) |
| Doorman | 25% ($20,000, $45,000 or $85,000) |
| More staff | 30% ($24,000, $54,000 or $102,000) |
| Planters | $2,000 |
| String lights | $4,000 |
| Tables | $5,000 |
| Wobbly man | $8,000 |
| Roof star | $12,000 |
| Golden fish | $20,000 |
| Fountain | $30,000 |
| Repainting | $1,000 |

Setting: Fronts. Businesses sell back for 60%.

## Player syndicate

| What | Price |
|---|---|
| Founding one (Hauler) | $100,000 clean |
| Cabin headquarters | $60,000 |
| Warehouse headquarters | $180,000 |
| Office headquarters | $300,000 |
| Stronghold (Kingpin; its own walled lot by Slackwater; holds 400) | $750,000 |
| Lounge | $25,000 |
| Trophy room | $40,000 |
| Lookout | $45,000 |
| Bigger vault | $50,000 |
| Garage | $60,000 |
| Workshop | $70,000 |
| Hired driver's wage | $1,250 to $3,250 a load, by skill |
| Background check | $1,500 |
| Finding out who talked | $10,000 |

Setting: Outfits. All but the founding fee comes out of the treasury.

## Services

| What | Price | Paid in | Setting |
|---|---|---|---|
| Route: The Raft (Runner) | $1,500 for 8 trips | dirty | `src/shared/Routes.luau` |
| Route: The Old Mine Road (Hauler) | $4,000 for 8 trips | dirty | `src/shared/Routes.luau` |
| Route: Dusty's Airstrip (Captain) | $9,000 for 6 trips | dirty | `src/shared/Routes.luau` |
| Route: The Undertow (Hauler) | $6,000 for 8 trips | dirty | `src/shared/Routes.luau` |
| A convoy tip at the Drowned Anchor (Runner) | $3,000, every 15 minutes | dirty | Slackwater.Bar |
| Bent cop on the payroll | $1,500 for 20 minutes | dirty | Insider.HirePrice |
| Making evidence disappear | $300 and up | dirty | Insider.KillBase |
| Bribing a patrol | $300 to $1,800, double in a chase | dirty | Bribe |
| Alibi from the office staff | $3,000 | clean | Hideouts.Front.AlibiPrice |
| Heist help: bent cop | $1,200 | dirty | Heist.Plan |
| Heist help: lookout | $600 | dirty | Heist.Plan |
| Blowing the jail wall | $600 | dirty | Jail.Blast.Cost |
| Bail | $10 for each second left, $500 or more | clean | Jail.Bail |
| Breakout by a syndicate | $12 for each second left, $1,000 or more | clean | Jail.BreakoutFeePerSecond |

# Ways to make money

## At a glance

| Way to make money | Pays | Rank |
|---|---|---|
| Backpack jobs | $400 to $950 | Courier |
| Car jobs | $750 to $15,800 | Runner |
| Van jobs | $3,000 to $24,450 | Hauler |
| Boat jobs | $4,500 to $37,850 | Captain |
| Plane jobs | $8,450 to $75,050 | Kingpin |
| Skimming | 1.5x the share of the job's pay you keep | |
| Heists | $46,000 to $75,900 for the crew | |
| Casino vault | $130,000 to $149,500 for the crew | Captain |
| Freight train | $31,000 | |
| Convoys | $18,900 to $50,400 | |
| Robberies | $2,500 to $32,500, 1.3x with the alarm cut | |
| Rival yards in Slackwater | $10,000 to $19,000 a stash | Hauler |
| Gil's loads at the Drowned Anchor | 1.9x a car or van job, every 12 minutes | Runner |
| Stories | $7,500 to $125,000 each, once | |
| Your own business | $400 to $1,500 a minute | |
| Breaking into someone's business | 30% of its till, up to $60,000 | |
| Street races | $1,400 to $14,000 for first | |
| Knocking out other players | up to $100,000 | Runner |
| Player syndicate loads | $3,900 to $9,450 for each member on | |

## Contracts (dirty cash)

What 300 fresh jobs of each kind were worth, before bonuses. "Usual range" leaves out the lowest and highest 5%.
Car and van numbers include the 22% of jobs marked high-risk, which pay 1.4x.

| Job | Rank | Average | Usual range |
|---|---|---|---|
| Backpack | Courier | $650 | $400 to $950 |
| Car, Routine | Runner | $1,300 | $750 to $1,950 |
| Car, Standard | Runner | $3,280 | $1,700 to $5,550 |
| Car, High-value | Runner | $9,820 | $5,300 to $15,800 |
| Van, Standard | Hauler | $5,380 | $3,000 to $8,500 |
| Van, High-value | Hauler | $16,090 | $8,950 to $24,450 |
| Boat, Routine | Captain | $8,450 | $4,500 to $12,100 |
| Boat, Standard | Captain | $19,260 | $10,450 to $27,800 |
| Boat, High-value | Captain | $28,900 | $21,100 to $37,850 |
| Plane, Routine | Kingpin | $12,010 | $8,450 to $15,550 |
| Plane, Standard | Kingpin | $25,750 | $18,550 to $35,400 |
| Plane, High-value | Kingpin | $55,170 | $40,200 to $75,050 |

A job's pay is: tier range x kind x syndicate x distance x cargo x (Joule Junction) x (high-risk).

| Part | Pays | Setting |
|---|---|---|
| Routine range | $700 to $1,300 | Jobs.Tiers, Payout |
| Standard range | $1,300 to $2,300 | Jobs.Tiers, Payout |
| High-value range | $3,600 to $5,850 | Jobs.Tiers, Payout |
| Backpack / car / van / boat / plane | 0.55x / 1x / 1.7x / 6.8x / 9.6x (boat and plane High-value: two thirds of that) | Jobs.Kinds, PayScale and HighValueScale |
| Saltline / Marlow / Ridgeback | 0.85x / 1.15x / 1.4x | `src/server/Jobs/Syndicates.luau`, generosity |
| Long routes | up to 1.6x | Jobs.DistancePay |
| Joule Junction | 1.3x | Jobs.Premium |
| High-risk | 1.4x | Pvp.HighRisk.PayScale |
| Gil's loads in Slackwater (always high-risk) | 1.9x, in place of the 1.4x | Slackwater.Bar |
| Cargo: fragile, heavy | 1.15x | Runs.Traits, PayScale |
| Cargo: timed | 1.2x | Runs.Traits, PayScale |
| Cargo: hot | 1.25x | Runs.Traits, PayScale |
| Cargo: goat / piano / ice / ticking crate | 1.3x / 1.4x / 1.45x / 1.5x | Runs.Traits, PayScale |

How it's paid:

| Terms | Pays | Setting |
|---|---|---|
| Stated amount | 100% | |
| Paid upfront | 75% | Payments.UpfrontScale |
| Surprise amount | 70% to 125%, and 12% of the time 180% to 260% | Payments.UndisclosedPay, BigPay |
| Paid in goods | 185% in goods; the fence keeps 30% | Payments.ItemsScale |
| Scam | 20% to 50% of the promise, or 0% to 15% if it was a surprise amount | Payments.ShortPay, Pittance |

## Extras on top of a contract

| Extra | Pays | Setting |
|---|---|---|
| Your rank: Courier / Runner / Hauler / Captain / Kingpin | 0% / 5% / 10% / 20% / 30% | Progression.PayBonus |
| Fast, smooth | 10% each | Runs.BonusShares |
| Never followed by the police | 50% | Runs.BonusShares |
| Hot streak (goes in a pot) | 30% on the 2nd delivery, then 10% more each, up to 60% | Runs.Streak |
| Dropoff moves on the way | 20% | Runs.Surprises.ReroutePay |
| Shaking off a rival's chase | 15% | Runs.Surprises.ChasePay |
| Selling to the rival's buyer instead | 200% of the job | Runs.Surprises.OfferPay |
| Going through a police crackdown | 25% | Events.Crackdown.PayShare |
| Your syndicate holds the district | 20% | Pvp.Turf.PayShare |
| Lieutenant of that syndicate | 20% | Crew.Lieutenant.PayBonus |
| Tale endings | Marina 15%, Nadia 15%, Boone 18% more or 10% less | `src/server/Jobs/Endings.luau` |
| Friend along: what the friend gets | 200% of the job (170% with 3 of you, 140% with 4) | Partners.PayShare |
| Friend along: what you get on top | 100% (so 200% in all), and 5% for each extra person | Partners.HostBonus, HostExtra |
| Good team | 5% more each job, up to 15% | Partners.TeamStep |
| Handing a job to the Fixer's crew | 15% of the job | Crew.Perks, fixer Cut |
| Walking away from a police sting | 35% of the job | Stings.ThanksShare |

## Tutorial (dirty cash)

| What | Pays | Setting |
|---|---|---|
| First delivery | $700 | Guide.Payout |
| Losing the rival on the way | $300 | Guide.Bonus |

## Big jobs (dirty cash)

| What | Pays | Setting |
|---|---|---|
| Docks or airfield heist, all 6 crates | $69,000 for the whole crew ($11,500 a crate) | Heist.PayPerCrate |
| ...without an alarm | 10% more ($75,900) | Heist.QuietShare |
| ...in a car or plane (4 crates) | $46,000 for the whole crew | Heist.Plan |
| ...when the Talker makes the sale | 10% more | Heist.Roles.TalkerShare |
| Casino vault, all 10 bags | $130,000 for the whole crew ($13,000 a bag) | `src/shared/Casino.luau`, BagWorth |
| ...without an alarm | 15% more ($149,500) | `src/shared/Casino.luau`, QuietShare |
| Freight train load | $31,000 | `src/shared/Rail.luau`, Pay |
| Hot drop crate | $20,000, and $8,000 for each crewmate close by | Events.HotDrop |

Casino groundwork pays clean money: Look It Over $5,000, Dry Cleaning $7,500, Pit Boss $10,000, Heavy Machinery $10,000 (`src/shared/Missions.luau`).

## Convoys: "shoot the van" (dirty cash)

| What | Pays | Setting |
|---|---|---|
| Van | $21,000 to $36,000 | Rooks.Convoy.Pay |
| Van with a guard car | $29,400 to $50,400 (1.4x) | Rooks.Convoy.Rides |
| Armored van | $27,300 to $46,800 (1.3x) | Rooks.Convoy.Rides |
| Getaway car | $18,900 to $32,400 (0.9x) | Rooks.Convoy.Rides |

## Robberies

| What | Pays | Setting |
|---|---|---|
| Cashier's drawer | $4,000 to $7,000 | Robbery.Kinds.cash |
| Deposit boxes | $2,500 to $5,000 | Robbery.Kinds.deposit |
| Safe | $4,000 to $7,500 | Robbery.Kinds.safe |
| Vault cash | $20,000 to $32,500 | Robbery.Kinds.vault |
| Any of those with the alarm cut | 1.3x | Robbery.Quiet.CashFactor |
| Display case or jewelry box | A hot tray of watches or box of jewels ($1,750 or $4,250 at the fence) | Robbery.Kinds |
| Painting | A hot old master ($6,750 at the fence) | Robbery.Kinds |

## Rival yards in Slackwater (dirty cash)

Knock out the guards, then empty the stash. Each fills up again after 25 minutes, and whoever emptied it has to wait that long on any server.

| Yard | Guards | Pays | Setting |
|---|---|---|---|
| The Rooks | 4 | $14,000 to $19,000 | RivalYards.Yards |
| The Copperheads | 4 | $13,000 to $18,000 | RivalYards.Yards |
| The Saltline Crew | 3 | $10,000 to $14,000, and 8 reputation with them | RivalYards.Yards |
| Friends helping, each | | 40% on top | RivalYards.MateShare |

## Skimming (dirty cash)

Keep some of a load at the dropoff and sell it to the fence. The bigger the share you keep, the likelier you're caught.

Each unit you keep is worth its share of the job's pay x 1.5, hot or not. Its price drops 6% with each one you sell, and recovers. If nobody notices, you're still paid for the whole job too.

| On a $10,000 job of 10 units | From the job | From the fence | In all |
|---|---|---|---|
| Hand it all over | $10,000 | | $10,000 |
| Keep 3, not noticed | $10,000 | about $4,200 | about $14,200 |
| Keep 3, caught | $7,000 | about $4,200, less a fine of about $1,800 | about $9,400 |

If it comes out, a rival may pay you 20% of what you kept. If you're caught, you're paid only for what you handed over, lose reputation and owe a fine of 40% of what you kept. Settings: Skim.Premium and Retaliation.

## Selling goods to the fence (dirty cash)

Values are in `src/server/Market/Goods.luau`. The fence keeps 30% (Fence.Cut), and hot goods fetch 55% of the rest (Fence.HotScale).

| Goods | Value | Clean | Hot | Fake |
|---|---|---|---|---|
| Gold watch | $900 | $630 | $350 | $60 |
| Laptops | $1,600 | $1,120 | $620 | $110 |
| Jewelry | $2,200 | $1,540 | $850 | $150 |
| Painting | $3,500 | $2,450 | $1,350 | $250 |
| Tray of watches | $4,500 | $3,150 | $1,750 | $300 |
| Box of jewels | $11,000 | $7,700 | $4,250 | $750 |
| Old master | $17,500 | $12,250 | $6,750 | $1,200 |
| Gold bars | $36,000 | $25,200 | $13,850 | $2,500 |

The price drops 6% with each one you sell, and recovers.

Hester at Last Chance Pawn in Slackwater buys everything you're carrying at once, for 15% more than this (Slackwater.Pawn).

## Stories (clean money, once each)

| Story | Pays |
|---|---|
| A Favor for Mags | $7,500 |
| Somebody Else's Van | $12,500 |
| Eyes Open | $15,000 |
| Slow Leak | $20,000 |
| Tail Lights | $25,000 |
| Loud Neighbors | $30,000 |
| The Getaway | $40,000 |
| Nobody Knew | $45,000 |
| The Ledger | $50,000 |
| Old Friends | $60,000 |
| Say It to My Face | $60,000 (and $25,000 dirty for one choice) |
| Rook Takes Nothing | $125,000 |
| The Long Look, Barn Find, One Last Lap | $40,000 each |
| Marina's tale (Runner), parts 1 to 7 | $12,500 $15,000 $17,500 $20,000 $15,000 $22,500 $45,000 |
| Nadia's tale (Hauler), parts 1 to 7 | $12,500 $15,000 $17,500 $17,500 $15,000 $25,000 $50,000 |
| Boone's tale (Captain), parts 1 to 7 | $12,500 $15,000 $20,000 $20,000 $17,500 $22,500 $50,000 |
| June's tale (Kingpin), parts 1 to 3 | $30,000 $40,000 $100,000 |
| Ellis's chair | $30,000 |
| The last lap at Prairie Speedway | $35,000 |
| Mr. Pell's honey | $25,000 |
| Day Twenty-Nine, parts 1 to 3 | $12,500 $15,000 $30,000 |

Altogether $1,385,000. In `src/shared/Missions.luau` and `src/shared/Tales/`.

## Small things

| What | Pays | Setting |
|---|---|---|
| Hitchhiker | $800 to $2,400 by distance | `src/shared/Roadside.luau` |
| ...who's in a band | $1,200 to $3,800 | same |
| ...who's on the run | $2,300 to $7,100 | same |
| ...who's an off-duty officer | $500 to $1,400 | same |
| Fixing a breakdown | $1,400 | same |
| Taking the tools instead | $1,800 | same |
| Keeping the dropped crate | $2,600 | same |
| Returning it | $1,000 | same |
| Fast Freddy's bet | Put in $500, get $2,500 back | same |
| Stunt jump, drift area or speed trap | $2,000 each, once (14 of them) | Stunts.Pay |
| Car meet win | $1,200 clean, every 20 minutes at most | Backlot.MeetPrize |
| Police shift: each call | $880 clean | Patrol.CallPay |
| Police shift: arresting a player | $1,000 to $2,600 clean | Patrol.ArrestPay |

Ducks, feats, pool, darts, the arcade machines and the arena pay nothing.

## Street races (dirty cash)

Racing three computer-run racers. The pot is twice what went in, your own buy-in included, and 25% bigger at night.

| Your rank | Buy-in | First | Second |
|---|---|---|---|
| Courier | $100 | $1,400 | $600 |
| Runner | $200 | $1,400 | $600 |
| Hauler | $500 | $3,500 | $1,500 |
| Captain | $1,000 | $7,000 | $3,000 |
| Kingpin | $2,000 | $14,000 | $6,000 |

Settings: Races.PrizeScale, BuyIn, HouseShare, Second, NightBonus.

## Other players (dirty cash)

| What | Pays | Setting |
|---|---|---|
| Knocking someone out | 20% of their dirty cash, plus 5% of their Bounty (net worth, on the leaderboard; it doesn't come out of their pocket) | Pvp.CashShare, BountyShare |
| ...at most, by your rank | Runner $25,000, Hauler $45,000, Captain $70,000, Kingpin $100,000 | Pvp.KnockoutMax |
| ...the same person | 3 times a day | Pvp.PaysPerDay |
| Delivering a load you robbed | 50% of its worth | Pvp.StolenShare |
| Price on a head | $10,000, up $5,000 each time, $40,000 at most. On top of the knockout, $100,000 at most together | Pvp.Price |
| Outlasting a price on your own head | 50% of it | Pvp.Price.SurviveShare |
| Breaking into a till | 30% of it, $60,000 at most (15% with a floor safe) | Fronts.Break |
| Stopping a Rooks shakedown | $7,000 | Fronts.Shakedown.Reward |
| Informing on your syndicate | $8,000, $16,000 or $25,000 clean | Outfits.Notoriety |

## Player syndicates

A load is worth an ordinary car job times the size of the operation. Every member who was in the server when the load was taken gets 40%, 55% or 70% of it, whoever drives. The treasury gets the rest, once, after running costs.

| Operation | Loads | Load worth | Each member gets | Bonus for a clean sweep |
|---|---|---|---|---|
| Small shipment | 3 | about $9,700 (2.5x) | $3,900 to $6,800 | about $4,350 |
| Big shipment | 6 | about $11,600 (3x) | $4,650 to $8,100 | about $10,450 |
| Major operation | 10 | about $13,500 (3.5x) | $5,400 to $9,450 | about $20,300 |
| Player convoy | 1 | about $51,700 (6.6x a van job) | all of it, to whoever drives | Each escort gets 35% on top (about $18,100) |

Settings: Outfits.Ops, PayShares, SweepBonus and Pvp.Convoy.

## Your own businesses

| Business | Customers leave (clean) | Dirty cash it cleans | Its cut |
|---|---|---|---|
| Car wash | $400 a minute, stops at $16,000 | $1,800 a minute | 10% |
| Diner | $800 a minute, stops at $32,000 | $3,400 a minute | 10% |
| Arcade | $1,500 a minute, stops at $60,000 | $6,000 a minute | 10% |
| Office hideout | none | $1,200 a minute, or $3,600 if busy | 10%, or 20% |

"Flat out" cleans 1.8x as fast for a 15% cut. Settings: Fronts.Kinds, Fronts.Paces and Hideouts.Front.

# Losing it, and cleaning it

## Trouble

| What | Costs you | Paid in | Setting |
|---|---|---|---|
| Arrested | 25% of your dirty cash | dirty | Police.BustFinePercent |
| Sent to jail | All the dirty cash you carry | dirty | |
| Caught by a hit squad | 40% of your dirty cash | dirty | Retaliation.RobShare |
| Caught skimming | A fine of 40% of what you kept is worth, $300 or more | next payouts | Retaliation.FineMultiplier |
| Bounty on you | What you kept is worth, $1,500 or more | dirty | Retaliation.BountyMultiplier |

## Cleaning dirty cash at the bank

Free. Going over any of these gets the deposit flagged: heat now, and a police record.

| Rank | In 30 minutes | One deposit, under | Deposits |
|---|---|---|---|
| Courier | $10,000 | $6,000 | 4 |
| Runner | $30,000 | $16,000 | 5 |
| Hauler | $75,000 | $40,000 | 6 |
| Captain | $175,000 | $90,000 | 8 |
| Kingpin | $400,000 | $200,000 | 10 |

Setting: Bank.Limits.
