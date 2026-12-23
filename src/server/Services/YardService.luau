--!strict
-- Things to do in Ironhold's yard (built by Tools/Justice; numbers in Config.Yard, the sums in
-- Shared/YardRules; client: YardController). Doing them takes time off a sentence, up to a share of
-- it (JailService.goodBehavior), so an inmate can earn their way out sooner.
--
--   basketball   pick a ball up (or run onto it), hold to fill the meter and let go in the green. The
--                server throws it: a good release drops in, anything else comes up short or long.
--                Baskets count on the scoreboard; a three is worth more
--   the bench, the bars and the heavy bag   hit the button as the marker crosses the green; so many
--                reps make a set
--
-- What it finds in the map: balls' homes (Tags.YardBall), rims (Tags.YardRim), workout spots
-- (Tags.YardSpot, with a Kind; the bar or bag that moves is a model beside it) and the scoreboard
-- (Tags.YardBoard).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local YardRules = require(ReplicatedStorage.Shared.YardRules)
local Analytics = require(script.Parent.Parent.Analytics)
local JailService = require(script.Parent.JailService)

local CFG = Config.Yard
local TAGS = Config.Tags

local YardService = {}

type Ball = {
	part: BasePart,
	home: CFrame,
	prompt: ProximityPrompt,
	holder: Player?,
	weld: Weld?,
	-- in the air from a shot: who threw it, from how far out, at which rim, and where it was last
	shot: { player: Player, distance: number, rim: Vector3, last: Vector3, at: number }?,
	shooter: Player?,
	freeSince: number,
}
type Work = {
	spot: BasePart,
	kind: string,
	reps: number,
	last: number,
	base: CFrame,
	moving: Model?,
	rest: CFrame?,
	hands: { Instance },
	beat: number,
}

