--!strict
-- Street races (server: RaceService): asks whether to race, and for how much; then the countdown, the
-- gates to go through (only this player sees theirs), how they're doing at the top of the screen, and
-- how it went. Names float over the computer-run racers.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Street = require(ReplicatedStorage.Shared.Street)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local GOLD = Color3.fromRGB(255, 204, 51)
local CREAM = Color3.fromRGB(244, 240, 228)
local ASK = "race"

local RaceController = {}

type Going = { name: string, gates: { Vector3 }, goAt: number, count: number, place: number, gate: number }
local player = Players.LocalPlayer
local raceAction = Remotes.func("RaceAction")
local going: Going? = nil
local waiting: { name: string, startsAt: number, count: number }? = nil
local shownGate = 0
local markers: { Instance } = {}
local arrow: Model? = nil
local big: TextLabel
local counted = 0

local function clearGates()
	for _, marker in markers do
		marker:Destroy()
	end
	table.clear(markers)
	arrow = nil
	shownGate = 0
end

local function shape(parent: Instance, size: Vector3, cframe: CFrame, color: Color3, clear: number): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Size, p.CFrame, p.Color, p.Transparency = size, cframe, color, clear
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A gate across the road where they come in, and over it an arrow the way the road goes next.
local function drawGate(gates: { Vector3 }, index: number, from: Vector3, faint: boolean)
	local at = gates[index]
	local way = (at - from) * Vector3.new(1, 0, 1)
	way = if way.Magnitude > 1 then way.Unit else Vector3.zAxis
	local last = index == #gates
	local frame = CFrame.lookAlong(at, way)
	local model = Instance.new("Model")
	model.Name = "RaceGate"
	local clear = if faint then 0.65 else 0
	for _, x in { -19, 19 } do
		shape(model, Vector3.new(1.2, 15, 1.2), frame * CFrame.new(x, 7.5, 0), if last then CREAM else GOLD, clear)
	end
	for i = 0, 7 do
		shape(model, Vector3.new(4.9, 2.4, 0.8), frame * CFrame.new(-17.15 + i * 4.9, 16, 0), if i % 2 == 0 then (if last then Color3.fromRGB(40, 42, 50) else GOLD) else CREAM, clear)
	end
	if not faint and not last then
		local on = (gates[index + 1] - at) * Vector3.new(1, 0, 1)
		if on.Magnitude > 1 then
			local pointer = Instance.new("Model")
			pointer.Name = "Arrow"
			local aim = CFrame.lookAlong(at + Vector3.new(0, 23, 0), on.Unit)
			for _, side in { -1, 1 } do
				shape(pointer, Vector3.new(1.6, 1.6, 8), aim * CFrame.new(side * 2.4, 0, 0) * CFrame.Angles(0, side * math.rad(38), 0), GOLD, 0)
			end
			shape(pointer, Vector3.new(1.6, 1.6, 8), aim * CFrame.new(0, 0, 2.5), GOLD, 0)
			pointer.Parent = model
		end
	end
	model.Parent = workspace
	table.insert(markers, model)
end

