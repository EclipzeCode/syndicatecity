--!strict
-- Dances and hand signals (Shared/Emotes; server: EmoteService): B opens the picker (or the phone's
-- Hangout app does), and every character with an Emote attribute is moved here, on this client. Walking
-- off, jumping or drawing a weapon ends your own. ActionController calls update, before its own
-- poses, so handing over a crate or being arrested always wins.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Emotes = require(ReplicatedStorage.Shared.Emotes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Rig = require(script.Parent.Rig)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local emoteEvent = Remotes.event("Emote")

local EmoteController = {}

local EASE = 0.22
local FAR = 160

type Act = { id: string, from: number, motors: { [string]: Rig.Joint }, last: { [string]: CFrame }, over: number? }
local acts: { [Model]: Act } = {}

local gui: ScreenGui
local panel: Frame
local grid: Frame
local tabs: { [string]: TextButton } = {}
local kind = "signal"

function EmoteController.play(id: string?)
	local character = player.Character
	if not character then
		return
	end
	-- (shown at once; the server's word follows)
	character:SetAttribute("EmoteAt", workspace:GetServerTimeNow())
	character:SetAttribute("Emote", id)
	emoteEvent:FireServer(id or "")
end

local function stopIfMoving()
	local character = player.Character
	local id = character and character:GetAttribute("Emote")
	local emote = Emotes.get(id)
	if not character or not emote then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local busy = character:FindFirstChildOfClass("Tool") ~= nil or humanoid.Jump
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	if busy or (moving and not emote.upper) or (humanoid.SeatPart and not emote.upper) then
		EmoteController.play(nil)
	end
end

function EmoteController.update(busy: (Model) -> boolean)
	stopIfMoving()
	local now = workspace:GetServerTimeNow()
	local eye = workspace.CurrentCamera.CFrame.Position
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character.PrimaryPart
		if not character or not root then
			continue
		end
		local emote = Emotes.get(character:GetAttribute("Emote"))
		local at = (character:GetAttribute("EmoteAt") :: number?) or now
		local act = acts[character]
		if emote and (root.Position - eye).Magnitude < FAR then
			if not act or act.id ~= emote.id or act.over then
				act = { id = emote.id, from = os.clock(), motors = Rig.motorsOf(character), last = if act then act.last else {}, over = nil }
				acts[character] = act
			end
		elseif act and not act.over then
			act.over = os.clock()
		end
		if not act or busy(character) then
			continue
		end
		if act.over then
			-- back to however they were standing
			local left = 1 - (os.clock() - act.over) / EASE
			if left <= 0 then
				acts[character] = nil
				continue
			end
			for joint, pose in act.last do
				local motor = act.motors[joint]
				if motor then
					motor.Transform = motor.Transform:Lerp(pose, left)
				end
			end
		elseif emote then
			local a, b, alpha = Emotes.at(emote, math.max(0, now - at))
			local weight = math.min(1, (os.clock() - act.from) / EASE)
			local seen: { [string]: boolean } = {}
			for _, pose in { a, b } do
				for joint in pose do
					local motor = act.motors[joint]
					if motor and not seen[joint] then
						seen[joint] = true
						local base = motor.Transform
						local want = (a[joint] or base):Lerp(b[joint] or base, alpha)
						motor.Transform = base:Lerp(want, weight)
						act.last[joint] = want
					end
				end
			end
		end
	end
	for character in acts do
		if not character.Parent then
			acts[character] = nil
		end
	end
end

---------------------------------------------------------------------------------------------------
-- The picker
---------------------------------------------------------------------------------------------------

local function paint()
	for _, child in grid:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local seated = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local inCar = seated ~= nil and seated.SeatPart ~= nil
	local first: TextButton? = nil
	for i, emote in Emotes.List do
		if emote.kind == kind then
			local can = emote.upper or not inCar
			local b = Theme.button({ Text = emote.name, TextSize = 14, LayoutOrder = i, TextColor3 = if can then C.Text else C.TextDim, AutoButtonColor = can, Parent = grid })
			b.Activated:Connect(function()
				if can then
					EmoteController.play(emote.id)
					EmoteController.close()
				end
			end)
			first = first or b
		end
	end
	for name, tab in tabs do
		tab.BackgroundColor3 = if name == kind then C.Accent else C.PanelRaised
		tab.TextColor3 = if name == kind then C.Ink else C.Text
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = first
	end
end

function EmoteController.close()
	gui.Enabled = false
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

function EmoteController.open(which: string?)
	kind = which or kind
	gui.Enabled = true
	paint()
end

function EmoteController.init()
	gui = Theme.new("ScreenGui", { Name = "Emotes", ResetOnSpawn = false, Enabled = false, DisplayOrder = 8, Parent = player:WaitForChild("PlayerGui") })
	panel = Theme.panel({ Name = "Panel", Active = true, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(520, 212), Parent = gui })
	Theme.padding(14, 12).Parent = panel
	Theme.new("UISizeConstraint", { MaxSize = Vector2.new(520, 260), Parent = panel })
	for i, tab in { { "signal", "Signals" }, { "dance", "Dances" } } do
		local b = Theme.button({ Text = tab[2], TextSize = 14, Size = UDim2.fromOffset(108, 30), Position = UDim2.fromOffset((i - 1) * 118, 0), Parent = panel })
		b.Activated:Connect(function()
			kind = tab[1]
			paint()
		end)
		tabs[tab[1]] = b
	end
	local shut = Theme.closeButton({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(30, 30), Parent = panel })
	shut.Activated:Connect(EmoteController.close)
	grid = Theme.new("Frame", { Name = "Grid", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 1, -42), Parent = panel })
	Theme.new("UIGridLayout", { CellSize = UDim2.new(0.25, -8, 0, 40), CellPadding = UDim2.fromOffset(10, 9), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	-- (at the wheel B is the boost, bound over this)
	ContextActionService:BindAction("Emotes", function(_, state)
		if state == Enum.UserInputState.Begin and not UserInputService:GetFocusedTextBox() then
			if gui.Enabled then
				EmoteController.close()
			else
				EmoteController.open()
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.B)
end

return EmoteController