local balls: { Ball } = {}
local working: { [Player]: Work } = {}
local taken: { [BasePart]: Player } = {}
local points: { [Player]: number } = {}
local yard = Remotes.event("Yard")

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function able(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 and rootOf(player) then humanoid else nil
end

local function heldBy(player: Player): Ball?
	for _, ball in balls do
		if ball.holder == player then
			return ball
		end
	end
	return nil
end

-- Points a hand at an attachment (an IKControl: R15 only; others just stand there).
local function reach(player: Player, side: string, target: Attachment): Instance?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local arm = character and character:FindFirstChild(side .. "UpperArm")
	local hand = character and character:FindFirstChild(side .. "Hand")
	if not (humanoid and arm and hand) then
		return nil
	end
	local ik = Instance.new("IKControl")
	ik.Name = "YardReach"
	ik.Type = Enum.IKControlType.Position
	ik.ChainRoot = arm
	ik.EndEffector = hand
	ik.Target = target
	ik.SmoothTime = 0.04
	ik.Parent = humanoid
	return ik
end

local function attach(part: BasePart, name: string, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = at
	a.Parent = part
	return a
end

-- Time off for `player`, and telling them how it went.
local function reward(player: Player, seconds: number, what: string)
	local off = JailService.goodBehavior(player, seconds)
	yard:FireClient(player, "reward", { off = off, text = what, jailed = JailService.isJailed(player) })
end

---------------------------------------------------------------------------------------------------
-- The scoreboard
---------------------------------------------------------------------------------------------------

local function writeBoard()
	local rows = {}
	for player, score in points do
		if player.Parent == Players then
			table.insert(rows, { name = player.DisplayName, score = score })
		end
	end
	table.sort(rows, function(a, b)
		return a.score > b.score
	end)
	for _, board in CollectionService:GetTagged(TAGS.YardBoard) do
		local gui = board:FindFirstChild("Scores")
		if gui then
			for i = 1, 3 do
				local name, score = gui:FindFirstChild(`Name{i}`, true), gui:FindFirstChild(`Score{i}`, true)
				if name and score then
					(name :: TextLabel).Text = if rows[i] then rows[i].name else "-";
					(score :: TextLabel).Text = if rows[i] then tostring(rows[i].score) else ""
				end
			end
		end
	end
end

local function makeBoard(board: BasePart)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Scores"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 220
	local w, h = board.Size.X * 40, board.Size.Y * 40
	local function text(name: string, value: string, x: number, y: number, width: number, height: number, color: Color3, align: Enum.TextXAlignment)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Text = value
		label.TextColor3 = color
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextXAlignment = align
		label.Position = UDim2.fromOffset(x, y)
		label.Size = UDim2.fromOffset(width, height)
		label.Parent = gui
	end
	local amber, white = Color3.fromRGB(255, 188, 66), Color3.fromRGB(238, 240, 246)
	text("Title", "YARD POINTS", 20, h * 0.05, w - 40, h * 0.2, amber, Enum.TextXAlignment.Center)
	for i = 1, 3 do
		local y = h * (0.3 + (i - 1) * 0.225)
		text(`Place{i}`, tostring(i), 24, y, 36, h * 0.18, amber, Enum.TextXAlignment.Left)
		text(`Name{i}`, "-", 74, y, w * 0.62, h * 0.18, white, Enum.TextXAlignment.Left)
		text(`Score{i}`, "", w * 0.76, y, w * 0.2, h * 0.18, white, Enum.TextXAlignment.Right)
	end
	gui.Parent = board
end

---------------------------------------------------------------------------------------------------
-- Basketball
---------------------------------------------------------------------------------------------------

local HOLD = CFrame.new(1.5, -0.4, -1.7)
local AIM = CFrame.new(0.7, 2.7, -1.1)

local function letGo(ball: Ball)
	local player = ball.holder
	ball.holder = nil
	ball.freeSince = os.clock()
	if ball.weld then
		ball.weld:Destroy()
		ball.weld = nil
	end
	local part = ball.part
	part.Massless = false
	part.CanCollide = true
	part:SetAttribute("Holder", nil)
	part:SetAttribute("Aim", nil)
	ball.prompt.Enabled = true
	if player then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local ik = humanoid and humanoid:FindFirstChild("YardReach")
		if ik then
			ik:Destroy()
		end
		if player.Parent == Players then
			yard:FireClient(player, "ball", nil)
		end
	end
	if part:IsDescendantOf(workspace) then
		part:SetNetworkOwner(nil)
	end
end

local function goHome(ball: Ball)
	ball.shot = nil
	ball.part.AssemblyLinearVelocity = Vector3.zero
	ball.part.AssemblyAngularVelocity = Vector3.zero
	ball.part.CFrame = ball.home
	ball.freeSince = os.clock()
end

-- Puts a ball in a player's hands. Returns whether it did.
function YardService.pickUp(player: Player, ball: Ball): boolean
	local root = rootOf(player)
	if ball.holder or working[player] or heldBy(player) or not able(player) or not root then
		return false
	end
	ball.shot = nil
	ball.holder = player
	ball.prompt.Enabled = false
	local part = ball.part
	part.CanCollide = false
	part.Massless = true
	part.AssemblyAngularVelocity = Vector3.zero
	part.CFrame = root.CFrame * HOLD
	local weld = Instance.new("Weld")
	weld.Name = "Hold"
	weld.Part0, weld.Part1 = root, part
	weld.C0 = HOLD
	weld.Parent = part
	ball.weld = weld
	part:SetAttribute("Holder", player.UserId)
	reach(player, "Right", part:FindFirstChild("Grip") :: Attachment)
	yard:FireClient(player, "ball", part)
	return true
end

-- The rim a player means: the one most in front of where they look, within range.
local function rimFor(from: Vector3, look: Vector3): Vector3?
	local best, bestScore = nil, -math.huge
	for _, rim in CollectionService:GetTagged(TAGS.YardRim) do
		local to = (rim.Position - from) * Vector3.new(1, 0, 1)
		if to.Magnitude <= CFG.Range and to.Magnitude > 0.1 then
			local score = to.Unit:Dot(look) - to.Magnitude / CFG.Range * 0.3
			if score > bestScore then
				best, bestScore = rim.Position, score
			end
		end
	end
	return best
end

-- Lets fly at `power` (0 to 1 on the meter), toward the rim they're looking at.
function YardService.shoot(player: Player, power: number, look: Vector3): boolean
	local ball, root = heldBy(player), rootOf(player)
	if not ball or not root or power ~= power or look ~= look then
		return false
	end
	power = math.clamp(power, 0, 1)
	look *= Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else root.CFrame.LookVector
	local rim = rimFor(root.Position, look)
	local from = root.Position + Vector3.new(0, 3.4, 0)
	letGo(ball)
	local part = ball.part
	part.CFrame = CFrame.new(from)
	if not rim then
		-- nothing to shoot at: a throw
		part.AssemblyLinearVelocity = look * (20 + 45 * power) + Vector3.new(0, 45, 0)
		ball.shooter = player
		return true
	end
	local flat = (rim - from) * Vector3.new(1, 0, 1)
	local distance = flat.Magnitude
	local miss = YardRules.miss(power, distance, CFG)
	local target = rim
	if miss ~= 0 and distance > 0.1 then
		target += flat.Unit * miss
		if miss > 0 then
			-- (thrown too hard it drifts wide as well, or the board would bank every one of them in)
			local side = if math.random() < 0.5 then -1 else 1
			target += Vector3.new(-flat.Z, 0, flat.X).Unit * side * CFG.WideFrom
		end
	end
	part.AssemblyLinearVelocity = YardRules.launch(from, target, workspace.Gravity, CFG)
	part.AssemblyAngularVelocity = Vector3.new(flat.Z, 0, -flat.X).Unit * -9
	ball.shooter = player
	ball.shot = { player = player, distance = distance, rim = rim, last = from, at = os.clock() }
	return true
end

function YardService.drop(player: Player)
	local ball = heldBy(player)
	if ball then
		ball.shooter = player
		letGo(ball)
	end
end

local function scored(ball: Ball)
	local shot = ball.shot
	ball.shot = nil
	-- the net takes the speed off it
	local v = ball.part.AssemblyLinearVelocity
	ball.part.AssemblyLinearVelocity = Vector3.new(v.X * 0.12, v.Y * 0.35, v.Z * 0.12)
	if not shot or shot.player.Parent ~= Players then
		return
	end
	local player = shot.player
	local worth = YardRules.points(shot.distance, CFG)
	points[player] = (points[player] or 0) + worth
	writeBoard()
	Analytics.event(player, "YardBasket", worth)
	reward(player, CFG.BasketSeconds * worth / 2, if worth == 3 then "From downtown! +3" else "Basket! +2")
end

local function makeBall(home: BasePart)
	local part = Instance.new("Part")
	part.Name = "YardBall"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 1.6
	part.Color = Color3.fromRGB(226, 118, 52)
	part.Material = Enum.Material.SmoothPlastic
	part.CustomPhysicalProperties = PhysicalProperties.new(0.35, 0.5, 0.78, 1, 2)
	part.CFrame = CFrame.new(home.Position + Vector3.new(0, 1, 0))
	attach(part, "Grip", Vector3.new(0, 0.7, 0))
	-- the modeled ball goes over it
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Buildings")
	local look = folder and folder:FindFirstChild("YardBall")
	if look then
		part.Transparency = 1
		for _, piece in look:Clone():GetChildren() do
			if piece:IsA("BasePart") then
				piece.CFrame = part.CFrame * piece.CFrame
				piece.Anchored, piece.CanCollide, piece.CanQuery, piece.CanTouch, piece.Massless = false, false, false, false, true
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = part, piece
				weld.Parent = piece
				piece.Parent = part
			end
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pick up"
	prompt.ObjectText = "Basketball"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	CollectionService:AddTag(part, TAGS.YardBallPart)
	part.Parent = workspace
	part:SetNetworkOwner(nil)
	local ball: Ball = { part = part, home = part.CFrame, prompt = prompt, freeSince = os.clock() }
	table.insert(balls, ball)
	prompt.Triggered:Connect(function(player)
		YardService.pickUp(player, ball)
	end)
	-- running onto it picks it up, once it's come down
	part.Touched:Connect(function(hit)
		local player = if ball.holder or not hit.Parent then nil else Players:GetPlayerFromCharacter(hit.Parent :: Instance)
		if player and os.clock() - ball.freeSince > (if player == ball.shooter then 1 else 0.4) and part.Position.Y < (rootOf(player) or part).Position.Y + 1.5 then
			YardService.pickUp(player, ball)
		end
	end)
end

local function stepBalls()
	for _, ball in balls do
		if ball.holder then
			if not able(ball.holder) or ball.holder.Parent ~= Players then
				letGo(ball)
			end
			continue
		end
		local at = ball.part.Position
		local shot = ball.shot
		if shot then
			if YardRules.through(shot.last, at, shot.rim, CFG.RimRadius) then
				scored(ball)
			elseif os.clock() - shot.at > 4 then
				ball.shot = nil
			else
				shot.last = at
			end
		elseif (at - ball.home.Position).Magnitude > CFG.StrayStuds or (os.clock() - ball.freeSince > CFG.ReturnSeconds and (at - ball.home.Position).Magnitude > 4) then
			goHome(ball)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Working out
---------------------------------------------------------------------------------------------------

-- Where each one puts you, in its own frame, and where the hands go.
local function poseFor(kind: string, base: CFrame, humanoid: Humanoid, root: BasePart): CFrame
	if kind == "bench" then
		-- on your back, head under the bar
		return base * CFrame.fromMatrix(Vector3.new(0, 2.75, 0.5), Vector3.xAxis, Vector3.zAxis, -Vector3.yAxis)
	elseif kind == "bars" then
		return base * CFrame.new(0, 6.1, 0.35)
	end
	return base * CFrame.new(0, humanoid.HipHeight + root.Size.Y / 2, -6.1) * CFrame.Angles(0, math.pi, 0)
end

local BAR_LOW, BAR_HIGH = CFrame.new(0, 3.95, 1.3), CFrame.new(0, 5.4, 1.3)

-- Moves something along `steps` { seconds, CFrame } while the set it belongs to is still on.
local function glide(player: Player, work: Work, beat: number, from: CFrame, steps: { { any } }, put: (CFrame) -> ())
	task.spawn(function()
		local start = from
		for _, step in steps do
			local seconds, goal = step[1] :: number, step[2] :: CFrame
			local t = 0
			while t < seconds do
				t += RunService.Heartbeat:Wait()
				if working[player] ~= work or work.beat ~= beat then
					return
				end
				put(start:Lerp(goal, math.sin(math.min(t / seconds, 1) * math.pi / 2)))
			end
			start = goal
		end
	end)
end

local function animate(player: Player, work: Work)
	work.beat += 1
	local beat, root, moving = work.beat, rootOf(player), work.moving
	if work.kind == "bench" and moving then
		glide(player, work, beat, moving:GetPivot(), { { 0.22, work.base * BAR_LOW }, { 0.3, work.base * BAR_HIGH } }, function(cf)
			moving:PivotTo(cf)
		end)
	elseif work.kind == "bars" and root then
		local low = work.base * CFrame.new(0, 6.1, 0.35)
		glide(player, work, beat, root.CFrame, { { 0.26, low * CFrame.new(0, 1.7, 0) }, { 0.36, low } }, function(cf)
			root.CFrame = cf
		end)
	elseif work.kind == "bag" and moving and work.rest then
		-- a fist out, and the bag swings away and back
		local rest = work.rest
		for _, ik in work.hands do
			ik:Destroy()
		end
		table.clear(work.hands)
		local target = work.spot:FindFirstChild("Bag") :: Attachment
		local ik = reach(player, if work.reps % 2 == 0 then "Left" else "Right", target)
		if ik then
			table.insert(work.hands, ik)
			task.delay(0.16, function()
				ik:Destroy()
			end)
		end
		local swing = rest * CFrame.Angles(math.rad(-15), 0, 0)
		glide(player, work, beat, moving:GetPivot(), { { 0.14, swing }, { 0.3, rest * CFrame.Angles(math.rad(7), 0, 0) }, { 0.3, rest } }, function(cf)
			moving:PivotTo(cf)
		end)
	end
end

-- Off the bench (or the bars, or the bag).
function YardService.stop(player: Player)
	local work = working[player]
	if not work then
		return
	end
	working[player] = nil
	taken[work.spot] = nil
	for _, ik in work.hands do
		ik:Destroy()
	end
	if work.moving and work.rest then
		work.moving:PivotTo(work.rest)
	end
	local prompt = work.spot:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = true
	end
	local root = rootOf(player)
	if root then
		root.Anchored = false
		-- (someone let out in the middle of a set has been moved already)
		if (root.Position - work.spot.Position).Magnitude < 14 then
			root.CFrame = work.base * CFrame.new(if work.kind == "bench" then -3.6 else 0, 3.2, if work.kind == "bars" then 3 elseif work.kind == "bag" then -7 else -1)
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
	if player.Parent == Players then
		yard:FireClient(player, "work", nil)
	end
end

function YardService.start(player: Player, spot: BasePart): boolean
	local humanoid, root = able(player), rootOf(player)
	local kind = spot:GetAttribute("Kind") :: string
	local plan = (CFG.Work :: any)[kind]
	if not humanoid or not root or not plan or working[player] or taken[spot] or humanoid.SeatPart then
		return false
	end
	YardService.drop(player)
	local moving = spot.Parent and spot.Parent:FindFirstChild("Moving") :: Model?
	local work: Work = {
		spot = spot,
		kind = kind,
		reps = 0,
		last = 0,
		base = spot.CFrame,
		moving = moving,
		rest = moving and moving:GetPivot(),
		hands = {},
		beat = 0,
	}
	working[player] = work
	taken[spot] = player
	local prompt = spot:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = false
	end
	root.Anchored = true
	root.CFrame = poseFor(kind, work.base, humanoid, root)
	if kind == "bench" and moving then
		moving:PivotTo(work.base * BAR_HIGH)
	end
	if kind ~= "bag" then
		for _, side in { "Left", "Right" } do
			local holder: Instance? = if kind == "bench" and moving then moving:FindFirstChild("Hands") else spot
			local target = holder and holder:FindFirstChild(side)
			local ik = target and reach(player, side, target :: Attachment)
			if ik then
				table.insert(work.hands, ik)
			end
		end
	end
	yard:FireClient(player, "work", { kind = kind, reps = 0, of = plan.Reps })
	return true
end

-- A press of the button: on the beat it's a rep, off it one's lost. Returns whether it counted.
function YardService.rep(player: Player, onBeat: boolean): boolean
	local work = working[player]
	if not work then
		return false
	end
	local plan = (CFG.Work :: any)[work.kind]
	local now = os.clock()
	-- (nobody's quicker than the marker)
	if now - work.last < plan.Beat * 0.4 then
		return false
	end
	work.last = now
	work.reps = if onBeat then work.reps + 1 else math.max(0, work.reps - 1)
	if onBeat then
		animate(player, work)
	end
	yard:FireClient(player, "work", { kind = work.kind, reps = work.reps, of = plan.Reps })
	if work.reps >= plan.Reps then
		Analytics.event(player, "YardSet", 1, { work.kind })
		task.delay(0.6, function()
			if working[player] == work then
				YardService.stop(player)
				reward(player, plan.Seconds, plan.Done)
			end
		end)
	end
	return onBeat
end

local function makeSpot(spot: BasePart)
	local kind = spot:GetAttribute("Kind") :: string
	local plan = (CFG.Work :: any)[kind]
	if not plan then
		return
	end
	if kind == "bars" then
		attach(spot, "Left", Vector3.new(-1.1, 9, 0))
		attach(spot, "Right", Vector3.new(1.1, 9, 0))
	elseif kind == "bag" then
		attach(spot, "Bag", Vector3.new(0, 5.3, -4.4))
	else
		-- the hands go on the bar, wherever it's lifted to
		local moving = spot.Parent and spot.Parent:FindFirstChild("Moving") :: Model?
		if moving then
			local grip = Instance.new("Part")
			grip.Name = "Hands"
			grip.Size = Vector3.one * 0.2
			grip.Transparency = 1
			grip.Anchored, grip.CanCollide, grip.CanQuery, grip.CanTouch = true, false, false, false
			grip.CFrame = moving:GetPivot()
			attach(grip, "Left", Vector3.new(1.3, 0, 0))
			attach(grip, "Right", Vector3.new(-1.3, 0, 0))
			grip.Parent = moving
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = plan.Verb
	prompt.ObjectText = plan.Name
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = spot
	prompt.Triggered:Connect(function(player)
		YardService.start(player, spot)
	end)
end

function YardService.init()
	for _, home in CollectionService:GetTagged(TAGS.YardBall) do
		makeBall(home)
	end
	for _, spot in CollectionService:GetTagged(TAGS.YardSpot) do
		makeSpot(spot)
	end
	for _, board in CollectionService:GetTagged(TAGS.YardBoard) do
		makeBoard(board)
	end
	yard.OnServerEvent:Connect(function(player: Player, action: unknown, a: unknown, b: unknown)
		if action == "shoot" and typeof(a) == "number" and typeof(b) == "Vector3" then
			YardService.shoot(player, a, b)
		elseif action == "aim" then
			local ball = heldBy(player)
			if ball and ball.weld then
				ball.part:SetAttribute("Aim", if a == true then true else nil)
				ball.weld.C0 = if a == true then AIM else HOLD
			end
		elseif action == "drop" then
			YardService.drop(player)
		elseif action == "rep" then
			YardService.rep(player, a == true)
		elseif action == "stop" then
			YardService.stop(player)
		end
	end)
	-- let out, or knocked down, or gone: whatever they were at is over
	local function watch(player: Player)
		player:GetAttributeChangedSignal("Jailed"):Connect(function()
			if not player:GetAttribute("Jailed") then
				YardService.stop(player)
				YardService.drop(player)
			end
		end)
		player.CharacterRemoving:Connect(function()
			YardService.stop(player)
			YardService.drop(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		YardService.stop(player)
		YardService.drop(player)
		points[player] = nil
		writeBoard()
	end)
	RunService.Heartbeat:Connect(stepBalls)
end

-- Studio test hooks.
function YardService.debugBalls(): { Ball }
	return balls
end
function YardService.debugWork(player: Player): Work?
	return working[player]
end
function YardService.debugPoints(player: Player): number
	return points[player] or 0
end

return YardService
