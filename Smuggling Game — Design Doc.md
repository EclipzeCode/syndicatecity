# Smuggling Game — Design Doc

Oct 17, 2026 · @Vrishank Madishetty

## Overview

A Roblox crime game where players smuggle cargo for crime syndicates without drawing police attention, and progress by surviving bigger and bigger jobs. Every job is a gamble on two fronts: whether the syndicate pays, and whether the police are building a case.

**Pillars**

- **Risk you can read.** Scams, stings and police attention have warning signs. Skilled players learn to spot them.
- **Trust is the currency.** Syndicates, contractors and members can all betray each other. Betrayal should be possible, costly and traceable.
- **The past catches up.** Evidence persists. A clean getaway today can still lead to an arrest next week.
- **No shortcuts.** No fast travel. Moving goods across the map is the gameplay.

**Setting:** a modern city. Start with one dense district (downtown, industrial area and docks, a highway, woods on the edge). New areas come later.

**Server size:** 12–15 players per server at launch, increasing as the map grows.

**Scope:** crime-focused PvE first. Player cops are a later addition.

## Core loop and jobs

A player takes a contract, moves cargo across the map without raising suspicion, decides how much to hand over, then lives with the payout and the evidence they left behind.

1. **Take a contract** on the burner phone.
2. **Agree on terms:** paid upfront, a disclosed amount on delivery, an undisclosed amount on delivery, or items.
3. **Run the job:** pick a vehicle and route, avoid patrols and witnesses.
4. **Hand over the cargo:** deliver all of it, or skim some for yourself.
5. **Get paid, get scammed, or get hunted.**
6. **Deal with the consequences:** evidence, heat, syndicate reputation.
7. **Unlock bigger jobs.**

### Payment types

| Type | Risk to player | Notes |
| --- | --- | --- |
| Upfront, fixed | Lowest | Lower pay |
| On delivery, disclosed | Medium | Can still be scammed |
| On delivery, undisclosed | High | Random amount, sometimes a big payout |
| Items | Varies | Vehicles, gear, safehouse upgrades, cosmetics. "Hot" items raise heat if kept |
| Scam | Total loss | Odds depend on the syndicate's honesty and your reputation with them |

Scams must be readable: shady dialogue, odd meeting spots, terms that are too good. A purely random scam feels unfair.

### NPC syndicates

Each of the 3–5 NPC syndicates has four traits that players learn over time:

| Trait | Affects |
| --- | --- |
| Honesty | How often they pay as promised |
| Generosity | Pay range and item quality |
| Vengefulness | How hard they retaliate against skimming or snitching |
| Police priority | How much heat their cargo carries |

### Skimming

At hand-off, a slider sets how much of the cargo is delivered (0–100%). Detection odds scale with the amount taken and the syndicate's vengefulness. Consequences escalate: warning, then fine or debt, then hit squads or a bounty, then a permanent ban from that syndicate. Rival syndicates may reward you for hurting their enemies.

## Police: heat, evidence and interrogation

Police pressure has two layers: **heat** is short-term attention that decays, and **evidence** is a lasting case file that can lead to arrest long after a job ends.

### Heat (short-term)

Raised by speeding, passing patrols, suspicious vehicles, being seen at meeting spots, and carrying cargo near checkpoints. Lowered by laying low (decay over time), changing vehicles or outfits, and bribes.

### Evidence (long-term)

Evidence is a physical or recorded trace that points to a specific player:

- Dropped bags or cash bundles
- Abandoned or damaged vehicles
- NPC witnesses
- Security cameras
- Reusing the same car or route

Evidence collects into an **investigation file**. Once it passes a threshold, police can arrest the player even after a successful job. Evidence decays slowly, and players can destroy some of it (burning a car, ditching a phone).

### Arrest and interrogation

| Choice | Outcome |
| --- | --- |
| Confess | Lighter sentence. The syndicate learns you talked: reputation loss, possible bounty |
| Play dumb | Dialogue minigame. Contradicting evidence the police hold fails it. Odds improve with a clean record and less evidence |
| Stay silent | Outcome depends only on evidence strength. Weak case: released. Strong case: maximum sentence, but the syndicate respects it (+reputation) |

**Sentence:** a timed stay in a jail area (escape possible), plus confiscated cargo and carried cash. Syndicates can choose to rescue you and break you out, but it depends on your reputation with them.&#32;

## Underground network and economy

All criminal activity runs through an in-game **burner phone**. That's the in-world reason police never see the contracts.

### Burner phone apps

- **Contract board:** visibility depends on reputation. New players see small jobs. Top-tier jobs need a vouch or an invite.
- **Encrypted messages** between syndicates and contractors.
- **Black market:**
  - *Buy:* police scanners, fake plates, vehicles with hidden compartments, disguises, burner phones that wipe links.
  - *Fence:* sell stolen items. The fence takes a cut, and hot items sell for less.
  - Prices shift with supply and local notoriety.
- **Stings (later):** some contracts are police setups with readable warning signs. Cop players can post them once that mode exists.

### Dirty and clean money

| Money | Earned from | Spent on |
| --- | --- | --- |
| Dirty cash | Contract payouts, fencing | Black market, paying criminals and NPC hires |
| Clean money | Laundering, front businesses, safe bank deposits | Hideouts, legal vehicles, upgrades |

- **Bank deposits** of dirty cash raise suspicion once they pass a rolling threshold. Large or frequent deposits create evidence.
- **Front businesses** (office-building hideouts) launder money slowly.
- Cash carried on a player is lost on arrest. Cash in storage is at risk only from raids and theft.

## Solo progression

Solo players level more slowly than syndicate members but pay no upkeep, can't be betrayed by members, and unlock perks no syndicate player can get.

- **Reputation per syndicate** plus a global **Street Rep**.
- **Smuggler rank** unlocks job tiers: backpack courier, car trunk, van, boat, plane drops.
- **Crash pad:** a cheap motel room or apartment that works as a spawn point and a tiny stash.
- **Recruitment offers:** NPC syndicates offer lieutenant positions. Player syndicates can send formal offers that skip the probation rank.

### Perks (from reputation across several syndicates)

| Perk | Effect |
| --- | --- |
| Trusted Courier | Lower scam chance with every syndicate |
| Ghost | Your evidence decays faster |
| Neutral Ground | Work for rival syndicates without penalty |
| Fixer | Broker jobs between syndicates for a cut |

## Player syndicates

Players can found their own syndicates. These earn far more than solo contract work, but every piece of evidence their members leave can be traced back to the leadership.

### Founding

Founding costs a fee to discourage throwaway syndicates. Syndicate names and role names go through `TextService` filtering, as Roblox requires.

### Leadership and roles

| Rank | Powers |
| --- | --- |
| Boss (exactly 1) | Everything, plus exclusive powers: dissolve, transfer or appoint the boss, promote or demote leaders, set the succession order, approve alliances and mergers (later) |
| Underbosses (any number) | Everything else: contracts, hiring, treasury, hideouts, recruiting |
| Custom roles | Permission toggles set by leaders: post contracts, hire NPCs, withdraw, invite, vault access, negotiate |

**Two-key approval:** withdrawals over a threshold, selling a hideout and kicking a member need a second leader's sign-off. One leader can't wipe the syndicate alone; betrayal at that level needs an accomplice.

**Treasury safeguards:** per-role withdrawal limits, cooldowns and an audit log.

### Succession

1. The boss sets an ordered heir list.
2. If the boss is inactive for 14 days, the first active heir becomes boss.
3. With no heirs, the longest-serving active underboss takes over.
4. With no leaders, members vote.

### Contracts

Leaders post contracts with a job, terms and an audience: **internal** (members only), **public board** (solo players) or **NPC hire**. The same payment and scam rules apply, so player syndicates can scam contractors, and contractors can rate syndicates.

### NPC hires

| Stat | Visible? | Effect |
| --- | --- | --- |
| Skill | Yes | Success chance, evidence left behind |
| Cost | Yes | Wage per job |
| Loyalty | No (grows over time) | Resistance to bribes and police deals |
| Greed | No | Chance of skimming |
| Nerve | No | Performance in interrogation |

Hidden stats can be revealed over time or with a paid background check.

### Evidence chain

Evidence points to a member; **links** (seen together, shared vehicles, money transfers, confessions) connect members to each other and to the syndicate. Fewer links keep a syndicate hidden. Using contractors and NPCs adds insulation between leaders and evidence, at the cost of money and more chances for betrayal. A member who confesses reveals only the links they know about.

### Notoriety

