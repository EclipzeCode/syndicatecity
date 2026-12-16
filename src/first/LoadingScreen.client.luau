--!strict
-- Loading screen. Runs from ReplicatedFirst before anything else, so it can't use UI.Theme yet;
-- the colors and fonts below match it. Stays up until the game has loaded and the character has
-- spawned (or a timeout), then fades out.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local TITLE_TOP, TITLE_BOTTOM = "SYNDICATE", "CITY"
local TAGLINE = "CONTRACTS   ·   CARGO   ·   NO QUESTIONS"
local MIN_SECONDS = 2
local MAX_SECONDS = 15

local TIPS = {
	"Press P to open your burner phone and take a contract.",
	"Hold Shift to sprint.",
	"Speeding and driving past patrols raises your heat.",
	"Lose the cops by breaking line of sight. Heat drains faster when they can't see you.",
	"Cash you carry is lost if you get busted.",
	"Cops only bust you when you're slow or stopped. Keep moving.",
}

local INK = Color3.fromRGB(9, 10, 22)
local TEXT = Color3.fromRGB(244, 242, 236)
local TEXT_DIM = Color3.fromRGB(176, 172, 200)
local GOLD = Color3.fromRGB(255, 196, 48) -- Palette.Pickup
local GOLD_PALE = Color3.fromRGB(255, 236, 178)
local GOLD_DEEP = Color3.fromRGB(232, 140, 40)

local player = Players.LocalPlayer
ReplicatedFirst:RemoveDefaultLoadingScreen()

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local gui = new("ScreenGui", {
	Name = "LoadingScreen",
	IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None,
	ResetOnSpawn = false,
	DisplayOrder = 100,
}, nil)

-- (everything is in one CanvasGroup so it all fades out together)
local screen = new("CanvasGroup", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1) }, gui)
-- dusk: a gradient multiplies the frame color, hence the white frame
new("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(13, 13, 34)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(48, 30, 84)),
		ColorSequenceKeypoint.new(0.72, Color3.fromRGB(150, 58, 108)),
		ColorSequenceKeypoint.new(0.88, Color3.fromRGB(244, 128, 84)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 190, 110)),
	}),
}, screen)

-- The skyline: always the same city (its own random numbers), drawn from frames so nothing has to
-- download first. Three rows of towers, darker the nearer they are, that drift at their own speeds.
local rng = Random.new(41)
for _ = 1, 46 do
	local size = rng:NextInteger(1, 3)
	new("Frame", {
		BackgroundColor3 = TEXT,
		BackgroundTransparency = rng:NextNumber(0.3, 0.8),
		Size = UDim2.fromOffset(size, size),
		Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber(0, 0.42)),
	}, screen)
end
local sun = new("Frame", {
	BackgroundColor3 = Color3.new(1, 1, 1),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.66),
	Size = UDim2.fromScale(0.62, 0.62),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
}, screen)
new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, sun)
new("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new(Color3.fromRGB(255, 214, 120), Color3.fromRGB(255, 96, 110)),
	Transparency = NumberSequence.new(0.1, 0.55),
}, sun)

