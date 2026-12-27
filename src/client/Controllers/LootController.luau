--!strict
-- Robbing and looting, acted out: whoever's holding a prompt that has moves of its own
-- (Shared/Looting) turns to it and gets to work, with the tool for it and a bag on the hip. What's on
-- show goes into the bag a piece at a time while they do (and is back if they let go), and the last
-- of it when it comes off. The looter's own client starts at once; the rest hear from LootService.
--
-- Poses are written over the default animation, eased in and out, like ActionController's clips,
-- which calls update() in its turn.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Looting = require(ReplicatedStorage.Shared.Looting)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Rig = require(script.Parent.Rig)

local LootController = {}

local player = Players.LocalPlayer
local rot, motorsOf = Rig.rot, Rig.motorsOf
local rgb = Color3.fromRGB

type Session = {
	character: Model,
	prompt: ProximityPrompt?,
	style: Looting.Style,
	at: Vector3,
	motors: { [string]: Rig.Joint },
	started: number,
	-- when it came off, or was let go
	finished: number?,
	stopped: number?,
	hold: number,
	weight: number,
	crouch: number,
	beat: number,
	tool: Model?,
	bag: Model?,
	fill: number,
	-- pieces on show, those already in the bag first
	pieces: { BasePart },
	gone: number,
	sound: Sound?,
	-- a gun that's in the hand, out of sight meanwhile
	put: { BasePart },
}

type Flyer = { part: BasePart, from: Vector3, to: () -> Vector3, arc: number, started: number, seconds: number, spin: Vector3, shrink: boolean, size: Vector3 }

local sessions: { [Model]: Session } = {}
local flyers: { Flyer } = {}
local folder: Folder
local rng = Random.new()

local FINISH = 0.75 -- the last armful, after it comes off
local MOST_FLYERS = 40
-- how far off somebody's moves still matter
local SEEN = 160

local CASH, GOLD = rgb(98, 168, 92), rgb(236, 190, 84)
local GEMS = { rgb(120, 220, 232), GOLD, rgb(236, 92, 110), rgb(140, 230, 150) }

-- seconds between beats of each style: a blow, a snip, an armful
local BEAT: { [string]: number } = { smash = 0.55, cut = 0.9, sweep = 0.5, dial = 0.7, drill = 0.12, wires = 0.6, pry = 0.8, grab = 0.45, reach = 0.5, dig = 0.8 }

---------------------------------------------------------------------------------------------------
-- Things in hand
---------------------------------------------------------------------------------------------------