| Tier | What police know | Effect |
| --- | --- | --- |
| Ghost | Nothing; separate individuals | No syndicate-level heat |
| Rumored | A group may exist | Random stops on known members |
| Known | Named organization, some members | Safehouse raids, informant offers to members |
| Wanted | Full investigation | Task-force patrols, bigger rewards for informants |
| Untouchable | Too big for local police | Local police back off; federal task forces and rivals step in |

**Anti-snowball:** upkeep grows faster than income, federal task-force events target only Untouchable syndicates, and informant rewards rise with notoriety. Staying on top is constant work.

### Betrayal

- **Police:** an arrested member is offered a reduced sentence for giving up links.
- **Rival bribes:** a secret offer to leak a route (spawns an ambush) or steal from the vault.
- **Greed:** skimming jobs or the treasury, within role limits.

Betrayers can be found through investigation, informants or audit logs, then kicked, fined or put under a bounty. Consequences stay in-game: no public "snitch" labels.

### Organization hierarchy

NPC mega-organizations post high-value contracts that only big player syndicates can take. Player syndicates subcontract to members, NPCs and solo players. Each layer takes a cut and adds insulation.

### Alliances and mergers (later)

Syndicates can team up or merge into a larger network. The data model includes an optional `networkId` from day one so this ships as an addition, not a rewrite.

## Hideouts, stashes and spawning

Syndicates buy hideouts to store loot and spawn in; where they keep their money is a choice between efficiency and safety.

### Hideout types

| Type | Cost | Storage | Suspicion | Special |
| --- | --- | --- | --- | --- |
| Woods spot | Cheap | Small | Very low | Hard to find, no protection, NPCs may stumble on it |
| Warehouse | Medium | Large | Medium | Vehicle bays and loading docks; prime raid target |
| Office building | Expensive | Medium | Low | Front business: launders money, provides alibis |

### Stashes

Small drop points: lockers, buried caches, a car trunk in a parking garage. Each has its own chance of being found by police, rivals or NPCs. Keeping everything in one hideout is efficient but fragile; spreading it out is safer but harder to manage.

### Spawning and travel

- Syndicate members spawn at their hideout. Solo players spawn at their crash pad.
- **No fast travel** within the map. Joining a friend's server is allowed; you still spawn at your own hideout and drive.

### Hideouts across servers

A syndicate's members are spread across server instances, so hideouts can't be fixed plots.

- Each map has a fixed set of **lots per hideout type** (for example 6 warehouses, 6 offices, 8 woods spots).
- A syndicate owns a **type plus upgrades**. When its first member joins a server, the hideout loads into a free lot of that type.
- With 12–15 players, expect 3–6 syndicates per server; a handful of lots per type covers it.
- Stashes use the same pattern: fixed spawn points assigned to owners.

### Raids

- **Live raids** happen only when members are in that server.
- **Offline raids** are resolved by a server-side roll against stored loot; members are notified on their next login.

## Technical architecture

The server is authoritative for everything that touches money, evidence or outcomes. Clients only send requests and render state.

### Stack and workflow

| Concern | Choice |
| --- | --- |
| Language | Luau with `--!strict` typing |
| Editing | VS Code + Rojo (file sync into Studio) + Luau LSP |
| Packages | Wally |
| Version control | Git |
| Player saves | ProfileStore over DataStoreService |
| Cross-server live state | MemoryStoreService (contract board, who's online) |
| Cross-server events | MessagingService (raids, notoriety changes) |
| NPC movement | PathfindingService |

### Server modules

JobManager, PaymentManager, HeatManager, EvidenceManager, InterrogationManager, SyndicateManager, HideoutManager, MarketManager. Each is a ModuleScript under ServerScriptService.

### Rules

- Every `RemoteEvent` is an untrusted public API: validate type, range, ownership and cooldowns on the server.
- Payment rolls, scam checks, detection rolls and evidence creation happen only on the server.
- Shared balances (treasuries, vaults) change only through `UpdateAsync`, never read-then-`SetAsync`.

### Data model

```
Player(id, cleanCash, dirtyCash, heat, streetRep, crashPadId)
Syndicate(id, name, bossId, notoriety, treasuryClean, treasuryDirty, networkId?)
Role(id, syndicateId, name, rank, permissions{})
Membership(playerId, syndicateId, roleId, joinedAt, heirOrder?)
Hideout(id, ownerSyndicateId, type, upgrades{}, storage[])
Stash(id, ownerId, ownerType, slotKey, contents[], discoveryRisk)
Contract(id, issuerId, audience, terms, cargo, status, assigneeId?)
Evidence(id, pointsToPlayerId, kind, strength, decaysAt)
Link(aPlayerId, bPlayerId, kind, strength, knownToPolice)
Reputation(playerId, syndicateId, score)
```

On DataStores these become keyed stores for players, syndicates and contracts, with evidence and links stored on each player record. If the evidence graph outgrows key-value storage, move it to Postgres behind an external API called through `HttpService`.

## Monetization and Roblox compliance

The goal is a fun game that covers its own costs, not maximum revenue, so nothing sold affects risk or power.

### Monetization

- **Sell:** cosmetics, vehicle garage slots, private servers.
- **Don't sell:** loot storage, heat reduction, evidence removal, better payouts. Storage and risk are core gameplay, so selling them is pay-to-win.
- **Never** sell randomized rewards for Robux. Random payouts are fine because they're earned in-game.
- Roblox hosting is free. The only running cost would be an external backend, which is a reason to stay on native storage.

### Compliance

- **No drugs.** Cargo is cash, gold, contraband crates, stolen art and electronics.
- Stylized violence only. Fill out the Maturity & Compliance questionnaire honestly.
- No real-world gang names or symbols.
- Filter all user-created text (syndicate names, role names, messages) with `TextService`.

## v0.1 — what's built

v0.1 is built and playable: a full island map, tiered contracts with an NPC handoff, ambient police running a suspicion system, civilian traffic, and a cartoon art pass across the cars, buildings, terrain, sky and water. Everything below exists in the Studio place today and is covered by an automated test suite.

### Map

The single downtown district this doc called for grew into an island with three districts, linked by a highway and two alternate routes so a route is a real trade-off.

| District | What's there |
| --- | --- |
| Downtown | Street grid, the police station, most patrol beats |
| Industrial + docks | Warehouses, rail yard, container yard, quay, lighthouse |
| Outskirts | Woods, hills, farmland, cabins, a quarry, an airstrip, a water tower |

The coastline tapers into sand beaches and open sea, roads cross the river on bridges, and a road graph drives both the police AI and the phone's GPS.

### Contracts and cargo

The contract board, pickup and delivery loop runs end to end, built out further than this doc's plan for v0.1:

- Contracts come in three tiers (Routine, Standard, High-value), rolled by the estimated drive time between pickup and dropoff
- Pickup is an NPC contact and a passcode challenge instead of a glowing pad; the correct code is checked server-side
- The contact and the dropoff's collector are real Roblox avatars in free catalog clothing; the collector turns up at the dropoff once the cargo is loaded and takes the delivery (later they'll ask for a word too, and the player decides whether to trust them)
- Delivery pays a flat payout on drop-off

The richer payment types this doc describes (upfront, disclosed, undisclosed, items, scams) came in v0.2; see below.

### Police

This doc's short-term **heat** is now a full state machine, further than planned for v0.1:

- Patrol cars work fixed beats per district, active even with no heat anywhere on the map
- A suspicion module runs each encounter through Patrolling → Observing → Investigating → Pursuing → Returning
- Suspicion builds from speeding in view of a patrol, carrying visible cargo, ramming a patrol car, or blocking one
- Wanted players are chased and can be busted as before; headlights switch on only at night

Long-term **evidence**, investigation files and arrest/interrogation (confess, play dumb, stay silent) weren't part of v0.1; they came in v0.3 (see below).

### Traffic

Civilian cars share the police cars' driving logic: they keep to a lane, brake for anything ahead, pull around something that won't move, and stop briefly if rammed — without ever getting suspicious. Not part of this design doc; added to make the roads feel alive.

### Vehicles and driving

Sedan, Van and Police cars use arcade raycast suspension with animated, steering wheels. Top speed drops off the road (grass, sand), and tire tracks and dust trail behind a car depending on the surface.

### World and art

A cartoon pass across the whole map: a sun, moon and clouds drawn as flat billboards; flat-shaded terrain and roads; animated water with rolling wave crests; and a low-poly Blender prop kit (trees, rocks, grass, bushes) plus landmark buildings — a cabin, a barn, a silo, a lighthouse, a water tower, a hangar — in the same style as the cars.

