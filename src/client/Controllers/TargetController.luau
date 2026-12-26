--!strict
-- What you're shooting at, and how it's going:
--   * anybody who has to be knocked out (server: Combat/Fighters, tagged "Fighter") has their name
--     and health over their head. A hit flashes them, knocks the bar about, and leaves a pale
--     stretch where the health was that drains away after it
--   * a car you've been told to stop (a convoy you're after, a story's) has "SHOOT THE VAN" and
--     what's left of it over the top, seen from a way off. Any other car shows a bar for a few
--     seconds after you hit it
--   * the police's cars show theirs while you're wanted, and so does their helicopter
--   * each hit of yours leaves a mark and its damage where it landed (UI/HitMarks)
-- The cars say what they are in attributes: Hunt (a hunt's id), ShootFor (a player's UserId), Ride.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HitMarks = require(script.Parent.Parent.UI.HitMarks)
local Theme = require(script.Parent.Parent.UI.Theme)
local CrashEffects = require(script.Parent.CrashEffects)

local TargetController = {}

local C = Theme.Colors
local F = Theme.Fonts
local player = Players.LocalPlayer

-- how near somebody's bar shows, and how far off a car to be stopped can be seen
local PERSON_RANGE, CAR_RANGE, POLICE_RANGE = 110, 520, 190
-- how long a car that isn't a target keeps its bar after a hit
local CAR_SECONDS = 5
-- health to a segment of a person's bar
local SEGMENT = 25
local PALE = Color3.fromRGB(255, 236, 214)
local FOE = Color3.fromRGB(255, 92, 92)

type Bar = {
	gui: BillboardGui,
	frame: Frame,
	fill: Frame,
	trail: Frame,
	flash: Frame,
	label: TextLabel?,
	pill: Frame?,
	-- what's drawn, 0 to 1: the trail follows the fill down after a moment
	share: number,
	pale: number,
	hitAt: number,
}
type Person = { model: Model, humanoid: Humanoid, bar: Bar, health: number }
type Car = { car: Model, bar: Bar, target: boolean, police: boolean, shownUntil: number, brokenAt: number? }

local people: { [Model]: Person } = {}
local cars: { [Model]: Car } = {}
local hunt: string? = nil
local gui: ScreenGui

local function round(): UICorner
	return Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) })
end

-- The bar itself: a dark track with an ink edge, the pale stretch, the health and a shine on it.
local function newBar(parent: Instance, props: { [string]: any }, color: Color3, segments: number): Bar
	local holder = Theme.new("BillboardGui", { Name = "TargetBar", ResetOnSpawn = false, LightInfluence = 0, Enabled = false, Parent = parent }) :: BillboardGui
	for key, value in props do
		(holder :: any)[key] = value
	end
	local frame = Theme.new("Frame", { Name = "Track", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4), Size = UDim2.new(1, -8, 0, 11), BackgroundColor3 = C.Track, BorderSizePixel = 0, Parent = holder }, {
		round(), Theme.new("UIStroke", { Color = C.Ink, Thickness = 2.5 }),
	})
	local function layer(name: string, tint: Color3, z: number): Frame
		return Theme.new("Frame", { Name = name, BackgroundColor3 = tint, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = frame }, { round() })
	end
	local trail = layer("Trail", PALE, 2)
	local fill = layer("Fill", color, 3)
	Theme.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 190, 204)), Parent = fill })
	for i = 1, segments - 1 do
		Theme.new("Frame", { Name = "Tick", BackgroundColor3 = C.Ink, BackgroundTransparency = 0.45, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(i / segments, 0), Size = UDim2.new(0, 2, 1, 0), ZIndex = 4, Parent = frame })
	end
	local flash = layer("Flash", Color3.new(1, 1, 1), 5)
	flash.BackgroundTransparency = 1
	return { gui = holder, frame = frame, fill = fill, trail = trail, flash = flash, label = nil, pill = nil, share = 1, pale = 1, hitAt = -10 }
end

local function drawBar(bar: Bar, share: number, dt: number, now: number)
	bar.share += (share - bar.share) * math.min(1, dt * 18)
	if now - bar.hitAt > 0.3 then
		bar.pale += (bar.share - bar.pale) * math.min(1, dt * 7)
	end
	bar.pale = math.max(bar.pale, bar.share)
	bar.fill.Size = UDim2.fromScale(math.max(0, bar.share), 1)
	bar.fill.Visible = bar.share > 0.015
	bar.trail.Size = UDim2.fromScale(bar.pale, 1)
	bar.trail.Visible = bar.pale > 0.015
	local since = now - bar.hitAt
	bar.flash.BackgroundTransparency = math.clamp(0.15 + since / 0.16, 0, 1)
	-- (knocked about)
	local kick = math.max(0, 1 - since / 0.28)
	bar.frame.Position = UDim2.new(0.5, math.sin(since * 70) * 5 * kick, 1, -4)
	bar.frame.Rotation = math.sin(since * 55) * 3 * kick
