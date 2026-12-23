--!strict
-- Pool at the Backlot, on screen (server: PoolService; the physics: Shared/Pool). From over the table:
-- point where to send the cue ball, hold to draw the cue back, let go to hit it. A line shows where
-- it'll get to and which way the ball it meets will go. Every shot, anyone's, is played out here from
-- the angle and the power, so the balls roll smoothly however slow the connection is.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Pool = require(ReplicatedStorage.Shared.Pool)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Stage = require(script.Parent.Parent.UI.Stage)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local poolEvent = Remotes.event("Pool")

local PoolController = {}

-- how long it takes to draw the cue all the way back
local DRAW = 1.15
local GROUP_COLOR = { gold = Color3.fromRGB(246, 190, 70), navy = Color3.fromRGB(96, 140, 255) }

local gui: ScreenGui
local note: TextLabel
local turn: TextLabel
local power: Frame
local hit: TextButton
local leave: TextButton
local context: InputContext
local guide: { [string]: BasePart } = {}

local state: any = nil
local angle = 0
local drawing: number? = nil
-- tables with a shot rolling
local rolling: { [number]: boolean } = {}

local function ballsOf(index: number): { [number]: BasePart }
	local lot = workspace:FindFirstChild("Backlot")
	local holder = lot and lot:FindFirstChild(`Pool{index}`)
	local out = {}
	if holder then
		for i = 1, 8 do
			out[i] = holder:FindFirstChild(tostring(i)) :: BasePart
		end
	end
	return out
end

local function put(parts: { [number]: BasePart }, cloth: CFrame, balls: Pool.Balls)
	for i, part in parts do
		local b = balls[i]
		part.Transparency = if b then 0 else 1
		if b then
			part.CFrame = cloth * CFrame.new(b.x, Pool.Radius, b.z)
		end
	end
end

