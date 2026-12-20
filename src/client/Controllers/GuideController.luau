--!strict
-- Walks a new player through their first job (server: GuideService). While the Guide player
-- attribute is "active", a card at the top of the screen says the one thing to do next, a pulsing
-- ring marks the button to press (the Phone button, the Contracts icon, Accept, the right answer,
-- Hand over), and a tag marks the car to take (at the edge of the screen, pointing, while it's out of view). It never blocks anything: the player
-- can wander off, and the card works out what's next from where they are. Skip ends it for good.
-- Delivering the job shows what they earned and what the next rank unlocks.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local PhoneController = require(script.Parent.PhoneController)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts

local GuideController = {}

local STEPS = 4
-- how close to a pickup or dropoff (studs) the hint turns from driving to talking
local NEAR = 70
-- closer than this, walking is fine: no need to fetch a car
local WALKABLE = 250

local card: Frame
local stepLabel: TextLabel
local textLabel: TextLabel
local ring: Frame
local ringStroke: UIStroke
local carTag: Frame
local carArrow: Frame
local carTarget: BasePart? = nil
local carTagLabel: TextLabel
local doneCard: Frame
local doneTitle: TextLabel
local doneBody: TextLabel

local job: Types.Contract? = nil
local stage: string? = nil
local passcode: string? = nil
local collector: string? = nil
-- the guide was running when the job in hand was delivered, so the finish card is due
local running = false
local target: GuiObject? = nil

local function pointPosition(name: string, tag: string): Vector3?
	for _, part in CollectionService:GetTagged(tag) do
		if part.Name == name and part:IsA("BasePart") then
			return part.Position
		end
	end
	return nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

-- "Press E" / "Hold E", for what the player is using (`key`: the prompt's, if it isn't E)
local function press(verb: string, key: string?): string
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Touch then
		return `{verb} the button`
	elseif input == Enum.PreferredInput.Gamepad then
		return `{verb} X`
	end
	return `{verb} {key or "E"}`
end

-- The player's own car if it's out, or the closest parking spot that gives a free one.
local function nearestCar(from: Vector3): (BasePart?, boolean)
	local best, bestDistance, own = nil, 1500, false
	for _, car in CollectionService:GetTagged("Vehicle") do
		local body = car:IsA("Model") and car.PrimaryPart
		if body and car:GetAttribute("OwnerUserId") == player.UserId then
			local d = flatDistance(body.Position, from)
			if d < bestDistance then
				best, bestDistance, own = body, d, true
			end
		end
	end
	if best then
		return best, own
	end
	for _, pad in CollectionService:GetTagged(Config.Tags.CarSpawn) do
		if pad:IsA("BasePart") and pad:GetAttribute("VehicleType") == "Sedan" then
			local d = flatDistance(pad.Position, from)
			if d < bestDistance then
				best, bestDistance = pad, d
			end
		end
	end
	return best, own
end

-- A visible button called `name` in one of the conversation panels, or nil.
local function panelButton(guiName: string, panelName: string, matches: (GuiButton) -> boolean): GuiObject?
	local gui = player.PlayerGui:FindFirstChild(guiName)
	local panel = gui and gui:FindFirstChild(panelName)
	if not panel or not (panel :: GuiObject).Visible then
		return nil
	end
	for _, child in panel:GetChildren() do
		if child:IsA("GuiButton") and child.Visible and matches(child) then
			return child
		end
	end
	return nil
end

local function panelOpen(guiName: string, panelName: string): boolean
	local gui = player.PlayerGui:FindFirstChild(guiName)
	local panel = gui and gui:FindFirstChild(panelName)
	return panel ~= nil and (panel :: GuiObject).Visible
end

-- What to do next: the step, the words, the button to ring and the car to tag.
local function nextStep(): (number, string, GuiObject?, BasePart?)
	local contract = job
	if not contract then
		local controls = PhoneController.controls()
		if not controls.open then
			local how = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then "Press P to open your phone" else "Tap your phone to open it"
			return 1, how, controls.phone, nil
		elseif controls.app == "contracts" then
			return 2, "Tap Accept to take the job", controls.accept, nil
		elseif controls.app == "home" then
			return 2, "Tap Contracts to find work", controls.contracts, nil
		end
		return 2, "Go back to the home screen, then tap Contracts", controls.home, nil
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local here = if root then root.Position else Vector3.zero
	local seated = humanoid ~= nil and humanoid.SeatPart ~= nil

	local step, place, spot
	if stage == "pickedUp" then
		step, place = 4, contract.dropoffName
		spot = pointPosition(place, Config.Tags.Dropoff)
	else
		step, place = 3, contract.pickupName
		spot = pointPosition(place, Config.Tags.Pickup)
	end

	if step == 3 and panelOpen("ContactDialogue", "Dialogue") then
		local code = passcode
		local right = code and panelButton("ContactDialogue", "Dialogue", function(button)
			return button:IsA("TextButton") and string.find(string.lower(button.Text), string.lower(code), 1, true) ~= nil
		end)
		return step, `Give the code word from your phone: "{code or "?"}"`, right or nil, nil
	elseif step == 4 and panelOpen("Handover", "Handover") then
		return step, "Hand over the package to get paid", panelButton("Handover", "Handover", function(button)
			return button.Name == "HandOver"
		end), nil
	end

	local getOut = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then "Press F to get out" else "Get out"
	local distance = if spot then flatDistance(here, spot) else math.huge
	if distance <= NEAR then
		if seated then
			return step, if step == 3 then `You're here. {getOut} and find the contact` else `You're here. {getOut} and find {collector or "the collector"}`, nil, nil
		elseif step == 3 then
			return step, `Walk up to the contact. {press("Press")} to talk`, nil, nil
		end
		return step, `Walk up to {collector or "the collector"}. {press("Hold")} to deliver`, nil, nil
	elseif seated then
		return step, `Follow the route on your phone to {place}`, nil, nil
	elseif distance > WALKABLE then
		local car, own = nearestCar(here)
		if car then
			return step, if own then `Get in your car: {press("press", "F")} beside it` else `It's a long walk. {press("Hold")} at the marked spot for a free car`, nil, car
		end
	end
	return step, `Follow the marker to {place}`, nil, nil
end

-- whether something else has the screen (the loading screen, a cell)
local function outOfTheWay(): boolean
	return player.PlayerGui:FindFirstChild("LoadingScreen") ~= nil
		or player:GetAttribute("JailSeconds") ~= nil
		or player:GetAttribute("Escaped") ~= nil
end

local shownText = ""
local pop: UIScale

local function refresh()
	local active = player:GetAttribute("Guide") == "active" and not outOfTheWay()
	card.Visible = active
	if not active then
		target = nil
		carTarget = nil
		return
	end
	running = true
	local step, text, button, car = nextStep()
	target = button
	stepLabel.Text = `FIRST JOB · STEP {step} OF {STEPS}`
	textLabel.Text = text
	-- below the objective while there is one, and beside the phone where the screen is too narrow
	-- for both
	local space = (card.Parent :: ScreenGui).AbsoluteSize.X
	local shift = 0
	local controls = PhoneController.controls()
	if controls.open then
		local free = space - controls.device.AbsoluteSize.X - 32
		shift = math.max(0, (space + math.min(430, space - 32)) / 2 - free)
	end
	card.Position = UDim2.new(0.5, -shift, 0, if job then 66 else 16)
	-- a conversation needs the whole height of a phone's screen: the ring is enough there
	local talking = panelOpen("ContactDialogue", "Dialogue") or panelOpen("Handover", "Handover")
	card.Visible = not (talking and Theme.shortScreen())
	if text ~= shownText then
		shownText = text
		pop.Scale = 0.92
		TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	carTarget = car
	if car then
		carTagLabel.Text = if car:HasTag(Config.Tags.CarSpawn) then "Free car" else "Your car"
	end
end

-- Whether every ancestor of `object` is showing too.
local function onScreen(object: GuiObject): boolean
	local at: Instance? = object
	while at and not at:IsA("LayerCollector") do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		end
		at = at.Parent
	end
	return at ~= nil and (at :: LayerCollector).Enabled
end

-- The ring follows its button every frame (the phone slides, and its pages scroll).
local function moveRing()
	local button = target
	if not button or not onScreen(button) then
		ring.Visible = false
		return
	end
	local wave = (math.sin(os.clock() * 6) + 1) / 2
	local grow = 3 + wave * 5
	local origin = (ring.Parent :: ScreenGui).AbsolutePosition
	local at = button.AbsolutePosition - origin
	ring.Position = UDim2.fromOffset(at.X - grow, at.Y - grow)
	ring.Size = UDim2.fromOffset(button.AbsoluteSize.X + grow * 2, button.AbsoluteSize.Y + grow * 2)
	ringStroke.Transparency = wave * 0.45
	ring.Visible = true
end

-- The car tag sits over its car with the arrow under it, or at the left or right edge of the
-- screen with the arrow pointing that way while the car is out of view.
local function moveCarTag()
	local car = carTarget
	local camera = workspace.CurrentCamera
	if not car or not camera then
		carTag.Visible = false
		return
	end
	local space = (carTag.Parent :: ScreenGui).AbsoluteSize
	local over = car.Position + Vector3.new(0, 7, 0)
	local at = camera:WorldToScreenPoint(over)
	local half = carTag.AbsoluteSize.X / 2
	local margin = half + 34
	if at.Z > 0 and at.X > margin and at.X < space.X - margin and at.Y > 40 and at.Y < space.Y - 40 then
		carTag.Position = UDim2.fromOffset(at.X, at.Y)
		carArrow.Position = UDim2.new(0.5, 0, 1, 14)
		carArrow.Rotation = 90
	else
		local right = camera.CFrame:PointToObjectSpace(over).X > 0
		carTag.Position = UDim2.fromOffset(if right then space.X - margin else margin, space.Y * 0.45)
		local bob = math.sin(os.clock() * 6) * 3
		carArrow.Position = if right then UDim2.new(1, 14 + bob, 0.5, 0) else UDim2.new(0, -14 + bob, 0.5, 0)
		carArrow.Rotation = if right then 0 else 180
	end
	carTag.Visible = true
end

local doneVersion = 0

local function hideDone()
	doneVersion += 1
	doneCard.Visible = false
end

local function showDone(paid: number)
	local ranks = Config.Progression.Ranks
	local index = 1
	for i, rank in ranks do
		index = if rank.Id == player:GetAttribute("Rank") then i else index
	end
	local rank, following = ranks[index], ranks[index + 1]
	doneTitle.Text = `First job done: +{Theme.money(paid)}`
	local text = `You're a {rank.Name}.`
	if following then
		local kindName = following.Name
		for _, kind in Config.Jobs.Kinds do
			kindName = if kind.Rank == following.Id then string.lower(kind.Name) else kindName
		end
		local have = (player:GetAttribute("StreetRep") :: number?) or 0
		text ..= ` Every job earns Street Rep. At {following.StreetRep} you become a {following.Name} and can take {kindName} jobs. You have {have}.`
	end
	doneBody.Text = text .. " There's more work in Contracts."
	doneVersion += 1
	local mine = doneVersion
	doneCard.Visible = true
	local scale = doneCard:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.8
	TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(20, function()
		if doneVersion == mine then
			hideDone()
		end
	end)
end

local function build()
	local gui = Theme.new("ScreenGui", {
		Name = "Guide",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		-- over the phone and the conversation panels, under the full-screen map
		DisplayOrder = 8,
		Parent = player:WaitForChild("PlayerGui"),
	})

	card = Theme.panel({
		Name = "Card",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Theme.new("UISizeConstraint", { MaxSize = Vector2.new(430, math.huge), Parent = card })
	Theme.padding(16, 10).Parent = card
	pop = Theme.new("UIScale", { Parent = card })
	stepLabel = Theme.caption("", { TextColor3 = C.Accent, TextSize = 12, Size = UDim2.new(1, -90, 0, 14), Parent = card })
	textLabel = Theme.label({
		Font = F.Bold,
		TextSize = 17,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -90, 0, 20),
		Position = UDim2.fromOffset(0, 18),
		Parent = card,
	})
	local skip = Theme.button({
		Name = "Skip",
		Text = "Skip",
		TextSize = 13,
		TextColor3 = C.TextDim,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(72, 36),
		Parent = card,
	})
	-- (it can't be undone, so one stray tap isn't enough)
	local sure = 0
	skip.Activated:Connect(function()
		if os.clock() > sure then
			sure = os.clock() + 4
			skip.Text = "Sure?"
			task.delay(4, function()
				skip.Text = "Skip"
			end)
			return
		end
		running = false
		Remotes.event("SkipGuide"):FireServer()
	end)

	ring = Theme.new("Frame", { Name = "Ring", Visible = false, Active = false, BackgroundTransparency = 1, Parent = gui }, { Theme.corner(16) })
	ringStroke = Theme.new("UIStroke", { Color = C.Accent, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = ring })

	carTag = Theme.new("Frame", {
		Name = "CarTag",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(104, 30),
		ZIndex = 0,
		Parent = gui,
	}, { Theme.corner(12), Theme.ink(2.5) })
	carTagLabel = Theme.label({
		Font = F.Bold,
		TextSize = 16,
		TextColor3 = C.OnAccent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = carTag,
	})
	-- a chevron pointing right at rotation 0
	carArrow = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(18, 18),
		Parent = carTag,
	})
	for _, up in { true, false } do
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = C.Accent,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(9, if up then 5 else 13),
			Size = UDim2.fromOffset(15, 5),
			Rotation = if up then 45 else -45,
			Parent = carArrow,
		}, { Theme.corner(2), Theme.ink(1.5) })
	end

	doneCard = Theme.panel({
		Name = "Done",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 72),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Theme.new("UIScale", { Parent = doneCard })
	Theme.new("UISizeConstraint", { MaxSize = Vector2.new(430, math.huge), Parent = doneCard })
	Theme.padding(18, 16).Parent = doneCard
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = doneCard })
	doneTitle = Theme.label({ Font = F.Display, TextSize = 24, TextColor3 = C.Cash, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 28), Parent = doneCard })
	doneBody = Theme.label({
		TextSize = 16,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 20),
		Parent = doneCard,
	})
	local ok = Theme.button({
		Name = "Ok",
		Text = "Got it",
		TextSize = 16,
		BackgroundColor3 = C.Accent,
		TextColor3 = C.OnAccent,
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 40),
		Parent = doneCard,
	})
	ok.Activated:Connect(hideDone)