### Burner phone and HUD

The burner phone is the one source for contracts, GPS navigation and now notifications, which pop up on the phone instead of a center-screen banner. The HUD still tracks cash, heat and police attention; the speedometer shows no number — only the phone's GPS does.

### Testing

A Studio test suite (`Debug:Invoke("test")`) covers the suspicion rules, the pickup handoff's exploit paths and police-encounter transitions: over 100 checks, run twice in a row for stability before each change ships.

## v0.2 — what's built

v0.2, the Economy update, is built and playable. Money and reputation now persist between sessions, every job belongs to a syndicate with its own habits, and dirty cash has somewhere to go: the black market, the fence and the bank.

### Saves and money

- Player saves persist with ProfileStore (session-locked, so two servers can never hold the same save). Studio playtests use an in-memory store, so testing never touches real saves.
- Every money change goes through one service, with a reason, and is logged to Roblox's economy analytics for balancing.
- Dirty cash is carried and a bust fines 25% of it; clean money sits in the bank and the police can't touch it. The HUD shows both.

### NPC syndicates and reputation

Three syndicates, each running jobs out of its own pickups:

| Syndicate | Turf | Character |
| --- | --- | --- |
| Saltline Crew | Docks | Honest, modest pay, forgiving, low-heat cargo. Where new players start |
| Marlow Family | Downtown | Mostly honest, generous, very vengeful |
| Ridgeback Outfit | Outskirts | Big money, hot cargo, often doesn't pay what it promised |

Their traits (honesty, generosity, vengefulness, police priority) stay on the server: players learn them by working for them. Contacts dress in their syndicate's colours (Saltline in blues, Marlow in dark jackets, Ridgeback in denim and green) and talk in its voice.

Reputation with each syndicate is saved. Deliveries raise it; losing the cargo, a bust, or leaving the game with the cargo lowers it, more with vengeful syndicates. Standard jobs need 8 reputation with that syndicate and High-value jobs 25; the board always keeps at least three jobs anyone can take.

### Payment terms and scams

| Terms | Pays | Risk |
| --- | --- | --- |
| Upfront | 75% of the job's worth, at the pickup | Never a scam; lose the cargo and you owe that syndicate the money, taken out of its next payouts |
| On delivery, disclosed | The stated amount | A scam pays 20–50% of it |
| On delivery, undisclosed | Usually around the job's worth, sometimes over double | A scam pays next to nothing |
| Items | Stolen goods worth more than cash, but only to the fence | Some are hot; a scam's are fakes or hot |

Scams are decided when a job is generated, more often for dishonest syndicates and less for players they trust. Every scam shows at least one warning sign, and honest jobs sometimes show one too, so reading a job is a skill rather than a coin flip:

- pay that's too good for the job
- an out-of-the-way dropoff
- a shady note on the contract
- a nervous contact at the pickup

### Black market and fence

The phone's Market app sells four items for dirty cash. Prices drift up as people on the server buy, ease back over time, and cost more the higher your heat.

| Item | Effect |
| --- | --- |
| Police scanner | Patrol cars and what they're doing show on the GPS |
| Fake plates | One use: clears your heat, but not with a patrol on you |
| Hidden compartment | Car upgrade: cargo in it draws no police suspicion |
| Disguise | One use: heat drains three times as fast for three minutes |

The fence, in the same app, buys the goods item payments hand out: a gold watch, laptops, jewellery, a painting. It keeps a 30% cut, pays about half for hot goods and less for kinds it's been sold a lot of lately, spots fakes only when they're sold, and won't deal with the police on you. While you hold hot goods your heat can't drop below a floor (12 per item, up to 40).

### Bank, clean money and the dealership

Island Savings Bank stands across the street from the police station. Deposits are made in person at its teller, through the phone's Bank app, and turn dirty cash into clean money. The bank watches a rolling 30-minute window: going over $5,000, a fifth deposit, or a single deposit of $3,000 or more is flagged. A flagged deposit adds heat now and stays on record in the save, ready for v0.3's evidence system. The app shows the account's activity and marks the deposit buttons that would be flagged.

Clean money buys at the dealership, in the same app: the Van ($8,000; the Sedan stays free) and paint for your cars ($1,500).

### Balance

A balance test simulates what each kind of terms pays for every syndicate, counting scams and hot goods: upfront is always the safe, smaller pay, and undisclosed pay and goods both average within about 10% of disclosed pay. A clean load of goods pays 20–45% more, which is the reward for the risk. The numbers are starting points, to be tuned from the economy analytics once real players are in.

### Testing

The test suite grew to about 340 checks, covering saves and rejoins, reputation, payments and scams, the market, the fence, the bank, the dealership and the balance simulation. It still runs twice in a row before each change ships.

## v0.3 — what's built

v0.3, the Evidence update, is built and playable. What players do now leaves a trail: an investigation file that outlasts the job, that the police act on, and that can end in an interview room and a jail cell in a second city. Playtesting along the way also brought fuel, in-person black-market pickups, a dealership with car mods, and a proper phone.

### The investigation file

Each player's file is saved with them. Every piece of evidence has a kind, a strength, a time and what it points at (a car, a place, a job, a route). Pieces fade with a 20-minute half-life while the player is online and a 4-hour half-life while they're away, and the file keeps its 40 strongest. Its total puts it in a band:

| Band | From | What it means |
| --- | --- | --- |
| Quiet | 0 | Nothing |
| Noticed | 20 | Nothing yet |
| Open case | 50 | An arrest goes to an interview room instead of a fine |
| Warrant | 100 | Patrols recognise the player and arrest them on sight |

Players can't see their own file. A bent cop hired from the phone's Inside app ($1,500 for 20 minutes) shows the band and the three strongest leads in words, and can make a lead disappear for a price, with a chance of being found out (the lead stays and the bribe goes on file).

### Where evidence comes from

| Source | Strength | Notes |
| --- | --- | --- |
| Dropped cargo | 30 | Left in the world for 3 minutes when its carrier goes down; picking it up takes it off the file |
| An abandoned car | 14 (+12 damaged) | A car used on a job or in a chase, left behind, replaced, or still around when the owner leaves |
| An escaped chase | 16 | A description of the car, or of the player on foot |
| A witness | 7 | Traffic drivers, contacts, collectors and shop staff report shootings and hit-and-runs after a delay |
| A camera | 9 | Fixed at the bank, the gas station, downtown junctions, the docks gate and Pinehaven, plus roaming ones; they record players up to something |
| An informant | 6 | A contact or collector who talks, more likely for dishonest syndicates |
| Habits | 3 a run | The same car, pickup or dropoff again within 30 minutes |
| A flagged bank deposit | 6 to 18 | The v0.2 bank's flags now go into the file |
| A jailbreak | 110 | A warrant on its own |

Fake plates halve what's recorded about the car, and a disguise cuts what witnesses can say about the player's face to about a third.

### Destroying evidence

- A jerry can ($600) burns the player's own car and every piece of evidence about it, at the cost of heat and anyone nearby witnessing the fire.
- A burner phone ($900) wipes what witnesses and contacts said, the run history, and contacts who haven't talked yet.
- Shooting out a camera destroys what it recorded of the shooter in the last 10 minutes.

### Warrants, arrest and interrogation

With a warrant out, any free patrol that gets a clear look starts to recognise the player: at a glance on foot, more slowly in disguise or behind glass, and by the car if it's on file. Three seconds of a clear look and that patrol moves in, whatever the player's heat.

An arrest with an open case or worse takes the player to one of four interview rooms under the downtown station, with a detective across the table and the file face down on it:

| Choice | Outcome |
| --- | --- |
| Confess | 60% of the sentence. The syndicate they last worked for loses 10 reputation with them and wants $1,050 for the trouble |
| Play dumb | Four claims, some from the file and some bluffs that read the same. Denying a real one is a lie (25% more time). Calling a bluff earns credit. Then the odds, better with credit and worse with more evidence and convictions, decide: walk free, or 85% of the sentence |
| Stay silent | A case under 80 can't hold them. Anything stronger gets the maximum, and the syndicate respects it (+6 reputation) |

Sentences run from 2 to 6 minutes of online time by case strength, and close the case. Walking free halves the file, and the patrols leave the player alone for a minute.

### Jail in Pinehaven

Pinehaven is the second city, a small town in the western pines with its own police station, a gas station, a black-market vendor, cameras, patrols and Pinehaven Motors. Sentences are served in the walled yard behind its station:

- The clock only runs while the player is online, and it's saved: leaving and rejoining puts them back in the yard.
- Going in costs all the dirty cash they carry. The cargo and the car went with the arrest.
- Nothing works from a cell: contracts, the bank, the market, the dealer, the bent cop and weapons are all refused.
- **The drain.** A loose grate in the back corner is the one way out. There's about a one-in-three chance the watchtower sees it (another minute). Getting out leaves the player wanted, with a jailbreak on file, still owing the time. If they stay free for 15 minutes online the search is called off and the time forgotten; caught before then, they're back inside with the time doubled (up to 12 minutes).
- **A breakout.** A syndicate the player stands well with (40 reputation or more) calls with an offer: a fee from the bank ($12 a second left, at least $1,000), or one and a half times that owed to the syndicate. A breakout leaves them clean.

### Cars, fuel and the black market

- Player cars burn fuel with distance and fill up at pumps for dirty cash; fuel is saved per car type.
- Black-market orders are paid for on the phone but collected in person from a vendor (four around the island and one in Pinehaven), who won't deal with the police on you.
- Pinehaven Motors sells cars and paint in person. The garage behind it fits a boost mod ($2,500 dirty, per car type): a few seconds of extra speed for a share of the tank.
- Contracts need real distance between pickup and dropoff.

### The phone

The phone is now a smartphone: a home screen of app icons (Contracts, Market, Bank, Inside, GPS, Settings) with a wallet widget showing cash and bank, apps that open full screen, and a Settings app for the wallpaper, case colour and ringtone. Money left the HUD for the wallet widget and the Bank app.

### Balance

A balance simulation in the test suite works through expected values for a steady hour of work, a job every four minutes:

- A player with one car and no precautions reaches an open case around the sixth job and is close to a warrant by the end of the hour. Rotating three cars with fake plates and a disguise stays under an open case all hour. This set the same-car habit at 3 a run (it was 5, which got a one-car player a warrant in about half an hour).
- A single slip, such as an escaped chase plus a dropped crate, isn't a case on its own; a night away takes a warrant below an open case.
- In the interview, silence wins against a weak case, a sharp game of playing dumb beats confessing on a first offence, and confessing wins for a strong case with a record.
- A breakout from the longest sentence costs about two high-value jobs, buying time out costs more per second than a job earns, and the bent cop buries a camera sighting for about a Routine job's pay.

### Analytics

Besides the economy events from v0.2, the game logs custom analytics events for each step of the police side: case band changes, arrests (fine, interview or recapture), interview choices and sentences, going to jail, escapes, breakouts, time served, the bent cop, and black-market items used. They're there to tune these numbers from real play.

### Testing

The test suite grew to about 690 checks: the evidence rules and every source, destroying evidence, warrants, the interview, the jail, the vendors, fuel, the dealer and boost, the phone settings, Pinehaven's layout and the balance simulation. It still runs twice in a row before each change ships. The developer's own account gets a large bankroll to try things out (`Config.Debug.TestBankroll`).

## v0.4 — what's built

v0.4, the Skimming and solo progression update, is built and playable. Players can now cheat the syndicates they work for, and the syndicates hit back. Every contract has a code word, and some collectors are impostors. Black-market vendors have reputations of their own. A solo career runs from a Courier with a backpack to a Kingpin flying plane drops, with a crash pad, perks and lieutenant positions along the way. Servers hold 8 players.

### Skimming at the handoff

Cargo now comes in units, and the dropoff is a conversation. The collector asks for the crate, and the player picks how many units to hand over on a slider (at least one). Units kept back go to the player as goods for the fence. They are hot when the cargo draws police attention.

Whether the collector notices depends on four things: how much is missing, how vengeful the syndicate is, how often the player has skimmed from them in the last two hours, and how much they trust the player. A small skim is noticed about one time in five; keeping nearly everything is noticed almost every time.

The collector's reaction plays out over a few seconds:

- an honest handover gets a quick count;
- a skim gets a pause and a recount;
- a noticed skim ends with them turning to look at the player;
- an unnoticed skim sometimes gets a nervous pause anyway.

A caught skim pays only for the units handed over, and costs reputation. Collectors who say "they count every unit" are the warning sign.

### Retaliation

Each syndicate keeps a grudge score against the player. Every caught skim adds to it, more for a bigger share and more for a vengeful syndicate. The score fades with a 3-hour half-life, and the ladder climbs with it:

| Score | Step | What happens |
| --- | --- | --- |
| 10 | Warning | A phone call |
| 35 | Fine | Three times the street value kept (at least $300), taken out of their next payouts |
| 70 | Hit squad | A car in the syndicate's colours comes looking for the player, every 10 minutes while the grudge holds. It can be outrun, lost or wrecked; being caught costs 40% of the dirty cash carried |
| 110 | Bounty | Six times the value kept (at least $1,500). Bounty hunters come instead of the squad, and nobody in that syndicate gives the player work until it's paid off from the phone |
| 160 | Banned | That syndicate is done with them for good |

Other effects:

- **Rivals.** When a skim on a syndicate comes out, each of its rivals pays the player a little half the time, and thinks better of them.
- **Confessing.** Confessing in the interview room now puts a $1,050 bounty on the player from the syndicate they were working for.
- **Gunfire.** Squads shoot only at players on foot, and it's stylised like the police's.

### Bribes

About a third of patrol cops are bent, and each cop's manner gives a hint: "looks bored" or "looks alert". A player close to a cop can offer a bribe. The price grows with the player's heat, and doubles in a pursuit.

| Cop | Accepts | If accepted |
| --- | --- | --- |
| Bent | 85% of the time | Heat drops |
| Straight | 15% of the time | Heat drops |

A refused bribe adds heat and goes on the file as evidence (strength 18).

### Code words and impostors

When the cargo is loaded, the phone names the collector and repeats the code word. About one dropoff in seven has someone else waiting. An impostor gives three warning signs:

- their name isn't the one on the phone;
- they open pushy;
- asked for the word, they get it wrong, dodge or stammer.

| What the player does | What happens |
| --- | --- |
| Hands the cargo to an impostor | The cargo is lost, like a failed job |
| Turns an impostor away | The impostor runs, the player gains a point of reputation, and the real collector arrives 8 seconds later |
| Asks an honest collector for the word | Free twice in 30 minutes; after that, each ask costs a point of reputation |
| Turns away a real collector | Costs 2 points of reputation |

### Vendor trust

Each black-market vendor has a hidden reliability, from the Alley off Sixth (very reliable) to the Old Mill lay-by (unreliable). A bad pickup can go three ways:

- **Short:** part of the order is missing.
- **Duds:** the items look real and count as owned, but do nothing when used.
- **No-show:** the vendor isn't there, and the player tries again in 4 minutes.

The Market app lists every vendor. Each one shows a street rumor, true about 80% of the time per server, and the player's own record with them. The player can send orders to any vendor.

**In person.** Walking up to a vendor with an order waiting (within 22 studs), they say something in a speech bubble:

- Before a short or dud pickup, they look jumpy ("Quick. Take it and go.") 75% of the time.
- On a pickup that's fine, a vendor who isn't trusted still looks jumpy 20% of the time, so it's a warning, not proof. Trusted vendors are calm when it's fine.
- On a no-show, they say they're not dealing today.

**The scammer.** The Fish market vendor mostly hands orders over, but 12% of pickups they take the money and run: "Wait here. The rest is in the van." They slip away, and everything waiting with them is lost. They're gone for that player for 15 minutes: no orders, no pickups, and the Market app says so. An honest rumor warns about them ("People pay there and never see them again"), a false one calls them solid. Their tell works like any vendor's: before running they usually look jumpy.

**Getting your money back.** A short pickup, or a dud that's found out when used, leaves the vendor owing the player what it cost: the missing units at what the player paid, a dud at its base price. For 30 minutes, the player can go back and confront them with a "Demand your money" prompt (F), shown only at vendors who owe them. The Market app adds "they owe you $X" to that vendor.

- A trusted vendor always pays it back. Any other pays as often as they're reliable (60–85%).
- One who won't pays nothing, and that claim is gone. Half of those make a scene: 20 heat, and they won't hear another complaint for 30 minutes.
- The scammer can't be confronted once they've run off, and what they owed goes with them.

How the pickup goes is settled when the player first comes by, and stays settled for 4 minutes. So a jumpy vendor gives a real choice: take it now, or walk off and come back later for a fresh pickup. Walking off and straight back changes nothing.

### Smuggler ranks and job sizes

