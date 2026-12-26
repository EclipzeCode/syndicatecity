--!strict
-- The police helicopter (Config.Police.Helicopter): once someone's heat is high enough it comes for
-- them, and while it can see them they're as good as seen by a patrol car: their heat keeps
-- climbing and the cars on the ground know where they are. It can't see through a roof. Out of its
-- sight for a while (under a bridge or a roof, or in a dust storm), it goes round where it
-- last had them, then gives up and goes home.
--
-- It can be shot down, with a lot of hits (Health; ShotDamage says how far along that is, and
-- TargetController shows it): it comes down smoking, and it's a good while before there's another.
--
-- It's a body the server flies; each client turns its rotor and shines its light (HelicopterController,
-- by the Aim and Sees attributes).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Weather = require(ReplicatedStorage.Shared.Weather)
local OddProps = require(script.Parent.Parent.Vehicles.OddProps)
local CombatService = require(script.Parent.CombatService)
local FeatService = require(script.Parent.FeatService)
local HeatService = require(script.Parent.HeatService)
local PoliceService = require(script.Parent.PoliceService)
local VehicleService = require(script.Parent.VehicleService)
local WeatherService = require(script.Parent.WeatherService)

local CFG = Config.Police.Helicopter
local INTERVAL = 0.1

local HelicopterService = {}

type Craft = {
	model: Model,
	root: BasePart,
	move: AlignPosition,
	turn: AlignOrientation,
	state: "coming" | "on" | "searching" | "leaving" | "down",
	-- hits it can still take
	health: number,
	-- where it last had them, and when
	at: Vector3,
	seen: number,
	sees: boolean,
	leaveBy: number,
	angle: number,
	told: boolean,
}

local notice = Remotes.event("Notice")
local crafts: { [Player]: Craft } = {}
local hotFor: { [Player]: number } = {}
local restUntil: { [Player]: number } = {}
local rng = Random.new()
local paused = false

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function make(at: Vector3): Craft
	local model = OddProps.make("PoliceHelicopter")
	local root = model.PrimaryPart :: BasePart
	root.Massless = false
	root.CFrame = CFrame.new(at)
	model:SetAttribute("Craft", "helicopter")
	model:SetAttribute("ShotDamage", 0)
	-- what shots hit: its parts are only for looks
	local body = Instance.new("Part")
	body.Name = "HitBox"
	body.Size = Vector3.new(6, 6.5, 13)
	body.Transparency = 1
	body.CanCollide, body.CanTouch, body.CanQuery, body.CastShadow = false, false, true, false
	body.Massless = true
	body.CFrame = root.CFrame
	local hold = Instance.new("WeldConstraint")
	hold.Part0, hold.Part1 = root, body
	hold.Parent = body
	body.Parent = model
	local hook = Instance.new("Attachment")
	hook.Parent = root
	local move = Instance.new("AlignPosition")
	move.Mode = Enum.PositionAlignmentMode.OneAttachment
	move.Attachment0 = hook
	move.MaxForce = math.huge
	move.MaxVelocity = CFG.Speed
	move.Responsiveness = 6
	move.Position = at
	move.Parent = root
	local turn = Instance.new("AlignOrientation")
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = hook
	turn.MaxTorque = math.huge
	turn.Responsiveness = 5
	turn.Parent = root
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	CollectionService:AddTag(model, "PoliceHelicopter")
	return { model = model, root = root, move = move, turn = turn, state = "coming", health = CFG.Health, at = at, seen = os.clock(), sees = false, leaveBy = 0, angle = rng:NextNumber(0, 6), told = false }
end

local sightParams = RaycastParams.new()
sightParams.RespectCanCollide = true
sightParams.IgnoreWater = true

local function canSee(craft: Craft, player: Player, root: BasePart): boolean
	local from, to = craft.root.Position, root.Position + Vector3.new(0, 1, 0)
	if (from - to).Magnitude > CFG.Sight * Weather.sight(WeatherService.at(root.Position)) then
		return false
	end
	local ignore: { Instance } = { craft.model, root.Parent :: Instance }
	for _, vehicle in CollectionService:GetTagged("Vehicle") do
		table.insert(ignore, vehicle)
	end
	sightParams.FilterDescendantsInstances = ignore
	return workspace:Raycast(from, to - from, sightParams) == nil
end