local function piece(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function join(model: Model, to: BasePart, part: BasePart, at: CFrame)
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = to, part
	weld.C0 = at
	weld.Parent = part
end

local STEEL, DARK = rgb(150, 156, 166), rgb(38, 40, 48)

-- Each tool's parts, from the middle of the right hand, which points down its own -Y.
local TOOLS: { [string]: (Model, BasePart) -> () } = {
	drill = function(model, hand)
		join(model, hand, piece(model, "Grip", Vector3.new(0.3, 0.8, 0.36), DARK), CFrame.new(0, -0.1, 0) * CFrame.Angles(math.rad(-90), 0, 0))
		join(model, hand, piece(model, "Motor", Vector3.new(0.5, 1.3, 0.55), rgb(238, 158, 52)), CFrame.new(0, -0.5, -0.42))
		join(model, hand, piece(model, "Chuck", Vector3.new(0.3, 0.3, 0.3), DARK), CFrame.new(0, -1.25, -0.42))
		join(model, hand, piece(model, "Bit", Vector3.new(0.11, 0.8, 0.11), STEEL, Enum.Material.Metal), CFrame.new(0, -1.75, -0.42))
	end,
	pry = function(model, hand)
		join(model, hand, piece(model, "Bar", Vector3.new(0.16, 2.9, 0.16), rgb(176, 58, 52), Enum.Material.Metal), CFrame.new(0, -0.9, 0))
		join(model, hand, piece(model, "Claw", Vector3.new(0.24, 0.5, 0.12), STEEL, Enum.Material.Metal), CFrame.new(0, -2.42, -0.12) * CFrame.Angles(math.rad(28), 0, 0))
	end,
	cut = function(model, hand)
		join(model, hand, piece(model, "Handle", Vector3.new(0.2, 0.6, 0.24), rgb(238, 158, 52)), CFrame.new(0, -0.25, 0))
		join(model, hand, piece(model, "Blade", Vector3.new(0.05, 0.5, 0.17), rgb(214, 220, 228), Enum.Material.Metal), CFrame.new(0, -0.8, 0))
	end,
	wires = function(model, hand)
		for _, side in { -1, 1 } do
			join(model, hand, piece(model, "Handle", Vector3.new(0.12, 0.7, 0.14), rgb(196, 56, 52)), CFrame.new(side * 0.12, -0.2, 0) * CFrame.Angles(0, 0, math.rad(side * 8)))
			join(model, hand, piece(model, "Jaw", Vector3.new(0.1, 0.36, 0.12), STEEL, Enum.Material.Metal), CFrame.new(side * 0.05, -0.72, 0) * CFrame.Angles(0, 0, math.rad(side * -6)))
		end
	end,
	smash = function(model, hand)
		join(model, hand, piece(model, "Handle", Vector3.new(0.18, 1.5, 0.18), rgb(118, 78, 52), Enum.Material.Wood), CFrame.new(0, -0.35, 0))
		join(model, hand, piece(model, "Head", Vector3.new(0.4, 0.42, 1), STEEL, Enum.Material.Metal), CFrame.new(0, -1.3, -0.1))
	end,
	dig = function(model, hand)
		join(model, hand, piece(model, "Shaft", Vector3.new(0.16, 2.4, 0.16), rgb(118, 78, 52), Enum.Material.Wood), CFrame.new(0, -0.6, 0))
		join(model, hand, piece(model, "Blade", Vector3.new(0.7, 0.8, 0.1), STEEL, Enum.Material.Metal), CFrame.new(0, -2.15, 0))
	end,
}
-- those that need a bag
local BAGGED: { [string]: boolean } = { smash = true, cut = true, sweep = true, dial = true, drill = true, pry = true }

local function makeTool(s: Session)
	local build, hand = TOOLS[s.style], s.character:FindFirstChild("RightHand")
	if build and hand and hand:IsA("BasePart") then
		local model = Instance.new("Model")
		model.Name = "LootTool"
		build(model, hand)
		model.Parent = folder
		s.tool = model
	end
end

local BAG = CFrame.new(-1.45, -1.25, 0.35)

-- A duffel on a strap, on the left hip. It swells as it fills.
local function makeBag(s: Session)
	local torso = s.character:FindFirstChild("UpperTorso")
	if not torso or not torso:IsA("BasePart") then
		return
	end
	local model = Instance.new("Model")
	model.Name = "LootBag"
	local body = piece(model, "Body", Vector3.new(2, 1, 1), rgb(58, 62, 76), Enum.Material.Fabric)
	body.Shape = Enum.PartType.Cylinder
	join(model, torso, body, BAG * CFrame.Angles(0, math.rad(90), 0))
	for _, side in { -1, 1 } do
		local band = piece(model, "Band", Vector3.new(0.16, 1.06, 1.06), rgb(224, 160, 70), Enum.Material.Fabric)
		band.Shape = Enum.PartType.Cylinder
		join(model, torso, band, BAG * CFrame.new(0, 0, side * 0.55) * CFrame.Angles(0, math.rad(90), 0))
	end
	join(model, torso, piece(model, "Strap", Vector3.new(0.2, 2.75, 0.08), rgb(44, 46, 58), Enum.Material.Fabric), CFrame.new(-0.25, 0, -torso.Size.Z / 2 - 0.06) * CFrame.Angles(0, 0, math.rad(-36)))
	model.Parent = folder
	s.bag = model
end

local function swell(s: Session)
	local bag = s.bag
	if not bag then
		return
	end
	local wide = 0.75 + 0.6 * math.clamp(s.fill, 0, 1)
	for _, p in bag:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "Strap" then
			local around = if p.Name == "Band" then wide + 0.06 else wide
			p.Size = Vector3.new(p.Size.X, around, around)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Things in the air
---------------------------------------------------------------------------------------------------

local function bagSpot(s: Session): Vector3
	local torso = s.character:FindFirstChild("UpperTorso")
	return if torso and torso:IsA("BasePart") then (torso.CFrame * BAG).Position else s.at
end

local function fly(part: BasePart, from: Vector3, to: () -> Vector3, arc: number, seconds: number, shrink: boolean)
	if #flyers >= MOST_FLYERS then
		part:Destroy()
		return
	end
	part.Anchored = true
	part.CFrame = CFrame.new(from) * CFrame.Angles(0, rng:NextNumber(0, 6), 0)
	part.Parent = folder
	table.insert(flyers, {
		part = part, from = from, to = to, arc = arc, started = os.clock(), seconds = seconds, shrink = shrink, size = part.Size,
		spin = Vector3.new(rng:NextNumber(-5, 5), rng:NextNumber(-5, 5), rng:NextNumber(-5, 5)),
	})
end

local function updateFlyers()
	local now = os.clock()
	for i = #flyers, 1, -1 do
		local f = flyers[i]
		local t = (now - f.started) / f.seconds
		if t >= 1 then
			f.part:Destroy()
			flyers[i] = flyers[#flyers]
			flyers[#flyers] = nil
		else
			local at = f.from:Lerp(f.to(), t) + Vector3.new(0, f.arc * math.sin(t * math.pi), 0)
			local turn = f.spin * (now - f.started)
			f.part.CFrame = CFrame.new(at) * CFrame.Angles(turn.X, turn.Y, turn.Z)
			f.part.Size = f.size * (if f.shrink and t > 0.7 then math.max(0.15, 1 - (t - 0.7) / 0.35) else 1)
		end
	end
end

-- A bundle of notes, or something shinier, out of the spot and into the bag.
local function takeOne(s: Session, source: BasePart?)
	local kind = s.prompt and s.prompt.Parent and s.prompt.Parent:GetAttribute("Kind")
	local part
	if kind == "display" or kind == "jewelbox" then
		part = piece(folder, "Taken", Vector3.new(0.42, 0.42, 0.42), GEMS[rng:NextInteger(1, #GEMS)])
		part.Reflectance = 0.15
	elseif kind == "painting" then
		part = piece(folder, "Taken", Vector3.new(3.2, 0.5, 0.5), rgb(226, 208, 170), Enum.Material.Fabric)
		part.Shape = Enum.PartType.Cylinder
	else
		part = piece(folder, "Taken", Vector3.new(0.85, 0.3, 0.45), if kind == "vault" and source then source.Color else CASH)
	end
	local spread = Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(-0.2, 0.4), rng:NextNumber(-0.6, 0.6))
	fly(part, (if source then source.Position else s.at) + spread, function()
		return bagSpot(s)
	end, 1.1, 0.42, true)
end

local function scatter(at: Vector3, color: Color3, count: number, material: Enum.Material?, size: number)
	for _ = 1, count do
		local part = piece(folder, "Bit", Vector3.new(size, size * 0.25, size * rng:NextNumber(0.5, 1.2)), color, material)
		local to = at + Vector3.new(rng:NextNumber(-2, 2), -rng:NextNumber(1.4, 2.6), rng:NextNumber(-2, 2))
		fly(part, at, function()
			return to
		end, 1.2, rng:NextNumber(0.35, 0.6), true)
	end
end

---------------------------------------------------------------------------------------------------
-- Moves
---------------------------------------------------------------------------------------------------

-- Both arms out to the spot, and what the style does with them. `t` is how long it's been going, `p`
-- the way through this beat. All in Rig's degrees.
local function poseOf(s: Session, t: number, p: number): Rig.Pose
	local root = s.character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local up = 90
	if root then
		local to = s.at - (root.Position + Vector3.new(0, 1 - s.crouch * 1.1, 0))
		up = 90 + math.deg(math.atan2(to.Y, math.max(1.5, (to * Vector3.new(1, 0, 1)).Magnitude)))
	end
	up = math.clamp(up, 30, 140)
	local even = math.floor(t / BEAT[s.style]) % 2 == 0
	local wave = math.sin(p * math.pi)
	local pose: Rig.Pose
	local finished = s.finished
	local style = s.style

	if finished then
		-- one last armful, down into the bag
		local k = math.clamp((os.clock() - finished) / FINISH, 0, 1)
		local reach = math.clamp(1 - (k - 0.25) / 0.4, 0, 1)
		pose = {
			Waist = rot(-14 * reach, 14 * (1 - reach)),
			Neck = rot(4 - 14 * (1 - reach), 12 * (1 - reach)),
			LeftShoulder = rot(up * reach + 22 * (1 - reach), -6, -8 * (1 - reach)),
			LeftElbow = rot(12 + 40 * (1 - reach)),
			RightShoulder = rot(up * reach + 42 * (1 - reach), 6 + 48 * (1 - reach)),
			RightElbow = rot(12 + 50 * (1 - reach)),
		}
	elseif style == "smash" and t < BEAT.smash * 2 then
		-- wind up over the shoulder, then down on the glass
		local down = if p < 0.55 then 0 else math.clamp((p - 0.55) / 0.2, 0, 1)
		pose = {
			Waist = rot(8 - 26 * down, -12 + 20 * down),
			Neck = rot(2 + 10 * down),
			RightShoulder = rot(165 - (165 - up) * down, 0, 10 * (1 - down)),
			RightElbow = rot(55 - 45 * down),
			LeftShoulder = rot(up * 0.7, -20),
			LeftElbow = rot(50),
		}
	elseif style == "smash" or style == "sweep" or style == "grab" or style == "reach" then
		-- one hand in while the other's at the bag
		local a, b = if even then wave else 0, if even then 0 else wave
		local bagged = style ~= "reach"
		pose = {
			Waist = rot(-14 - 6 * wave, if even then -8 * wave else 8 * wave),
			Neck = rot(6),
			RightShoulder = rot(up - (if bagged then 34 else 12) * a, 6 + (if bagged then 42 else 0) * a),
			RightElbow = rot(12 + 55 * a),
			LeftShoulder = rot(up - (if bagged then 48 else 12) * b, -6),
			LeftElbow = rot(12 + 55 * b),
		}
	elseif style == "cut" then
		-- the blade goes round the frame: across, down, back, up
		local side = math.floor(t / BEAT.cut) % 4
		local x = if side == 0 then p elseif side == 1 then 1 elseif side == 2 then 1 - p else 0
		local y = if side == 0 then 1 elseif side == 1 then 1 - p elseif side == 2 then 0 else p
		pose = {
			Waist = rot(-6, 10 - 20 * x),
			Neck = rot(8 * y),
			RightShoulder = rot(up - 14 + 42 * y, 24 - 44 * x),
			RightElbow = rot(16),
			RightWrist = rot(10),
			LeftShoulder = rot(up + 8, -14),
			LeftElbow = rot(10),
		}
	elseif style == "dial" then
		-- an ear against the door, a click at a time one way and then the other
		local turn = (if even then p else 1 - p) * 70 - 35
		pose = {
			Waist = rot(-22, 12, 6),
			Neck = rot(-4, -38, 14 + math.sin(t * 1.3) * 3),
			RightShoulder = rot(up - 4, 10),
			RightElbow = rot(26 + math.sin(t * 6) * 1.5),
			RightWrist = rot(0, turn),
			LeftShoulder = rot(up + 14, -14),
			LeftElbow = rot(20),
		}
	elseif style == "drill" then
		local shake = math.sin(t * 70) * 1.4
		local push = math.sin(t * 1.8) * 4
		pose = {
			Waist = rot(-16 - push + shake * 0.4),
			Neck = rot(8, 0, shake * 0.4),
			RightShoulder = rot(up - 6 + shake, 8),
			RightElbow = rot(16 + push),
			LeftShoulder = rot(up - 10 + shake, -26),
			LeftElbow = rot(28 + push),
		}
	elseif style == "wires" then
		local fiddle = math.sin(t * 9) * 4
		pose = {
			Waist = rot(-18, math.sin(t * 1.1) * 5),
			Neck = rot(-6, math.sin(t * 0.8) * 10),
			RightShoulder = rot(up - 8 + fiddle, 14),
			RightElbow = rot(34 + 10 * wave),
			RightWrist = rot(0, fiddle * 4),
			LeftShoulder = rot(up - 6 - fiddle, -14),
			LeftElbow = rot(38),
			LeftWrist = rot(0, -fiddle * 3),
		}
	elseif style == "dig" then
		pose = {
			Waist = rot(-34 + 26 * wave),
			Neck = rot(4),
			RightShoulder = rot(48 + 34 * wave, 10),
			RightElbow = rot(20),
			LeftShoulder = rot(54 + 34 * wave, -22),
			LeftElbow = rot(24),
		}
	else -- pry: lean on it, and heave
		pose = {
			Waist = rot(-26 + 34 * wave, -6 * wave),
			Neck = rot(8 - 12 * wave),
			RightShoulder = rot(up - 8 - 18 * wave, 14),
			RightElbow = rot(14 + 50 * wave),
			LeftShoulder = rot(up - 12 - 18 * wave, -24),
			LeftElbow = rot(20 + 50 * wave),
		}
	end

	if s.crouch > 0.01 then
		local c = s.crouch
		pose.Root = CFrame.new(0, -1.1 * c, 0)
		pose.LeftHip, pose.RightHip = rot(68 * c), rot(68 * c)
		pose.LeftKnee, pose.RightKnee = rot(-78 * c), rot(-78 * c)
	end
	return pose
end

---------------------------------------------------------------------------------------------------
-- Starting, beats and stopping
---------------------------------------------------------------------------------------------------

-- The nearest part of what's being robbed to whoever's at it.
local function nearest(prompt: ProximityPrompt?, at: Vector3, character: Model): Vector3
	local part = prompt and prompt.Parent
	local root = character:FindFirstChild("HumanoidRootPart")
	if part and part:IsA("BasePart") and root and root:IsA("BasePart") then
		local half = part.Size * 0.4
		local here = part.CFrame:PointToObjectSpace(root.Position + Vector3.new(0, 0.5, 0))
		return part.CFrame * Vector3.new(math.clamp(here.X, -half.X, half.X), math.clamp(here.Y, -half.Y, half.Y), math.clamp(here.Z, -half.Z, half.Z))
	end
	return at
end

local function hidePieces(s: Session, count: number)
	for i, p in s.pieces do
		p.LocalTransparencyModifier = if i <= count then 1 else 0
	end
	s.gone = count
end

local function finish(s: Session)
	if sessions[s.character] == s then
		sessions[s.character] = nil
	end
	if s.tool then
		s.tool:Destroy()
	end
	if s.bag then
		s.bag:Destroy()
	end
	if s.sound then
		s.sound:Destroy()
	end
	for _, p in s.put do
		p.LocalTransparencyModifier = 0
	end
	-- (by now the server has emptied the real ones, if it came off)
	hidePieces(s, 0)
end

local function start(character: Model, prompt: ProximityPrompt?, style: Looting.Style, at: Vector3)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or not root or not root:IsA("BasePart") then
		return
	elseif camera and (camera.CFrame.Position - root.Position).Magnitude > SEEN then
		return
	end
	local old = sessions[character]
	if old then
		finish(old)
	end
	local s: Session = {
		character = character, prompt = prompt, style = style, at = nearest(prompt, at, character), motors = motorsOf(character),
		started = os.clock(), finished = nil, stopped = nil, hold = if prompt then prompt.HoldDuration else 0,
		weight = 0, crouch = 0, beat = -1, tool = nil, bag = nil, fill = 0, pieces = {}, gone = 0, sound = nil, put = {},
	}
	sessions[character] = s
	for _, tool in character:GetChildren() do
		if tool:IsA("Tool") then
			for _, p in tool:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 1
					table.insert(s.put, p)
				end
			end
		end
	end
	makeTool(s)
	if BAGGED[style] then
		makeBag(s)
		swell(s)
	end
	-- (a safe's is behind its door until it opens, and a painting goes in one)
	local spot = prompt and prompt.Name == "RobPrompt" and prompt.Parent
	if spot and (style == "smash" or style == "sweep" or style == "drill") then
		for _, p in spot:GetChildren() do
			if p.Name == "Loot" and p:IsA("BasePart") and p.Transparency < 0.95 then
				table.insert(s.pieces, p)
			end
		end
		-- the glass goes first, then off the top of the pile, the nearest before the rest
		local from = root.Position
		local function order(p: BasePart): number
			return (p.Position - from).Magnitude - p.Position.Y * 8
		end
		table.sort(s.pieces, function(a, b)
			local ga, gb = a.Transparency > 0.3, b.Transparency > 0.3
			if ga ~= gb then
				return ga
			end
			return order(a) < order(b)
		end)
	end
	if style == "drill" then
		local hand = character:FindFirstChild("RightHand")
		local sound = Sounds.make("Drill", hand or root)
		sound.PlaybackSpeed = 1.25
		sound:Play()
		s.sound = sound
	end
end

-- One blow, snip, click or armful.
local function beat(s: Session, index: number)
	local style, at = s.style, s.at
	if style == "smash" then
		if index == 1 or index == 2 then
			Sounds.hit("BulletHitGlass", at, 0.8, if index == 1 then 1.1 else 0.9)
			scatter(at, rgb(196, 232, 240), 7, Enum.Material.Glass, 0.4)
			if index == 1 and s.pieces[1] and s.pieces[1].Transparency > 0.3 then
				hidePieces(s, 1)
			end
			return
		end
	elseif style == "cut" then
		if index > 0 then
			Sounds.hit("Swing", at, 0.35, 1.5)
		end
	elseif style == "dial" then
		if index > 0 then
			Sounds.hit("PoolHit", at, 0.45, 2.2)
		end
	elseif style == "drill" then
		scatter(at, rgb(255, 196, 92), 1, Enum.Material.Neon, 0.12)
	elseif style == "wires" then
		if index % 3 == 2 then
			Sounds.hit("BulletHitLights", at, 0.4, 1.4)
			scatter(at, rgb(150, 214, 255), 5, Enum.Material.Neon, 0.14)
		end
	elseif style == "pry" then
		if index > 0 then
			Sounds.hit("BulletHitMetal", at, 0.35, 0.6)
			scatter(at, rgb(150, 126, 96), 2, nil, 0.25)
		end
	elseif style == "dig" then
		scatter(at - Vector3.new(0, 1, 0), rgb(120, 92, 68), 4, Enum.Material.Ground, 0.4)
	end

	local taking = style == "sweep" or style == "smash" or style == "drill"
	if not taking or not s.bag then
		return
	end
	-- as much of what's there as they've been at it for
	local t = os.clock() - s.started
	local due = math.floor(#s.pieces * math.clamp(t / math.max(0.1, s.hold), 0, 1) * 0.95)
	if s.gone < due then
		local from = s.gone
		hidePieces(s, due)
		for i = from + 1, math.min(due, from + 3) do
			takeOne(s, s.pieces[i])
		end
	elseif style == "sweep" and #s.pieces == 0 and index > 0 then
		takeOne(s)
	else
		return
	end
	s.fill = math.clamp(t / math.max(0.1, s.hold), 0, 1) * 0.8
	swell(s)
	Sounds.hit("CargoUnload", at, 0.3, rng:NextNumber(1.5, 1.8))
end

local function done(s: Session, pays: boolean)
	if s.finished then
		return
	end
	s.finished = os.clock()
	s.stopped = nil
	if s.sound then
		s.sound:Destroy()
		s.sound = nil
	end
	if s.tool then
		s.tool:Destroy()
		s.tool = nil
	end
	if s.style == "grab" then
		Sounds.hit("CargoLoad", s.at, 0.4, 1.3)
	elseif s.style == "wires" then
		scatter(s.at, rgb(150, 214, 255), 8, Enum.Material.Neon, 0.16)
		Sounds.hit("BulletHitLights", s.at, 0.6, 1)
	end
	if not pays then
		return
	end
	if #s.pieces > 0 then
		hidePieces(s, #s.pieces)
	end
	if not s.bag then
		makeBag(s)
	end
	s.fill = 1
	swell(s)
	local painting = s.style == "cut"
	task.spawn(function()
		for i = 1, if painting then 1 else 7 do
			if sessions[s.character] ~= s then
				return
			end
			takeOne(s)
			if i % 2 == 1 then
				Sounds.hit("CargoUnload", s.at, 0.35, 1.6)
			end
			task.wait(0.045)
		end
	end)
end

-- Everything from the server but for the looter's own start and stop, which they've already seen.
function LootController.onAction(character: Model, action: string, info: any)
	local s = sessions[character]
	if action == "Looted" then
		if not s and typeof(info.at) == "Vector3" then
			start(character, info.prompt, info.style, info.at)
			s = sessions[character]
		end
		if s then
			done(s, info.pays == true)
		end
	elseif character == player.Character then
		return
	elseif action == "LootStart" and typeof(info.at) == "Vector3" then
		start(character, info.prompt, info.style, info.at)
	elseif action == "LootStop" and s then
		s.stopped = s.stopped or os.clock()
	end
end

function LootController.busy(character: Model): boolean
	return sessions[character] ~= nil
end

-- Where the character's working, to be turned to.
function LootController.facing(character: Model): Vector3?
	local s = sessions[character]
	return if s and not s.stopped then s.at else nil
end

-- `taken` says whether a clip has the character (a cuffing, a knock from a car), which wins.
function LootController.update(dt: number, taken: (Model) -> boolean)
	local now = os.clock()
	for character, s in sessions do
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not character.Parent or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or taken(character) then
			finish(s)
			continue
		end
		local over = s.finished ~= nil and now - s.finished > FINISH
		-- (let go: a moment in case it's just come off and the word's on its way)
		local letGo = s.finished == nil and s.stopped ~= nil and now - s.stopped > 0.3
		local want = if over or letGo then 0 else 1
		s.weight += (want - s.weight) * math.min(1, dt * 12)
		if want == 0 and s.weight < 0.04 then
			finish(s)
			continue
		end
		local root = humanoid.RootPart
		local low = root ~= nil and s.at.Y < root.Position.Y - 0.9
		local walking = humanoid.MoveDirection.Magnitude > 0.1
		s.crouch += ((if low and not walking then 1 else 0) - s.crouch) * math.min(1, dt * 10)
		local t = now - s.started
		local length = BEAT[s.style]
		if not s.finished and not s.stopped then
			local index = math.floor(t / length)
			-- (a hammer lands late in its swing)
			if s.style == "smash" and index < 2 then
				index = math.floor((t + length * 0.35) / length)
			end
			if index ~= s.beat then
				s.beat = index
				beat(s, index)
			end
		end
		for joint, goal in poseOf(s, t, (t / length) % 1) do
			local motor = s.motors[joint]
			if motor then
				motor.Transform = motor.Transform:Lerp(goal, s.weight)
			end
		end
	end
end

function LootController.init()
	folder = Instance.new("Folder")
	folder.Name = "LootProps"
	folder.Parent = workspace
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, who)
		local style, at, character = Looting.styleOf(prompt), Looting.placeOf(prompt), player.Character
		if who == player and style and at and character then
			start(character, prompt, style, at)
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt, who)
		local s = player.Character and sessions[player.Character]
		if who == player and s and s.prompt == prompt then
			s.stopped = s.stopped or os.clock()
		end
	end)
	RunService.RenderStepped:Connect(updateFlyers)
end

-- Studio check: what somebody's doing, how far through and how much is in the bag.
function LootController.debugState(character: Model): (string?, number, number)
	local s = sessions[character]
	if not s then
		return nil, 0, 0
	end
	return s.style, s.gone, s.fill
end

return LootController
