--!strict
-- Front businesses, on screen (server: FrontService): who sees which prompt at a door, the count while
-- a till's being broken into, and the way there when it's yours.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local PhoneController = require(script.Parent.PhoneController)

local player = Players.LocalPlayer
local C = Theme.Colors

local FrontController = {}

type Work = { left: number, name: string }
type Trouble = { name: string, position: Vector3, rooks: boolean, endsAt: number }
local work: Work? = nil
local trouble: Trouble? = nil

local function onPrompt(door: Instance, prompt: ProximityPrompt)
	local mine = door:GetAttribute("Owner") == tostring(player.UserId)
	if prompt.Name == "Break" then
		prompt.Enabled = not mine
	elseif prompt.Name == "Manage" then
		prompt.Enabled = mine
	end
	if prompt.Name == "Manage" or prompt.Name == "Lease" then
		prompt.Triggered:Connect(function()
			PhoneController.open("hideouts")
		end)
	end
end

local function onDoor(door: Instance)
	for _, child in door:GetChildren() do
		if child:IsA("ProximityPrompt") then
			onPrompt(door, child)
		end
	end
	door.ChildAdded:Connect(function(child)
		if child:IsA("ProximityPrompt") then
			onPrompt(door, child)
		end
	end)
end

local function line()
	local text: string? = nil
	if work then
		text = `Breaking into the till · {math.max(0, math.ceil(work.left))}s · stay by the door`
	elseif trouble then
		local left = math.max(0, math.ceil(trouble.endsAt - workspace:GetServerTimeNow()))
		text = if trouble.rooks then `See The Rooks off at {trouble.name} · {left // 60}:{string.format("%02d", left % 60)}` else `Somebody's at the till: {trouble.name} · {left}s`
	end
	HudController.setEventLine(text, "till")
end

-- The way into a syndicate's headquarters: only its own members see the prompt (HqService says which door
-- is theirs).
local function onHqPrompt(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.Enabled = player:GetAttribute("HqDoor") == prompt:GetAttribute("Door")
	end
end

function FrontController.init()
	local function checkHq()
		for _, prompt in CollectionService:GetTagged("HqPrompt") do
			onHqPrompt(prompt)
		end
	end
	checkHq()
	CollectionService:GetInstanceAddedSignal("HqPrompt"):Connect(onHqPrompt)
	player:GetAttributeChangedSignal("HqDoor"):Connect(checkHq)
	for _, door in CollectionService:GetTagged("FrontDoor") do
		onDoor(door)
	end
	CollectionService:GetInstanceAddedSignal("FrontDoor"):Connect(onDoor)
	Remotes.event("Front").OnClientEvent:Connect(function(what: string, info: any, text: string?)
		if what == "break" then
			work = info
		elseif what == "trouble" then
			trouble = info
			GpsApp.setEventTarget(if info then info.position else nil, if info then info.name else nil, C.Danger, "till")
			if text then
				HudController.notify(if info then "danger" else "info", if info then "Trouble at the till" else "The till", text, 8, info ~= nil)
			end
		end
		line()
	end)
	task.spawn(function()
		while true do
			local waited = task.wait(0.25)
			if work then
				work.left -= waited
			end
			if work or trouble then
				line()
			end
		end
	end)
end

return FrontController