Every clean delivery earns Street Rep, more for bigger tiers and bigger jobs. Reaching a rank's threshold promotes the player for good. Each rank opens a size of job, and every contract on the board is one size:

| Rank | Street Rep | Job size | Needs | Pay (x tier) |
| --- | --- | --- | --- | --- |
| Courier | 0 | Backpack: short Routine runs, worn on the back, half the police attention | Nothing | 0.55 |
| Runner | 15 | Car boot, as before | Any car | 1 |
| Hauler | 150 | Van: Standard and High-value only, bigger loads | A van at the pickup | 1.7 |
| Captain | 400 | Boat: dock to dock on the river and out at sea | A boat alongside the dock | 2.4 |
| Kingpin | 900 | Plane drop: flown from the airstrip, the crate dropped over a drop zone by parachute | A plane on the runway | 2.8 |

- **Boats.** Boats float, drift through turns, run aground off the water, and fit under the river bridges. Any Captain takes one from Riverside Marina or Harbour Moorings.
- **Planes.** The player flies the plane: throttle, bank, climb and dive. A plane that hits something hard is wrecked, and its cargo is lost. A drop counts within 110 studs of the zone's beacon and no more than 450 studs above it; anywhere else, the crate is lost.
- **Saves from before v0.4.** Players who had already worked start at Runner or above.
- **The phone.** The Contracts app shows the player's rank and progress, and labels each job's size and the rank it needs.

### Crash pads

A player can rent the Sunset Motel room ($1,500 a day) or the downtown apartment ($7,500 a day) from the phone's new Crew app. While it's rented, they spawn at its door. The door also keeps a stash of dirty cash, goods and black-market gear: $25,000 and 8 things at the motel, $150,000 and 24 things at the apartment. An arrest takes the cash on the player but not the stash.

Rent can be paid from the bank or in cash. Cash rent leaves a trail: it goes on the file as evidence, and the landlord remembers it. Each arrest then has a 3% chance per $1,000 of cash rent remembered (up to 60%) of ending in a raid that empties the stash. A raid wipes the landlord's memory.

### Perks

Perks are earned for good from reputation with several syndicates:

| Perk | Earned with | Effect |
| --- | --- | --- |
| Trusted Courier | 15 rep with 2 syndicates | Scams kept half as often |
| Ghost | 30 rep with 2 syndicates | The evidence on the player fades faster (60% of the half-life) |
| Neutral Ground | 20 rep with all 3 syndicates | A lieutenant can work for anyone without the reputation penalty |
| Fixer | 45 rep with 2 syndicates | Broker a board job the player's rank could run to an NPC crew, for 15% of its worth 90 seconds later; one every 5 minutes |

### Lieutenant positions

A syndicate offers the player a lieutenant position once they have 60 reputation with it and are a Hauler or above. The offer appears in the Crew app.

A lieutenant's own syndicate pays them 20% more and never scams them. Every other syndicate's work earns them half the reputation, unless they're on Neutral Ground. Quitting costs 15 reputation with the syndicate.

### Polish

- **Look.** A cartoon look across the whole UI. Phone apps have rounded icons, and text wraps instead of trailing off.
- **Dialogue.** Contacts, collectors and the detective get name plates, a typewriter effect and more lines.
- **GPS.** A Places list with directions to gas stations, the bank, the police station, vendors, the dealership, marinas, the airstrip and crash pads. Distances update as the player moves.
- **Map fixes.** The airstrip has a taxiway, and the highway rest stop has a canopy.
- **Leaderboard.** It shows rank and contracts delivered.
- **Cars and pedestrians.** Cars knock down pedestrians.
- **Gear switches.** The police scanner and hidden compartment can be switched off.

### Balance

A balance simulation (`tools/balance_v04.py`, run outside the game) mirrors the formulas behind jobs, ranks, skimming, retaliation and crash pads. Its findings are pinned as checks in the test suite.

**Rank pacing.** It assumes the player always does the best job their rank and reputation allow, for one syndicate:

| Rank | Reached after | Played |
| --- | --- | --- |
| Runner | 5 jobs | About 12 minutes |
| Hauler | 23 jobs | About 1.5 hours |
| Captain | 42 jobs | About 3.5 hours |
| Kingpin | 70 jobs | About 6 hours |

Each rank takes more work than the last, and none takes more than 40 of its best jobs.

**Money per minute.** Each size pays about 1.5 times the one below. Plane drops were nearly twice a boat's, because flights are short, so the plane's pay scale went from 3.5 to 2.8.

**Skimming.**

- Skimming a unit or two is a small edge: tens to a couple of hundred dollars expected, and a few points of reputation.
- Keeping most of the cargo loses money on average, because the goods are often hot and the pay is lost.
- A first catch for greed used to be only a warning from the forgiving Saltline Crew. The grudge per share kept went from 40 to 60. Greed now brings at least a fine from anyone, and a hit squad from the Marlow Family. A one-unit skim is still only a warning.

**Crash pads.**

- A day's rent is a few minutes of work at the motel and a few jobs at the apartment, so the apartment went from $5,000 to $7,500.
- Cash rent was a 20% raid risk per arrest after a single payment on the apartment. The raid chance went from 4% to 3% per $1,000, so it is now 22.5%.

**Perks and positions.**

- Brokering pays at most about $10,000 an hour, passively, against tens of thousands for doing the work.
- Brokering is limited to jobs the player's rank could run. It wasn't, so a Fixer could have brokered plane drops long before Kingpin.
- The lieutenant bonus adds about 20% to one syndicate's jobs.

### Analytics

New custom events cover v0.4:

- every delivery, by size, tier, syndicate and whether it was skimmed;
- skims and impostor handovers or spots;
- vendor outcomes and duds;
- retaliation steps, hit squads sent, escaped and caught, and bounties paid;
- rival payouts and bribes;
- promotions and plane drops;
- rent, stash use and raids;
- perks earned, lieutenant positions taken or quit, and brokered jobs.

Three more measure the core loop, to compare one build with the next: `RunEnded` (how each run ended and how long it took), `NextJob` (seconds until the player took another) and `SessionJobs` (contracts delivered before leaving).

### Testing

The test suite grew to about 1,030 checks, and still runs twice in a row before each change ships. The v0.4 checks moved to their own module, because Studio caps a script at 200,000 characters. The tester's account (`Config.Debug.TestBankroll`) also holds at least Kingpin rank (`Config.Debug.TesterRank`).

## Loop rework — what's built

Work to make each run different, so the core loop stays interesting. Every feature has its own switch in `Config.Runs`.

### Cargo rules

Some cargo comes with a rule, shown on the job card, and pays more for it. The rule belongs to the cargo, so players learn what they're carrying.

| Rule | Cargo | What it does | Pay |
| --- | --- | --- | --- |
| Fragile | Stolen electronics, forged paintings, rare whiskey | Each hard crash cuts the pay 10%, to half at worst | +15% |
| Hot | Unlicensed fireworks, uncut gems | 35% more police risk, so patrols notice it from further off | +25% |
| Timed | Bootleg DVDs, prototype chips | The pay drops 1% for each second past the target time, to 60% at worst | +20% |
| Heavy | Car parts | The car speeds up and brakes slower | +15% |

Fragile and heavy are for car and van jobs only. Fragile and timed cargo has no rule on upfront and goods-paid jobs, which have no cash on delivery to cut. The guided first job has no rules or bonuses.

### Optional bonuses

Each adds 10% of the job's pay, and missing one costs nothing: **fast** (beat the target time), **smooth** (no hard crashes, cars and vans only) and **unseen** (never tailed or wanted). The clock stops when the player reaches the collector. A caught skim or a cash scam pays no bonuses. While carrying cargo, a small tracker under the objective shows only what applies to that job.

**Target times** come from real routes: AI cars keeping to the speed limit took 0.73 to 0.95 of the board's estimate, usually 0.84. A car's target is 0.9 of the estimate plus 20 seconds. `Debug:Invoke("routes", 12)` measures them again.

### Hot streak

From the second delivery in a row, each job adds a share of its pay to a pot: 10%, then 15%, 20%, 25%, and 30% from the sixth on. The share is of the job's pay after any cargo damage and before bonuses. The guided first job doesn't count.

- **Collecting.** At the bank or the player's own crash pad, with no cargo and no police after them. It pays out in dirty cash, and the next streak starts from zero. So the choice is to bank it now or keep the higher rate and risk the lot.
- **Losing it.** An arrest, losing the cargo (a failed, canceled or stolen load) or a caught skim empties it. Dropping a job before the pickup, an unnoticed skim and being stiffed don't.
- **Leaving.** The pot is saved, unless the player quits while wanted or carrying cargo. A server shutdown never costs it.