local function showGates(race: Going)
	if shownGate == race.gate then
		return
	end
	clearGates()
	shownGate = race.gate
	local character = player.Character
	local here = if character then character:GetPivot().Position else race.gates[1]
	local gate = race.gates[race.gate]
	if not gate then
		return
	end
	local from = race.gates[race.gate - 1] or here
	drawGate(race.gates, race.gate, from, false)
	if race.gates[race.gate + 1] then
		drawGate(race.gates, race.gate + 1, gate, true)
	end
	GpsApp.setEventTarget(gate, if race.gate == #race.gates then "Finish" else "Next gate", GOLD, "race")
	local marks = {}
	for i = race.gate, math.min(#race.gates, race.gate + 3) do
		table.insert(marks, { position = race.gates[i], color = GOLD, label = "", size = if i == race.gate then 18 else 11 })
	end
	GpsApp.setMarks(marks, "race")
end

local function stop()
	going, waiting = nil, nil
	clearGates()
	big.Visible = false
	GpsApp.setMarks({}, "race")
	GpsApp.setEventTarget(nil, nil, nil, "race")
	HudController.setEventLine(nil, "race")
end

local function say(text: string)
	big.Text = text
	big.Visible = true
	big.TextTransparency = 0
end

local function ask(info: any)
	local buyIn = info.buyIn :: number
	local function enter(paid: boolean)
		AskCard.hide(ASK)
		task.spawn(function()
			local ok, entered, why = pcall(function()
				return raceAction:InvokeServer("enter", info.route, paid)
			end)
			if not ok or not entered then
				HudController.notify("danger", "Street race", if ok then why else "No signal. Try again.", 5)
			end
		end)
	end
	local joining = info.joining == true
	AskCard.show(ASK, {
		title = info.name,
		color = GOLD,
		body = if joining
			then (if buyIn > 0 then `They're lining up now. It's {Theme.money(buyIn)} in, and the winner takes the pot.` else "They're lining up now, just for the fun of it.")
			else `Through every gate, first one home wins. {Theme.money(buyIn)} each makes a pot, or race for nothing.`,
		accept = if buyIn > 0 then `Race for {Theme.money(buyIn)}` else "Race",
		alt = if buyIn > 0 and not joining then "Race for free" else nil,
		decline = "Not now",
		expiresAt = workspace:GetServerTimeNow() + 15,
		seconds = 15,
		onAnswer = function(accept, alt)
			if alt then
				enter(false)
			elseif accept then
				enter(true)
			else
				AskCard.hide(ASK)
			end
		end,
	})
end

local function onUpdate(kind: string, info: any)
	if kind == "ask" then
		ask(info)
	elseif kind == "open" then
		-- (only worth hearing about if they could get there)
		local character = player.Character
		if character and (character:GetPivot().Position - info.at).Magnitude < 1400 then
			HudController.notify("info", "Street race", `{info.host} is racing the {info.name}{if info.buyIn > 0 then ` for {Theme.money(info.buyIn)}` else ""}. Get to the line to join.`, 7)
		end
	elseif kind == "waiting" then
		waiting = { name = info.name, startsAt = info.startsAt, count = info.count }
	elseif kind == "grid" then
		stop()
		going = { name = info.name, gates = info.gates, goAt = info.goAt, count = info.count, place = info.count, gate = 1 }
		counted = 0
		if info.night then
			HudController.notify("info", "Night race", "There's more in it after dark, but somebody will call the police.", 6)
		end
	elseif kind == "place" and going then
		going.place = info.place
		-- (this player's own count is quicker; the server's is the one that matters)
		going.gate = math.max(going.gate, info.gate)
	elseif kind == "done" then
		stop()
		local won = info.place == 1
		local text = `{Street.place(info.place)} of {info.of} in {Street.clock(info.tenths)}{if info.best then ", your best time" else ""}.{if info.prize > 0 then ` You won {Theme.money(info.prize)}.` else ""}`
		HudController.notify(if won then "cash" else "info", if won then "You won!" else "Race over", text, 7, won)
	elseif kind == "over" then
		if going or waiting then
			stop()
			if info then
				HudController.notify("info", "Street race", info, 5)
			end
		end
	end
end

local function tag(car: Instance)
	local name = car:GetAttribute("RacerName")
	if typeof(name) ~= "string" or not car:IsA("Model") then
		return
	end
	local chassis = car:WaitForChild("Chassis", 5)
	if not chassis then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "RacerTag"
	gui.Size = UDim2.fromOffset(90, 22)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7.5, 0)
	gui.MaxDistance = 260
	gui.Adornee = chassis :: BasePart
	Theme.label({ Text = name, Font = Theme.Fonts.Bold, TextSize = 16, TextColor3 = GOLD, TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = gui })
	gui.Parent = car
end

local function step()
	local now = workspace:GetServerTimeNow()
	if waiting and not going then
		HudController.setEventLine(`{waiting.name} · {waiting.count} in · starts in {math.max(0, math.ceil(waiting.startsAt - now))}`, "race")
	end
	local race = going
	if not race then
		return
	end
	local left = race.goAt - now
	if left > 0 then
		local number = math.ceil(left)
		if number <= 3 and counted ~= number then
			counted = number
			say(tostring(number))
			Sounds.play("Reload", SoundService, 1)
		end
		HudController.setEventLine(`{race.name} · get ready`, "race")
	else
		if counted ~= -1 then
			counted = -1
			say("GO!")
			Sounds.play("Horn", SoundService, 1)
			task.delay(0.9, function()
				big.Visible = false
			end)
		end
		local character = player.Character
		local gate = race.gates[race.gate]
		if character and gate and race.gate < #race.gates and ((character:GetPivot().Position - gate) * Vector3.new(1, 0, 1)).Magnitude < Config.Races.GateRadius then
			race.gate += 1
		end
		HudController.setEventLine(`{Street.place(race.place)} of {race.count} · gate {race.gate} of {#race.gates} · {Street.clock(math.floor(-left * 10))}`, "race")
	end
	showGates(race)
end

function RaceController.init()
	local gui = Theme.new("ScreenGui", { Name = "Race", ResetOnSpawn = false, DisplayOrder = 4, Parent = player:WaitForChild("PlayerGui") })
	big = Theme.label({
		Text = "",
		Font = Theme.Fonts.Bold,
		TextSize = 96,
		TextColor3 = GOLD,
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(400, 120),
		Visible = false,
		Parent = gui,
	})
	Remotes.event("RaceUpdate").OnClientEvent:Connect(onUpdate)
	-- the drift that's going on (StuntService)
	Remotes.event("StuntUpdate").OnClientEvent:Connect(function(score: number?)
		HudController.setEventLine(if score then `Drifting · {score}` else nil, "stunt")
	end)
	CollectionService:GetInstanceAddedSignal("Vehicle"):Connect(tag)
	for _, car in CollectionService:GetTagged("Vehicle") do
		task.spawn(tag, car)
	end
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since >= 0.1 then
			since = 0
			step()
		end
	end)
end

-- Studio test hook: the race as this player sees it.
function RaceController.debugGoing(): any
	return going
end

return RaceController
