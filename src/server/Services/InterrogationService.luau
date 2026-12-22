--!strict
-- The interview room. An arrest with an open case or worse (PoliceService's case handler) brings
-- the player here instead of a fine: they're sat down across the table from a detective, with
-- the file face down between them, and choose (rules and numbers: Police/Interrogation,
-- Config.Interrogation):
--   Confess      a lighter sentence; the syndicate they worked for hears, loses faith in them
--                and wants paying for the trouble (reputation lost, a debt)
--   Play dumb    the detective puts claims to them, some real and some bluffs; deny or explain
--                each. Lying about a real one fails it; calling bluffs helps. Then the odds
--                decide: walk free, or a slightly lighter sentence
--   Stay silent  only the evidence matters: too little and they walk, enough and they get the
--                maximum (and the syndicate respects it)
-- Everything is decided here; the client (InterrogationController) only shows the view it's
-- sent and sends back which button was pressed.
--
-- A sentence is saved (Data.sentence, online seconds) and the case is closed: the file is
-- cleared. Walking free halves the file and the patrols leave the player be for a while. The
-- sentence itself is served by whatever setSentenceHandler installs (the jail); until then the
-- player is let out at the station.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local Syndicates = require(script.Parent.Parent.Jobs.Syndicates)
local Interrogation = require(script.Parent.Parent.Police.Interrogation)
local Warrant = require(script.Parent.Parent.Police.Warrant)
local EvidenceService = require(script.Parent.EvidenceService)
local JobService = require(script.Parent.JobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local ReputationService = require(script.Parent.ReputationService)
local RetaliationService = require(script.Parent.RetaliationService)

local CFG = Config.Interrogation
local OPEN_AT = Config.Evidence.Bands[Warrant.bandIndex(Config.Evidence.Bands, Config.Warrant.InterrogateFrom)].Min

export type Outcome = {
	choice: string,
	released: boolean,
	-- sentence in seconds (0 when released)
	seconds: number,
	-- reputation change and new debt with the syndicate they worked for
	rep: number,
	debt: number,
	-- the bounty the syndicate has on the player now (a confession is snitching; v0.4)
	bounty: number,
	syndicate: string?,
	line: string,
}

export type View = {
	stage: string, -- "choose" | "claim" | "outcome"
	line: string,
	-- how many pieces of evidence are on the table (face down)
	cards: number,
	claim: { index: number, total: number, text: string }?,
	outcome: Outcome?,
	-- where the client's camera looks from while the interview lasts
	camera: CFrame?,
}

type Session = {
	room: number,
	stage: string,
	strength: number,
	cards: number,
	syndicateId: string?,
	claims: { Interrogation.Claim },
	index: number,
	points: number,
	outcome: Outcome?,
	camera: CFrame?,
	-- os.clock() by which the player must act, or the room acts for them
	deadline: number,
}

local InterrogationService = {}

local rng = Random.new()
local sessions: { [Player]: Session } = {}
local interrogationEvent = Remotes.event("Interrogation")
local notice = Remotes.event("Notice")

local OPENING = {
	"Sit down. We've got a file on you, and it's not thin.",
	"Long night ahead, unless you make it short.",
	"You know why you're here. Let's not pretend.",
	"Coffee? No? Fine. Let's talk about your driving.",
	"Funny thing, your name keeps coming up.",
	"I've got all night. Do you?",
}

-- what the detective says as the interview ends, by how it went
local OUTCOME_LINES: { [string]: { string } } = {
	confess = {
		"Smart. The judge will hear you helped. Your friends will hear it too.",
		"Good choice. Lighter sentence. Heavier conscience.",
		"There it is. Was that so hard? Your employers might think so.",
	},
	silentSentenced = {
		"Have it your way. You'll have plenty of quiet where you're going.",
		"The silent type. The judge loves the silent type.",
	},
	silentFreed = {
		"We can't hold you on this. Yet. Get out.",
		"Lucky. The file's thin. Don't make me thicken it.",
	},
	dumbClean = {
		"Fine. Nothing sticks. Get out.",
		"Your story's a mess, but I can't prove it. Go.",
	},
	dumbLied = {
		"That's on camera. You just lied to my face.",
		"Wrong answer. We have photos. Lots of photos.",
	},
	dumbHeld = {
		"Your story holds. For now. Don't let me see you again.",
		"Huh. Checks out. Get lost before it doesn't.",
	},
	dumbFailed = {
		"Nice try. Nobody's buying it.",
		"I've heard better stories from my nephew. And he's six.",
	},
}

local function outcomeLine(kind: string): string
	local lines = OUTCOME_LINES[kind]
	return lines[math.random(1, #lines)]
end

-- The default end of a sentence until the jail exists: noted in the save, then let out at the
-- station.
local function letOut(player: Player)
	local point = PoliceService.releaseCFrame()
	local character = player.Character
	if character and point then
		character:PivotTo(point)
	end
end

local sentenceHandler: (player: Player, seconds: number) -> () = function(player, seconds)
	letOut(player)
	notice:FireClient(player, "info", string.format("Sentenced to %d:%02d. Released on bail for now.", seconds // 60, seconds % 60))
end

local function seatOf(room: number): (BasePart?, BasePart?)
	local seat, detective
	for _, part in CollectionService:GetTagged(Config.Tags.InterviewSeat) do
		if part:IsA("BasePart") and part:GetAttribute("Room") == room then
			seat = part
		end
	end
	for _, part in CollectionService:GetTagged(Config.Tags.InterviewDetective) do
		if part:IsA("BasePart") and part:GetAttribute("Room") == room then
			detective = part
		end
	end
	return seat, detective
end

local function freeRoom(): number
	for room = 1, CFG.Rooms do
		local taken = false
		for _, session in sessions do
			taken = taken or session.room == room
		end
		if not taken then
			return room
		end
	end
	return 1
end

local function hold(player: Player, held: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid then
		humanoid.Sit = false
		humanoid.WalkSpeed = if held then 0 else Config.Movement.WalkSpeed
		humanoid.JumpHeight = if held then 0 else 7.2
	end
	if root then
		root.Anchored = held
	end
end

local function viewOf(session: Session): View
	local claim = session.claims[session.index]
	local line
	if session.stage == "choose" then
		line = OPENING[rng:NextInteger(1, #OPENING)]
	elseif session.stage == "claim" and claim then
		line = claim.text
	else
		line = if session.outcome then session.outcome.line else ""
	end
	return {
		stage = session.stage,
		line = line,
		cards = session.cards,
		claim = if session.stage == "claim" and claim
			then { index = session.index, total = #session.claims, text = claim.text }
			else nil,
		outcome = session.outcome,
		camera = session.camera,
	}
end

local settledListeners: { (Player, string) -> () } = {}

-- Settles the interview: saves the sentence (or lets them walk), applies what the syndicate
-- thinks of it (a confession is snitching: `bounty` from them, v0.4), and shows the player the
-- result.
local function settle(player: Player, session: Session, choice: string, seconds: number, repDelta: number, bounty: number, line: string)
	local data = PlayerDataService.get(player)
	local rep = 0
	local syndicate = session.syndicateId and Syndicates.get(session.syndicateId)
	if syndicate and repDelta ~= 0 then
		rep = ReputationService.add(player, syndicate.id, repDelta)
	end
	local onHead = 0
	if syndicate and bounty > 0 then
		onHead = RetaliationService.snitched(player, syndicate.id, bounty)
	end
	if seconds > 0 then
		if data then
			data.sentence += seconds
			data.convictions += 1
		end
		-- the case is closed
		EvidenceService.weaken(player, 0)
	else
		-- they walk, and the file loses its bite
		EvidenceService.weaken(player, 0.5)
	end
	session.stage = "outcome"
	session.outcome = {
		choice = choice,
		released = seconds <= 0,
		seconds = seconds,
		rep = rep,
		debt = 0,
		bounty = onHead,
		syndicate = if syndicate then syndicate.name else nil,
		line = line,
	}
	session.deadline = os.clock() + 30
	for _, listener in settledListeners do
		task.spawn(listener, player, choice)
	end
	Analytics.event(player, "Interrogation", seconds, { choice, if seconds <= 0 then "walked" else "sentenced" })
end

local function choose(player: Player, session: Session, choice: string)
	local sentence = Interrogation.sentence(session.strength, OPEN_AT, CFG)
	if choice == "confess" then
		settle(player, session, "confess", Interrogation.scaled(sentence, CFG.ConfessFactor, CFG), CFG.ConfessRepLoss, Config.Retaliation.ConfessBounty,
			outcomeLine("confess"))
	elseif choice == "silent" then
		local seconds = Interrogation.silent(session.strength, CFG)
		if seconds then
			settle(player, session, "silent", seconds, CFG.SilentRepGain, 0, outcomeLine("silentSentenced"))
		else
			settle(player, session, "silent", 0, 0, 0, outcomeLine("silentFreed"))
		end
	elseif choice == "dumb" then
		session.claims = Interrogation.claims(EvidenceService.pieces(player), rng, CFG)
		session.index = 1
		session.points = 0
		session.stage = "claim"
		session.deadline = os.clock() + CFG.DecideSeconds
		if #session.claims == 0 then
			settle(player, session, "dumb", 0, 0, 0, outcomeLine("dumbClean"))
		end
	end
end

-- After the last claim, or a lie: how playing dumb ends.
local function endGame(player: Player, session: Session, lied: boolean, roll: number?)
	local sentence = Interrogation.sentence(session.strength, OPEN_AT, CFG)
	if lied then
		settle(player, session, "dumb", Interrogation.scaled(sentence, CFG.LieFactor, CFG), 0, 0, outcomeLine("dumbLied"))
		return
	end
	local data = PlayerDataService.get(player)
	local chance = Interrogation.walkChance(session.points, session.strength, OPEN_AT, if data then data.convictions else 0, CFG)
	if (roll or rng:NextNumber()) < chance then
		settle(player, session, "dumb", 0, 0, 0, outcomeLine("dumbHeld"))
	else
		settle(player, session, "dumb", Interrogation.scaled(sentence, CFG.DumbFactor, CFG), 0, 0, outcomeLine("dumbFailed"))
	end
end

local function answer(player: Player, session: Session, response: string, roll: number?)
	local claim = session.claims[session.index]
	if not claim then
		return
	end
	local points, lied = Interrogation.score(claim, response)
	session.points += points
	if lied then
		endGame(player, session, true)
		return
	end
	session.index += 1
	session.deadline = os.clock() + CFG.DecideSeconds
	if session.index > #session.claims then
		endGame(player, session, false, roll)
	end
end

-- Lets the player go: to serve their sentence, or out the front door.
local function finish(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	hold(player, false)
	interrogationEvent:FireClient(player, nil)
	local outcome = session.outcome
	if outcome and not outcome.released then
		sentenceHandler(player, outcome.seconds)
	else
		PoliceService.grace(player, CFG.GraceSeconds)
		letOut(player)
	end
end

-- Takes the player into an interview room (PoliceService's case handler). `knockedOut`: they
-- were taken down, and are brought in once they've respawned.
function InterrogationService.begin(player: Player, knockedOut: boolean?)
	if sessions[player] then
		return
	end
	if knockedOut then
		task.spawn(function()
			player.CharacterAdded:Wait()
			task.wait(0.5)
			if player.Parent == Players then
				InterrogationService.begin(player)
			end
		end)
		return
	end
	local room = freeRoom()
	local seat, detective = seatOf(room)
	local pieces = EvidenceService.pieces(player)
	local session: Session = {
		room = room,
		stage = "choose",
		strength = EvidenceService.total(player),
		cards = math.min(#pieces, 8),
		syndicateId = JobService.lastSyndicate(player),
		claims = {},
		index = 0,
		points = 0,
		outcome = nil,
		camera = nil,
		deadline = os.clock() + CFG.DecideSeconds,
	}
	sessions[player] = session
	local character = player.Character
	if seat and character then
		character:PivotTo(seat.CFrame + Vector3.new(0, 3, 0))
		-- the camera looks across the table from beside the detective
		local across = if detective then detective.Position else seat.Position + seat.CFrame.LookVector * 10
		session.camera = CFrame.lookAt(across + seat.CFrame.RightVector * 7 + Vector3.new(0, 5, 0), seat.Position + Vector3.new(0, 3, 0))
	end
	hold(player, true)
	notice:FireClient(player, "busted", "BUSTED! You're taken in for questioning.")
	interrogationEvent:FireClient(player, viewOf(session))
end

-- What the client asks for. Returns the view after the action, or nil if there's nothing to act
-- on. `roll` is for tests.
function InterrogationService.act(player: Player, action: unknown, value: unknown, roll: number?): View?
	local session = sessions[player]
	if not session then
		return nil
	end
	if action == "choose" and session.stage == "choose" and (value == "confess" or value == "dumb" or value == "silent") then
		choose(player, session, value :: string)
	elseif action == "answer" and session.stage == "claim" and (value == "deny" or value == "explain") then
		answer(player, session, value :: string, roll)
	elseif action == "done" and session.stage == "outcome" then
		finish(player)
		return nil
	end
	return viewOf(session)
end

function InterrogationService.isInterrogating(player: Player): boolean
	return sessions[player] ~= nil
end

-- Calls `listener` when an interview is over, with what the player chose ("confess", "dumb" or
-- "silent").
function InterrogationService.onSettled(listener: (Player, string) -> ())
	table.insert(settledListeners, listener)
end

-- Sets what serving a sentence means (the jail). Gets the player as they leave the room.
function InterrogationService.setSentenceHandler(handler: (player: Player, seconds: number) -> ())
	sentenceHandler = handler
end

local function placeDetectives()
	local folder = Instance.new("Folder")
	folder.Name = "Detectives"
	folder.Parent = workspace
	for _, spot in CollectionService:GetTagged(Config.Tags.InterviewDetective) do
		if spot:IsA("BasePart") then
			local model = Avatars.make("collector", spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0), folder)
			model.Name = "Detective"
		end
	end
end

function InterrogationService.init()
	PoliceService.setCaseHandler(function(player, knockedOut)
		InterrogationService.begin(player, knockedOut)
	end)
	Remotes.func("Interrogate").OnServerInvoke = function(player: Player, action: unknown, value: unknown)
		return InterrogationService.act(player, action, value)
	end
	-- leaving mid-interview counts as staying silent
	PlayerDataService.onLeaving(function(player)
		local session = sessions[player]
		if session and session.stage ~= "outcome" then
			choose(player, session, "silent")
		end
	end)
	PlayerDataService.onLeft(function(player)
		sessions[player] = nil
	end)
	task.spawn(function()
		local started = os.clock()
		while Avatars.readyCount("collector") == 0 and os.clock() - started < 20 do
			task.wait(1)
		end
		placeDetectives()
	end)
	-- a player who doesn't answer: silence, then a shrug for each claim, then out
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for player, session in sessions do
				if now < session.deadline then
					continue
				end
				if session.stage == "choose" then
					choose(player, session, "silent")
				elseif session.stage == "claim" then
					answer(player, session, "explain")
				elseif session.stage == "outcome" then
					finish(player)
					continue
				end
				if sessions[player] then
					interrogationEvent:FireClient(player, viewOf(session))
				end
			end
		end
	end)
end

-- Studio test hooks: the session as it stands, and setting the claims a player will face.
function InterrogationService.debugSession(player: Player): { stage: string, room: number, strength: number, claims: { Interrogation.Claim } }?
	local session = sessions[player]
	if not session then
		return nil
	end
	return { stage = session.stage, room = session.room, strength = session.strength, claims = session.claims }
end

function InterrogationService.debugSetClaims(player: Player, claims: { Interrogation.Claim })
	local session = sessions[player]
	if session then
		session.claims = claims
	end
end

-- Ends any interview the player is in, outcome or not, and lets them go. Tests only.
function InterrogationService.debugEnd(player: Player)
	if sessions[player] then
		sessions[player] = nil
		hold(player, false)
		interrogationEvent:FireClient(player, nil)
	end
end

function InterrogationService.debugSetSyndicate(player: Player, syndicateId: string?)
	local session = sessions[player]
	if session then
		session.syndicateId = syndicateId
	end
end

return InterrogationService
