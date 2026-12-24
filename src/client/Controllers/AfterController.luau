--!strict
-- What the city's like after a tale, for whoever's finished it: people who've moved on, a stand that's
-- opened, a mill going up again. The server lays them out in ReplicatedStorage.TaleAfter, each with the
-- ending it goes with (Server/Story/Aftermath); this puts the right ones in this player's world.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Cinema = script.Parent.Parent.Cinema
local Actor = (require :: any)(Cinema.Actor)
local Poses = (require :: any)(Cinema.Poses)

local player = Players.LocalPlayer
local AfterController = {}

local NEAR = 130
type Shown = { model: Instance, actors: { any } }
local shown: { [Instance]: Shown } = {}
local veiled: { [string]: boolean } = {}
local folder: Folder

local function wanted(item: Instance): boolean
	local when = item:GetAttribute("When")
	for _, one in string.split(if typeof(when) == "string" then when else "", "|") do
		local id, value = string.match(one, "^(%w+)=(%w+)$")
		if id and (player:GetAttribute(`Ending_{id}`) == value or player:GetAttribute(`Tale_{id}`) == value) then
			local stage = item:GetAttribute("Stage")
			return stage == nil or stage == (player:GetAttribute(`Stage_{id}`) or 1)
		end
		local tale, done = string.match(one, "^(%w+)>(%d+)$")
		if tale and (player:GetAttribute(`Done_{tale}`) or 0) > (tonumber(done) :: number) then
			return true
		end
	end
	return false
end

local function show(item: Instance): Shown
	local copy = item:Clone()
	copy.Parent = folder
	local actors = {}
	for _, who in copy:GetChildren() do
		local kind, at = who:GetAttribute("Kind"), who:GetAttribute("At")
		local source = if typeof(kind) == "string" then Actor.source(kind) else nil
		if source and typeof(at) == "CFrame" then
			local actor = Actor.new(source:Clone(), at, copy)
			if actor then
				actor.pose = Poses[who:GetAttribute("Pose") or "stand"]
				actor:setFace(who:GetAttribute("Face") or "soft")
				if who:GetAttribute("Greets") then
					actor.greets = true
				end
				table.insert(actors, actor)
			end
		end
	end
	return { model = copy, actors = actors }
end

-- What was there before (`Hides`, a name under workspace.TalePlaces) goes, on this screen only.
local function veil(name: string, on: boolean)
	local places = workspace:FindFirstChild("TalePlaces")
	for _, model in if places then places:GetChildren() else {} do
		if model.Name == name then
			for _, p in model:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = if on then 1 else 0
					if on then
						p:SetAttribute("WasSolid", p:GetAttribute("WasSolid") or p.CanCollide)
						p.CanCollide = false
					elseif p:GetAttribute("WasSolid") ~= nil then
						p.CanCollide = p:GetAttribute("WasSolid") == true
					end
				end
			end
		end
	end
end

local function refresh()
	local after = ReplicatedStorage:FindFirstChild("TaleAfter")
	-- (what's hidden for one can be hidden for another: put back first, then hide)
	local hidden: { [string]: boolean } = {}
	for _, item in if after then after:GetChildren() else {} do
		local on, mine = wanted(item), shown[item]
		if on and not mine then
			shown[item] = show(item)
		elseif mine and not on then
			for _, actor in mine.actors do
				actor:destroy()
			end
			mine.model:Destroy()
			shown[item] = nil
		end
		local hides = item:GetAttribute("Hides")
		if typeof(hides) == "string" then
			hidden[hides] = hidden[hides] or on
		end
	end
	for name, on in hidden do
		if on ~= (veiled[name] == true) then
			veiled[name] = on
			veil(name, on)
		end
	end
end

function AfterController.init()
	folder = Instance.new("Folder")
	folder.Name = "After"
	folder.Parent = workspace
	player.AttributeChanged:Connect(function(name)
		if string.match(name, "^Ending_") or string.match(name, "^Stage_") or string.match(name, "^Done_") or string.match(name, "^Tale_") then
			refresh()
		end
	end)
	task.spawn(function()
		local after = ReplicatedStorage:WaitForChild("TaleAfter", 60)
		ReplicatedStorage:WaitForChild("TaleCast", 60)
		if after then
			after.ChildAdded:Connect(function()
				task.defer(refresh)
			end)
			refresh()
		end
		-- (parts of what's hidden come and go as the player gets nearer)
		while true do
			task.wait(3)
			for name, on in veiled do
				if on then
					veil(name, true)
				end
			end
		end
	end)
	RunService.PreSimulation:Connect(function(dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		for _, one in shown do
			for _, actor in one.actors do
				local gap = (actor.at.Position - root.Position).Magnitude
				if gap < NEAR then
					local close = gap < 26
					actor.lookAt = if close then function()
						return root.Position + Vector3.new(0, 1.6, 0)
					end else nil
					-- (a wave, when you come up to them)
					if actor.greets and close ~= actor.greeted then
						actor.greeted = close
						if close then
							local was = actor.pose
							actor:setPose("wave")
							task.delay(2.4, function()
								actor.pose = was
							end)
						end
					end
					actor:step(dt)
				end
			end
		end
	end)
end

return AfterController
