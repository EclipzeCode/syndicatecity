--!strict
-- Finding the stories: whoever has something for you is marked on the map and over their head, they ring
-- when there's a new chapter, and K sends lights along the road to where the story is. (UI/TalesApp and
-- UI/Corkboard show the rest; server: TaleBook.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Tales = require(ReplicatedStorage.Shared.Tales)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local TalesApp = require(script.Parent.Parent.UI.TalesApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StoryController = require(script.Parent.StoryController)

local player = Players.LocalPlayer
local F = Theme.Fonts
local GROUP = "tales"
local CALL_SECONDS = 25

-- the lights: how many, how far apart, how far ahead they go, how long for, and how fast they run
local LIGHTS, GAP, SECONDS, SPEED = 16, 26, 7, 70
local LIFT = 1.1

local TalesController = {}

type Waiting = { at: Vector3, color: Color3, glyph: string, who: string }
-- whoever's got something, by their id in the story; and the tale being followed
local waiting: { [string]: Waiting } = {}
local followed: Waiting? = nil
local heads: { [Model]: BillboardGui } = {}

---------------------------------------------------------------------------------------------------
-- Marks
---------------------------------------------------------------------------------------------------

local function emblem(npc: Model, who: string)
	local info = waiting[who]
	local old = heads[npc]
	if not info or not npc.Parent then
		if old then
			old:Destroy()
			heads[npc] = nil
		end
		return
	elseif old then
		return
	end
	local head = npc:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local board = Theme.new("BillboardGui", {
		Name = "TaleEmblem",
		Adornee = head,
		AlwaysOnTop = false,
		LightInfluence = 0,
		MaxDistance = 220,
		Size = UDim2.new(2.1, 14, 2.1, 14),
		StudsOffsetWorldSpace = Vector3.new(0, 3.1, 0),
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	}) :: BillboardGui
	local disc = Theme.new("Frame", { BackgroundColor3 = info.color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.82, 0.82), Parent = board }, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), Theme.ink(2.5) })
	Theme.new("TextLabel", { BackgroundTransparency = 1, Text = info.glyph, Font = F.Bold, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.62, 0.62), Parent = disc })
	heads[npc] = board
end

local function markHeads()
	local story = workspace:FindFirstChild("Story")
	for npc, board in heads do
		if not npc:IsDescendantOf(workspace) or npc:GetAttribute("Veiled") then
			board:Destroy()
			heads[npc] = nil
		end
	end
	for _, npc in if story then story:GetChildren() else {} do
		local who = npc:GetAttribute("Story")
		if npc:IsA("Model") and typeof(who) == "string" and not npc:GetAttribute("Veiled") then
			emblem(npc, who)
		end
	end
end

local function clearHeads()
	for npc, board in heads do
		board:Destroy()
		heads[npc] = nil
	end
end

local function mark(book: any)
	local before = waiting
	waiting, followed = {}, nil
	local marks = {}
	if not book.running then
		local function add(next: any, color: Color3, glyph: string): Waiting
			local one = { at = next.at, color = color, glyph = glyph, who = next.who }
			if not waiting[next.whoId] then
				waiting[next.whoId] = one
				table.insert(marks, { position = next.at, color = color, label = next.who, size = 16 })
			end
			return one
		end
		for _, tale in book.tales do
			if tale.next and (tale.state == "ready" or tale.state == "held") then
				local one = add(tale.next, tale.color, tale.glyph)
				if book.track == tale.id then
					followed = one
				end
			end
		end
		for _, other in book.others do
			add(other.next, Color3.fromRGB(238, 190, 92), "★")
		end
	end
	GpsApp.setMarks(marks :: any, GROUP)
	for who, one in before do
		if not waiting[who] or waiting[who].glyph ~= one.glyph then
			clearHeads()
			break
		end
	end
	markHeads()
end

local fetching, stale = false, false
local function refresh()
	if fetching then
		stale = true
		return
	end
	fetching = true
	repeat
		stale = false
		local ok, view = pcall(function()
			return Remotes.func("GetStory"):InvokeServer()
		end)
		if ok and typeof(view) == "table" and view.book then
			mark(view.book)
		end
	until not stale
	fetching = false
end

---------------------------------------------------------------------------------------------------
-- Follow the lights
---------------------------------------------------------------------------------------------------

type Chevron = { left: Part, right: Part }
local chevrons: { Chevron } = {}
local running = false
local folder: Folder

local function chevron(i: number): Chevron
	local one = chevrons[i]
	if one then
		return one
	end
	local function bar(): Part
		local p = Instance.new("Part")
		p.Name = "Light"
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(0.7, 0.25, 4.2)
		p.Transparency = 1
		p.Parent = folder
		return p
	end
	one = { left = bar(), right = bar() }
	chevrons[i] = one
	return one
end

-- Where `distance` along the path is, and which way it's going there; nil past its end.
local function along(path: { Vector3 }, distance: number): (Vector3?, Vector3)
	for i = 1, #path - 1 do
		local leg = path[i + 1] - path[i]
		local long = leg.Magnitude
		if long > 0.1 then
			if distance <= long then
				return path[i] + leg * (distance / long), leg.Unit
			end
			distance -= long
		end
	end
	return nil, Vector3.zAxis
end

local function ground(p: Vector3, params: RaycastParams, near: number): number
	local hit = workspace:Raycast(Vector3.new(p.X, near + 25, p.Z), Vector3.new(0, -70, 0), params)
	return if hit then hit.Position.Y else near
end

