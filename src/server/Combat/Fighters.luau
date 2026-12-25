--!strict
-- People who fight back: the computer-run crew at a turf fight or around a convoy, and anyone else
-- who has to be knocked out rather than talked to. They walk about, shoot (stylized, like the
-- police) at whoever the caller says is fair game, and go down after a few hits. No blood: they
-- tip over and fade away.
--
-- They're anchored and moved a step at a time, like a heist's guards (Heists/SiteKit), so they cost
-- next to nothing. Whoever makes some calls step() on them; nothing here runs by itself.

local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local Weapons = require(game:GetService("ReplicatedStorage").Shared.Weapons)
local GearTools = require(script.Parent.GearTools)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local CombatService = require(script.Parent.Parent.Services.CombatService)

local WALK_ANIMATION = "rbxassetid://507777826"
local HOLD_ANIMATION = "rbxassetid://507768375"
local SPEED = 11
local DOWN_SECONDS = 4

export type Options = {
	-- an Avatars kind, and what to call them
	kind: string,
	name: string,
	health: number,
	parent: Instance,
	range: number?,
	accuracy: number?,
	damage: number?,
	interval: number?,
	-- whose side they're on, for the bar over their head (clients: TargetController)
	color: Color3?,
}
export type Fighter = {
	model: Model,
	humanoid: Humanoid,
	-- their feet, facing the way they look
	ground: CFrame,
	lift: number,
	-- where they keep to, and how far they'll stray from it
	home: Vector3,
	stray: number,
	goal: Vector3,
	pauseUntil: number,
	nextShot: number,
	alive: boolean,
	walk: AnimationTrack?,
	walking: boolean,
	options: Options,
}

local Fighters = {}

-- stun batons reach these too (CombatService)
Fighters.Tag = "Fighter"

local rng = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function ignoring(): { Instance }
	local list: { Instance } = CollectionService:GetTagged(Fighters.Tag)
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- The ground under `at`, looked for from a little above it.
local function groundAt(at: Vector3): Vector3?
	rayParams.FilterDescendantsInstances = ignoring()
	local hit = workspace:Raycast(at + Vector3.new(0, 7, 0), Vector3.new(0, -22, 0), rayParams)
	return if hit then hit.Position else nil
end

local function track(humanoid: Humanoid, id: string): AnimationTrack?
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, loaded = pcall(function()
		return (animator :: Animator):LoadAnimation(animation)
	end)
	if ok and loaded then
		loaded.Looped = true
		return loaded
	end
	return nil
end

-- One of them, standing at `at` (anywhere a little above the ground), who keeps within `stray` of it.
function Fighters.make(at: Vector3, stray: number, options: Options): Fighter
	local feet = groundAt(at) or at
	local ground = CFrame.new(feet) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local model = Avatars.make(options.kind, ground, options.parent)
	model.Name = options.name
	-- (Avatars makes people nobody can hurt)
	model:SetAttribute("Npc", nil)
	CollectionService:RemoveTag(model, "Witness")
	CollectionService:AddTag(model, Fighters.Tag)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		humanoid = Instance.new("Humanoid")
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
		humanoid.Parent = model
	end
	local person = humanoid :: Humanoid
	person.MaxHealth, person.Health = options.health, options.health
	-- (clients draw their name and health themselves: TargetController)
	person.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	person.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	model:SetAttribute("Foe", options.name)
	model:SetAttribute("FoeColor", options.color)
	local pistol = Weapons.get("Pistol")
	if pistol and model:FindFirstChild("RightHand") then
		local tool = GearTools.build(pistol)
		tool.Parent = model
		local handle, hand = tool:FindFirstChild("Handle") :: BasePart?, model:FindFirstChild("RightHand") :: BasePart
		local grip = hand:FindFirstChild("RightGripAttachment") :: Attachment?
		if handle and not hand:FindFirstChild("RightGrip") then
			local weld = Instance.new("Weld")
			weld.Name = "RightGrip"
			weld.Part0, weld.Part1 = hand, handle
			weld.C0 = if grip then grip.CFrame else CFrame.new()
			weld.C1 = tool.Grip
			weld.Parent = hand
		end
		local hold = track(person, HOLD_ANIMATION)
		if hold then
			hold.Priority = Enum.AnimationPriority.Action
			hold:Play(0)
		end
	end
	return {
		model = model,
		humanoid = person,
		ground = ground,
		lift = (model:GetPivot().Position - feet).Y,
		home = feet,
		stray = stray,
		goal = feet,
		pauseUntil = 0,
		nextShot = os.clock() + rng:NextNumber(0.8, 2),
		alive = true,
		walk = track(person, WALK_ANIMATION),
		walking = false,
		options = options,
	}
