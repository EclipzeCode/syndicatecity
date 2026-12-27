--!strict
-- Single place that defines every remote. The server creates them; clients wait for them.
-- Treat every remote like a public API endpoint: the server validates all arguments.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FUNCTIONS = {
	"GetContracts", -- () -> { Contract }
	"AcceptContract", -- (contractId: string) -> (ok: boolean, err: string?)
	"CancelContract", -- () -> (ok: boolean, err: string?)  drop the job you're on
	"AnswerContact", -- (choice: number) -> { ok: boolean, line: string, done: boolean }?  pickup contact dialogue
	"HandOverCargo", -- (units: number) -> boolean  at the dropoff: hand the collector that many units (keep the rest)
	"HandoverAction", -- (action: "ask" | "refuse") -> { line, kind, close }?  ask the collector for the word, or turn them away
	-- v0.4 retaliation (server: RetaliationService): what each syndicate holds against you, and paying off a bounty
	"GetGrudges", -- () -> { GrudgeView }
	"SettleBounty", -- (syndicateId: string) -> (ok: boolean, err: string?)
	-- the black market (server: MarketService)
	"GetMarket", -- () -> MarketView
	"BuyItem", -- (itemId: string, quantity: number?, maxTotal: number?) -> (ok: boolean, err: string?)
	"UseItem", -- (itemId: string) -> (ok: boolean, err: string?)
	"SellGoods", -- (goodId: string, variant: "clean" | "hot", quantity: number?) -> (ok: boolean, result: SaleResult | string)
	-- the bank and the dealership (server: BankService, DealershipService)
	"GetBank", -- () -> BankView
	"Deposit", -- (amount: number) -> (ok: boolean, result: DepositResult | string)
	"Withdraw", -- (amount: number) -> (ok: boolean, err: string?)  clean money out as cash on you (v0.6)
	"Wire", -- (userId: number, amount: number) -> (ok: boolean, err: string?)  clean money to someone in the server
	"AnswerOffer", -- (accept: boolean) -> (ok: boolean, err: string?)  a rival buyer's offer for the load (SurpriseService)
	-- jobs with a friend (server: PartnerService)
	"InvitePartner", -- (userId: number) -> (ok: boolean, err: string?)  ask someone close by along on your job
	"AnswerInvite", -- (accept: boolean) -> (ok: boolean, err: string?)
	"LeavePartner", -- () -> boolean  either of the two ends it
	"CollectStreak", -- () -> (ok: boolean, result: number | string)  the hot streak's pot, at the bank or your crash pad (StreakService)
	"GetDealer", -- () -> DealerView
	"BuyCar", -- (carType: string) -> (ok: boolean, err: string?)
	"GetLooks", -- () -> LooksView (LooksService: which looks are theirs and what their cars have on)
	"SetLook", -- (carType: string, look id, price: number?) -> ok, why not (buys it first if it isn't theirs)
	-- the body shop (server: BodyShopService)
	"BodyLook", -- (vehicleType: string, look id, price: number?) -> ok, why not (buys it first if it isn't theirs)
	"BodyPaint", -- (index: number, vehicleType: string) -> (ok: boolean, err: string?)
	"SetPlate", -- (vehicleType: string, text: string, price: number?) -> (ok: boolean, err: string?)
	"BuyPaint", -- (index: number, carType: string) -> (ok: boolean, err: string?)
	"BuyMod", -- (carType: string, mod: string) -> (ok: boolean, err: string?)  at the back-lot garage
	-- the gun shop (server: GunShopService); a gun is a Shared/Weapons id
	"GetGuns", -- () -> GunShopView
	"BuyGun", -- (gun: string, price: number) -> (ok: boolean, err: string?)
	"SetFinish", -- (gun: string, finish: string, price: number?) -> (ok: boolean, err: string?)  buys it first if it isn't theirs
	"CarryGun", -- (gun: string, on: boolean) -> (ok: boolean, err: string?)  takes one of theirs along, or puts it away (anywhere)
	"TryGun", -- (gun: string) -> (ok: boolean, err: string?)  onto the range behind the shop with one on loan
	"RepairCraft", -- (vehicleType: string) -> (ok: boolean, err: string?)  at a boat or plane office (v0.6)
	"TakeOutCraft", -- (vehicleType: string) -> (ok: boolean, err: string?)  from the office you stand at (v0.6)
	"KioskTakeOut", -- (carType: string) -> (ok: boolean, err: string?)  a car you own, at the parking lot's kiosk (v0.10)
	-- a bent cop on the inside (server: InsiderService)
	"GetInsider", -- () -> InsiderView
	"HireInsider", -- () -> (ok: boolean, err: string?)
	"KillLead", -- (leadId: string) -> (ok: boolean, result: "gone" | "caught" | string)
	-- the phone's settings (server: SettingsService)
	"GetPhoneSettings", -- () -> PhoneStyles.Settings
	"SetPhoneSetting", -- (key: string, value: any) -> boolean
	-- the interview room (server: InterrogationService)
	"Interrogate", -- (action: "choose" | "answer" | "done", value: string) -> InterrogationView?
	-- the jail (server: JailService): the view, or taking the syndicate's breakout offer
	"Jail", -- (action: "view" | "breakout", how: "fee" | "debt" | "decline") -> JailView? | (ok: boolean, err: string?)
	-- bail (server: BailService): who's inside and what it costs, or paying it
	"Bail", -- ("view") -> BailView | ("pay", userId, "own" | "syndicate", most: number) -> (ok: boolean, err: string?)
	-- v0.4 M5 (server: CrewService): the crash pad, perks and lieutenant positions, and acting on them
	"GetCrew", -- () -> CrewView
	"CrewAction", -- ("rent", placeId, "clean" | "dirty") | ("accept" | "decline", syndicateId) | ("quit") -> (ok: boolean, err: string?)
	-- hideouts, stashes and the front business (server: HideoutService)
	"GetHideouts", -- () -> HideoutsView
	-- player syndicates (server: OutfitService)
	"GetOutfit", -- () -> OutfitView
	"OutfitAction", -- (action: string, a: any, b: any) -> (ok: boolean, err: string?)
	"HideoutAction", -- (action: string, arg: any, extra: any) -> (ok: boolean, err: string?)
	-- public stats (server: PublicStatsService): looking up anyone who's played, and the top 100
	"FindPlayer", -- (query: string | number) -> PlayerLookup  an exact username, or a user id
	"GetTopPlayers", -- () -> BoardView
	-- the owner's controls (server: AdminService)
	"GetAdmin", -- () -> { players: { AdminRow } }?  nil for anyone who isn't an admin
	"AdminAction", -- ("rank", userId, rankId) | ("money", userId, amount, "clean" | "dirty") -> (ok: boolean, err: string?)
	-- other players (server: RivalsService): prices, convoys, turf and the arena, for the phone
	"GetRivals", -- () -> RivalsView
	"RivalsAction", -- ("convoy") | ("arena", mode) | ("leave") -> (ok: boolean, err: string?)
	"GetIdeas", -- () -> { Idea }  good things to do next, best first (IdeasService)
	"Patrol", -- ("end" or "view") -> on a shift?  signing off with the police (PatrolService)
	"GetStory", -- () -> { story, hands, ducks, book }  for the Tales app and the Crew app (StoryService, TaleBook)
	"StoryAnswer", -- (index) -> what they say next, or false  answers whoever you're talking to (0: walks off)
	"TalePuzzleAnswer", -- (row) -> whether it was the right line of the page (Story/TaleSteps)
	"StoryAction", -- ("resume", mission id?) | ("pause") | ("track", tale id or "") -> ok, why?
	"HandAction", -- ("call") | ("pick", who) -> ok, why?  the hands you've hired (HandService)
	"SideAnswer", -- (id, accept, alt?) -> taken?  a yes-or-no card from SideService
	"SideAction", -- ("route", id) | ("prep", id) -> ok, why?  from the phone (RouteService, CasinoService)
	"GetRoutes", -- () -> { { id, trips, locked? } }  (RouteService)
	"TrainAct", -- ("jump", car) | ("cut") -> ok, why?  (TrainService)
	"GetDucks", -- () -> { [number as text]: true }?  the ducks you've found (DuckService)
	"TakeDuck", -- (index) -> how many that makes, or nil
	"GetFront", -- () -> { free, mine? }  your business and the lots left (FrontService)
	"FrontAction", -- (action, arg) -> (ok: boolean, err: string?)
	"GetHangout", -- () -> { bests, records, cars }  the Backlot: your bests, the best here today, cars at the meet (HangoutService)
	"GetStreet", -- () -> StreetView  races and stunts: your best and the server's (RaceService, StuntService)
	"RaceAction", -- ("enter", routeId, paid: boolean) | ("leave") -> (ok: boolean, err: string?)
	"GetFeats", -- -> FeatView? (FeatService: how far along each feat is, the title worn, the one pinned)
	"WearTitle", -- (feat id, "" for none) -> ok, why not
	"PinFeat", -- (feat id, "" for none) -> ok, why not
	"GetBests", -- () -> BestsCard (BestsService)
	"AnswerHeist", -- (accept: boolean) -> (ok: boolean, err: string?)  the host's answer to a heist call (HeistService)
	"PlanHeist", -- (action: "vehicle" | "route" | "help" | "role" | "spikes", value: string?) -> (ok: boolean, err: string?)  the heist's plan and roles (HeistService)
	-- v0.4 M5 Fixer perk (server: JobService): hand a board contract to an NPC crew for a cut
	"BrokerContract", -- (contractId: string) -> (ok: boolean, err: string?)
}

local EVENTS = {
	"ContractUpdated", -- server -> client: (status: JobStatus, contract: Contract?, details: ContractDetails?)
	"BuyerOffer", -- server -> client: (offer: BuyerOffer?) a rival wants the load (nil: it's off the table)
	"PartnerUpdate", -- server -> client: (update: PartnerUpdate) invites and news about a partner
	"HeistUpdate", -- server -> client: (update: HeistUpdate) a heist call, and how the crew's heist is going
	"EventUpdate", -- server -> client: (view: EventView) what the server event is up to (EventService)
	"RunUpdated", -- server -> client: (run: RunView?) the cargo's state and the bonuses still on (nil: no run)
	"Notice", -- server -> client: (kind: string, text: string) big center-screen banner
	"FireWeapon", -- client -> server: (target: Vector3)
	"ReloadWeapon", -- client -> server: ()
	"Scope", -- client -> server: (on: boolean) aiming down whatever gun's in hand (through its scope, if it has one), or not
	"Gadget", -- client -> server: ("spikes" | "emp") the driver lets one go; server -> client: ("flat" | "stalled", car) (GadgetService)
	-- server -> all clients: (origin: Vector3, hit: Vector3, hitCharacter: boolean, shooter: Model?, hitKind: "car"?, car: Model?,
	-- pellets: { { hit, person, car? } }?) for a shotgun, everywhere it went (the first is `hit`)
	"ShotFired",
	-- server -> client: (target: Model, at: Vector3, amount: number, down: boolean, kind: "person" | "car") your hit, and what it did
	"HitLanded",
	"Swung", -- server -> all clients: (who: Model, hit: Vector3?) a stun baton (and where it landed, if it did) or a throw
	"Horn", -- client -> server: () the driver sounds it; server -> client: (car) one nearby
	-- server -> client: ("open", { route, buyIn, host, startsAt }) | ("grid", RaceView) | ("place", { place, of, gate }) |
	-- ("done", { place, of, tenths, best, prize }) | ("over", why?) (RaceService)
	"PatrolUpdate",
	"Emote", -- client -> server: (id, "" to stop) a dance or a hand signal (EmoteService)
	"Radio", -- client -> server: (station id, "" for off) whatever car they're in (RadioService)
	-- client -> server: ("shoot", angle, power) | ("leave"); server -> client: ("state", view?) | ("shot", shot) (PoolService)
	"Pool",
	-- client -> server: ("throw", x, y) | ("score", n) | ("again") | ("stop"); server -> client: (game, info) |
	-- ("dart", info) | ("over", info) | ("stop") (ArcadeService)
	"Arcade",
	-- server -> client: ("break", { left, name }?) you're at somebody's till; ("trouble", { name, position,
	-- rooks, endsAt }?, text?) somebody's at yours (FrontService)
	"Front",
	"Meet", -- server -> client: (the vote that's on?); client -> server: (userId) a vote (MeetService)
	"RaceUpdate",
	"StoryUpdate", -- server -> client: (view?) what the mission wants now, and where; nil when it's over or on hold (StoryService)
	"SceneStart", -- server -> client: ({ key, id, places, owner, options }) play a cutscene (SceneService)
	"SceneDone", -- client -> server: (key, answer?) it's over
	"SceneOver", -- server -> client: () whoever's story it is has answered
	"TaleTitle", -- server -> client: ({ number, name, line, color }) a chapter's title card
	"TalePuzzle", -- server -> client: ({ title, ask, rows, round, of } or nil) a page to pick a line from
	"TaleSay", -- server -> client: (name, text, color) a line said on the way, over the game
	"TaleCall", -- server -> client: ({ tale, name, color, line, at, who }) somebody rings about a story (TaleBook)
	"TalesChanged", -- server -> client: () something's moved on in a tale
	"TaleClue", -- server -> client: ({ tale, clue }) a clue found
	"SideUpdate", -- server -> client: (group, view?) what to do now for the train, the casino or somebody at the roadside (SideService)
	"SideAsk", -- server -> client: (id, ask?) a yes-or-no card (SideService)
	"RouteRide", -- server -> client: ({ name, line, color, seconds }) going through a smuggling route (RouteService)
	"StoryTalk", -- server -> client: ({ npc, name, caption, color, line, options }) somebody in the story starts talking
	"StuntUpdate", -- server -> client: (score: number?) the drift going on, or that it's over (StuntService)
	"FeatDone", -- server -> client: ({ id, name, reward, title? }) a feat finished (FeatService)
	"HuntUpdate", -- server -> client: (hunt: HuntView) someone worth going after: a price on their head, or a convoy (HuntService)
	"TurfUpdate", -- server -> client: ("map", { TurfZone }) | ("fight", TurfFight?) (TurfService)
	"ArenaUpdate", -- server -> client: (match: ArenaView?) the match they're in (ArenaService)
	"PvpUpdate", -- server -> client: ("blocked", why) | ("hurt", from: Vector3, name) | ("hit", down: boolean) (PvpService)
	"CharacterAction", -- server -> all clients: (character: Model, action: string, info: table) see ActionController
	"ToggleHeadlights", -- client -> server: () driver flips their car's headlights
	"ContactDialogue", -- server -> client: ("open", { contact, line, options }) | ("close", reason: string?)
	"CloseContact", -- client -> server: () the player closed the contact dialogue
	"NpcSay", -- server -> client: (npc: Model?, line: string, speaker: string) a one-off line shown over an NPC's head
	"VendorGone", -- server -> client: (npc: Model, spot: BasePart, seconds: number) a vendor who ran off with the player's money; hidden for them that long
	-- server -> client: ("open", HandoverView) | ("beat", { kind, line }) | ("close") the dropoff handover (v0.4)
	"CollectorDialogue",
	"ScannerUpdate", -- server -> scanner owners: ({ { position: Vector3, state: string } }) patrol cars for the GPS
	"FillUp", -- client -> server: () the driver starts or stops filling up, in a fuel zone (Shared/FuelZones)
	"Boost", -- client -> server: () the driver hits the boost (a car with the mod)
	"DropCargo", -- client -> server: () a Kingpin lets their plane's crate go over the drop zone (v0.4)
	"Interrogation", -- server -> client: (view: InterrogationView?) the interview starts, moves on, or ends (nil)
	"Tip", -- server -> client: ({ title, body, app: string?, appName: string? }) a first-time tip (TipService)
	"SkipGuide", -- client -> server: () the player skips the guided first job (GuideService)
	-- server -> client: ("ball", part?) | ("work", { kind, reps, of }?) | ("reward", { off, text, jailed }); client ->
	-- server: ("aim", on) | ("shoot", power, look) | ("drop") | ("rep", onBeat) | ("stop") the jail's yard (YardService)
	"Yard",
	"ClientReady", -- client -> server: () every controller has started (the player's ClientReady attribute; the tests check it)
	"BailAsk", -- server -> client: (ask: { userId, name, price, … } | { userId, out }) someone in your syndicate went in, or got out
	"MatesUpdate", -- server -> client: ({ Mate }) where your syndicate and your partners are (MatesService)
	"JailUpdate", -- server -> client: (view: JailView?) in jail (with a breakout offer, when one's made), or out (nil)
}

local folder: Instance
if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in FUNCTIONS do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
	end
	for _, name in EVENTS do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes")
end

local Remotes = {}

function Remotes.func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

function Remotes.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