The pot shows on the strip under the objective and in the Bank app. `StreakEnded` logs how each one ended.

### Surprises on the way

About 1 in 5 road jobs (backpack, car and van) changes after the cargo is loaded. There's never more than one a job, none in a player's first five jobs or on the guided one, and none while they're wanted or within 20 seconds of the dropoff. Each kind has its own switch in `Config.Runs.Surprises`.

| Surprise | What happens | What it's worth |
| --- | --- | --- |
| Changed dropoff | The syndicate moves the drop, at most 45 seconds further off. The target time allows for the new drive | +20% of the job's pay |
| Rival chase | A rival syndicate's car comes for the cargo, announced once it has the player in sight. Lose it, shoot it out, last 75 seconds or get near the dropoff. Staying nearly stopped beside it for 4 seconds loses the cargo | +15% for keeping it. Losing it fails the job, with an arrest's reputation loss, and empties the streak's pot |
| Buyer's offer | A rival offers 1.6 times the pay at another address, with 20 seconds to answer (Y or N, or the D-pad). Ignoring it costs nothing | The job becomes the rival's. The old syndicate drops reputation like a caught skim, its grudge climbs (at least a warning, a fine from most), and upfront pay is owed back |

Rivals aren't hit squads: no grudge is involved, they never shoot, and they back off if the police turn up. Chases only come to players at the wheel, never after fragile cargo. If the car hasn't found the player in 25 seconds it gives up without a word. A lieutenant's own syndicate never robs them, and nobody offers to buy its cargo from them.

The `Surprise` event logs each one and how it went. In Studio, `Debug:Invoke("surprise", 2)` sets one up (1: changed dropoff, 2: chase, 3: offer).

### Pay, rebalanced

Cargo rules, bonuses and the streak all pay on top, so base pay was cut about 14%: Routine $350 to $650, Standard $650 to $1,150, High-value $1,200 to $1,950. A confession's bounty went from $1,200 to $1,050 with it. Against the pay before the rework (`tools/balance_v04.py`, with assumed player habits):

| Player | Collects | Pay |
| --- | --- | --- |
| Careless (loses the pot on 1 job in 5) | Every 4 jobs | -2% to +7% |
| Typical (1 in 12) | Every 5 jobs | +8% to +20% |
| Perfect | Every 10 jobs | +28% to +48% |

### Leaving the game

Quitting mid-job was meant to cost reputation, and any upfront pay became a debt, but neither happened: services forgot the player before their save was settled. They now clean up through `PlayerDataService.onLeft`, which always runs last. The same fault had `SessionJobs` logging 0 for everyone.

## Jobs with a friend — what's built

All three builds: invite, ride and get paid; something for the passenger to do; and splitting the work. Numbers are in `Config.Partners`, which also has the switch to turn it all off.

### Pairing up

- A player on a job can ask someone within 40 studs from the phone's Contracts page, or answer yes when someone gets into their passenger seat. The other player gets a card with 20 seconds to answer (Y or N, or the D-pad).
- A pair lasts from job to job until either ends it, either leaves the game or is jailed, the partner takes a job of their own between jobs, or the host goes 5 minutes without one.
- It's two to a job, and the job stays the host's. The partner sees the same objective, route and run tracker, but can't cancel the job or skim.
- Nobody can join more than 45 seconds after the cargo is loaded. Players on their guided first job, on another job, wanted or jailed can't be asked.
- Someone who said no can't be asked again by the same player for a minute. "Job invites from players" in the phone's settings turns invites off.

### Pay

| Who | Gets |
| --- | --- |
| Host | Full pay plus 10%. Reputation, streak and bonuses as usual |
| Partner | 60% of the job's pay on top (before run bonuses) and half the Street Rep |

- To be paid, the partner has to be within 60 studs of the host for 60% of the trip, and at the handover.
- A partner is paid as if the job were at most one size above their own rank, and for at most 20 jobs an hour.
- A failed job costs the partner nothing. If the host skims, the partner is still paid in full and isn't blamed.

Per minute, two friends of the same rank make less riding together than on two jobs (`tools/balance_v04.py`: the partner makes about 60% of their best solo rate at that rank). A lower-ranked friend on a higher-ranked host's best job makes between 0.9 and 2 times their own best rate.

### Shooting from the seat

- A partner in the passenger seat can get their pistol out (1), click to shoot and press R to reload. They lean out of the window and turn to what they're shooting at.
- Only a partner in their partner's car can. A stranger who hops in can't, and neither can the driver.
- Shots stray by up to 1 degree when parked and 3.5 degrees at full speed. They can't hit anyone in the same car.
- Shots are aimed relative to the car, so lag at speed doesn't leave them behind the target.
- It works on rivals' cars, hit squads and police. Syndicate cars now smoke and break down like police cars.

### Heat

Heat from either's gunfire goes to both while they're within 60 studs, so neither can bring the police down on the other for free. A shot from the seat is worth 1.5 heat (4 on foot), but near police it's the usual 20, and hitting a police car 40. When both are wanted in the same car the police send one pair of cars, not two, and either can be arrested.

### More chases

With a partner along, 35% of jobs get a surprise (20% alone), and at least 60% of those try a rival's chase first. The rival's car takes 9 hits instead of 6 when the partner is in the car. By the simulation that's a chase on about a quarter of car and van jobs, against 1 in 15 alone.

### Splitting the work

- With the host within 60 studs (at the wheel, say), the partner can talk to the contact at the pickup and to the collector at the dropoff. They're given the code word and the collector's name. With the host further off, neither will deal with them.
- A partner always hands over all of it. Asking for the word too often or turning a real collector away counts against the host once per job at most, however often the partner does it. They can still fall for an impostor, and that loses the job.
- Courier jobs are the exception: the cargo is on the host's back, so the host does the talking.

### A good team

Each job in a row that goes well adds 5% for both on the next, up to 15% from the fourth job. The host's 10% becomes up to 25%, and the partner's cut is worth up to 15% more. A lost job or splitting up starts it over. The tracker shows what the next job adds.

### If one is arrested

Only with the cargo already loaded, and only once per job: if the second is arrested too, it's over.

- The host is arrested with the partner within 60 studs: the partner takes over the cargo and the host's car (sliding over from the passenger seat), and has a short time to deliver it. Both are then paid as usual. The host still takes the fine or jail and loses their streak. The partner's heat is cleared, and police ignore the cargo for 20 seconds.
- If the partner doesn't make it, the host loses the reputation, and owes any upfront pay, as the arrest would have cost them. It costs the partner nothing. The car is impounded either way.
- The partner is arrested after riding along for enough of the trip: the host has a short time to deliver for the partner to still get their cut. After that the job is still the host's.
- The time is the drive that's left, times 1.5, plus 45 seconds, between 1:30 and 5:00. Both see it count down.
- The pair stays together through it, even with one of them in jail, and splits afterward if they're still locked up.

### Testing

`PartnerJoined`, `PartnerDeclined`, `PartnerPaid` and `PartnerSplit` log how it's used. The pairing rules need two real players, so they run in their own two-client test: `StudioTestService:ExecuteMultiplayerTestAsync(2, "partners")`. To try it by hand, start a two-player test in Studio and run `game.ServerStorage.Debug:Invoke("pair")` on the server for a pair in a car on a loaded job, then `Invoke("rival")` for a chase, or `Invoke("arrest", userId)` to arrest one of them. `FinishStarted` logs each time someone's left to finish.

## Personal bests — what's built

Build 1 of the plan for bests, heists and server events.

- **What's kept:** the best time on each route, separately by kind of job (on foot, car, van, boat, plane). Also the fastest escape from a rival chase (shaking it off or stopping its car), the longest streak and the biggest payout. All are in the save.
- **What counts:** the time runs from loading the cargo to reaching the collector, the same clock as the fast bonus. It doesn't count if the dropoff changed on the way (a reroute or a buyer's offer), if a partner finished the job after an arrest, or on the guided first job.
- **After a delivery:** the delivery alert gets one more line at most: "New best: 1:42.3 (was 1:55.0)", a faster friend ("Speedy's best: 1:35.8"), and "longest streak yet" or "biggest payout yet". Nothing new stays on screen.
- **On the phone:** a "Your bests" card on the Ranks app's Me page lists the 5 routes driven last, plus the other three bests. Under each is the best of the player's friends, where one of them has done it.
- **Friends:** each best also goes in an ordered data store keyed by user id, one per route (`RouteBest_` plus a hash of the route) and one each for the others (`BestPayout`, `BestStreak`, `BestEscape`). Friends who have played are read with one `BatchGetAsync` per store, both cached. Someone with "show my stats" off isn't written.
- **Testing:** `Debug:Invoke("bests")` fills in sample bests and a friend called Speedy. `NewBest` logs each new route best.

