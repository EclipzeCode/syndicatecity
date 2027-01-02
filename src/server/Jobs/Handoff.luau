--!strict
-- Cargo pickups as a meeting: a contact NPC waits at the pickup point while any accepted
-- contract needs it, and hands over the cargo once the player answers its question (usually the
-- contract's passcode) correctly. Wrong answers just get a retry.
--
-- This module is the presentation and verification layer only. JobService owns the contract:
-- it calls prepare() when a contract is accepted and release() when it ends, and gives this
-- module two callbacks (see init). The right answer never leaves the server except as the
-- passcode JobService sends to the contract's own player.
--
-- Remotes:
--   ContactDialogue (server -> client): ("open", { contact, line, options }) | ("close", reason?)
--   AnswerContact   (client -> server, RemoteFunction): (choice: number) -> { ok, line, done }
--   CloseContact    (client -> server): () the player closed the dialogue

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Avatars = require(script.Parent.Avatars)
local ContactLines = require(script.Parent.ContactLines)
local StreetNames = require(script.Parent.StreetNames)
local Syndicates = require(script.Parent.Syndicates)

local CONTACT = Config.Jobs.Contact

export type Api = {
	-- true while `player`'s active contract is `contractId` and its cargo hasn't been loaded yet
	canPickUp: (player: Player, contractId: string) -> boolean,
	-- loads the cargo for that contract; false if the contract moved on in the meantime. `who` did
	-- the talking (a partner can, for the player whose job it is)
	loadCargo: (player: Player, contractId: string, who: Player) -> boolean,
	-- whose job `who` can do the talking on: their own or their host's (nil: nobody's, and why not)
	holderOf: (who: Player) -> (Player?, string?),
	-- v0.4: why the contact won't load it here and now (the job needs a van, a boat or a plane
	-- and the player didn't bring one), as the contact says it; nil when they will
	refuse: ((player: Player, contractId: string) -> string?)?,
}

-- One player's pickup: the question their contact will ask and the right answer.
type Pending = {
	contractId: string,
	pickupName: string,
	syndicateId: string?,
	line: string,
	options: { string },
	correct: number,
}

type Session = {
	-- whose job it is
	holder: Player,
	contractId: string,
	pickupName: string,
	lastAnswer: number,
}

type Contact = {
	model: Model,
	root: BasePart,
	users: { [Player]: boolean },
	name: string,
}

local Handoff = {}

local api: Api
local rng = Random.new()
local pickups: { [string]: BasePart } = {}
local contacts: { [string]: Contact } = {}
local pending: { [Player]: Pending } = {}
local sessions: { [Player]: Session } = {}
local contactsFolder: Folder

local dialogueEvent = Remotes.event("ContactDialogue")

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return root
end

