--!strict
-- The level under the Golden Volt (CasinoService): a hall with pillars to keep behind, the vault door with
-- a lock either side, and the vault. Built out of sight below the casino when a crew goes down, gone after.
-- Everything's placed from `base`: the lift's floor, looking into the hall (-Z).

local TweenService = game:GetService("TweenService")

local Casino = require(game:GetService("ReplicatedStorage").Shared.Casino)
local PropKit = require(script.Parent.PropKit)

local rgb = Color3.fromRGB
local part = PropKit.part

local HALL_WIDE, HALL_DEEP, HIGH = 46, 82, 14
local VAULT_WIDE, VAULT_DEEP = 40, 32
local RED, RED_DARK, GOLD, CREAM = rgb(122, 38, 52), rgb(92, 34, 48), rgb(214, 166, 74), rgb(196, 182, 164)
local DARK, STEEL, STEEL_DARK = rgb(44, 42, 54), rgb(144, 150, 164), rgb(92, 98, 114)

export type Room = {
	model: Model,
	-- where somebody comes in, and the lift back up
	inside: CFrame,
	exit: ProximityPrompt,
	locks: { ProximityPrompt },
	drillPrompt: ProximityPrompt,
	carts: { { prompt: ProximityPrompt, bag: BasePart } },
	-- where the guards walk, and where more of them come from
	beats: { { Vector3 } },
	doors: { Vector3 },
	-- the middle of the vault
	vault: CFrame,
	setDrill: (on: boolean) -> (),
	setLock: (index: number, on: boolean) -> (),
	open: () -> (),
	alarm: () -> (),
}

local VaultRooms = {}

local function put(parent: Instance, name: string, at: CFrame, plain: (Model) -> ()): Model
	return PropKit.put(parent, name, at, nil, function(model)
		plain(model)
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				p.CFrame = at * p.CFrame
			end
		end
	end)
end

local function prompt(parent: Instance, name: string, at: CFrame, action: string, object: string, hold: number): ProximityPrompt
	local anchor = PropKit.hidden(parent, name, Vector3.one, at)
	return PropKit.prompt(anchor, name, action, object, { hold = hold, reach = 9 })
end

