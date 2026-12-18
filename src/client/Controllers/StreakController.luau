--!strict
-- Collecting the hot streak's pot (server: StreakService): a prompt at the bank's teller and at the
-- player's own crash pad, there only while there's something in the pot (the StreakPot attribute).
-- The phone's Bank app has a button that does the same (BankApp).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local collectStreak = Remotes.func("CollectStreak")

local StreakController = {}

local prompts: { [BasePart]: ProximityPrompt } = {}
local busy = false

-- Asks the server for the pot. Returns whether it was paid.
function StreakController.collect(): boolean
	if busy then
		return false
	end
	busy = true
	local ok, paid, result = pcall(function()
		return collectStreak:InvokeServer()
	end)
	busy = false
	if ok and paid and typeof(result) == "number" then
		HudController.notify("cash", `+{Theme.money(result)}`, "Streak collected, in cash. The next one starts from zero.", 6, true)
		return true
	end
	HudController.notify("info", "Can't collect yet", if ok and typeof(result) == "string" then result else "No signal. Try again.", 5)
	return false
end

local function refresh()
	local pot = (player:GetAttribute("StreakPot") :: number?) or 0
	for part, prompt in prompts do
		local mine = CollectionService:HasTag(part, Config.Tags.Bank) or player:GetAttribute("CrashPad") == part.Name
		prompt.Enabled = pot > 0 and mine
		prompt.ActionText = `Collect {Theme.money(pot)}`
	end
end

local function add(part: Instance)
	if not part:IsA("BasePart") or prompts[part] then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CollectStreak"
	prompt.ObjectText = "Hot streak"
	prompt.KeyboardKeyCode = Enum.KeyCode.T
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonL1
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	-- (below the bank's own prompt, and the crash pad door's two)
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	prompt.UIOffset = Vector2.new(0, -72)
	prompt.Parent = part
	prompt.Triggered:Connect(function()
		StreakController.collect()
	end)
	prompts[part] = prompt
	refresh()
end

function StreakController.init()
	for _, tag in { Config.Tags.Bank, Config.Tags.CrashPad } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(part)
			prompts[part :: BasePart] = nil
		end)
		for _, part in CollectionService:GetTagged(tag) do
			add(part)
		end
	end
	for _, name in { "StreakPot", "CrashPad" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
end

return StreakController
