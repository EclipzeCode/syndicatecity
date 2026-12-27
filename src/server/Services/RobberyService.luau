--!strict
-- v0.7 Robberies: what can be robbed in Joule Junction. MapBuilder (Tools.JouleJunction) tags the
-- cases, safes, cash drawers, deposit boxes and paintings Config.Tags.RobSpot, each with a Kind
-- (a key of Config.Robbery.Kinds) and the Venue it's in. Holding the prompt out takes what's
-- inside: dirty cash, or stolen goods the police are looking for (the fence buys them). Then the
-- spot stays empty for its Restock time, for everyone.
--
-- Robbing a place is loud: heat straight away, the venue's alarm (parts tagged RobAlarm) for
-- AlarmSeconds, witnesses (the staff, drivers outside) and the cameras (CameraService looks for
-- LastRobbery). Get arrested within SeizeSeconds and the police take back what's left of the haul.
--
-- v0.10 Or quiet (Config.Robbery.Quiet): cut a venue's alarm at its security box first, and the
-- robbery takes longer but pays more, brings less heat and isn't on camera, unless the staff hit
-- the panic button. How they react is rolled the first time a venue's robbed in a while.
--
-- The client only holds a prompt down; the time it was held, the distance and everything the
-- player gets are decided here.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Analytics = require(script.Parent.Parent.Analytics)
local Goods = require(script.Parent.Parent.Market.Goods)
local EconomyService = require(script.Parent.EconomyService)
local GoodsService = require(script.Parent.GoodsService)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local WitnessService = require(script.Parent.WitnessService)

local ROBBERY = Config.Robbery
local QUIET = ROBBERY.Quiet
local DOOR_OPEN = math.rad(105)
-- how long what's behind a door is seen once it's open, before it's gone
local LOOT_SECONDS = 0.7
local ALARM_DIM = Color3.fromRGB(110, 30, 30)
local ALARM_LIT = Color3.fromRGB(255, 50, 50)

type Kind = {
	Action: string,
	Object: string,
	Hold: number,
	Heat: number,
	Restock: number,
	Cash: { number }?,
	Goods: { string }?,
	Count: { number }?,
}

type Spot = {
	part: BasePart,
	kind: string,
	def: Kind,
	venue: string,
	prompt: ProximityPrompt,
	-- what's on show, and how see-through each piece is when it's there
	loot: { [BasePart]: number },
	door: BasePart?,
	doorClosed: CFrame?,
	emptyUntil: number,
	-- player -> os.clock() when they started holding the prompt
	holding: { [Player]: number },
}

type Haul = { at: number, cash: number, goods: { [string]: number } }

local RobberyService = {}

local spots: { Spot } = {}
local hauls: { [Player]: { Haul } } = {}
-- venue -> os.clock() when its alarm stops
local alarms: { [string]: number } = {}
-- venue -> os.clock() when its cut alarm comes back; and when its staff last reacted
local quietUntil: { [string]: number } = {}
local reactedAt: { [string]: number } = {}
-- (Studio tests: the reaction the next robbery gets)
local forcedReaction: string? = nil
local rng = Random.new()
local notice = Remotes.event("Notice")

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

