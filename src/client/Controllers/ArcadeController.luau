--!strict
-- Darts and the Backlot's arcade machines, on screen (server: ArcadeService, sums: Shared/Arcade).
--   darts      point at the board; the hand wanders. Hold to steady it (not for too long), let go to throw
--   Getaway    dodge down a four-lane road, side to side
--   Stacked    drop each crate on the last; what hangs over is lost

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Arcade = require(ReplicatedStorage.Shared.Arcade)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Stage = require(script.Parent.Parent.UI.Stage)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local arcade = Remotes.event("Arcade")
local RADIUS = Config.Backlot.DartRadius

local ArcadeController = {}

local gui: ScreenGui
local panel: Frame
local title: TextLabel
local count: TextLabel
local act: TextButton
local leave: TextButton
local screen: Frame
local reticle: Frame
local popup: TextLabel
local context: InputContext
local steer: InputContext

local kind: string? = nil
local best = 0
local over = false
-- darts
local board: CFrame? = nil
local throwFrom = 0
local holding: number? = nil
local waiting = false
-- where on the board they're pointing
local aimX, aimY = 0, 0
-- the machines: what to do each frame, on a press, and on a push left or right
local run: { step: (number) -> (), press: () -> (), side: (number) -> () }? = nil

local W, H = 300, 420

local function key(pointer: string, pad: string, touch: string): string
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Touch then touch elseif input == Enum.PreferredInput.Gamepad then pad else pointer
end

local function labels()
	leave.Text = key("Leave (Q)", "Leave (B)", "Leave")
	if over then
		act.Text = key("Again (click)", "Again (RT)", "Again")
	elseif kind == "darts" then
		act.Text = key("Hold, then let go (click)", "Hold, then let go (RT)", "Hold, then let go")
	elseif kind == "stack" then
		act.Text = key("Drop it (click)", "Drop it (RT)", "Drop it")
	else
		act.Text = key("Steer: A and D", "Steer: left stick", "Tap a side of the road")
	end
end

local popToken = 0
local function pop(text: string, color: Color3)
	popToken += 1
	local token = popToken
	popup.Text, popup.TextColor3, popup.Visible = text, color, true
	task.delay(1.3, function()
		if popToken == token then
			popup.Visible = false
		end
	end)
end

