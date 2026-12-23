--!strict
-- Two more ways out of Ironhold (Config.Jail.Dig and Blast), besides the drain, a syndicate's favor and
-- bail (JailService, BailService):
--
--   digging      a soft spot in the yard. A few goes with a spoon and there's a tunnel; everyone
--                inside can dig at the same one, and use it once it's through. The tower looks that
--                way every so often: be caught at it and some of the hole's filled in, with a
--                little time added
--   from outside anyone can blow a hole in the back wall for whoever's in there. It costs them the
--                charge, and the police will be after them too
--
-- Either way they're out like anyone who escapes: wanted, and with the time still owed
-- (JailService.escape). The client's part is JailController's.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Analytics = require(script.Parent.Parent.Analytics)
local LawProps = require(script.Parent.Parent.Vehicles.LawProps)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local HeatService = require(script.Parent.HeatService)
local JailService = require(script.Parent.JailService)

local DIG = Config.Jail.Dig
local BLAST = Config.Jail.Blast
local TAGS = Config.Tags
-- the wall's face, behind the yard's fence
local WALL_BEHIND = 13.4

local JailbreakService = {}

local notice = Remotes.event("Notice")
local rng = Random.new()

-- the soft spot: how many goes it's had, whether the tower's looking, and until when it's open
local spot: { part: BasePart, prompt: ProximityPrompt, base: CFrame, model: Model? }? = nil
local dug = 0
local openUntil = 0
local watching = false
local lookChange = 0
-- the wall
local wall: { inner: BasePart, outer: BasePart, climb: ProximityPrompt, plant: ProximityPrompt, base: CFrame, model: Model? }? = nil
local breachUntil = 0
local restUntil = 0
local planted = false
local blownBy: Player? = nil

