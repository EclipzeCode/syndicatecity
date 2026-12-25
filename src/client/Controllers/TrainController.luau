--!strict
-- The freight train (server: TrainService; the line and the timetable: Shared/Rail). Every client moves its
-- own copy along the line by the clock, so it's smooth and costs the server nothing. Anyone standing on
-- a car's roof is carried along with it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rail = require(ReplicatedStorage.Shared.Rail)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer
-- farther than this from the camera, it isn't drawn
local SEEN = 1500
local HORN_EVERY = 1100
local GOLD = Color3.fromRGB(240, 186, 76)

local TrainController = {}

type Car = {
	index: number,
	model: Model,
	parts: { BasePart },
	offsets: { CFrame },
	frames: { CFrame },
	-- where it was drawn last (nil: it isn't out)
	at: CFrame?,
	prompt: ProximityPrompt?,
}

local cars: { Car } = {}
local home: Folder
local template: Instance
local horned = 0
local rolling: Sound?
local coupling: ProximityPrompt? = nil

local function act(what: string, index: number?): boolean
	local ok, done, why = pcall(function()
		return Remotes.func("TrainAct"):InvokeServer(what, index)
	end)
	if not ok or not done then
		HudController.notify("info", "The freight train", if ok then tostring(why) else "No signal", 4)
		return false
	end
	return true
end

local function climb(index: number)
	if not act("jump", index) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		return
	end
	humanoid.Sit = false
	local started = os.clock()
	while humanoid.SeatPart and os.clock() - started < 1 do
		task.wait()
	end
	local at = cars[index].at
	if at then
		root.CFrame = at * CFrame.new(0, Rail.CarHigh + 3.4, 0)
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

local function prompt(parent: Instance, action: string, object: string, hold: number, reach: number): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText, p.ObjectText = action, object
	p.HoldDuration = hold
	p.MaxActivationDistance = reach
	p.RequiresLineOfSight = false
	p.GamepadKeyCode = Enum.KeyCode.ButtonX
	p.Parent = parent
	return p
end

local function build()
	for index, info in Rail.Cars do
		local model = template:WaitForChild(`Car{index}`):Clone() :: Model
		local car: Car = { index = index, model = model, parts = {}, offsets = {}, frames = {}, at = nil, prompt = nil }
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				table.insert(car.parts, p)
				table.insert(car.offsets, p.CFrame)
				table.insert(car.frames, p.CFrame)
			end
		end
		local block = model:FindFirstChild("Block") :: BasePart
		-- (from here down to the ladder and the coupling)
		if info.ladder then
			local rung = Instance.new("Attachment")
			rung.Position = Vector3.new(0, -2, 0)
			rung.Parent = block
			local p = prompt(rung, "Jump on", "Freight train", 0.25, 24)
			p.Triggered:Connect(function()
				climb(index)
			end)
			car.prompt = p
		end
		if index == Rail.Cargo - 1 then
			local hook = Instance.new("Attachment")
			hook.Position = Vector3.new(0, block.Size.Y / 2, block.Size.Z / 2 - 1)
			hook.Parent = block
			local p = prompt(hook, "Uncouple the last car", "Coupling", 3, 9)
			p.KeyboardKeyCode = Enum.KeyCode.F
			p.GamepadKeyCode = Enum.KeyCode.ButtonY
			p.Triggered:Connect(function()
				act("cut")
			end)
			coupling = p
		end
		if index == 1 then
			rolling = Sounds.make("Train", block)
		end
		cars[index] = car
	end
end

-- Where the player's standing on `at`, if they are.
local function riding(root: BasePart, at: CFrame): CFrame?
	local inside = at:ToObjectSpace(root.CFrame)
	if math.abs(inside.X) < Rail.CarWide / 2 + 1 and math.abs(inside.Z) <= (Rail.CarLong + Rail.Gap) / 2 and inside.Y > Rail.CarHigh - 2 and inside.Y < Rail.CarHigh + 14 then
		return inside
	end
	return nil
end

local function step()
	local start = (template:GetAttribute("Start") :: number?) or 0
	local cut = (template:GetAttribute("Cut") :: number?) or 0
	local now = workspace:GetServerTimeNow()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local eye = workspace.CurrentCamera.CFrame.Position
	local carried = false
	local moveParts: { BasePart }, moveFrames: { CFrame } = {}, {}
	for index, car in cars do
		local along = Rail.along(index, now, start, cut)
		-- (once it's stopped, the server puts the real one there)
		local gone = index == Rail.Cargo and cut > 0 and now > cut + Rail.Speed / Rail.Slowing + 0.5
		local at = if start > 0 and not gone and Rail.isOut(along) then Rail.at(along) else nil
		if at and (at.Position - eye).Magnitude > SEEN then
			at = nil
		end
		local before = car.at
		if at then
			for i, offset in car.offsets do
				car.frames[i] = at * offset
			end
			table.move(car.parts, 1, #car.parts, #moveParts + 1, moveParts)
			table.move(car.frames, 1, #car.frames, #moveFrames + 1, moveFrames)
			if not before then
				car.model.Parent = home
			elseif root and humanoid and not carried and not humanoid.SeatPart and humanoid.Health > 0 then
				local inside = riding(root, before)
				if inside then
					carried = true
					root.CFrame = at * inside
					-- (there's no room for anyone on the roof in the tunnel)
					local mouth = Rail.Length - Rail.Portal - 46
					if along - inside.Z > mouth then
						root.CFrame = Rail.at(mouth) * CFrame.new(13, 3, 0)
						root.AssemblyLinearVelocity = Vector3.zero
						carried = false
						HudController.notify("info", "The freight train", "You hopped off just before the tunnel", 4)
					end
				end
			end
		elseif before then
			car.model.Parent = nil
		end
		car.at = at
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	-- (it comes to them: no jumping on while they're up there)
	for _, car in cars do
		if car.prompt then
			car.prompt.Enabled = not carried and Rail.isClear(Rail.along(car.index, now, start, cut))
		end
	end
	if coupling then
		coupling.Enabled = carried and cut == 0
	end

	local engine = cars[1]
	if rolling then
		if engine.at and not rolling.IsPlaying then
			rolling:Play()
		elseif not engine.at and rolling.IsPlaying then
			rolling:Stop()
		end
	end
	if engine.at then
		local mark = Rail.along(1, now, start, cut) // HORN_EVERY
		if mark ~= horned then
			horned = mark
			Sounds.play("TrainHorn", engine.model:FindFirstChild("Block") :: Instance)
		end
	end
end

function TrainController.init()
	home = Instance.new("Folder")
	home.Name = "FreightTrain"
	home.Parent = workspace
	task.spawn(function()
		template = ReplicatedStorage:WaitForChild("Train")
		build()
		RunService.PreSimulation:Connect(step)
		-- on the map, for whoever could do something about it
		while true do
			task.wait(1)
			local start = (template:GetAttribute("Start") :: number?) or 0
			local along = Rail.along(1, workspace:GetServerTimeNow(), start, 0)
			local rank = player:GetAttribute("Rank")
			if start > 0 and Rail.isOut(along) and rank ~= "courier" and rank ~= "runner" and not player:GetAttribute("HasCargo") then
				GpsApp.setMarks({ { position = Rail.at(along).Position, color = GOLD, size = 14 } } :: any, "freight")
			else
				GpsApp.setMarks({}, "freight")
			end
		end
	end)
end

return TrainController
