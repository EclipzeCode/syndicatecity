--!strict
-- Ironhold Penitentiary, between the city and Pinehaven (rules: Police/Jail; numbers and the full story:
-- Config.Jail). A sentence handed out in the interview room (InterrogationService) is served
-- here: the player is put in the yard and the clock counts down while they're online. What they
-- owe is in their save (Data.sentence), so leaving doesn't get them out; they're back in the
-- yard when they return.
--
-- Going in costs the dirty cash they carry. In the yard nothing works (contracts, bank, market,
-- dealer and insider all check the Jailed attribute), and a player who gets past the walls any
-- other way is put back.
--
-- Two ways out early:
--   the drain    a risky hold at a loose grate in the back corner. The tower may see it (more
--                time); if not, they're out behind the wall, wanted, with a jailbreak on file
--                and their time still owed (Data.escaped counts down how long the search lasts).
--                Caught before it's called off, they're back in with that time doubled.
--   a breakout   a syndicate that thinks well enough of them calls with an offer: a fee from
--                the bank, or a debt to the syndicate. They're let out the back, and nobody's
--                looking for them.
--
-- The client (JailController) shows the time left from the JailSeconds attribute and the call
-- it's sent (the "JailUpdate" event); it asks to take or turn down the offer through the "Jail"
-- function.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local Jail = require(script.Parent.Parent.Police.Jail)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local HeatService = require(script.Parent.HeatService)
local InterrogationService = require(script.Parent.InterrogationService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)

local CFG = Config.Jail
local TAGS = Config.Tags

export type View = {
	-- the syndicate on the phone, if one has called and the offer still stands
	offer: { syndicate: string, name: string, fee: number, debt: number }?,
}

local JailService = {}

local rng = Random.new()
-- players in the yard right now
local inmates: { [Player]: boolean } = {}
-- the breakout on the table, and whether they've already had their call this time in
local offers: { [Player]: Jail.Offer } = {}
local called: { [Player]: boolean } = {}
-- how many times each player has gone in this server session: a delayed call or a respawn
-- that belongs to an earlier stretch inside does nothing
local stretch: { [Player]: number } = {}

-- how much more of this sentence can be worked off in the yard (seconds)
local allowance: { [Player]: number } = {}

local jailEvent = Remotes.event("JailUpdate")
local notice = Remotes.event("Notice")

local function marker(tag: string): BasePart?
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function setAttributes(player: Player)
	local data = PlayerDataService.get(player)
	local jailed = inmates[player] == true
	player:SetAttribute("Jailed", if jailed then true else nil)
	player:SetAttribute("JailSeconds", if jailed and data then data.sentence else nil)
	player:SetAttribute("Escaped", if data and data.escaped > 0 then data.escaped else nil)
end

local function viewOf(player: Player): View?
	if not inmates[player] then
		return nil
	end
	local offer = offers[player]
	local syndicate = offer and Syndicates.get(offer.syndicate)
	return {
		offer = if offer and syndicate
			then { syndicate = offer.syndicate, name = syndicate.name, fee = offer.fee, debt = offer.debt }
			else nil,
	}
end

local function push(player: Player)
	jailEvent:FireClient(player, viewOf(player))
end

-- Somewhere in the open part of the yard, clear of the cell block and the tower.
local function placeInYard(player: Player)
	local cell = marker(TAGS.JailCell)
	local character = player.Character
	if not (cell and character) then
		return
	end
	local size = cell.Size
	local open = cell:GetAttribute("OpenFrom")
	local from = -size.Z / 2 + (if typeof(open) == "number" then open else 0)
	local x = rng:NextNumber(-size.X / 2 + 6, size.X / 2 - 14)
	local z = rng:NextNumber(from, size.Z / 2 - 10)
	local at = cell.CFrame * CFrame.new(x, -size.Y / 2 + 3, z)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Sit = false
		humanoid:UnequipTools()
	end
	character:PivotTo(CFrame.new(at.Position) * cell.CFrame.Rotation)
end