-- Over `at`, and over whatever's standing under it.
local function heightOver(at: Vector3, floor: number): number
	sightParams.FilterDescendantsInstances = { workspace:FindFirstChild("Vehicles") :: Instance }
	local hit = workspace:Raycast(Vector3.new(at.X, floor + 420, at.Z), Vector3.new(0, -440, 0), sightParams)
	return math.max(floor + CFG.Height, if hit then hit.Position.Y + 24 else 0)
end

local function fly(craft: Craft, to: Vector3, look: Vector3)
	craft.move.Position = to
	local way = (look - craft.root.Position) * Vector3.new(1, 0, 1)
	local speed = craft.root.AssemblyLinearVelocity
	if way.Magnitude > 4 then
		-- nose down when it's getting somewhere
		local pitch = math.clamp(speed:Dot(craft.root.CFrame.LookVector) / CFG.Speed, -0.4, 1) * -0.28
		craft.turn.CFrame = CFrame.lookAlong(Vector3.zero, way) * CFrame.Angles(pitch, 0, 0)
	end
end

local function leave(player: Player, craft: Craft)
	craft.state = "leaving"
	craft.sees = false
	craft.leaveBy = os.clock() + 9
	craft.model:SetAttribute("Sees", false)
	craft.model:SetAttribute("Aim", nil)
	restUntil[player] = os.clock() + CFG.RestSeconds
end

local function remove(player: Player)
	local craft = crafts[player]
	crafts[player] = nil
	if craft then
		craft.model:Destroy()
	end
end

