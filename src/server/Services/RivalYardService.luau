--!strict
-- The rivals' yards in Slackwater (Config.RivalYards): the Rooks' keep, the Copperheads' smelter and
-- the Saltline Crew's hall, each with a few armed people in it and a stash worth taking.
--
-- Walk in and they tell you to leave. Stay past WarnSeconds, or hurt one of them, and they shoot, at
-- you and nobody else, until you've been gone CalmSeconds. They never start it with anyone outside
-- their walls: Main Street is neutral. Like the police, they don't shoot at people in cars.
--
-- Shooting in there brings no heat: the police leave Slackwater to itself.
--
-- With all of them down, the stash can be opened: dirty cash for whoever does it, a share on top for
-- the people working with them, and a foothold in Slackwater for their syndicate (TurfService). Then
-- it's empty for RestockSeconds, for everyone here, and for whoever took it wherever they play
-- (Data.yards).
--
-- The guards are only there while somebody's near enough to see them (Combat/Fighters, which needs
-- stepping). The stashes are Models tagged Tags.YardStash (Tools.Slackwater), with a Lid and Loot.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Fighters = require(script.Parent.Parent.Combat.Fighters)
local CombatService = require(script.Parent.CombatService)
local EconomyService = require(script.Parent.EconomyService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local PvpService = require(script.Parent.PvpService)
local ReputationService = require(script.Parent.ReputationService)
local TurfService = require(script.Parent.TurfService)

local CFG = Config.RivalYards
local LID_OPEN = math.rad(105)
local LOOT_SECONDS = 1.6

type Def = typeof(CFG.Yards[1]) & { Syndicate: string? }
type Post = { at: Vector3, guard: Fighters.Fighter?, downUntil: number }
type Stash = { model: Model, at: Vector3, prompt: ProximityPrompt, lid: Model?, lidShut: CFrame?, loot: Model? }
type Yard = {
	def: Def,
	posts: { Post },
	stash: Stash?,
	emptyUntil: number,
	-- when each player was told to leave, and until when they're being shot at
	warned: { [Player]: number },
	hostile: { [Player]: number },
	awake: boolean,
}

local RivalYardService = {}

local notice = Remotes.event("Notice")
local rng = Random.new()
local yards: { Yard } = {}
local folder: Folder
local paused = false

local function money(amount: number): string
	local text = tostring(math.floor(amount)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. (text:gsub("^,", ""))
end

local function living(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, humanoid
	end
	return nil, nil
end

-- People they've no quarrel with: a new player still being shown round, police on duty, anyone locked up.
local function exempt(player: Player): boolean
	return player:GetAttribute("Guide") == "active" or player:GetAttribute("OnDuty") ~= nil or player:GetAttribute("Jailed") == true or player:GetAttribute("Arena") ~= nil
end

local function inside(yard: Yard, at: Vector3): boolean
	local low, high = yard.def.Low, yard.def.High
	return at.X > low.X and at.X < high.X and at.Z > low.Z and at.Z < high.Z and at.Y > low.Y and at.Y < high.Y
end

local function middle(yard: Yard): Vector3
	return (yard.def.Low + yard.def.High) / 2
end

local function standing(yard: Yard): number
	local count = 0
	for _, post in yard.posts do
		count += if post.guard and post.guard.alive then 1 else 0
	end
	return count
end

local function sendGuard(yard: Yard, post: Post)
	local def = yard.def
	post.downUntil = 0
	post.guard = Fighters.make(post.at, CFG.Stray, {
		kind = def.Look,
		name = def.Member,
		color = def.Color,
		health = def.Health,
		accuracy = def.Accuracy,
		damage = def.Damage,
		range = CFG.Range,
		parent = folder,
	})
end

local function sleep(yard: Yard)
	yard.awake = false
	for _, post in yard.posts do
		if post.guard then
			post.guard.alive = false
			post.guard.model:Destroy()
			post.guard = nil
		end
	end
end

-- The lid and what's under it.
local function showStash(yard: Yard, empty: boolean)
	local stash = yard.stash
	if not stash then
		return
	end
	stash.prompt.Enabled = not empty
	stash.model:SetAttribute("Empty", empty)
	-- (it's seen for a moment before it's gone)
	task.delay(if empty then LOOT_SECONDS else 0, function()
		local gone = yard.emptyUntil > 0
		for _, part in if stash.loot then stash.loot:GetDescendants() else {} do
			if part:IsA("BasePart") then
				part.Transparency = if gone then 1 else 0
			end
		end
	end)
	local lid, shut = stash.lid, stash.lidShut
	if lid and shut then
		task.spawn(function()
			for i = 1, 10 do
				local t = if empty then i / 10 else 1 - i / 10
				lid:PivotTo(shut * CFrame.Angles(LID_OPEN * t, 0, 0))
				task.wait(0.03)
			end
		end)
	end
end

local function anger(yard: Yard, player: Player)
	local was = yard.hostile[player]
	yard.hostile[player] = os.clock() + CFG.CalmSeconds
	if not was then
		notice:FireClient(player, "yard", yard.def.Fight)
		Analytics.event(player, "YardFight", 1, { yard.def.Id })
	end
end

local function crewOf(player: Player): { Player }
	local host = PartnerService.hostOf(player)
	if not host then
		return {}
	end
	local list = table.clone(PartnerService.membersOf(host))
	table.insert(list, host)
	local at = table.find(list, player)
	if at then
		table.remove(list, at)
	end
	return list
end

-- Empties a yard's stash into the player's pockets. Returns whether it worked, and why not.
local function open(player: Player, yard: Yard): (boolean, string?)
	local stash, def = yard.stash, yard.def
	local root, humanoid = living(player)
	local data = PlayerDataService.get(player)
	if not stash or not root or not humanoid or not data or humanoid.Sit or humanoid.WalkSpeed <= 0 or exempt(player) then
		return false, "Not right now"
	elseif (root.Position - stash.at).Magnitude > CFG.Reach + 6 then
		return false, "Get closer"
	elseif yard.emptyUntil > os.clock() then
		return false, "It's empty"
	elseif Goals.index(ProgressionService.rank(player).Id) < Goals.index(CFG.Rank) then
		return false, "That's a hauler's job"
	elseif standing(yard) > 0 then
		return false, "Deal with the guards first"
	end
	local yardsAt: { [string]: number } = data.yards
	local wait = (yardsAt[def.Id] or 0) + CFG.RestockSeconds - os.time()
	if wait > 0 then
		return false, `You cleaned {def.Name} out not long ago. Give it {math.ceil(wait / 60)} minutes.`
	end
	local pay = rng:NextInteger(def.Pay[1] // 100, def.Pay[2] // 100) * 100
	if not EconomyService.grant(player, "dirty", pay, "yardStash") then
		return false, "Not right now"
	end
	yardsAt[def.Id] = os.time()
	yard.emptyUntil = os.clock() + CFG.RestockSeconds
	showStash(yard, true)
	notice:FireClient(player, "yardLoot", `{money(pay)} in dirty cash from {def.Stash}.`)
	local share = math.floor(pay * CFG.MateShare / 100) * 100
	for _, mate in crewOf(player) do
		local theirs = living(mate)
		if theirs and (theirs.Position - stash.at).Magnitude <= CFG.MateReach and EconomyService.grant(mate, "dirty", share, "yardStash") then
			notice:FireClient(mate, "yardLoot", `{money(share)} for your part in it.`)
		end
	end
	if def.Syndicate then
		ReputationService.add(player, def.Syndicate, -CFG.RepLoss)
	end
	TurfService.award(player, "Slackwater", CFG.TurfPoints)
	Analytics.event(player, "YardStash", pay, { def.Id })
	return true, nil
end

-- Once in a while: who's come in, who's been told, and which of the guards are back.
local function look(yard: Yard)
	local now = os.clock()
	local center = middle(yard)
	local near, occupied = false, false
	for _, player in Players:GetPlayers() do
		local root = living(player)
		-- (shots in here bring no heat: CombatService)
		local here = root ~= nil and inside(yard, root.Position)
		if here then
			player:SetAttribute("RivalYard", yard.def.Id)
		elseif player:GetAttribute("RivalYard") == yard.def.Id then
			player:SetAttribute("RivalYard", nil)
		end
		if not root then
			-- (knocked out: that's settled)
			yard.warned[player], yard.hostile[player] = nil, nil
			continue
		end
		local away = ((root.Position - center) * Vector3.new(1, 0, 1)).Magnitude
		near = near or away < (if yard.awake then CFG.SleepDistance else CFG.WakeDistance)
		local isIn = here and not exempt(player)
		if isIn then
			occupied = true
			if standing(yard) > 0 then
				local told = yard.warned[player]
				if yard.hostile[player] then
					anger(yard, player)
				elseif not told then
					yard.warned[player] = now
					notice:FireClient(player, "yard", yard.def.Warning)
				elseif now - told >= CFG.WarnSeconds then
					anger(yard, player)
				end
			end
		else
			local calmAt = yard.hostile[player]
			if calmAt and now >= calmAt then
				yard.hostile[player] = nil
			end
			-- (stepping out and straight back in isn't leaving)
			local told = yard.warned[player]
			if told and not yard.hostile[player] and now - told > CFG.WarnSeconds + CFG.CalmSeconds then
				yard.warned[player] = nil
			end
		end
	end
	if yard.emptyUntil > 0 and now >= yard.emptyUntil then
		-- there's something to guard again, whoever's standing about
		yard.emptyUntil = 0
		showStash(yard, false)
		for _, post in yard.posts do
			post.downUntil = 0
		end
		table.clear(yard.warned)
		table.clear(yard.hostile)
		occupied = false
	end
	if not near or paused then
		if yard.awake then
			sleep(yard)
		end
		return
	end
	-- (they come back once the place is quiet, not one at a time into a fight)
	local fighting = next(yard.hostile) ~= nil
	for _, post in yard.posts do
		if not post.guard and now >= post.downUntil and (post.downUntil == 0 or not (occupied or fighting)) then
			sendGuard(yard, post)
		end
	end
	yard.awake = true
end

local function step(yard: Yard, dt: number)
	if not yard.awake then
		return
	end
	local targets = {}
	for player in yard.hostile do
		local root, humanoid = living(player)
		if root and humanoid and not humanoid.SeatPart and not exempt(player) and (inside(yard, root.Position) or not PvpService.isSafe(root.Position)) then
			table.insert(targets, player)
		end
	end
	for _, post in yard.posts do
		local guard = post.guard
		if guard and not Fighters.step(guard, dt, targets) then
			post.guard = nil
			post.downUntil = os.clock() + CFG.ReturnSeconds
		end
	end
end

local function addStash(model: Instance)
	local id = model:GetAttribute("Yard")
	for _, yard in yards do
		if yard.def.Id == id and model:IsA("Model") and not yard.stash then
			local at = model:GetPivot()
			local handle = Instance.new("Part")
			handle.Name = "Handle"
			handle.Size = Vector3.one
			handle.CFrame = at * CFrame.new(0, 2.5, 0)
			handle.Anchored, handle.CanCollide, handle.CanQuery, handle.CanTouch, handle.Transparency = true, false, false, false, 1
			handle.Parent = model
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "OpenStash"
			prompt.ActionText = "Clean it out"
			prompt.ObjectText = yard.def.Stash:gsub("^%l", string.upper)
			prompt.HoldDuration = CFG.Hold
			prompt.MaxActivationDistance = CFG.Reach
			prompt.RequiresLineOfSight = false
			prompt.Parent = handle
			prompt.Triggered:Connect(function(player)
				local ok, why = open(player, yard)
				if not ok then
					notice:FireClient(player, "info", why or "Not right now")
				end
			end)
			local lid, loot = model:FindFirstChild("Lid") :: Model?, model:FindFirstChild("Loot") :: Model?
			yard.stash = { model = model, at = at.Position, prompt = prompt, lid = lid, lidShut = if lid then lid:GetPivot() else nil, loot = loot }
			return
		end
	end
end

function RivalYardService.init()
	folder = Instance.new("Folder")
	folder.Name = "YardGuards"
	folder.Parent = workspace
	for _, def in CFG.Yards do
		local posts: { Post } = {}
		for _, at in def.Posts do
			table.insert(posts, { at = at, guard = nil, downUntil = 0 })
		end
		table.insert(yards, { def = def :: Def, posts = posts, stash = nil, emptyUntil = 0, warned = {}, hostile = {}, awake = false })
	end
	for _, model in CollectionService:GetTagged(Config.Tags.YardStash) do
		if model:IsDescendantOf(workspace) then
			addStash(model)
		end
	end
	CombatService.onFoeHit(function(model, shooter)
		for _, yard in yards do
			for _, post in yard.posts do
				if post.guard and post.guard.model == model then
					anger(yard, shooter)
					return
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for _, yard in yards do
			yard.warned[player], yard.hostile[player] = nil, nil
		end
	end)
	RunService.Heartbeat:Connect(function(dt)
		for _, yard in yards do
			step(yard, dt)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.4)
			for _, yard in yards do
				look(yard)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (see Tools.ServerTestsYards)
---------------------------------------------------------------------------------------------------

function RivalYardService.debugYard(id: string): any
	for _, yard in yards do
		if yard.def.Id == id then
			return yard
		end
	end
	return nil
end

function RivalYardService.debugStanding(id: string): number
	return standing(RivalYardService.debugYard(id))
end

function RivalYardService.debugOpen(player: Player, id: string): (boolean, string?)
	return open(player, RivalYardService.debugYard(id))
end

-- Everything back as it was: guards up, stash full, nobody in trouble.
function RivalYardService.debugReset()
	for _, yard in yards do
		sleep(yard)
		for _, post in yard.posts do
			post.downUntil = 0
		end
		table.clear(yard.warned)
		table.clear(yard.hostile)
		if yard.emptyUntil > 0 then
			yard.emptyUntil = 0
			showStash(yard, false)
		end
	end
end

function RivalYardService.debugPause(on: boolean)
	paused = on
end

return RivalYardService
