--!strict
-- The story on screen (server: StoryService): what the mission wants now in the line at the top and on
-- the GPS, the conversations (ContactController's panel), and J (or the Crew app) to call on whoever's
-- working with you.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local HandMap = require(script.Parent.Parent.UI.HandMap)
local ContactController = require(script.Parent.ContactController)
local HudController = require(script.Parent.HudController)
local SceneController = require(script.Parent.SceneController)

local player = Players.LocalPlayer
local GROUP = "story"

type View = { title: string, line: string, target: Vector3?, name: string, color: Color3, endsAt: number?, map: any? }

local StoryController = {}

local view: View? = nil

local function paintLine()
	local v = view
	if not v then
		HudController.setEventLine(nil, GROUP)
		return
	end
	local line = v.line
	if v.endsAt then
		local left = math.max(0, math.ceil(v.endsAt - workspace:GetServerTimeNow()))
		line ..= string.format(" · %d:%02d", left // 60, left % 60)
	end
	HudController.setEventLine(line, GROUP)
end

local function show(v: View?)
	view = v
	-- (a map somebody drew them, to start them off)
	if v and v.map then
		HandMap.show(v.map)
	end
	paintLine()
	if v and v.target then
		GpsApp.setMarks({ { position = v.target, color = v.color, size = 16 } } :: any, GROUP)
		GpsApp.setEventTarget(v.target, v.name, v.color, GROUP)
	else
		GpsApp.setMarks({}, GROUP)
		GpsApp.setEventTarget(nil, nil, nil, GROUP)
	end
end

-- Where the mission wants them, and its color.
function StoryController.target(): (Vector3?, Color3?)
	if view then
		return view.target, view.color
	end
	return nil, nil
end

local answering = Remotes.func("StoryAnswer")

local function talk(said: any)
	if typeof(said) ~= "table" then
		return
	end
	-- the story's own people are filmed (SceneController), with what they say on the card over the answers
	local function film(now: any)
		if now.film and now.npc then
			SceneController.film(now.npc, now.line)
			ContactController.showLine(now.line)
		end
	end
	ContactController.talk(said, function(index: number)
		local ok, reply = pcall(function()
			return answering:InvokeServer(index)
		end)
		local after = if ok and typeof(reply) == "table" then reply else nil
		if after then
			film(after)
		else
			SceneController.endFilm()
		end
		return after
	end)
	film(said)
end

-- Somebody or something in the story that's only there for one player.
local function onPrompt(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		local whose = prompt:GetAttribute("ForUserId")
		if whose ~= nil and whose ~= player.UserId then
			prompt.Enabled = false
			-- (however often the server turns it on)
			prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
				prompt.Enabled = false
			end)
		end
	end
end

-- There's one of everybody. Whoever's off with this player or their partner somewhere (the StoryAway attribute,
-- and the people marked as theirs: Avatars.belongs) isn't at their usual place too, and the ones off with
-- somebody else aren't seen at all: on this screen only.
local gone: { [Model]: boolean } = {}
local function veil(model: Model, on: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if on then 1 else 0
			if d.Name == "HumanoidRootPart" and (on or model:GetAttribute("ForUserId") == nil) then
				d.CanCollide = not on
			end
		elseif d:IsA("ProximityPrompt") then
			d.Enabled = not on
		elseif d:IsA("Decal") then
			d.LocalTransparencyModifier = if on then 1 else 0
		end
	end
end
local function whoIsAway()
	local names = player:GetAttribute("StoryAway")
	local away = if typeof(names) == "string" then string.split(names, " ") else {}
	local desk = player:GetAttribute("Tale_desk")
	if desk then
		table.insert(away, "mags")
		if desk == "june" then
			table.insert(away, "june")
		end
	end
	local story = workspace:FindFirstChild("Story")
	local all = if story then story:GetChildren() else {}
	local function ours(model: Instance): boolean
		local whose = model:GetAttribute("ForUserId")
		return whose == player.UserId or whose == player:GetAttribute("PartnerId")
	end
	for _, model in all do
		local who = model:GetAttribute("Who")
		if who and ours(model) then
			table.insert(away, who)
		end
	end
	for _, model in all do
		local who, whose = model:GetAttribute("Story"), model:GetAttribute("ForUserId")
		if model:IsA("Model") and (whose ~= nil or typeof(who) == "string") then
			local on = if whose ~= nil then not ours(model) else table.find(away, who) ~= nil
			if on or gone[model] then
				veil(model, on)
				gone[model] = if on then true else nil
				model:SetAttribute("Veiled", if on then true else nil)
			end
		end
	end
	for model in gone do
		if not model.Parent then
			gone[model] = nil
		end
	end
end

local calling = false
function StoryController.callHand()
	if calling or not player:GetAttribute("Hand") then
		return
	end
	calling = true
	local ok, done, why = pcall(function()
		return Remotes.func("HandAction"):InvokeServer("call")
	end)
	calling = false
	if not ok or not done then
		HudController.notify("info", "Your crew", if ok then tostring(why) else "No signal", 4)
	end
end

function StoryController.init()
	Remotes.event("StoryUpdate").OnClientEvent:Connect(show)
	Remotes.event("StoryTalk").OnClientEvent:Connect(talk)
	player:GetAttributeChangedSignal("StoryAway"):Connect(whoIsAway)
	player:GetAttributeChangedSignal("Tale_desk"):Connect(whoIsAway)
	player:GetAttributeChangedSignal("PartnerId"):Connect(whoIsAway)
	task.spawn(function()
		local story = workspace:WaitForChild("Story")
		story.ChildAdded:Connect(function()
			task.defer(whoIsAway)
		end)
		story.ChildRemoved:Connect(function()
			task.defer(whoIsAway)
		end)
		while true do
			task.wait(2)
			whoIsAway()
		end
	end)
	CollectionService:GetInstanceAddedSignal("StoryPrompt"):Connect(onPrompt)
	for _, prompt in CollectionService:GetTagged("StoryPrompt") do
		onPrompt(prompt)
	end

	local context = Instance.new("InputContext")
	context.Name = "HandKeys"
	local action = Instance.new("InputAction")
	action.Name = "CallHand"
	action.Type = Enum.InputActionType.Bool
	local binding = Instance.new("InputBinding")
	binding.KeyCode = Enum.KeyCode.J
	binding.Parent = action
	action.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() then
			StoryController.callHand()
		end
	end)
	action.Parent = context
	context.Parent = player:WaitForChild("PlayerGui")

	task.spawn(function()
		while true do
			task.wait(0.5)
			local v = view
			if v and v.endsAt then
				paintLine()
			end
		end
	end)
end

return StoryController