end

---------------------------------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------------------------------

local function blink(model: Model)
	local old = model:FindFirstChild("HitBlink")
	if old then
		old:Destroy()
	end
	local h = Instance.new("Highlight")
	h.Name = "HitBlink"
	h.FillColor = Color3.new(1, 1, 1)
	h.FillTransparency = 0.25
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	game:GetService("TweenService"):Create(h, TweenInfo.new(0.16), { FillTransparency = 1 }):Play()
	game:GetService("Debris"):AddItem(h, 0.17)
end

local function drop(person: Person)
	people[person.model] = nil
	person.bar.gui:Destroy()
end

local function watchPerson(instance: Instance)
	if not instance:IsA("Model") or people[instance] then
		return
	end
	local model = instance :: Model
	local humanoid = model:WaitForChild("Humanoid", 5)
	local head = model:WaitForChild("Head", 5)
	if not humanoid or not humanoid:IsA("Humanoid") or not head or not model:GetAttribute("Foe") or people[model] or not model.Parent then
		return
	end
	local color = (model:GetAttribute("FoeColor") :: Color3?) or FOE
	local bar = newBar(gui, { Size = UDim2.fromOffset(112, 40), StudsOffsetWorldSpace = Vector3.new(0, 2.3, 0), MaxDistance = PERSON_RANGE, Adornee = head }, FOE, math.max(1, math.round(humanoid.MaxHealth / SEGMENT)))
	bar.label = Theme.new("TextLabel", {
		Name = "Name", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 3), Font = F.Heavy, TextSize = 14,
		Text = model:GetAttribute("Foe") :: string, TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.55), Parent = bar.gui,
	}, { Theme.new("UIStroke", { Color = C.Ink, Thickness = 2 }) })
	bar.gui.Enabled = true
	local person: Person = { model = model, humanoid = humanoid, bar = bar, health = humanoid.Health }
	people[model] = person
	humanoid.HealthChanged:Connect(function(health)
		if health < person.health - 0.5 and people[model] == person then
			bar.hitAt = os.clock()
			blink(model)
			if health <= 0 then
				-- (down: the word, and the bar's gone once it's drained)
				local at = CrashEffects.anchor(head.Position)
				CrashEffects.word(at, { "KO!", "DOWN!" }, 0.6)
				game:GetService("Debris"):AddItem(at, 1.2)
				task.delay(0.55, drop, person)
			end
		end
		person.health = health
	end)
end

---------------------------------------------------------------------------------------------------
-- Cars
---------------------------------------------------------------------------------------------------

local function isTarget(car: Model): boolean
	return (hunt ~= nil and car:GetAttribute("Hunt") == hunt) or car:GetAttribute("ShootFor") == player.UserId
end

-- After the player (or could be): a patrol car, or the helicopter.
local function isPolice(car: Model): boolean
	return player:GetAttribute("Wanted") == true and (car:GetAttribute("VehicleType") == "Police" or car:GetAttribute("Craft") ~= nil)
end

local function dropCar(entry: Car)
	cars[entry.car] = nil
	entry.bar.gui:Destroy()
end

local function carBar(car: Model): Car?
	local entry = cars[car]
	local chassis = car.PrimaryPart
	if entry or not chassis then
		return entry
	end
	local target, police = isTarget(car), isPolice(car)
	local flies = car:GetAttribute("Craft") ~= nil
	local bar = newBar(gui, {
		Size = UDim2.fromOffset(if flies then 210 elseif police then 128 else 168, if target or flies then 54 else 24), StudsOffsetWorldSpace = Vector3.new(0, chassis.Size.Y / 2 + (if flies then 9.5 else 7), 0),
		MaxDistance = if police and not flies then POLICE_RANGE else CAR_RANGE, AlwaysOnTop = target or flies, Adornee = chassis,
	}, if police or flies then C.Police else C.HeatLow, if flies then 20 else 10)
	if flies then
		bar.label = Theme.new("TextLabel", {
			Name = "Name", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 14), Font = F.Heavy, TextSize = 15,
			Text = "POLICE HELICOPTER", TextColor3 = C.Police:Lerp(Color3.new(1, 1, 1), 0.6), Parent = bar.gui,
		}, { Theme.new("UIStroke", { Color = C.Ink, Thickness = 2 }) })
	end
	if target then
		local ride = (car:GetAttribute("Ride") :: string?) or "car"
		local pill = Theme.new("Frame", { Name = "Pill", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = C.HeatHigh, BorderSizePixel = 0, Parent = bar.gui }, {
			round(), Theme.new("UIStroke", { Color = C.Ink, Thickness = 2.5 }), Theme.padding(10, 0),
			Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6) }),
		})
		-- (a little sight: a ring and a dot)
		Theme.new("Frame", { Name = "Sight", LayoutOrder = 1, Size = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, Parent = pill }, {
			round(), Theme.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }),
			Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, { round() }),
		})
		bar.label = Theme.new("TextLabel", { Name = "Text", LayoutOrder = 2, BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, Font = F.Heavy, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), Text = `SHOOT THE {string.upper(ride)}`, Parent = pill })
		bar.pill = pill
	end
	bar.share = 1 - ((car:GetAttribute("ShotDamage") :: number?) or 0)
	bar.pale = bar.share
	local made: Car = { car = car, bar = bar, target = target, police = police, shownUntil = 0, brokenAt = nil }
	cars[car] = made
	return made