## Crews — what's built

Build 2 of the plan for bests, heists and server events.

- **Up to four:** a host on a job can bring up to three others, as many as the job's vehicle seats: one on a car, boat or plane job, three in a van or on foot (`Config.Partners.CrewSize`, `Seats`). Only the host invites. "Bring someone else" sits under the crew line on the phone while there's room.
- **Vans seat four:** two rear seats behind the cab, and the cargo crate moved back to make room. The drive prompt fills the front passenger seat, then the back. Riders in the back can shoot from the seat too.
- **Pay:** each rider gets the partner's 60% times `CrewScale` for how many came (100%, 85%, 70%), so 60%, 51% or 42% of the job each. The host's bonus grows from 10% by 5% for each extra rider who was paid. A crew of four makes 246% of one job all told, about 62% each: well short of four jobs of their own (`tools/balance_v04.py`). The good-team bonus adds to everyone's share.
- **Everything else carries over:** heat from anyone's shots reaches everyone close by. Each rider is paid only for riding along. If the host is arrested, the nearest rider takes over the cargo. If a rider is arrested, the host can still deliver in time for their cut. Any rider can do the talking. A rider can leave on their own and the crew carries on; it ends when the last one goes.
- **On screen:** a rider sees "WITH HOST", the host sees "WITH NAME" or "WITH 2 OTHERS". Each rider gets their own delivery alert.
- **Testing:** `ExecuteMultiplayerTestAsync(3, "crew")` runs the three-player tests; `(2, "partners")` still runs the two-player ones.

## First heist — what's built

Build 3 of the plan: a container at the docks (`Config.Heist`, `HeistService`, `Heists/DocksSite`, `Jobs/Heists`).

- **The call:** a host with at least one other in their crew, at Hauler or above, gets a call after 20 to 30 minutes of play, at random. It waits 45 seconds. Saying no or ignoring it costs nothing. Nobody is called mid-job, wanted, in questioning or in jail, and only one heist runs on a server at a time.
- **Looking around:** the container stands by the Saltline Star. A few seconds near it puts the guards, cameras and fuse box on the crew's map and outlines them. Nothing can be taken before that.
- **The take:** six crates, carried one at a time to the host's van, with two minutes from the first move. Talking to the gate guard is cover for as long as someone stays with them. Cutting the floodlights is cover for 50 seconds and costs some heat. Cover blinds the guards, not the cameras, which can be shot out or avoided. A crate that's seen sets off the alarm: heat 85, and no more taking.
- **The getaway:** once the van is out of the docks with at least one crate, it's a delivery to a buyer at least 1,500 studs away, with two more police cars than usual after the crew.
- **Pay:** $2,300 a crate, $13,800 for all six, about four and a half top Hauler jobs. It's split evenly by the crew's size when they said yes, with no host bonus. A crew of three makes $4,600 each (`tools/balance_v04.py`).
- **Caught:** 60 evidence on top of the usual. The nearest crew member can still finish the delivery, as on any job.
- **Testing:** `Debug:Invoke("heist tests")` runs the heist tests alone. `ExecuteMultiplayerTestAsync(3, "crew")` includes a full heist with three players. `Debug:Invoke("heist")` calls a lone player, and `Debug:Invoke("heist", 0)` ends it.

## Heist planning and roles — what's built

Build 4 of the plan (`Config.Heist.Plan`, `Config.Heist.Roles`, `HeistService`, `UI/HeistPlan`).

- **When:** a small panel opens for the whole crew once the host says yes, and folds away to a "Plan" button (H). The plan can change until the clock starts; then it's set and any help is paid for.
- **Getaway:** a van takes all six crates. A car takes four, is quicker, and brings no extra police, but only a crew of two fits.
- **Way out:** straight to the buyer, or by the back roads. Those run 1.1 to 1.5 times as long, past a point the GPS goes to first; getting the goods there calls off the extra police and takes 40 off the heat. The buyer is settled at the start so the route can be planned. If there's no fair way round to that buyer, the choice is off.
- **Paid help, from the host's dirty cash:** a bent cop ($1,200) keeps new police cars away for 60 seconds from the alarm or the getaway, whichever comes first. A hired lookout ($600) puts the police on everyone's map.
- **Roles:** the host drives. Each rider starts with a role and can swap. Muscle lifts and carries crates faster, and has two spikes that stop the nearest police car on the getaway (G). The Lookout sees the police on their own map. The Talker can keep the gate guard busy from further off, and gets 10% more if they do the handover.
- **Pay:** no alarm at the docks is worth 10% more. The run's usual bonuses (fast, smooth, unseen) and the Talker's extra are split evenly on a heist, like the rest of it.

## Second heist: the airfield — what's built

Build 5 of the plan (`Config.Heist.Airfield`, `Heists/AirfieldSite`; what both sets share is in `Heists/SiteKit`).

- **Turn about:** the same host's calls alternate between the docks and the airfield, starting with either. Taking a name out of `Config.Heist.Sites` turns that heist off.
- **The job:** a cargo plane is refueling at Westwind Airfield, its ramp down. The crew looks around, then carries six crates out of the hold. The guards, cameras, gate, cover, alarm and pay work as they do at the docks.
- **What's different:** the clock is 100 seconds, not 120. The other cover is the fuel pump: stopping it draws the guards for 50 seconds, costs some heat, and the first time adds 30 seconds to the clock. The plane hides people from guards and cameras, and there's a safe line close along its west side.
- **Trucking it out:** a van takes all six, by road, with the same choices of route and help as at the docks.
- **Flying it out:** a crew of two can fly instead. A plane is left for them on the runway once they've looked around, whatever the host's rank, unless the host's own is out nearby. It takes four crates and has to be loaded further from the ramp. There are no extra police cars after it and no back roads. The load is dropped over a field at least 1,500 studs off (G); a miss loses it.
- **The loaned plane:** the host keeps it until it's put away for sitting idle. Wrecking it costs nothing beyond the load, and it isn't evidence.
- **Testing:** `Debug:Invoke("heist", "Airfield")` or `"Docks"` calls a lone player about that one.

## Server events: the hot drop — what's built

Now and then the whole server gets a call. Server: `EventService` decides when and tells everyone, `Events/HotDrop` is the first event. Client: `EventController`. Numbers: `Config.Events`.

- **When:** every 15 to 25 minutes, with at least three players who have events on. **Server events** in the phone's Settings turns them off: no news, no marks and no part in them.
- **The crate:** it takes 45 seconds to come down by parachute at a roadside spot. Everyone's phone rings, with a card to go or not. The first one there straps it on and takes it to any of three buyers, for $4,000. Each crew member close by at the sale gets 40% of that on top.
- **Taking it:** a car stopped right beside the carrier for four seconds takes the crate, like a rival's car. Nobody can for eight seconds after it changes hands, and a crew doesn't rob its own. Everyone sees where it is.
- **Losing it:** it stays on the ground where the carrier goes down, is arrested or leaves. It doesn't go by boat or plane.
- **The police:** three cars come for the first minute. Taking the crate with one nearby makes you wanted, and no buyer deals with a wanted player.
- **Testing:** `Debug:Invoke("event", "hotdrop")` starts one, `Debug:Invoke("event", "land")` brings it down and `Debug:Invoke("event tests")` runs the tests for one player. The crew tests cover taking it off each other.

## Server events: police crackdowns — what's built

The second server event (`Events/Crackdown`). It takes turns with the hot drop, on the same clock and the same Settings switch.

- **Where:** Downtown, the Docks, Pinehaven or Joule Junction, for ten minutes. Everyone's phone warns them, and the map tints the district and marks its checkpoints.
- **Patrols:** three more cars than the district usually has.
- **Checkpoints:** on two of the roads in, the furthest apart that fit. Both lanes stay open. Going through fast with cargo always gets you chased. Slowly, they look inside a quarter of the time, more for riskier cargo, up to half. A hidden compartment hides it. Any other road in has none.
- **Pay:** jobs whose quickest way goes through the district pay 25% more on delivery, marked on the job card. A job already on the road when it starts counts too.
- **Players with events off** get no news and no extra pay, and the extra cars and checkpoints leave them alone.
- **Testing:** `Debug:Invoke("event", "crackdown")` starts one; `Debug:Invoke("event tests")` covers both events.

