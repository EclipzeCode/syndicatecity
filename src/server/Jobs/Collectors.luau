--!strict
-- The collector: the person who takes the cargo off the player's hands at the dropoff. They turn
-- up once the player has loaded the cargo, wait at the dropoff with a "Deliver cargo" prompt, and
-- leave a little after the handover (or at once if the job falls through).
--
-- Like the pickup contact (Jobs/Handoff), the prompt is shown only to players whose cargo is
-- headed here (ContactController); JobService checks everything again when it's triggered.
-- The prompt opens the handover (JobService): the player picks how many of the cargo's units to
-- hand over, and the collector reacts (react) before the outcome lands (v0.4 skimming).
-- Later the collector will ask for a word too, and the player decides whether to trust them.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Avatars = require(script.Parent.Avatars)
local ContactLines = require(script.Parent.ContactLines)
local Handoff = require(script.Parent.Handoff)

-- how far back from the middle of the dropoff the collector stands, so the crate is set down in
-- front of them
local STAND_BACK = 5

type Collector = {
	model: Model,
	root: BasePart,
	users: { [Player]: boolean },
	name: string,
	-- the mark over their head while they react ("" for none)
	reaction: TextLabel,
}

local Collectors = {}

local rng = Random.new()
local dropoffs: { [string]: BasePart } = {}
local collectors: { [string]: Collector } = {}
local headedTo: { [Player]: string } = {}
local folder: Folder
local onDeliver: (Player, BasePart) -> ()

local function build(dropoff: BasePart): Collector
	local ground = dropoff.Position.Y - dropoff.Size.Y / 2
	local center = Vector3.new(dropoff.Position.X, ground, dropoff.Position.Z)
	local facing = Handoff.facingRoad(center)
	local position = center - facing * STAND_BACK
	local model = Avatars.make("collector", CFrame.lookAt(position, position + facing), folder)
	model.Name = `Collector ({dropoff.Name})`
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = model:FindFirstChild("Head") :: BasePart
	local name = ContactLines.Names[rng:NextInteger(1, #ContactLines.Names)]

	local tag = Instance.new("BillboardGui")
	tag.Name = "CollectorTag"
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
	label.TextColor3 = Palette.Dropoff
	label.TextStrokeTransparency = 0.4
	label.Parent = tag

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CollectorPrompt"
	prompt.ActionText = "Deliver cargo"
	prompt.ObjectText = name
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = Config.Jobs.InteractDistance
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("DropoffName", dropoff.Name)
	prompt.Parent = root
	CollectionService:AddTag(prompt, "CollectorPrompt")
	prompt.Triggered:Connect(function(player)
		onDeliver(player, dropoff)
	end)

	-- a reaction mark ("...", "?", "!") above the name tag, seen by everyone nearby
	local mark = Instance.new("BillboardGui")
	mark.Name = "CollectorReaction"
	mark.Size = UDim2.fromOffset(60, 44)
	mark.StudsOffsetWorldSpace = Vector3.new(0, 4.4, 0)
	mark.MaxDistance = 160
	mark.LightInfluence = 0
	mark.Parent = head
	local reaction = Instance.new("TextLabel")
	reaction.Name = "Mark"
	reaction.Size = UDim2.fromScale(1, 1)
	reaction.BackgroundTransparency = 1
	reaction.Text = ""
	reaction.Font = Enum.Font.GothamBlack
	reaction.TextScaled = true
	reaction.TextColor3 = Color3.new(1, 1, 1)
	reaction.TextStrokeTransparency = 0.2
	reaction.Parent = mark

	return { model = model, root = root, users = {}, name = name, reaction = reaction }
end

-- Sends a collector to `dropoffName` for `player`'s cargo (one collector per dropoff, shared).
function Collectors.expect(player: Player, dropoffName: string)
	Collectors.release(player, 0)
	local dropoff = dropoffs[dropoffName]
	if not dropoff then
		return
	end
	local collector = collectors[dropoffName]
	if not collector then
		collector = build(dropoff)
		collectors[dropoffName] = collector
	end
	collector.users[player] = true
	headedTo[player] = dropoffName
end

-- The player's cargo is no longer headed anywhere (delivered, failed, busted, or they left).
-- The collector waits `lingerSeconds` before leaving. Safe to call more than once.
function Collectors.release(player: Player, lingerSeconds: number?)
	local dropoffName = headedTo[player]
	headedTo[player] = nil
	local collector = dropoffName and collectors[dropoffName]
	if not collector or not dropoffName then
		return
	end
	collector.users[player] = nil
	task.delay(lingerSeconds or 0, function()
		if collectors[dropoffName] == collector and next(collector.users) == nil then
			collectors[dropoffName] = nil
			collector.model:Destroy()
		end
	end)
end

-- The collector waiting at `dropoffName`, if any (they take the crate: Jobs/CargoMoves).
function Collectors.modelAt(dropoffName: string): Model?
	local collector = collectors[dropoffName]
	return if collector then collector.model else nil
end

-- The name of the collector waiting at `dropoffName`, or "Collector" if none is there.
function Collectors.nameAt(dropoffName: string): string
	local collector = collectors[dropoffName]
	return if collector then collector.name else "Collector"
end

-- The collector at `dropoffName` reacts: shows `mark` over their head ("" clears it, in
-- `color`) and, given `lookAt`, turns to face it.
function Collectors.react(dropoffName: string, mark: string, color: Color3?, lookAt: Vector3?)
	local collector = collectors[dropoffName]
	if not collector then
		return
	end
	collector.reaction.Text = mark
	collector.reaction.TextColor3 = color or Color3.new(1, 1, 1)
	if lookAt then
		local position = collector.root.Position
		local flat = Vector3.new(lookAt.X, position.Y, lookAt.Z)
		if (flat - position).Magnitude > 0.5 then
			collector.model:PivotTo(CFrame.lookAt(position, flat) * collector.root.CFrame:ToObjectSpace(collector.model:GetPivot()))
		end
	end
end

-- The mark currently over the collector's head at `dropoffName` (nil if none is there). Tests only.
function Collectors.debugMark(dropoffName: string): string?
	local collector = collectors[dropoffName]
	return if collector then collector.reaction.Text else nil
end

-- Sends away every collector nobody is waiting on any more (rather than letting them linger).
-- Tests only.
function Collectors.debugDismissIdle()
	for dropoffName, collector in collectors do
		if next(collector.users) == nil then
			collectors[dropoffName] = nil
			collector.model:Destroy()
		end
	end
end

-- Studio test hook (the same).
Collectors.debugAt = Collectors.modelAt

function Collectors.init(dropoffParts: { BasePart }, deliver: (Player, BasePart) -> ())
	onDeliver = deliver
	for _, part in dropoffParts do
		dropoffs[part.Name] = part
	end
	folder = Instance.new("Folder")
	folder.Name = "Collectors"
	folder.Parent = workspace
	Players.PlayerRemoving:Connect(function(player)
		Collectors.release(player)
	end)
end

return Collectors
