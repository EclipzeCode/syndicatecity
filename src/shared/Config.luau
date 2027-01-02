--!strict
-- Tunable numbers for v0.1. Shared so the client can read limits (e.g. max heat) for UI.

local Config = {
	-- Heat is short-term police attention. It decays on its own, rises with what police see (see
	-- Police.Detection) and, more slowly, with reckless driving nobody saw. Higher heat makes
	-- patrols quicker to get suspicious.
	Heat = {
		Max = 100,
		TickSeconds = 0.5,
		DecayPerSecond = 1,
		-- studs/second; walking is ~16, so this only triggers in vehicles. The GPS shows it as the limit.
		SpeedingThreshold = 80,
		-- unseen speeding: heat per second at SpeedingFullOver studs/s over the limit (25% of it
		-- just over), after SpeedingGraceSeconds of continuous speeding
		SpeedingHeatPerSecond = 1.5,
		SpeedingFullOver = 25,
		SpeedingGraceSeconds = 1.5,
		-- become wanted at this heat, stop being wanted once heat falls to ClearThreshold
		WantedThreshold = 50,
		ClearThreshold = 20,
	},

	-- What makes one run different from the next (shared: RunRules; server: JobService).
	Runs = {
		-- switches: cargo with its own rule, and the optional bonuses
		CargoRules = true,
		Bonuses = true,
		-- the kinds of job driven on the road, where crashes count
		DrivenKinds = { "car", "van" },
		-- Each rule belongs to some cargo (Jobs.Tiers) and multiplies the job's pay by PayScale.
		-- CutsPay: it can lower the pay, by Cut for each crash (fragile) or second late (timed),
		-- never below Min of it; only on jobs that pay cash on delivery. DrivenOnly: DrivenKinds
		-- only. RiskScale multiplies the cargo's police risk; Acceleration and Brake the car's.
		Traits = {
			-- the odd ones (server: OddCargoService): Load is what rides on the roof
			{
				Id = "lively",
				Name = "Lively",
				Rule = "Stop for long and it wanders off. Each time costs you 8%.",
				Cargo = { "Prize goat" },
				Load = "Goat",
				Color = Color3.fromRGB(186, 230, 130),
				PayScale = 1.3,
				RiskScale = 1,
				CutsPay = true,
				DrivenOnly = true,
				Cut = 0.08,
				Min = 0.6,
				Acceleration = 1,
				Brake = 1,
			},
			{
				Id = "melting",
				Name = "Melting",
				Rule = "It melts all the way there. The sooner it arrives, the more it's worth.",
				Cargo = { "Block of ice" },
				Load = "IceBlock",
				Color = Color3.fromRGB(150, 224, 255),
				PayScale = 1.45,
				RiskScale = 1,
				CutsPay = true,
				DrivenOnly = true,
				-- for every second on the way
				Cut = 0.003,
				Min = 0.55,
				Acceleration = 1,
				Brake = 1,
			},
			{
				Id = "ticking",
				Name = "Ticking",
				Rule = "Keep above 25 mph, or it counts down. If it goes off, you get half.",
				Cargo = { "Ticking crate" },
				Load = "TickingCrate",
				Color = Color3.fromRGB(255, 130, 96),
				PayScale = 1.5,
				RiskScale = 1,
				CutsPay = true,
				DrivenOnly = true,
				Cut = 0.5,
				Min = 0.5,
				Acceleration = 1,
				Brake = 1,
			},
			{
				Id = "sliding",
				Name = "Sliding",
				Rule = "Hard corners and crashes knock it about, 7% each time.",
				Cargo = { "Grand piano" },
				Load = "Piano",
				Color = Color3.fromRGB(226, 182, 255),
				PayScale = 1.4,
				RiskScale = 1,
				CutsPay = true,
				DrivenOnly = true,
				Cut = 0.07,
				Min = 0.5,
				Acceleration = 1,
				Brake = 1,
			},
			{
				Id = "fragile",
				Name = "Fragile",
				Rule = "Every hard crash cuts your pay 10%.",
				Cargo = { "Stolen electronics", "Forged paintings", "Rare whiskey" },
				Color = Color3.fromRGB(120, 214, 255),
				PayScale = 1.15,
				RiskScale = 1,
				CutsPay = true,
				DrivenOnly = true,
				Cut = 0.1,
				Min = 0.5,
				Acceleration = 1,
				Brake = 1,
			},
			{
				Id = "hot",
				Name = "Hot",
				Rule = "Patrols notice it from further off.",
				Cargo = { "Unlicensed fireworks", "Uncut gems" },
				Color = Color3.fromRGB(255, 120, 96),
				PayScale = 1.25,
				RiskScale = 1.35,
				CutsPay = false,
				DrivenOnly = false,
				Cut = 0,
				Min = 1,
				Acceleration = 1,
				Brake = 1,
			},
			{
				Id = "timed",
				Name = "Timed",
				Rule = "Your pay drops 1% for every second you're late.",
				Cargo = { "Bootleg DVDs", "Prototype chips" },
				Color = Color3.fromRGB(255, 204, 51),
				PayScale = 1.2,
				RiskScale = 1,
				CutsPay = true,
				DrivenOnly = false,
				Cut = 0.01,
				Min = 0.6,
				Acceleration = 1,
				Brake = 1,
			},
			{
				Id = "heavy",
				Name = "Heavy",
				Rule = "Your car speeds up and brakes slower.",
				Cargo = { "Car parts" },
				Color = Color3.fromRGB(196, 186, 226),
				PayScale = 1.15,
				RiskScale = 1,
				CutsPay = false,
				DrivenOnly = true,
				Cut = 0,
				Min = 1,
				Acceleration = 0.65,
				Brake = 0.7,
			},
		},
		-- How the odd loads behave. Nothing happens within StartsAfter studs of the pickup or SafeNear
		-- of the dropoff. Speeds in studs/s.
		Odd = {
			StartsAfter = 60,
			SafeNear = 110,
			GoatSeconds = 6,
			GoatRoam = 26,
			FuseSpeed = 40,
			FuseSeconds = 30,
			-- how much of a second comes back for each one at speed
			FuseBack = 0.35,
			-- how hard a corner pulls (turn rate x speed) before the piano goes, and for how long
			SlidePull = 82,
			SlideSeconds = 0.4,
			SlideRest = 2.5,
		},
		-- The time to beat: the route's estimated seconds (Jobs.RouteSpeeds) times the kind's
		-- Scale, plus Grace for loading, setting off and parking. Timed on real routes
		-- (Tools.RouteTimes): keeping to the speed limit, a car takes 0.73 to 0.95 of the estimate,
		-- usually 0.84. Boats and planes haven't been timed, so theirs are generous.
		Target = {
			Scale = { backpack = 1, car = 0.9, van = 0.95, boat = 1.1, plane = 1 } :: { [string]: number },
			Grace = 20,
		},
		-- each bonus, as a share of the job's pay (unseen: the police never followed you)
		BonusShares = { fast = 0.1, smooth = 0.1, unseen = 0.5 } :: { [string]: number },
		-- knocks closer together than this are one crash
		CrashGapSeconds = 1.5,
		-- The hot streak (server: StreakService): delivery number FromDelivery in a row adds
		-- FirstShare of its pay to the pot, and each one after it Step more, up to MaxShare.
		-- Collecting the pot, or losing it, starts over.
		Streak = {
			Enabled = true,
			FromDelivery = 2,
			FirstShare = 0.3,
			Step = 0.1,
			MaxShare = 0.6,
		},
		-- Surprises on the way (server: SurpriseService): Chance of the road jobs (Kinds) get one,
		-- never more, once the player has AfterJobs behind them, and never while they're wanted.
		-- Reroute: the dropoff moves. Chase: a rival syndicate's car comes for the cargo. Offer: a
		-- rival's buyer wants the load. Each has its own switch.
		Surprises = {
			Enabled = true,
			Reroute = true,
			Chase = true,
			Offer = true,
			Chance = 0.2,
			AfterJobs = 5,
			Kinds = { "backpack", "car", "van" },
			-- it comes this many seconds after loading; if it can't just then (wanted, say) it
			-- keeps trying for GiveUpSeconds, and not once the dropoff is under MinSecondsLeft away
			Delay = { 6, 18 },
			GiveUpSeconds = 30,
			MinSecondsLeft = 20,
			-- a new dropoff is at least MinRouteSeconds off, and no more than MaxExtraSeconds
			-- further than the old one
			MinRouteSeconds = 20,
			MaxExtraSeconds = 45,
			-- what the syndicate adds for the trouble, as a share of the job's pay
			ReroutePay = 0.2,
			ChasePay = 0.15,
			-- the rival's car gives up if it hasn't caught sight of the player in MeetSeconds, after
			-- MaxSeconds, or once they're within SafeDistance of the dropoff. Nearly stopping beside
			-- it for CatchSeconds loses the cargo. (The rest is Retaliation's hit squad.)
			MeetSeconds = 25,
			MaxSeconds = 75,
			SafeDistance = 70,
			CatchSeconds = 4,
			-- the buyer pays this many times the job's pay, and waits OfferSeconds for an answer.
			-- Selling adds BetrayScore x (0.5 + vengefulness) to the syndicate's grudge and costs
			-- reputation (Reputation.ReasonScale betrayed)
			OfferPay = 2,
			OfferSeconds = 20,
			BetrayScore = 35,
		},
	},

	-- Jobs with a friend (server: PartnerService, Jobs/Partners): a player on a job brings one other
	-- along. The partner's pay is on top of the host's, not out of it.
	Partners = {
		Enabled = true,
		-- the partner's share of the job's pay (for a job at most one size above their own rank) and
		-- of its Street Rep, and what the host makes on top for bringing them
		-- (each of a pair makes twice what the host would alone: the host the job and as much again)
		PayShare = 2,
		RepShare = 0.5,
		HostBonus = 1,
		-- to be paid: within NearDistance of the host for RideShare of the trip, and at the handover;
		-- and no more than MaxPerHour jobs an hour
		NearDistance = 60,
		RideShare = 0.6,
		MaxPerHour = 20,
		-- an invite reaches this far, lasts InviteSeconds, and can be repeated to the same player
		-- after AskAgainSeconds. Nobody joins later than JoinSeconds after the cargo's loaded.
		InviteDistance = 40,
		InviteSeconds = 20,
		AskAgainSeconds = 60,
		JoinSeconds = 45,
		-- a pair splits up once the host has had no job for this long
		IdleSeconds = 300,
		-- the passenger can shoot from the seat (Weapons.Pistol.Seat)
		SeatShooting = true,
		-- heat from either's gunfire goes to both while they're within NearDistance
		SharedHeat = true,
		-- a surprise comes this often with a partner along (Runs.Surprises.Chance alone), and it's
		-- a rival's chase at least ChaseShare of the time, whose car takes RivalHealth hits with
		-- the partner in the seat (Retaliation.SquadHealth otherwise)
		SurpriseChance = 0.35,
		ChaseShare = 0.6,
		RivalHealth = 9,
		-- the partner can talk to the contact and the collector for the host (who has to be within
		-- NearDistance, at the wheel say); not on Courier jobs, whose cargo is on the host's back
		StandIn = true,
		-- a good team: each job in a row that went well adds this much to what both make on the next
		TeamStep = 0.05,
		TeamMax = 0.15,
		-- one of them is arrested with the cargo loaded: the other can still finish the job for both.
		-- They get the drive that's left, times Slack and Extra seconds on top, between Min and Max;
		-- for Grace seconds the police don't look at the cargo they've just taken over
		FinishTogether = true,
		Finish = { Slack = 1.5, Extra = 45, Min = 90, Max = 300, Grace = 20 },
		-- Crews: a host can bring up to CrewSize - 1 others, as many as the job's vehicle has room
		-- for (Seats, by kind of job; on foot, anyone). Each is paid PayShare times CrewScale for how
		-- many came (so four people make less each than on four jobs of their own), and the host
		-- makes HostBonus for the first and HostExtra for each one after.
		CrewSize = 4,
		Seats = { backpack = 3, car = 1, van = 3, boat = 1, plane = 1 },
		CrewScale = { 1, 0.85, 0.7 },
		HostExtra = 0.05,
	},

	-- Heists (server: Jobs/Heists, Heists/DocksSite, Services/HeistService). Now and then a crew whose
	-- host holds Rank gets a call: a syndicate wants a container off the freighter at the docks. Never
	-- on a schedule, and saying no (or nothing) costs nothing.
	Heist = {
		Enabled = true,
		Rank = "hauler",
		-- the host and at least one other, in a crew (Config.Partners)
		MinCrew = 2,
		-- minutes of play between calls to the same host (a random time in this range), and how
		-- long the call waits for an answer
		CallMinutes = { 20, 30 },
		AnswerSeconds = 45,
		-- once they've said yes: this long to get the goods off the docks, or the buyer moves on
		TimeLimit = 15 * 60,
		-- who calls (never the syndicate that owns the ship: Saltline)
		Callers = { "marlow", "ridgeback" },
		-- the crates in the container and what each pays the crew altogether, split evenly between
		-- them on delivery (about 4.5 top Hauler jobs for all six)
		Crates = 6,
		PayPerCrate = 11500,
		-- looking around first: a crew member within ScoutDistance of the container for ScoutSeconds
		-- marks the guards and the cameras on everyone's map (nothing can be taken before)
		ScoutDistance = 90,
		ScoutSeconds = 4,
		-- the take: holding TakeSeconds at the container lifts a crate; carried within LoadReach of the
		-- host's van it goes in. Carrying slows you to CarrySpeed. The clock (each site's Clock) is from the
		-- first crate or the first cover, whichever comes first; after that nothing more can be taken
		TakeSeconds = 2,
		LoadReach = 11,
		CarrySpeed = 11,
		-- cover: talking to the gate guard keeps the guards looking the other way while the talker stays
		-- within TalkReach of him; cutting the floodlights at the fuse box does it for DistractSeconds,
		-- with DistractHeat for whoever cut them
		TalkSeconds = 1.5,
		TalkReach = 14,
		DistractSeconds = 50,
		DistractHeat = 15,
		-- who notices a crate going by: a guard without cover, within GuardSight in front of him and
		-- nothing in the way; a working camera (cover or not) within CameraRange in its field of view.
		-- Shooting a camera out works as anywhere else (CameraService). Noticed: the alarm goes
		GuardSight = 40,
		GuardFieldOfView = 130,
		GuardSpeed = 6,
		CameraRange = 60,
		CameraFieldOfView = 70,
		-- the getaway: the host's van with at least one crate, ExitDistance from the container, becomes
		-- a delivery to a buyer at least BuyerDistance away. The police want it: heat to Heat.Quiet (or
		-- Heat.Loud after an alarm, or for everyone close when it goes off), ExtraPursuers more cars
		-- after it than usual, and the cargo draws them like Risk
		ExitDistance = 160,
		BuyerDistance = 1500,
		Heat = { Quiet = 40, Loud = 85 },
		AlarmReach = 200,
		ExtraPursuers = 2,
		Risk = 3,
		-- The plan, open from the yes until the clock starts. The host picks the getaway: a van takes
		-- every crate; a car (crews of up to CarCrew) only CarCrates, but it's quicker and brings no
		-- extra police; from the airfield it's a plane instead (left there for them, unless the
		-- host's own is out close by), with PlaneCrates dropped over a field: no road, no police cars,
		-- and no back roads. And the way out: straight to the buyer, or by the back roads, past a point
		-- that makes the drive DetourMin to DetourMax times as long; getting the goods within
		-- BackReach of it calls off the extra police and takes BackHeat off everyone aboard.
		-- Help is paid by the host (dirty cash) as the clock starts: a bent cop keeps new police cars
		-- away for CopSeconds from the alarm or the getaway, whichever's first; a hired lookout puts
		-- the police on everyone's map.
		Plan = {
			CarCrew = 2,
			CarCrates = 4,
			PlaneCrates = 4,
			DetourMin = 1.1,
			DetourMax = 1.5,
			BackReach = 90,
			BackHeat = 40,
			CopPrice = 1200,
			CopSeconds = 60,
			LookoutPrice = 600,
		},
		-- What each rider does (the host drives). Muscle: lifts a crate in MuscleSeconds, carries it at
		-- MuscleSpeed, and has Spikes to stop a police car within SpikeReach on the getaway. Lookout:
		-- the police on their own map. Talker: keeps the gate guard busy from up to TalkerReach, and
		-- talks the buyer into TalkerShare more if they do the handover.
		Roles = {
			MuscleSeconds = 0.8,
			MuscleSpeed = 15,
			Spikes = 2,
			SpikeReach = 90,
			TalkerReach = 30,
			TalkerShare = 0.1,
		},
		-- off the docks with no alarm: this much more from the buyer
		QuietShare = 0.1,
		-- arrested with the goods: this much more evidence than an ordinary bust
		CaughtEvidence = 60,
		-- The two heists, which take turns when the same host is called again (take one out to turn it
		-- off). Each says where its things are: the goods, the guard post on the road side (looking
		-- to -X, turned by GateTurn), the switch that's the other cover, the guards' beats and the
		-- cameras (on poles, looking at Look). Clock is how long the take lasts; cutting the switch
		-- the first time adds SwitchSeconds to it. Small is the getaway only a pair can take, with
		-- fewer crates: "car" or "plane". The rest is what the crew's told.
		Sites = { "Docks", "Airfield" },
		-- the docks: a container (its doors open to -X) and a fuse box for the floodlights. The
		-- cameras watch the lane toward the crane (south) and the quay east of the container, not its
		-- doors: north of it is where a van can wait unseen, which is what looking around is for
		Docks = {
			Small = "car",
			Clock = 120,
			SwitchSeconds = 0,
			Place = "the docks",
			Title = "The docks job",
			Offer = "A job at the docks",
			Wants = "a container off the Saltline Star",
			GoodsName = "The container",
			SwitchName = "Fuse box",
			SwitchHint = "a fuse box for the lights",
			CutTitle = "The floodlights are out",
			CutText = "The guards are off to see why.",
			CutCover = "lights out",
			BackTitle = "The lights are back",
			EmptyText = "The container's empty",
			LateText = "The shift's changing.",
			Goods = Vector3.new(3442, 1.2, -845),
			GatePost = Vector3.new(3376, 1.2, -862),
			GateTurn = 0,
			Switch = Vector3.new(3398, 1.2, -795),
			Beats = {
				{ Vector3.new(3418, 1.2, -885), Vector3.new(3418, 1.2, -805) },
				{ Vector3.new(3464, 1.2, -885), Vector3.new(3464, 1.2, -725) },
			},
			Cameras = {
				{ At = Vector3.new(3386, 1.2, -826), Look = Vector3.new(3410, 2, -810) },
				{ At = Vector3.new(3470, 1.2, -800), Look = Vector3.new(3466, 2, -850) },
			},
		},
		-- Westwind Airfield: a cargo plane refueling on the lot, nose to the runway, its ramp down
		-- behind it. Stopping the pump keeps it there longer. One camera watches the lane by the
		-- hangar, the other the plane's west side out to the edge of the lot; the ramp, and close
		-- along the plane's side, are out of their sight. Plane is where the crew's own is left for
		-- them (on the runway, nose to the east), if they're flying the goods out
		Airfield = {
			Small = "plane",
			Clock = 100,
			SwitchSeconds = 30,
			Place = "the airfield",
			Title = "The airfield job",
			Offer = "A job at the airfield",
			Wants = "the cargo off a plane refueling at Westwind",
			GoodsName = "The cargo plane",
			SwitchName = "Fuel pump",
			SwitchHint = "the fuel pump",
			CutTitle = "The pump's off",
			CutText = "The plane's stuck here longer, and the guards are off to see why.",
			CutCover = "pump off",
			BackTitle = "The pump's running again",
			EmptyText = "The plane's empty",
			LateText = "The plane's fueled and closing up.",
			Goods = Vector3.new(-3097, 0.5, 850),
			GatePost = Vector3.new(-3072, 0.5, 940),
			GateTurn = 90,
			Switch = Vector3.new(-3114, 0.5, 922),
			Beats = {
				{ Vector3.new(-3060, 0.5, 852), Vector3.new(-3060, 0.5, 925) },
				{ Vector3.new(-3137, 0.5, 822), Vector3.new(-3137, 0.5, 890) },
			},
			Cameras = {
				{ At = Vector3.new(-3053, 0.5, 846), Look = Vector3.new(-3057, 2, 885) },
				{ At = Vector3.new(-3140, 0.5, 896), Look = Vector3.new(-3140, 2, 850) },
			},
			Plane = Vector3.new(-3170, 0.5, 768),
		},
	},

	Jobs = {
		BoardSize = 10,
		-- jobs anyone can take (MinReputation 0) the board always keeps, so newcomers have work
		MinStarterJobs = 3,
		-- v0.4 job sizes (server: Jobs/JobKinds). Every contract is one kind, and only players
		-- holding its Rank (Config.Progression) can take it. Vehicle: the contact only loads the
		-- cargo into one of these parked close by (nil: anything, even on foot). Points: which
		-- pickups and dropoffs it runs between ("road" points, or ones whose Kind attribute is
		-- "boat" or "plane"). Tiers: the only tiers it comes in (nil: any). The scales multiply
		-- the tier's payout, units, police risk and Street Rep. The board keeps MinOnBoard of each
		-- kind it has routes for, then fills by Weight.
		Kinds = {
			{
				Id = "backpack",
				Name = "Backpack",
				Rank = "courier",
				Points = "road",
				Tiers = { "Routine" },
				PayScale = 0.55,
				UnitScale = 0.5,
				RiskScale = 0.5,
				RepScale = 1,
				Weight = 3,
				MinOnBoard = 3,
			},
			{
				Id = "car",
				Name = "Car",
				Rank = "runner",
				Points = "road",
				PayScale = 1,
				UnitScale = 1,
				RiskScale = 1,
				RepScale = 1,
				Weight = 4,
				MinOnBoard = 3,
			},
			{
				Id = "van",
				Name = "Van",
				Rank = "hauler",
				Vehicle = "Van",
				Points = "road",
				Tiers = { "Standard", "High-value" },
				PayScale = 1.7,
				UnitScale = 1.8,
				RiskScale = 1.25,
				RepScale = 1.6,
				Weight = 2,
				MinOnBoard = 1,
			},
			{
				Id = "boat",
				Name = "Boat",
				Rank = "captain",
				Vehicle = "Boat",
				Points = "boat",
				-- (v0.6: boats are bought now, so they pay well over a van; see Dealership.Craft)
				-- (the pay rework: four times what they were in every tier, High-value ones included,
				-- whose own range had already gone up more than the rest)
				PayScale = 6.8,
				HighValueScale = 2 / 3,
				UnitScale = 2.5,
				RiskScale = 1.1,
				RepScale = 2.2,
				Weight = 1,
				MinOnBoard = 1,
			},
			{
				Id = "plane",
				Name = "Plane drop",
				Rank = "kingpin",
				Vehicle = "Plane",
				Points = "plane",
				-- (v0.4 M6 balance: 2.8 kept a Kingpin at about 1.5x a Captain's money per minute,
				-- like the other rank steps; flights are short. v0.6: planes are bought now and cost
				-- the most of anything, so drops pay the most by far)
				PayScale = 9.6,
				HighValueScale = 2 / 3,
				UnitScale = 3,
				RiskScale = 0.7,
				RepScale = 3,
				Weight = 1,
				MinOnBoard = 1,
			},
		},
		-- boat and plane routes have no roads: their time is the straight line at these speeds
		-- (the plane's is slow to allow for taxiing, taking off and lining up the drop)
		WaterRouteSpeed = 60,
		AirRouteSpeed = 45,
		-- plane drops (Kingpin): the crate is let go over the drop zone (the "DropCargo" remote,
		-- key G) and parachutes down. It counts if the plane is within DropRadius studs of the
		-- zone (flat distance) and no more than MaxDropHeight above it; otherwise the crate is
		-- lost. It takes FallSeconds to come down.
		Drop = {
			Radius = 110,
			MaxHeight = 450,
			FallSeconds = 4,
		},
		RefreshSeconds = 60,
		-- dropoff reach; pickups are handed over by a contact (see Contact)
		InteractDistance = 20,
		-- rough lawful driving speeds (studs/s) by road kind, used to estimate each route's drive time
		RouteSpeeds = { highway = 78, wide = 60, street = 55, dirt = 45 },
		-- no contracts between points closer than this (estimated drive seconds, and studs as the
		-- crow flies): a pickup round the corner from its dropoff isn't a smuggling run
		MinRouteSeconds = 45,
		MinRouteDistance = 1600,
		-- and by boat and by air, where there's nothing but the crow's flight
		MinOpenDistance = { boat = 2000, plane = 2500 } :: { [string]: number },
		-- long hauls pay for the time they take: PerSecond more for every estimated second past
		-- FromSeconds, up to Max times the tier's pay
		DistancePay = { FromSeconds = 60, PerSecond = 0.007, Max = 1.6 },
		-- Contracts are sorted into tiers by estimated drive time (the first tier whose
		-- MaxSeconds fits). Payout is rolled in the tier's range and paid on delivery as before;
		-- Risk scales how much police notice the cargo; Weight is how often the board offers it.
		-- The board keeps at least one of each tier when it can. The syndicate behind a job scales
		-- its payout and risk (server: Jobs/Syndicates), and only hands it to players with at least
		-- MinReputation with them.
		-- (Loop rework: cut about 14%, since cargo rules, bonuses and the hot streak pay on top. A
		-- careless player earns what they did before and a good one more: tools/balance_v04.py.)
		Tiers = {
			{
				Name = "Routine",
				MinReputation = 0,
				MaxSeconds = 75,
				Payout = { 700, 1300 },
				Risk = 0.8,
				Weight = 3,
				-- how many units the cargo is (v0.4: the player can skim some at the dropoff)
				Units = { 4, 6 },
				Cargo = { "Cigarettes", "Bootleg DVDs", "Knockoff sneakers", "Untaxed perfume", "Prize goat" },
			},
			{
				Name = "Standard",
				MinReputation = 8,
				MaxSeconds = 105,
				Payout = { 1300, 2300 },
				Risk = 1,
				Weight = 4,
				Units = { 6, 9 },
				Cargo = { "Stolen electronics", "Counterfeit watches", "Car parts", "Unlicensed fireworks", "Block of ice" },
			},
			{
				Name = "High-value",
				MinReputation = 25,
				MaxSeconds = math.huge,
				Payout = { 3600, 5850 },
				Risk = 1.5,
				Weight = 2,
				Units = { 8, 12 },
				Cargo = { "Forged paintings", "Uncut gems", "Rare whiskey", "Prototype chips", "Ticking crate", "Grand piano" },
			},
		},
		-- v0.7 Districts whose work is always in one tier however short the drive, and pays
		-- PayScale times the tier's payout (a pickup or dropoff part's District attribute).
		Premium = {
			["Joule Junction"] = { Tier = "High-value", PayScale = 1.3 },
		} :: { [string]: { Tier: string, PayScale: number } },
		-- carrying the crate between the car and the contact or dropoff (server: Jobs/CargoMoves,
		-- client: ActionController). Seconds, except CarReach (studs: how close the car must be to
		-- walk to it) and CrateSize.
		CargoMoves = {
			LiftSeconds = 0.8,
			PlaceSeconds = 0.8,
			TossSeconds = 0.9,
			-- with an NPC: the contact lifting the crate and handing it over, the contact lifting it
			-- before swinging it into a waiting car, the player handing it to the collector, and
			-- the collector setting it down
			HandSeconds = 1.5,
			NpcLiftSeconds = 0.8,
			HandOverSeconds = 0.7,
			NpcPutDownSeconds = 1.1,
			MaxWalkSeconds = 2.4,
			RestSeconds = 1.6,
			CarReach = 36,
			CrateSize = Vector3.new(2.7, 1.8, 2.2),
		},
		-- the pickup contact (server: Jobs/Handoff, lines in Jobs/ContactLines)
		Contact = {
			InteractDistance = 12,
			-- minimum seconds between answers, against double clicks and remote spam
			AnswerCooldown = 0.5,
			-- how long the contact hangs around after the handoff
			LingerSeconds = 8,
		},
	},

	-- Speeds are studs/second. Displayed as mph in the HUD with MphPerStud.
	Vehicles = {
		MphPerStud = 0.63,
		SpawnCooldown = 5,
		-- v0.6 a player has two vehicles out at most: a car (Sedan or Van) and a craft (Boat or
		-- Plane). Taking a car out replaces their car, a craft their craft. A craft nobody's
		-- sitting in for IdleSeconds is put away; its owner is warned WarnSeconds before.
		Craft = {
			IdleSeconds = 15 * 60,
			WarnSeconds = 2 * 60,
		},
		-- Terrain water (MapBuilder's WATER_TOP is the same height). A car whose chassis floor goes
		-- below the surface floods: the engine dies, everyone is put out on the surface after
		-- ExitSeconds, and it sinks at SinkSpeed studs/s until it's removed after SinkSeconds.
		Water = {
			SurfaceY = -8,
			ExitSeconds = 1.2,
			SinkSpeed = 5,
			SinkSeconds = 7,
		},
		-- Fuel (server: VehicleService, pumps tagged Tags.FuelPump). A player car's Fuel attribute
		-- (0-100%) drains with distance: a full tank lasts TankStuds of driving (by car type). An
		-- empty car won't drive. What's left is saved per car type, so a fresh car from the motel
		-- comes with the fuel the last one had (at least MinStart). Refueling at a pump fills the
		-- tank for PricePerPercent a percent, paid in dirty cash first, then clean; the car has to
		-- be within PumpReach studs of the pump. The phone warns once the tank drops to LowAt.
		Fuel = {
			TankStuds = { Motorcycle = 42000, Sedan = 40500, Van = 33750, Boat = 45000, Plane = 225000, Kestrel = 36000, Seraph = 38000, Voltaic = 34000 },
			MinStart = 20,
			PricePerPercent = 1,
			-- what these pay a percent instead (Shared/FuelZones: priceOf)
			Prices = { Plane = 100, Boat = 5, Kestrel = 10, Seraph = 10, Voltaic = 10 },
			PumpReach = 26,
			-- at the wheel, anywhere in a fuel zone (Shared/FuelZones): an empty tank takes
			-- FillSeconds, going no faster than FillSpeed
			FillSeconds = 3,
			FillSpeed = 8,
			LowAt = 15,
		},
		-- on grass, sand or in water: top speed and acceleration are multiplied by these (scaled by
		-- how many wheels are off the road), and a faster car slows at up to Drag studs/s²
		Offroad = {
			SpeedFactor = 0.35,
			AccelFactor = 0.6,
			Drag = 45,
		},
		Types = {
			Sedan = {
				Size = Vector3.new(7.4, 2.4, 15),
				CabinHeight = 3,
				RideHeight = 1.6,
				SpringTravel = 1.2,
				WheelRadius = 1.5,
				MaxSpeed = 110,
				ReverseSpeed = 35,
				Acceleration = 48,
				Brake = 110,
				TurnRate = 2.1,
				Grip = 10,
			},
			Van = {
				Size = Vector3.new(8.4, 3, 17),
				CabinHeight = 4.4,
				RideHeight = 1.8,
				SpringTravel = 1.3,
				WheelRadius = 1.7,
				MaxSpeed = 92,
				ReverseSpeed = 30,
				Acceleration = 36,
				Brake = 90,
				TurnRate = 1.7,
				Grip = 9,
			},
			-- Two wheels: quick, thin enough for an alley, room for one behind and a small load
			-- (MaxUnits), and a hard knock throws you off (BikeService). WheelInset is how far its
			-- wheels are in from the ends of its body.
			Motorcycle = {
				Class = "bike",
				Size = Vector3.new(2.4, 1.8, 7.6),
				CabinHeight = 0,
				RideHeight = 1.3,
				SpringTravel = 0.8,
				WheelRadius = 1.3,
				WheelInset = 1.05,
				MaxLean = 32,
				MaxUnits = 6,
				-- a change in speed (studs/s) that throws the rider
				ThrowSpeed = 38,
				MaxSpeed = 122,
				ReverseSpeed = 12,
				Acceleration = 62,
				Brake = 105,
				TurnRate = 2.5,
				Grip = 11,
			},
			-- v0.4 Captain's boat (shared/BoatPhysics): floats on the water (Config.Vehicles.Water
			-- SurfaceY) at Draft, and runs aground off it. v0.6: bought at a marina office by a
			-- Captain or better (Rank; Dealership.Craft has the price). The wheel fields are unused.
			Boat = {
				Kind = "boat",
				Rank = "captain",
				Size = Vector3.new(8, 2.2, 20),
				CabinHeight = 2.4,
				RideHeight = 0,
				SpringTravel = 1,
				WheelRadius = 1,
				Draft = 0.9,
				MaxSpeed = 95,
				ReverseSpeed = 25,
				Acceleration = 34,
				Brake = 50,
				TurnRate = 1.5,
				Grip = 4,
			},
			-- v0.4 Kingpin's plane (shared/PlanePhysics), flown by the player: W/S set the
			-- throttle, A/D bank, Space/E climbs and Shift/Q dives, G drops the cargo. It lifts
			-- off the ground past TakeoffSpeed, and below StallSpeed in the air it sinks. v0.6:
			-- bought at the airstrip's hangar office by a Kingpin (Rank; Dealership.Craft).
			Plane = {
				Kind = "plane",
				Rank = "kingpin",
				Size = Vector3.new(6, 4.5, 30),
				CabinHeight = 0,
				RideHeight = 2.6,
				SpringTravel = 1,
				WheelRadius = 1,
				MaxSpeed = 170,
				ReverseSpeed = 12,
				Acceleration = 26,
				Brake = 45,
				TurnRate = 0.75,
				TaxiTurnRate = 1.1,
				Grip = 6,
				TakeoffSpeed = 85,
				StallSpeed = 60,
				ClimbRate = 45,
				SinkRate = 40,
				MaxAltitude = 700,
				-- a sudden loss of this much forward speed (studs/s, in half a second) is a crash
				CrashSpeedLoss = 55,
				-- v0.6 landing help (shared/PlanePhysics): within FlareHeight studs of the ground
				-- the wings and nose level out and the plane sinks no faster than TouchdownSink,
				-- however it comes in, so touching down anywhere flat is safe
				FlareHeight = 32,
				TouchdownSink = 7,
			},
			-- v0.10 supercars, sold at Joule Exotics (Dealership.Cars Shop). Lower and wider than a
			-- sedan; Cabin and Seat fields move CarFactory's cabin and seats to fit the body
			-- (CabinLength and CabinOffset are fractions of the length, SeatDrop studs lower).
			-- Faster than a patrol car (Police MaxSpeed), which is what the price buys.
			Kestrel = {
				Class = "supercar",
				Size = Vector3.new(7.8, 2, 15.4),
				CabinHeight = 1.9,
				CabinLength = 0.36,
				CabinOffset = -0.02,
				SeatDrop = 0.8,
				RideHeight = 1.2,
				SpringTravel = 0.9,
				WheelRadius = 1.45,
				MaxSpeed = 117,
				ReverseSpeed = 38,
				Acceleration = 54,
				Brake = 120,
				TurnRate = 2.2,
				Grip = 11,
			},
			Seraph = {
				Class = "supercar",
				Size = Vector3.new(7.8, 2.1, 16.4),
				CabinHeight = 2,
				CabinLength = 0.34,
				CabinOffset = 0.1,
				SeatDrop = 0.8,
				RideHeight = 1.25,
				SpringTravel = 1,
				WheelRadius = 1.5,
				MaxSpeed = 132,
				ReverseSpeed = 38,
				Acceleration = 64,
				Brake = 135,
				TurnRate = 2.2,
				Grip = 12.5,
			},
			Voltaic = {
				Class = "supercar",
				Size = Vector3.new(8, 1.9, 16),
				CabinHeight = 1.85,
				CabinLength = 0.34,
				CabinOffset = -0.03,
				SeatDrop = 0.75,
				RideHeight = 1.15,
				SpringTravel = 0.8,
				WheelRadius = 1.45,
				MaxSpeed = 140,
				ReverseSpeed = 40,
				Acceleration = 72,
				Brake = 145,
				TurnRate = 2.4,
				Grip = 13.5,
			},
			Police = {
				Size = Vector3.new(7.4, 2.4, 15.5),
				CabinHeight = 3,
				RideHeight = 1.6,
				SpringTravel = 1.2,
				WheelRadius = 1.5,
				MaxSpeed = 104,
				ReverseSpeed = 35,
				Acceleration = 50,
				Brake = 120,
				TurnRate = 2.2,
				Grip = 11,
			},
		},
	},

	Police = {
		-- the most police cars at once, patrols plus backup called in for pursuits
		MaxCops = 15,
		-- patrol cars per district (RoadGraph node District); they mostly stay on their beat, so
		-- downtown is the most watched and the outskirts the least
		Beats = { Downtown = 5, Industrial = 1, Highway = 1, Outskirts = 1, Pinehaven = 2, ["Joule Junction"] = 2 } :: { [string]: number },
		BeatStayChance = 0.9,
		PursuersPerPlayer = 2,
		-- The helicopter (server: HelicopterService): comes for someone wanted who's been over Heat for
		-- After seconds. It loses them LoseSeconds after it last saw them, and looks around for
		-- SearchSeconds more.
		Helicopter = {
			Enabled = true,
			Heat = 85,
			After = 5,
			Height = 72,
			Speed = 165,
			Sight = 320,
			LoseSeconds = 7,
			SearchSeconds = 16,
			RestSeconds = 75,
			Most = 2,
			From = 800,
			-- how many hits bring it down (a patrol car takes CarHealth), the heat for that, and how
			-- long before another comes
			Health = 60,
			DownHeat = 25,
			DownRestSeconds = 240,
		},
		PatrolSpeed = 42,
		SightRange = 240,
		-- while a pursuing cop can see you heat keeps climbing; out of sight it drains faster
		SeenHeatPerSecond = 3,
		UnseenExtraDecayPerSecond = 2,
		BustDistance = 18,
		BustMaxSpeed = 14,
		BustSeconds = 2.5,
		BustFinePercent = 0.25,
		-- cops only shoot at wanted players who are on foot
		ShootRange = 90,
		ShootInterval = 0.8,
		ShootDamage = 9,
		ShootAccuracy = 0.55,
		CarHealth = 12,
		DisabledSeconds = 20,
		-- a car that keeps getting stuck, or ends up in the water, is replaced somewhere out of sight
		StuckReversesBeforeRespawn = 4,
		StuckWindowSeconds = 20,
		-- cars called to one spot (PoliceService.swarm): they come from up to From studs off, at
		-- Speed, circle once they're within Reach, and turn back past Leash
		Swarm = { From = { 700, 1500 }, Speed = 85, Reach = 70, Leash = 220 },

		-- How patrols notice players. Each patrol car runs its own encounter:
		--   Patrolling -> Observing (it can see something suspicious; suspicion builds)
		--   -> Investigating (it tails the player) -> Pursuing (sirens; the player is wanted)
		--   -> Returning (back to its beat). Suspicion decays whenever nothing suspicious is
		--   visible, so players can talk their way out of it by driving clean.
		Detection = {
			IntervalSeconds = 0.3,
			-- a patrol can notice speeding this far away, if it has line of sight
			Range = 220,
			RequireLineOfSight = true,
			-- cargo is only noticeable up close (a glimpse of the crate); scaled by contract risk
			CargoRange = 70,
			-- suspicion per second while a speeding player is visible: SpeedingPerSecond at
			-- Heat.SpeedingFullOver over the limit, down to 25% just over it, up to 150% far over
			SpeedingPerSecond = 14,
			-- suspicion per second while cargo is visible, times the contract's risk. Cargo alone
			-- can't get past CargoSuspicionCap: a pursuit needs the player to do something
			CargoPerSecond = 6,
			CargoSuspicionCap = 60,
			-- at max heat suspicion builds (1 + HeatMultiplier) times as fast
			HeatMultiplier = 1,
			DecayPerSecond = 6,
			-- every point of suspicion a patrol builds also adds this much heat
			HeatPerSuspicion = 0.25,
			InvestigateThreshold = 35,
			PursuitThreshold = 100,
			-- an investigation ends when suspicion falls to this, the patrol loses sight of the
			-- player for LoseSightSeconds, or it has gone on for InvestigateMaxSeconds
			ClearThreshold = 5,
			LoseSightSeconds = 6,
			InvestigateMaxSeconds = 35,
			-- after an encounter, that patrol ignores that player for this long
			CooldownSeconds = 20,
			-- while investigating, the patrol tails at about this distance
			TailDistance = 45,
			-- ramming a patrol car: suspicion RamSuspicion at an impact of RamFullImpact (studs/s of
			-- knock), scaled 0.5x-2.5x by how hard. A hard ram or two calls a pursuit.
			RamSuspicion = 40,
			RamFullImpact = 30,
			-- standing (or parking) in a patrol car's way: after BlockPatienceSeconds it starts
			-- getting suspicious at BlockSuspicionPerSecond
			BlockPatienceSeconds = 3,
			BlockSuspicionPerSecond = 20,
			-- optional radio chirp when an investigation starts ("rbxassetid://..."); empty = silent
			RadioSoundId = "",
		},
	},

	-- How AI cars (police and traffic) drive: they brake for anything in their lane ahead, stop
	-- StopGap studs short of it, and go around it if it hasn't moved after PassAfterSeconds.
	Driving = {
		LookAhead = 18,
		LookAheadPerSpeed = 1.1,
		-- wide enough to catch a car drifting over the center line, not one in the other lane
		LaneHalfWidth = 7.5,
		StopGap = 6,
		-- how hard they brake toward the obstacle (allowed speed per stud of gap)
		BrakeEagerness = 1.2,
		PassAfterSeconds = 6,
		PassSeconds = 3.5,
		PassSpeed = 18,
		-- the other lane must be clear this far ahead to pull out and pass
		PassLookAhead = 70,
		-- stop this far short of where a crossing car's path meets ours
		CrossingGap = 14,
		-- a sudden change of velocity this big, with a player's car this close and closing at
		-- least this fast, counts as being rammed by that player
		ImpactDeltaV = 16,
		ImpactRange = 18,
		ImpactClosingSpeed = 8,
	},

	-- v0.7 Robbing the places in Joule Junction (server: RobberyService). Each Kind is what a
	-- tagged part is: how long the prompt is held, the heat it brings, how long it then stays
	-- empty (for everyone), and what's in it: Cash (a range, dirty) or Goods (hot, one of these
	-- Market/Goods ids, Count of them).
	Robbery = {
		Reach = 9,
		AlarmSeconds = 45,
		-- an arrest this soon after takes back what's left of the haul
		SeizeSeconds = 300,
		Kinds = {
			display = { Action = "Smash and grab", Object = "Display case", Hold = 2.5, Heat = 18, Restock = 300, Goods = { "watch_tray", "watch_tray", "jewel_box" }, Count = { 1, 1 } },
			painting = { Action = "Cut from the frame", Object = "Painting", Hold = 6, Heat = 22, Restock = 600, Goods = { "old_master" }, Count = { 1, 1 } },
			jewelbox = { Action = "Empty", Object = "Jewelry box", Hold = 3, Heat = 10, Restock = 480, Goods = { "watch_tray", "jewel_box" }, Count = { 1, 1 } },
			cash = { Action = "Empty", Object = "Cashier's drawer", Hold = 5, Heat = 25, Restock = 480, Cash = { 4000, 7000 } },
			deposit = { Action = "Drill open", Object = "Deposit boxes", Hold = 7, Heat = 18, Restock = 480, Cash = { 2500, 5000 } },
			safe = { Action = "Crack", Object = "Safe", Hold = 12, Heat = 25, Restock = 600, Cash = { 4000, 7500 } },
			vault = { Action = "Load up", Object = "Vault cash", Hold = 20, Heat = 50, Restock = 1200, Cash = { 20000, 32500 } },
		},
		-- v0.10 quiet or loud. Every venue has a security box by its alarm: holding its prompt for
		-- CutHold cuts the alarm and the cameras for Seconds (not while the alarm's already going).
		-- Robbed quiet, a spot takes HoldFactor times as long, pays CashFactor times the cash and
		-- brings HeatFactor times the heat, and nothing's on camera. The staff (Staff pads within
		-- StaffReach) react the first time a venue's robbed in a while (ReactionSeconds), by these
		-- odds: calm (nothing), panic (a panic button: the alarm goes, cut or not) or flee (out
		-- the back to call it in: FleeHeat more).
		Quiet = {
			CutHold = 8,
			Seconds = 120,
			HoldFactor = 1.5,
			CashFactor = 1.3,
			HeatFactor = 0.35,
			StaffReach = 70,
			ReactionSeconds = 300,
			Reactions = { calm = 0.5, panic = 0.3, flee = 0.2 },
			FleeHeat = 12,
		},
	},

	-- Civilian cars that cruise the roads around players.
	Traffic = {
		Count = 14,
		-- new cars appear on a road this far from some player (out of sight), and are removed
		-- once every player is further than DespawnDistance
		SpawnRange = NumberRange.new(250, 900),
		DespawnDistance = 1400,
		-- cruising speed by road kind, studs/s (under the 80 limit)
		Speeds = { street = 40, wide = 44, highway = 68, dirt = 28 },
		VanChance = 0.3,
		-- road graph nodes (name patterns) nobody drives past by chance: Slackwater and the two roads
		-- out to it, which the town's own people have all but left. The police only go in after someone
		Quiet = { "^SL%d", "^SA[2-4]$", "^SB%d$", "^SC%d$" },
		-- after being rammed, a car stops for this long before carrying on
		RamStopSeconds = 2,
	},

	-- On-foot speeds in studs/second; hold Shift (or click the left stick) to sprint
	Movement = {
		WalkSpeed = 16,
		SprintSpeed = 26,
	},

	-- Players against players (server: PvpService, rules in Combat/PvpRules). A player can only be
	-- hurt while they're fair game: carrying high-risk cargo, wanted, or for AggressorSeconds after
	-- attacking someone. Rank opens gear and stakes; it never adds damage or health.
	Pvp = {
		Enabled = true,
		-- below this rank nobody can attack or be attacked
		MinRank = "runner",
		AggressorSeconds = 60,
		-- after waking up from a knockout nobody can touch them for this long
		ProtectSeconds = 10,
		-- a knockout takes CashShare of the dirty cash they carry (never the bank, cars or gear), and
		-- pays BountyShare of their Bounty on top (what they're worth, on the leaderboard: it doesn't
		-- come out of their pocket), up to KnockoutMax for the rank of whoever did it. A price on
		-- their head is extra, but it all stops at TotalMax. The same player pays PaysPerDay times a
		-- day (it starts over at midnight UTC), and somebody RankGap ranks below pays nothing: each
		-- hit on them brings BullyHeat
		CashShare = 0.2,
		BountyShare = 0.05,
		KnockoutMax = { courier = 10_000, runner = 25_000, hauler = 45_000, captain = 70_000, kingpin = 100_000 },
		TotalMax = 100_000,
		PaysPerDay = 3,
		RankGap = 2,
		BullyHeat = 8,
		-- High-risk jobs: marked on the board, and the only ones other players can rob. They pay
		-- PayScale times as much and the police look harder (RiskScale)
		HighRisk = { Chance = 0.22, PayScale = 1.4, RiskScale = 1.25, Kinds = { "car", "van" } },
		-- whoever takes the load can deliver it for StolenShare of what it was worth. Its runner has
		-- TakeBackSeconds to get it off them before the job's lost
		StolenShare = 0.5,
		TakeBackSeconds = 150,
		-- a fair-game player's car takes CarHealth hits before it stalls for StallSeconds (it's
		-- mended after MendSeconds with none). Stopped or under SlowSpeed, shots get through to
		-- whoever's in it, at ThroughShare of the damage
		CarHealth = 10,
		StallSeconds = 9,
		MendSeconds = 20,
		SlowSpeed = 12,
		ThroughShare = 0.6,
		-- what a driver can let go from the wheel. They only catch the police after them, and players
		-- they could shoot at
		Gadgets = {
			Cooldown = 4,
			-- a strip across the lane behind, there for Seconds or until it's caught Catches cars.
			-- Flat tires hold a car to SpeedFactor of its top speed, and GripFactor of its grip,
			-- for FlatSeconds. Off-road tires roll straight over it
			Spikes = { Width = 15, Seconds = 30, Catches = 2, FlatSeconds = 9, SpeedFactor = 0.45, GripFactor = 0.5 },
			-- charges for ChargeSeconds with a ring everyone can see: whoever's still within Radius
			-- when it goes off stalls for StallSeconds
			Emp = { ChargeSeconds = 1.8, Radius = 55, StallSeconds = 5, Police = 3 },
		},
		-- A price on somebody's head: put there when they rob a load, or knock out Knockouts players
		-- in fair fights within KnockoutSeconds. It starts at First and goes up by More each time, to
		-- Max at most. Whoever knocks them out gets it. Lasting Seconds, out where they can be got
		-- at, pays them SurviveShare of it; it's dropped after LapseSeconds whatever happens. Hunters
		-- are shown a circle of AreaRadius they're somewhere in, a new one every AreaSeconds
		Price = {
			First = 10_000,
			More = 5000,
			Max = 40_000,
			Knockouts = 3,
			KnockoutSeconds = 600,
			Seconds = 300,
			LapseSeconds = 720,
			SurviveShare = 0.5,
			AreaRadius = 260,
			AreaSeconds = 20,
			AtOnce = 3,
		},
		-- Turf: members' deliveries earn their syndicate Points in the districts at both ends (more
		-- for bigger jobs). Need of them takes a district nobody has. One that's held goes to a
		-- fight at Spot, if any of its holders are around: GatherSeconds to get there, then the side
		-- with more people in the ring scores a point a second, up to Score. Members get PayShare on
		-- top of jobs that start or end on their turf. It's kept for as long as the server runs
		Turf = {
			Points = { backpack = 6, car = 10, van = 14, boat = 14, plane = 18 },
			Need = 40,
			PayShare = 0.2,
			GatherSeconds = 60,
			FightSeconds = 150,
			Score = 40,
			Radius = 42,
			-- `Districts` are RoadGraph node Districts; Spot is a pickup or dropoff point. `Map` is
			-- off for the one that's all around the others
			Districts = {
				{ Id = "Downtown", Name = "Downtown", Districts = { "Downtown" }, Spot = "River Bend", Map = true },
				{ Id = "Docks", Name = "The Docks", Districts = { "Industrial" }, Spot = "Container Yard", Map = true },
				{ Id = "Pinehaven", Name = "Pinehaven", Districts = { "Pinehaven" }, Spot = "Pinehaven Gas", Map = true },
				{ Id = "Joule", Name = "Joule Junction", Districts = { "Joule Junction" }, Spot = "Southwest Dunes", Map = true },
				-- (up the quay: Main Street is neutral, and Slackwater Quay's own point is by a car kiosk,
				-- where nobody can fight)
				{ Id = "Slackwater", Name = "Slackwater", Districts = { "Slackwater" }, Spot = "Slackwater Fish Shed", Map = true },
				{ Id = "Country", Name = "The Countryside", Districts = { "Outskirts", "Highway" }, Spot = "Farm Stand", Map = false },
			},
		},
		-- A convoy: one van load for a player syndicate, worth PayScale times an ordinary one, that
		-- everybody else hears about once it's loaded. Members within EscortReach when it arrives
		-- get EscortShare of the pay each, on top (Escorts of them at most)
		Convoy = {
			Members = 2,
			PayScale = 6.6,
			EscortShare = 0.35,
			Escorts = 4,
			EscortReach = 160,
			CooldownSeconds = 20 * 60,
			-- how often everyone after it is told where it is
			TellSeconds = 6,
		},
		-- The arena: the same gear for everyone, nothing won or lost but the match
		Arena = {
			Modes = { { Id = "duel", Name = "1 on 1", Side = 1 }, { Id = "teams", Name = "2 on 2", Side = 2 } },
			-- everyone fights with these, whatever they own (and the pistol)
			Loadout = { shotgun = 1, rifle = 1, baton = 1 },
			Rooms = 3,
			Height = 2600,
			CountSeconds = 4,
			RoundSeconds = 75,
			WinRounds = 3,
			BreakSeconds = 3,
		},
		-- no fighting within this many studs of a part with one of these tags
		Safe = {
			BankPoint = 45,
			CrashPad = 45,
			HideoutDoor = 35,
			DealerCounter = 60,
			GunCounter = 60,
			BodyCounter = 50,
			CraftDealer = 45,
			ChopShop = 35,
			VendorSpot = 28,
			CarKiosk = 30,
			PoliceRelease = 50,
			BailDesk = 70,
			JailCell = 130,
		},
		-- and of where everyone wakes up
		SafeSpawn = 85,
	},

	-- (what each can do is in Shared/Weapons)
	Weapons = {
		-- Aiming down a gun (client: ScopeController), any of them: the view closes in to Fov, and shots
		-- go off by only Spread of what they would. Nobody runs while they do it
		Aim = { Fov = 46, Spread = 0.6 },
		-- a hit to the head does this many times the damage. The same gun's own Head goes first
		-- (shotguns: less, with that many pellets)
		Headshot = 2,
		-- stops someone in their tracks, up close
		Baton = { Damage = 18, FireInterval = 0.75, Range = 9, StunSeconds = 1.4, CarHits = 0 },
		-- deadly close by, next to nothing at a distance: 7 pellets, full damage within Near
		Shotgun = {
			Head = 1.4,
			Damage = 8,
			Pellets = 7,
			Spread = 4.5,
			Near = 18,
			Range = 90,
			FireInterval = 0.95,
			MagazineSize = 5,
			ReloadSeconds = 2.4,
			CarHits = 3,
			HeatPerShot = 7,
		},
		-- three rounds a click: Burst of them, Gap apart, going off by up to Spread degrees
		Rifle = {
			Damage = 11,
			Burst = 3,
			Gap = 0.075,
			Spread = 1.3,
			FireInterval = 0.62,
			Range = 280,
			MagazineSize = 24,
			ReloadSeconds = 2.2,
			CarHits = 0.6,
			HeatPerShot = 7,
		},
		-- a long way off, slowly. Only straight once it's been up to the eye for SteadySeconds, which
		-- everyone can see the glint of; otherwise it goes off by up to HipSpread degrees. Nobody runs
		-- with one (Heavy)
		Marksman = {
			Damage = 60,
			FireInterval = 1.7,
			Range = 650,
			MagazineSize = 4,
			ReloadSeconds = 3,
			CarHits = 3,
			HeatPerShot = 10,
			SteadySeconds = 0.5,
			HipSpread = 6,
			Heavy = true,
			ScopeFov = 24,
			-- how fast the mouse turns the view through it (1: as fast as it looks without a scope)
			ScopeTurn = 0.6,
		},
		-- slow and heavy: hits twice as hard as the pistol, half as often
		Revolver = { Damage = 30, FireInterval = 0.62, Range = 320, MagazineSize = 6, ReloadSeconds = 2.3, CarHits = 1.5, HeatPerShot = 6 },
		-- both barrels one after the other, then it has to be broken open: right up close or not at all
		DoubleBarrel = {
			Head = 1.4,
			Damage = 5,
			Pellets = 9,
			Spread = 6.5,
			Near = 12,
			Range = 65,
			FireInterval = 0.4,
			MagazineSize = 2,
			ReloadSeconds = 2.3,
			CarHits = 2.5,
			HeatPerShot = 8,
		},
		-- fires for as long as it's held (Auto), every round off by up to Spread degrees. The only one
		-- besides the pistol that can be used from a passenger seat (Seat)
		Smg = {
			Damage = 9,
			Auto = true,
			Spread = 2.6,
			Near = 45,
			Range = 190,
			FireInterval = 0.13,
			MagazineSize = 24,
			ReloadSeconds = 2,
			CarHits = 0.4,
			HeatPerShot = 1.6,
			Seat = true,
		},
		-- between the revolver and the marksman rifle: worked by hand, no scope
		Lever = { Damage = 34, FireInterval = 0.85, Range = 430, MagazineSize = 7, ReloadSeconds = 2.8, CarHits = 2, HeatPerShot = 8 },
		-- a cloud Radius studs wide for Seconds: hard to see into, and patrols mostly miss anyone in it
		Smoke = { FireInterval = 1, Range = 110, Seconds = 11, Radius = 15, NpcAccuracy = 0.15 },
		Pistol = {
			Damage = 15,
			FireInterval = 0.3,
			MagazineSize = 8,
			ReloadSeconds = 1.6,
			Range = 300,
			-- firing is loud: always a little heat, a lot if a cop is close
			HeatPerShot = 4,
			HeatPerShotNearPolice = 20,
			NearPoliceRadius = 150,
			HeatForHittingCop = 40,
			-- from a partner's passenger seat (shared: SeatShooting). Shots go off by up to Spread
			-- degrees, plus MovingSpread at FullSpeed studs/s; firing with no police about brings
			-- less heat than on foot. They lean LeanOut past the door and LeanUp over the seat, and
			-- shoot from Shoulder above that.
			Seat = {
				Spread = 1,
				MovingSpread = 2.5,
				FullSpeed = 90,
				HeatPerShot = 1.5,
				LeanOut = 0.6,
				LeanUp = 1.4,
				Shoulder = 2.2,
			},
		},
	},

	-- The gun shop (server: GunShopService; client: DealerController's "guns"). Dirty cash, by rank
	-- (each gun's price and rank are in Market.Items). A finish is bought once, goes on any gun, and
	-- is only looks.
	GunShop = {
		Name = "Dead Reckoning Arms",
		Reach = 16,
		Cooldown = 0.5,
		FinishPrices = { night = 5000, bone = 8000, tide = 12000, oxblood = 16000, gold = 50000 },
		-- a target takes this much before it goes down, and is back up after DownSeconds
		TargetHealth = 100,
		DownSeconds = 2.2,
		-- how many guns each rank carries at once; the rest are put away (Shared/GunCarry). They can't be
		-- swapped for FightSeconds after the player shot at somebody or was hurt
		Carry = { courier = 1, runner = 1, hauler = 2, captain = 2, kingpin = 3 },
		FightSeconds = 10,
	},

	-- The rivals' yards in Slackwater (server: RivalYardService). Guards tell whoever walks in to leave,
	-- and shoot at them after WarnSeconds or once one of them's hurt, until they've been gone for
	-- CalmSeconds. One who's knocked out is back after ReturnSeconds, when it's quiet. With all of them
	-- down a Rank or better can empty the stash (Pay, dirty); people working with them within MateReach
	-- get MateShare of that on top, and their syndicate gets TurfPoints in Slackwater. It fills up again
	-- after RestockSeconds
	RivalYards = {
		WarnSeconds = 8,
		CalmSeconds = 20,
		ReturnSeconds = 240,
		RestockSeconds = 25 * 60,
		Rank = "hauler",
		Hold = 4,
		Reach = 11,
		MateShare = 0.4,
		MateReach = 120,
		TurfPoints = 14,
		-- with the ones who have a name to lose (Syndicate): reputation gone each time
		RepLoss = 8,
		-- the guards are there while somebody's this close
		WakeDistance = 300,
		SleepDistance = 380,
		-- how far they shoot, and wander from their posts
		Range = 105,
		Stray = 8,
		-- Low and High are the corners of the ground inside the walls. Look is an Avatars kind
		Yards = {
			{
				Id = "Rooks", Name = "The Rooks", Member = "Rook", Look = "marlow", Color = Color3.fromRGB(126, 92, 176),
				Health = 90, Accuracy = 0.26, Damage = 11, Pay = { 14000, 19000 }, Stash = "the Rooks' strongbox",
				Warning = "\"You're not a piece on this board. Walk away while you can.\"",
				Fight = "The Rooks have had enough of you. Fight, or get out of their yard.",
				Low = Vector3.new(3254, -4, 999), High = Vector3.new(3396, 50, 1126),
				Posts = { Vector3.new(3376, 4, 1108), Vector3.new(3345, 4, 1016), Vector3.new(3304, 4, 1108), Vector3.new(3334, 4, 1104) },
			},
			{
				-- (they shoot straight, and it doesn't hurt as much)
				Id = "Copperheads", Name = "The Copperheads", Member = "Copperhead", Look = "collector", Color = Color3.fromRGB(208, 102, 58),
				Health = 80, Accuracy = 0.32, Damage = 9, Pay = { 13000, 18000 }, Stash = "the Copperheads' kettle",
				Warning = "\"Yard's closed. We only say it once.\"",
				Fight = "The Copperheads are coming for you. Fight, or get out of their yard.",
				Low = Vector3.new(3254, -4, 1349), High = Vector3.new(3396, 50, 1476),
				Posts = { Vector3.new(3376, 4, 1424), Vector3.new(3326, 4, 1360), Vector3.new(3304, 4, 1454), Vector3.new(3340, 4, 1436) },
			},
			{
				-- (fewer of them, and the back's open to the sea. They're also who pays for some of the jobs)
				Id = "Saltline", Name = "The Saltline Crew", Member = "Saltliner", Look = "saltline", Color = Color3.fromRGB(64, 170, 180), Syndicate = "saltline",
				Health = 75, Accuracy = 0.26, Damage = 10, Pay = { 10000, 14000 }, Stash = "the Saltline sea chest",
				Warning = "\"Friendly word: this is our dock. Back the way you came.\"",
				Fight = "The Saltline Crew are done being friendly. Fight, or get out of their yard.",
				Low = Vector3.new(3634, -4, 1340), High = Vector3.new(3738, 50, 1487),
				Posts = { Vector3.new(3648, 4, 1426), Vector3.new(3664, 4, 1384), Vector3.new(3690, 4, 1446) },
			},
		},
	},

	-- Business in Slackwater, in person (server: SlackwaterService)
	Slackwater = {
		-- (for the GPS: outside each door, and between the stalls)
		Places = { Pawn = Vector3.new(3402, 1.2, 1234), Bar = Vector3.new(3440, 1.2, 1262), Market = Vector3.new(3681, 1.2, 1078) },
		-- a high-risk load for PayScale times an ordinary one, every JobSeconds; and word of a
		-- convoy (Rooks.Convoy) for TipPrice in dirty cash, every TipSeconds
		Bar = { Rank = "runner", PayScale = 1.9, RiskScale = 1.6, JobSeconds = 12 * 60, TipPrice = 3000, TipSeconds = 15 * 60 },
		-- everything carried, for this many times what the phone's fence gives
		Pawn = { Scale = 1.15 },
		-- Off: of the phone's list price; one thing a night is DealOff instead. The rest is where
		-- things go on a stall (art/blender/slacknight.py)
		NightMarket = { EachStall = 2, Off = 0.1, DealOff = 0.3, Reach = 8, TellReach = 700, Gap = 4, TableHigh = 3.1, TableDeep = 3, SellerBack = 3.4 },
	},

	-- Slackwater's body shop (server: BodyShopService): looks sold nowhere else (Shared/Looks, the ones
	-- with shop = "body") and paint, for dirty cash, on cars, boats and planes alike
	BodyShop = {
		Name = "Midnight Body Shop",
		Reach = 16,
		Cooldown = 0.5,
		PaintPrice = 2000,
		-- a plate: how long it can be, on a car and on a boat or plane, and how long between changes
		PlateLength = 7,
		NameLength = 12,
		PlateSeconds = 60,
	},

	-- player saves (server: Services/PlayerDataService)
	Data = {
		StoreName = "PlayerData",
		-- Studio playtests keep saves in memory so testing never touches real players' saves;
		-- turn on (with Studio API access enabled) to test real saving
		StudioUsesRealSaves = false,
	},

	-- The weather (server: WeatherService; rules: Shared/Weather): clear for Clear seconds, then
	-- something for Lasts. Sight, Grip and Brake are shares of the usual.
	Weather = {
		Enabled = true,
		Clear = { 260, 460 },
		Lasts = { 130, 220 },
		BlendSeconds = 12,
		Weights = { rain = 4, fog = 2.5, dust = 3 },
		Kinds = {
			rain = { Sight = 0.8, Grip = 0.5, Brake = 0.72 },
			fog = { Sight = 0.5, Grip = 1, Brake = 1 },
			dust = { Sight = 0.3, Grip = 0.92, Brake = 1 },
		},
		-- (x, z)
		Desert = { Min = Vector2.new(-4100, 600), Max = Vector2.new(-1450, 2420) },
	},

	DayNight = {
		CycleMinutes = 16,
		StartClockTime = 14,
	},

	-- Payment terms and scams (server: Jobs/Payments). Scales multiply the job's base pay.
	Payments = {
		-- how often each kind of terms comes up
		TermWeights = { disclosed = 5, undisclosed = 3, upfront = 2, items = 2 },
		-- upfront pays less, but can't be scammed
		UpfrontScale = 0.75,
		-- goods worth this much more than the job's base pay before the fence's cut, so a clean
		-- load fenced comes to a bit more than cash would (for the extra trip and the hot risk)
		ItemsScale = 1.85,
		-- undisclosed pay: usually UndisclosedPay, BigPayChance of the time BigPay
		UndisclosedPay = { 0.7, 1.25 },
		BigPayChance = 0.12,
		BigPay = { 1.8, 2.6 },
		-- scam odds: (1 - honesty) x ScamScale at no reputation, falling to MinTrustFactor of that
		-- at TrustedReputation
		ScamScale = 0.9,
		TrustedReputation = 60,
		MinTrustFactor = 0.3,
		-- a scam on disclosed terms pays this share of the promise; on undisclosed, this share of base
		ShortPay = { 0.2, 0.5 },
		Pittance = { 0, 0.15 },
		-- warning signs: a scam shows one, or two this often; an honest job shows one this often
		SecondTellChance = 0.35,
		FalseTellChance = 0.15,
		-- a "generous" promise is this much over the job's worth
		GenerousScale = { 1.35, 1.7 },
		-- out-of-the-way dropoffs, for the "remote" warning sign
		RemoteDropoffs = { "Old Airstrip", "Farmstead Barn", "Back Alley" },
		-- how often an honest job comes with an ordinary note (so a note alone isn't a giveaway)
		HonestNoteChance = 0.4,
	},

	-- Police stings (server: Jobs/Stings, JobService): now and then a job on the board was written by
	-- the police. There's always a sign on the card, and the collector gives it away every time.
	Stings = {
		-- the sizes of job it can be (nothing a new Courier can take), and how often one of those
		-- that promises cash is one
		Kinds = { "car", "van" },
		Chance = 0.14,
		-- how often the contact at the pickup gives it away too
		SecondSignChance = 0.6,
		-- a "pay" sign promises this much more than the job's worth
		PayScale = { 1.8, 2.3 },
		-- walking away with the cargo loaded: the syndicate's thanks, as a share of what the job
		-- was worth, and some reputation
		ThanksShare = 0.35,
		ThanksRep = 2,
		-- handing it over: the heat goes to at least this, and this many cars come for this long
		Heat = 60,
		Cars = 2,
		CarSeconds = 60,
		-- a bent cop on the payroll (Config.Insider) warns you this often, this long into the job
		InsiderChance = 0.75,
		InsiderDelay = { 15, 30 },
	},

	-- Player syndicates (server: Jobs/Outfits for the rules, OutfitService). In code one is an
	-- "outfit", since "syndicate" already means the game's own.
	Outfits = {
		StoreName = "Outfits_v1",
		-- founding one costs this, clean
		Fee = 100000,
		-- to found one; anybody can join
		Rank = "hauler",
		NameLength = { 3, 24 },
		-- how often a player may send in a name (it goes through text filtering)
		NameSeconds = 60,
		MaxMembers = 20,
		-- a new member who came in on a plain invite is on probation for this many loads
		ProbationLoads = 5,
		-- custom roles: how many, what they can allow, and the daily withdrawals to choose from
		MaxRoles = 4,
		Perms = {
			{ Id = "post", Name = "Run jobs" },
			{ Id = "hire", Name = "Hire people" },
			{ Id = "invite", Name = "Invite" },
			{ Id = "vault", Name = "Use the vault" },
		},
		Limits = { 0, 5000, 10000, 25000 },
		-- how often members' places on each other's maps are brought up to date (MatesService)
		MapSeconds = 1,
		Colors = {
			Color3.fromRGB(214, 72, 72),
			Color3.fromRGB(236, 150, 52),
			Color3.fromRGB(72, 176, 110),
			Color3.fromRGB(66, 142, 224),
			Color3.fromRGB(150, 98, 220),
			Color3.fromRGB(222, 92, 160),
		},
		-- the treasury: cash. More than TwoKeyAt taken out by one person in a day needs a second
		-- leader. With no second leader, the rest of the syndicate gets SoloWait to see it coming
		TwoKeyAt = 25000,
		SoloWait = 24 * 3600,
		PendingLife = 3 * 24 * 3600,
		WithdrawCooldown = 300,
		Puts = { 1000, 10000, 50000 },
		Takes = { 1000, 5000, 25000 },
		-- a boss gone this long is replaced: heirs, then the longest-serving active underboss, then
		-- a vote
		InactiveDays = 14,
		LogSize = 40,

		-- the big jobs: loads for one of the city's organizations. Value is what each load brings
		-- in, times what the same run pays on the board; Members is how many the syndicate needs
		Orgs = { "The Consortium", "Harrow Holdings", "The Quiet Table", "Northgate Freight" },
		Ops = {
			{ Id = "small", Name = "Small shipment", Loads = 3, Members = 1, Value = 2.5 },
			{ Id = "medium", Name = "Big shipment", Loads = 6, Members = 3, Value = 3 },
			{ Id = "large", Name = "Major operation", Loads = 10, Members = 6, Value = 3.5 },
		},
		-- every load delivered and none lost: this much of the lot on top
		SweepBonus = 0.15,
		-- the share of a load's value that each member who's on for it is paid, whoever drives it. The
		-- treasury gets the rest, once, after running costs
		PayShares = { 0.4, 0.55, 0.7 },
		-- a load someone took and never finished goes back up after this
		LoadSeconds = 45 * 60,
		-- what a stiffed outside driver ends up costing, as a share of what they were promised
		StiffShare = 0.35,

		-- running costs: a share of what a load brings in, never of savings. They grow faster than
		-- the syndicate does: Base + PerMember x (members - 1)^Power + the tier's own
		Upkeep = { Base = 0.05, PerMember = 0.012, Power = 1.3, Max = 0.65 },

		-- people for hire: they run a load on their own in RunSeconds. Skill 1 to 5 shows; loyalty,
		-- greed and nerve don't, until a background check
		Hires = {
			Max = 4,
			Candidates = 3,
			-- a fresh set of faces this often
			Refresh = 3600,
			RunSeconds = 15 * 60,
			WageBase = 750,
			WagePerSkill = 500,
			CheckPrice = 1500,
			SuccessBase = 0.5,
			SuccessPerSkill = 0.09,
			SkimPerGreed = 0.07,
			SkimShare = 0.3,
			TalkBase = 0.75,
			LoyaltyPerJob = 0.25,
			Names = { "Sketch", "Dutch", "Pockets", "Whisper", "Tank", "Lefty", "Professor", "Ditto", "Mumbles", "Ace", "Biscuit", "Halfway", "Domino", "Moth", "Radio", "Two-Tone" },
		},

		-- how much the police know about the syndicate as a whole
		Notoriety = {
			FadePerHour = 2,
			Max = 160,
			MemberLoad = 1.5,
			OutsideLoad = 1,
			HiredLoad = 0.5,
			Stiffed = 1.5,
			Arrest = 5,
			Confession = 10,
			HireTalks = 6,
			-- Heat: added when a member picks up a load. Cars and Chance: police sent to that
			-- pickup. Raids: how often a finished load brings a raid on the headquarters. Reward:
			-- what the police pay an arrested member who talks
			Tiers = {
				{ Name = "Ghost", Min = 0, Upkeep = 0, Heat = 0, Cars = 0, Chance = 0, Raids = 0, Reward = 0, Text = "The police don't know you exist." },
				{ Name = "Rumored", Min = 12, Upkeep = 0.03, Heat = 8, Cars = 0, Chance = 0, Raids = 0, Reward = 0, Text = "There's talk. Members draw a little heat when they pick up a load." },
				{ Name = "Known", Min = 35, Upkeep = 0.08, Heat = 14, Cars = 1, Chance = 0.15, Raids = 0.05, Reward = 8000, Text = "They have a name. Your headquarters can be raided, and arrested members are paid to talk." },
				{ Name = "Wanted", Min = 70, Upkeep = 0.15, Heat = 20, Cars = 1, Chance = 0.35, Raids = 0.08, Reward = 16_000, Text = "A full investigation. Patrols turn up at pickups." },
				{ Name = "Untouchable", Min = 110, Upkeep = 0.28, Heat = 0, Cars = 2, Chance = 0.45, Raids = 0.1, Reward = 25_000, Text = "Too big for the local police. The federal task force is another matter." },
			},
		},
		-- links between members: made by riding a load together, by signing off each other's money.
		-- When someone talks, everyone they're linked to gets this much evidence per point of link
		Links = { Ride = 3, Money = 1, Max = 12, Evidence = 1.5 },
		-- looking into who's been talking
		Investigate = { Price = 10000, Chance = 0.6, Days = 7, Keep = 10 },

		-- a headquarters: one of the city's hideout doors, paid for out of the treasury. Members can
		-- spawn there, and its vault holds goods for the fence. Raids come with this much warning
		-- and take this share of the vault
		HQ = {
			cabin = { Price = 60000, Slots = 40 },
			warehouse = { Price = 180000, Slots = 200 },
			office = { Price = 300000, Slots = 80 },
			-- (on one of the lots south of Slackwater: Compounds)
			stronghold = { Name = "Stronghold", Price = 750000, Rank = "kingpin", Slots = 400 },
			SellShare = 0.5,
			RaidWarning = 15 * 60,
			RaidShare = 0.6,
			-- what the treasury can add to it (HqRooms builds each one inside)
			Upgrades = {
				{ Id = "lounge", Name = "Lounge", Price = 25000, Text = "Sofas, a rug and a radio. Somewhere to wait." },
				{ Id = "trophies", Name = "Trophy room", Price = 40000, Text = "A cup for everything you've done together." },
				{ Id = "lookout", Name = "Lookout", Price = 45000, Text = "Twice the warning before a raid, and they get half as much." },
				{ Id = "vault", Name = "Bigger vault", Price = 50000, Text = "Half as much room again." },
				{ Id = "garage", Name = "Garage", Price = 60000, Text = "Shows off members' cars, and takes one out for you." },
				{ Id = "workshop", Name = "Workshop", Price = 70000, Text = "Car parts cost every member less.", Discount = 0.2 },
			},
			VaultRoom = 1.5,
			-- cups, for what members have done since they started counting: bronze, silver and gold
			Trophies = {
				{ Id = "loads", Name = "Loads delivered", Goals = { 10, 50, 200 } },
				{ Id = "sweeps", Name = "Big jobs swept", Goals = { 1, 5, 20 } },
				{ Id = "earned", Name = "Earned", Goals = { 100000, 750000, 3000000 }, Money = true },
				{ Id = "turf", Name = "Districts taken", Goals = { 1, 5, 20 } },
				{ Id = "members", Name = "Members", Goals = { 3, 6, 12 } },
			},
		},
	},

	-- Stolen goods and the fence (server: Market/Goods, MarketService). Jobs on "items" terms pay
	-- in goods the fence buys for dirty cash.
	Fence = {
		-- the most units one job pays
		MaxUnits = 3,
		-- the fence keeps this share of street value; hot goods fetch HotScale of what's left,
		-- fakes FakeScale
		Cut = 0.3,
		HotScale = 0.55,
		FakeScale = 0.1,
		-- an honest job's goods are each hot with HotChance x the syndicate's police priority; a
		-- scam's are fake ScamFakeChance of the time, hot otherwise
		HotChance = 0.35,
		ScamFakeChance = 0.6,
		-- every unit sold lowers what the fence pays for that kind by DriftPerSale (up to
		-- MaxDrift); it recovers, halving every DriftHalfLifeSeconds
		DriftPerSale = 0.06,
		MaxDrift = 0.4,
		DriftHalfLifeSeconds = 300,
		RoundTo = 10,
		-- holding hot goods: heat can't drop below HotHeatPerUnit per unit (HotHeatMax at most)
		-- and climbs to that floor at HotHeatRise per second
		HotHeatPerUnit = 12,
		HotHeatMax = 40,
		HotHeatRise = 1,
		SellCooldown = 0.75,
	},

	-- The bank downtown, where dirty cash becomes clean money (server: BankService, rules in
	-- Shared/BankRules). Deposits are judged over a rolling window (real seconds).
	Bank = {
		WindowSeconds = 1800,
		-- by smuggler rank: more than Threshold through the account within the window, or more than
		-- MaxDeposits deposits, or one deposit of LargeDeposit or more, and the deposit is flagged.
		-- Amounts are the phone's deposit buttons (and "all")
		Limits = {
			courier = { Threshold = 10_000, LargeDeposit = 6_000, MaxDeposits = 4, Amounts = { 1000, 2500, 5000 } },
			runner = { Threshold = 30_000, LargeDeposit = 16_000, MaxDeposits = 5, Amounts = { 2500, 7500, 15_000 } },
			hauler = { Threshold = 75_000, LargeDeposit = 40_000, MaxDeposits = 6, Amounts = { 5000, 15_000, 35_000 } },
			captain = { Threshold = 175_000, LargeDeposit = 90_000, MaxDeposits = 8, Amounts = { 10_000, 35_000, 75_000 } },
			kingpin = { Threshold = 400_000, LargeDeposit = 200_000, MaxDeposits = 10, Amounts = { 25_000, 75_000, 150_000 } },
		},
		-- a flagged deposit adds FlagHeat, plus FlagHeatPerLimit for each whole limit it's over by,
		-- up to MaxFlagHeat. What it adds to the police file (Evidence.Strength.DepositPerThousand)
		-- is as if the limit were EvidenceLimit, so a bigger player's deposits aren't worse
		FlagHeat = 15,
		FlagHeatPerLimit = 25,
		EvidenceLimit = 5000,
		MaxFlagHeat = 45,
		-- flagged deposits kept on record once they've left the window
		KeepFlagged = 50,
		MinDeposit = 100,
		-- how close to the teller (studs) and the seconds between deposits
		Reach = 20,
		Cooldown = 2,
		-- v0.6 withdrawals: clean money out at the teller as cash on you (which a bust can take),
		-- MinWithdrawal at a time, never flagged; the phone's buttons (and "all")
		MinWithdrawal = 100,
		WithdrawAmounts = { 500, 2500, 10000 },
		-- wire transfers: clean money to someone else in the server, from anywhere on the phone,
		-- this much at a time and this many seconds apart
		MinWire = 100,
		MaxWire = 250_000,
		WireCooldown = 5,
		-- the most a player can send, and be sent, in a day (it starts over at midnight UTC), by
		-- smuggler rank. Receive is always the lower one, so money can't be poured into one account
		WireCaps = {
			courier = { Send = 5_000, Receive = 2_500 },
			runner = { Send = 15_000, Receive = 7_500 },
			hauler = { Send = 50_000, Receive = 25_000 },
			captain = { Send = 100_000, Receive = 50_000 },
			kingpin = { Send = 250_000, Receive = 125_000 },
		},
	},

	-- The dealership (server: DealershipService): legal cars and paint, bought with clean money
	-- from the phone's Bank app. Price 0 means everyone has it. Rank: what it takes to buy one (one
	-- they already own stays theirs).
	Dealership = {
		Cars = {
			{ Type = "Sedan", Price = 0, Blurb = "Four doors, no questions. Does a bit of everything." },
			{ Type = "Van", Price = 8000, Rank = "hauler", Blurb = "Slow, but it hauls: van contracts need one, and they pay more." },
			{ Type = "Motorcycle", Price = 6500, Rank = "runner", Blurb = "Quick, and thin enough for any alley. Small loads only, and hold on tight." },
			-- v0.10 supercars: sold only at Joule Exotics (its counter's Shop attribute)
			{ Type = "Kestrel", Price = 65000, Rank = "hauler", Shop = "Joule Exotics", Blurb = "Mid-engine wedge. Quick and planted." },
			{ Type = "Seraph", Price = 105000, Rank = "captain", Shop = "Joule Exotics", Blurb = "Long-hood grand tourer. Fast on the highway." },
			{ Type = "Voltaic", Price = 240000, Rank = "kingpin", Shop = "Joule Exotics", Blurb = "The fastest thing on four wheels." },
		},
		-- where a car without a Shop is sold
		DefaultShop = "Pinehaven Motors",
		-- v0.6 boats and planes: sold for clean money at their own offices (parts tagged
		-- Tags.CraftDealer, with VehicleType and Lot attributes: the marinas and the airstrip),
		-- only to a player of the type's Rank. Taken out from the same office, onto its Lot's pad.
		-- One that's wrecked (a crashed plane, a sunk boat) has to be repaired there for Repair
		-- before it goes out again.
		Craft = {
			Boat = { Price = 45000, Repair = 4500 },
			Plane = { Price = 320000, Repair = 14000 },
		},
		-- picking a color from Palette.CarColors for one of your cars
		PaintPrice = 1500,
		Cooldown = 1,
		-- Pinehaven Motors (parts tagged Tags.Dealer) sells the cars and the paint, in person:
		-- within Reach studs of its counter. The back-lot garage next door (Tags.ChopShop) fits
		-- illegal mods for dirty cash, and so does Midnight Body Shop in Slackwater (Tags.BodyCounter).
		Reach = 16,
		-- the boost mod: B at the wheel gives Seconds of SpeedMultiplier top speed and
		-- AccelMultiplier acceleration, for FuelPerUse percent of the tank, once every Cooldown
		-- seconds. Fitted per car type (Price, dirty cash); stock cars don't have it.
		Boost = {
			Price = 7500,
			Seconds = 3,
			SpeedMultiplier = 1.5,
			AccelMultiplier = 1.8,
			FuelPerUse = 3,
			Cooldown = 8,
		},
		-- v0.6 parts from the same garage, also fitted per car type for dirty cash. One set of tires
		-- at a time: off-road tires (OffroadSpeed and OffroadAccel replace Vehicles.Offroad's
		-- factors on grass and sand, for RoadSpeed of the top speed on the road) or sports tires
		-- (TurnRate and Grip multiplied, but OffroadSpeed on grass and sand). Brakes multiply
		-- Brake. Fitting the other tires swaps them.
		Parts = {
			offroad = { Name = "Off-road tires", Price = 9000, OffroadSpeed = 0.75, OffroadAccel = 0.9, RoadSpeed = 0.95 },
			sports = { Name = "Sports tires", Price = 10500, TurnRate = 1.35, Grip = 1.6, OffroadSpeed = 0.25 },
			brakes = { Name = "Improved brakes", Price = 6000, Brake = 1.6 },
			-- v0.10 for supercars only (Vehicles.Types Class "supercar"): an engine tune (top
			-- speed and acceleration multiplied) and an aero kit (a rear wing: grip and turning)
			tune = { Name = "Engine tune", Price = 22500, MaxSpeed = 1.08, Acceleration = 1.18, Fuel = 1.25, Class = "supercar" },
			aero = { Name = "Aero kit", Price = 18000, Grip = 1.25, TurnRate = 1.1, Class = "supercar" },
			-- v0.13 one of each Slot at a time, and every one costs something: Fuel is how much more
			-- it burns, Ride how much higher it sits (studs), OffroadScale what's left of its speed
			-- on grass and sand, CarHealth how many shots it takes. NotBike: not for motorcycles.
			-- What's taken off is kept, and goes back on for nothing.
			race = { Name = "Race engine", Price = 18000, Rank = "hauler", MaxSpeed = 1.07, Acceleration = 1.12, Fuel = 1.4 },
			torque = { Name = "Torque engine", Price = 13500, Acceleration = 1.3, MaxSpeed = 0.94 },
			runflat = { Name = "Run-flat tires", Price = 12000, Grip = 0.9, MaxSpeed = 0.97, SpikeProof = true },
			low = { Name = "Lowered", Price = 12000, Grip = 1.2, TurnRate = 1.08, Ride = -0.4, OffroadScale = 0.6, NotBike = true },
			high = { Name = "Lifted", Price = 12000, Grip = 0.88, Ride = 0.8, OffroadScale = 1.35, NotBike = true },
			plates = { Name = "Armor plates", Price = 24000, Rank = "captain", CarHealth = 1.7, Acceleration = 0.86, MaxSpeed = 0.95, NotBike = true },
			light = { Name = "Light shell", Price = 15000, CarHealth = 0.6, Acceleration = 1.1, TurnRate = 1.06, NotBike = true },
			-- (burns half as much for the same ground: twice the range)
			tank = { Name = "Long-range tank", Price = 25000, Fuel = 0.5 },
		},
		-- which parts share a place on the car, and the order the garage lists them in
		Slots = {
			{ Id = "engine", Name = "Engine", Parts = { "race", "torque", "tune" } },
			{ Id = "tires", Name = "Tires", Parts = { "offroad", "sports", "runflat" } },
			{ Id = "suspension", Name = "Ride", Parts = { "low", "high" } },
			{ Id = "armor", Name = "Armor", Parts = { "plates", "light" } },
			-- (these don't share: any of them together)
			{ Id = "extras", Name = "Extras", Parts = { "boost", "brakes", "aero", "tank" } },
		},
	},

	-- Reputation with each syndicate (server: Jobs/Reputation, Services/ReputationService). Mirrored
	-- to the player attributes Rep_<syndicate id> for the phone.
	Reputation = {
		Min = -50,
		Max = 100,
		-- at or below this, a syndicate offers you nothing at all
		Shunned = -15,
		-- per clean delivery, by tier
		Gain = { Routine = 3, Standard = 5, ["High-value"] = 8 },
		-- a job gone wrong costs FailLoss x ReasonScale x (0.5 + the syndicate's vengefulness)
		FailLoss = 6,
		ReasonScale = { failed = 1, busted = 0.6, abandoned = 1.5, skimmed = 2, betrayed = 2 },
	},

	-- v0.4 skimming at the dropoff (server: Jobs/Skim, JobService; client: HandoverController).
	-- The player hands the collector some of the cargo's units and keeps the rest as goods for
	-- the fence (Market/Goods: one kind per cargo). Each unit is worth its share of what the job
	-- pays, times Premium.
	Skim = {
		-- at least this many units must be handed over (keeping it all is walking off with it)
		MinHanded = 1,
		-- the chance the collector notices: (Base + PerFraction x the share kept) x (0.5 + the
		-- syndicate's vengefulness), x (1 + PerRecent for each skim from them in the last
		-- RecentSeconds), x (1 - TrustRelief x reputation / Reputation.Max), at most MaxChance
		Base = 0.08,
		PerFraction = 0.9,
		PerRecent = 0.35,
		RecentSeconds = 2 * 3600,
		TrustRelief = 0.45,
		MaxChance = 0.95,
		-- kept units are hot when the cargo's risk (tier risk x police priority) is at least this
		HotRisk = 1,
		-- what the fence gives for a unit is this many times its share of the job's pay (so half of a
		-- $10,000 load fetches $7,500), hot or not, before its price drops with each one sold
		Premium = 1.5,
		-- street value of a unit from before that, by tier
		UnitValue = { Routine = 230, Standard = 280, ["High-value"] = 370 },
		-- a caught skim: paid only for the units handed over, reputation lost (ReasonScale
		-- skimmed), and the syndicate's grudge score goes up by (GrudgeScore + GrudgePerFraction x
		-- the share kept) x (0.5 + vengefulness) (Config.Retaliation says what it leads to)
		GrudgeScore = 10,
		-- (v0.4 M6 balance: 60, so keeping most of the cargo brings at least a fine on the first
		-- catch from anyone, and a hit squad from the most vengeful; one unit stays a warning)
		GrudgePerFraction = 60,
		-- skims remembered per syndicate (the grudge record)
		KeepSkims = 10,
		-- the collector's reaction before a skim's outcome lands, seconds per beat
		CountSeconds = 1.2,
		PauseSeconds = 1.6,
		RecountSeconds = 2.2,
		LookSeconds = 1.8,
		-- an unnoticed skim still gets a nervy pause this share of the noticing chance
		FalsePauseScale = 0.6,
		-- the collector reacts once the crate is down, or after this many seconds if it never is
		MaxWaitForCrate = 10,
		-- the collector "counts every unit" (a warning shown at the handover) when the syndicate's
		-- vengefulness is at least this, or the player has skimmed from them recently
		WaryVengefulness = 0.7,
	},

	-- The black market on the phone (server: Services/MarketService, catalog in Market/Items,
	-- prices in Market/Pricing). Everything is bought with dirty cash.
	Market = {
		-- per item: base price, the most a player can hold, and the item's own numbers
		Items = {
			-- keep once bought: patrol cars and what they're doing show on the GPS
			scanner = { Price = 5000, MaxOwned = 1 },
			-- one use: wipes your heat, but not while a patrol is watching, tailing or chasing you
			plates = { Price = 1400, MaxOwned = 3 },
			-- car upgrade: cargo in your own car draws no police suspicion while you drive it
			compartment = { Price = 8000, MaxOwned = 1 },
			-- one use: heat drains DecayMultiplier times as fast for Seconds
			disguise = { Price = 900, MaxOwned = 3, Seconds = 180, DecayMultiplier = 3 },
			-- one use: set fire to your own car (within Reach studs, on foot) to wipe the evidence
			-- about it. It burns for BurnSeconds, adds Heat, and anyone who sees it is a witness
			jerrycan = { Price = 1200, MaxOwned = 2, Reach = 14, BurnSeconds = 6, Heat = 25 },
			-- one use: a fresh burner. Wipes what witnesses and contacts said about you and the
			-- phone's trail of past runs. Not in the middle of a job
			burner = { Price = 1800, MaxOwned = 2 },
			-- gear for fighting other players (Shared/Weapons, PvpService), each from a rank up
			baton = { Price = 2400, MaxOwned = 1, Rank = "runner" },
			smoke = { Price = 500, MaxOwned = 4, Rank = "runner" },
			shotgun = { Price = 15000, MaxOwned = 1, Rank = "hauler" },
			rifle = { Price = 48000, MaxOwned = 1, Rank = "captain" },
			marksman = { Price = 120000, MaxOwned = 1, Rank = "kingpin" },
			revolver = { Price = 12000, MaxOwned = 1, Rank = "runner" },
			double = { Price = 38000, MaxOwned = 1, Rank = "captain" },
			smg = { Price = 100000, MaxOwned = 1, Rank = "kingpin" },
			lever = { Price = 45000, MaxOwned = 1, Rank = "hauler" },
			-- let go from the wheel (GadgetService, Pvp.Gadgets)
			spikes = { Price = 1000, MaxOwned = 4, Rank = "captain" },
			emp = { Price = 3000, MaxOwned = 2, Rank = "kingpin" },
			-- worn until it's stopped Armor's worth of damage
			vest = { Price = 1800, MaxOwned = 2, Rank = "hauler", Armor = 45 },
		},
		-- each unit bought on the server raises that item's price by DriftPerPurchase (a fraction
		-- of the base price), up to MaxDrift; the rise halves every DriftHalfLifeSeconds
		DriftPerPurchase = 0.05,
		MaxDrift = 0.6,
		DriftHalfLifeSeconds = 240,
		-- at max heat everything costs this much more (a fraction of the price); prices round to
		-- RoundTo
		HeatPremium = 0.3,
		RoundTo = 10,
		-- the most units in one purchase, and the seconds between purchases / uses
		MaxQuantity = 3,
		BuyCooldown = 0.75,
		UseCooldown = 1,
		-- how often scanner owners get the patrol positions
		ScannerInterval = 0.5,
		-- Orders: what you buy is paid for on the phone but picked up in person from a vendor (an
		-- NPC at a part tagged Tags.Vendor), the one nearest to you when you order. Collect within
		-- VendorReach studs of them; they won't deal with the police on you.
		VendorReach = 12,
	},

	-- Warrants (server: PoliceService, rules in Police/Warrant). Once a file reaches the Band
	-- band, any patrol within RecognizeRange studs that can see the player starts to recognize
	-- them: on foot by their face, in a car by the car if it's on file (or by a face behind glass,
	-- InCarFace). After RecognizeSeconds of a clear look the patrol moves in to arrest them, heat
	-- or no heat. An arrest with a file at InterrogateFrom or worse goes to interrogation instead
	-- of a fine.
	Warrant = {
		Band = "Warrant",
		InterrogateFrom = "Open case",
		RecognizeRange = 140,
		RecognizeSeconds = 3,
		DecayPerSecond = 0.25,
		InCarFace = 0.2,
	},

	-- Interrogation (server: InterrogationService, rules in Police/Interrogation): what an arrest
	-- with an open case turns into. A detective sits the player down with the file and they
	-- choose:
	--   Confess: ConfessFactor of the sentence, but the syndicate they were working for hears
	--     about it (ConfessRepLoss reputation, and a bounty: Config.Retaliation.ConfessBounty).
	--   Play dumb: the detective puts Claims claims to them, some from the file and some bluffs
	--     (at least one of each when the file allows). Denying a real one is a lie that fails it
	--     (LieFactor of the sentence). Calling a bluff is +1, owning up to a bluff -1. Then a
	--     roll: WalkBase, plus WalkPerPoint a point, less WalkPerEvidence for each point of case
	--     strength over the open-case line and WalkPerConviction per past conviction, between
	--     WalkMin and WalkMax. Walking free releases them; otherwise DumbFactor of the sentence.
	--   Stay silent: a case under SilentReleaseBelow can't hold them; anything stronger gets the
	--     maximum sentence, and the syndicate respects it (SilentRepGain).
	-- The sentence runs from MinSeconds (at the open-case line) to MaxSeconds (at a case of
	-- MaxAt or more), online time. A sentence closes the case (the file is cleared); walking
	-- free halves it, and patrols leave them alone for GraceSeconds. A player who doesn't choose
	-- within DecideSeconds stays silent.
	Interrogation = {
		MinSeconds = 120,
		MaxSeconds = 360,
		MaxAt = 160,
		ConfessFactor = 0.6,
		ConfessRepLoss = -10,
		Claims = 4,
		LieFactor = 1.25,
		DumbFactor = 0.85,
		WalkBase = 0.3,
		WalkPerPoint = 0.15,
		WalkPerEvidence = 0.003,
		WalkPerConviction = 0.1,
		WalkMin = 0.05,
		WalkMax = 0.9,
		SilentReleaseBelow = 80,
		SilentRepGain = 6,
		GraceSeconds = 60,
		DecideSeconds = 90,
		-- the interview rooms under the downtown station (MapBuilder.buildInterview)
		Rooms = 4,
	},

	-- Front businesses (server: Jobs/Fronts, Services/FrontService; the phone's Hideouts app). A player
	-- owns one at most, and in every server it's put up on one of Lots. Dirty cash goes in its till at the
	-- door and comes out as clean money; its customers leave a little of their own. While its owner's
	-- on, anyone who isn't on their side can break into the till.
	Fronts = {
		Enabled = true,
		Order = { "wash", "diner", "arcade" },
		-- Till: the most dirty cash it holds. PerMinute: what it runs through. Takings: what customers
		-- leave, clean, a minute. Names: what the sign can say
		Kinds = {
			wash = {
				Name = "Car wash", Price = 80_000, Rank = "runner", Till = 160_000, PerMinute = 1800, Takings = 400,
				Text = "Cheap to buy, and nobody asks why it's always busy.",
				Names = { "Suds & Sons", "The Clean Getaway", "Bubble Trouble", "Spotless", "Wash Your Hands" },
			},
			diner = {
				Name = "Diner", Price = 180_000, Rank = "captain", Till = 360_000, PerMinute = 3400, Takings = 800,
				Text = "Pie, coffee, and a very generous tip jar.",
				Names = { "The Greasy Spoon", "Second Helpings", "Mama's Books", "The Late Plate", "Cook the Books" },
			},
			arcade = {
				Name = "Arcade", Price = 340_000, Rank = "kingpin", Till = 720_000, PerMinute = 6000, Takings = 1500,
				Text = "All those quarters. Who's counting?",
				Names = { "Lucky Tokens", "Insert Coin", "Extra Life", "High Score", "Game Over Easy" },
			},
		},
		-- Share: of PerMinute. Notice: added for each $1,000, out of 100
		Paces = {
			steady = { Name = "Steady", Share = 1, Cut = 0.1, Notice = 0 },
			hard = { Name = "Flat out", Share = 1.8, Cut = 0.15, Notice = 0.33 },
		},
		NoticeFadePerHour = 20,
		-- at 100 the tax inspector calls: shut this long, and this much of the till gone
		AuditSeconds = 600,
		AuditShare = 0.25,
		-- customers stop leaving money once this many minutes' worth is waiting to be picked up
		TakingsMinutes = 40,
		-- while the owner's away it runs at this share, for this long
		OfflineShare = 0.25,
		OfflineHours = 8,
		-- each point of style (Decor) brings this much more through, on both counts
		StyleEach = 0.03,
		-- prices are shares of the business's own
		Upgrades = {
			{ Id = "safe", Name = "Floor safe", Share = 0.2, Text = "Takes longer to break into, and they only get half as much." },
			{ Id = "doorman", Name = "Doorman", Share = 0.25, Text = "Comes out to meet anyone who tries." },
			{ Id = "staff", Name = "More staff", Share = 0.3, Text = "Runs a third more through the till.", Speed = 1.35 },
		},
		Decor = {
			{ Id = "planters", Name = "Planters", Price = 2_000, Style = 1 },
			{ Id = "lights", Name = "String lights", Price = 4_000, Style = 1 },
			{ Id = "tables", Name = "Tables outside", Price = 5_000, Style = 1 },
			{ Id = "tubeman", Name = "Wobbly man", Price = 8_000, Style = 2 },
			{ Id = "star", Name = "Roof star", Price = 12_000, Style = 2 },
			{ Id = "statue", Name = "Golden fish", Price = 20_000, Style = 3 },
			{ Id = "fountain", Name = "Fountain", Price = 30_000, Style = 3 },
		},
		-- a new coat of paint or sign color
		PaintPrice = 1_000,
		Colors = {
			Color3.fromRGB(240, 108, 96), Color3.fromRGB(66, 176, 172), Color3.fromRGB(248, 196, 84),
			Color3.fromRGB(112, 134, 206), Color3.fromRGB(150, 196, 120), Color3.fromRGB(226, 138, 178),
		},
		SellShare = 0.6,
		MinDrop = 100,
		Amounts = { 5000, 50_000 },
		-- how close to the door
		Reach = 16,
		-- Breaking into a till. The owner has been here OwnerSeconds, with at least MinTill in it and
		-- nobody at it for Again; Reach is how close the thief has to stay, and AwaySeconds how long
		-- they can be off before it's called off
		Break = {
			MinTill = 8_000,
			Rank = "runner",
			OwnerSeconds = 180,
			Again = 15 * 60,
			ThiefAgain = 8 * 60,
			Seconds = 22,
			SafeSeconds = 38,
			Reach = 16,
			AwaySeconds = 5,
			Share = 0.3,
			SafeShare = 0.15,
			Most = 60_000,
			Heat = 25,
			Doorman = { Health = 110, Accuracy = 0.3, Damage = 12 },
		},
		-- in a quiet server (Rooks.QuietPlayers) The Rooks come round for a cut instead
		Shakedown = {
			Every = { 14 * 60, 24 * 60 },
			MinTill = 24_000,
			Seconds = 170,
			Crew = 2,
			Share = 0.15,
			Most = 30_000,
			Reward = 7000,
		},
		-- the middle of each lot and which way it faces: toward its road, Out studs from the lot's edge
		LotSize = Vector3.new(64, 0, 44),
		Out = 14,
		Lots = {
			{ At = Vector3.new(236, 0, 484), Face = Vector3.new(0, 0, -1), Name = "South Highway" },
			{ At = Vector3.new(-444, 0, 484), Face = Vector3.new(0, 0, -1), Name = "Highway West" },
			{ At = Vector3.new(1014, 0, 41), Face = Vector3.new(-1, 0, 0), Name = "East Road" },
			{ At = Vector3.new(-1014, 0, 41), Face = Vector3.new(1, 0, 0), Name = "West Road" },
			{ At = Vector3.new(1940, 0, -12), Face = Vector3.new(1, 0, 0), Name = "Docks Road" },
			{ At = Vector3.new(2488, 0, 310), Face = Vector3.new(0, 0, -1), Name = "South Docks" },
			{ At = Vector3.new(-2086, 0, 573), Face = Vector3.new(-1, 0, 0), Name = "Pinehaven South" },
			{ At = Vector3.new(-2701, 0, 900), Face = Vector3.new(0, 0, -1), Name = "Pinehaven Cutoff" },
			{ At = Vector3.new(-3239, 0, 1234), Face = Vector3.new(0, 0, -1), Name = "Joule Road" },
			{ At = Vector3.new(561, 0, -1334), Face = Vector3.new(0, 0, 1), Name = "North Road" },
		},
		TickSeconds = 5,
	},

	-- Ironhold Penitentiary, halfway between the city and Pinehaven (Tools/Justice; server: JailService, rules in Police/Jail). A sentence
	-- is served in the yard, counting down online time only; it's saved, and a player who leaves
	-- comes back to it. Going in costs all the dirty cash they carry (the cargo and the car are
	-- already gone with the arrest), and nothing works from a cell: no contracts, bank, market,
	-- dealer or insider.
	-- The way out early, a loose drain grate at the back of the yard: holding the prompt for
	-- EscapeHoldSeconds, there's EscapeCaughtChance the tower sees it (EscapeCaughtPenalty more
	-- seconds). Getting out makes them wanted (heat to EscapeHeat), puts a jailbreak on file
	-- (EscapeEvidence: a warrant on its own) and keeps the time they owed. If they stay free for
	-- EscapeClearSeconds online, the search is called off and the time is forgotten; caught
	-- before then, they're back inside with what they owed doubled (at least RecaptureMinSeconds,
	-- at most RecaptureMaxSeconds).
	-- A syndicate the player stands well with (BreakoutRep or more) calls with an offer to get
	-- them out: a fee from the bank, BreakoutFeePerSecond for each second left (at least
	-- BreakoutMinFee), or BreakoutDebtFactor times that owed to the syndicate instead. A breakout
	-- leaves them clean: nobody's looking.
	-- A shift with the police (server: PatrolService; rules: Shared/Patrol). One place, and one more for
	-- every PlayersEach on. A call's car pulls over once an officer's been within TailStuds of
	-- it for TailSeconds. Pay goes in the bank.
	-- The Backlot (Vehicles/BacklotProps): somewhere to hang out between jobs. A hall with pool, darts,
	-- arcade machines and a jukebox, and a lot for car meets, just off the south road
	Backlot = {
		Enabled = true,
		-- the middle of the hall's floor, its open front toward -Z and the lot
		At = CFrame.new(90, 0, 1390),
		HallWide = 76,
		HallDeep = 44,
		LotAt = Vector3.new(0, 0.05, -95),
		LotSize = Vector3.new(90, 0, 100),
		DriveLong = 32,
		-- studs from a dart board's middle to its edge, and to the throwing line
		DartRadius = 1.5,
		DartReach = 9,
		-- seconds to take a shot at pool
		PoolClock = 25,
		-- a meet: how long for others to line up once there are two cars, then to vote; the winner's
		-- prize (clean), and how long before the same player can be paid for another
		MeetWait = 40,
		MeetVote = 30,
		MeetPrize = 1200,
		MeetPrizeEvery = 20 * 60,
	},
	Patrol = {
		Enabled = true,
		PlayersEach = 6,
		Most = 4,
		ShiftSeconds = 600,
		RestSeconds = 90,
		MostHeat = 10,
		Sight = 150,
		Reach = 20,
		Spikes = 4,
		ArrestPay = 1000,
		ArrestPayPerHeat = 16,
		-- the same player again only pays after this long
		RepeatSeconds = 900,
		CallPay = 880,
		CallEvery = { 14, 26 },
		CallSeconds = 170,
		CallSpeed = 80,
		StoppedSeconds = 60,
		TailStuds = 34,
		TailSeconds = 7,
		AwayStuds = 700,
		AwaySeconds = 30,
		Calls = {
			{ Car = "Sedan", What = "A getaway driver's making a run for it." },
			{ Car = "Van", What = "Somebody's driving off with a van full of televisions." },
			{ Car = "Sedan", What = "A pickpocket's taken a car to get away in." },
			{ Car = "Van", What = "A van's left the docks without paying." },
		},
		SuspectColor = Color3.fromRGB(255, 170, 60),
		WantedColor = Color3.fromRGB(255, 84, 84),
		CarColor = Color3.fromRGB(96, 160, 255),
	},

	Jail = {
		-- digging out (JailbreakService): Goes at the soft spot, HoldSeconds each. The tower looks over for
		-- WatchSeconds, then away for ClearSeconds; caught at it, CaughtLoses goes are filled in
		-- and CaughtSeconds added
		Dig = {
			Goes = 8,
			HoldSeconds = 1.6,
			WatchSeconds = { 3, 5.5 },
			ClearSeconds = { 5, 9 },
			CaughtLoses = 2,
			CaughtSeconds = 15,
			OpenSeconds = 30,
		},
		-- blowing the back wall for whoever's inside
		Blast = {
			Cost = 600,
			FuseSeconds = 5,
			OpenSeconds = 25,
			RestSeconds = 180,
			Heat = 70,
		},
		EscapeHoldSeconds = 6,
		EscapeCaughtChance = 0.35,
		EscapeCaughtPenalty = 60,
		EscapeHeat = 80,
		EscapeEvidence = 110,
		EscapeClearSeconds = 15 * 60,
		RecaptureMinSeconds = 180,
		RecaptureMaxSeconds = 720,
		BreakoutRep = 40,
		BreakoutFeePerSecond = 12,
		BreakoutMinFee = 1000,
		BreakoutDebtFactor = 1.5,
		-- seconds after going in before the phone rings
		BreakoutCallDelay = 8,
		-- the most of a sentence that can be worked off in the yard (Config.Yard)
		GoodBehaviorShare = 0.35,
		-- someone else paying to get them out (BailService): by the seconds left, at the window by the
		-- gate (within Reach) or, for your own syndicate, from anywhere. The syndicate's asked
		-- AskDelay seconds after they go in, and has AskSeconds to say.
		Bail = {
			PerSecond = 10,
			Min = 500,
			Reach = 16,
			AskDelay = 2,
			AskSeconds = 60,
			-- what a member who doesn't handle the money may still spend on bail in a day
			Allowance = 10000,
		},
	},

	-- What there is to do in Ironhold's yard (server: YardService, client: YardController, the sums
	-- in Shared/YardRules). Baskets and finished sets take Seconds off the sentence, up to
	-- Jail.GoodBehaviorShare of it.
	-- Shooting: hold to run the meter up and down (ChargeSeconds each way) and let go within the
	-- tolerance of Sweet, which narrows with distance. A miss lands MissFrom studs off the rim's
	-- middle, and further the worse it was; too hard goes WideFrom to a side too.
	-- Work: the marker crosses the bar every Beat seconds, a little Quicker each rep; pressing inside
	-- the middle Zone (a share of the bar) is a rep.
	Yard = {
		BasketSeconds = 3,
		ChargeSeconds = 0.85,
		Sweet = 0.8,
		EasyTolerance = 0.15,
		HardTolerance = 0.05,
		TolerancePerStud = 0.0022,
		MissFrom = 2.1,
		MissPerPower = 14,
		WideFrom = 2.6,
		ArcOver = 3.5,
		ArcPerStud = 0.14,
		RimRadius = 1.5,
		Range = 85,
		ThreeFrom = 22,
		StrayStuds = 75,
		ReturnSeconds = 25,
		Work = {
			bench = { Name = "Bench press", Verb = "Lift", Button = "Push", Reps = 8, Seconds = 12, Beat = 0.95, Quicker = 0.03, Zone = 0.26, Done = "Set done" },
			bars = { Name = "Pull-up bars", Verb = "Pull up", Button = "Pull", Reps = 8, Seconds = 12, Beat = 0.9, Quicker = 0.03, Zone = 0.24, Done = "Set done" },
			bag = { Name = "Heavy bag", Verb = "Hit the bag", Button = "Punch", Reps = 14, Seconds = 12, Beat = 0.6, Quicker = 0.01, Zone = 0.32, Done = "Round over" },
		},
	},

	-- A bent cop on the inside (server: InsiderService, phone: Insider app). Hiring one costs
	-- HirePrice (dirty cash) and lasts RetainerSeconds. While they're on your payroll the phone
	-- shows how bad your case is (the band) and the Leads strongest pieces of evidence, and tells
	-- you when the band moves. They can make a lead disappear for KillBase + KillPerStrength x its
	-- strength; each time there's a CaughtChance (plus CaughtPerStrength x the strength) they're
	-- caught doing it: the lead stays, they're off the payroll, and paying a cop off is on file
	-- (Bribery evidence).
	Insider = {
		HirePrice = 1500,
		RetainerSeconds = 20 * 60,
		Leads = 3,
		KillBase = 300,
		KillPerStrength = 40,
		CaughtChance = 0.08,
		CaughtPerStrength = 0.004,
		Bribery = 25,
	},

	-- Evidence is the long-term layer under heat (server: EvidenceService, rules in
	-- Police/Evidence). Every piece fades on its own: its strength halves every OnlineHalfLife
	-- seconds while the player is in the game, and every OfflineHalfLife seconds while they're
	-- away. A piece weaker than DropBelow is forgotten, and the file keeps only its MaxPieces
	-- strongest pieces. The file's strength is the sum of its pieces; the phone shows only the band
	-- it falls in (the first, from the top, whose Min it reaches).
	Evidence = {
		OnlineHalfLife = 20 * 60,
		OfflineHalfLife = 4 * 60 * 60,
		DropBelow = 0.5,
		MaxPieces = 40,
		-- how often the file fades and the band attribute is refreshed (seconds)
		TickSeconds = 5,
		Bands = {
			{ Name = "Quiet", Min = 0 },
			{ Name = "Noticed", Min = 20 },
			{ Name = "Open case", Min = 50 },
			{ Name = "Warrant", Min = 100 },
		},
		-- what each kind of evidence is worth when it's found, before the cuts below
		Strength = {
			-- a crate left lying where its carrier went down (Recover seconds to get it back)
			DroppedCargo = 30,
			-- a car left behind after it was used on a job or in a chase, more if it's damaged
			AbandonedCar = 14,
			DamagedCar = 12,
			-- one witness report, one camera sighting
			Witness = 7,
			Camera = 9,
			-- a contact or collector who talks: how strong, and the chance they do (times how
			-- dishonest their syndicate is, plus a little for everyone)
			Informant = 6,
			InformantChance = 0.5,
			InformantBaseChance = 0.05,
			-- getting away from a chase: the police have a description of the car (or of you)
			Escape = 16,
			-- offering a cop a bribe that they turned down (v0.4)
			Bribe = 18,
			-- handing cargo to a police sting
			Sting = 16,
			-- paying a crash pad's rent in dirty cash (v0.4 M5)
			DirtyRent = 10,
			-- a flagged bank deposit: Deposit, plus DepositPerThousand per $1,000 deposited, up to
			-- MaxDeposit
			Deposit = 6,
			DepositPerThousand = 2,
			MaxDeposit = 18,
			-- each earlier run in ReuseWindow seconds with the same car (model and paint), and with
			-- the same pickup or dropoff (twice that for both), up to MaxRepeats runs counted
			SameCar = 3,
			SamePlace = 3,
			ReuseWindow = 30 * 60,
			MaxRepeats = 3,
		},
		-- fake plates on the car halve what's recorded about it; a disguise cuts what witnesses
		-- (and cameras that see you on foot) can say about you
		FakePlatesFactor = 0.5,
		DisguiseFactor = 0.35,
		-- a dropped crate stays this long before the police collect it and the job is lost
		RecoverSeconds = 180,
		-- a car counts as abandoned when its owner is AbandonDistance studs from it for
		-- AbandonSeconds, or replaces or leaves it, within UsedWindow seconds of using it on a job or
		-- in a chase (or at any time if it's damaged). A car is damaged once its knocks (each
		-- change in speed over CrashSpeed, in studs/s) add up to DamagedAt.
		AbandonDistance = 260,
		AbandonSeconds = 60,
		UsedWindow = 10 * 60,
		CrashSpeed = 61,
		DamagedAt = 120,
		-- witnesses: how far they can see what happens (with a clear line of sight), how long they
		-- take to tell the police, and how long before the same witness reports the same player
		-- again
		WitnessRange = 90,
		ReportDelay = { 15, 45 },
		WitnessCooldown = 90,
		-- at most this many witnesses report one thing that happened
		WitnessesPerIncident = 2,
		-- a contact or collector who talks takes longer about it
		InformantDelay = { 60, 150 },
		-- security cameras (server: CameraService). Each sees Range studs ahead in a FieldOfView
		-- cone, and records a player who's up to something (carrying cargo, wanted, armed and
		-- shooting, speeding) at most once every Cooldown seconds. Roaming cameras move to
		-- another free mount every RoamSeconds (give or take RoamJitter). A shot-out camera
		-- stays dark for RepairSeconds.
		Cameras = {
			Range = 110,
			FieldOfView = 100,
			Cooldown = 60,
			IntervalSeconds = 0.5,
			Roaming = 3,
			RoamSeconds = 240,
			RoamJitter = 90,
			RepairSeconds = 300,
			-- shooting a camera out also destroys what it recorded of the shooter in the last
			-- WipeSeconds
			WipeSeconds = 600,
			-- seconds after a shot that a player still counts as shooting
			ShotMemory = 4,
			-- and one who just robbed somewhere for this long (v0.7)
			RobberyMemory = 10,
		},
	},

	-- v0.4 solo progression (server: Jobs/Progression, Services/ProgressionService). Street Rep is
	-- one score earned from every job for anyone; reaching a rank's StreetRep unlocks its job
	-- sizes for good (a rank, once reached, is never taken away). Mirrored to the player
	-- attributes StreetRep and Rank.
	Progression = {
		-- what each rank adds to the pay of every contract (heists are split evenly, so not those)
		PayBonus = { courier = 0, runner = 0.05, hauler = 0.1, captain = 0.2, kingpin = 0.3 },
		-- in order. Vehicle is what that rank's own jobs are carried in; Color and Shout (bold
		-- capitals) are how it looks in text chat (client: ChatRankController)
		Ranks = {
			{ Id = "courier", Name = "Courier", StreetRep = 0, Vehicle = "backpack", Color = Color3.fromRGB(168, 176, 190), Shout = false },
			{ Id = "runner", Name = "Runner", StreetRep = 15, Vehicle = "car", Color = Color3.fromRGB(108, 214, 130), Shout = false },
			{ Id = "hauler", Name = "Hauler", StreetRep = 150, Vehicle = "van", Color = Color3.fromRGB(84, 176, 255), Shout = false },
			{ Id = "captain", Name = "Captain", StreetRep = 400, Vehicle = "boat", Color = Color3.fromRGB(190, 120, 255), Shout = false },
			{ Id = "kingpin", Name = "Kingpin", StreetRep = 900, Vehicle = "plane", Color = Color3.fromRGB(255, 190, 40), Shout = true },
		},
		-- per job delivered without a caught skim, by tier (times its kind's RepScale,
		-- Config.Jobs.Kinds)
		Gain = { Routine = 3, Standard = 5, ["High-value"] = 8 },
		Max = 100_000,
		-- saves from before v0.4: Street Rep starts at the sum of their positive reputation with
		-- every syndicate, and anyone who had already worked a job starts at least at this rank
		-- (they've been driving car-trunk jobs, which are Runner's)
		VeteranRank = "runner",
	},

	-- v0.4 M5 solo life (server: Jobs/Crew, Services/CrewService; the phone's Crew app).
	Crew = {
		-- Crash pads: a room the player rents, spawns at, and keeps a small stash in (dirty cash,
		-- goods and black-market gear) that an arrest doesn't touch. Rent lasts RentSeconds and
		-- can be paid in clean or dirty cash. Dirty rent leaves a trail: evidence now
		-- (Config.Evidence.Strength.DirtyRent), and the landlord remembers it, so an arrest can
		-- end in a raid that empties the stash (RaidChancePerThousand per $1,000 of dirty rent
		-- remembered, up to MaxRaidChance; a raid wipes the memory).
		CrashPads = {
			motel = { Name = "Sunset Motel room", Rent = 1500, StashCash = 25_000, StashSlots = 8 },
			apartment = { Name = "Downtown apartment", Rent = 7500, StashCash = 150_000, StashSlots = 24 },
		},
		RentSeconds = 24 * 60 * 60,
		-- how close to the door the stash can be used (studs)
		StashReach = 14,
		-- (v0.4 M6 balance: one cash rent on the apartment is a 22.5% raid risk, the motel 4.5%)
		RaidChancePerThousand = 0.03,
		MaxRaidChance = 0.6,
		-- Perks, earned for good once the player has Reputation with at least Syndicates
		-- syndicates. Trusted Courier: scams are kept only ScamFactor as often. Ghost: evidence
		-- fades HalfLifeFactor times as slowly (so faster). Neutral Ground: a lieutenant's work
		-- for other syndicates isn't penalized. Fixer: hand a board contract to an NPC crew and
		-- take Cut of its worth after BrokerSeconds; one at a time, CooldownSeconds apart.
		Perks = {
			{ Id = "trusted", Name = "Trusted Courier", Reputation = 15, Syndicates = 2, ScamFactor = 0.5 },
			{ Id = "ghost", Name = "Ghost", Reputation = 30, Syndicates = 2, HalfLifeFactor = 0.6 },
			{ Id = "neutral", Name = "Neutral Ground", Reputation = 20, Syndicates = 3 },
			{ Id = "fixer", Name = "Fixer", Reputation = 45, Syndicates = 2, Cut = 0.15, BrokerSeconds = 90, CooldownSeconds = 300 },
		},
		-- Lieutenant positions: a syndicate the player has Reputation with, at Rank or above,
		-- offers one. Sworn in: its jobs pay PayBonus more and are never scams; work for anyone
		-- else earns only RivalRepFactor of the usual reputation (unless Neutral Ground).
		-- Quitting costs QuitRep with them.
		Lieutenant = {
			Reputation = 60,
			Rank = "hauler",
			PayBonus = 0.2,
			RivalRepFactor = 0.5,
			QuitRep = -15,
		},
	},

	-- Hideouts and stashes (server: Jobs/Hideouts, Services/HideoutService; the phone's Hideouts
	-- app). Bought once with clean money and kept; every server gives the owner one of the map's
	-- lots of that kind (Tags.HideoutDoor).
	-- The walled lots south of Slackwater (server: CompoundService): a player's compound (Hideouts.Kinds)
	-- or a syndicate's stronghold (Outfits.HQ). The gate slides GateSlide studs over GateSeconds for its
	-- people within GateReach, and shuts GateHold seconds after the last of them.
	Compounds = {
		GateSlide = 24.8,
		GateSeconds = 1.6,
		GateReach = 36,
		GateHold = 2.5,
		WatchSeconds = 0.25,
		SettleSeconds = 1,
	},

	Hideouts = {
		-- StashCash and StashSlots: what it holds. Suspicion: how much of what the owner does there
		-- is noticed. Floor: the suspicion a full stash settles at instead of fading to nothing.
		-- StumblePerHour: the chance an hour that somebody walking by helps themselves to
		-- StumbleShare of it.
		Kinds = {
			cabin = {
				Name = "Woods cabin", Price = 25_000, Rank = "runner", StashCash = 75_000, StashSlots = 20,
				Suspicion = 0.4, Floor = 0, StumblePerHour = 0.03, StumbleShare = 0.25,
				Upgrades = { vault = 10_000, lookout = 8_000 },
			},
			warehouse = {
				Name = "Warehouse", Price = 90_000, Rank = "hauler", StashCash = 500_000, StashSlots = 120,
				Suspicion = 1.25, Floor = 50, StumblePerHour = 0, StumbleShare = 0,
				Upgrades = { vault = 35_000, lookout = 25_000 },
			},
			office = {
				Name = "Office", Price = 220_000, Rank = "captain", StashCash = 200_000, StashSlots = 40,
				Suspicion = 0.7, Floor = 20, StumblePerHour = 0, StumbleShare = 0,
				Upgrades = { vault = 60_000, lookout = 30_000 }, Front = true,
			},
			-- walled, on a lot of its own south of Slackwater (Compounds)
			compound = {
				Name = "Compound", Price = 600_000, Rank = "kingpin", StashCash = 1_500_000, StashSlots = 300,
				Suspicion = 0.5, Floor = 10, StumblePerHour = 0, StumbleShare = 0,
				Upgrades = { vault = 150_000, lookout = 90_000 },
			},
		},
		Order = { "cabin", "warehouse", "office", "compound" },
		-- the vault: VaultRoom times the space, and a raid only gets VaultLoss of what's inside.
		-- The lookout: only LookoutFactor of the suspicion, and LookoutWarning seconds' notice
		Upgrades = {
			vault = { Name = "Vault", Text = "Half as much room again, and a raid only gets half." },
			lookout = { Name = "Lookout", Text = "Less suspicion, and more warning before a raid." },
		},
		UpgradeOrder = { "vault", "lookout" },
		VaultRoom = 1.5,
		VaultLoss = 0.5,
		LookoutFactor = 0.6,
		SellShare = 0.5,
		-- how close to the door its stash works
		Reach = 16,
		-- suspicion runs from 0 to 100 and fades by FadePerHour. Using the stash adds HeatFactor x
		-- the player's heat, WantedAdd if they're wanted, and PoliceAdd with a police car within
		-- PoliceReach. An arrest adds JailAdd everywhere they own.
		FadePerHour = 20,
		HeatFactor = 0.2,
		WantedAdd = 40,
		PoliceAdd = 15,
		PoliceReach = 160,
		JailAdd = 15,
		-- at 100 the police are on their way: Warning seconds to clear the place out. Whatever is
		-- still there goes, with RaidEvidence on the file. RaidCars turn up for the last SwarmLead
		Warning = 180,
		LookoutWarning = 300,
		SwarmLead = 45,
		RaidCars = 2,
		RaidEvidence = 15,
		AfterRaid = 20,
		-- the front business: dirty cash goes in the till (at the door) and comes out as clean money
		-- in the bank, less Cut. Suspicion: added per $1,000 (before the office's factor). While
		-- the owner is away it runs at OfflineShare of the quiet pace
		Front = {
			Till = 240_000,
			MinDrop = 100,
			Amounts = { 5000, 50_000 },
			Paces = {
				quiet = { Name = "Quiet", PerMinute = 1200, Cut = 0.1, Suspicion = 0 },
				busy = { Name = "Busy", PerMinute = 3600, Cut = 0.2, Suspicion = 0.375 },
			},
			OfflineShare = 0.25,
			-- the staff swear you were there all along: the strongest sighting on file is dropped
			AlibiPrice = 3000,
			AlibiCooldown = 45 * 60,
			AlibiKinds = { "witness", "camera", "informant" },
		},
		-- Small stashes: rented for good at a spot on the map (Tags.StashSpot), up to MaxCaches at a
		-- time. FindPerHour: the chance an hour that somebody finds it, who then has it all: the
		-- police ("police", with Evidence on the file) or a thief ("thief").
		Caches = {
			locker = { Name = "Locker", Price = 1000, Cash = 10_000, Slots = 4, FindPerHour = 0.03, Finder = "police", Evidence = 6 },
			buried = { Name = "Buried cache", Price = 300, Cash = 5_000, Slots = 3, FindPerHour = 0.05, Finder = "thief", Evidence = 0 },
			trunk = { Name = "Car trunk", Price = 2500, Cash = 25_000, Slots = 10, FindPerHour = 0.015, Finder = "thief", Evidence = 0 },
		},
		MaxCaches = 3,
		-- time away counts for OfflineRisk of the same time in the game, up to OfflineMaxHours of it
		OfflineRisk = 0.1,
		OfflineMaxHours = 3,
		TickSeconds = 5,
		LaunderSeconds = 60,
	},

	-- v0.4 retaliation for caught skims (server: Jobs/Retaliation, Services/RetaliationService).
	-- Each syndicate keeps a grudge score per player (Data.grudges). Reaching each of Levels
	-- climbs the ladder: 1 a warning call, 2 a fine (owed like any debt, taken from later
	-- payouts), 3 an armed hit-squad car (it comes back every SquadCooldown while the grudge is
	-- this high), 4 a bounty (hunters come for it until it's paid off or collected), 5 banned for
	-- good. The score fades, halving every HalfLifeHours x (0.4 + vengefulness), so vengeful
	-- syndicates both climb faster (Config.Skim) and forgive more slowly. A ban never lifts.
	Retaliation = {
		Levels = { 10, 35, 70, 110, 160 },
		HalfLifeHours = 3,
		-- the fine: FineMultiplier x what the fence gives for what was kept (FineMin at least)
		FineMultiplier = 0.4,
		FineMin = 300,
		-- the bounty: BountyMultiplier x what the fence gives for what was kept (BountyMin at least)
		BountyMultiplier = 1,
		BountyMin = 1500,
		-- confessing to the police (InterrogationService) puts a bounty this big on the player,
		-- from the syndicate they were working for, and lifts its grudge to the bounty level
		ConfessBounty = 1050,
		-- a syndicate's rivals each pay RivalShare x the value kept, RivalChance of the
		-- time, when a skim on it comes out (and like the player RivalRep more)
		RivalChance = 0.5,
		RivalShare = 0.2,
		RivalRep = 2,
		-- the hit squad (and bounty hunters): a car in the syndicate's colors. It comes out
		-- SquadFirstDelay seconds after the phone call that warns of it, then every SquadCooldown
		-- while the grudge stays high; it gives up after SquadMaxSeconds, once it has lost sight
		-- of the player for SquadLoseSeconds beyond SquadLoseDistance studs, or when its car
		-- takes SquadHealth hits. It shoots (stylized, like the police) only at players on foot.
		-- Sitting still within CatchDistance for CatchSeconds, or being knocked out by it, is
		-- being caught: a hit squad takes RobShare of the player's dirty cash, hunters the bounty
		-- (dirty cash first, then the bank). Either way the grudge drops below the squad level.
		SquadFirstDelay = 20,
		SquadCooldown = 600,
		SquadMaxSeconds = 150,
		SquadLoseSeconds = 10,
		SquadLoseDistance = 260,
		SquadHealth = 6,
		SquadSpeed = 0.95,
		SquadSightRange = 220,
		ShootRange = 70,
		ShootInterval = 1.4,
		ShootAccuracy = 0.35,
		ShootDamage = 20,
		CatchDistance = 18,
		CatchSeconds = 3,
		CatchMaxSpeed = 10,
		RobShare = 0.4,
		-- the squad was the one that knocked the player out if it hit them this recently
		KnockoutSeconds = 4,
	},

	-- People hit by cars (server: ImpactService, client: ActionController "Knockdown"). A car
	-- going at least KnockSpeed studs/s that runs into someone on foot (within Reach studs of its
	-- footprint) knocks them down for DownSeconds: they're thrown Launch x the car's speed along
	-- its way and Lift up, and take DamageMin + DamagePerSpeed per stud/s over KnockSpeed
	-- (DamageMax at most). They can't be knocked down again for ImmuneSeconds. A player driving
	-- gets DriverHeat, and witnesses report it. Checked every Interval seconds.
	Impact = {
		KnockSpeed = 22,
		Reach = 1.5,
		DownSeconds = 1.8,
		Launch = 0.55,
		Lift = 26,
		DamageMin = 8,
		DamagePerSpeed = 0.5,
		DamageMax = 45,
		ImmuneSeconds = 2.5,
		DriverHeat = 12,
		Interval = 0.1,
	},

	-- v0.4 code words at the dropoff (server: JobService, Jobs/Collectors). When the cargo's
	-- loaded the phone says who to hand it to; ImpostorChance of the time someone else is waiting
	-- there instead. An impostor's name isn't the one on the phone, they open pushy, and asked for
	-- the word they get it wrong, dodge, or stammer. Handing them the cargo loses it (like a failed
	-- job). Turning them away sends them running (CaughtImpostorRep), and the real collector
	-- turns up RealArriveSeconds later. Asking an honest collector is fine AskFree times per
	-- AskWindowSeconds; after that each ask costs AskAnnoyRep with that syndicate. Turning away a
	-- real collector costs RefuseRealRep.
	CodeWords = {
		ImpostorChance = 0.15,
		RealArriveSeconds = 8,
		AskFree = 2,
		AskWindowSeconds = 1800,
		AskAnnoyRep = -1,
		RefuseRealRep = -2,
		CaughtImpostorRep = 1,
	},

	-- v0.4 black-market vendor trust (server: Market/Vendors, MarketService). Each vendor has a
	-- hidden reliability (kept server-side): a collection goes as ordered that often; otherwise it
	-- comes up short (ShortShare of the order), is a dud (usable items that do nothing when used),
	-- or the vendor doesn't show (try again after NoShowSeconds), by BadOutcomeWeights. The
	-- Market app shows each vendor's street rumor (true RumorAccuracy of the time, per server)
	-- and the player's own history with them, and lets them pick who to order from.
	VendorTrust = {
		ShortShare = 0.5,
		NoShowSeconds = 240,
		BadOutcomeWeights = { short = 0.4, dud = 0.35, noShow = 0.25 },
		RumorAccuracy = 0.8,
		-- In person: walking up to a vendor (within Range studs) with an order waiting, they say
		-- something. On a pickup that's about to go wrong they give themselves away Chance of the
		-- time; on one that's fine, a vendor who isn't trusted still looks jumpy FalseAlarm of the
		-- time. The pickup is settled for NoShowSeconds, so walking away and coming back later gets
		-- a fresh one. They say it again after Repeat seconds.
		Tell = { Chance = 0.75, FalseAlarm = 0.2, Range = 22, Repeat = 45 },
		-- The scammer (Market/Vendors names them): on a pickup, ScamChance of the time they take
		-- the money and run. Everything waiting with them is lost, and they're gone (for that
		-- player: no orders, no pickups) for GoneSeconds.
		ScamChance = 0.12,
		GoneSeconds = 900,
		-- Getting your money back: after a short pickup or a dud, the player can confront that
		-- vendor in person within ClaimSeconds. A trusted vendor always pays it back; any other
		-- pays back as often as they're reliable. One who won't pays nothing, and SceneChance of
		-- the time makes a scene: Heat, and the vendor won't hear another complaint for a while.
		Refund = { ClaimSeconds = 1800, SceneChance = 0.5, Heat = 20 },
	},

	-- v0.4 police bribes (server: PoliceService, rules in Police/Bribe). A patrol that's tailing
	-- the player, or chasing them, can be offered a bribe in person (a prompt on the car, within
	-- Reach studs). The price is Base + PerHeat x heat, PursuitScale x that in a chase. Bent cops
	-- (BentChance of patrols) take it BentAccept of the time, straight ones StraightAccept, less
	-- PursuitPenalty in a chase. The tell: a bent cop "looks bored", a straight one "looks
	-- alert". Taken: heat is wiped and the patrol lets the player go. Refused: the money stays,
	-- heat goes up RefusedHeat, the attempt goes on file (Evidence.Strength.Bribe), and a tail
	-- turns into a chase. One offer per patrol per encounter.
	Bribe = {
		Reach = 16,
		Base = 300,
		PerHeat = 15,
		PursuitScale = 2,
		BentChance = 0.35,
		BentAccept = 0.85,
		StraightAccept = 0.15,
		PursuitPenalty = 0.2,
		RefusedHeat = 30,
		RoundTo = 50,
	},

	-- CollectionService tags placed on parts in the map
	Tags = {
		-- the crash pads' doors (v0.4 M5; part Name = Config.Crew.CrashPads key)
		CrashPad = "CrashPad",
		-- hideouts' doors (attributes Kind, DisplayName) and small stashes (Tools.HideoutLots)
		HideoutDoor = "HideoutDoor",
		-- the walled lots south of Slackwater (attributes Index, Size; Tools.SlackForts)
		CompoundLot = "CompoundLot",
		-- what the rivals in Slackwater keep in their yards (attribute Yard; Tools.Slackwater)
		YardStash = "YardStash",
		-- the night market's stalls on the quay (attribute Index; SlackwaterService)
		NightStall = "NightStall",
		StashSpot = "StashSpot",
		Pickup = "PickupPoint",
		Dropoff = "DropoffPoint",
		Patrol = "PolicePatrol",
		CarSpawn = "CarSpawn",
		-- v0.10 the call points in every parking lot (Tools.CarKiosks; their bays are children
		-- named Bay): any car you own, taken out onto a free bay (VehicleService)
		CarKiosk = "CarKiosk",
		-- v0.10 a gate leaf that slides open (by its Open attribute) for a car (WorldService)
		AutoGate = "AutoGate",
		PoliceRelease = "PoliceRelease",
		Bank = "BankPoint",
		-- security cameras (fixed), the mounts roaming cameras move between, and where shop and
		-- bank staff stand (server: CameraService, WitnessService)
		Camera = "SecurityCamera",
		CameraMount = "CameraMount",
		Staff = "StaffSpot",
		-- where black-market vendors stand (MarketService) and the fuel pumps (VehicleService)
		Vendor = "VendorSpot",
		FuelPump = "FuelPump",
		-- Pinehaven Motors' counter, and the back-lot garage that fits mods (DealershipService)
		Dealer = "DealerCounter",
		ChopShop = "ChopShop",
		-- Dead Reckoning Arms in Slackwater (GunShopService): its counter, and the range behind it: the
		-- box it all happens in, the mats to shoot from (facing down the lane) and the targets
		GunCounter = "GunCounter",
		-- Midnight Body Shop's counter, in Slackwater too (BodyShopService)
		BodyCounter = "BodyCounter",
		RangeArea = "RangeArea",
		RangeLane = "RangeLane",
		RangeTarget = "RangeTarget",
		-- v0.6 the marina and hangar offices that sell boats and planes (DealershipService)
		CraftDealer = "CraftDealer",
		-- v0.7 what can be robbed in Joule Junction (attributes Kind, Venue) and the lamps that
		-- flash when a place's alarm goes off (RobberyService)
		RobSpot = "RobSpot",
		RobAlarm = "RobAlarm",
		-- where the player sits and the detective stands in each interview room
		InterviewSeat = "InterviewSeat",
		InterviewDetective = "InterviewDetective",
		-- the jail in Pinehaven: where inmates stand in the yard, the drain they can escape by,
		-- where an escape comes out, and where the released are let out (JailService)
		JailCell = "JailCell",
		JailEscape = "JailEscape",
		JailOutside = "JailOutside",
		JailRelease = "JailRelease",
		-- the window where anyone can post bail (BailService)
		BailDesk = "BailDesk",
		-- its yard (YardService): where the balls live, the balls themselves, the hoops' rims, the
		-- workout spots (attribute Kind: a Config.Yard.Work key) and the scoreboard
		YardBall = "YardBall",
		YardBallPart = "YardBallPart",
		YardRim = "YardRim",
		YardSpot = "YardSpot",
		YardBoard = "YardBoard",
	},

	-- The guided first job (server: GuideService, JobService; client: GuideController): the one
	-- contract a brand-new player is offered. Short, out from the motel and back; it never scams,
	-- sends no impostor, and the police don't care about it.
	Guide = {
		Pickup = "Parking Lot B",
		Dropoff = "Gas Station",
		Payout = 700,
		-- once they're ChaseAfter studs down the road with it, a rival's car turns up. It can't
		-- catch them, and losing it pays Bonus on top
		ChaseAfter = 90,
		ChaseSpeed = 0.8,
		Bonus = 300,
		Cargo = "Knockoff sneakers",
		Note = "First one's easy. Show us you can drive.",
	},

	-- What anyone can look up about a player (server: PublicStatsService): the search and top 100
	-- in the phone's Ranks app. Don't rename the stores: what's in them would be left behind.
	-- Personal bests (server: BestsService, rules in Shared/Bests): the best time on each route,
	-- by kind of job, from loading the cargo to reaching the collector; the biggest payout, the
	-- longest streak and the fastest escape from a rival chase. A time counts only when the
	-- dropoff never changed on the way and the player finished it themselves. Friends' bests come
	-- from ordered data stores, one per route (StorePrefix plus a hash) and one for each of the
	-- others, read for the friends who have played (cached FriendsSeconds; their times
	-- CacheSeconds). The phone shows the Recent routes the player drove last.
	Bests = {
		Enabled = true,
		StorePrefix = "RouteBest_",
		PayoutStore = "BestPayout",
		StreakStore = "BestStreak",
		EscapeStore = "BestEscape",
		Recent = 5,
		FriendsSeconds = 600,
		CacheSeconds = 120,
	},

	PublicStats = {
		StatsStore = "PublicStats",
		BoardStore = "TopContracts",
		-- how often a player's record is written while they play, if it changed
		PublishSeconds = 300,
		-- the top 100: how many, and how often a server reads it again
		BoardSize = 100,
		BoardSeconds = 120,
		-- how long looked-up stats and usernames are remembered, and the seconds between searches
		CacheSeconds = 120,
		NameSeconds = 600,
		Cooldown = 2,
		-- searches stop while fewer data store reads than this are left: the saves come first
		BudgetReserve = 20,
	},

	-- The first-time tips (server: Tips, Services/TipService): the heat and dirty cash that bring
	-- theirs up, how many contracts before the black market's, the least time between two, how long
	-- an arrest's stays worth showing, and how many contracts make someone from before there were
	-- tips a veteran who doesn't need them.
	Tips = {
		Heat = 15,
		Cash = 1000,
		MarketContracts = 3,
		GapSeconds = 20,
		ArrestSeconds = 60,
		VeteranContracts = 10,
	},

	-- Things worth doing, and what they give (Shared/Feats; server: FeatService)
	Feats = { Enabled = true },

	-- How cars can look (Shared/Looks; server: LooksService). The horn: once every HornCooldown
	-- seconds, heard HornReach studs away
	Looks = { Enabled = true, HornCooldown = 1.5, HornReach = 260 },

	-- Things that happen to the whole server (server: EventService, Events/). Anyone can switch
	-- them off in the phone's Settings: no news, no marks, and no part in them.
	Events = {
		Enabled = true,
		-- one comes every so many seconds, once this many players want them
		Every = { 15 * 60, 25 * 60 },
		MinPlayers = 3,
		-- with too few players when one's due, it waits this long after there are enough
		ShortSeconds = 120,
		-- A valuable crate comes down somewhere. The first one there takes it to any of three
		-- buyers; anyone can take it off them on the way.
		HotDrop = {
			Pay = 20000,
			-- each of the carrier's crew who's within MateDistance at the sale, on top
			MateShare = 0.4,
			MateDistance = 80,
			-- it falls for FallSeconds from FallHeight, and is written off after UnclaimedSeconds on
			-- the ground, or RunSeconds after the first one took it
			FallSeconds = 45,
			FallHeight = 260,
			UnclaimedSeconds = 300,
			RunSeconds = 420,
			GrabSeconds = 1.5,
			-- the police come for the first SwarmSeconds after it lands. Taking it with one within
			-- SwarmReach makes you wanted; otherwise it's GrabHeat
			SwarmSeconds = 60,
			SwarmCars = 3,
			SwarmReach = 160,
			GrabHeat = 15,
			-- a car stopped beside the carrier (Retaliation.CatchDistance and CatchMaxSpeed, like a
			-- rival's) for TakeSeconds takes it; nobody can for SafeSeconds after it changes hands
			TakeSeconds = 4,
			SafeSeconds = 8,
			-- buyers wait by the road, this many seconds' drive from where it lands and this far
			-- apart. Pulling up within SellDistance sells it, unless you're wanted
			Buyers = 3,
			BuyerSeconds = { 35, 110 },
			BuyerSpacing = 450,
			SellDistance = 24,
			SellMaxSpeed = 16,
		},
		-- One district has extra patrols and checkpoints on two of the roads in for Seconds. Jobs
		-- whose quickest way goes through it pay PayShare more.
		Crackdown = {
			Seconds = 600,
			PayShare = 0.25,
			-- the districts it can be (RoadGraph node District), and what they're called
			Districts = {
				{ Id = "Downtown", Name = "Downtown" },
				{ Id = "Industrial", Name = "the Docks" },
				{ Id = "Pinehaven", Name = "Pinehaven" },
				{ Id = "Joule Junction", Name = "Joule Junction" },
			},
			-- patrol cars on top of its usual ones (Police.Beats)
			ExtraPatrols = 3,
			-- how far past its outermost roads the map marks
			Margin = 80,
			Checkpoints = 2,
			-- on roads at least MinRoad long, with a car parked Shoulder off the middle each side
			MinRoad = 95,
			Shoulder = 19,
			-- driving through with cargo (within Reach along the road): over SlowSpeed (studs/s)
			-- they come after you; slower, they look inside SearchChance x the cargo's risk of the
			-- time, up to SearchMax. The same checkpoint leaves you alone for AgainSeconds
			Reach = 14,
			SlowSpeed = 32,
			SearchChance = 0.25,
			SearchMax = 0.5,
			AgainSeconds = 45,
		},
	},

	-- The Rooks: a crew nobody plays, who hold some of the districts to begin with, fight for them,
	-- and run a van of their own now and then (server: TurfService, RookService). They stay home
	-- when more than QuietPlayers are on
	-- Street races (RaceService): a start line on each route, up to Most cars, and cash on it if they
	-- like. Computer-run racers fill the grid up to Fill.
	Races = {
		Enabled = true,
		Most = 8,
		Fill = 4,
		-- how long others have to join, and how long when there's nobody else on
		LobbySeconds = 25,
		AloneSeconds = 6,
		-- how close to the line a car has to be to enter, and to still be there at the off
		Reach = 40,
		StayReach = 140,
		CountSeconds = 4,
		-- how near its middle a gate counts
		GateRadius = 48,
		MaxSeconds = 330,
		-- once somebody's home, how long the rest have
		LateSeconds = 45,
		-- out of the car this long and you're out of the race
		AwaySeconds = 12,
		-- what everyone puts in, by the rank of whoever starts it (dirty cash)
		BuyIn = { courier = 100, runner = 200, hauler = 500, captain = 1000, kingpin = 2000 },
		-- a computer-run racer puts in this many buy-ins, by the same rank (they're keen to race a
		-- Courier), and once you've cleaned them out they won't
		-- race you for money again for RestSeconds
		HouseShare = { courier = 3, runner = 4 / 3, hauler = 4 / 3, captain = 4 / 3, kingpin = 4 / 3 },
		RestSeconds = 240,
		-- with Split or more on the grid, second place gets some of it
		Split = 4,
		Second = 0.3,
		-- what's won is this many times what went in the pot
		PrizeScale = 2,
		-- at night there's more in it (of the pot), and halfway round somebody calls the police
		NightBonus = 0.25,
		NightHeat = 55,
		Racers = {
			Names = { "Dice", "Mako", "Juno", "Slick", "Vega", "Tuck", "Piper", "Bishop" },
			Cars = { "Sedan", "Sedan", "Kestrel" },
			-- how fast each likes to go (studs/s), through corners, and how much they ease off when
			-- they're ahead or push when they're behind
			Speed = { 84, 97 },
			Corner = 36,
			Slack = 0.12,
			SlackDistance = 260,
		},
		-- Points are places on the road (the nearest junction is used); the gates are every junction
		-- on the way. A Loop ends where it began. The first stretch has to be straight for 200 studs.
		Routes = {
			{ Id = "downtown", Name = "Downtown Loop", Where = "Downtown", Loop = true, Points = { Vector3.new(320, 0, 0), Vector3.new(800, 0, 0), Vector3.new(800, 0, -640), Vector3.new(320, 0, -640), Vector3.new(320, 0, -1120), Vector3.new(-480, 0, -1120), Vector3.new(-480, 0, -320), Vector3.new(0, 0, -320), Vector3.new(0, 0, 0) } },
			{ Id = "highway", Name = "The Long Straight", Where = "Highway", Loop = false, Points = { Vector3.new(1600, 0, 380), Vector3.new(1000, 0, 440), Vector3.new(-480, 0, 420), Vector3.new(-1700, 0, 520), Vector3.new(-3300, 0, 300) } },
			{ Id = "docks", Name = "Dockside Ring", Where = "Industrial", Loop = true, Points = { Vector3.new(2450, 0, 250), Vector3.new(3300, 0, 250), Vector3.new(3300, 0, -1150), Vector3.new(2000, 0, -1150), Vector3.new(2000, 0, 250) } },
			{ Id = "joule", Name = "Neon Loop", Where = "Joule Junction", Loop = true, Points = { Vector3.new(-3010, 0, 1400), Vector3.new(-3790, 0, 1400), Vector3.new(-3790, 0, 2180), Vector3.new(-3010, 0, 2180), Vector3.new(-3010, 0, 1920), Vector3.new(-2270, 0, 1930), Vector3.new(-2270, 0, 1800), Vector3.new(-2660, 0, 1800), Vector3.new(-3010, 0, 1790) } },
			{ Id = "back", Name = "Back Roads", Where = "Outskirts", Loop = false, Points = { Vector3.new(-1650, 0, -420), Vector3.new(-1800, 0, -1000), Vector3.new(-2200, 0, -1500), Vector3.new(-1500, 0, -1950), Vector3.new(-1115, 0, -2032), Vector3.new(-800, 0, -2215), Vector3.new(-480, 0, -2190) } },
		},
	},
	-- Stunts (StuntService): marked jumps, drift areas and speed traps. Beating a target pays Pay, once
	-- each; after that they're for your own best and the server's.
	Stunts = {
		Enabled = true,
		Pay = 2000,
		-- a ramp's size, how its strip of track runs before and after it, and how much of gravity is
		-- taken off a car that goes over one (Seconds at most)
		Ramp = { Width = 16, Length = 28, Height = 9.5, Before = 150, After = 170, Track = 24, Float = 0.62, Seconds = 3.2, Kick = 0.42 },
		-- a drift counts past this angle (degrees) and speed, and is banked once it's stopped for Hold
		Drift = { Angle = 13, Speed = 24, Hold = 1.6, Rate = 1.6, Grow = 0.35, MostTimes = 3 },
		Trap = { Reach = 34, MinSpeed = 45 },
		-- Direction is the way it's taken
		Jumps = {
			{ Id = "dune", Name = "Dune Hop", At = Vector3.new(-3640, 0, 720), Direction = Vector3.new(0, 0, 1), Target = 80 },
			{ Id = "coast", Name = "Coast Launch", At = Vector3.new(-1143, 0, 1555), Direction = Vector3.new(-0.871, 0, -0.491), Target = 90 },
			{ Id = "quarry", Name = "Quarry Kick", At = Vector3.new(-1992, 0, -1307), Direction = Vector3.new(0.625, 0, 0.781), Target = 80 },
			{ Id = "fence", Name = "Fence Jumper", At = Vector3.new(-3210, 0, -360), Direction = Vector3.new(0.773, 0, -0.634), Target = 85 },
			{ Id = "dock", Name = "Dockside Flyer", At = Vector3.new(2710, 0, 310), Direction = Vector3.new(-1, 0, 0), Target = 95 },
			{ Id = "timber", Name = "Timber Drop", At = Vector3.new(-1516, 0, -1006), Direction = Vector3.new(0.993, 0, 0.122), Target = 85 },
		},
		-- Pit: lay a round of dirt there
		Drifts = {
			{ Id = "apron", Name = "Westwind Apron", At = Vector3.new(-2650, 0.5, 770), Radius = 62, Pit = false, Target = 900 },
			{ Id = "highway", Name = "Highway Pit", At = Vector3.new(1510, 0, 760), Radius = 64, Pit = true, Target = 1100 },
			{ Id = "docks", Name = "Dockyard Pit", At = Vector3.new(2260, 0, 370), Radius = 64, Pit = true, Target = 1300 },
		},
		-- At is on the road; targets in mph
		Traps = {
			{ Id = "west", Name = "Highway West", At = Vector3.new(-1240, 0, 480), Direction = Vector3.new(-1, 0, 0.086), Target = 68 },
			{ Id = "east", Name = "Highway East", At = Vector3.new(1300, 0, 410), Direction = Vector3.new(1, 0, -0.1), Target = 70 },
			{ Id = "avenue", Name = "First Avenue", At = Vector3.new(480, 0, -400), Direction = Vector3.new(0, 0, -1), Target = 60 },
			{ Id = "neon", Name = "Neon Mile", At = Vector3.new(-3335, 0, 1400), Direction = Vector3.new(-1, 0, 0), Target = 62 },
			{ Id = "dock", Name = "Wharf Road", At = Vector3.new(2675, 0, -700), Direction = Vector3.new(1, 0, 0), Target = 64 },
		},
	},
	Rooks = {
		Enabled = true,
		Id = "npc:rooks",
		Name = "The Rooks",
		Color = Color3.fromRGB(126, 92, 176),
		-- an Avatars kind
		Look = "marlow",
		QuietPlayers = 8,
		Health = 80,
		Accuracy = 0.26,
		Damage = 11,
		Turf = {
			-- the districts they start with (Pvp.Turf.Districts)
			Starts = { "Docks", "Joule", "Downtown" },
			-- how many stand in the ring: Crew, and PerPlayer more for each player after the first,
			-- Most at once. One who's knocked out is replaced after ReturnSeconds, Spares times
			Crew = 2,
			PerPlayer = 1,
			Most = 5,
			Spares = 2,
			ReturnSeconds = 22,
			-- they come for a district a player syndicate holds, at most this often
			AttackSeconds = 15 * 60,
		},
		Convoy = {
			FirstSeconds = 5 * 60,
			Every = { 11 * 60, 17 * 60 },
			Pay = { 21000, 36000 },
			-- how far it drives, how fast, and how long it's out for
			Route = { 2500, 9000 },
			Seconds = 420,
			-- it stops when it's been shot up (its ride's Health), or after this long with a car
			-- against it and nowhere to go
			BoxSeconds = 4,
			StoppedSeconds = 150,
			TellSeconds = 3,
			-- whose it is: one of these at random, never the same twice running. Look is an Avatars
			-- kind, Member what each of them's called; the rest is The Rooks' unless it says
			Crews = {
				{ Id = "rooks", Name = "The Rooks", Member = "Rook", Look = "marlow", Color = Color3.fromRGB(126, 92, 176), Weight = 3 },
				{ Id = "saltline", Name = "Saltline Crew", Member = "Saltliner", Look = "saltline", Color = Color3.fromRGB(64, 170, 180), Weight = 2, Health = 70 },
				-- (hard to put down)
				{ Id = "marlow", Name = "Marlow Family", Member = "Marlow heavy", Look = "marlow", Color = Color3.fromRGB(176, 64, 78), Weight = 2, Health = 110 },
				-- (they hit hard, when they hit)
				{ Id = "ridgeback", Name = "Ridgeback Outfit", Member = "Ridgebacker", Look = "ridgeback", Color = Color3.fromRGB(196, 140, 52), Weight = 2, Accuracy = 0.2, Damage = 16 },
				{ Id = "copperheads", Name = "The Copperheads", Member = "Copperhead", Look = "collector", Color = Color3.fromRGB(208, 102, 58), Weight = 2, Accuracy = 0.3, Damage = 9 },
			},
			-- and what they're moving it in: how many hits it takes, how many get out, how fast it
			-- goes, and what that does to the pay. Escort: a second car behind, with as many more
			-- in it (shot up first, it's left behind)
			Rides = {
				{ Id = "van", Name = "van", Vehicle = "Van", Health = 10, Crew = 2, Speed = 46, Pay = 1, Weight = 4 },
				{ Id = "escort", Name = "van", Vehicle = "Van", Health = 10, Crew = 2, Speed = 46, Pay = 1.4, Weight = 2, Escort = { Vehicle = "Sedan", Health = 6, Crew = 2 } },
				{ Id = "armored", Name = "armored van", Vehicle = "Van", Health = 16, Crew = 3, Speed = 40, Pay = 1.3, Weight = 2, Dark = true },
				{ Id = "runner", Name = "getaway car", Vehicle = "Kestrel", Health = 7, Crew = 2, Speed = 60, Pay = 0.9, Weight = 2 },
			},
			-- whoever takes the load has to have a car this close
			CarReach = 70,
		},
	},

	-- The owner's controls (server: AdminService; the phone's Admin app): whose accounts have them,
	-- and the most they can give out at once.
	Admin = {
		UserIds = { 2067822536 },
		MaxGive = 1_000_000_000,
	},

	Debug = {
		-- spawns a placeholder pickup and dropoff when the map has none, so the loop is testable on an empty baseplate
		SpawnTestPoints = true,
		-- The testers' accounts: they load with at least Amount of both dirty cash and bank money,
		-- to try things out with. In a live server it's paid into the real save once (the save
		-- remembers, Data.bankrollGranted) and is theirs to spend from then on; in Studio, whose
		-- saves start fresh every playtest, they're topped back up every time.
		TestBankroll = {
			Amount = 1_000_000_000,
			UserIds = { 2067822536 },
		},
		-- The testers' accounts (TestBankroll.UserIds) hold at least this rank, so every job size
		-- can be tried. Ranks are never taken away, so in a live server it sticks.
		TesterRank = "kingpin",
	},
}

return Config
