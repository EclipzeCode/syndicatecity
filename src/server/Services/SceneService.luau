--!strict
-- When a cutscene's played, and for whom: works out where its places are, keeps whoever's watching from
-- being hurt, robbed or arrested till it's over, and passes on the answer if it ends in one.
-- Client: SceneController plays it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RoadGraph = require(script.Parent.Parent.Navigation.RoadGraph)
local Scenes = require(ReplicatedStorage.Shared.Scenes)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local TaleService = require(script.Parent.TaleService)
local TaleSets = require(script.Parent.Parent.Story.TaleSets)
local StreetProps = require(script.Parent.Parent.Vehicles.StreetProps)

local SceneService = {}

export type Options = {
	-- the middle of it, for "here:" places
	here: CFrame?,
	-- a memory's own places
	set: { [string]: CFrame }?,
	options: { string }?,
	-- whoever else is there to see it
	friends: { Player }?,
}
type Showing = { key: number, scene: Scenes.Scene, owner: Player, options: { string }?, done: (answer: number?, played: boolean) -> () }

local start = Remotes.event("SceneStart")
local over = Remotes.event("SceneOver")
local showing: { [Player]: Showing } = {}
local count = 0
-- longer than any scene could take past its own length: skipping's quicker, and answers take as long as they like
local GRACE, ANSWER = 20, 240

function SceneService.watching(player: Player): boolean
	return showing[player] ~= nil
end

-- On the ground there, facing the nearest road.
function SceneService.standing(at: Vector3): CFrame
	local ground = StreetProps.ground(at)
	local node = RoadGraph.nodes[RoadGraph.nearest(at)]
	local look = if node then (node.position - ground) * Vector3.new(1, 0, 1) else Vector3.zAxis
	return CFrame.lookAlong(ground, if look.Magnitude > 1 then look.Unit else Vector3.zAxis)
end

-- Where a place is: "pier" (Missions.Places), "cottage:Shore" (Server/Tales/TalePlaces), "set:Lamp", or "here:".
function SceneService.place(name: string, set: { [string]: CFrame }?, here: CFrame?): CFrame
	local known = (Missions.Places :: any)[name]
	if known then
		if known.look then
			return CFrame.lookAlong(StreetProps.ground(known.at), known.look)
		end
		return SceneService.standing(known.at)
	end
	local id, spot = string.match(name, "^(%a+):(.*)$")
	assert(id and spot, `{name} isn't a place`)
	if id == "here" then
		return here or CFrame.identity
	elseif id == "set" then
		local at = set and set[spot]
		assert(at, `the set has no {spot}`)
		return at
	end
	return TaleService.spot(id, spot)
end

local function release(player: Player)
	player:SetAttribute("InScene", nil)
	PoliceService.leaveAlone(player, false)
	if player.Parent == Players then
		player.ReplicationFocus = nil
	end
	local character = player.Character
	local shield = character and character:FindFirstChild("SceneShield")
	if shield then
		shield:Destroy()
	end
end

local function protect(player: Player)
	player:SetAttribute("InScene", true)
	PoliceService.leaveAlone(player, true)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid then
		if humanoid.SeatPart then
			humanoid.Sit = false
		end
		local shield = Instance.new("ForceField")
		shield.Name = "SceneShield"
		shield.Visible = false
		shield.Parent = character
	end
end

local function finish(player: Player, answer: number?, played: boolean)
	local mine = showing[player]
	if mine then
		showing[player] = nil
		release(player)
		mine.done(answer, played)
	end
end

