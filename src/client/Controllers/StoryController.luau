--!strict
-- The story on screen (server: StoryService): what the mission wants now in the line at the top and on
-- the GPS, the conversations (ContactController's panel), and J (or the Crew app) to call on whoever's
-- working with you.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local ContactController = require(script.Parent.ContactController)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer
local GROUP = "story"

type View = { title: string, line: string, target: Vector3?, name: string, color: Color3, endsAt: number? }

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
	ContactController.talk(said, function(index: number)
		local ok, reply = pcall(function()
			return answering:InvokeServer(index)
		end)
		return if ok and typeof(reply) == "table" then reply else nil
	end)
end

-- Somebody or something in the story that's only there for one player.
local function onPrompt(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		local whose = prompt:GetAttribute("ForUserId")
		if whose ~= nil and whose ~= player.UserId then
			prompt.Enabled = false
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