-- The door turns on its left edge (its local -X side).
local function swing(spot: Spot, open: boolean)
	local door, closed = spot.door, spot.doorClosed
	if not door or not closed then
		return
	end
	local hinge = CFrame.new(-door.Size.X / 2, 0, 0)
	local target = if open then closed * hinge * CFrame.Angles(0, DOOR_OPEN, 0) * hinge:Inverse() else closed
	local info = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, child in door:GetChildren() do
		if child:IsA("BasePart") then
			-- (what's on the door goes with it)
			local offset = child:GetAttribute("DoorOffset")
			if typeof(offset) ~= "CFrame" then
				offset = door.CFrame:ToObjectSpace(child.CFrame)
				child:SetAttribute("DoorOffset", offset)
			end
			TweenService:Create(child, info, { CFrame = target * (offset :: CFrame) }):Play()
		end
	end
	TweenService:Create(door, info, { CFrame = target }):Play()
end

local function setEmpty(spot: Spot, empty: boolean)
	local function show()
		for piece, transparency in spot.loot do
			piece.Transparency = if empty then 1 else transparency
		end
	end
	if empty and spot.door then
		task.delay(LOOT_SECONDS, function()
			if spot.part:GetAttribute("Empty") then
				show()
			end
		end)
	else
		show()
	end
	swing(spot, empty)
	spot.prompt.Enabled = not empty
	spot.part:SetAttribute("Empty", empty)
end

local function soundAlarm(venue: string)
	local now = os.clock()
	local ringing = alarms[venue] ~= nil
	alarms[venue] = now + ROBBERY.AlarmSeconds
	if ringing then
		return
	end
	local lamps: { BasePart } = {}
	for _, lamp in CollectionService:GetTagged(Config.Tags.RobAlarm) do
		if lamp:IsA("BasePart") and lamp:GetAttribute("Venue") == venue then
			table.insert(lamps, lamp)
		end
	end
	task.spawn(function()
		local sound = if lamps[1] then Sounds.make("Alarm", lamps[1]) else nil
		if sound then
			sound.PlaybackSpeed = 1.5
			sound:Play()
		end
		local lit = false
		while (alarms[venue] or 0) > os.clock() do
			lit = not lit
			for _, lamp in lamps do
				lamp.Color = if lit then ALARM_LIT else ALARM_DIM
				lamp.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
				local light = lamp:FindFirstChildOfClass("PointLight")
				if light then
					light.Enabled = lit
				end
			end
			task.wait(0.4)
		end
		alarms[venue] = nil
		for _, lamp in lamps do
			lamp.Color = ALARM_DIM
			lamp.Material = Enum.Material.SmoothPlastic
			local light = lamp:FindFirstChildOfClass("PointLight")
			if light then
				light.Enabled = false
			end
		end
		if sound then
			sound:Destroy()
		end
	end)
end

-- What's inside, rolled fresh each time: cash to the nearest $10, or goods.
local function roll(def: Kind): (number, string?, number)
	if def.Cash then
		return math.floor(rng:NextInteger(def.Cash[1], def.Cash[2]) / 10 + 0.5) * 10, nil, 0
	end
	local ids = def.Goods or { "watch" }
	local count = def.Count or { 1, 1 }
	return 0, ids[rng:NextInteger(1, #ids)], rng:NextInteger(count[1], count[2])
end

local function spotOf(part: Instance): Spot?
	for _, spot in spots do
		if spot.part == part then
			return spot
		end
	end
	return nil
end

-- Empties the spot into the player's pockets. Returns whether it worked, and why not.
local function rob(player: Player, spot: Spot): (boolean, string?)
	local now = os.clock()
	if spot.emptyUntil > now then
		return false, "empty"
	end
	local root = rootOf(player)
	if not root or not PlayerDataService.get(player) then
		return false, "not now"
	end
	-- (a player being arrested can't move: WalkSpeed 0)
	local humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid") :: Humanoid
	if player:GetAttribute("Jailed") == true or humanoid.Sit or humanoid.WalkSpeed <= 0 then
		return false, "not now"
	end
	if (root.Position - spot.part.Position).Magnitude > ROBBERY.Reach + spot.part.Size.Magnitude / 2 then
		return false, "too far"
	end
	local quiet = (quietUntil[spot.venue] or 0) > now
	local cash, goodId, count = roll(spot.def)
	if quiet then
		cash = math.floor(cash * QUIET.CashFactor / 10 + 0.5) * 10
	end
	local haul: Haul = { at = now, cash = 0, goods = {} }
	local text
	if goodId then
		local good = Goods.get(goodId)
		local key = Goods.key(goodId, "hot")
		if not good or not GoodsService.add(player, key, count) then
			return false, "not now"
		end
		haul.goods[key] = count
		text = `{if count > 1 then `{count}x ` else ""}{good.name}, and it's hot. The fence buys it.`
	else
		if not EconomyService.grant(player, "dirty", cash, "robbery") then
			return false, "not now"
		end
		haul.cash = cash
		text = `${cash} in dirty cash from {spot.venue}.`
	end
	spot.emptyUntil = now + spot.def.Restock
	setEmpty(spot, true)
	hauls[player] = hauls[player] or {}
	table.insert(hauls[player], haul)

	notice:FireClient(player, "robbed", text)
	-- the staff, the first time in a while
	local reaction = nil
	if forcedReaction then
		reaction = forcedReaction
		forcedReaction = nil
	elseif now - (reactedAt[spot.venue] or -math.huge) > QUIET.ReactionSeconds then
		for _, pad in CollectionService:GetTagged(Config.Tags.Staff) do
			if pad:IsA("BasePart") and (pad.Position - spot.part.Position).Magnitude < QUIET.StaffReach then
				reaction = "calm"
				local r = rng:NextNumber()
				for name, odds in QUIET.Reactions do
					r -= odds
					if r <= 0 then
						reaction = name
						break
					end
				end
				break
			end
		end
		if reaction then
			reactedAt[spot.venue] = now
		end
	end
	if reaction == "panic" and quiet then
		quiet = false
		quietUntil[spot.venue] = nil
		for _, other in spots do
			if other.venue == spot.venue then
				other.prompt.HoldDuration = other.def.Hold
			end
		end
		notice:FireClient(player, "alarm", "The staff hit a panic button. The alarm's going.")
	elseif reaction == "flee" then
		notice:FireClient(player, "alarm", "Someone ran out the back to call it in.")
		HeatService.add(player, QUIET.FleeHeat)
	elseif reaction == "calm" then
		notice:FireClient(player, "robbed", "The staff keep their hands where you can see them.")
	end
	if quiet then
		Sounds.play("CrashBuilding", spot.part, 0.2, 1.7)
		HeatService.add(player, math.ceil(spot.def.Heat * QUIET.HeatFactor))
	else
		player:SetAttribute("LastRobbery", workspace:GetServerTimeNow())
		if not alarms[spot.venue] and reaction ~= "panic" then
			notice:FireClient(player, "alarm", `The alarm's going at {spot.venue}. Get out of there.`)
		end
		soundAlarm(spot.venue)
		Sounds.play("CrashBuilding", spot.part, 0.5, 1.7)
		HeatService.add(player, spot.def.Heat)
	end
	WitnessService.saw(player, "robbery", root.Position)
	Analytics.event(player, "Robbery", if goodId then (Goods.get(goodId) :: Goods.Good).value * count else cash, { spot.kind, spot.venue, if quiet then "quiet" else "alarm" })
	return true, nil
end

-- An arrest soon after: whatever's still on them from the last SeizeSeconds goes back.
local function seize(player: Player)
	local list = hauls[player]
	hauls[player] = nil
	if not list then
		return
	end
	local now = os.clock()
	local took = false
	for _, haul in list do
		if now - haul.at <= ROBBERY.SeizeSeconds then
			if haul.cash > 0 then
				took = EconomyService.take(player, "dirty", haul.cash, "robberySeized") > 0 or took
			end
			for key, n in haul.goods do
				took = GoodsService.take(player, key, n) > 0 or took
			end
		end
	end
	if took then
		notice:FireClient(player, "alarm", "The police took back what you stole.")
	end
end

local function addSpot(part: BasePart)
	local kind = part:GetAttribute("Kind")
	local def = typeof(kind) == "string" and (ROBBERY.Kinds :: any)[kind] :: Kind?
	if not def or typeof(kind) ~= "string" then
		warn(`RobberyService: {part:GetFullName()} has no kind in Config.Robbery.Kinds`)
		return
	end
	local venue = (part:GetAttribute("Venue") :: string?) or "the store"
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RobPrompt"
	prompt.ActionText = def.Action
	prompt.ObjectText = def.Object
	prompt.HoldDuration = def.Hold
	prompt.MaxActivationDistance = ROBBERY.Reach
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	local spot: Spot = {
		part = part,
		kind = kind,
		def = def,
		venue = venue,
		prompt = prompt,
		loot = {},
		door = nil,
		doorClosed = nil,
		emptyUntil = 0,
		holding = {},
	}
	for _, child in part:GetChildren() do
		if child:IsA("BasePart") then
			if child.Name == "Loot" then
				spot.loot[child] = child.Transparency
			elseif child.Name == "Door" then
				spot.door = child
				spot.doorClosed = child.CFrame
			end
		end
	end
	table.insert(spots, spot)

	prompt.PromptButtonHoldBegan:Connect(function(player)
		spot.holding[player] = os.clock()
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		-- (Triggered may come after this: leave it a moment)
		task.delay(0.5, function()
			local began = spot.holding[player]
			if began and os.clock() - began > def.Hold + 0.5 then
				spot.holding[player] = nil
			end
		end)
	end)
	prompt.Triggered:Connect(function(player)
		local began = spot.holding[player]
		spot.holding[player] = nil
		-- a prompt that fires sooner than it can be held out isn't a person holding it
		if began and os.clock() - began >= prompt.HoldDuration * 0.85 then
			rob(player, spot)
		end
	end)
end

-- Sets every spot in the venue to its quiet or its normal hold.
local function setQuietHolds(venue: string, quiet: boolean)
	for _, spot in spots do
		if spot.venue == venue then
			spot.prompt.HoldDuration = spot.def.Hold * (if quiet then QUIET.HoldFactor else 1)
		end
	end
end

-- Cuts the venue's alarm, if it isn't going already. Returns whether it worked, and why not.
local function cut(player: Player, venue: string, box: BasePart?): (boolean, string?)
	local now = os.clock()
	if (alarms[venue] or 0) > now then
		return false, "The alarm's already going."
	end
	local root = rootOf(player)
	if not root or player:GetAttribute("Jailed") == true then
		return false, "not now"
	end
	if box and (root.Position - box.Position).Magnitude > ROBBERY.Reach + 4 then
		return false, "too far"
	end
	quietUntil[venue] = now + QUIET.Seconds
	setQuietHolds(venue, true)
	notice:FireClient(player, "robbed", `Alarm and cameras cut at {venue}. {QUIET.Seconds} seconds before someone notices.`)
	task.delay(QUIET.Seconds, function()
		if (quietUntil[venue] or 0) <= os.clock() then
			quietUntil[venue] = nil
			setQuietHolds(venue, false)
		end
	end)
	return true, nil
end

-- (the casino's glass front stands this much further out than anything a ray hits)
local BOX_OUT: { [string]: number } = { ["Golden Volt Casino"] = 4.6 }

-- A security box by each venue's alarm (the first lamp of each).
local function addSecurityBoxes()
	local done = {}
	for _, lamp in CollectionService:GetTagged(Config.Tags.RobAlarm) do
		local venue = lamp:GetAttribute("Venue")
		if not lamp:IsA("BasePart") or typeof(venue) ~= "string" or done[venue] or not lamp:IsDescendantOf(workspace) then
			continue
		end
		done[venue] = true
		-- a utility cabinet standing outside, its back to the front of the building. (The modeled
		-- facades stand proud of the walls the lamps are on, so look for the real front.)
		local out = lamp.CFrame.LookVector
		local reach = 12
		local ground = workspace:Raycast(lamp.Position + out * reach, Vector3.new(0, -40, 0))
		local floorY = if ground then ground.Position.Y else lamp.Position.Y - 10
		local from = Vector3.new(lamp.Position.X, floorY + 2, lamp.Position.Z) + out * reach
		local facade = workspace:Raycast(from, -out * reach)
		local back = if facade then facade.Position else from - out * (reach - 1)
		local box = Instance.new("Part")
		box.Name = "SecurityBox"
		box.Anchored = true
		box.Size = Vector3.new(2.6, 4.2, 1.4)
		box.CFrame = CFrame.lookAlong(Vector3.new(back.X, floorY + 2.1, back.Z) + out * (0.9 + (BOX_OUT[venue] or 0)), out)
		box.Color = Color3.fromRGB(150, 154, 160)
		box.Material = Enum.Material.SmoothPlastic
		local panel = Instance.new("Part")
		panel.Name = "SecurityPanel"
		panel.Anchored = true
		panel.CanCollide = false
		panel.CastShadow = false
		panel.Size = Vector3.new(2, 1, 0.1)
		panel.CFrame = box.CFrame * CFrame.new(0, 1.2, -0.75)
		panel.Color = Color3.fromRGB(240, 190, 50)
		panel.Material = Enum.Material.SmoothPlastic
		panel.Parent = box
		box:SetAttribute("Venue", venue)
		box.Parent = lamp.Parent
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "CutPrompt"
		prompt.ActionText = "Cut the alarm"
		prompt.ObjectText = "Security box"
		prompt.HoldDuration = QUIET.CutHold
		prompt.MaxActivationDistance = ROBBERY.Reach
		prompt.RequiresLineOfSight = false
		prompt.Parent = box
		local holding: { [Player]: number } = {}
		prompt.PromptButtonHoldBegan:Connect(function(player)
			holding[player] = os.clock()
		end)
		prompt.Triggered:Connect(function(player)
			local began = holding[player]
			holding[player] = nil
			if began and os.clock() - began >= QUIET.CutHold * 0.85 then
				local ok, why = cut(player, venue, box)
				if not ok and why and why ~= "not now" and why ~= "too far" then
					notice:FireClient(player, "alarm", why)
				end
			end
		end)
	end
end

function RobberyService.init()
	for _, part in CollectionService:GetTagged(Config.Tags.RobSpot) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			addSpot(part)
		end
	end
	addSecurityBoxes()
	PoliceService.onBust(seize)
	PlayerDataService.onLeft(function(player)
		hauls[player] = nil
		for _, spot in spots do
			spot.holding[player] = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for _, spot in spots do
				if spot.emptyUntil > 0 and spot.emptyUntil <= now then
					spot.emptyUntil = 0
					setEmpty(spot, false)
				end
			end
		end
	end)
end

-- Studio test hooks: every spot, robbing one without the hold, an arrest's seizure, and
-- restocking everything.
function RobberyService.debugSpots(): { { part: BasePart, kind: string, venue: string, empty: boolean, loot: number } }
	local list = {}
	for _, spot in spots do
		local loot = 0
		for _ in spot.loot do
			loot += 1
		end
		table.insert(list, { part = spot.part, kind = spot.kind, venue = spot.venue, empty = spot.emptyUntil > os.clock(), loot = loot })
	end
	return list
end

function RobberyService.debugRob(player: Player, part: BasePart): (boolean, string?)
	local spot = spotOf(part)
	if not spot then
		return false, "no spot"
	end
	return rob(player, spot)
end

function RobberyService.debugSeize(player: Player)
	seize(player)
end

function RobberyService.debugAlarm(venue: string): boolean
	return (alarms[venue] or 0) > os.clock()
end

-- v0.10 hooks: cutting a venue's alarm without the hold, whether it's quiet, the reaction the next
-- robbery gets, and a spot's current hold
function RobberyService.debugCut(player: Player, venue: string): (boolean, string?)
	return cut(player, venue, nil)
end

function RobberyService.debugQuiet(venue: string): boolean
	return (quietUntil[venue] or 0) > os.clock()
end

function RobberyService.debugReaction(reaction: string?)
	forcedReaction = reaction
end

function RobberyService.debugHold(part: BasePart): number?
	local spot = spotOf(part)
	return spot and spot.prompt.HoldDuration
end

function RobberyService.debugReset(player: Player)
	hauls[player] = nil
	for venue in alarms do
		alarms[venue] = 0
	end
	player:SetAttribute("LastRobbery", nil)
	for venue in quietUntil do
		quietUntil[venue] = nil
		setQuietHolds(venue, false)
	end
	table.clear(reactedAt)
	forcedReaction = nil
	for _, spot in spots do
		if spot.emptyUntil > 0 then
			spot.emptyUntil = 0
			setEmpty(spot, false)
		end
	end
end

return RobberyService
