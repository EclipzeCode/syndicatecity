--!strict
-- What car gadgets look and sound like (server: GadgetService): the ring around a car whose EMP is
-- charging, filling up to the moment it goes off, and tires going on a strip of spikes.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local CrashEffects = require(script.Parent.CrashEffects)
local ShotEffects = require(script.Parent.ShotEffects)
local Theme = require(script.Parent.Parent.UI.Theme)

local EMP = Config.Pvp.Gadgets.Emp
local BLUE = Color3.fromRGB(120, 200, 255)
local PIXELS = 8

local GadgetController = {}

type Ring = { car: Model, plate: Part, fill: Frame, edge: UIStroke, light: PointLight }
local rings: { [Model]: Ring } = {}

local function newRing(car: Model): Ring
	local across = EMP.Radius * 2
	local plate = Instance.new("Part")
	plate.Name = "EmpRing"
	plate.Anchored = true
	plate.CanCollide, plate.CanTouch, plate.CanQuery = false, false, false
	plate.CastShadow = false
	plate.Transparency = 1
	plate.Size = Vector3.new(across, 0.1, across)
	local surface = Theme.new("SurfaceGui", { Face = Enum.NormalId.Top, LightInfluence = 0, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = PIXELS, Parent = plate })
	local function circle(share: number): Frame
		return Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(share, share),
			BackgroundColor3 = BLUE,
			BorderSizePixel = 0,
			Parent = surface,
		}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	end
	local rim = circle(0.97)
	rim.BackgroundTransparency = 0.9
	local edge = Theme.new("UIStroke", { Color = BLUE, Thickness = 9, Parent = rim })
	local fill = circle(0)
	fill.BackgroundTransparency = 0.72
	local light = Instance.new("PointLight")
	light.Color = BLUE
	light.Range = 30
	light.Brightness = 0
	light.Parent = plate
	plate.Parent = workspace
	return { car = car, plate = plate, fill = fill, edge = edge, light = light }
end

local function pop(position: Vector3)
	Sounds.hit("BulletHitLights", position, nil, 0.7)
	CrashEffects.flash(position, 7)
	ShotEffects.zap(position)
end

local function update()
	for car, ring in rings do
		local at = car:GetAttribute("EmpAt")
		local chassis = car.PrimaryPart
		if not car.Parent or not chassis or typeof(at) ~= "number" then
			rings[car] = nil
			-- (gone off, rather than gone away)
			if car.Parent and chassis then
				pop(chassis.Position)
				ring.fill.Size = UDim2.fromScale(0.97, 0.97)
				TweenService:Create(ring.fill, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
				TweenService:Create(ring.edge, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			end
			task.delay(0.45, function()
				ring.plate:Destroy()
			end)
			continue
		end
		local share = 1 - math.clamp((at - workspace:GetServerTimeNow()) / EMP.ChargeSeconds, 0, 1)
		ring.fill.Size = UDim2.fromScale(share * 0.97, share * 0.97)
		ring.light.Brightness = share * 3
		-- flat on the ground under the car, whichever way that slopes
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local vehicles = workspace:FindFirstChild("Vehicles")
		params.FilterDescendantsInstances = if vehicles then { vehicles, car } else { car }
		local ground = workspace:Raycast(chassis.Position, Vector3.new(0, -12, 0), params)
		local under = if ground then ground.Position else chassis.Position - Vector3.new(0, 3, 0)
		ring.plate.CFrame = CFrame.new(under + Vector3.new(0, 0.35, 0))
	end
end

local function watch(car: Instance)
	if not car:IsA("Model") then
		return
	end
	local function look()
		if car:GetAttribute("EmpAt") and not rings[car] and car.PrimaryPart then
			rings[car] = newRing(car)
			Sounds.play("SteamHiss", rings[car].plate, 1.4, 1.8)
		end
	end
	car:GetAttributeChangedSignal("EmpAt"):Connect(look)
	look()
end

local function onFlat(car: Model)
	for i, name in { "WheelFL", "WheelFR", "WheelRL", "WheelRR" } do
		local wheel = car:FindFirstChild(name)
		if wheel and wheel:IsA("BasePart") then
			task.delay((i - 1) * 0.06, function()
				Sounds.hit("CrashCar", wheel.Position, 0.35, 1.7 + i * 0.08)
				CrashEffects.flash(wheel.Position, 1.4)
			end)
		end
	end
	local chassis = car.PrimaryPart
	if chassis then
		local hiss = Sounds.make("SteamHiss", chassis)
		hiss.Volume *= 1.5
		hiss:Play()
		TweenService:Create(hiss, TweenInfo.new(2.4), { Volume = 0 }):Play()
		task.delay(2.5, function()
			hiss:Destroy()
		end)
	end
end

function GadgetController.init()
	Remotes.event("Gadget").OnClientEvent:Connect(function(kind: string, car: Model?)
		local chassis = car and car.PrimaryPart
		if not car or not chassis then
			return
		end
		if kind == "flat" then
			onFlat(car)
		elseif kind == "stalled" then
			ShotEffects.zap(chassis.Position + Vector3.new(0, 1.5, 0))
		end
	end)
	CollectionService:GetInstanceAddedSignal("Vehicle"):Connect(watch)
	for _, car in CollectionService:GetTagged("Vehicle") do
		watch(car)
	end
	RunService.PreRender:Connect(update)
end

return GadgetController