local function marker(tag: string): BasePart?
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function inmates(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if JailService.isJailed(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function point(name: string, cframe: CFrame): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Transparency = 1
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Size = Vector3.one
	p.CFrame = cframe
	p.Parent = workspace
	return p
end

local function ask(parent: BasePart, name: string, action: string, object: string, hold: number, reach: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = reach
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

---------------------------------------------------------------------------------------------------
-- Digging
---------------------------------------------------------------------------------------------------

local function showHole()
	local s = spot
	if not s then
		return
	end
	local open = os.clock() < openUntil
	if (dug > 0 or open) and not s.model then
		s.model = LawProps.hole(s.base)
	elseif dug <= 0 and not open and s.model then
		s.model:Destroy()
		s.model = nil
	end
	if s.model then
		s.model:ScaleTo(0.4 + 0.6 * (if open then 1 else dug / DIG.Goes))
		s.model:PivotTo(s.base)
	end
	s.prompt.ActionText = if open then "Crawl out" else "Dig"
	s.prompt.ObjectText = if open then "The tunnel's through" else `Soft ground · {dug}/{DIG.Goes}`
	s.prompt.HoldDuration = if open then 0.5 else DIG.HoldSeconds
	s.part:SetAttribute("Watched", if open then nil else watching)
end

-- One go at it. Returns what came of it.
function JailbreakService.dig(player: Player): string?
	if not JailService.isJailed(player) or not spot then
		return nil
	end
	if os.clock() < openUntil then
		JailService.escape(player, 1, "tunnel")
		return "out"
	end
	if watching then
		dug = math.max(0, dug - DIG.CaughtLoses)
		showHole()
		JailService.caughtDigging(player, DIG.CaughtSeconds)
		return "caught"
	end
	dug += 1
	Sounds.play("CargoUnload", (spot :: any).part, 0.6, 0.7)
	if dug >= DIG.Goes then
		dug = 0
		openUntil = os.clock() + DIG.OpenSeconds
		for _, inmate in inmates() do
			notice:FireClient(inmate, "tunnel", `The tunnel's through. Get out before they find it: {DIG.OpenSeconds} seconds.`)
		end
	end
	showHole()
	return "dug"
end

---------------------------------------------------------------------------------------------------
-- The wall
---------------------------------------------------------------------------------------------------

local function showWall()
	local w = wall
	if not w then
		return
	end
	local open = os.clock() < breachUntil
	if open and not w.model then
		w.model = LawProps.breach(w.base)
	elseif not open and w.model then
		w.model:Destroy()
		w.model = nil
		blownBy = nil
	end
	w.climb.Enabled = open
	w.plant.Enabled = not open and not planted and os.clock() > restUntil and #inmates() > 0
end

local function puff(at: Vector3)
	local boom = Instance.new("Explosion")
	boom.BlastPressure = 0
	boom.BlastRadius = 0
	boom.DestroyJointRadiusPercent = 0
	boom.ExplosionType = Enum.ExplosionType.NoCraters
	boom.Position = at
	boom.Parent = workspace
end

-- Sets the charge. Returns whether they did, and why not.
function JailbreakService.plant(player: Player): (boolean, string?)
	local w = wall
	if not w or planted or os.clock() < math.max(restUntil, breachUntil) then
		return false, "Not now"
	elseif JailService.isJailed(player) or player:GetAttribute("OnDuty") then
		return false, "Not you"
	elseif #inmates() == 0 then
		return false, "There's nobody in there"
	elseif not EconomyService.spend(player, "dirty", BLAST.Cost, "charge") then
		return false, `A charge costs ${BLAST.Cost} in cash`
	end
	planted = true
	showWall()
	notice:FireClient(player, "breach", `It's set. Get back: {BLAST.FuseSeconds} seconds.`)
	for _, inmate in inmates() do
		notice:FireClient(inmate, "breach", `{player.DisplayName}'s at the back wall. Stand clear, and be ready to run.`)
	end
	Analytics.event(player, "JailBlast", BLAST.Cost)
	task.delay(BLAST.FuseSeconds, function()
		planted = false
		breachUntil = os.clock() + BLAST.OpenSeconds
		restUntil = breachUntil + BLAST.RestSeconds
		blownBy = player
		puff(w.base.Position + Vector3.new(0, 4, 0))
		Sounds.play("CrashCar", w.outer, 1.4, 0.5)
		showWall()
		if player.Parent == Players then
			HeatService.raiseTo(player, BLAST.Heat)
		end
	end)
	return true, nil
end

function JailbreakService.climb(player: Player): boolean
	if os.clock() >= breachUntil or not JailService.isJailed(player) then
		return false
	end
	JailService.escape(player, 1, "breach")
	local friend = blownBy
	if friend and friend.Parent == Players and friend ~= player then
		FeatService.count(friend, "jailbreak")
		notice:FireClient(friend, "breach", `{player.DisplayName}'s out. Get them away from here.`)
	end
	return true
end

---------------------------------------------------------------------------------------------------

local function step()
	local now = os.clock()
	if #inmates() == 0 then
		dug = 0
	elseif now > lookChange then
		watching = not watching
		local range = if watching then DIG.WatchSeconds else DIG.ClearSeconds
		lookChange = now + rng:NextNumber(range[1], range[2])
	end
	showHole()
	showWall()
end

function JailbreakService.init()
	local cell, drain, outside = marker(TAGS.JailCell), marker(TAGS.JailEscape), marker(TAGS.JailOutside)
	if not cell or not drain or not outside then
		return
	end
	-- the far back corner from the drain
	local l = cell.CFrame:PointToObjectSpace(drain.Position)
	local ground = drain.Position.Y + 0.1
	local function at(x: number, z: number): CFrame
		local p = cell.CFrame * Vector3.new(x, 0, z)
		return CFrame.new(p.X, ground, p.Z) * cell.CFrame.Rotation
	end
	local digAt = at(-l.X * 0.9, l.Z - 6)
	local part = point("DigSpot", digAt * CFrame.new(0, 1.5, 0))
	CollectionService:AddTag(part, "DigSpot")
	spot = { part = part, prompt = ask(part, "Dig", "Dig", "Soft ground", DIG.HoldSeconds, 8), base = digAt, model = nil }
	;(spot :: any).prompt.Triggered:Connect(function(player)
		JailbreakService.dig(player)
	end)
	-- the middle of the back wall
	local out = cell.CFrame:PointToObjectSpace(outside.Position)
	local side = math.sign(l.Z)
	local wallZ = side * cell.Size.Z / 2
	local inner = point("WallInside", at(0, wallZ - side * 3) * CFrame.new(0, 2.5, 0))
	local outer = point("WallOutside", at(0, out.Z - side * 3) * CFrame.new(0, 2.5, 0))
	local climb = ask(inner, "Climb", "Climb out", "The wall's down", 0.6, 14)
	local plant = ask(outer, "Plant", "Blow the wall", `Get someone out · ${BLAST.Cost}`, 3, 16)
	climb.Enabled, plant.Enabled = false, false
	wall = { inner = inner, outer = outer, climb = climb, plant = plant, base = at(0, wallZ + side * WALL_BEHIND) * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0), model = nil }
	climb.Triggered:Connect(function(player)
		JailbreakService.climb(player)
	end)
	plant.Triggered:Connect(function(player)
		local ok, why = JailbreakService.plant(player)
		if not ok and why then
			notice:FireClient(player, "breach", why)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			step()
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks
---------------------------------------------------------------------------------------------------

function JailbreakService.debugLook(on: boolean)
	watching = on
	lookChange = os.clock() + 60
	showHole()
end

function JailbreakService.debugState(): any
	return { dug = dug, open = os.clock() < openUntil, breached = os.clock() < breachUntil, spot = spot, wall = wall }
end

function JailbreakService.debugBreach(by: Player?)
	breachUntil = os.clock() + 10
	blownBy = by
	showWall()
end

function JailbreakService.debugReset()
	dug, openUntil, breachUntil, restUntil, planted = 0, 0, 0, 0, false
	showHole()
	showWall()
end

return JailbreakService