local function pickLine(lines: { string }): string
	return lines[rng:NextInteger(1, #lines)]
end

-- How the contact talks: their syndicate's voice, or the generic lines.
local function voiceOf(job: Pending): Syndicates.Voice
	local syndicate = Syndicates.get(job.syndicateId or "")
	return if syndicate then syndicate.voice else { correct = ContactLines.Correct, wrong = ContactLines.Wrong }
end

local function pickQuestion(): ContactLines.Question
	local total = 0
	for _, q in ContactLines.Questions do
		total += q.weight
	end
	local roll = rng:NextNumber() * total
	for _, q in ContactLines.Questions do
		roll -= q.weight
		if roll <= 0 then
			return q
		end
	end
	return ContactLines.Questions[1]
end

---------------------------------------------------------------------------------------------------
-- Contact NPCs
---------------------------------------------------------------------------------------------------

-- Which way to face at a job point: toward the nearest road, so whoever stands there looks out
-- at whoever pulls up. Shared with Jobs/Collectors.
function Handoff.facingRoad(position: Vector3): Vector3
	local facing = Vector3.new(0, 0, -1)
	local map = workspace:FindFirstChild("Map")
	local graph = map and map:FindFirstChild("RoadGraph")
	if graph then
		local best = math.huge
		for _, value in graph:GetChildren() do
			if value:IsA("Vector3Value") then
				local flat = Vector3.new(value.Value.X - position.X, 0, value.Value.Z - position.Z)
				if flat.Magnitude < best and flat.Magnitude > 1 then
					best = flat.Magnitude
					facing = flat.Unit
				end
			end
		end
	end
	return facing
end

-- One of the syndicate's people (Jobs/Avatars), standing at the pickup with their name over
-- their head.
local function buildContact(pickup: BasePart, name: string, syndicateId: string?, jacketColor: Color3?): Contact
	local ground = pickup.Position.Y - pickup.Size.Y / 2
	local position = Vector3.new(pickup.Position.X, ground, pickup.Position.Z)
	local base = CFrame.lookAt(position, position + Handoff.facingRoad(position))
	local model = Avatars.make(syndicateId or "collector", base, contactsFolder, jacketColor)
	model.Name = `Contact ({pickup.Name})`
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = model:FindFirstChild("Head") :: BasePart

	local tag = Instance.new("BillboardGui")
	tag.Name = "ContactTag"
	tag.Size = UDim2.fromOffset(120, 34)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
	tag.MaxDistance = 160
	tag.LightInfluence = 0
	tag.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = `◆ {name}`
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = Palette.Pickup
	label.TextStrokeTransparency = 0.4
	label.Parent = tag

	-- shown only to players whose contract uses this pickup (ContactController); the server
	-- checks everything again when it's triggered
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ContactPrompt"
	prompt.ActionText = "Talk"
	prompt.ObjectText = name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = CONTACT.InteractDistance
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("PickupName", pickup.Name)
	prompt.Parent = root
	CollectionService:AddTag(prompt, "ContactPrompt")

	return { model = model, root = root, users = {}, name = name }
end

local function closeSession(player: Player, reason: string?)
	if sessions[player] then
		sessions[player] = nil
		dialogueEvent:FireClient(player, "close", reason)
	end
end

local function withinReach(player: Player, contact: Contact, slack: number): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - contact.root.Position).Magnitude <= CONTACT.InteractDistance + slack
end

local function onTalk(player: Player, pickupName: string)
	local contact = contacts[pickupName]
	local holder, problem = api.holderOf(player)
	if contact and problem and withinReach(player, contact, 2) then
		Remotes.event("NpcSay"):FireClient(player, contact.model, problem, contact.name)
	end
	local job = holder and pending[holder]
	if not contact or not holder or not job or job.pickupName ~= pickupName or sessions[player] then
		return
	end
	if not api.canPickUp(holder, job.contractId) or not withinReach(player, contact, 2) then
		return
	end
	local refusal = api.refuse and api.refuse(holder, job.contractId)
	if refusal then
		-- said over their head, not on the phone
		Remotes.event("NpcSay"):FireClient(player, contact.model, refusal, contact.name)
		return
	end
	sessions[player] = { holder = holder, contractId = job.contractId, pickupName = pickupName, lastAnswer = 0 }
	-- turn to face the driver
	local root = rootOf(player)
	if root then
		local from = contact.model:GetPivot().Position
		local look = Vector3.new(root.Position.X, from.Y, root.Position.Z)
		if (look - from).Magnitude > 0.5 then
			contact.model:PivotTo(CFrame.lookAt(from, look))
		end
	end
	local syndicate = Syndicates.get(job.syndicateId or "")
	dialogueEvent:FireClient(player, "open", {
		contact = contact.name,
		-- who's talking: their lines show in a bubble over their head
		npc = contact.model,
		line = job.line,
		options = job.options,
		-- who they speak for: the name plate's color and caption
		syndicate = if syndicate then syndicate.name else nil,
		color = if syndicate then syndicate.color else nil,
	})
end

-- One of the syndicate's people who isn't at another of its pickups already, or somebody off the street.
local function nameFor(syndicate: Syndicates.Syndicate?): string
	if not syndicate then
		return StreetNames.take()
	end
	local free = table.clone(syndicate.contactNames)
	for _, contact in contacts do
		local i = table.find(free, contact.name)
		if i and #free > 1 then
			table.remove(free, i)
		end
	end
	return pickLine(free)
end

local function addUser(pickupName: string, player: Player)
	local contact = contacts[pickupName]
	if not contact then
		local pickup = pickups[pickupName]
		if not pickup then
			return
		end
		-- the pickup's syndicate sends one of its own people, dressed in its colors
		local syndicate = Syndicates.forPickup(pickupName)
		contact = buildContact(
			pickup,
			nameFor(syndicate),
			syndicate and syndicate.id,
			syndicate and syndicate.jacket
		)
		contacts[pickupName] = contact
		local prompt = contact.root:FindFirstChild("ContactPrompt") :: ProximityPrompt
		prompt.Triggered:Connect(function(who)
			onTalk(who, pickupName)
		end)
	end
	contact.users[player] = true
end

local function removeUser(pickupName: string, player: Player, delaySeconds: number)
	local contact = contacts[pickupName]
	if not contact then
		return
	end
	contact.users[player] = nil
	-- linger a moment so the contact doesn't vanish mid-goodbye
	task.delay(delaySeconds, function()
		if contacts[pickupName] == contact and next(contact.users) == nil then
			contacts[pickupName] = nil
			StreetNames.give(contact.name)
			contact.model:Destroy()
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Answers
---------------------------------------------------------------------------------------------------

type Reply = { ok: boolean, line: string, done: boolean }

local function onAnswer(player: Player, choice: unknown): Reply?
	local session = sessions[player]
	local job = session and pending[session.holder]
	if not session or not job or job.contractId ~= session.contractId then
		return nil
	end
	-- debounce double clicks and scripted spam; the client disables its buttons meanwhile anyway
	local now = os.clock()
	if now - session.lastAnswer < CONTACT.AnswerCooldown then
		return nil
	end
	session.lastAnswer = now
	if typeof(choice) ~= "number" or choice ~= math.floor(choice) or choice < 1 or choice > #job.options then
		return nil
	end
	local contact = contacts[job.pickupName]
	if not contact or api.holderOf(player) ~= session.holder or not api.canPickUp(session.holder, job.contractId) or not withinReach(player, contact, 8) then
		closeSession(player, "The contact won't talk to you here.")
		return { ok = false, line = "", done = true }
	end
	if choice ~= job.correct then
		return { ok = false, line = pickLine(voiceOf(job).wrong), done = false }
	end
	-- end the session first: loading the cargo makes JobService call release(), and this reply,
	-- not a "close" event, should be what ends the dialogue on the client
	sessions[player] = nil
	-- loadCargo re-checks the contract, so a replayed answer can't load a second crate
	if not api.loadCargo(session.holder, job.contractId, player) then
		return { ok = false, line = "", done = true }
	end
	return { ok = true, line = pickLine(voiceOf(job).correct), done = true }
end

---------------------------------------------------------------------------------------------------
-- Contract hooks
---------------------------------------------------------------------------------------------------

-- Called when `player` accepts `contract`: chooses the question and passcode, and sends a
-- contact to the pickup. A `simple` pickup always asks for the passcode. A `nervous` contact (a scam's warning sign) opens jumpy, and at a police `sting` they're far too polite. Returns the
-- passcode for the player's phone.
function Handoff.prepare(player: Player, contract: Types.Contract, nervous: boolean?, simple: boolean?, sting: boolean?): string
	Handoff.release(player, 0)
	local passcode = pickLine(ContactLines.Codes)
	local question = pickQuestion()
	while simple and question.answer == "syndicate" do
		question = pickQuestion()
	end
	local answer = if question.answer == "syndicate" then contract.syndicate else passcode

	-- the right answer plus two different decoys, shuffled; when the question is who sent you,
	-- the other real syndicates are the likeliest decoys
	local options = { answer }
	local decoys = table.clone(question.decoys)
	if question.answer == "syndicate" then
		for _, other in Syndicates.List do
			if other.name ~= answer then
				for _ = 1, 3 do
					table.insert(decoys, other.name)
				end
			end
		end
	end
	while #options < 3 and #decoys > 0 do
		local candidate = table.remove(decoys, rng:NextInteger(1, #decoys)) :: string
		if not table.find(options, candidate) then
			table.insert(options, candidate)
		end
	end
	for i = #options, 2, -1 do
		local j = rng:NextInteger(1, i)
		options[i], options[j] = options[j], options[i]
	end

	pending[player] = {
		contractId = contract.id,
		pickupName = contract.pickupName,
		syndicateId = contract.syndicateId,
		line = pickLine(if sting
			then ContactLines.Sting[question.answer] or question.lines
			elseif nervous
			then ContactLines.Nervous[question.answer] or question.lines
			elseif question.answer == "passcode" and ContactLines.SyndicateOpeners[contract.syndicateId or ""] and rng:NextNumber() < 0.5
			then ContactLines.SyndicateOpeners[contract.syndicateId or ""]
			else question.lines),
		options = options,
		correct = table.find(options, answer) :: number,
	}
	addUser(contract.pickupName, player)
	return passcode
end

-- Called when the player's contract no longer needs the contact (cargo loaded, delivered,
-- failed, busted) or the player leaves. Safe to call more than once.
function Handoff.release(player: Player, lingerSeconds: number?)
	local job = pending[player]
	pending[player] = nil
	closeSession(player)
	-- (a partner may be in the middle of talking for them)
	for who, session in table.clone(sessions) do
		if session.holder == player then
			closeSession(who)
		end
	end
	if job then
		removeUser(job.pickupName, player, lingerSeconds or 0)
	end
end

-- The contact waiting at `pickupName`, if any (they hand the crate over: Jobs/CargoMoves).
function Handoff.contactAt(pickupName: string): Model?
	local contact = contacts[pickupName]
	return if contact then contact.model else nil
end

-- Studio test hook: the player's pending pickup (see Tools.ServerTests).
function Handoff.debugPending(player: Player): (string?, { string }?, number?)
	local job = pending[player]
	if not job then
		return nil
	end
	return job.pickupName, job.options, job.correct
end

-- Studio test hook: open the dialogue as if the player had triggered the contact's prompt.
function Handoff.debugTalk(player: Player)
	local job = pending[api.holderOf(player) or player]
	if job then
		onTalk(player, job.pickupName)
	end
end

function Handoff.debugAnswer(player: Player, choice: unknown): Reply?
	return onAnswer(player, choice)
end

function Handoff.debugSessionOpen(player: Player): boolean
	return sessions[player] ~= nil
end

function Handoff.init(pickupParts: { BasePart }, callbacks: Api)
	api = callbacks
	for _, part in pickupParts do
		pickups[part.Name] = part
	end
	contactsFolder = Instance.new("Folder")
	contactsFolder.Name = "Contacts"
	contactsFolder.Parent = workspace

	Remotes.func("AnswerContact").OnServerInvoke = onAnswer
	Remotes.event("CloseContact").OnServerEvent:Connect(function(player)
		sessions[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		Handoff.release(player)
	end)

	-- end dialogues that can't continue: walked away, died, or the contract moved on
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player, session in sessions do
				local contact = contacts[session.pickupName]
				if not player.Parent or not contact or api.holderOf(player) ~= session.holder or not api.canPickUp(session.holder, session.contractId) then
					closeSession(player)
				elseif not withinReach(player, contact, 8) then
					closeSession(player, "You walked away from the contact.")
				end
			end
		end
	end)
end

return Handoff