local function afloat(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local vehicle = seat and seat:FindFirstAncestorOfClass("Model")
	return vehicle ~= nil and vehicle:GetAttribute("VehicleType") == "Boat"
end

local function lead(to: Vector3, color: Color3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if running or not root or not character then
		return
	end
	running = true
	GpsApp.ensureMap()
	local from = root.Position
	-- (close by, or in a boat: straight there)
	local path = if (to - from).Magnitude < 140 or afloat(character) then { from, to } else GpsApp.routeBetween(from, to)
	-- flat, so the lights ride on whatever's under them
	for i, p in path do
		path[i] = Vector3.new(p.X, 0, p.Z)
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character, folder, workspace:FindFirstChild("Story") :: any }
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	Sounds.play("Swing", SoundService, 0.5, 0.6)
	local heights: { number } = {}
	local tick, start = 0, os.clock()
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local t = os.clock() - start
		if t >= SECONDS then
			connection:Disconnect()
			for _, one in chevrons do
				one.left.Transparency, one.right.Transparency = 1, 1
			end
			running = false
			return
		end
		-- fades in, and out again at the end
		local shown = math.min(1, t / 0.5, (SECONDS - t) / 1.2)
		tick += 1
		for i = 1, LIGHTS do
			local one = chevron(i)
			-- each runs its own stretch, over and over
			local distance = 10 + ((i - 1) * GAP + t * SPEED) % (LIGHTS * GAP)
			local p, way = along(path, distance)
			if not p then
				one.left.Transparency, one.right.Transparency = 1, 1
				continue
			end
			-- (a third of them looked up each frame)
			if not heights[i] or (tick + i) % 3 == 0 then
				heights[i] = ground(p, params, root.Position.Y)
			end
			local at = CFrame.lookAlong(Vector3.new(p.X, heights[i] + LIFT, p.Z), way)
			one.left.CFrame = at * CFrame.new(-1.15, 0, 0) * CFrame.Angles(0, math.rad(-38), 0)
			one.right.CFrame = at * CFrame.new(1.15, 0, 0) * CFrame.Angles(0, math.rad(38), 0)
			local edge = math.min(1, (distance - 10) / 30, (LIGHTS * GAP + 10 - distance) / 90)
			local clear = 1 - shown * edge * 0.85
			one.left.Transparency, one.right.Transparency = clear, clear
			one.left.Color, one.right.Color = color, color
		end
	end)
end

-- Shows the way to the story: what the mission wants now, or whoever's next in the one they follow.
function TalesController.showTheWay()
	local to, color = StoryController.target()
	if not to and followed then
		to, color = followed.at, followed.color
	end
	if not to then
		-- (following nothing: the nearest)
		local character = player.Character
		local here = if character then character:GetPivot().Position else Vector3.zero
		local best = math.huge
		for _, one in waiting do
			local gap = (one.at - here).Magnitude
			if gap < best then
				best, to, color = gap, one.at, one.color
			end
		end
	end
	if to and color then
		lead(to, color)
	else
		HudController.notify("info", "Tales", "Nobody has anything for you just now. The Tales app says what's next.", 4)
	end
end

function TalesController.running(): boolean
	return running
end

---------------------------------------------------------------------------------------------------

local function onCall(call: any)
	if typeof(call) ~= "table" then
		return
	end
	AskCard.show("tale", {
		title = `{call.name} is calling`,
		color = call.color,
		body = `“{call.line}”`,
		accept = "Show me where",
		decline = "Later",
		expiresAt = workspace:GetServerTimeNow() + CALL_SECONDS,
		seconds = CALL_SECONDS,
		onAnswer = function(accept)
			AskCard.hide("tale")
			if accept then
				GpsApp.ensureMap()
				GpsApp.choosePlace({ name = call.who, kind = "hangout", position = call.at } :: any)
				followed = { at = call.at, color = call.color, glyph = "", who = call.who }
				TalesController.showTheWay()
				task.spawn(function()
					pcall(function()
						Remotes.func("StoryAction"):InvokeServer("track", call.tale)
					end)
				end)
			end
		end,
	})
	task.delay(CALL_SECONDS, AskCard.hide, "tale")
end

function TalesController.init()
	folder = Instance.new("Folder")
	folder.Name = "TaleLights"
	folder.Parent = workspace
	TalesApp.onFollow(function(id: string, target: any)
		if id == "" and not target then
			return
		end
		GpsApp.ensureMap()
		GpsApp.choosePlace({ name = target.who, kind = "hangout", position = target.at } :: any)
	end)
	Remotes.event("TaleCall").OnClientEvent:Connect(onCall)
	Remotes.event("TalesChanged").OnClientEvent:Connect(refresh)
	Remotes.event("TaleClue").OnClientEvent:Connect(function(found: any)
		local tale = Tales.get(found.tale)
		for _, chapter in if tale then tale.chapters else {} do
			if chapter.clue and chapter.clue.id == found.clue then
				HudController.notify("info", `Clue: {chapter.clue.name}`, chapter.clue.text, 8)
			end
		end
	end)

	local context = Instance.new("InputContext")
	context.Name = "TaleKeys"
	local action = Instance.new("InputAction")
	action.Name = "ShowTheWay"
	action.Type = Enum.InputActionType.Bool
	local binding = Instance.new("InputBinding")
	binding.KeyCode = Enum.KeyCode.K
	binding.Parent = action
	action.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() then
			TalesController.showTheWay()
		end
	end)
	action.Parent = context
	context.Parent = player:WaitForChild("PlayerGui")

	-- (reputation and ranks move without a word from the tales, and people stream in and out)
	task.spawn(function()
		local since = math.huge
		while true do
			if since > 20 then
				since = 0
				refresh()
			else
				markHeads()
			end
			task.wait(2)
			since += 2
		end
	end)
end

return TalesController
