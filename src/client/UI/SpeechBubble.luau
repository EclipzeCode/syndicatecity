--!strict
-- Speech bubbles over NPCs' heads: what a contact or collector says shows above them in the
-- world rather than on the phone or a panel, so a line of any length is shown whole. Each
-- bubble is local to this player (a BillboardGui in their PlayerGui), one per NPC: a new line
-- replaces the last. The bubble keeps its size on screen at any distance and wraps long lines.
--
--   SpeechBubble.say(npc, text, { color = ..., hold = true })  -- hold: stays until cleared
--   SpeechBubble.clear(npc, afterSeconds?)

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts

local SpeechBubble = {}

-- widest a bubble gets before its text wraps (pixels), and its text size
local MAX_WIDTH = 300
local TEXT_SIZE = 17

type Bubble = { gui: BillboardGui, label: TextLabel, frame: Frame, token: number }
local bubbles: { [Model]: Bubble } = {}

local function headOf(npc: Model): BasePart?
	local head = npc:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return npc.PrimaryPart
end

local function build(npc: Model, head: BasePart): Bubble
	local gui = Theme.new("BillboardGui", {
		Name = "SpeechBubble",
		Adornee = head,
		-- room for a long line; the bubble sits at the bottom middle and grows upwards
		Size = UDim2.fromOffset(MAX_WIDTH + 20, 260),
		-- above the name tag over their head
		StudsOffsetWorldSpace = Vector3.new(0, 4.4, 0),
		AlwaysOnTop = true,
		ClipsDescendants = false,
		LightInfluence = 0,
		MaxDistance = 140,
		ResetOnSpawn = false,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local frame = Theme.new("Frame", {
		Name = "Bubble",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		Parent = gui,
	}, { Theme.corner(12), Theme.ink(2), Theme.padding(12, 8) })
	local label = Theme.label({
		Font = F.Bold,
		TextSize = TEXT_SIZE,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(),
		Parent = frame,
	})
	-- the tail pointing down at the speaker
	Theme.new("Frame", {
		Name = "Tail",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(14, 14),
		Rotation = 45,
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		ZIndex = 0,
		Parent = gui,
	}, { Theme.ink(2) })
	local bubble = { gui = gui, label = label, frame = frame, token = 0 }
	npc.Destroying:Once(function()
		if bubbles[npc] == bubble then
			bubbles[npc] = nil
		end
		gui:Destroy()
	end)
	return bubble
end

-- How long a line stays up when it isn't held: long enough to read it.
local function readingTime(text: string): number
	return math.clamp(2.5 + (utf8.len(text) or #text) * 0.065, 4, 14)
end

-- Shows `text` over `npc`'s head. `color` tints the text; `hold` keeps it up until clear() or
-- the next line (otherwise it goes after a reading time).
function SpeechBubble.say(npc: Model?, text: string, options: { color: Color3?, hold: boolean? }?)
	if not npc or text == "" then
		return
	end
	local head = headOf(npc)
	if not head then
		return
	end
	local bubble = bubbles[npc]
	if not bubble or not bubble.gui.Parent then
		bubble = build(npc, head)
		bubbles[npc] = bubble
	end
	bubble.token += 1
	local token = bubble.token
	bubble.gui.Adornee = head
	bubble.gui.Enabled = true
	bubble.label.TextColor3 = if options and options.color then options.color else C.Text
	-- as wide as the line needs, up to MAX_WIDTH, then as many rows as it takes
	local bounds = TextService:GetTextSize(text, TEXT_SIZE, F.Bold, Vector2.new(MAX_WIDTH - 24, 10000))
	bubble.label.Size = UDim2.fromOffset(math.ceil(bounds.X) + 4, math.ceil(bounds.Y) + 2)
	Theme.typewrite(bubble.label, text)
	local scale = bubble.frame:FindFirstChildOfClass("UIScale") or Theme.new("UIScale", { Parent = bubble.frame })
	scale.Scale = 0.8
	TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	if not (options and options.hold) then
		task.delay(readingTime(text), function()
			if bubble.token == token then
				bubble.gui.Enabled = false
			end
		end)
	end
end

-- Recolors the line over `npc`'s head (a right or wrong answer) without retyping it.
function SpeechBubble.tint(npc: Model?, color: Color3)
	local bubble = npc and bubbles[npc]
	if bubble then
		bubble.label.TextColor3 = color
	end
end

-- Takes the bubble down, after `afterSeconds` if given (a newer line cancels that).
function SpeechBubble.clear(npc: Model?, afterSeconds: number?)
	local bubble = npc and bubbles[npc]
	if not bubble then
		return
	end
	bubble.token += 1
	local token = bubble.token
	if afterSeconds and afterSeconds > 0 then
		task.delay(afterSeconds, function()
			if bubble.token == token then
				bubble.gui.Enabled = false
			end
		end)
	else
		bubble.gui.Enabled = false
	end
end

return SpeechBubble