local windows: { Frame } = {}
local LAYERS = {
	{ color = Color3.fromRGB(112, 50, 108), count = 24, low = 0.2, high = 0.42, drift = 0.012, lit = 0 },
	{ color = Color3.fromRGB(54, 32, 82), count = 18, low = 0.14, high = 0.35, drift = 0.024, lit = 0.22 },
	{ color = Color3.fromRGB(18, 16, 42), count = 14, low = 0.08, high = 0.25, drift = 0.04, lit = 0.3 },
}
for _, layer in LAYERS do
	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1.1, 1), Position = UDim2.fromScale(-0.05, 0) }, screen)
	for i = 0, layer.count - 1 do
		local height = rng:NextNumber(layer.low, layer.high)
		local tower = new("Frame", {
			BackgroundColor3 = layer.color,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale((i - 0.05) / layer.count, 1),
			Size = UDim2.fromScale(1 / layer.count * rng:NextNumber(0.8, 1.15), height),
		}, row)
		-- a stepped crown or a mast on some of them
		local crown = rng:NextInteger(1, 4)
		if crown <= 2 then
			new("Frame", {
				BackgroundColor3 = layer.color,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.01),
				Size = if crown == 1 then UDim2.fromScale(0.6, 0.1) else UDim2.new(0, 3, 0.2, 0),
			}, tower)
		end
		if layer.lit > 0 then
			local rows = math.floor(height * 42)
			for r = 1, rows do
				for c = 0, 3 do
					if rng:NextNumber() < layer.lit then
						local window = new("Frame", {
							BackgroundColor3 = if rng:NextNumber() < 0.75 then Color3.fromRGB(255, 208, 120) else Color3.fromRGB(140, 214, 255),
							BackgroundTransparency = rng:NextNumber(0.1, 0.5),
							Position = UDim2.fromScale(0.14 + c * 0.2, r / (rows + 1)),
							Size = UDim2.fromScale(0.11, 0.4 / (rows + 1)),
						}, tower)
						table.insert(windows, window)
					end
				end
			end
		end
	end
	TweenService:Create(row, TweenInfo.new(MAX_SECONDS + 3, Enum.EasingStyle.Linear), { Position = UDim2.fromScale(-0.05 - layer.drift, 0) }):Play()
end
-- shade top and bottom so the words read
local shade = new("Frame", { BackgroundColor3 = INK, Size = UDim2.fromScale(1, 1) }, screen)
new("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.45, 0.78),
		NumberSequenceKeypoint.new(0.7, 0.68),
		NumberSequenceKeypoint.new(1, 0),
	}),
}, shade)

-- The words: laid out for a 900 x 600 window and scaled with the screen, phones included
local center = new("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(900, 600),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
}, screen)
local fit = new("UIScale", {}, center)
local function rescale()
	local size = gui.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		fit.Scale = math.clamp(math.min(size.X / 900, size.Y / 600), 0.3, 1.8)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

-- a line of the title: a dark copy behind for depth, and a gold or white face a sheen runs over
local sheens: { UIGradient } = {}
local function titleLine(words: string, y: number, height: number, top: Color3, bottom: Color3)
	-- (text stops growing at 100, so bigger lines are scaled up)
	local size = math.min(height, 100)
	local function label(offset: number, color: Color3, z: number): TextLabel
		local text = new("TextLabel", {
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBlack,
			Text = words,
			TextColor3 = color,
			TextSize = size,
			Size = UDim2.new(1, 0, 0, size),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, y + offset),
			ZIndex = z,
		}, center)
		new("UIScale", { Scale = height / size }, text)
		return text
	end
	new("UIStroke", { Color = INK, Thickness = 5, LineJoinMode = Enum.LineJoinMode.Round }, label(6, INK, 1))
	local face = label(0, Color3.new(1, 1, 1), 2)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(top, bottom) }, face)
	local gloss = label(0, Color3.new(1, 1, 1), 3)
	table.insert(sheens, new("UIGradient", {
		Rotation = 20,
		Offset = Vector2.new(-1, 0),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.5, 0.15),
			NumberSequenceKeypoint.new(0.58, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, gloss))
end
titleLine(TITLE_TOP, 112, 108, TEXT, Color3.fromRGB(202, 196, 226))
titleLine(TITLE_BOTTOM, 212, 132, GOLD_PALE, GOLD_DEEP)
-- gold rules either side of CITY
for _, side in { -1, 1 } do
	local rule = new("Frame", {
		BackgroundColor3 = GOLD,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, side * 278, 0, 280),
		Size = UDim2.fromOffset(150, 4),
	}, center)
	new("UIGradient", { Transparency = if side < 0 then NumberSequence.new(1, 0) else NumberSequence.new(0, 1) }, rule)
end
new("TextLabel", {
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = TAGLINE,
	TextColor3 = TEXT_DIM,
	TextSize = 17,
	Size = UDim2.new(1, 0, 0, 22),
	Position = UDim2.fromOffset(0, 362),
}, center)