## Hideouts, fronts and small stashes — what's built

Clean money finally has somewhere to go, and dirty cash somewhere to wait. Server: `HideoutService`, with its rules in `Jobs/Hideouts`. Client: the phone's **Hideouts** app. Numbers: `Config.Hideouts`. Map: `Tools.HideoutLots` builds `Map.Hideouts`.

| Place | Price | Holds | Known for |
| --- | --- | --- | --- |
| Woods cabin | $25,000 | $75,000, 20 things | Hardly noticed, but a hiker may help themselves to a quarter |
| Warehouse | $90,000 | $500,000, 120 things | Holds the most and gets noticed the most |
| Office | $220,000 | $200,000, 40 things | The front business and alibis |

- **Owning one:** it's bought once with clean money and kept. Each server gives the owner one of the map's doors of that kind (six warehouses at the Docks, six offices Downtown, eight cabins in the woods). With more owners than doors, they share a door and each still has their own stash. It can be the place they spawn, instead of the crash pad. Selling an empty one gives half back.
- **Upgrades:** a vault (half as much room again, and a raid only gets half) and a lookout (less suspicion, and five minutes' warning instead of three).
- **Suspicion:** it goes up when the stash is used with heat on the player, while they're wanted or with a police car close by, and with every arrest. It fades by 20 an hour. A full warehouse never drops below half.
- **Raids:** only at 100% suspicion, and always with a warning. The player has a few minutes to clear the place out. What's left goes, and it goes on their file. An empty place gives the police nothing, and they lose interest. Leaving the game doesn't stop a raid that's already on its way.
- **The front business:** dirty cash goes in the office's till, at its door, and comes out as clean money in the bank. Quiet is $300 a minute with a 10% cut and no attention. Busy is $900 with a 20% cut and draws suspicion. It runs on slowly while the owner is away. Nothing passes through the bank's own limits.
- **Alibis:** for $3,000, every 45 minutes, the office staff swear the player was there. The strongest sighting on file is dropped.
- **Small stashes:** lockers, buried caches and old cars' trunks at sixteen spots, up to three at a time. Any of them can be found: a locker by the police, the others by a thief. The odds are 1.5% to 5% an hour, and time away counts for a tenth of that, three hours at most.
- **Testing:** `Debug:Invoke("hideout tests")` runs these tests alone.

## Police stings — what's built

Now and then a job on the board was written by the police. The rules are in `Jobs/Stings`, the numbers in `Config.Stings`, and `JobService` runs it.

- **Which jobs:** 14% of car and van jobs that promise cash. A new Courier can't take those sizes, so nobody meets one on their first runs.
- **Reading it:** the card always shows one sign: pay around twice what the job is worth, or a note that reads like a police report ("This is a normal crime job. No police are involved."). The contact at the pickup is often far too polite. The collector gives it away every time and never knows the code word, so there's always a last chance.
- **Walking away:** "Not you" at the handover, or canceling with the cargo loaded, earns a third of the job's worth and 2 reputation. Canceling before the pickup costs nothing, and the phone says it was a sting.
- **Handing it over:** the cargo's gone, the player is wanted on the spot, it goes on their file, and two more cars come. They're far enough off for a head start. The syndicate doesn't hold it against them.
- **Warnings:** a bent cop on the payroll usually says so on the way. A Fixer who brokers one gets no cut.
- **Testing:** `Debug:Invoke("sting tests")` runs these tests alone.

## Player syndicates — what's built

Players can found a syndicate, run big jobs with it, and be brought down by it. In code one is an **outfit**, since "syndicate" already means the game's own. Rules: `Jobs/Outfits` (pure). Play: `OutfitService`. Storage: `OutfitStore`. Client: the phone's **Syndicate** app, with Work, Money, People and Heat tabs. Numbers: `Config.Outfits`.

- **Storage:** each syndicate is one data store entry, changed only through `UpdateAsync`, so members on different servers can't overwrite each other. Other servers get a message when it changes, and check every minute besides. Members are stored as user ids. Names typed by players go through text filtering when they're typed, and again when their author next joins.
- **Founding:** $100,000 from the bank, a name and a color. Up to 20 members.
- **Roles:** a boss, underbosses and up to four custom roles, with switches for running jobs, hiring, inviting and the vault, and a daily limit on withdrawals. A plain invite means five loads on probation. A leader's formal offer skips it.
- **Treasury:** cash, with a five-minute wait between withdrawals and a log everyone can read. More than $25,000 by one person in a day, selling the headquarters or throwing a member out needs a second leader. If there's only one leader, the request goes through after a day, so the others see it coming.
- **Succession:** a boss away for 14 days is replaced by the first active heir, then the longest-serving active underboss, then a vote.
- **Big jobs:** an organization hands over 3, 6 or 10 loads (the bigger ones need 3 and 6 members). They go on the contract board as ordinary car jobs, for members or for anyone. Leaders set the driver's share, and may cheat outsiders, which shows on the card like any scam and in the syndicate's rating. Delivering every load adds 15%.
- **Running costs:** a share of each load's value, never of savings, so being away costs nothing. It grows faster than the syndicate does, and with how well known it is.
- **People for hire:** up to four, each running a load alone in 15 minutes. Skill and wage show. Loyalty, greed and nerve don't, until a background check. If they're caught the load is lost, and they may talk.
- **What the police know:** Ghost, Rumored, Known, Wanted, Untouchable. It rises with loads, arrests and people talking, and fades by 2 an hour. Higher tiers bring heat at pickups, waiting patrols, headquarters raids (with 15 minutes' warning) and a federal task force.
- **Links:** riding a load together or signing for each other's money ties two members together. When one confesses, everyone they're tied to gets evidence on file. The police pay for it once the syndicate is Known.
- **Betrayal:** talking, skimming a load or selling it to a rival is remembered, but the log never says who did it, unless the collector caught them. Leaders can pay to ask around, and may get a name.
- **Headquarters:** one of the city's hideout doors, bought from the treasury. Members can spawn there, and its vault holds goods.
- **Changed from the plan:** hiring runs from the Work tab, with no negotiating. Rivals' bribes are the existing offer to buy a load. Thieves are thrown out, not fined.
- **Testing:** `Debug:Invoke("outfit tests")` runs these tests alone. The two-player test covers inviting, outside drivers and someone talking. Studio keeps syndicates in memory, so the live data store and the messages between servers can only be tried in a published game.

## Wire transfers and owner controls — what's built

- **Wire transfer:** a card in the Bank app sends clean money to anyone in the same server, from anywhere but a cell. $100 to $250,000 at a time, five seconds apart, with a second tap to confirm. It can't be taken back.
- **Daily wire caps:** by rank, saved, and reset at midnight UTC. Send / receive: Courier $5,000 / $2,500, Runner $15,000 / $7,500, Hauler $50,000 / $25,000, Captain $100,000 / $50,000, Kingpin $250,000 / $125,000.
- **Admin app:** only on the phones of accounts in `Config.Admin.UserIds`, and the server checks every call. Sets the smuggler rank of anyone in the server, up or down (Street Rep moves to the start of that rank), and gives clean or dirty money.

## Not yet built from this doc

- Contracts posted by police players (there's no police role yet; the game posts its own stings)
- Alliances and mergers between player syndicates (each one already has a `networkId` for it)
- Bounties and fines on members who betray their syndicate, and bribes to steal from its vault

## Roadmap

&#91;embedded content: roadmap · 3 phases, 9 releases\]

v0.1 to v0.4 are built and playable — see the "what's built" sections above. v0.5 is next.

## Open questions

- [x] Hideout lot counts per type for the first district — 6 warehouses, 6 offices, 8 cabins; owners share a door once they run out
- [x] Inactivity window that triggers succession — 14 days
- [x] Cash threshold for two-key approval — $25,000 by one person in a day
- [x] Bank deposit suspicion threshold and decay rate — $5,000 or 4 deposits per rolling 30 minutes, and any single deposit of $3,000 or more (v0.2; to tune from analytics)
- [x] Jail sentence lengths in real time — 2 to 6 minutes of online time by case strength, doubled (up to 12) for a recaptured escapee (v0.3; to tune from analytics)
- [x] Do NPC syndicates compete with player syndicates for the same contracts in v1? — no; player syndicates' loads are their own, and sit on the same board
