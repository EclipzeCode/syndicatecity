--!strict
-- Nobody shows through a supercar. They're low enough that a seated character's feet, elbows and
-- hair stick out of the body, by how much depending on the avatar; their glass can't be seen
-- through, so whoever is inside just isn't drawn (for every character this client can see). A
-- partner leaning out of their window to shoot is, for as long as they do.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local ShootingAnimation = require(script.Parent.ShootingAnimation)

local RiderController = {}

-- characters hidden last frame
local hidden: { [Model]: boolean } = {}

local function inSupercar(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local car = seat and seat.Parent
	local tuning = car and Config.Vehicles.Types[car:GetAttribute("VehicleType") or ""]
	return tuning ~= nil and tuning.Class == "supercar"
end

local function setModifier(character: Model, value: number)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = value
		end
	end
end

function RiderController.init()
	-- (after the camera's own scripts, which set the player's character back every frame)
	RunService:BindToRenderStep("HideRiders", Enum.RenderPriority.Last.Value, function()
		for character in hidden do
			if not character.Parent then
				hidden[character] = nil
			end
		end
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if not character then
				continue
			end
			if inSupercar(character) and not ShootingAnimation.isShooting(character) then
				hidden[character] = true
				setModifier(character, 1)
			elseif hidden[character] then
				hidden[character] = nil
				setModifier(character, 0)
			end
		end
	end)
end

return RiderController