local status = new("TextLabel", {
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "Loading the city…",
	TextColor3 = TEXT,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
	Size = UDim2.fromOffset(400, 20),
	Position = UDim2.fromOffset(190, 446),
}, center)
local percent = new("TextLabel", {
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "0%",
	TextColor3 = GOLD,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Right,
	Size = UDim2.fromOffset(100, 20),
	Position = UDim2.fromOffset(610, 446),
}, center)
local track = new("Frame", {
	BackgroundColor3 = INK,
	BackgroundTransparency = 0.25,
	Size = UDim2.fromOffset(520, 12),
	Position = UDim2.fromOffset(190, 474),
}, center)
new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, track)
new("UIStroke", { Color = TEXT, Transparency = 0.8, Thickness = 1 }, track)
local fill = new("Frame", {
	BackgroundColor3 = Color3.new(1, 1, 1),
	Size = UDim2.fromScale(0, 1),
}, track)
new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fill)
new("UIGradient", { Color = ColorSequence.new(GOLD_DEEP, GOLD_PALE) }, fill)

local tip = new("TextLabel", {
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = TIPS[math.random(#TIPS)],
	TextColor3 = TEXT_DIM,
	TextSize = 17,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	Size = UDim2.fromOffset(640, 48),
	Position = UDim2.fromOffset(130, 512),
}, center)

gui.Parent = player:WaitForChild("PlayerGui")
rescale()

-- rotate tips while loading
local done = false
task.spawn(function()
	local i = table.find(TIPS, tip.Text) or 1
	while not done do
		task.wait(4)
		if done then
			break
		end
		i = i % #TIPS + 1
		local fadeOut = TweenService:Create(tip, TweenInfo.new(0.25), { TextTransparency = 1 })
		fadeOut:Play()
		fadeOut.Completed:Wait()
		tip.Text = TIPS[i]
		TweenService:Create(tip, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
	end
end)

-- the sheen over the title, and lights going on and off across the city
task.spawn(function()
	while not done do
		for _, sheen in sheens do
			sheen.Offset = Vector2.new(-1, 0)
			TweenService:Create(sheen, TweenInfo.new(1.3, Enum.EasingStyle.Sine), { Offset = Vector2.new(1, 0) }):Play()
		end
		task.wait(3)
	end
end)
task.spawn(function()
	while not done do
		local window = windows[math.random(#windows)]
		TweenService:Create(window, TweenInfo.new(0.5), { BackgroundTransparency = if window.BackgroundTransparency > 0.7 then 0.2 else 0.95 }):Play()
		task.wait(0.12)
	end
end)

-- Progress: half for the game loading, half for the asset queue draining and the character
-- spawning. The bar only ever moves forward.
local started = os.clock()
local peakQueue = math.max(ContentProvider.RequestQueueSize, 1)
local shown = 0
while true do
	local elapsed = os.clock() - started
	local queue = ContentProvider.RequestQueueSize
	peakQueue = math.max(peakQueue, queue)
	local loaded = game:IsLoaded()
	local character = player.Character
	local spawned = character ~= nil and character:FindFirstChild("HumanoidRootPart") ~= nil
	local target = (if loaded then 0.5 else 0.25 * math.min(elapsed / 4, 1))
		+ 0.3 * (1 - queue / peakQueue)
		+ (if spawned then 0.2 else 0)
	shown = math.max(shown, math.min(target, 1))
	TweenService:Create(fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(shown, 1) }):Play()
	percent.Text = `{math.floor(shown * 100)}%`
	status.Text = if not loaded then "Loading the city…" elseif not spawned then "Finding you a room at the motel…" else "Almost there…"
	if (loaded and spawned and queue < 5 and elapsed >= MIN_SECONDS) or elapsed >= MAX_SECONDS then
		break
	end
	task.wait(0.1)
end

done = true
TweenService:Create(fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(1, 1) }):Play()
percent.Text = "100%"
status.Text = "Welcome to Syndicate City"
task.wait(0.5)
-- the title comes toward you as the screen clears
TweenService:Create(fit, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = fit.Scale * 1.12 }):Play()
TweenService:Create(screen, TweenInfo.new(0.8), { GroupTransparency = 1 }):Play()
task.wait(0.85)
gui:Destroy()
