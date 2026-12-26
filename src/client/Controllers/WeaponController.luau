--!strict
-- Weapon input: click to use what's in hand (Shared/Weapons) at the mouse/touch point, R to reload.
-- Works on foot, and the pistol or the SMG from the passenger seat of a partner's car (shared: SeatShooting). The server validates every shot;
-- the client only aims and shows feedback.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SeatShooting = require(ReplicatedStorage.Shared.SeatShooting)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local ScopeController = require(script.Parent.ScopeController)
local ShootingAnimation = require(script.Parent.ShootingAnimation)

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local fireWeapon = Remotes.event("FireWeapon")
local reloadWeapon = Remotes.event("ReloadWeapon")

local WeaponController = {}

-- when each weapon was last used
local lastShot: { [string]: number } = {}
-- how far from the camera the pointer reaches, from a car
local AIM_RANGE = 500

local function equippedTool(): Tool?
	return (Weapons.held(player.Character))
end

-- What's under the pointer, looking past the car the player is in (and everyone in it).
local function pastCar(car: Model): Vector3
	local aimed = ScopeController.aim()
	if aimed then
		return aimed
	end
	local ray = mouse.UnitRay
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = SeatShooting.ignored(player.Character :: Model, car)
	local reach = ray.Direction * AIM_RANGE
	local result = workspace:Raycast(ray.Origin, reach, params)
	return if result then result.Position else ray.Origin + reach
end

local function onActivated()
	local _, weapon = Weapons.held(player.Character)
	local now = os.clock()
	if not weapon or (weapon.Auto and player:GetAttribute("Reloading") == true) or now - (lastShot[weapon.Id] or -math.huge) < weapon.FireInterval then
		return
	end
	lastShot[weapon.Id] = now
	local seat, car = SeatShooting.seatOf(player)
	if seat and car then
		if not weapon.FromSeat then
			return
		end
		local target = pastCar(car)
		ShootingAnimation.predict(target)
		fireWeapon:FireServer(target, SeatShooting.origin(seat, car))
		return
	end
	local target = ScopeController.aim() or mouse.Hit.Position
	ShootingAnimation.predict(target)
	fireWeapon:FireServer(target)
end

-- (a tool goes back and forth between the backpack and the hand)
local watched: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- the automatic whose trigger's being held
local held: Tool? = nil

local function watchTool(tool: Instance)
	local weapon = if tool:IsA("Tool") then Weapons.get(tool:GetAttribute("Weapon")) else nil
	if tool:IsA("Tool") and weapon and not watched[tool] then
		watched[tool] = true
		if weapon.Auto then
			tool.Activated:Connect(function()
				if held == tool then
					return
				end
				held = tool
				-- (onActivated keeps to its rate of fire)
				while held == tool and tool.Parent == player.Character do
					onActivated()
					task.wait()
				end
				if held == tool then
					held = nil
				end
			end)
			tool.Deactivated:Connect(function()
				held = nil
			end)
			tool.Unequipped:Connect(function()
				held = nil
			end)
			return
		end
		tool.Activated:Connect(onActivated)
	end
end

function WeaponController.init()
	local function onCharacter(character: Model)
		local backpack = player:WaitForChild("Backpack")
		for _, tool in backpack:GetChildren() do
			watchTool(tool)
		end
		backpack.ChildAdded:Connect(watchTool)
		for _, tool in character:GetChildren() do
			watchTool(tool)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.R and equippedTool() then
			reloadWeapon:FireServer()
		end
	end)
end

function WeaponController.getEquipped(): Tool?
	return equippedTool()
end

return WeaponController
