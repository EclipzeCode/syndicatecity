--!strict
-- Front businesses in play (rules: Jobs/Fronts; numbers: Config.Fronts; what they look like:
-- Vehicles/FrontProps). A player's car wash, diner or arcade goes up on a free lot when they join and
-- comes down when they leave.
--
-- While its owner's in the server, somebody who isn't on their side can break into the till: it takes
-- a while, the owner's told at once, and whoever's at it can be fought off. In a quiet server The Rooks
-- come round for a cut now and then instead.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Analytics = require(script.Parent.Parent.Analytics)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local PvpRules = require(script.Parent.Parent.Combat.PvpRules)
local Fronts = require(script.Parent.Parent.Jobs.Fronts)
local FrontProps = require(script.Parent.Parent.Vehicles.FrontProps)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local HeatService = require(script.Parent.HeatService)
local OutfitService = require(script.Parent.OutfitService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local PvpService = require(script.Parent.PvpService)

local CFG = Config.Fronts
local BREAK, SHAKE = CFG.Break, CFG.Shakedown
local ACTION_GAP = 0.25

local FrontService = {}

local notice = Remotes.event("Notice")
local update = Remotes.event("Front")
local rng = Random.new()

type Trouble = {
	-- who's at the till (nil: The Rooks)
	thief: Player?,
	-- seconds of work left, and how long they've been away from it; for The Rooks, when they give up
	left: number,
	away: number,
	endsAt: number,
	crew: { Fighters.Fighter },
}
type Lot = {
	index: number,
	owner: Player?,
	since: number,
	built: FrontProps.Built,
	trouble: Trouble?,
	safeUntil: number,
}

local home: Folder
local lots: { Lot } = {}
local lastAction: { [Player]: number } = {}
local thiefAt: { [Player]: number } = {}
local paused = false
local nextShake = os.clock() + SHAKE.Every[1]

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. text:gsub("^,", "")
end

local function frontOf(player: Player): Fronts.Front?
	local data = PlayerDataService.get(player)
	return if data and data.front.kind ~= "" then data.front else nil
end

local function lotOf(player: Player): Lot?
	for _, lot in lots do
		if lot.owner == player then
			return lot
		end
	end
	return nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if character and humanoid and humanoid.Health > 0 then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function distance(player: Player, lot: Lot): number
	local root = rootOf(player)
	return if root then (root.Position - lot.built.door.Position).Magnitude else math.huge
end

local function nameOf(front: Fronts.Front): string
	local kind = Fronts.kind(front.kind)
	return kind.Names[front.name] or kind.Names[1]
end

---------------------------------------------------------------------------------------------------
-- The lots
---------------------------------------------------------------------------------------------------

local setupDoor: (Lot) -> ()

local function setState(lot: Lot)
	local front = lot.owner and frontOf(lot.owner)
	local label = lot.built.state
	if not front or not label then
		return
	end
	local shut = Fronts.isShut(front, os.time())
	label.Text = if shut then "SHUT" else "OPEN"
	label.TextColor3 = if shut then Color3.fromRGB(240, 120, 104) else Color3.fromRGB(140, 230, 150)
end

-- Puts the lot up again as it is now.
local function rebuild(lot: Lot)
	local old = lot.built
	local owner = lot.owner
	lot.built = FrontProps.build(home, lot.index, if owner then frontOf(owner) else nil, if owner then tostring(owner.UserId) else nil)
	if old then
		old.model:Destroy()
	end
	setupDoor(lot)
	setState(lot)
end

local function clearTrouble(lot: Lot)
	local trouble = lot.trouble
	if trouble then
		lot.trouble = nil
		Fighters.clear(trouble.crew)
	end
end

-- Finds the player's business somewhere to stand, if it hasn't.
local function settle(player: Player)
	if not frontOf(player) or lotOf(player) then
		return
	end
	local free = {}
	for _, lot in lots do
		if not lot.owner then
			table.insert(free, lot)
		end
	end
	if #free == 0 then
		return
	end
	local lot = free[rng:NextInteger(1, #free)]
	lot.owner, lot.since, lot.safeUntil = player, os.clock(), 0
	rebuild(lot)
end

local function vacate(player: Player)
	local lot = lotOf(player)
	if not lot then
		return
	end
	clearTrouble(lot)
	lot.owner = nil
	rebuild(lot)
	-- (somebody may have been waiting for one)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			settle(other)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Breaking in
---------------------------------------------------------------------------------------------------

-- The owner and whoever's on their side.
local function friendsOf(owner: Player): { Player }
	local list = { owner }
	for _, group in { OutfitService.members(owner), PartnerService.membersOf(owner) } do
		for _, player in group do
			if not table.find(list, player) then
				table.insert(list, player)
			end
		end
	end
	return list
end

local function tellTrouble(lot: Lot, trouble: Trouble?, text: string?)
	local owner = lot.owner
	if not owner then
		return
	end
	local front = frontOf(owner)
	for _, player in friendsOf(owner) do
		update:FireClient(player, "trouble", if trouble and front then {
			name = if player == owner then nameOf(front) else `{owner.DisplayName}'s place`,
			position = lot.built.door.Position,
			rooks = trouble.thief == nil,
			endsAt = workspace:GetServerTimeNow() + (if trouble.thief then trouble.left else trouble.endsAt - os.clock()),
		} else nil, text)
	end
end

local function endBreak(lot: Lot, won: boolean, why: string?)
	local trouble, owner = lot.trouble, lot.owner
	if not trouble then
		return
	end
	clearTrouble(lot)
	lot.safeUntil = os.clock() + BREAK.Again
	local thief = trouble.thief
	local front = owner and frontOf(owner)
	if thief then
		update:FireClient(thief, "break", nil)
	end
	if not owner or not front then
		return
	end
	if won and thief then
		local loot = Fronts.breakLoot(front)
		front.till -= loot
		EconomyService.grant(thief, "dirty", loot, "frontBreak")
		HeatService.add(thief, BREAK.Heat)
		FeatService.count(thief, "shakedown")
		Analytics.event(thief, "FrontBroken", loot, { front.kind })
		notice:FireClient(thief, "frontLoot", `{money(loot)} out of {owner.DisplayName}'s till. They know it was you.`)
		tellTrouble(lot, nil, `{thief.DisplayName} got away with {money(loot)} from the till.`)
	elseif won then
		local loot = math.min(SHAKE.Most, math.floor(front.till * SHAKE.Share))
		front.till -= loot
		Analytics.event(owner, "FrontShaken", loot, { front.kind })
		tellTrouble(lot, nil, `The Rooks took {money(loot)} from the till.`)
	else
		if thief then
			notice:FireClient(thief, "info", why or "You left the till.")
		else
			EconomyService.grant(owner, "dirty", SHAKE.Reward, "frontDefend")
		end
		if distance(owner, lot) < 90 then
			FeatService.count(owner, "doorstep")
		end
		tellTrouble(lot, nil, if thief then "They've gone. The till's safe." else `The Rooks left empty-handed, and dropped {money(SHAKE.Reward)}.`)
	end
end

-- Whether `thief` can break into the till here: nil if so, or why not.
function FrontService.canBreak(thief: Player, lot: Lot): string?
	local owner = lot.owner
	local front = owner and frontOf(owner)
	local now = os.clock()
	if not owner or not front then
		return "Nobody's home"
	elseif owner == thief or table.find(friendsOf(owner), thief) then
		return "They're on your side"
	elseif lot.trouble then
		return "Somebody's at it already"
	elseif thief:GetAttribute("OnDuty") then
		return "Not on a police shift"
	elseif PvpRules.rankIndex(ProgressionService.rank(thief).Id) < PvpRules.rankIndex(BREAK.Rank) then
		return "That's for runners and up"
	elseif HeatService.isWanted(thief) then
		return "Lose the police first"
	elseif Fronts.isShut(front, os.time()) then
		return "It's shut. There's nobody in."
	elseif owner:GetAttribute("Jailed") or owner:GetAttribute("Arena") or owner:GetAttribute("Heist") then
		return "Its owner's tied up. Come back when they can fight for it."
	elseif now - lot.since < BREAK.OwnerSeconds or now < lot.safeUntil then
		return "They're keeping an eye on it. Try again later."
	elseif now < (thiefAt[thief] or -math.huge) then
		return "Lie low for a few minutes first"
	elseif front.till < BREAK.MinTill then
		return "There's hardly anything in there"
	elseif distance(thief, lot) > CFG.Reach then
		return "Get to the door"
	end
	return nil
end

local function startBreak(thief: Player, lot: Lot): (boolean, string?)
	local why = FrontService.canBreak(thief, lot)
	local owner = lot.owner
	local front = owner and frontOf(owner)
	if why or not owner or not front then
		return false, why
	end
	thiefAt[thief] = os.clock() + BREAK.ThiefAgain
	local trouble: Trouble = { thief = thief, left = Fronts.breakSeconds(front), away = 0, endsAt = 0, crew = {} }
	lot.trouble = trouble
	-- (whoever starts it can be fought off: they're fair game from here on)
	PvpService.provoke(thief, owner)
	if front.up.doorman then
		local spot = lot.built.door.CFrame * CFrame.new(5, 0, -4)
		table.insert(trouble.crew, Fighters.make(spot.Position, 8, {
			kind = "any",
			name = "Doorman",
			health = BREAK.Doorman.Health,
			parent = workspace,
			accuracy = BREAK.Doorman.Accuracy,
			damage = BREAK.Doorman.Damage,
		}))
	end
	update:FireClient(thief, "break", { left = trouble.left, name = nameOf(front) })
	tellTrouble(lot, trouble, `{thief.DisplayName} is breaking into the till!`)
	return true, nil
end

local function startShake(lot: Lot): boolean
	local owner = lot.owner
	local front = owner and frontOf(owner)
	if not owner or not front or lot.trouble or Fronts.isShut(front, os.time()) then
		return false
	end
	local trouble: Trouble = { thief = nil, left = 0, away = 0, endsAt = os.clock() + SHAKE.Seconds, crew = {} }
	-- (a doorman's already seen to one of them)
	for i = 1, SHAKE.Crew - (if front.up.doorman then 1 else 0) do
		local spot = lot.built.door.CFrame * CFrame.new(i * 7 - 10, 0, -7)
		table.insert(trouble.crew, Fighters.make(spot.Position, 9, {
			kind = Config.Rooks.Look,
			name = "Rook",
			health = Config.Rooks.Health,
			parent = workspace,
			accuracy = Config.Rooks.Accuracy,
			damage = Config.Rooks.Damage,
		}))
	end
	lot.trouble = trouble
	tellTrouble(lot, trouble, "The Rooks are at your place, and they want a cut. See them off!")
	return true
end

local function stepTrouble(lot: Lot, trouble: Trouble, dt: number)
	local thief, owner = trouble.thief, lot.owner
	if not owner or not frontOf(owner) then
		clearTrouble(lot)
		return
	end
	if thief then
		local targets = if rootOf(thief) and distance(thief, lot) < 70 then { thief } else {}
		for _, fighter in trouble.crew do
			Fighters.step(fighter, dt, targets)
		end
		local humanoid = thief.Character and thief.Character:FindFirstChildOfClass("Humanoid")
		if thief.Parent ~= Players or thief:GetAttribute("Jailed") or not rootOf(thief) then
			endBreak(lot, false, "They got you off the till.")
			return
		end
		if distance(thief, lot) > BREAK.Reach or (humanoid and humanoid.SeatPart) then
			trouble.away += dt
			if trouble.away >= BREAK.AwaySeconds then
				endBreak(lot, false)
			end
			return
		end
		trouble.away = 0
		trouble.left -= dt
		if trouble.left <= 0 then
			endBreak(lot, true)
		end
		return
	end
	-- (The Rooks only shoot at people who've come to see them off)
	local targets = {}
	for _, player in friendsOf(owner) do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if rootOf(player) and humanoid and not humanoid.SeatPart and distance(player, lot) < 70 then
			table.insert(targets, player)
		end
	end
	for _, fighter in trouble.crew do
		Fighters.step(fighter, dt, targets)
	end
	if Fighters.standing(trouble.crew) == 0 then
		endBreak(lot, false)
	elseif os.clock() >= trouble.endsAt then
		endBreak(lot, true)
	end
end

local function maybeShake()
	if os.clock() < nextShake then
		return
	end
	nextShake = os.clock() + rng:NextNumber(SHAKE.Every[1], SHAKE.Every[2])
	if not Config.Rooks.Enabled or #Players:GetPlayers() > Config.Rooks.QuietPlayers then
		return
	end
	local options = {}
	for _, lot in lots do
		local owner = lot.owner
		local front = owner and frontOf(owner)
		if owner and front and front.till >= SHAKE.MinTill and os.clock() - lot.since > BREAK.OwnerSeconds and os.clock() >= lot.safeUntil
			and not owner:GetAttribute("Jailed") and not owner:GetAttribute("Heist") and not owner:GetAttribute("Arena") and not owner:GetAttribute("HasCargo") and not owner:GetAttribute("Racing") then
			table.insert(options, lot)
		end
	end
	if #options > 0 then
		startShake(options[rng:NextInteger(1, #options)])
	end
end

---------------------------------------------------------------------------------------------------
-- What the owner can do
---------------------------------------------------------------------------------------------------

local function near(player: Player): Lot?
	local lot = lotOf(player)
	return if lot and distance(player, lot) <= CFG.Reach then lot else nil
end

type Action = (Player, any) -> (boolean, string?)
local ACTIONS: { [string]: Action } = {}

function ACTIONS.buy(player, id)
	local data = PlayerDataService.get(player)
	local kind = Fronts.kind(id)
	if not data or not kind then
		return false, "Bad request"
	elseif data.front.kind ~= "" then
		return false, "Sell the one you have first"
	elseif not Unlocks.allows(ProgressionService.rank(player).Id, kind.Rank) then
		return false, Unlocks.why(ProgressionService.rank(player).Id, kind.Rank)
	elseif not EconomyService.spend(player, "clean", kind.Price, "frontBuy") then
		return false, `You need {money(kind.Price)} in the bank`
	end
	data.front = Fronts.new()
	data.front.kind = id
	data.front.at = os.time()
	Analytics.event(player, "FrontBought", kind.Price, { id })
	settle(player)
	return true, nil
end

function ACTIONS.sell(player)
	local data = PlayerDataService.get(player)
	local front = frontOf(player)
	local lot = lotOf(player)
	if not data or not front then
		return false, "You don't have one"
	elseif lot and lot.trouble then
		return false, "Not with somebody at the till"
	elseif front.till > 0 then
		return false, "Let the till run out first"
	end
	local price = Fronts.sellPrice(front)
	data.front = Fronts.new()
	EconomyService.grant(player, "clean", price, "frontSell")
	vacate(player)
	return true, nil
end

function ACTIONS.till(player, amount)
	local front = frontOf(player)
	if not front then
		return false, "You don't have a business"
	elseif typeof(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < CFG.MinDrop or amount > 1e9 then
		return false, `Put in at least {money(CFG.MinDrop)}`
	elseif not near(player) then
		return false, "Bring the cash to the door"
	elseif HeatService.isWanted(player) then
		return false, "Not with the police after you"
	elseif Fronts.isShut(front, os.time()) then
		return false, "The tax inspector has it shut"
	end
	local value = math.min(amount, Fronts.kind(front.kind).Till - front.till)
	if value <= 0 then
		return false, "The till is full"
	elseif not EconomyService.spend(player, "dirty", value, "front") then
		return false, "You don't have that much cash"
	end
	front.till += value
	Analytics.event(player, "FrontFilled", value, { front.kind })
	return true, nil
end

function ACTIONS.collect(player)
	local front = frontOf(player)
	if not front or not near(player) then
		return false, "Pick it up at the door"
	end
	local amount = math.floor(front.takings)
	if amount <= 0 then
		return false, "Nothing yet"
	end
	front.takings = 0
	EconomyService.grant(player, "clean", amount, "frontTakings")
	notice:FireClient(player, "frontPay", `{money(amount)} from customers.`)
	return true, nil
end

function ACTIONS.pace(player, pace)
	local front = frontOf(player)
	if not front or typeof(pace) ~= "string" or not (CFG.Paces :: any)[pace] then
		return false, "Bad request"
	end
	front.pace = pace
	return true, nil
end

function ACTIONS.upgrade(player, id)
	local front, upgrade = frontOf(player), Fronts.upgrade(id)
	if not front or not upgrade then
		return false, "Bad request"
	elseif front.up[id] then
		return false, "You have that"
	end
	local price = Fronts.upgradePrice(front.kind, id)
	if not EconomyService.spend(player, "clean", price, "frontUpgrade") then
		return false, `You need {money(price)} in the bank`
	end
	front.up[id] = true
	Analytics.event(player, "FrontUpgrade", price, { id })
	return true, nil
end

-- (looks change the building, so not while there's a fight at it)
local function redo(player: Player)
	local lot = lotOf(player)
	if lot then
		rebuild(lot)
	end
end

local function busy(player: Player): boolean
	local lot = lotOf(player)
	return lot ~= nil and lot.trouble ~= nil
end

function ACTIONS.decor(player, id)
	local front, thing = frontOf(player), Fronts.decor(id)
	if not front or not thing then
		return false, "Bad request"
	elseif busy(player) then
		return false, "Not with trouble at the door"
	elseif front.decor[id] == nil then
		if not EconomyService.spend(player, "clean", thing.Price, "frontDecor") then
			return false, `You need {money(thing.Price)} in the bank`
		end
		front.decor[id] = true
	else
		front.decor[id] = not front.decor[id]
	end
	redo(player)
	return true, nil
end

local function color(field: "paint" | "sign"): Action
	return function(player, index)
		local front = frontOf(player)
		if not front or typeof(index) ~= "number" or not CFG.Colors[index] then
			return false, "Bad request"
		elseif busy(player) then
			return false, "Not with trouble at the door"
		elseif (front :: any)[field] == index then
			return true, nil
		elseif not EconomyService.spend(player, "clean", CFG.PaintPrice, "frontDecor") then
			return false, `You need {money(CFG.PaintPrice)} in the bank`
		end
		(front :: any)[field] = index
		redo(player)
		return true, nil
	end
end
ACTIONS.paint = color("paint")
ACTIONS.sign = color("sign")

function ACTIONS.name(player)
	local front = frontOf(player)
	if not front or busy(player) then
		return false, "Not right now"
	end
	front.name = front.name % #Fronts.kind(front.kind).Names + 1
	redo(player)
	return true, nil
end

function FrontService.act(player: Player, action: unknown, arg: any): (boolean, string?)
	local run = if typeof(action) == "string" then ACTIONS[action] else nil
	if not run or not CFG.Enabled then
		return false, "Bad request"
	elseif not PlayerDataService.get(player) then
		return false, "Still loading your save"
	elseif player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	return run(player, arg)
end

function FrontService.view(player: Player): any
	local data = PlayerDataService.get(player)
	if not data or not CFG.Enabled then
		return nil
	end
	local free = 0
	for _, lot in lots do
		free += if lot.owner then 0 else 1
	end
	local front = frontOf(player)
	if not front then
		return { free = free }
	end
	local lot = lotOf(player)
	local now = os.time()
	return {
		free = free,
		mine = {
			kind = front.kind,
			name = nameOf(front),
			where = if lot then CFG.Lots[lot.index].Name else nil,
			position = if lot then lot.built.door.Position else nil,
			near = near(player) ~= nil,
			till = front.till,
			takings = math.floor(front.takings),
			perMinute = Fronts.perMinute(front),
			takingsPerMinute = Fronts.takingsPerMinute(front),
			pace = front.pace,
			notice = front.notice,
			shut = math.max(0, front.shutUntil - now),
			up = front.up,
			decor = front.decor,
			paint = front.paint,
			sign = front.sign,
			style = Fronts.style(front),
			sells = Fronts.sellPrice(front),
			trouble = lot ~= nil and lot.trouble ~= nil,
		},
	}
end

---------------------------------------------------------------------------------------------------

function setupDoor(lot: Lot)
	local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
	local door = lot.built.door
	local owner = lot.owner
	CollectionService:AddTag(door, "FrontDoor")
	if not owner then
		PropKit.prompt(door, "Lease", "Look into it", "Business for lease", { reach = 14 })
		return
	end
	PropKit.prompt(door, "Manage", "Run the place", "Your business", { reach = 12 })
	local break_ = PropKit.prompt(door, "Break", "Break into the till", `{owner.DisplayName}'s place`, { reach = 10, hold = 1.5 })
	break_.Triggered:Connect(function(player)
		if player == lot.owner then
			return
		end
		local ok, why = startBreak(player, lot)
		if not ok then
			notice:FireClient(player, "info", why or "Not right now")
		end
	end)
end

local function runFront(player: Player, front: Fronts.Front, seconds: number, share: number?): number
	local clean, audited, lost = Fronts.run(front, seconds, os.time(), share)
	if clean > 0 then
		EconomyService.grant(player, "clean", clean, "front")
		FeatService.count(player, "laundered", clean)
	end
	if audited then
		Analytics.event(player, "FrontAudit", lost, { front.kind })
		notice:FireClient(player, "frontAudit", `The tax inspector has shut {nameOf(front)} for {CFG.AuditSeconds // 60} minutes{if lost > 0 then ` and taken {money(lost)}` else ""}. Slow down next time.`)
	end
	return clean
end

local function step(dt: number)
	for _, player in Players:GetPlayers() do
		local front = frontOf(player)
		if front then
			front.at = os.time()
			local was = Fronts.isShut(front, os.time())
			runFront(player, front, dt)
			local lot = lotOf(player)
			if lot and (was ~= Fronts.isShut(front, os.time()) or lot.built.state and (lot.built.state.Text == "SHUT") ~= was) then
				setState(lot)
			end
		end
	end
	maybeShake()
end

function FrontService.init()
	Remotes.func("GetFront").OnServerInvoke = function(player: Player)
		return FrontService.view(player)
	end
	Remotes.func("FrontAction").OnServerInvoke = function(player: Player, action: unknown, arg: any)
		local now = os.clock()
		if now - (lastAction[player] or -math.huge) < ACTION_GAP then
			return false, "Slow down"
		end
		lastAction[player] = now
		return FrontService.act(player, action, arg)
	end
	if not CFG.Enabled then
		return
	end
	home = Instance.new("Folder")
	home.Name = "Fronts"
	home.Parent = workspace
	for index in CFG.Lots do
		local lot: Lot = { index = index, owner = nil, since = 0, built = FrontProps.build(home, index), trouble = nil, safeUntil = 0 }
		lots[index] = lot
		setupDoor(lot)
	end
	PlayerDataService.onLoaded(function(player, data)
		local front = data.front
		if front.kind == "" then
			return
		elseif not Fronts.kind(front.kind) then
			data.front = Fronts.new()
			return
		end
		settle(player)
		local away = if front.at > 0 then math.clamp(os.time() - front.at, 0, CFG.OfflineHours * 3600) else 0
		front.at = os.time()
		task.wait(9)
		if PlayerDataService.get(player) == data and not paused and away > 60 then
			-- (nobody runs it flat out with the boss away)
			local pace = front.pace
			front.pace = "steady"
			local clean = runFront(player, front, away, CFG.OfflineShare)
			front.pace = pace
			if clean > 0 then
				notice:FireClient(player, "frontPay", `{nameOf(front)} put {money(clean)} in the bank while you were away.`)
			end
		end
	end)
	PlayerDataService.onLeft(function(player)
		for _, lot in lots do
			if lot.trouble and lot.trouble.thief == player then
				endBreak(lot, false)
			end
		end
		vacate(player)
		lastAction[player], thiefAt[player] = nil, nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		for _, lot in lots do
			if lot.trouble then
				stepTrouble(lot, lot.trouble, dt)
			end
		end
	end)
	task.spawn(function()
		while true do
			local waited = task.wait(CFG.TickSeconds)
			if not paused then
				step(waited)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsFronts)
---------------------------------------------------------------------------------------------------

function FrontService.debugPause(on: boolean)
	paused = on
end

function FrontService.debugLot(player: Player): any
	return lotOf(player)
end

function FrontService.debugLots(): { any }
	return lots
end

-- As if the owner had been here a while and nobody had been round.
function FrontService.debugReady(player: Player)
	local lot = lotOf(player)
	if lot then
		lot.since, lot.safeUntil = -math.huge, 0
	end
	thiefAt[player] = nil
end

function FrontService.debugShake(player: Player): boolean
	local lot = lotOf(player)
	return lot ~= nil and startShake(lot)
end

function FrontService.debugBreak(thief: Player, owner: Player): (boolean, string?)
	local lot = lotOf(owner)
	if not lot then
		return false, "no lot"
	end
	return startBreak(thief, lot)
end

function FrontService.debugStep(seconds: number)
	step(seconds)
end

-- Puts the player's business back as `front` (nil: none).
function FrontService.debugSet(player: Player, front: Fronts.Front?)
	local data = PlayerDataService.get(player)
	if data then
		vacate(player)
		data.front = front or Fronts.new()
		settle(player)
	end
end

return FrontService