end

function GuideController.init()
	build()
	Remotes.event("ContractUpdated").OnClientEvent:Connect(function(status: Types.JobStatus, contract: Types.Contract?, details: Types.ContractDetails?)
		-- (nor on someone else's job)
		if not contract or (details and details.host) then
			return
		end
		if status == "accepted" then
			job, stage, collector = contract, "accepted", nil
			passcode = if details then details.passcode else nil
			hideDone()
		elseif status == "pickedUp" then
			stage = "pickedUp"
			collector = if details then details.collector else nil
		elseif status == "rerouted" then
			job, collector = contract, if details then details.collector else nil
		else
			job, stage, passcode, collector = nil, nil, nil, nil
			if status == "delivered" and running then
				running = false
				-- (the rank and Street Rep it earned arrive alongside)
				task.delay(0.6, showDone, (details and details.paid) or contract.payout)
			end
		end
		refresh()
	end)
	player:GetAttributeChangedSignal("Guide"):Connect(refresh)
	RunService.RenderStepped:Connect(function()
		moveRing()
		moveCarTag()
	end)

	-- the contact's first message, once the player can see it
	task.spawn(function()
		while player:GetAttribute("Guide") == nil or outOfTheWay() do
			task.wait(0.5)
		end
		task.wait(1)
		if player:GetAttribute("Guide") == "active" and not job then
			HudController.notify("info", "Unknown number", "You're new in town. I've got a small package that needs moving. Check your Contracts.", 12)
		end
	end)

	task.spawn(function()
		while true do
			refresh()
			task.wait(0.2)
		end
	end)
end

return GuideController
