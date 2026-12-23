--!strict
-- Counts the feats (Shared/Feats), hands out what they give, and looks after the title a player
-- wears and the feat they've pinned.
--
-- It mostly listens: to job updates (JobService.onStatus) and to what everything else already logs
-- (Analytics.onEvent), so the rest of the game doesn't have to know about feats. What a player had
-- done before there were any counts too, as far as the save remembers it (contracts, rank, best
-- streak, cars and hideouts).
--
-- For the client: the attributes Title (shown after the rank) and PinnedFeat ("Not a Scratch 3/10"),
-- and the "FeatDone" event.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local JobService = require(script.Parent.JobService)
local PartnerService = require(script.Parent.PartnerService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PvpService = require(script.Parent.PvpService)
local VehicleService = require(script.Parent.VehicleService)
local WorldService = require(script.Parent.WorldService)

-- losing the police only counts if they were after you for a while
local CHASE_SECONDS = 8
-- a landing: this long in the air first, then down and nearly stopped
local FLIGHT_SECONDS = 12
local LANDED_SPEED = 25

local FeatService = {}

local doneEvent = Remotes.event("FeatDone")
local listeners: { (Player, Feats.Feat) -> () } = {}

-- since when they've been wanted, and when they were last arrested or bought off a cop (os.clock())
local wantedSince: { [Player]: number } = {}
local letOff: { [Player]: number } = {}
-- how long the plane they're flying has been up
local flying: { [Player]: number } = {}

local function stateOf(player: Player): Feats.State?
	local data = PlayerDataService.get(player)
	return if data then data.feats else nil
end

local function mirror(player: Player)
	local state = stateOf(player)
	if not state then
		return
	end
	player:SetAttribute("Title", if state.title ~= "" then state.title else nil)
	local pinned = Feats.get(state.pinned)
	player:SetAttribute("PinnedFeat", if pinned then `{pinned.name} · {Feats.progress(state, pinned.id)}/{pinned.goal}` else nil)
end

-- Moves a feat on to `value`, if that's further than it was.
function FeatService.reach(player: Player, id: string, value: number)
	local state = stateOf(player)
	local feat = Feats.get(id)
	if not state or not feat or not Config.Feats.Enabled then
		return
	end
	local finished = Feats.reach(state, id, value, os.time())
	mirror(player)
	if finished then
		doneEvent:FireClient(player, { name = feat.name, reward = feat.reward.name, title = feat.reward.title, id = id })
		Analytics.event(player, "Feat", 1, { id })
		for _, listener in listeners do
			task.spawn(listener, player, feat)
		end
	end
end

function FeatService.count(player: Player, id: string, amount: number?)
	local state = stateOf(player)
	if state then
		FeatService.reach(player, id, Feats.progress(state, id) + (amount or 1))
	end
end

function FeatService.isDone(player: Player, id: string): boolean
	local state = stateOf(player)
	return state ~= nil and Feats.isDone(state, id)
end

-- Runs `listener` when a player finishes a feat.
function FeatService.onDone(listener: (Player, Feats.Feat) -> ())
	table.insert(listeners, listener)
end

-- What can be told from the save: true whenever it's looked at.
local function catchUp(player: Player)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	FeatService.reach(player, "contracts", data.contractsDone)
	FeatService.reach(player, "streak", math.max(data.bests.streak, data.streak.count))
	FeatService.reach(player, "kingpin", if data.rank == "kingpin" then 1 else 0)
	local cars, places = 0, 0
	for id, tuning in Config.Vehicles.Types :: any do
		if tuning.Class == "supercar" and data.cars[id] then
			cars += 1
		end
	end
	for _, id in Config.Hideouts.Order do
		if data.hideouts.owned[id] then
			places += 1
		end
	end
	FeatService.reach(player, "supercars", cars)
	FeatService.reach(player, "hideouts", places)
end

---------------------------------------------------------------------------------------------------
-- What counts
---------------------------------------------------------------------------------------------------

local function onJob(player: Player, status: string, contract: Types.Contract?, details: Types.ContractDetails?)
	if status ~= "delivered" or not contract then
		return
	end
	for _, bonus in (details and details.bonuses) or {} do
		FeatService.count(player, bonus)
		if bonus == "smooth" and contract.trait == "fragile" then
			FeatService.count(player, "fragile")
		end
	end
	if JobKinds.of(contract.kind).Id == "boat" then
		FeatService.count(player, "boat")
	end
	if RunRules.isOdd(contract.trait) then
		FeatService.count(player, "odd")
	end
	if contract.stolen then
		FeatService.count(player, "robber")
	elseif contract.highRisk then
		FeatService.count(player, "risky")
	end
	-- the host and everyone along
	local crew = PartnerService.membersOf(player)
	table.insert(crew, player)
	for _, member in crew do
		if #crew >= Config.Partners.CrewSize then
			FeatService.count(member, "crew")
		end
		if contract.heist then
			FeatService.count(member, "heist")
			FeatService.count(member, "heists")
		end
	end
	if details and details.partnerBonus then
		FeatService.count(player, "partner")
	end
	catchUp(player)
end

local EVENTS: { [string]: (Player, number, { string }) -> () } = {
	PartnerPaid = function(player, _, fields)
		if fields[1] == "paid" then
			FeatService.count(player, "partner")
		end
	end,
	JailEscape = function(player, _, fields)
		if fields[1] == "out" then
			FeatService.count(player, "drain")
		elseif fields[1] == "tunnel" then
			FeatService.count(player, "tunnel")
		end
	end,
	YardBasket = function(player, worth)
		if worth == 3 then
			FeatService.count(player, "yard")
		end
	end,
	Surprise = function(player, _, fields)
		if fields[1] == "chase" and (fields[2] == "escaped" or fields[2] == "disabled" or fields[2] == "safe") then
			FeatService.count(player, "rivals")
		end
	end,
	Robbery = function(player, _, fields)
		if fields[3] == "quiet" then
			FeatService.count(player, "quiet")
		end
	end,
	CargoRobbed = function(player, _, fields)
		if fields[1] == "back" then
			FeatService.count(player, "takeback")
		end
	end,
	Arrest = function(player)
		letOff[player] = os.clock()
	end,
	Bribe = function(player, _, fields)
		if fields[1] == "taken" then
			letOff[player] = os.clock()
		end
	end,
	PriceOver = function(player, _, fields)
		if fields[1] == "survived" then
			FeatService.count(player, "marked")
		end
	end,
	TurfTaken = function(player)
		FeatService.count(player, "turf")
	end,
	ConvoyEscort = function(player)
		FeatService.count(player, "escort")
	end,
	ArenaMatch = function(player, _, fields)
		if fields[2] == "won" then
			FeatService.count(player, "arena")
		end
	end,
	HideoutBought = catchUp,
	CarBought = catchUp,
	promoted = catchUp,
}

-- Nobody's looking for them any more: whether they shook them off themselves.
local function onWanted(player: Player)
	if player:GetAttribute("Wanted") == true then
		wantedSince[player] = wantedSince[player] or os.clock()
		return
	end
	local since = wantedSince[player]
	wantedSince[player] = nil
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not since or os.clock() - since < CHASE_SECONDS or not humanoid or humanoid.Health <= 0 then
		return
	end
	-- (an arrest clears it as well, and is logged a moment later)
	task.delay(1, function()
		if player.Parent == Players and os.clock() - (letOff[player] or -math.huge) > 4 and not player:GetAttribute("Jailed") then
			FeatService.count(player, "evade")
		end
	end)
end

local function watchPlane(player: Player, dt: number)
	local craft = VehicleService.getOccupiedCar(player)
	local chassis = craft and craft.PrimaryPart
	if not craft or not chassis or craft:GetAttribute("VehicleType") ~= "Plane" or VehicleService.getDriver(craft) ~= player then
		flying[player] = nil
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { craft, player.Character :: Instance }
	local ground = workspace:Raycast(chassis.Position, Vector3.new(0, -16, 0), params)
	if not ground then
		flying[player] = (flying[player] or 0) + dt
	elseif chassis.AssemblyLinearVelocity.Magnitude < LANDED_SPEED then
		if (flying[player] or 0) >= FLIGHT_SECONDS and ground.Material ~= Enum.Material.Water and WorldService.isNight() then
			FeatService.count(player, "nightflight")
		end
		flying[player] = nil
	end
end

---------------------------------------------------------------------------------------------------
-- The phone
---------------------------------------------------------------------------------------------------

export type FeatView = { progress: { [string]: number }, done: { [string]: boolean }, title: string, pinned: string }

function FeatService.view(player: Player): FeatView?
	local state = stateOf(player)
	if not state then
		return nil
	end
	catchUp(player)
	local view: FeatView = { progress = {}, done = {}, title = state.title, pinned = state.pinned }
	for _, feat in Feats.List do
		view.progress[feat.id] = Feats.progress(state, feat.id)
		view.done[feat.id] = Feats.isDone(state, feat.id)
	end
	return view
end

-- Wears the title a feat gave ("" for none).
function FeatService.wear(player: Player, id: unknown): (boolean, string?)
	local state = stateOf(player)
	if not state then
		return false, "Still loading your save"
	end
	if id == "" then
		state.title = ""
	else
		local feat = Feats.get(id)
		if not feat or not feat.reward.title then
			return false, "That's not a title"
		elseif not Feats.isDone(state, feat.id) then
			return false, "You haven't earned that one"
		end
		state.title = feat.reward.title :: string
	end
	mirror(player)
	return true, nil
end

-- Keeps one feat on screen between jobs ("" for none).
function FeatService.pin(player: Player, id: unknown): (boolean, string?)
	local state = stateOf(player)
	if not state then
		return false, "Still loading your save"
	end
	if id ~= "" then
		local feat = Feats.get(id)
		if not feat then
			return false, "No such feat"
		elseif Feats.isDone(state, feat.id) then
			return false, "You've done that one"
		end
	end
	state.pinned = id :: string
	mirror(player)
	return true, nil
end

function FeatService.init()
	if not Config.Feats.Enabled then
		return
	end
	JobService.onStatus(onJob)
	Analytics.onEvent(function(player, name, value, fields)
		local handler = EVENTS[name]
		if handler then
			handler(player, value, fields)
		end
	end)
	PvpService.onKnockout(function(attacker, _, _, fair)
		if fair then
			FeatService.count(attacker, "knockouts")
		end
	end)
	PlayerDataService.onLoaded(function(player)
		catchUp(player)
		mirror(player)
	end)
	local function onPlayer(player: Player)
		player:GetAttributeChangedSignal("Wanted"):Connect(function()
			onWanted(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	PlayerDataService.onLeft(function(player)
		wantedSince[player], letOff[player], flying[player] = nil, nil, nil
	end)
	Remotes.func("GetFeats").OnServerInvoke = FeatService.view
	Remotes.func("WearTitle").OnServerInvoke = FeatService.wear
	Remotes.func("PinFeat").OnServerInvoke = FeatService.pin
	task.spawn(function()
		while true do
			local dt = task.wait(1)
			for _, player in Players:GetPlayers() do
				watchPlane(player, dt)
			end
		end
	end)
end

-- Starts over. Tests only.
function FeatService.debugReset(player: Player)
	local data = PlayerDataService.get(player)
	if data then
		data.feats = Feats.new()
		mirror(player)
	end
end

-- As if the player's plane had been up this long. Tests only.
function FeatService.debugFlying(player: Player, seconds: number)
	flying[player] = seconds
end

return FeatService
