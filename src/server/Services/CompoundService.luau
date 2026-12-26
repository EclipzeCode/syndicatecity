--!strict
-- The walled lots south of Slackwater as they stand (Tools.SlackForts builds them, tagged CompoundLot;
-- Jobs/Compounds says whose each is). An empty one has its gate open and a price over it. Once somebody
-- has it:
--   the name over the gate is theirs, and a syndicate's has its hall and its flag in place of the house
--   the vault and the lookout's tower stand once they've been added
--   the gate slides open for them and the people they're with, for whoever's inside (nobody gets shut in),
--   and for a police raid
-- What isn't up is kept in ServerStorage.CompoundParts.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Compounds = require(script.Parent.Parent.Jobs.Compounds)

local CFG = Config.Compounds

local CompoundService = {}

local notice = Remotes.event("Notice")
local BUILDINGS = { "House", "Hall", "Tower", "Vault", "Flag" }

type Lot = {
	index: number,
	model: Model,
	-- the middle of the gateway, looking out at the road, and how far the walls go
	frame: CFrame,
	size: Vector3,
	leaf: BasePart?,
	shut: CFrame,
	open: boolean,
	openUntil: number,
	sign: TextLabel?,
	parts: { [string]: Instance },
	doors: { [string]: BasePart },
	-- what it's showing, so it's only changed when that does
	looks: string,
	owner: Compounds.Owner?,
}
local lots: { [number]: Lot } = {}
local store: Folder

local function money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. (string.gsub(text, "^,", ""))
end

local function show(lot: Lot, name: string, up: boolean)
	local thing = lot.parts[name]
	if thing then
		local parent: Instance = if up then lot.model else store
		if thing.Parent ~= parent then
			thing.Parent = parent
		end
	end
end

-- Only the door that's in use says anything.
local function setDoor(door: BasePart?, on: boolean)
	for _, prompt in if door then door:GetChildren() else {} do
		if prompt:IsA("ProximityPrompt") and (prompt.Name == "StashPut" or prompt.Name == "StashTake") then
			prompt.Enabled = on
		end
	end
end

local function dress(lot: Lot, owner: Compounds.Owner?)
	lot.owner = owner
	local looks = if owner then `{owner.kind}|{owner.name}|{owner.vault}|{owner.lookout}|{owner.color}` else ""
	if lot.looks == looks then
		return
	end
	lot.looks = looks
	local hall = owner ~= nil and owner.kind == "stronghold"
	show(lot, "House", not hall)
	show(lot, "Hall", hall)
	show(lot, "Flag", hall)
	show(lot, "Vault", owner ~= nil and owner.vault)
	show(lot, "Tower", owner ~= nil and owner.lookout)
	setDoor(lot.doors.compound, not hall)
	local flag = lot.parts.Flag
	local cloth = flag and flag:FindFirstChild("Cloth", true)
	if cloth and cloth:IsA("BasePart") and owner and owner.color then
		cloth.Color = owner.color
	end
	local board = lot.parts.Hall and lot.parts.Hall:FindFirstChild("HallBoard")
	local over = board and board:FindFirstChildWhichIsA("TextLabel", true)
	if over then
		over.Text = if owner and hall then string.upper(owner.name) else ""
	end
	if lot.sign then
		lot.sign.Text = if not owner then `FOR SALE  {money(Config.Hideouts.Kinds.compound.Price)}` else string.upper(if hall then owner.name else `{owner.name}'s compound`)
	end
end

local function setGate(lot: Lot, open: boolean)
	local leaf = lot.leaf
	if not leaf or lot.open == open then
		return
	end
	lot.open = open
	lot.model:SetAttribute("Open", open)
	local to = if open then lot.shut * CFrame.new(CFG.GateSlide, 0, 0) else lot.shut
	TweenService:Create(leaf, TweenInfo.new(CFG.GateSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = to }):Play()
end

local function within(lot: Lot, at: Vector3): boolean
	local p = lot.frame:PointToObjectSpace(at)
	return math.abs(p.X) < lot.size.X / 2 and p.Z > 0 and p.Z < lot.size.Z and p.Y > -8 and p.Y < 60
end

-- Whether the gate should be open: for its people on either side of it, and for anyone on the inside.
local function wantsOpen(lot: Lot): boolean
	local owner = lot.owner
	if not owner or owner.raided then
		return true
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local at = character and character:GetPivot().Position
		if at and (at - lot.frame.Position).Magnitude < CFG.GateReach and (within(lot, at) or table.find(owner.players, player) ~= nil) then
			return true
		end
	end
	return false
end

local function watchGates()
	local now = os.clock()
	for _, lot in lots do
		if wantsOpen(lot) then
			lot.openUntil = now + CFG.GateHold
			setGate(lot, true)
		elseif now > lot.openUntil then
			setGate(lot, false)
		end
	end
end

local function settle()
	local owners, moved = Compounds.settle()
	for i, lot in lots do
		dress(lot, owners[i])
	end
	for _, owner in moved do
		for _, player in owner.players do
			notice:FireClient(player, "hideout", if owner.kind == "stronghold" then "A lot came free: your syndicate has a stronghold of its own now." else "A lot came free: you've a compound of your own now.")
		end
	end
end

function CompoundService.init()
	store = (ServerStorage:FindFirstChild("CompoundParts") :: Folder?) or Instance.new("Folder")
	store.Name = "CompoundParts"
	store.Parent = ServerStorage
	local n = 0
	for _, model in CollectionService:GetTagged(Config.Tags.CompoundLot) do
		local index = model:GetAttribute("Index")
		local gateway = model:FindFirstChild("Gateway")
		if not model:IsA("Model") or typeof(index) ~= "number" or not gateway or not gateway:IsA("BasePart") then
			continue
		end
		local parts: { [string]: Instance } = {}
		for _, name in BUILDINGS do
			local kept = store:FindFirstChild(`{name}{index}`)
			parts[name] = model:FindFirstChild(name) or kept :: any
		end
		local doors: { [string]: BasePart } = {}
		for _, door in CollectionService:GetTagged(Config.Tags.HideoutDoor) do
			if door:IsA("BasePart") and door:IsDescendantOf(model) then
				doors[door:GetAttribute("Kind") :: string] = door
			end
		end
		local leaf = model:FindFirstChild("GateLeaf")
		-- (its parts hang from the one that's moved)
		local root = if leaf and leaf:IsA("Model") then leaf.PrimaryPart else nil
		local sign = model:FindFirstChild("NameBoard")
		n = math.max(n, index)
		local shut = if root then root.CFrame else CFrame.identity
		lots[index] = {
			index = index,
			model = model,
			frame = gateway.CFrame,
			size = model:GetAttribute("Size") :: Vector3,
			leaf = root,
			shut = shut,
			open = false,
			openUntil = 0,
			sign = sign and sign:FindFirstChildWhichIsA("TextLabel", true),
			parts = parts,
			doors = doors,
			looks = "?",
			owner = nil,
		}
	end
	Compounds.setCount(n)
	settle()
	task.spawn(function()
		local since = 0
		while true do
			since += task.wait(CFG.WatchSeconds)
			if since >= CFG.SettleSeconds then
				since = 0
				settle()
			end
			watchGates()
		end
	end)
end

-- Studio test hooks (see Tools.ServerTestsHideouts)

function CompoundService.debugSettle()
	settle()
	watchGates()
end

function CompoundService.debugLot(index: number): Lot?
	return lots[index]
end

return CompoundService
