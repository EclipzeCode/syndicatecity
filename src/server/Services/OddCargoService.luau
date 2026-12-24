--!strict
-- Odd cargo (Config.Runs.Traits with a Load): a goat that wanders off if you stop, a crate that's
-- ticking, ice that melts and a piano that slides about. They ride on the roof. The rules and what
-- they do to the pay are RunRules'; this watches the driving and tells JobService when something's
-- happened to the load.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local OddProps = require(script.Parent.Parent.Vehicles.OddProps)
local JobService = require(script.Parent.JobService)
local VehicleService = require(script.Parent.VehicleService)

local CFG = Config.Runs.Odd
local INTERVAL = 0.1

local OddCargoService = {}

type Load = {
	contract: string,
	trait: string,
	model: Model?,
	car: Model?,
	-- where it was loaded: nothing starts until they're under way
	from: Vector3,
	started: boolean,
	-- how long they've been stopped, or leaning into a corner
	still: number,
	leaning: number,
	restUntil: number,
	fuse: number,
	size: number,
	side: number,
	loose: BasePart?,
	hopAt: number,
	home: Vector3,
}

local notice = Remotes.event("Notice")
local loads: { [Player]: Load } = {}
local rng = Random.new()

local function ground(at: Vector3, ignore: { Instance }): Vector3?
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(at + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
	return if hit then hit.Position else nil
end

local function roofOf(car: Model): (BasePart?, CFrame)
	local tuning: any = Config.Vehicles.Types[(car:GetAttribute("VehicleType") :: string?) or ""]
	local chassis = car.PrimaryPart
	if not tuning or not chassis then
		return nil, CFrame.new()
	end
	return chassis, CFrame.new(0, tuning.Size.Y / 2 + tuning.CabinHeight + 0.25, tuning.Size.Z * (tuning.CabinOffset or 0.06))
end

local function hold(load: Load)
	local model, car = load.model, load.car
	local root = model and model.PrimaryPart
	if not model or not root or not car then
		return
	end
	local to, at = roofOf(car)
	local weld = root:FindFirstChild("Roof") :: Weld?
	if to then
		local w = weld or Instance.new("Weld")
		w.Name = "Roof"
		w.Part0, w.Part1 = to, root
		w.C0 = at * CFrame.new(load.side, 0, 0) * CFrame.Angles(0, load.side * 0.12, 0)
		w.Parent = root
		model.Parent = car
	end
end

local function strap(load: Load, name: string, car: Model)
	if load.model then
		load.model:Destroy()
	end
	load.model = OddProps.make(name)
	load.car = car
	hold(load)
	-- (it's on the roof, not in the back)
	local crate = car:FindFirstChild("CargoCrate")
	if crate and crate:IsA("BasePart") then
		crate.Transparency = 1
	end
end

local function drop(player: Player)
	local load = loads[player]
	loads[player] = nil
	if load and load.model then
		load.model:Destroy()
	end
	player:SetAttribute("Fuse", nil)
end

---------------------------------------------------------------------------------------------------
-- The goat
---------------------------------------------------------------------------------------------------

local function escape(player: Player, load: Load, car: Model)
	local side = car:GetPivot() * CFrame.new(-9, 0, 4)
	local at = ground(side.Position, { car, player.Character :: Instance }) or side.Position
	local goat = OddProps.make("Goat")
	goat.Name = "LooseGoat"
	local root = goat.PrimaryPart :: BasePart
	root.Anchored = true
	root.CFrame = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, 6), 0)
	goat.Parent = workspace
	-- (JobService clears away the part it's given: the goat goes with it)
	root.Destroying:Connect(function()
		goat:Destroy()
	end)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Catch"
	prompt.ActionText = "Catch the goat"
	prompt.ObjectText = "It got off the roof"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(who)
		if who == player then
			OddCargoService.catch(player)
		end
	end)
	if not JobService.letGo(player, root) then
		root:Destroy()
		return
	end
	JobService.harm(player, 1)
	load.loose, load.home, load.hopAt = root, at, os.clock() + 1
	if load.model then
		load.model:Destroy()
		load.model = nil
	end
	Sounds.play("Goat", root)
	notice:FireClient(player, "goat", "The goat got bored and wandered off. Get out and catch it.")
end

function OddCargoService.catch(player: Player): boolean
	local load = loads[player]
	if not load or not load.loose then
		return false
	end
	load.loose = nil
	load.still, load.started = 0, false
	load.from = if player.Character then player.Character:GetPivot().Position else load.from
	return JobService.catch(player)
end

local function hop(load: Load, now: number)
	local root = load.loose
	if not root or now < load.hopAt then
		return
	end
	load.hopAt = now + rng:NextNumber(1.1, 2.6)
	local angle = rng:NextNumber(0, math.pi * 2)
	local to = load.home + Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(4, CFG.GoatRoam)
	local away = (to - root.Position) * Vector3.new(1, 0, 1)
	if away.Magnitude > 9 then
		to = root.Position + away.Unit * 9
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { root.Parent :: Instance }
	params.RespectCanCollide = true
	if away.Magnitude < 1 or workspace:Raycast(root.Position + Vector3.new(0, 1.5, 0), to - root.Position, params) then
		return
	end
	local spot = ground(to, { root.Parent :: Instance })
	if spot and math.abs(spot.Y - root.Position.Y) < 5 then
		TweenService:Create(root, TweenInfo.new(0.7, Enum.EasingStyle.Sine), { CFrame = CFrame.lookAt(spot, spot + away) }):Play()
		if rng:NextNumber() < 0.35 then
			Sounds.play("Goat", root, 1, rng:NextNumber(0.9, 1.15))
		end
	end