-- Shot down: it spins into the ground, trailing smoke.
local function bringDown(owner: Player, craft: Craft, shooter: Player)
	craft.state, craft.sees = "down", false
	craft.leaveBy = os.clock() + 9
	craft.model:SetAttribute("Sees", false)
	craft.model:SetAttribute("Aim", nil)
	craft.model:SetAttribute("BrokenDown", true)
	restUntil[owner] = os.clock() + CFG.DownRestSeconds
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(58, 58, 64)
	smoke.Size, smoke.Opacity, smoke.RiseVelocity = 9, 0.6, 6
	smoke.Parent = craft.root
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat = 9, 12
	fire.Parent = craft.root
	craft.move.MaxVelocity = 46
	craft.move.Responsiveness = 12
	-- (where it's headed: on ahead a little, all the way to the ground)
	sightParams.FilterDescendantsInstances = { craft.model, workspace:FindFirstChild("Vehicles") :: Instance }
	local ahead = craft.root.Position + craft.root.AssemblyLinearVelocity * Vector3.new(0.5, 0, 0.5)
	local ground = workspace:Raycast(ahead, Vector3.new(0, -400, 0), sightParams)
	craft.at = if ground then ground.Position else ahead - Vector3.new(0, CFG.Height, 0)
	HeatService.add(shooter, CFG.DownHeat)
	notice:FireClient(shooter, "helicopterLost", "You shot the helicopter down! It'll be a while before they can send another.")
	if owner ~= shooter then
		notice:FireClient(owner, "helicopterLost", `{shooter.DisplayName} shot the helicopter down.`)
	end
end

local function onHit(model: Model, shooter: Player, hits: number)
	for owner, craft in crafts do
		if craft.model == model and craft.state ~= "down" then
			craft.health -= hits
			model:SetAttribute("ShotDamage", 1 - math.max(0, craft.health) / CFG.Health)
			if craft.health <= 0 then
				bringDown(owner, craft, shooter)
			end
			return
		end
	end
end

local function fall(player: Player, craft: Craft, now: number)
	craft.angle += 0.75
	craft.turn.CFrame = CFrame.Angles(0, craft.angle, 0) * CFrame.Angles(-0.35, 0, 0.3)
	craft.move.Position = craft.at
	if (craft.root.Position - craft.at).Magnitude < 7 or now > craft.leaveBy then
		local burst = Instance.new("Explosion")
		-- (for show: it hurts nobody and breaks nothing)
		burst.BlastPressure, burst.DestroyJointRadiusPercent, burst.BlastRadius = 0, 0, 14
		burst.ExplosionType = Enum.ExplosionType.NoCraters
		burst.Position = craft.root.Position
		burst.Parent = workspace
		remove(player)
	end
end

local function update(player: Player, craft: Craft, dt: number, now: number)
	if craft.state == "down" then
		fall(player, craft, now)
		return
	end
	local root = rootOf(player)
	if craft.state == "leaving" then
		-- (level: its nose is down when it's flying)
		local look = craft.root.CFrame.LookVector * Vector3.new(1, 0, 1)
		local out = if look.Magnitude > 0.1 then look.Unit else Vector3.xAxis
		fly(craft, craft.root.Position + out * 200 + Vector3.new(0, 30, 0), craft.root.Position + out * 100)
		if now > craft.leaveBy then
			remove(player)
		end
		return
	end
	if not root or not HeatService.isWanted(player) or player:GetAttribute("Jailed") then
		leave(player, craft)
		return
	end
	local sees = canSee(craft, player, root)
	craft.sees = sees
	craft.angle += dt * 0.22
	if sees then
		craft.seen = now
		craft.at = root.Position
		if craft.state ~= "on" then
			craft.state = "on"
			if not craft.told then
				craft.told = true
				notice:FireClient(player, "helicopter", "It can see you wherever you drive. Get under something: a bridge, a garage, a gas station.")
			end
		end
	elseif craft.state == "on" and now - craft.seen > CFG.LoseSeconds then
		craft.state = "searching"
		notice:FireClient(player, "helicopterLost", "The helicopter's lost you. Stay out of sight till it goes.")
	elseif craft.state == "searching" and now - craft.seen > CFG.LoseSeconds + CFG.SearchSeconds then
		FeatService.count(player, "helicopter")
		notice:FireClient(player, "helicopterLost", "It's given up and gone home.")
		leave(player, craft)
		return
	elseif craft.state == "coming" then
		craft.at = root.Position
		-- (never got a look at them)
		if now - craft.seen > 45 then
			leave(player, craft)
			return
		end
	end
	local reach = if craft.state == "searching" then 90 else 38
	local lead = if sees then root.AssemblyLinearVelocity * 0.7 else Vector3.zero
	local spot = craft.at + lead * Vector3.new(1, 0, 1) + Vector3.new(math.cos(craft.angle), 0, math.sin(craft.angle)) * reach
	fly(craft, Vector3.new(spot.X, heightOver(spot, craft.at.Y), spot.Z), craft.at + lead)
	-- where its light goes: on them, or sweeping about where they were
	local aim = craft.at
	if not sees then
		aim += Vector3.new(math.cos(now * 0.9) * 34, 0, math.sin(now * 1.3) * 34)
	end
	craft.model:SetAttribute("Aim", aim)
	craft.model:SetAttribute("Sees", sees)
end

local function send(player: Player): Craft?
	local root = rootOf(player)
	if not root then
		return nil
	end
	local angle = rng:NextNumber(0, math.pi * 2)
	local at = root.Position + Vector3.new(math.cos(angle) * CFG.From, CFG.Height + 60, math.sin(angle) * CFG.From)
	local craft = make(at)
	crafts[player] = craft
	return craft
end

local function count(): number
	local n = 0
	for _ in crafts do
		n += 1
	end
	return n
end

local function step(dt: number)
	local now = os.clock()
	for player, craft in table.clone(crafts) do
		if player.Parent ~= Players then
			remove(player)
		else
			update(player, craft, dt, now)
		end
	end
	for _, player in Players:GetPlayers() do
		local hot = HeatService.isWanted(player) and HeatService.getHeat(player) >= CFG.Heat and not player:GetAttribute("Arena")
		hotFor[player] = if hot then (hotFor[player] or 0) + dt else nil
		if not paused and hot and (hotFor[player] or 0) >= CFG.After and not crafts[player] and (restUntil[player] or 0) < now and count() < CFG.Most then
			local root = rootOf(player)
			-- (it doesn't fly in a dust storm)
			if root and WeatherService.at(root.Position) ~= "dust" then
				send(player)
			end
		end
	end
end

function HelicopterService.sees(player: Player): boolean
	local craft = crafts[player]
	return craft ~= nil and craft.sees
end

function HelicopterService.init()
	if not CFG.Enabled then
		return
	end
	PoliceService.addEyes(HelicopterService.sees)
	CombatService.onCraftHit(onHit)
	Players.PlayerRemoving:Connect(function(player)
		remove(player)
		hotFor[player], restUntil[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			local ok, err = pcall(step, task.wait(INTERVAL))
			if not ok then
				warn("[HelicopterService]", err)
			end
		end
	end)
end

-- Studio test hooks: while paused none comes by itself; sends one now (or takes it away), and tells how it's doing.
function HelicopterService.debugPause(on: boolean)
	paused = on
end

function HelicopterService.debugSend(player: Player, on: boolean): any
	remove(player)
	restUntil[player], hotFor[player] = nil, nil
	return if on then send(player) else nil
end

function HelicopterService.debugCraft(player: Player): any
	return crafts[player]
end

return HelicopterService
