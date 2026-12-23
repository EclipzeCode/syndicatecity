--!strict
-- A match in the arena (server: ArenaService): the score and the clock at the top of the screen, a
-- count in, and how each round went.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Types = require(ReplicatedStorage.Shared.Types)
local Theme = require(script.Parent.Parent.UI.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local SIDES = { Color3.fromRGB(226, 84, 74), Color3.fromRGB(78, 140, 232) }
local player = Players.LocalPlayer

local ArenaController = {}

local gui: ScreenGui
local board: Frame
local mineChip: TextLabel
local theirsChip: TextLabel
local clockLabel: TextLabel
local namesLabel: TextLabel
local big: TextLabel
local small: TextLabel
local view: Types.ArenaView? = nil
local shown = ""

-- The big words in the middle, popping in.
local function say(text: string, note: string?, color: Color3?)
	local key = text .. (note or "")
	if key == shown then
		return
	end
	shown = key
	big.Text = text
	big.TextColor3 = color or C.Text
	small.Text = note or ""
	big.Visible, small.Visible = text ~= "", note ~= nil
	if text ~= "" then
		local scale = big:FindFirstChildOfClass("UIScale") :: UIScale
		scale.Scale = 1.5
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

local function render()
	local v = view
	gui.Enabled = v ~= nil
	if not v then
		shown = ""
		return
	end
	local left = math.max(0, v.endsAt - workspace:GetServerTimeNow())
	mineChip.Text, theirsChip.Text = tostring(v.mine), tostring(v.theirs)
	mineChip.BackgroundColor3, theirsChip.BackgroundColor3 = SIDES[v.side], SIDES[3 - v.side]
	clockLabel.Text = if v.stage == "fight" then RunRules.clock(left) else "–:––"
	namesLabel.Text = `You{if #v.mates > 0 then ` + {table.concat(v.mates, ", ")}` else ""}  vs  {table.concat(v.foes, ", ")}`
	if v.stage == "count" then
		local seconds = math.ceil(left)
		say(if seconds > 3 or seconds == 0 then "GET READY" else tostring(seconds), `First to {v.of}. Pick your weapon.`, C.Accent)
	elseif v.stage == "fight" then
		say(if left > 0 and (player:GetAttribute("ArenaGo") :: any) then "GO!" else "", nil, C.Accent)
	elseif v.stage == "break" then
		say(v.text or "", nil, C.Text)
	else
		say(v.text or "", `{v.mine} – {v.theirs}`, if v.won then C.Cash elseif v.won == false then C.Danger else C.Text)
	end
end

local function chip(position: UDim2): TextLabel
	return Theme.label({
		Font = F.Display,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = position,
		Size = UDim2.fromOffset(46, 36),
		Parent = board,
	})
end

function ArenaController.init()
	gui = Theme.new("ScreenGui", { Name = "Arena", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Enabled = false, Parent = player:WaitForChild("PlayerGui") })
	board = Theme.panel({ Name = "Board", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(260, 74), Parent = gui })
	mineChip = chip(UDim2.new(0, 38, 0, 9))
	theirsChip = chip(UDim2.new(1, -38, 0, 9))
	for _, label in { mineChip, theirsChip } do
		Theme.corner(10).Parent = label
	end
	clockLabel = Theme.label({ Font = F.Heavy, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(66, 9), Size = UDim2.new(1, -132, 0, 36), Parent = board })
	namesLabel = Theme.label({ TextSize = 12, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(10, 50), Size = UDim2.new(1, -20, 0, 16), Parent = board })
	big = Theme.label({
		Font = F.Display,
		TextSize = 60,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = C.Ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.new(1, 0, 0, 64),
		Parent = gui,
	})
	Theme.new("UIScale", { Parent = big })
	small = Theme.label({
		Font = F.Bold,
		TextSize = 20,
		TextStrokeTransparency = 0.2,
		TextStrokeColor3 = C.Ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.3, 38),
		Size = UDim2.new(1, 0, 0, 26),
		Parent = gui,
	})
	Remotes.event("ArenaUpdate").OnClientEvent:Connect(function(update: Types.ArenaView?)
		local started = update and update.stage == "fight" and (not view or view.stage ~= "fight")
		local counting = update and update.stage == "count" and (not view or view.stage ~= "count")
		view = update
		if counting then
			-- (put there a moment ago: the camera's still looking the old way)
			task.delay(0.15, function()
				local character, camera = player.Character, workspace.CurrentCamera
				if character and camera then
					local at = character:GetPivot()
					camera.CFrame = CFrame.lookAt((at * CFrame.new(0, 4, 13)).Position, (at * CFrame.new(0, 1.5, -10)).Position)
				end
			end)
		end
		if started then
			player:SetAttribute("ArenaGo", true)
			task.delay(1, function()
				player:SetAttribute("ArenaGo", nil)
			end)
		end
		render()
	end)
	RunService.Heartbeat:Connect(function()
		if view then
			render()
		end
	end)
end

return ArenaController