local function inYard(player: Player): boolean
	local cell = marker(TAGS.JailCell)
	local root = rootOf(player)
	if not (cell and root) then
		return true
	end
	local l = cell.CFrame:PointToObjectSpace(root.Position)
	local half = cell.Size / 2
	return math.abs(l.X) <= half.X + 2 and math.abs(l.Z) <= half.Z + 2 and l.Y >= -half.Y - 6 and l.Y <= half.Y + 20
end

local function moveTo(player: Player, tag: string)
	local point = marker(tag)
	local character = player.Character
	if point and character then
		character:PivotTo(point.CFrame + Vector3.new(0, 3, 0))
	end
end

-- The phone rings: a syndicate that thinks well enough of them offers to get them out.
local function call(player: Player)
	local data = PlayerDataService.get(player)
	if not data or not inmates[player] or called[player] then
		return
	end
	called[player] = true
	local offer = Jail.offer(data.reputation, data.sentence, CFG)
	if offer then
		offers[player] = offer
		push(player)
	end
end

local jailedListeners: { (Player) -> any } = {}

-- Calls `listener(player)` each time a player is put in jail (once per stretch). v0.4 M5: the
-- crash pad raid (CrewService).
function JailService.onJailed(listener: (Player) -> any)
	table.insert(jailedListeners, listener)
end

-- Puts the player in the yard to serve what they owe (Data.sentence): their dirty cash is
-- confiscated and their heat cleared. `knockedOut`: they're respawning, and are brought in once
-- they have. `line`: what they're told, instead of the usual.
function JailService.jail(player: Player, knockedOut: boolean?, line: string?)
	if knockedOut then
		task.spawn(function()
			player.CharacterAdded:Wait()
			task.wait(0.5)
			if player.Parent == Players then
				JailService.jail(player, false, line)
			end
		end)
		return
	end
	local data = PlayerDataService.get(player)
	if not data or data.sentence <= 0 then
		return
	end
	local first = not inmates[player]
	inmates[player] = true
	if first then
		stretch[player] = (stretch[player] or 0) + 1
		called[player] = nil
		offers[player] = nil
		allowance[player] = math.floor(data.sentence * CFG.GoodBehaviorShare)
		Analytics.event(player, "Jailed", data.sentence)
		for _, listener in jailedListeners do
			task.spawn(listener, player)
		end
	end
	HeatService.clear(player)
	local taken = EconomyService.take(player, "dirty", EconomyService.balance(player, "dirty"), "confiscated")
	placeInYard(player)
	setAttributes(player)
	push(player)
	local text = line or `Ironhold: {Jail.clock(data.sentence)} to serve.`
	if taken > 0 then
		text ..= ` ${taken} in cash confiscated.`
	end
	notice:FireClient(player, "jailed", text)
	local this = stretch[player]
	task.delay(CFG.BreakoutCallDelay, function()
		if stretch[player] == this then
			call(player)
		end
	end)
end

local releasedListeners: { (Player) -> any } = {}

-- Calls `listener(player)` each time a player gets out, whichever way.
function JailService.onReleased(listener: (Player) -> any)
	table.insert(releasedListeners, listener)
end

local function released(player: Player)
	for _, listener in releasedListeners do
		task.spawn(listener, player)
	end
end