end

local function setWalking(fighter: Fighter, on: boolean)
	if fighter.walking == on then
		return
	end
	fighter.walking = on
	if fighter.walk then
		if on then
			fighter.walk:Play(0.15, 1, SPEED / 14)
		else
			fighter.walk:Stop(0.15)
		end
	end
end

local function goDown(fighter: Fighter)
	fighter.alive = false
	setWalking(fighter, false)
	CollectionService:RemoveTag(fighter.model, Fighters.Tag)
	fighter.model:SetAttribute("Npc", true)
	local root = fighter.model.PrimaryPart or fighter.model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CanCollide = false
		local lying = fighter.ground * CFrame.new(0, 0.9, 1.5) * CFrame.Angles(math.rad(88), 0, 0)
		TweenService:Create(root, TweenInfo.new(0.45, Enum.EasingStyle.Bounce), { CFrame = lying }):Play()
	end
	task.delay(DOWN_SECONDS, function()
		fighter.model:Destroy()
	end)
end

local function sees(fighter: Fighter, target: BasePart): boolean
	rayParams.FilterDescendantsInstances = ignoring()
	local eye = fighter.ground.Position + Vector3.new(0, 4.5, 0)
	return workspace:Raycast(eye, target.Position - eye, rayParams) == nil
end

-- Moves one on by `dt`, shooting at the nearest of `targets` they can see. Returns whether they're
-- still standing.
function Fighters.step(fighter: Fighter, dt: number, targets: { Player }): boolean
	if not fighter.alive then
		return false
	end
	if not fighter.model.Parent then
		fighter.alive = false
		return false
	elseif fighter.humanoid.Health <= 0 then
		goDown(fighter)
		return false
	end
	local now = os.clock()
	local here = fighter.ground.Position
	local best: Player?, bestRoot: BasePart?, bestDistance = nil, nil, fighter.options.range or 75
	for _, player in targets do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local distance = if root then (root.Position - here).Magnitude else math.huge
		if root and distance < bestDistance and sees(fighter, root) then
			best, bestRoot, bestDistance = player, root, distance
		end
	end

	-- a walk to somewhere near home, and a breather
	local toGoal = (fighter.goal - here) * Vector3.new(1, 0, 1)
	local moving = toGoal.Magnitude > 0.6
	if moving then
		local stride = math.min(SPEED * dt, toGoal.Magnitude)
		local nextAt = groundAt(here + toGoal.Unit * stride)
		-- (not through a wall or a car, off an edge, or up onto something)
		rayParams.FilterDescendantsInstances = ignoring()
		local blocked = workspace:Raycast(here + Vector3.new(0, 2, 0), toGoal.Unit * (stride + 2), rayParams) ~= nil
		if nextAt and not blocked and math.abs(nextAt.Y - here.Y) < 2.5 then
			here = nextAt
		else
			fighter.goal, moving = here, false
			fighter.pauseUntil = now + 0.3
		end
	elseif now >= fighter.pauseUntil then
		local angle, away = rng:NextNumber(0, math.pi * 2), rng:NextNumber(0.2, 1) * fighter.stray
		fighter.goal = fighter.home + Vector3.new(math.cos(angle) * away, 0, math.sin(angle) * away)
		fighter.pauseUntil = now + (if best then rng:NextNumber(1.2, 2.6) else rng:NextNumber(3, 7))
	end
	setWalking(fighter, moving)
	local look = if bestRoot then bestRoot.Position - here elseif moving then toGoal else fighter.ground.LookVector
	look *= Vector3.new(1, 0, 1)
	if look.Magnitude > 0.1 then
		fighter.ground = CFrame.lookAt(here, here + look.Unit)
	else
		fighter.ground = CFrame.new(here) * fighter.ground.Rotation
	end
	fighter.model:PivotTo(fighter.ground + Vector3.new(0, fighter.lift, 0))

	if best and now >= fighter.nextShot then
		fighter.nextShot = now + (fighter.options.interval or 1.6) * rng:NextNumber(0.8, 1.25)
		CombatService.npcShoot(here + fighter.ground.LookVector * 2 + Vector3.new(0, 4, 0), best, fighter.options.accuracy or 0.3, fighter.options.damage or 14)
	end
	return true
end

function Fighters.standing(list: { Fighter }): number
	local count = 0
	for _, fighter in list do
		count += if fighter.alive then 1 else 0
	end
	return count
end

function Fighters.clear(list: { Fighter })
	for _, fighter in list do
		fighter.alive = false
		fighter.model:Destroy()
	end
	table.clear(list)
end

return Fighters