-- Plays a scene for its owner and any friends with them. `done` gets the answer they gave (if there were
-- any), and whether it played at all.
function SceneService.play(owner: Player, id: string, o: Options, done: (answer: number?, played: boolean) -> ())
	local scene = Scenes.get(id)
	assert(scene, `no scene called {id}`)
	if showing[owner] then
		return
	end
	-- (one that cuts away to a memory's place while they're somewhere else: up for as long as it lasts)
	local cutaway: TaleSets.Set? = nil
	local spots = o.set
	if scene.set and not spots then
		local mine = TaleSets.make(scene.set, 80 + owner.UserId % 40)
		mine.model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
		mine.model:AddPersistentPlayer(owner)
		for _, friend in o.friends or {} do
			mine.model:AddPersistentPlayer(friend)
		end
		cutaway, spots = mine, mine.spots
		local after = done
		done = function(answer, played)
			mine.model:Destroy()
			after(answer, played)
		end
		-- (if they leave partway)
		task.delay(Scenes.seconds(scene) + GRACE + ANSWER, mine.model.Destroy, mine.model)
	end
	local places: { [string]: CFrame } = { ["here:"] = o.here or CFrame.identity }
	for _, name in Scenes.spots(scene) do
		places[name] = SceneService.place(name, spots, o.here)
	end
	count += 1
	local key = count
	local lasts = Scenes.seconds(scene) + GRACE + (if o.options then ANSWER else 0)
	local list = { owner }
	for _, friend in o.friends or {} do
		if friend ~= owner and not showing[friend] and friend.Parent then
			table.insert(list, friend)
		end
	end
	-- (the picture's wherever the scene is, which may be a way off from where they're standing)
	local first: Scenes.Cast? = nil
	for _, one in scene.cast do
		if not first or (cutaway and string.sub(first.at[1], 1, 4) == "set:") then
			first = one
		end
	end
	local middle = if first then places[first.at[1]] or places["here:"] else places["here:"]
	for _, player in list do
		local mine: Showing = {
			key = key, scene = scene, owner = owner, options = if player == owner then o.options else nil,
			done = if player == owner then function(answer, played)
				for other, view in showing do
					if view.key == key then
						over:FireClient(other)
					end
				end
				if played then
					local data = PlayerDataService.get(owner)
					if data then
						data.tales.seen[id] = true
					end
				end
				done(answer, played)
			end else function() end,
		}
		showing[player] = mine
		protect(player)
		task.spawn(function()
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and (root.Position - middle.Position).Magnitude > 120 then
				local focus = Instance.new("Part")
				focus.Name = "SceneFocus"
				focus.Anchored, focus.CanCollide, focus.CanQuery, focus.CanTouch = true, false, false, false
				focus.Transparency = 1
				focus.CFrame = middle
				focus.Parent = workspace
				task.delay(lasts + 5, focus.Destroy, focus)
				player.ReplicationFocus = focus
				pcall(function()
					player:RequestStreamAroundAsync(middle.Position, 4)
				end)
			end
			if showing[player] == mine then
				start:FireClient(player, { key = key, id = id, places = places, owner = owner, options = o.options })
			end
			task.delay(lasts, function()
				if showing[player] == mine then
					finish(player, nil, false)
				end
			end)
		end)
	end
end

-- Lets go of anybody who's watching something (they've put the mission down).
function SceneService.stop(player: Player)
	local mine = showing[player]
	if mine then
		showing[player] = nil
		release(player)
	end
end

-- Watches one again, from the Tales app. Returns why not.
function SceneService.again(player: Player, id: unknown): (boolean, string?)
	local scene = Scenes.get(id)
	local data = PlayerDataService.get(player)
	if not scene or not data or not data.tales.seen[scene.id] then
		return false, "You haven't seen that one"
	elseif showing[player] then
		return false, "One at a time"
	end
	local set: TaleSets.Set? = nil
	local memory = scene.set
	if memory and scene.id ~= "cardsHand" then
		-- (a slot of its own, out past the ones being played)
		set = TaleSets.make(memory, 40 + player.UserId % 40)
		if scene.burning then
			TaleSets.burnSet(set :: any)
		end
	end
	SceneService.play(player, scene.id, { set = set and set.spots, here = player.Character and player.Character:GetPivot() * CFrame.new(0, -3, 0) }, function()
		if set then
			set.model:Destroy()
		end
	end)
	return true, nil
end

function SceneService.init()
	Remotes.event("SceneDone").OnServerEvent:Connect(function(player: Player, key: unknown, answer: unknown)
		local mine = showing[player]
		if not mine or mine.key ~= key then
			return
		end
		local options = mine.options
		local picked = if options and typeof(answer) == "number" and options[answer] then answer else nil
		finish(player, picked, true)
	end)
	PlayerDataService.onLeft(function(player)
		showing[player] = nil
	end)
end

-- Studio test hook.
function SceneService.debugShowing(player: Player): Showing?
	return showing[player]
end

return SceneService
