--!strict
-- What a finished tale leaves you with: something to wear (put on in the Tales app) and something that
-- stands by your hideout's door. Which they are is in Shared/Tales (`wear`, `keepsake`).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Tales = require(ReplicatedStorage.Shared.Tales)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local HideoutService = require(script.Parent.Parent.Services.HideoutService)
local PlayerDataService = require(script.Parent.Parent.Services.PlayerDataService)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)

local Keepsakes = {}
local sayEvent = Remotes.event("TaleSay")

local GAP = 0.7
local folder: Folder
local placed: { [Player]: { door: BasePart, key: string, things: { Model } } } = {}

local function finished(player: Player): { Tales.Tale }
	local data = PlayerDataService.get(player)
	local list = {}
	for _, tale in Tales.List do
		local p = data and data.tales.list[tale.id]
		if p and p.done >= #tale.chapters then
			table.insert(list, tale)
		end
	end
	return list
end

-- Puts on whatever they've chosen to wear. (Not over a disguise, or in a memory: those call this after.)
function Keepsakes.dress(player: Player)
	local data = PlayerDataService.get(player)
	local character = player.Character
	local tale = data and Tales.get(data.tales.wear)
	if not character then
		return
	end
	for _, child in character:GetChildren() do
		if child:GetAttribute("TaleWear") then
			child:Destroy()
		end
	end
	if tale and tale.wear and table.find(finished(player), tale) then
		Avatars.wear(character, tale.wear.pieces)
	end
end

-- From the Tales app: a finished tale's clothes, or "" for their own.
function Keepsakes.wear(player: Player, id: unknown): (boolean, string?)
	local data = PlayerDataService.get(player)
	local tale = Tales.get(id)
	if not data or (id ~= "" and not (tale and tale.wear)) then
		return false, "Bad request"
	elseif tale and not table.find(finished(player), tale) then
		return false, "Finish the tale first"
	end
	data.tales.wear = id :: string
	Keepsakes.dress(player)
	return true, nil
end

local function clear(player: Player)
	local mine = placed[player]
	if mine then
		placed[player] = nil
		for _, thing in mine.things do
			thing:Destroy()
		end
	end
end

-- Their things, by the door of the best place they've got.
function Keepsakes.place(player: Player)
	local door = HideoutService.doorOf(player)
	local tales, key = {}, ""
	for _, tale in finished(player) do
		if tale.keepsake then
			table.insert(tales, tale)
			key ..= tale.id
		end
	end
	local mine = placed[player]
	if mine and mine.door == door and mine.key == key then
		return
	end
	clear(player)
	local props = ReplicatedStorage:FindFirstChild("TaleProps")
	if not door or #tales == 0 or not props then
		return
	end
	-- (whichever side of the door is outside, in the open)
	local size = door.Size
	local face = if size.X >= size.Z then door.CFrame else door.CFrame * CFrame.Angles(0, math.rad(90), 0)
	local wide = math.max(size.X, size.Z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { door, folder }
	local out = face
	if workspace:Raycast(face.Position, face.LookVector * 7, params) and not workspace:Raycast(face.Position, -face.LookVector * 7, params) then
		out = face * CFrame.Angles(0, math.pi, 0)
	end
	local things = {}
	local along = wide / 2 + 0.6
	for _, tale in tales do
		local source = props:FindFirstChild(tale.keepsake :: string)
		local broad = if source and source:IsA("Model") then source:GetExtentsSize().X else 1
		local at = out * CFrame.new(along + broad / 2, 1, -2.2)
		along += broad + GAP
		local hit = workspace:Raycast(at.Position, Vector3.new(0, -14, 0), params)
		if source and source:IsA("Model") and hit then
			local copy = source:Clone()
			local foot = CFrame.new(hit.Position) * out.Rotation
			local handle = copy.PrimaryPart :: BasePart
			if source:GetExtentsSize().Y < 1.2 then
				-- (something small, on a stump of its own)
				copy:PivotTo(foot * CFrame.new(0, 2.2, 0))
				PropKit.rod(copy, "Stump", 2.2, 1.7, foot, Color3.fromRGB(150, 106, 74))
			else
				copy:PivotTo(foot)
			end
			handle.Anchored = true
			if tale.keepsake == "BrassLamp" then
				PropKit.light(handle, Color3.fromRGB(255, 210, 140), 16, 1.2)
				local light = handle:FindFirstChildOfClass("PointLight") :: PointLight
				local prompt = PropKit.prompt(handle, "KeepsakeLamp", "Light or put out", "Brass lamp", { hold = 0, reach = 8 })
				prompt.Triggered:Connect(function()
					light.Enabled = not light.Enabled
				end)
			end
			if tale.keepsake == "CardDeck" then
				local prompt = PropKit.prompt(handle, "KeepsakeDeck", "Cut the cards", "Ellis's deck", { hold = 0, reach = 8 })
				prompt.Triggered:Connect(function(who)
					local rank = ({ "ace", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "jack", "queen", "king" })[math.random(13)]
					local suit = ({ "hearts", "spades", "diamonds", "clubs" })[math.random(4)]
					sayEvent:FireClient(who, "", if rank == "queen" and suit == "hearts" then "The queen of hearts. Ellis would like a word." else `The {rank} of {suit}.`)
				end)
			end
			if tale.id == "cards" then
				local prompt = PropKit.prompt(handle, "KeepsakeCard", "Read", "A birthday card", { hold = 0, reach = 8 })
				prompt.Triggered:Connect(function(who)
					sayEvent:FireClient(who, "", Tales.card(function(id)
						return player:GetAttribute(`Ending_{id}`)
					end))
				end)
			end
			copy.Parent = folder
			table.insert(things, copy)
		end
	end
	placed[player] = { door = door, key = key, things = things }
end

function Keepsakes.init()
	folder = Instance.new("Folder")
	folder.Name = "Keepsakes"
	folder.Parent = workspace
	local function joined(player: Player)
		player.CharacterAppearanceLoaded:Connect(function()
			Keepsakes.dress(player)
		end)
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
	PlayerDataService.onLoaded(function(player)
		Keepsakes.dress(player)
	end)
	PlayerDataService.onLeft(clear)
	task.spawn(function()
		while true do
			task.wait(6)
			for _, player in Players:GetPlayers() do
				if PlayerDataService.get(player) then
					Keepsakes.place(player)
				end
			end
		end
	end)
end

-- Studio test hook.
function Keepsakes.debugPlaced(player: Player): number
	return if placed[player] then #placed[player].things else 0
end

return Keepsakes
