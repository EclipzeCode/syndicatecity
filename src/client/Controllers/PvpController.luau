--!strict
-- Other players, for fighting (server: PvpService): a tag over anyone you could go after and why,
-- where a hit on you came from, whether yours landed, and why you can't attack somebody. Your own
-- side of it (that you're exposed, your vest) is on the status panel (HudController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local Theme = require(script.Parent.Parent.UI.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local player = Players.LocalPlayer

local PvpController = {}

-- how far off a tag can be seen (never through walls)
local TAG_DISTANCE = 240
local TAGS: { [string]: { text: string, color: Color3 } } = {
	cargo = { text = "HIGH-RISK CARGO", color = C.Pickup },
	marked = { text = "PRICE ON THEIR HEAD", color = C.Danger },
	wanted = { text = "WANTED", color = C.Wanted },
	attacker = { text = "ATTACKER", color = C.Danger },
}
local OPPONENT = { text = "OPPONENT", color = C.Danger }
-- a hit's arrow stays this long
local HURT_SECONDS = 1.6

local gui: ScreenGui
local tags: { [Player]: BillboardGui } = {}

local function rankIndex(who: Player): number
	for i, rank in Config.Progression.Ranks do
		if rank.Id == who:GetAttribute("Rank") then
			return i
		end
	end
	return 1
end

local function canFight(who: Player): boolean
	for i, rank in Config.Progression.Ranks do
		if rank.Id == Config.Pvp.MinRank then
			return rankIndex(who) >= i
		end
	end
	return false
end

local function withYou(who: Player): boolean
	local outfit = who:GetAttribute("Outfit")
	return who:GetAttribute("PartnerId") == player.UserId
		or player:GetAttribute("PartnerId") == who.UserId
		or (outfit ~= nil and outfit == player:GetAttribute("Outfit"))
end

local function newTag(): BillboardGui
	local tag = Theme.new("BillboardGui", {
		Name = "PvpTag",
		Size = UDim2.fromOffset(150, 22),
		StudsOffsetWorldSpace = Vector3.new(0, 4.4, 0),
		MaxDistance = TAG_DISTANCE,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Parent = gui,
	})
	local pill = Theme.new("Frame", {
		Name = "Pill",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		BorderSizePixel = 0,
		Parent = tag,
	}, { Theme.corner(10), Theme.padding(9, 0) })
	Theme.label({
		Name = "Text",
		Font = F.Heavy,
		TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		Parent = pill,
	})
	return tag
end

local function updateTags()
	local able = canFight(player) and not player:GetAttribute("Jailed")
	for _, other in Players:GetPlayers() do
		if other == player then
			continue
		end
		local why = other:GetAttribute("PvpFair") :: string?
		local def = why and TAGS[why]
		-- (in the arena it's only about who's on the other side)
		local arena = player:GetAttribute("Arena")
		if arena or other:GetAttribute("Arena") then
			def = if arena and other:GetAttribute("Arena") == arena and other:GetAttribute("ArenaSide") ~= player:GetAttribute("ArenaSide") then OPPONENT else nil
		end
		local head = other.Character and other.Character:FindFirstChild("Head")
		local tag = tags[other]
		if not def or not head or (def ~= OPPONENT and (not able or withYou(other) or other:GetAttribute("PvpSafe"))) then
			if tag then
				tag.Enabled = false
			end
			continue
		end
		if not tag then
			tag = newTag()
			tags[other] = tag
		end
		tag.Adornee = head
		tag.Enabled = true
		local pill = tag:FindFirstChild("Pill") :: Frame
		pill.BackgroundColor3 = def.color
		;(pill:FindFirstChild("Text") :: TextLabel).Text = def.text
	end
end

-- A red wedge around the middle of the screen, on the side the hit came from.
local function showHurt(from: Vector3?)
	local camera = workspace.CurrentCamera
	if not from or not camera then
		return
	end
	local ring = Theme.new("Frame", {
		Name = "Hurt",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 300),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local wedge = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(92, 9),
		BackgroundColor3 = C.Danger,
		BorderSizePixel = 0,
		Parent = ring,
	}, { Theme.corner(5), Theme.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0),
			NumberSequenceKeypoint.new(0.7, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}) })
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local age = (os.clock() - started) / HURT_SECONDS
		if age >= 1 or not ring.Parent then
			connection:Disconnect()
			ring:Destroy()
			return
		end
		local way = camera.CFrame:VectorToObjectSpace(from - camera.CFrame.Position)
		ring.Rotation = math.deg(math.atan2(way.X, -way.Z))
		wedge.BackgroundTransparency = math.max(0, age * 2 - 1)
	end)
end

-- Four short strokes around the pointer: it landed. Bigger and red when they go down.
local function showHit(down: boolean)
	local at = UserInputService:GetMouseLocation()
	local color = if down then C.Danger else Color3.new(1, 1, 1)
	local holder = Theme.new("Frame", {
		Name = "Hit",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(at.X, at.Y),
		Size = UDim2.fromOffset(if down then 40 else 26, if down then 40 else 26),
		BackgroundTransparency = 1,
		Rotation = 45,
		Parent = gui,
	})
	local fade = TweenInfo.new(if down then 0.5 else 0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for i, spot in { Vector2.new(0.5, 0.12), Vector2.new(0.88, 0.5), Vector2.new(0.5, 0.88), Vector2.new(0.12, 0.5) } do
		local stroke = Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(spot.X, spot.Y),
			Size = if i % 2 == 1 then UDim2.new(0, 3, 0.3, 0) else UDim2.new(0.3, 0, 0, 3),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Parent = holder,
		})
		TweenService:Create(stroke, fade, { BackgroundTransparency = 1 }):Play()
	end
	task.delay(fade.Time, function()
		holder:Destroy()
	end)
end

function PvpController.init()
	gui = Theme.new("ScreenGui", {
		Name = "Pvp",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 3,
		Parent = player:WaitForChild("PlayerGui"),
	})
	Remotes.event("PvpUpdate").OnClientEvent:Connect(function(kind: string, value: any)
		if kind == "blocked" then
			HudController.notify("info", "Can't attack them", value, 3)
		elseif kind == "gadget" then
			HudController.notify("info", "Not now", value, 2.5)
		elseif kind == "hurt" then
			showHurt(value)
		elseif kind == "hit" then
			showHit(value == true)
		end
	end)
	Players.PlayerRemoving:Connect(function(other)
		if tags[other] then
			tags[other]:Destroy()
			tags[other] = nil
		end
	end)
	task.spawn(function()
		while true do
			updateTags()
			task.wait(0.4)
		end
	end)
end

return PvpController
