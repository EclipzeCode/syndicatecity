--!strict
-- The airfield heist's set (Config.Heist.Airfield): a cargo plane refueling on Westwind's lot, nose
-- to the runway and its ramp down behind it, with the crates in its hold; the pump it's filling up
-- from, and the guard post where the road comes in; with SiteKit's guards and cameras. Unlike the
-- docks' container, the plane hides whoever's behind it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local SiteKit = require(script.Parent.SiteKit)

local CFG = Config.Heist
local FIELD = CFG.Airfield
local part = SiteKit.part

local WHITE = Color3.fromRGB(206, 210, 212)
local STRIPE = Color3.fromRGB(44, 110, 156)
local DARK = Color3.fromRGB(48, 54, 66)
local TIRE = Color3.fromRGB(34, 34, 38)
local PUMP_ON = Color3.fromRGB(96, 220, 120)
local PUMP_OFF = Color3.fromRGB(230, 72, 60)

-- the hull: eight panels round, RADIUS from its middle to each, FRONT to BACK along Z
local RADIUS = 6.6
local MIDDLE = 8.4
local FRONT, BACK = -24, 24
local FLOOR = 3.2

local AirfieldSite = {}

-- The plane. Returns its hull, and the spot at the top of its ramp.
local function cargoPlane(model: Model, crates: { BasePart }): (Model, BasePart)
	local base = CFrame.new(FIELD.Goods)
	local plane = Instance.new("Model")
	plane.Name = "CargoPlane"
	plane.Parent = model
	local function block(name: string, size: Vector3, at: CFrame, color: Color3, props: { [string]: any }?): Part
		local all: { [string]: any } = { Name = name, Size = size, CFrame = base * at, Color = color }
		for key, value in props or {} do
			all[key] = value
		end
		return part(plane, all)
	end
	local function cylinder(name: string, length: number, across: number, at: CFrame, color: Color3, props: { [string]: any }?): Part
		-- (along Z: a cylinder's length is its X)
		local p = block(name, Vector3.new(length, across, across), at * CFrame.Angles(0, math.rad(90), 0), color, props)
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	-- the hull, open at the back
	local side = 2 * RADIUS * math.tan(math.pi / 8) + 0.25
	local length = BACK - FRONT
	for i = 0, 7 do
		local turn = CFrame.new(0, MIDDLE, (FRONT + BACK) / 2) * CFrame.Angles(0, 0, i * math.pi / 4)
		block("Hull", Vector3.new(side, 0.4, length), turn * CFrame.new(0, RADIUS, 0), WHITE)
		-- a stripe along each side
		if i == 2 or i == 6 then
			block("Stripe", Vector3.new(1.5, 0.1, length), turn * CFrame.new(0, RADIUS + 0.22, 0), STRIPE, { CanCollide = false })
		end
	end
	block("Floor", Vector3.new(11.6, 0.4, length), CFrame.new(0, FLOOR - 0.2, 0), DARK)
	block("Bulkhead", Vector3.new(12, 11, 0.4), CFrame.new(0, MIDDLE, -2), DARK)
	for z = FRONT + 6, BACK - 4, 6 do
		for _, x in { -1, 1 } do
			block("Window", Vector3.new(0.1, 1.3, 1.3), CFrame.new(x * (RADIUS + 0.24), MIDDLE + 1.7, z), Palette.Glass, { CanCollide = false })
		end
	end

	-- the nose, with the cockpit's glass over it
	block("Nose", Vector3.one * RADIUS * 2.08, CFrame.new(0, MIDDLE, FRONT), WHITE, { Shape = Enum.PartType.Ball })
	block("Cockpit", Vector3.one * RADIUS * 1.5, CFrame.new(0, MIDDLE + 2, FRONT - 2.4), Palette.Glass, { Shape = Enum.PartType.Ball, Reflectance = 0.2, CanCollide = false })

	-- high wings, two engines on each
	block("Wing", Vector3.new(74, 1.1, 9), CFrame.new(0, MIDDLE + RADIUS + 0.5, -5), WHITE)
	block("WingRoot", Vector3.new(12, 1.6, 13), CFrame.new(0, MIDDLE + RADIUS + 0.2, -4), WHITE)
	for _, x in { -1, 1 } do
		block("WingTip", Vector3.new(3.5, 1.2, 9.1), CFrame.new(x * 35.5, MIDDLE + RADIUS + 0.5, -5), STRIPE)
		block("Flap", Vector3.new(26, 0.5, 2), CFrame.new(x * 21, MIDDLE + RADIUS + 0.3, 0.4), DARK, { CanCollide = false })
		for _, out in { 14, 26 } do
			local y = MIDDLE + RADIUS - 0.6
			cylinder("Engine", 9, 3.4, CFrame.new(x * out, y, -8), WHITE)
			cylinder("EngineRing", 0.8, 3.7, CFrame.new(x * out, y, -12.2), STRIPE)
			block("Spinner", Vector3.one * 1.8, CFrame.new(x * out, y, -13), DARK, { Shape = Enum.PartType.Ball })
			for blade = 0, 2 do
				block("Propeller", Vector3.new(0.7, 4.6, 0.25), CFrame.new(x * out, y, -13.2) * CFrame.Angles(0, 0, blade * math.rad(120) + out) * CFrame.new(0, 2.6, 0), TIRE, { CanCollide = false })
			end
		end
		-- the wheels, in their housings
		block("GearPod", Vector3.new(2.6, 3.4, 13), CFrame.new(x * (RADIUS + 0.4), 3.4, 2), WHITE)
		for _, z in { -1.8, 5.8 } do
			local wheel = block("Wheel", Vector3.new(1.4, 3, 3), CFrame.new(x * (RADIUS + 0.4), 1.5, z), TIRE)
			wheel.Shape = Enum.PartType.Cylinder
		end
	end
	block("NoseStrut", Vector3.new(0.6, 2.4, 0.6), CFrame.new(0, 2, FRONT + 2), DARK)
	block("NoseWheel", Vector3.new(1.6, 2, 2), CFrame.new(0, 1, FRONT + 2), TIRE, { Shape = Enum.PartType.Cylinder })

	-- the tail, held up over the ramp
	block("TailBoom", Vector3.new(6.4, 3.4, 22), CFrame.new(0, MIDDLE + RADIUS + 0.3, BACK + 5) * CFrame.Angles(math.rad(-10), 0, 0), WHITE)
	block("Fin", Vector3.new(1, 13, 8), CFrame.new(0, MIDDLE + RADIUS + 9, BACK + 12) * CFrame.Angles(math.rad(14), 0, 0), WHITE)
	block("FinBand", Vector3.new(1.1, 3.4, 7.6), CFrame.new(0, MIDDLE + RADIUS + 12.4, BACK + 12.9) * CFrame.Angles(math.rad(14), 0, 0), STRIPE)
	block("Tailplane", Vector3.new(27, 0.7, 6), CFrame.new(0, MIDDLE + RADIUS + 15.4, BACK + 14), WHITE)

	-- the ramp, down to the ground
	local rise, run = FLOOR - 0.1, 11
	block("Ramp", Vector3.new(9.4, 0.4, math.sqrt(rise * rise + run * run)), CFrame.new(0, rise / 2 - 0.1, BACK + run / 2) * CFrame.Angles(math.atan2(rise, run), 0, 0), DARK, { Material = Enum.Material.DiamondPlate })
	local lamp = block("HoldLamp", Vector3.new(2, 0.2, 2), CFrame.new(0, MIDDLE + RADIUS - 0.5, BACK - 9), Color3.fromRGB(226, 200, 150), { Material = Enum.Material.Neon, CanCollide = false })
	local light = Instance.new("PointLight")
	light.Range = 16
	light.Brightness = 0.5
	light.Color = lamp.Color
	light.Parent = lamp

	-- the crates, two wide, stacked from the front of the hold
	for i = 1, CFG.Crates do
		local row, within = math.floor((i - 1) / 4), (i - 1) % 4
		table.insert(
			crates,
			block(
				"Crate",
				Vector3.new(2.8, 2.4, 2.6),
				CFrame.new((within % 2 - 0.5) * 3.4, FLOOR + 1.2 + math.floor(within / 2) * 2.45, 6 + row * 3),
				Palette.Wood,
				{ Material = Enum.Material.WoodPlanks }
			)
		)
	end
	local doorway = part(model, {
		Name = "Doorway",
		Size = Vector3.new(8, 4, 2),
		CFrame = base * CFrame.new(0, FLOOR + 2.4, BACK - 4),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	return plane, doorway
end

-- The pump, its hose along the ground and up to the wing, and a light saying whether it's running.
local function fuelPump(model: Model): (BasePart, BasePart)
	local base = CFrame.new(FIELD.Switch)
	part(model, { Name = "PumpPlinth", Size = Vector3.new(4, 0.6, 3), CFrame = base * CFrame.new(0, 0.3, 0), Color = DARK })
	local pump = part(model, { Name = "Pump", Size = Vector3.new(3, 4.6, 2.2), CFrame = base * CFrame.new(0, 2.9, 0), Color = Color3.fromRGB(196, 70, 58) })
	part(model, { Name = "PumpFace", Size = Vector3.new(2.2, 1.6, 0.1), CFrame = base * CFrame.new(0, 3.9, -1.12), Color = WHITE, CanCollide = false })
	local lamp = part(model, { Name = "PumpLamp", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.1, CFrame = base * CFrame.new(0, 5.6, 0), Color = PUMP_ON, Material = Enum.Material.Neon, CanCollide = false })
	local wing = FIELD.Goods + Vector3.new(-20, 0, -3)
	local points = {
		FIELD.Switch + Vector3.new(-1, 1.6, -1.2),
		FIELD.Switch + Vector3.new(-1, 0.25, -5),
		Vector3.new(wing.X, FIELD.Goods.Y + 0.25, wing.Z + 5),
		wing + Vector3.new(0, MIDDLE + RADIUS, 0),
	}
	for i = 1, #points - 1 do
		local from, to = points[i], points[i + 1]
		part(model, {
			Name = "Hose",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new((to - from).Magnitude + 0.3, 0.5, 0.5),
			CFrame = CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.Angles(0, math.rad(90), 0),
			Color = TIRE,
			CanCollide = false,
			CanQuery = false,
		})
	end
	return pump, lamp
end

function AirfieldSite.build(parent: Instance): SiteKit.Site
	local model = Instance.new("Model")
	model.Name = "HeistSite"
	model.Parent = parent
	local crates: { BasePart } = {}

	local _, doorway = cargoPlane(model, crates)
	local takePrompt = SiteKit.prompt(doorway, "Take a crate", "Cargo plane", CFG.TakeSeconds, "TakePrompt")
	local gateGuard = SiteKit.gatePost(model, FIELD)
	local talkPrompt = SiteKit.prompt(gateGuard.PrimaryPart :: BasePart, "Talk to the guard", "Gate", CFG.TalkSeconds, "TalkPrompt")
	local pump, lamp = fuelPump(model)
	local switchPrompt = SiteKit.prompt(pump, "Stop the fuel", "Fuel pump", 2, "SwitchPrompt")

	local guards = SiteKit.guards(model, FIELD)
	local seeThrough: { Instance } = { gateGuard }
	for _, guard in guards do
		table.insert(seeThrough, guard.model)
	end
	return {
		model = model,
		doorway = doorway,
		takePrompt = takePrompt,
		talkPrompt = talkPrompt,
		switchPrompt = switchPrompt,
		gateGuard = gateGuard,
		guards = guards,
		cameras = SiteKit.cameras(FIELD),
		crates = crates,
		power = function(on: boolean)
			lamp.Color = if on then PUMP_ON else PUMP_OFF
		end,
		seeThrough = seeThrough,
	}
end

return AirfieldSite