-- Lets the player out: at the front of the station when they've served their time or had their bail
-- paid (`line`: what they're told), out the back when a syndicate gets them out.
function JailService.release(player: Player, how: "served" | "breakout" | "bail", line: string?)
	local data = PlayerDataService.get(player)
	inmates[player] = nil
	offers[player] = nil
	if data then
		data.sentence = 0
	end
	setAttributes(player)
	push(player)
	if how == "breakout" then
		moveTo(player, TAGS.JailOutside)
		notice:FireClient(player, "free", "A van's waiting out back. Nobody saw a thing.")
	elseif how == "bail" then
		moveTo(player, TAGS.JailRelease)
		notice:FireClient(player, "free", line or "Your bail's been paid.")
	else
		moveTo(player, TAGS.JailRelease)
		notice:FireClient(player, "free", "You've done your time. Stay out of trouble.")
		Analytics.event(player, "JailServed")
	end
	PoliceService.grace(player, Config.Interrogation.GraceSeconds)
	released(player)
end

-- Somebody paid (BailService).
function JailService.bailOut(player: Player, line: string)
	if inmates[player] then
		JailService.release(player, "bail", line)
	end
end

-- Seconds the player still has to serve.
function JailService.left(player: Player): number
	local data = PlayerDataService.get(player)
	return if data and inmates[player] then data.sentence else 0
end

-- Caught with a spoon in their hand (JailbreakService).
function JailService.caughtDigging(player: Player, seconds: number)
	local data = PlayerDataService.get(player)
	if data and inmates[player] then
		data.sentence += seconds
		placeInYard(player)
		setAttributes(player)
		notice:FireClient(player, "jailed", `The tower saw you digging. {Jail.clock(seconds)} more, and they've filled some of it in.`)
	end
end

-- Out: through the drain, unless the tower sees (`roll`: from 0 to 1, for tests), or for certain by a
-- "tunnel" or a "breach" in the wall (`how`, JailbreakService).
function JailService.escape(player: Player, roll: number?, how: string?): (boolean, string)
	local data = PlayerDataService.get(player)
	if not data or not inmates[player] then
		return false, "Not in jail"
	end
	if (roll or rng:NextNumber()) < CFG.EscapeCaughtChance then
		data.sentence += CFG.EscapeCaughtPenalty
		placeInYard(player)
		setAttributes(player)
		notice:FireClient(player, "jailed", `The tower saw you at the drain. {Jail.clock(CFG.EscapeCaughtPenalty)} more.`)
		Analytics.event(player, "JailEscape", 1, { "caught" })
		return false, "caught"
	end
	inmates[player] = nil
	offers[player] = nil
	data.escaped = CFG.EscapeClearSeconds
	moveTo(player, TAGS.JailOutside)
	EvidenceService.record(player, "jailbreak", CFG.EscapeEvidence, { face = true, place = "Ironhold Penitentiary" })
	HeatService.raiseTo(player, CFG.EscapeHeat)
	setAttributes(player)
	push(player)
	released(player)
	Analytics.event(player, "JailEscape", 1, { how or "out" })
	notice:FireClient(player, "escaped", `You're out, and every cop is looking for you. Lie low for {Jail.clock(CFG.EscapeClearSeconds)}.`)
	return true, "out"
end

-- An escapee is caught again: back in, with what they owed doubled.
local function recapture(player: Player, knockedOut: boolean)
	local data = PlayerDataService.get(player)
	if not data then
		return
	end
	data.sentence = Jail.recapture(data.sentence, CFG)
	data.escaped = 0
	EvidenceService.weaken(player, 0)
	setAttributes(player)
	JailService.jail(player, knockedOut, `Caught after a jailbreak. Your time is doubled: {Jail.clock(data.sentence)}.`)
end

-- Takes or turns down the syndicate's offer: "fee" (from the bank), "debt" or "decline".
function JailService.breakout(player: Player, how: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local offer = offers[player]
	if not data or not offer or not inmates[player] then
		return false, "Nobody's offering"
	end
	if how == "decline" then
		offers[player] = nil
		push(player)
		Analytics.event(player, "JailBreakout", 0, { "declined" })
		return true, nil
	elseif how == "fee" then
		if not EconomyService.spend(player, "clean", offer.fee, "breakout") then
			return false, "Not enough in the bank"
		end
	elseif how == "debt" then
		data.debts[offer.syndicate] = (data.debts[offer.syndicate] or 0) + offer.debt
	else
		return false, "Bad request"
	end
	Analytics.event(player, "JailBreakout", if how == "fee" then offer.fee else offer.debt, { how :: string })
	JailService.release(player, "breakout")
	return true, nil
end

-- Time off for what they did in the yard (YardService). Returns the seconds taken off: less than
-- asked once they've had all this sentence allows, or the end of it is near.
function JailService.goodBehavior(player: Player, seconds: number): number
	local data = PlayerDataService.get(player)
	if not data or not inmates[player] then
		return 0
	end
	local off = math.floor(math.clamp(math.min(seconds, allowance[player] or 0, data.sentence - 3), 0, seconds) + 0.5)
	if off > 0 then
		allowance[player] -= off
		data.sentence -= off
		setAttributes(player)
	end
	return off
end

function JailService.isJailed(player: Player): boolean
	return inmates[player] == true
end

function JailService.isEscaped(player: Player): boolean
	local data = PlayerDataService.get(player)
	return data ~= nil and data.escaped > 0
end

local function tick()
	for _, player in Players:GetPlayers() do
		local data = PlayerDataService.get(player)
		if not data then
			continue
		end
		if inmates[player] then
			data.sentence = math.max(0, data.sentence - 1)
			if data.sentence <= 0 then
				JailService.release(player, "served")
				continue
			end
			if not inYard(player) and not InterrogationService.isInterrogating(player) then
				placeInYard(player)
			end
			setAttributes(player)
		elseif data.escaped > 0 then
			data.escaped = math.max(0, data.escaped - 1)
			if data.escaped <= 0 then
				data.sentence = 0
				notice:FireClient(player, "free", "The search for you has been called off.")
			end
			setAttributes(player)
		end
	end
end

local function makeDrain()
	local drain = marker(TAGS.JailEscape)
	if not drain then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Squeeze through"
	prompt.ObjectText = "Loose drain grate"
	prompt.HoldDuration = CFG.EscapeHoldSeconds
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = drain
	prompt.Triggered:Connect(function(who)
		if inmates[who] then
			JailService.escape(who)
		end
	end)
end

function JailService.init()
	-- a sentence from the interview room is served here
	InterrogationService.setSentenceHandler(function(player)
		JailService.jail(player)
	end)
	-- an escapee caught again comes straight back, without the interview
	local previous = PoliceService.getCaseHandler()
	PoliceService.setCaseHandler(function(player, knockedOut)
		if JailService.isEscaped(player) then
			recapture(player, knockedOut)
		elseif previous then
			previous(player, knockedOut)
		end
	end)
	Remotes.func("Jail").OnServerInvoke = function(player: Player, action: unknown, value: unknown)
		if action == "breakout" then
			return JailService.breakout(player, value)
		end
		return viewOf(player)
	end
	-- back from being away: still owing time means back in the yard
	PlayerDataService.onLoaded(function(player, data)
		if data.sentence > 0 and data.escaped <= 0 then
			task.spawn(function()
				if not player.Character then
					player.CharacterAdded:Wait()
				end
				task.wait(0.5)
				if player.Parent == Players then
					JailService.jail(player, false, `Back to Ironhold: {Jail.clock(data.sentence)} still to serve.`)
				end
			end)
		else
			setAttributes(player)
		end
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			if inmates[player] then
				task.wait(0.3)
				if inmates[player] then
					placeInYard(player)
				end
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	PlayerDataService.onLeft(function(player)
		inmates[player] = nil
		offers[player] = nil
		called[player] = nil
		stretch[player] = nil
		allowance[player] = nil
	end)
	makeDrain()
	task.spawn(function()
		while true do
			task.wait(1)
			tick()
		end
	end)
end

-- Studio test hooks: the offer standing, making the phone ring now, and letting the player go
-- whatever they owe (the save's sentence and escape cleared too).
function JailService.debugOffer(player: Player): Jail.Offer?
	return offers[player]
end

function JailService.debugCall(player: Player)
	called[player] = nil
	call(player)
end

function JailService.debugTick()
	tick()
end

function JailService.debugReset(player: Player)
	local data = PlayerDataService.get(player)
	inmates[player] = nil
	offers[player] = nil
	called[player] = nil
	stretch[player] = (stretch[player] or 0) + 1
	if data then
		data.sentence = 0
		data.escaped = 0
	end
	setAttributes(player)
	push(player)
end

return JailService
