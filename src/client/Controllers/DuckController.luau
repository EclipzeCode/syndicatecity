--!strict
-- The lucky ducks (Shared/Ducks; server: DuckService): draws the ones nearby that this player hasn't found,
-- which turn to look at them, and picks one up when they walk up to it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Ducks = require(ReplicatedStorage.Shared.Ducks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local HudController = require(script.Parent.HudController)

local SHOW, HIDE = 240, 280

local player = Players.LocalPlayer
local DuckController = {}

local found: { [string]: boolean } = {}
local shown: { [number]: Model } = {}
local template: Model? = nil
local taking = false

-- A squeak, a hop, and it's gone.
local function leave(duck: Model)
	local middle = duck.PrimaryPart :: BasePart
	Sounds.play("Squeak", middle)
	local from = duck:GetPivot()
	local value = Instance.new("NumberValue")
	value.Changed:Connect(function(t)
		duck:PivotTo(from * CFrame.new(0, 5 * t, 0) * CFrame.Angles(0, t * math.pi * 3, 0))
		duck:ScaleTo(math.max(0.05, 1 - t * 0.95))
	end)
	local tween = TweenService:Create(value, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { Value = 1 })
	tween:Play()
	tween.Completed:Wait()
	for _, p in duck:GetChildren() do
		if p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
	task.wait(1)
	duck:Destroy()
	value:Destroy()
end

local function take(index: number)
	taking = true
	local ok, count = pcall(function()
		return Remotes.func("TakeDuck"):InvokeServer(index)
	end)
	taking = false
	local duck = shown[index]
	if not ok or typeof(count) ~= "number" or not duck then
		return
	end
	found[tostring(index)] = true
	shown[index] = nil
	task.spawn(leave, duck)
	HudController.notify("cash", "Lucky duck", if count >= #Ducks.List then "That's every last one of them!" elseif count == 1 then `There are {#Ducks.List - 1} more out there. See the Crew app.` else `{count} of {#Ducks.List} found.`, 5)
end

local function look(root: BasePart)
	local model = template
	if not model then
		return
	end
	local at = root.Position
	for i, duck in Ducks.List do
		local gap = (duck.at - at).Magnitude
		local up = shown[i]
		if up then
			if gap > HIDE or found[tostring(i)] then
				up:Destroy()
				shown[i] = nil
			elseif gap <= Ducks.Reach and not taking then
				task.spawn(take, i)
			end
		elseif gap < SHOW and not found[tostring(i)] then
			local copy = model:Clone()
			copy:PivotTo(CFrame.new(duck.at) * CFrame.Angles(0, i * 0.9, 0))
			copy.Parent = workspace
			shown[i] = copy
		end
	end
end

function DuckController.init()
	task.spawn(function()
		template = ReplicatedStorage:WaitForChild("LuckyDuck", 60) :: Model?
		-- (nil until the save's in)
		while true do
			local ok, list = pcall(function()
				return Remotes.func("GetDucks"):InvokeServer()
			end)
			if ok and typeof(list) == "table" then
				found = list
				break
			end
			task.wait(2)
		end
		while true do
			task.wait(0.2)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				look(root)
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		if next(shown) == nil then
			return
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		for _, duck in shown do
			local at = duck:GetPivot()
			local to = (root.Position - at.Position) * Vector3.new(1, 0, 1)
			if to.Magnitude > 1 and to.Magnitude < 60 then
				duck:PivotTo(at:Lerp(CFrame.lookAlong(at.Position, to.Unit), math.min(1, dt * 5)))
			end
		end
	end)
end

return DuckController