local function playShot(info: any)
	local parts = ballsOf(info.index)
	if not parts[1] or rolling[info.index] then
		return
	end
	local shot = Pool.shoot(info.balls, info.angle, info.power)
	rolling[info.index] = true
	local from = os.clock()
	local knocks, potted = 1, 0
	Sounds.play("PoolHit", parts[1], 0.4 + info.power * 0.6, 0.9)
	local link: RBXScriptConnection
	link = RunService.RenderStepped:Connect(function()
		local t = os.clock() - from
		local at = t * Pool.Sample + 1
		local i = math.clamp(math.floor(at), 1, #shot.frames)
		local a, b = shot.frames[i], shot.frames[math.min(i + 1, #shot.frames)]
		local mix = math.clamp(at - i, 0, 1)
		local down = 0
		for n, part in parts do
			local p, q = a[n], b[n]
			part.Transparency = if p then 0 else 1
			if p then
				local to = q or p
				part.CFrame = info.cloth * CFrame.new(p.x + (to.x - p.x) * mix, Pool.Radius, p.z + (to.z - p.z) * mix)
			else
				down += 1
			end
		end
		while shot.knocks[knocks] and shot.knocks[knocks].at <= t do
			if knocks < 14 then
				Sounds.play("PoolHit", parts[1], math.clamp(shot.knocks[knocks].hard * 1.6, 0.08, 0.9), 1.25)
			end
			knocks += 1
		end
		if down > potted and t > 0.05 then
			if potted > 0 or i > 1 then
				Sounds.play("PoolPot", parts[1], 0.8)
			end
			potted = down
		end
		if i >= #shot.frames then
			link:Disconnect()
			rolling[info.index] = nil
			local after = Pool.copy(shot.frames[#shot.frames])
			if not after[1] then
				Pool.respot(after)
			end
			put(parts, info.cloth, after)
		end
	end)
end

local function part(name: string, size: Vector3, color: Color3, transparency: number, shape: Enum.PartType?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Transparency = transparency
	p.Shape = shape or Enum.PartType.Block
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	guide[name] = p
	return p
end

local function hideGuide()
	for _, p in guide do
		p.Parent = nil
	end
end

local function ready(): boolean
	return state ~= nil and state.mine and not state.over and not rolling[state.index]
end

local function strength(): number
	if not drawing then
		return 0
	end
	local t = ((os.clock() - drawing) / DRAW) % 2
	local share = if t <= 1 then t else 2 - t
	return math.clamp(share, 0.05, 1) ^ 1.5
end

local function press()
	if ready() then
		drawing = os.clock()
	end
end

local function release()
	if drawing and ready() then
		local with = strength()
		poolEvent:FireServer("shoot", angle, with)
		-- (waits for the server to say it's rolling)
		state.mine = false
	end
	drawing = nil
end

local function point()
	local camera = workspace.CurrentCamera
	local cue = state.balls[1]
	if not cue or drawing then
		return
	end
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		for _, stick in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if stick.KeyCode == Enum.KeyCode.Thumbstick1 and math.abs(stick.Position.X) > 0.12 then
				angle += stick.Position.X * math.abs(stick.Position.X) * 0.03
			end
		end
		return
	end
	local mouse = UserInputService:GetMouseLocation()
	if input == Enum.PreferredInput.Touch and mouse.Y > camera.ViewportSize.Y - 130 then
		return
	end
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local from = state.cloth:PointToObjectSpace(ray.Origin)
	local along = state.cloth:VectorToObjectSpace(ray.Direction)
	if along.Y < -0.01 then
		local at = from + along * (from.Y / -along.Y)
		if (Vector2.new(at.X, at.Z) - Vector2.new(cue.x, cue.z)).Magnitude > 0.2 then
			angle = math.atan2(at.Z - cue.z, at.X - cue.x)
		end
	end
end

local function line(p: BasePart, cloth: CFrame, x: number, z: number, way: number, long: number)
	p.Size = Vector3.new(math.max(long, 0.02), 0.02, p.Size.Z)
	p.CFrame = cloth * CFrame.new(x + math.cos(way) * long / 2, Pool.Radius, z + math.sin(way) * long / 2) * CFrame.Angles(0, -way, 0)
	p.Parent = workspace
end

local function step()
	if not state then
		return
	end
	if not ready() then
		hideGuide()
		power.Size = UDim2.fromScale(0, 1)
		return
	end
	point()
	local cue = state.balls[1]
	if not cue then
		return
	end
	local far, met, away = Pool.aim(state.balls, angle)
	line(guide.Line, state.cloth, cue.x + math.cos(angle) * 0.2, cue.z + math.sin(angle) * 0.2, angle, math.max(far - 0.2, 0))
	guide.Ghost.CFrame = state.cloth * CFrame.new(cue.x + math.cos(angle) * far, Pool.Radius, cue.z + math.sin(angle) * far)
	guide.Ghost.Parent = workspace
	if met and away then
		local b = state.balls[met]
		line(guide.Away, state.cloth, b.x, b.z, away, 1.1)
	else
		guide.Away.Parent = nil
	end
	local pull = 0.35 + strength() * 1.3
	guide.Stick.CFrame = state.cloth * CFrame.new(cue.x - math.cos(angle) * (pull + 2.6), 0.36, cue.z - math.sin(angle) * (pull + 2.6)) * CFrame.Angles(0, -angle, math.rad(-3))
	guide.Stick.Parent = workspace
	power.Size = UDim2.fromScale(strength(), 1)
	power.BackgroundColor3 = C.Cash:Lerp(C.Wanted, strength())
end

local function paint()
	if not state then
		return
	end
	local groupColor = state.group and GROUP_COLOR[state.group]
	turn.Text = if state.over then "Game over" elseif state.solo then "Practice" elseif state.mine then "Your shot" else `{state.turn}'s shot`
	turn.TextColor3 = if state.mine and not state.over then C.Accent else C.Text
	local mine = if state.group then `You're on {state.group}. ` else ""
	note.Text = mine .. state.note
	note.TextColor3 = groupColor or C.TextDim
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	hit.Text = if touch then "Hold to shoot" elseif pad then "Hold RT to shoot" else "Hold to shoot (click)"
	leave.Text = if touch then "Leave" elseif pad then "Leave (B)" else "Leave (Q)"
end

local function onState(new: any)
	local before = state
	state = new
	if not new then
		if before then
			hideGuide()
			drawing = nil
			Stage.stop()
		end
		return
	end
	if not before then
		angle = 0
		local cloth: CFrame = new.cloth
		local started = Stage.start({
			gui = gui,
			camera = function()
				return CFrame.lookAt((cloth * CFrame.new(0, 6.7, 4)).Position, (cloth * CFrame.new(0, 0, 0.35)).Position), 60
			end,
			onStop = function()
				gui.Enabled = false
				context.Enabled = false
				hideGuide()
				if state then
					state = nil
					poolEvent:FireServer("leave")
				end
			end,
		})
		if not started then
			state = nil
			poolEvent:FireServer("leave")
			return
		end
		gui.Enabled = true
		context.Enabled = true
	end
	if not rolling[new.index] then
		put(ballsOf(new.index), new.cloth, new.balls)
	end
	paint()
end

function PoolController.init()
	gui = Theme.new("ScreenGui", { Name = "PoolGame", ResetOnSpawn = false, Enabled = false, DisplayOrder = 12, Parent = player:WaitForChild("PlayerGui") })
	local panel = Theme.panel({ Name = "Panel", Active = true, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(560, 104), Parent = gui })
	Theme.padding(16, 12).Parent = panel
	local scale = Theme.new("UIScale", { Parent = panel })
	local function fit()
		scale.Scale = math.clamp((workspace.CurrentCamera.ViewportSize.X - 24) / 560, 0.6, 1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()
	turn = Theme.label({ Font = F.Bold, TextSize = 18, Size = UDim2.new(0.45, 0, 0, 20), Parent = panel })
	note = Theme.label({ TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.55, 0, 0, 20), Parent = panel })
	local _, fill = Theme.bar({ Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 12), Parent = panel }, C.Cash)
	power = fill
	hit = Theme.button({ TextSize = 15, BackgroundColor3 = C.Accent, TextColor3 = C.Ink, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, -124, 0, 32), Parent = panel })
	leave = Theme.button({ TextSize = 14, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(112, 32), Parent = panel })

	local white = Color3.new(1, 1, 1)
	part("Line", Vector3.new(1, 0.02, 0.045), white, 0.35)
	part("Away", Vector3.new(1, 0.02, 0.045), Color3.fromRGB(255, 226, 120), 0.25)
	part("Ghost", Vector3.one * Pool.Radius * 2, white, 0.62, Enum.PartType.Ball)
	part("Stick", Vector3.new(5.2, 0.11, 0.11), Color3.fromRGB(214, 168, 108), 0, Enum.PartType.Cylinder)

	context = Stage.context("PoolInput")
	local act = Stage.action(context, "Hit", { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2, Enum.KeyCode.Space }, hit)
	act.Pressed:Connect(press)
	act.Released:Connect(release)
	Stage.action(context, "Leave", { Enum.KeyCode.Q, Enum.KeyCode.ButtonB }, leave).Pressed:Connect(function()
		poolEvent:FireServer("leave")
	end)
	poolEvent.OnClientEvent:Connect(function(what: string, info: any)
		if what == "shot" then
			playShot(info)
		elseif what == "state" then
			onState(info)
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(paint)
	RunService.RenderStepped:Connect(step)
end

return PoolController