local function clearScreen()
	for _, child in screen:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function block(x: number, y: number, w: number, h: number, color: Color3, round: number?): Frame
	return Theme.new("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Parent = screen }, if round then { Theme.corner(round) } else nil)
end

local function ended(score: number)
	over = true
	labels()
	Sounds.play("CrashCar", SoundService, 0.25, 1.5)
	arcade:FireServer("score", math.floor(score))
end

---------------------------------------------------------------------------------------------------
-- Getaway
---------------------------------------------------------------------------------------------------

local function getaway()
	clearScreen()
	local LANE = W / 4
	local ROW = 30
	block(0, 0, W, H, Color3.fromRGB(58, 60, 76))
	local dashes = {}
	for lane = 1, 3 do
		for i = 0, 8 do
			table.insert(dashes, { frame = block(lane * LANE - 2, 0, 4, 26, Color3.fromRGB(214, 214, 200), 2), at = i * 56 })
		end
	end
	local function car(color: Color3): Frame
		local f = block(0, 0, LANE - 26, 62, color, 9)
		Theme.ink(2).Parent = f
		Theme.new("Frame", { BackgroundColor3 = Color3.fromRGB(34, 40, 64), BorderSizePixel = 0, Position = UDim2.fromScale(0.14, 0.24), Size = UDim2.fromScale(0.72, 0.2), Parent = f }, { Theme.corner(3) })
		Theme.new("Frame", { BackgroundColor3 = Color3.fromRGB(34, 40, 64), BorderSizePixel = 0, Position = UDim2.fromScale(0.18, 0.74), Size = UDim2.fromScale(0.64, 0.13), Parent = f }, { Theme.corner(3) })
		return f
	end
	local COLORS = { Color3.fromRGB(96, 170, 230), Color3.fromRGB(244, 240, 228), Color3.fromRGB(120, 200, 130), Color3.fromRGB(180, 130, 220) }
	local me = car(Color3.fromRGB(240, 92, 80))
	me.ZIndex = 3
	local lane, shown = 2, 2
	local things: { { lane: number, at: number, crate: boolean, frame: Frame } } = {}
	local t, travelled, bonus, nextAt = 0, 0, 0, 14
	local free = 2
	local dead = false
	run = {
		press = function() end,
		side = function(way: number)
			if not dead then
				lane = math.clamp(lane + way, 1, 4)
			end
		end,
		step = function(dt: number)
			if dead then
				return
			end
			t += dt
			local speed = Arcade.roadSpeed(t)
			travelled += speed * dt
			while travelled + 16 > nextAt do
				-- a row of traffic with a way through that can be reached from the last one
				free = math.clamp(free + math.random(-1, 1), 1, 4)
				local cars = if t > 25 and math.random() < 0.55 then 3 elseif math.random() < 0.65 then 2 else 1
				local lanes = {}
				for i = 1, 4 do
					if i ~= free then
						table.insert(lanes, i)
					end
				end
				for _ = 1, cars do
					local pick = table.remove(lanes, math.random(1, #lanes)) :: number
					table.insert(things, { lane = pick, at = nextAt, crate = false, frame = car(COLORS[math.random(1, #COLORS)]) })
				end
				if math.random() < 0.4 then
					local crate = block(0, 0, 34, 34, Color3.fromRGB(196, 140, 80), 5)
					Theme.ink(2).Parent = crate
					Theme.new("Frame", { BackgroundColor3 = Color3.fromRGB(150, 100, 58), BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.4), Size = UDim2.fromScale(1, 0.2), Parent = crate })
					table.insert(things, { lane = free, at = nextAt, crate = true, frame = crate })
				end
				nextAt += Arcade.roadGap(t)
			end
			for _, dash in dashes do
				dash.frame.Position = UDim2.fromOffset(dash.frame.Position.X.Offset, (dash.at + travelled * ROW) % 504 - 40)
			end
			shown += (lane - shown) * math.min(1, dt * 18)
			me.Position = UDim2.fromOffset((shown - 1) * LANE + 13, H - 92)
			for i = #things, 1, -1 do
				local thing = things[i]
				local y = H - 92 - (thing.at - travelled) * ROW
				local wide = thing.frame.Size.X.Offset
				thing.frame.Position = UDim2.fromOffset((thing.lane - 1) * LANE + (LANE - wide) / 2, y)
				if math.abs(shown - thing.lane) < 0.62 and y > H - 92 - (if thing.crate then 36 else 54) and y < H - 38 then
					if thing.crate then
						bonus += 15
						Sounds.play("CargoLoad", SoundService, 0.3, 1.6)
						thing.frame:Destroy()
						table.remove(things, i)
					else
						dead = true
						me.BackgroundColor3 = Color3.fromRGB(110, 100, 110)
						ended(travelled + bonus)
						return
					end
				elseif y > H + 10 then
					thing.frame:Destroy()
					table.remove(things, i)
				end
			end
			count.Text = `{math.floor(travelled + bonus)}  ·  best {best}`
		end,
	}
end

---------------------------------------------------------------------------------------------------
-- Stacked
---------------------------------------------------------------------------------------------------

local function stack()
	clearScreen()
	local TALL = 26
	block(0, 0, W, H, Color3.fromRGB(58, 62, 104))
	block(0, 0, W, H * 0.4, Color3.fromRGB(70, 78, 126))
	local tower: { { x: number, w: number, frame: Frame } } = {}
	local function crate(i: number): Frame
		local f = block(0, 0, 10, TALL - 2, Color3.fromHSV((0.06 + i * 0.027) % 1, 0.55, 0.95), 5)
		Theme.ink(2).Parent = f
		return f
	end
	local function put(entry: { x: number, w: number, frame: Frame }, level: number, view: number)
		entry.frame.Size = UDim2.fromOffset(entry.w * W, TALL - 2)
		entry.frame.Position = UDim2.fromOffset((entry.x - entry.w / 2) * W, H - 40 - (level - view) * TALL)
	end
	table.insert(tower, { x = 0.5, w = 0.52, frame = crate(0) })
	local moving = { x = 0, w = 0.52, frame = crate(1) }
	local t, view, dead = 0, 0, false
	local falling: { { frame: Frame, y: number, v: number } } = {}
	run = {
		side = function() end,
		press = function()
			if dead or t < 0.12 then
				return
			end
			local top = tower[#tower]
			local x, w, exact = Arcade.drop(moving.x, moving.w, top.x, top.w)
			if w <= 0.012 then
				dead = true
				table.insert(falling, { frame = moving.frame, y = moving.frame.Position.Y.Offset, v = 0 })
				ended(#tower - 1)
				return
			end
			if exact then
				pop("Dead on!", C.Accent)
			elseif moving.w - w > 0.01 then
				-- the bit that hung over
				local lost = moving.w - w
				local side = if moving.x > top.x then x + w / 2 + lost / 2 else x - w / 2 - lost / 2
				local bit = block((side - lost / 2) * W, moving.frame.Position.Y.Offset, lost * W, TALL - 2, moving.frame.BackgroundColor3, 4)
				table.insert(falling, { frame = bit, y = moving.frame.Position.Y.Offset, v = 0 })
			end
			Sounds.play("CargoUnload", SoundService, 0.4, if exact then 1.5 else 1.15)
			moving.x, moving.w = x, w
			table.insert(tower, moving)
			moving = { x = 0, w = w, frame = crate(#tower) }
			t = 0
		end,
		step = function(dt: number)
			for i = #falling, 1, -1 do
				local f = falling[i]
				f.v += 900 * dt
				f.y += f.v * dt
				f.frame.Position = UDim2.fromOffset(f.frame.Position.X.Offset, f.y)
				if f.y > H then
					f.frame:Destroy()
					table.remove(falling, i)
				end
			end
			if dead then
				return
			end
			t += dt
			local from = if #tower % 2 == 0 then 1 else -1
			moving.x = 0.5 + from * 0.42 * math.cos(t * Arcade.swing(#tower) * math.pi)
			view += (math.max(0, #tower - 8) - view) * math.min(1, dt * 6)
			for level, entry in tower do
				put(entry, level - 1, view)
			end
			put(moving, #tower, view)
			count.Text = `{#tower - 1}  ·  best {best}`
		end,
	}
end

---------------------------------------------------------------------------------------------------

local function begin()
	over = false
	if kind == "darts" then
		throwFrom, holding, waiting = os.clock(), nil, false
		aimX, aimY = 0, 0
		count.Text = `9 darts  ·  best {best}`
	elseif kind == "getaway" then
		getaway()
	elseif kind == "stack" then
		stack()
	end
	labels()
end

-- Where on the board the hand is now.
local function aim(): (number, number)
	local x, y = Arcade.wander(os.clock() - throwFrom, if holding then os.clock() - holding else 0)
	return aimX + x, aimY + y
end

-- Points where the mouse is, the stick pushes, or the board was last touched.
local function point(dt: number)
	local at = board :: CFrame
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		for _, stick in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			local push = stick.Position
			if stick.KeyCode == Enum.KeyCode.Thumbstick1 and Vector2.new(push.X, push.Y).Magnitude > 0.15 then
				aimX = math.clamp(aimX + push.X * dt * 0.9, -1.1, 1.1)
				aimY = math.clamp(aimY + push.Y * dt * 0.9, -1.1, 1.1)
			end
		end
		return
	end
	local mouse = UserInputService:GetMouseLocation()
	local from, size = panel.AbsolutePosition + game:GetService("GuiService"):GetGuiInset(), panel.AbsoluteSize
	if mouse.X > from.X and mouse.X < from.X + size.X and mouse.Y > from.Y and mouse.Y < from.Y + size.Y then
		return
	end
	local ray = workspace.CurrentCamera:ViewportPointToRay(mouse.X, mouse.Y)
	local start, along = at:PointToObjectSpace(ray.Origin), at:VectorToObjectSpace(ray.Direction)
	if along.Z > 0.01 then
		local hit = start + along * (-start.Z / along.Z)
		aimX, aimY = math.clamp(-hit.X / RADIUS, -1.1, 1.1), math.clamp(hit.Y / RADIUS, -1.1, 1.1)
	end
end

local function press()
	if over then
		arcade:FireServer("again")
		begin()
	elseif kind == "darts" then
		if not waiting then
			holding = os.clock()
		end
	elseif run then
		run.press()
	end
end

local function release()
	if kind == "darts" and holding and not over then
		local x, y = aim()
		holding = nil
		waiting = true
		Sounds.play("Swing", SoundService, 0.3, 1.8)
		arcade:FireServer("throw", x, y)
	end
end

local function open(what: string, info: any)
	kind, best = what, info.best
	board = info.board
	local game = Arcade.Games[what]
	title.Text = if game then game.name else "Darts"
	screen.Visible = game ~= nil
	reticle.Visible = game == nil
	panel.Size = UDim2.fromOffset(if game then W + 32 else 420, if game then H + 128 else 96)
	panel.AnchorPoint = Vector2.new(0.5, if game then 0.5 else 1)
	panel.Position = if game then UDim2.fromScale(0.5, 0.5) else UDim2.new(0.5, 0, 1, -20)
	local still = workspace.CurrentCamera.CFrame
	local started = Stage.start({
		gui = gui,
		camera = function()
			if what == "darts" and info.stand then
				return CFrame.lookAt((info.stand * CFrame.new(0, 0.4, 2.2)).Position, info.board.Position), 42
			end
			return still, 70
		end,
		onStop = function()
			gui.Enabled, context.Enabled, steer.Enabled = false, false, false
			run = nil
			clearScreen()
			if kind then
				kind = nil
				arcade:FireServer("stop")
			end
		end,
	})
	if not started then
		kind = nil
		arcade:FireServer("stop")
		return
	end
	gui.Enabled, context.Enabled = true, true
	steer.Enabled = what == "getaway"
	begin()
end

local function step(dt: number)
	if kind == "darts" and board then
		point(dt)
		local x, y = aim()
		local camera = workspace.CurrentCamera
		-- (the board faces the thrower: its right is their left)
		local at = camera:WorldToViewportPoint((board * CFrame.new(-x * RADIUS, y * RADIUS, 0)).Position)
		reticle.Position = UDim2.fromOffset(at.X, at.Y)
		local calm = if holding then math.clamp((os.clock() - holding) / 1.1, 0, 1) else 0
		reticle.Size = UDim2.fromOffset(34 - calm * 16, 34 - calm * 16)
		reticle.Visible = not over and not waiting
	elseif run then
		run.step(math.min(dt, 0.05))
	end
end

function ArcadeController.init()
	gui = Theme.new("ScreenGui", { Name = "ArcadeGame", ResetOnSpawn = false, Enabled = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 12, Parent = player:WaitForChild("PlayerGui") })
	panel = Theme.panel({ Name = "Panel", Active = true, Parent = gui })
	Theme.padding(16, 12).Parent = panel
	local scale = Theme.new("UIScale", { Parent = panel })
	local function fit()
		local size = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min((size.X - 24) / 420, (size.Y - 24) / (H + 128)), 0.5, 1.15)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()
	title = Theme.label({ Font = F.Bold, TextSize = 18, Size = UDim2.new(0.5, 0, 0, 22), Parent = panel })
	count = Theme.label({ TextSize = 15, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.62, 0, 0, 22), Parent = panel })
	screen = Theme.new("Frame", { Name = "Screen", BackgroundColor3 = C.Track, BorderSizePixel = 0, ClipsDescendants = true, Position = UDim2.fromOffset(0, 32), Size = UDim2.fromOffset(W, H), Parent = panel }, { Theme.corner(10) })
	act = Theme.button({ TextSize = 14, BackgroundColor3 = C.Accent, TextColor3 = C.Ink, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, -106, 0, 38), Parent = panel })
	leave = Theme.button({ TextSize = 14, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(96, 38), Parent = panel })
	reticle = Theme.new("Frame", { Name = "Reticle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Parent = gui }, { Theme.corner(40), Theme.new("UIStroke", { Color = C.Accent, Thickness = 3 }) })
	Theme.new("Frame", { BackgroundColor3 = C.Ink, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 6), Parent = reticle }, { Theme.corner(3) })
	popup = Theme.label({ Name = "Popup", Visible = false, Font = F.Display, TextSize = 40, ZIndex = 5, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.2, TextTruncate = Enum.TextTruncate.None, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.2), Size = UDim2.fromOffset(600, 50), Parent = gui })

	context = Stage.context("ArcadeInput")
	local main = Stage.action(context, "Act", { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2, Enum.KeyCode.Space }, act)
	main.Pressed:Connect(press)
	main.Released:Connect(release)
	Stage.action(context, "Leave", { Enum.KeyCode.Q, Enum.KeyCode.ButtonB }, leave).Pressed:Connect(function()
		arcade:FireServer("stop")
		kind = nil
		Stage.stop()
	end)
	steer = Stage.context("ArcadeSteer")
	steer.Sink = false
	for _, side in { { "Left", -1, { Enum.KeyCode.A, Enum.KeyCode.Left, Enum.KeyCode.DPadLeft } }, { "Right", 1, { Enum.KeyCode.D, Enum.KeyCode.Right, Enum.KeyCode.DPadRight } } } do
		Stage.action(steer, side[1] :: string, side[3] :: any).Pressed:Connect(function()
			if run then
				run.side(side[2] :: number)
			end
		end)
	end
	local pushed = false
	UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 and kind == "getaway" and run then
			if math.abs(input.Position.X) < 0.3 then
				pushed = false
			elseif math.abs(input.Position.X) > 0.6 and not pushed then
				pushed = true
				run.side(math.sign(input.Position.X))
			end
		end
	end)
	-- a tap on a side of the road
	UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and kind == "getaway" and run and not over then
			local from, size = screen.AbsolutePosition, screen.AbsoluteSize
			local at = input.Position
			if at.Y > from.Y - 60 and at.Y < from.Y + size.Y then
				run.side(if at.X < from.X + size.X / 2 then -1 else 1)
			end
		end
	end)

	arcade.OnClientEvent:Connect(function(what: string, info: any)
		if what == "dart" then
			pop(info.line, if info.score >= 40 then C.Accent elseif info.score > 0 then C.Text else C.TextDim)
			count.Text = `{info.total}  ·  {info.left} left`
			task.delay(0.45, function()
				waiting = false
				throwFrom = os.clock() - math.random() * 6
			end)
		elseif what == "over" then
			over = true
			best = math.max(best, info.score)
			count.Text = `{info.score}  ·  best {best}`
			pop(if info.best then `{info.score}. Your best yet!` else tostring(info.score), if info.best then C.Accent else C.Text)
			labels()
		elseif what == "stop" then
			kind = nil
			Stage.stop()
		else
			open(what, info)
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(labels)
	RunService.RenderStepped:Connect(step)
end

-- Studio check: which game's up.
function ArcadeController.debugKind(): string?
	return kind
end

return ArcadeController