end

local function findTargets()
	for _, car in CollectionService:GetTagged("Vehicle") do
		if car:IsA("Model") and isTarget(car) and not car:GetAttribute("BrokenDown") and car:IsDescendantOf(workspace) then
			local entry = cars[car]
			if entry and not entry.target then
				dropCar(entry)
			end
			carBar(car)
		elseif car:IsA("Model") and not cars[car] and isPolice(car) and not car:GetAttribute("BrokenDown") and car.PrimaryPart then
			local camera = workspace.CurrentCamera
			if camera and (camera.CFrame.Position - car.PrimaryPart.Position).Magnitude < POLICE_RANGE + 40 then
				carBar(car)
			end
		end
	end
	for _, craft in CollectionService:GetTagged("PoliceHelicopter") do
		if craft:IsA("Model") and not cars[craft] and isPolice(craft) and not craft:GetAttribute("BrokenDown") then
			carBar(craft)
		end
	end
end

local function updateCars(dt: number, now: number)
	for car, entry in cars do
		if not car:IsDescendantOf(workspace) or (entry.target and not isTarget(car)) then
			dropCar(entry)
			continue
		end
		local broken = car:GetAttribute("BrokenDown") == true
		if broken and not entry.brokenAt then
			entry.brokenAt = now
			local label, pill = entry.bar.label, entry.bar.pill
			if label and pill then
				label.Text = "STOPPED!"
				pill.BackgroundColor3 = C.Cash:Lerp(C.Ink, 0.25)
			end
		end
		if entry.brokenAt and now - entry.brokenAt > (if entry.target then 2 else 1) then
			dropCar(entry)
			continue
		end
		entry.bar.gui.Enabled = entry.target or (entry.police and isPolice(car)) or now < entry.shownUntil
		if not entry.bar.gui.Enabled then
			dropCar(entry)
			continue
		end
		-- (its parts are new ones when it's streamed out and in again)
		if car.PrimaryPart and entry.bar.gui.Adornee ~= car.PrimaryPart then
			entry.bar.gui.Adornee = car.PrimaryPart
		end
		drawBar(entry.bar, 1 - ((car:GetAttribute("ShotDamage") :: number?) or 0), dt, now)
		local pill = entry.bar.pill
		if pill then
			pill.Position = UDim2.new(0.5, 0, 0, 4 - math.abs(math.sin(now * 3)) * 3)
		end
	end
end

---------------------------------------------------------------------------------------------------

local function onLanded(target: Model?, at: Vector3, amount: number, down: boolean, kind: string, head: boolean?)
	local look = if head then "head" else kind
	HitMarks.mark(at, look, down)
	-- (nothing got through a vest)
	HitMarks.number(at, if amount < 0.5 then "VEST" else tostring(math.max(1, math.round(amount))), look, down)
	if head and amount >= 0.5 then
		-- (clear of the number, which is as big on screen however far off it is)
		local camera = workspace.CurrentCamera
		local up = if camera then (camera.CFrame.Position - at).Magnitude * 0.065 else 0
		HitMarks.number(at + Vector3.new(0, math.max(1.2, up), 0), "HEADSHOT", look, false)
	end
	if kind == "car" and target and target.Parent then
		local entry = carBar(target)
		if entry then
			entry.bar.hitAt = os.clock()
			entry.shownUntil = os.clock() + CAR_SECONDS
		end
	end
end

-- The hunt they're on (HuntController): its car's marked.
function TargetController.setHunt(id: string?)
	hunt = id
end

function TargetController.init()
	gui = Theme.new("ScreenGui", { Name = "Targets", ResetOnSpawn = false, Parent = player:WaitForChild("PlayerGui") })
	HitMarks.init()
	Remotes.event("HitLanded").OnClientEvent:Connect(onLanded)
	CollectionService:GetInstanceAddedSignal("Fighter"):Connect(watchPerson)
	for _, model in CollectionService:GetTagged("Fighter") do
		task.spawn(watchPerson, model)
	end
	local looked = 0
	RunService.PreRender:Connect(function(dt)
		local now = os.clock()
		for model, person in people do
			if not model:IsDescendantOf(workspace) then
				drop(person)
			else
				drawBar(person.bar, person.humanoid.Health / math.max(1, person.humanoid.MaxHealth), dt, now)
			end
		end
		if now - looked > 0.4 then
			looked = now
			findTargets()
		end
		updateCars(dt, now)
	end)
end

return TargetController
