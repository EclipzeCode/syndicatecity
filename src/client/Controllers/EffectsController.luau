--!strict
-- Cosmetic effects: what every shot looks and sounds like (ShotEffects and ShootingAnimation do the
-- work), plus flashing police sirens. Everything here is local-only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShootingAnimation = require(script.Parent.ShootingAnimation)
local ShotEffects = require(script.Parent.ShotEffects)

local EffectsController = {}

-- `car`: the car it hit, if it hit one.
local function onShot(origin: Vector3, hit: Vector3, hitCharacter: boolean, shooter: Model?, hitKind: string?, car: Model?, pellets: { { hit: Vector3, person: boolean, car: Model? } }?)
	-- the gun end of it (already shown, if it's this player's own shot)
	ShootingAnimation.shot(shooter, origin, hit)
	local from = ShotEffects.muzzlePosition(shooter) or origin
	if pellets then
		-- a shotgun: every pellet's streak, but only a few of the hits (they land together)
		local shown = 0
		for _, pellet in pellets do
			local flight = ShotEffects.tracer(from, pellet.hit)
			shown += 1
			local full = shown <= 3
			task.delay(flight, function()
				if pellet.person then
					ShotEffects.hitCharacter(pellet.hit)
				elseif full and pellet.car and pellet.car.Parent then
					ShotEffects.hitCar(pellet.car, origin, pellet.hit)
				elseif full then
					ShotEffects.hitWorld(origin, pellet.hit)
				end
			end)
		end
		return
	end
	local flight = ShotEffects.tracer(from, hit)
	task.delay(flight, function()
		if hitCharacter then
			ShotEffects.hitCharacter(hit)
		elseif hitKind == "car" and car and car.Parent then
			ShotEffects.hitCar(car, origin, hit)
		else
			ShotEffects.hitWorld(origin, hit)
		end
	end)
end

local function updateSirens()
	local phase = math.floor(os.clock() * 4) % 2 == 0
	local vehicles = workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return
	end
	for _, car in vehicles:GetChildren() do
		if car:GetAttribute("VehicleType") ~= "Police" then
			continue
		end
		-- (Flashing: parked at a checkpoint, lights and no siren)
		local on = car:GetAttribute("Siren") == true or car:GetAttribute("Flashing") == true
		for _, name in { "SirenRed", "SirenBlue" } do
			local siren = car:FindFirstChild(name) :: BasePart?
			if siren then
				local lit = on and ((name == "SirenRed") == phase)
				siren.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
				local light = siren:FindFirstChildWhichIsA("Light", true)
				if light then
					light.Enabled = lit
				end
			end
		end
	end
end

function EffectsController.init()
	ShotEffects.init()
	Remotes.event("ShotFired").OnClientEvent:Connect(onShot)
	Remotes.event("Swung").OnClientEvent:Connect(function(who: Model?, hit: Vector3?)
		ShootingAnimation.swung(who)
		if hit then
			ShotEffects.zap(hit)
		end
	end)

	local sirenTimer = 0
	RunService.Heartbeat:Connect(function(dt)
		sirenTimer += dt
		if sirenTimer >= 0.125 then
			sirenTimer = 0
			updateSirens()
		end
	end)
end

return EffectsController