function VaultRooms.build(parent: Instance, base: CFrame): Room
	local model = Instance.new("Model")
	model.Name = "Vault"
	local function box(name: string, x: number, y: number, z: number, size: Vector3, color: Color3, material: Enum.Material?): Part
		return part(model, name, size, base * CFrame.new(x, y, z), color, nil, material)
	end
	-- floor, ceiling and walls of the hall (the lift at z = 0, the vault past z = -HALL_DEEP)
	box("Floor", 0, -0.5, -HALL_DEEP / 2 + 5, Vector3.new(HALL_WIDE, 1, HALL_DEEP + 10), rgb(70, 58, 70), Enum.Material.Marble)
	local runner = box("Runner", 0, 0.03, -HALL_DEEP / 2, Vector3.new(9, 0.06, HALL_DEEP - 2), RED, Enum.Material.Fabric)
	runner.CanCollide, runner.CastShadow = false, false
	box("Ceiling", 0, HIGH + 0.5, -HALL_DEEP / 2 + 5, Vector3.new(HALL_WIDE, 1, HALL_DEEP + 10), DARK)
	for _, s in { -1, 1 } do
		box("Wall", s * (HALL_WIDE / 2 + 0.5), HIGH / 2, -HALL_DEEP / 2 + 5, Vector3.new(1, HIGH, HALL_DEEP + 10), RED_DARK)
		box("Skirting", s * (HALL_WIDE / 2 - 0.15), 0.6, -HALL_DEEP / 2 + 5, Vector3.new(0.3, 1.2, HALL_DEEP + 9.8), GOLD)
		box("Molding", s * (HALL_WIDE / 2 - 0.2), HIGH - 0.6, -HALL_DEEP / 2 + 5, Vector3.new(0.4, 1.2, HALL_DEEP + 9.8), GOLD)
		-- the end wall, either side of the vault door
		box("Wall", s * (HALL_WIDE / 4 + 4), HIGH / 2, -HALL_DEEP - 0.5, Vector3.new(HALL_WIDE / 2 - 8, HIGH, 1), RED_DARK)
	end
	box("Wall", 0, HIGH / 2, 10.5, Vector3.new(HALL_WIDE, HIGH, 1), RED_DARK)
	box("Lintel", 0, HIGH - 0.4, -HALL_DEEP - 0.5, Vector3.new(16, 0.8, 1), GOLD)
	-- the lift
	for _, s in { -1, 1 } do
		box("LiftDoor", s * 2.6, 4.6, 9.8, Vector3.new(5, 9.2, 0.4), GOLD)
		box("LiftFrame", s * 5.6, 5, 9.7, Vector3.new(0.9, 10, 0.8), CREAM)
	end
	box("LiftFrame", 0, 9.8, 9.7, Vector3.new(12.1, 0.9, 0.8), CREAM)
	-- pillars and cabinets to keep behind
	for _, spot in { { -10, -14 }, { 10, -14 }, { 0, -30 }, { -10, -46 }, { 10, -46 } } do
		box("Pillar", spot[1], HIGH / 2, spot[2], Vector3.new(5, HIGH, 5), CREAM)
		box("PillarFoot", spot[1], 0.9, spot[2], Vector3.new(6, 1.8, 6), GOLD)
		box("PillarTop", spot[1], HIGH - 0.7, spot[2], Vector3.new(6, 1.4, 6), GOLD)
	end
	for _, s in { -1, 1 } do
		box("Cabinet", s * 16, 3.4, -30, Vector3.new(8, 6.8, 3), rgb(84, 58, 48))
		box("CabinetTop", s * 16, 7, -30, Vector3.new(8.6, 0.4, 3.6), GOLD)
		box("Counter", s * 14, 1.8, -62, Vector3.new(11, 3.6, 3), rgb(84, 58, 48))
		box("CounterTop", s * 14, 3.8, -62, Vector3.new(11.6, 0.4, 3.6), GOLD)
		-- where the others come out
		box("StaffDoor", s * (HALL_WIDE / 2 - 0.2), 4, -38, Vector3.new(0.5, 8, 5), STEEL_DARK)
	end
	-- lamps
	local lamps: { PointLight } = {}
	for _, z in { 0, -22, -46, -70 } do
		for _, s in { -1, 1 } do
			local lamp = box("Lamp", s * 15, HIGH - 0.4, z, Vector3.new(4, 0.5, 4), rgb(255, 226, 176), Enum.Material.Neon)
			lamp.CastShadow = false
			PropKit.light(lamp, rgb(255, 214, 160), 26, 0.42)
			table.insert(lamps, lamp:FindFirstChildOfClass("PointLight") :: PointLight)
		end
	end

	-- the vault
	local back = -HALL_DEEP - 1 - VAULT_DEEP
	box("VaultFloor", 0, -0.5, -HALL_DEEP - 1 - VAULT_DEEP / 2, Vector3.new(VAULT_WIDE, 1, VAULT_DEEP), STEEL_DARK, Enum.Material.DiamondPlate)
	box("VaultCeiling", 0, HIGH + 0.5, -HALL_DEEP - 1 - VAULT_DEEP / 2, Vector3.new(VAULT_WIDE, 1, VAULT_DEEP), STEEL_DARK)
	box("VaultWall", 0, HIGH / 2, back - 0.5, Vector3.new(VAULT_WIDE, HIGH, 1), STEEL)
	for _, s in { -1, 1 } do
		box("VaultWall", s * (VAULT_WIDE / 2 + 0.5), HIGH / 2, -HALL_DEEP - 1 - VAULT_DEEP / 2, Vector3.new(1, HIGH, VAULT_DEEP), STEEL)
		for row = 0, 3 do
			for col = 0, 5 do
				local safe = box("SafeBox", s * (VAULT_WIDE / 2 - 0.15), 1.9 + row * 3, -HALL_DEEP - 4.6 - col * 5, Vector3.new(0.3, 2.6, 4.6), if (row + col) % 2 == 0 then GOLD else rgb(188, 144, 64))
				safe.CastShadow = false
			end
		end
		local lamp = box("Lamp", s * 9, HIGH - 0.4, -HALL_DEEP - 17, Vector3.new(4, 0.5, 4), rgb(224, 240, 255), Enum.Material.Neon)
		PropKit.light(lamp, rgb(214, 232, 255), 26, 0.4)
	end
	local carts = {}
	for i = 1, Casino.Bags do
		local col, row = (i - 1) % 5, (i - 1) // 5
		local at = base * CFrame.new(-14 + col * 7, 0, -HALL_DEEP - 12 - row * 12)
		put(model, "SideCart", at, function(m)
			part(m, "Steel", Vector3.new(4, 0.4, 5), CFrame.new(0, 1.4, 0), STEEL)
			for _, x in { -1.6, 1.6 } do
				for _, z in { -2, 2 } do
					part(m, "Dark", Vector3.new(0.5, 1.2, 1.2), CFrame.new(x, 0.6, z), DARK, Enum.PartType.Cylinder)
				end
				part(m, "Steel", Vector3.new(0.3, 3, 0.3), CFrame.new(x, 3, 2.3), STEEL)
			end
		end)
		local bag = part(model, "Bag", Vector3.new(2.8, 2.2, 3.4), at * CFrame.new(0, 2.7, -0.2), rgb(214, 190, 142), nil, Enum.Material.Fabric)
		local tie = part(bag, "Tie", Vector3.new(1.1, 0.6, 1.1), at * CFrame.new(0, 4.1, -0.2), GOLD)
		tie.CanCollide = false
		table.insert(carts, { prompt = prompt(model, `Bag{i}`, at * CFrame.new(0, 3, 0), "Take", "A bag of cash", 1), bag = bag })
	end

	-- its door, on a hinge at the left
	local hinge = base * CFrame.new(-7.6, 0, -HALL_DEEP - 0.4)
	local door = put(model, "SideVaultDoor", hinge * CFrame.new(7.6, 0, 0), function(m)
		part(m, "Steel", Vector3.new(15.6, 13, 1.6), CFrame.new(0, 6.6, 0), STEEL)
		part(m, "Steel", Vector3.new(1.2, 11, 11), CFrame.new(0, 6.6, 0.9) * CFrame.Angles(0, math.rad(90), 0), rgb(200, 206, 216), Enum.PartType.Cylinder)
		part(m, "Gold", Vector3.new(1, 4.4, 4.4), CFrame.new(0, 6.6, 1.6) * CFrame.Angles(0, math.rad(90), 0), GOLD, Enum.PartType.Cylinder)
	end)
	-- (drawn with its front to -Z: the hall's behind it from the vault's side)
	door:PivotTo(door:GetPivot())
	local shut = door:GetPivot()

	local lights: { BasePart } = {}
	local locks = {}
	for i, s in { -1, 1 } do
		box("LockPlate", s * 15, 5, -HALL_DEEP + 0.2, Vector3.new(3.4, 4.6, 0.5), STEEL_DARK)
		box("LockPad", s * 15, 4.6, -HALL_DEEP + 0.5, Vector3.new(1.8, 2.2, 0.3), CREAM)
		local light = box("LockLight", s * 15, 6.6, -HALL_DEEP + 0.5, Vector3.new(1.8, 0.6, 0.3), rgb(232, 84, 72), Enum.Material.Neon)
		table.insert(lights, light)
		table.insert(locks, prompt(model, `Lock{i}`, base * CFrame.new(s * 15, 4.5, -HALL_DEEP + 1.6), "Swipe the card", if i == 1 then "Left lock" else "Right lock", 1.2))
	end
	local drill: Model? = nil
	local drillAt = base * CFrame.new(3.4, 0, -HALL_DEEP + 3.4)
	local drillPrompt = prompt(model, "DrillSpot", base * CFrame.new(3.4, 4, -HALL_DEEP + 2), "Set up the drill", "Vault door", 1.5)

	local room: Room
	room = {
		model = model,
		inside = base * CFrame.new(0, 3.2, 4),
		exit = prompt(model, "Lift", base * CFrame.new(0, 4, 8.6), "Get out", "Lift", 0.6),
		locks = locks,
		drillPrompt = drillPrompt,
		carts = carts,
		beats = {
			{ (base * CFrame.new(-17, 0, -20)).Position, (base * CFrame.new(-17, 0, -72)).Position },
			{ (base * CFrame.new(17, 0, -72)).Position, (base * CFrame.new(17, 0, -20)).Position },
			{ (base * CFrame.new(-14, 0, -54)).Position, (base * CFrame.new(14, 0, -54)).Position },
		},
		doors = { (base * CFrame.new(-19, 0, -38)).Position, (base * CFrame.new(19, 0, -38)).Position },
		vault = base * CFrame.new(0, 3, -HALL_DEEP - 1 - VAULT_DEEP / 2),
		setDrill = function(on)
			if on and not drill then
				drill = put(model, "SideDrill", drillAt, function(m)
					part(m, "Body", Vector3.new(1.6, 1.4, 2.2), CFrame.new(0, 1, 0), rgb(240, 176, 72))
					part(m, "Steel", Vector3.new(2, 0.5, 0.5), CFrame.new(0, 1, -2) * CFrame.Angles(0, math.rad(90), 0), STEEL, Enum.PartType.Cylinder)
				end)
			elseif not on and drill then
				drill:Destroy()
				drill = nil
			end
		end,
		setLock = function(index, on)
			lights[index].Color = if on then rgb(120, 220, 130) else rgb(232, 84, 72)
		end,
		open = function()
			for _, p in door:GetChildren() do
				if p:IsA("BasePart") then
					p.CanCollide = false
				end
			end
			room.setDrill(false)
			local value = Instance.new("NumberValue")
			value.Changed:Connect(function(angle)
				if door.Parent then
					door:PivotTo(hinge * CFrame.Angles(0, math.rad(angle), 0) * hinge:ToObjectSpace(shut))
				end
			end)
			local tween = TweenService:Create(value, TweenInfo.new(2.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = -108 })
			tween:Play()
			tween.Completed:Once(function()
				value:Destroy()
			end)
		end,
		alarm = function()
			for _, light in lamps do
				light.Color = rgb(255, 96, 80)
				local lamp = light.Parent :: BasePart
				lamp.Color = rgb(255, 120, 100)
			end
		end,
	}
	model.Parent = parent
	return room
end

return VaultRooms