end

---------------------------------------------------------------------------------------------------
-- The others
---------------------------------------------------------------------------------------------------

local function boom(player: Player, load: Load, car: Model)
	JobService.harm(player, 1)
	player:SetAttribute("Fuse", nil)
	if load.model then
		load.model:Destroy()
		load.model = nil
	end
	local chassis = car.PrimaryPart
	if chassis then
		-- (all noise and smoke: nobody's hurt)
		local puff = Instance.new("Explosion")
		puff.BlastPressure = 0
		puff.BlastRadius = 0
		puff.DestroyJointRadiusPercent = 0
		puff.ExplosionType = Enum.ExplosionType.NoCraters
		puff.Position = chassis.Position + Vector3.new(0, 5, 0)
		puff.Parent = workspace
		Sounds.play("CrashCar", chassis, 1.2, 0.6)
	end
	notice:FireClient(player, "boom", "That was the crate. They'll still pay something for what's left of it.")
end

local function tick(player: Player, load: Load, car: Model, speed: number, dt: number)
	if load.fuse <= 0 then
		return
	end
	local slow = speed < CFG.FuseSpeed
	local before = math.ceil(load.fuse)
	load.fuse = math.min(CFG.FuseSeconds, load.fuse - (if slow then dt else -dt * CFG.FuseBack))
	local shown = math.max(0, math.ceil(load.fuse))
	player:SetAttribute("Fuse", shown)
	if shown < before and car.PrimaryPart then
		Sounds.play("BulletHitMetal", car.PrimaryPart, if shown <= 10 then 0.5 else 0.25, if shown % 2 == 0 then 2.4 else 2.1)
	end
	if load.fuse <= 0 then
		boom(player, load, car)
	end
end

local function lean(player: Player, load: Load, car: Model, dt: number, now: number)
	local chassis = car.PrimaryPart :: BasePart
	local yaw = chassis.AssemblyAngularVelocity.Y
	local pull = math.abs(yaw) * chassis.AssemblyLinearVelocity.Magnitude
	load.leaning = if pull > CFG.SlidePull then load.leaning + dt else 0
	if load.leaning >= CFG.SlideSeconds and now > load.restUntil then
		load.leaning = 0
		load.restUntil = now + CFG.SlideRest
		-- (to the outside of the corner)
		load.side = if yaw > 0 then 1.1 else -1.1
		hold(load)
		JobService.harm(player, 1)
		Sounds.play("CargoUnload", chassis, 1.2, 0.7)
		notice:FireClient(player, "piano", "The piano slid. Take the corners slower.")
	end
end

local function follow(player: Player, dt: number, now: number)
	local contract, run = JobService.loadOf(player)
	local load = loads[player]
	if load and load.loose then
		if not load.loose.Parent then
			drop(player)
		else
			hop(load, now)
		end
		return
	end
	local trait = contract and run and RunRules.get(contract.trait)
	local name = trait and (trait :: any).Load :: string?
	if not contract or not run or not trait or not name then
		if load then
			drop(player)
		end
		return
	end
	local car = VehicleService.cargoCar(player)
	if not load or load.contract ~= contract.id then
		drop(player)
		local from = if player.Character then player.Character:GetPivot().Position else Vector3.zero
		load = {
			contract = contract.id,
			trait = trait.Id,
			model = nil,
			car = nil,
			from = from,
			started = false,
			still = 0,
			leaning = 0,
			restUntil = 0,
			fuse = CFG.FuseSeconds,
			size = 1,
			side = 0,
			loose = nil,
			hopAt = 0,
			home = from,
		}
		loads[player] = load :: Load
	end
	local on = load :: Load
	if not car or not car.PrimaryPart then
		return
	end
	if on.car ~= car or (on.model == nil and on.fuse > 0) then
		strap(on, name, car)
	end
	local chassis = car.PrimaryPart :: BasePart
	local position = chassis.Position
	if not on.started then
		on.started = (position - on.from).Magnitude > CFG.StartsAfter
		return
	end
	if run.arrivedAt then
		return
	end
	-- (nothing happens right outside the dropoff)
	local to = JobService.dropoffAt(player)
	local near = to ~= nil and (to - position).Magnitude < CFG.SafeNear
	local speed = chassis.AssemblyLinearVelocity.Magnitude
	if on.trait == "lively" then
		-- (along the ground: a parked car still bobs on its springs)
		local along = (chassis.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		on.still = if along < 3 and not near then on.still + dt else 0
		if on.still >= CFG.GoatSeconds then
			escape(player, on, car)
		end
	elseif on.trait == "ticking" then
		if not near then
			tick(player, on, car, speed, dt)
		end
	elseif on.trait == "sliding" then
		lean(player, on, car, dt, now)
	elseif on.trait == "melting" and on.model then
		local left = RunRules.condition("melting", 0, RunRules.elapsed(run, workspace:GetServerTimeNow()), run.target)
		local size = math.floor((0.45 + 0.55 * (left - trait.Min) / (1 - trait.Min)) * 20 + 0.5) / 20
		if size ~= on.size then
			on.size = size
			OddProps.scale(on.model, size)
		end
	end
end

function OddCargoService.init()
	Players.PlayerRemoving:Connect(drop)
	task.spawn(function()
		while true do
			local dt = task.wait(INTERVAL)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(follow, player, dt, os.clock())
				if not ok then
					warn("[OddCargoService]", err)
				end
			end
		end
	end)
end

-- Studio test hook.
function OddCargoService.debugLoad(player: Player): any
	return loads[player]
end

return OddCargoService
