--!strict
-- Plays the cutscenes (Shared/Scenes) when the server says so (SceneService): copies of everyone in it act
-- it out for this player alone, while the camera goes from shot to shot. Hold Space (A, or the corner of
-- the screen) to skip. The same framing films ordinary talks with the tales' people (`film`).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Scenes = require(ReplicatedStorage.Shared.Scenes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Tales = require(ReplicatedStorage.Shared.Tales)
local Cinema = script.Parent.Parent.Cinema
local Actor = require(Cinema.Actor)
local Face = require(Cinema.Face)
local Framing = require(Cinema.Framing)
local Screen = require(Cinema.Screen)
local Rig = require(script.Parent.Rig)
local HarborController = require(script.Parent.HarborController)
local LightingController = require(script.Parent.LightingController)
local WeatherController = require(script.Parent.WeatherController)
local PagePuzzle = require(script.Parent.Parent.UI.PagePuzzle)
local Stage = require(script.Parent.Parent.UI.Stage)

local player = Players.LocalPlayer
local HOLD = 0.9
local YOU = Color3.fromRGB(255, 214, 120)

local SceneController = {}

type Grade = { tint: Color3, saturation: number, contrast: number, brightness: number }
local rgb = Color3.fromRGB
local GRADES: { [string]: Grade } = {
	plain = { tint = rgb(255, 255, 255), saturation = 0, contrast = 0.04, brightness = 0 },
	cold = { tint = rgb(204, 228, 236), saturation = -0.1, contrast = 0.12, brightness = 0 },
	lamp = { tint = rgb(255, 232, 202), saturation = 0.06, contrast = 0.12, brightness = 0 },
	dusk = { tint = rgb(255, 222, 186), saturation = 0.1, contrast = 0.1, brightness = 0.01 },
	memory = { tint = rgb(255, 242, 222), saturation = -0.28, contrast = -0.04, brightness = 0.03 },
}

local color: ColorCorrectionEffect
local depth: DepthOfFieldEffect
local playing: string? = nil
local filming = false

function SceneController.active(): boolean
	return playing ~= nil
end

---------------------------------------------------------------------------------------------------
-- The scene's people and things
---------------------------------------------------------------------------------------------------

type Places = { [string]: CFrame }
type Thing = { model: Model, path: { from: CFrame, to: CFrame, over: number, t: number }? }
type Set = {
	folder: Folder,
	places: Places,
	people: { [string]: any },
	things: { [string]: Thing },
	lamps: { [string]: PointLight },
	sounds: { Sound },
}

local function resolve(places: Places, place: any): CFrame
	local base = places[place[1]] or places["here:"] or CFrame.identity
	return base * CFrame.new(place[2] or 0, place[3] or 0, place[4] or 0) * CFrame.Angles(0, math.rad(place[5] or 0), 0)
end

-- Words on one of a prop's faces: { text, wide, high }.
local function letter(model: Model, spot: string, words: any, ink: Color3?)
	local handle = model.PrimaryPart
	local at = handle and handle:FindFirstChild(spot)
	if not handle or not at or not at:IsA("Attachment") then
		return
	end
	local sheet = Instance.new("Part")
	sheet.Name = "Words"
	sheet.Size = Vector3.new(words[2] or 0.8, words[3] or 0.4, 0.02)
	sheet.CFrame = handle.CFrame * at.CFrame
	sheet.Transparency = 1
	sheet.CanCollide, sheet.CanQuery, sheet.CanTouch, sheet.CastShadow, sheet.Massless = false, false, false, false, true
	local board = Instance.new("SurfaceGui")
	board.Face = Enum.NormalId.Front
	board.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	board.PixelsPerStud = 260
	board.LightInfluence = 1
	board.Parent = sheet
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.PermanentMarker
	label.TextScaled = true
	label.TextColor3 = ink or Color3.fromRGB(44, 38, 48)
	label.Text = words[1]
	label.Parent = board
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = handle, sheet
	weld.Parent = sheet
	sheet.Parent = model
end

local function shownAs(model: Model, on: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = if on then 0 else 1
		elseif d:IsA("SurfaceGui") or d:IsA("Light") then
			d.Enabled = on
		end
	end
end

local function build(scene: Scenes.Scene, places: Places, owner: Player): Set
	local folder = Instance.new("Folder")
	folder.Name = "Scene"
	folder.Parent = workspace
	local set: Set = { folder = folder, places = places, people = {}, things = {}, lamps = {}, sounds = {} }
	local props = ReplicatedStorage:FindFirstChild("TaleProps")
	for name, spec in scene.props or {} do
		local source = props and props:FindFirstChild(spec.prop)
		if source and source:IsA("Model") then
			local model = source:Clone()
			model.Name = name
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
				end
			end
			if spec.scale then
				model:ScaleTo(spec.scale)
			end
			for spot, words in spec.words or {} do
				letter(model, spot, words)
			end
			model:PivotTo(resolve(places, spec.at or { "here:" }))
			model.Parent = folder
			set.things[name] = { model = model, path = nil }
			if spec.hidden then
				shownAs(model, false)
			end
		end
	end
	for name, spec in scene.cast do
		local model: Model? = nil
		if spec.kind == "you" then
			model = if owner.Character then Actor.copyOf(owner.Character) else nil
		else
			local source = Actor.source(spec.kind)
			model = if source then source:Clone() else nil
		end
		-- (nobody of that name's arrived yet: somebody will do)
		model = model or (function()
			local any = ReplicatedStorage:FindFirstChild("TaleCast")
			local first = any and any:FindFirstChildWhichIsA("Model")
			return if first then first:Clone() else nil
		end)()
		local actor = model and Actor.new(model, resolve(places, spec.at), folder)
		if actor and model then
			model.Name = name
			actor.pose = (require(Cinema.Poses) :: any)[spec.pose or "stand"]
			actor:setFace(spec.face or "neutral")
			set.people[name] = actor
			if spec.hidden then
				shownAs(model, false)
			end
		end
	end
	for name, spec in scene.cast do
		local thing = spec.hold and set.things[spec.hold]
		if thing and set.people[name] then
			set.people[name]:hold(thing.model, spec.hand)
		end
	end
	for name, spec in scene.lights or {} do
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Transparency = 1
		p.Size = Vector3.one * 0.2
		p.CFrame = resolve(places, spec.at)
		local lamp = Instance.new("PointLight")
		lamp.Color = spec.color or Color3.fromRGB(255, 218, 160)
		lamp.Range = spec.range or 18
		lamp.Brightness = (spec.bright or 1) * 0.22
		lamp.Enabled = spec.on ~= false
		lamp.Shadows = true
		lamp.Parent = p
		p.Parent = folder
		set.lamps[name] = lamp
	end
	return set
end

local function lookOf(set: Set, at: any): (() -> Vector3?)?
	if typeof(at) == "string" then
		return function()
			local other = set.people[at]
			if other then
				return other:eyes()
			end
			local thing = set.things[at]
			return if thing then thing.model:GetPivot().Position else nil
		end
	elseif typeof(at) == "table" then
		local where = resolve(set.places, at).Position
		return function()
			return where
		end
	end
	return nil
end

local function act(set: Set, what: Scenes.Act)
	local who = what[2]
	local over = what.over or 0
	if who == "sound" then
		local sound = Sounds.play(what.play, SoundService, what.loud, what.pitch)
		table.insert(set.sounds, sound)
		return
	end
	if who == "beam" then
		HarborController.force(what.on)
		return
	end
	local lamp = set.lamps[who]
	if lamp then
		if what.on ~= nil then
			lamp.Enabled = what.on
		end
		if what.bright then
			TweenService:Create(lamp, TweenInfo.new(over), { Brightness = what.bright }):Play()
		end
		return
	end
	local actor = set.people[who]
	if actor then
		if what.show ~= nil then
			shownAs(actor.model, what.show)
		end
		if what.pose then
			actor:setPose(what.pose)
		end
		if what.face then
			actor:setFace(what.face)
		end
		if what.look ~= nil then
			actor.lookAt = if what.look == false then nil else lookOf(set, what.look)
		end
		if what.move then
			actor:move(resolve(set.places, what.move), over)
		end
		if what.hold then
			local thing = set.things[what.hold]
			if thing then
				shownAs(thing.model, true)
				actor:hold(thing.model, what.hand)
			end
		end
		return
	end
	local thing = set.things[who]
	if thing then
		if what.show ~= nil then
			shownAs(thing.model, what.show)
		end
		if what.letters then
			local old = thing.model:FindFirstChild("Words")
			if old then
				old:Destroy()
			end
			letter(thing.model, what.letters[1], { what.letters[2], what.letters[3], what.letters[4] })
		end
		if what.to or what.move or what.turn then
			for _, other in set.people do
				if other.held[thing.model.Name] then
					other:letGo(thing.model)
				end
			end
		end
		if what.to then
			set.people[what.to]:hold(thing.model, what.hand)
		elseif what.move or what.turn then
			local from = thing.model:GetPivot()
			local to = if what.move then resolve(set.places, what.move) else from
			to *= CFrame.Angles(math.rad(what.turn or 0), 0, 0)
			if over <= 0 then
				thing.model:PivotTo(to)
			else
				thing.path = { from = from, to = to, over = over, t = 0 }
			end
		end
	end
end

local function step(set: Set, dt: number)
	for _, actor in set.people do
		actor:step(dt)
	end
	for _, thing in set.things do
		local path = thing.path
		if path then
			path.t += dt
			local k = math.min(1, path.t / path.over)
			thing.model:PivotTo(path.from:Lerp(path.to, Rig.smooth(k)))
			if k >= 1 then
				thing.path = nil
			end
		end
	end
end

local function headOf(actor: any): Framing.Head
	return { eyes = actor:eyes(), facing = actor.at.LookVector }
end

-- (how far round each shot had to go to see past what was in the way)
local turns: { [any]: number } = {}

local function frameOf(set: Set, shot: Scenes.Shot, ignore: { Instance }): Framing.View
	local people = set.people
	local view: Framing.View
	if shot.close and people[shot.close] then
		view = Framing.close(headOf(people[shot.close]), shot.angle, shot.dist, shot.up, shot.fov)
	elseif shot.over and people[shot.over[1]] and people[shot.over[2]] then
		view = Framing.over(headOf(people[shot.over[1]]), headOf(people[shot.over[2]]), shot.side, shot.dist, shot.up, shot.fov)
	elseif shot.two and people[shot.two[1]] and people[shot.two[2]] then
		view = Framing.two(headOf(people[shot.two[1]]), headOf(people[shot.two[2]]), shot.side, shot.dist, shot.up, shot.fov)
	elseif shot.on and set.things[shot.on] then
		local model = set.things[shot.on].model
		local box, size = model:GetBoundingBox()
		for _, actor in people do
			if actor.held[model.Name] and (actor.pose.reads or math.abs(shot.angle or 0) > 90) then
				return Framing.reading(headOf(actor), box.Position, size)
			end
		end
		view = Framing.thing(model:GetPivot(), box.Position, size, shot.angle, shot.dist, shot.up, shot.fov)
	elseif shot.wide then
		local from = resolve(set.places, shot.wide[1]).Position
		local target = lookOf(set, shot.wide[2])
		local at = (target and target()) or from + Vector3.zAxis
		-- (from where it's put, wherever that is)
		view = { from = from, at = at, fov = shot.fov or 46, focus = (at - from).Magnitude, blur = 0 }
	else
		error("a shot of nothing")
	end
	-- (somebody's face, a thing or a place can be seen from anywhere round it; two people only from where
	-- they both show)
	if shot.close or shot.on or shot.wide then
		if not turns[shot] then
			local heads: { Vector3 } = {}
			for name, actor in people do
				if name ~= shot.close and not shot.wide and actor.head.LocalTransparencyModifier < 0.9 then
					table.insert(heads, actor:eyes())
				end
			end
			turns[shot] = Framing.turn(view, table.clone(ignore), heads)
		end
		view = Framing.turned(view, turns[shot])
	end
	if shot.wide then
		return view
	end
	return Framing.clear(view, table.clone(ignore))
end

---------------------------------------------------------------------------------------------------
-- Playing one
---------------------------------------------------------------------------------------------------

local function nameOf(scene: Scenes.Scene, key: string, owner: Player): (string, Color3)
	if key == "" then
		return "", YOU
	end
	local kind = if scene.cast[key] then scene.cast[key].kind else key
	if kind == "you" then
		return if owner == player then "You" else owner.DisplayName, YOU
	end
	local person = (Missions.People :: any)[kind]
	return if person then person.name else kind, if person then person.color else YOU
end

-- Plays a scene through. Yields; returns the answer they gave, if it ends in one.
function SceneController.play(scene: Scenes.Scene, places: Places, owner: Player, options: { string }?): number?
	if playing then
		return nil
	end
	playing = scene.id
	filming = false
	Stage.stop()
	Screen.clear()
	Screen.fade("black", 0.25)
	task.wait(0.3)
	local set = build(scene, places, owner)
	local grade = GRADES[scene.look] or GRADES.plain
	color.TintColor, color.Saturation, color.Contrast, color.Brightness = grade.tint, grade.saturation, grade.contrast, grade.brightness
	color.Enabled = true
	LightingController.hold("scene", scene.clock)
	WeatherController.hold("scene", scene.weather)

	-- the real ones, out of the way
	local hidden: { any } = {}
	local story = workspace:FindFirstChild("Story")
	local others = if story then story:GetChildren() else {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(others, other.Character)
		end
	end
	-- (and the boats they came in, if they're in the picture)
	local cars = workspace:FindFirstChild("Vehicles")
	for _, car in if cars then cars:GetChildren() else {} do
		if car:IsA("Model") and car:GetAttribute("Loaner") then
			table.insert(others, car)
		end
	end
	-- (and what's in the scene as a prop of its own)
	local map = workspace:FindFirstChild("Map")
	for _, name in scene.hides or {} do
		local real = map and map:FindFirstChild(name, true)
		if real then
			table.insert(others, real)
		end
	end
	for _, model in others do
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				table.insert(hidden, d)
			end
		end
	end
	local ignore: { Instance } = { set.folder }
	table.move(others, 1, #others, 2, ignore)

	local shot: Scenes.Shot = scene.shots[1]
	local view: Framing.View? = nil
	local shotAt, shotLong = os.clock(), 1
	local skipped, holding = false, 0
	local over = false
	local pressed = false
	local button = Screen.skipButton()
	local down = button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			pressed = true
		end
	end)
	local up = button.InputEnded:Connect(function()
		pressed = false
	end)
	local ran = true
	local acting = RunService.PreSimulation:Connect(function(dt)
		step(set, dt)
	end)
	-- a soft light by the camera, so faces can be read at night
	local fill = Instance.new("Part")
	fill.Name = "Fill"
	fill.Anchored, fill.CanCollide, fill.CanQuery, fill.CanTouch, fill.Transparency = true, false, false, false, 1
	fill.Size = Vector3.one * 0.2
	local soft = Instance.new("PointLight")
	soft.Color, soft.Range, soft.Shadows = Color3.fromRGB(255, 232, 206), 20, false
	soft.Parent = fill
	fill.Parent = set.folder
	local last = CFrame.identity
	Stage.start({
		gui = Screen.gui(),
		keepCharacter = true,
		camera = function(dt: number)
			for _, one in hidden do
				one.LocalTransparencyModifier = 1
			end
			if not over then
				local held = pressed or UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
				holding = if held then holding + dt else math.max(0, holding - dt * 3)
				Screen.skipping(holding / HOLD, true)
				if holding >= HOLD or (RunService:IsStudio() and player:GetAttribute("SceneSkip")) then
					skipped = true
				end
			end
			local v = view
			if not v then
				return last, 50
			end
			local t = os.clock() - shotAt
			local k = math.clamp(t / shotLong, 0, 1)
			k = 1 - (1 - k) * (1 - k) * (if (shot.push or 0) ~= 0 then 1 else 1)
			local way = v.at - v.from
			local side = way.Unit:Cross(Vector3.yAxis)
			local from = v.from + way * ((shot.push or 0) * k) + side * ((shot.drift or 0) * k) + Vector3.new(0, (shot.rise or 0) * k, 0)
			local sway = shot.sway or 0.35
			local clock = os.clock()
			local wobble = CFrame.Angles(math.rad(math.noise(clock * 0.5, 3) * sway), math.rad(math.noise(clock * 0.45, 9) * sway), math.rad((shot.roll or 0) + math.noise(clock * 0.3, 21) * sway * 0.6))
			depth.Enabled = v.blur > 0 and not shot.sharp
			depth.FocusDistance = (v.at - from).Magnitude
			depth.InFocusRadius = math.max(1.2, v.focus * 0.32)
			depth.FarIntensity = 0.55 * v.blur
			depth.NearIntensity = 0.25 * v.blur
			last = CFrame.lookAt(from, v.at) * wobble
			local hour = Lighting.ClockTime
			soft.Brightness = if hour < 6.5 or hour > 18.5 then 0.2 else 0.08
			fill.CFrame = last * CFrame.new(-2, 1.5, 0)
			return last, v.fov
		end,
		onStop = function()
			ran = false
		end,
	})
	Screen.bars(true)
	for _, name in scene.under or {} do
		local sound = Sounds.make(name, SoundService)
		sound.Looped = true
		sound:Play()
		table.insert(set.sounds, sound)
	end
	-- everybody in their places, once, before anyone's looking
	step(set, 1 / 60)
	task.wait(0.1)
	step(set, 1 / 60)

	-- (quicker, for the tests)
	local rate = (RunService:IsStudio() and player:GetAttribute("SceneRate") :: number?) or 1
	local function live(): boolean
		return ran and not skipped
	end
	for i, one in scene.shots do
		if not live() then
			break
		end
		shot, shotAt, shotLong = one, os.clock(), Scenes.shotSeconds(one) * rate
		local acts = table.clone(one.acts or {})
		table.sort(acts, function(a, b)
			return a[1] < b[1]
		end)
		-- (Studio: straight to one of the shots, to look at it)
		if RunService:IsStudio() and i < ((player:GetAttribute("SceneFrom") :: number?) or 1) then
			for _, what in acts do
				act(set, what)
			end
			continue
		end
		while acts[1] and acts[1][1] <= 0 do
			act(set, table.remove(acts, 1) :: any)
		end
		turns[one] = nil
		view = frameOf(set, one, ignore)
		if i == 1 or i == player:GetAttribute("SceneFrom") or one.fade == "in" or one.fade == "clear" then
			Screen.fade("clear", if i == 1 then 0.8 else 0.6)
		end
		if i == 1 and scene.title then
			local tale = scene.tale and Tales.get(scene.tale)
			Screen.title(scene.title[1], scene.title[2], scene.title[3], if tale then tale.color else YOU)
		end
		-- what's said, one after another
		local says, saidAt, sayEnds = one.says or {}, 0, 0
		while live() do
			local t = os.clock() - shotAt
			while acts[1] and acts[1][1] * rate <= t do
				act(set, table.remove(acts, 1) :: any)
			end
			if t >= sayEnds and saidAt < #says then
				saidAt += 1
				local say = says[saidAt]
				local long = Scenes.lineSeconds(say[2]) * rate
				sayEnds = t + long
				local name, tint = nameOf(scene, say[1], owner)
				Screen.say(name, say[2], tint)
				local speaker = set.people[say[1]]
				if speaker then
					speaker:talk(long * 0.82)
				end
			elseif t >= sayEnds and #says > 0 then
				Screen.say(nil, nil)
			end
			-- (follows whoever's moving)
			if one.close or one.over or one.two then
				local v = view :: Framing.View
				local now = frameOf(set, one, ignore)
				local ease = 0.12
				v.from, v.at = v.from:Lerp(now.from, ease), v.at:Lerp(now.at, ease)
				v.fov += (now.fov - v.fov) * ease
				v.focus = now.focus
			elseif one.wide and typeof(one.wide[2]) == "string" then
				(view :: Framing.View).at = (view :: Framing.View).at:Lerp(frameOf(set, one, ignore).at, 0.08)
			end
			if (one.fade == "out" or one.fade == "white") and t > shotLong - 0.8 then
				Screen.fade(if one.fade == "white" then "white" else "black", 0.7)
			end
			if t >= shotLong then
				break
			end
			task.wait()
		end
		Screen.say(nil, nil)
	end

	local answer: number? = nil
	over = true
	Screen.skipping(0, false)
	if options and ran then
		if skipped then
			-- (straight to the end of it, so they know what they're answering)
			shot, shotAt, shotLong = scene.shots[#scene.shots], os.clock(), 1
			view = frameOf(set, shot, ignore)
			local says = shot.says or {}
			local say = says[#says]
			if say then
				local name, tint = nameOf(scene, say[1], owner)
				Screen.say(name, say[2], tint)
			end
		end
		Screen.fade("clear", 0.4)
		if owner == player then
			answer = if rate < 1 then player:GetAttribute("SceneAnswer") :: number? else Screen.ask(options)
		end
	end
	Screen.fade("black", 0.35)
	task.wait(0.4)
	Stage.stop()
	acting:Disconnect()
	down:Disconnect()
	up:Disconnect()
	for _, sound in set.sounds do
		sound:Destroy()
	end
	for _, actor in set.people do
		actor:destroy()
	end
	set.folder:Destroy()
	for _, one in hidden do
		if one.Parent then
			one.LocalTransparencyModifier = 0
		end
	end
	color.Enabled, depth.Enabled = false, false
	HarborController.force(nil)
	LightingController.hold("scene", nil)
	WeatherController.hold("scene", nil)
	Screen.clear()
	Screen.fade("black", 0)
	Screen.bars(false)
	Screen.fade("clear", 0.6)
	playing = nil
	return answer
end

---------------------------------------------------------------------------------------------------
-- Ordinary talks
---------------------------------------------------------------------------------------------------

local film: { npc: Model, face: any, count: number, view: Framing.View?, at: number, push: number }? = nil

local function realHead(model: Model): Framing.Head?
	local head = model:FindFirstChild("Head")
	local root = model:FindFirstChild("HumanoidRootPart")
	if head and head:IsA("BasePart") and root and root:IsA("BasePart") then
		local wide = head.Size.X / 2
		for _, worn in model:GetChildren() do
			local handle = worn:IsA("Accessory") and worn:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") and math.abs(handle.Position.Y - head.Position.Y) < 1.6 then
				local off = ((handle.Position - head.Position) * Vector3.new(1, 0, 1)).Magnitude
				wide = math.max(wide, off + math.max(handle.Size.X, handle.Size.Z) / 2)
			end
		end
		return { eyes = head.Position + Vector3.new(0, 0.12, 0), facing = root.CFrame.LookVector, wide = math.min(wide, 2.6) }
	end
	return nil
end

-- Films whoever they're talking to saying `line`: past the player's shoulder first, then closer, and both of
-- them now and then. Starts it if it isn't going. (The words go on the card with the answers:
-- ContactController.showLine.)
function SceneController.film(npc: Model, line: string)
	if playing then
		return
	end
	local mine = film
	local character = player.Character
	if not character then
		return
	end
	if not mine or mine.npc ~= npc or not filming then
		SceneController.endFilm()
		local contact = player.PlayerGui:FindFirstChild("ContactDialogue")
		film = { npc = npc, face = Face.of(npc), count = 0, view = nil, at = 0, push = 0 }
		mine = film
		-- (what's floating over their head is out of the picture)
		local marks: { BillboardGui } = {}
		for _, mark in player.PlayerGui:GetChildren() do
			if mark:IsA("BillboardGui") and mark.Enabled and mark.Name == "TaleEmblem" and mark.Adornee and mark.Adornee:IsDescendantOf(npc) then
				mark.Enabled = false
				table.insert(marks, mark)
			end
		end
		local started = Stage.start({
			gui = Screen.gui(),
			also = if contact then { contact :: ScreenGui } else nil,
			keepCharacter = true,
			camera = function(dt: number)
				local f = film
				if f and f.face then
					f.face:step(dt)
				end
				local v = f and f.view
				if not f or not v then
					return workspace.CurrentCamera.CFrame, 60
				end
				local k = 1 - math.exp(-(os.clock() - f.at) * 0.35)
				local from = v.from + (v.at - v.from) * f.push * k
				local clock = os.clock()
				depth.Enabled = true
				depth.FocusDistance = (v.at - from).Magnitude
				depth.InFocusRadius = math.max(1.5, v.focus * 0.4)
				depth.FarIntensity, depth.NearIntensity = 0.45 * v.blur, 0.2 * v.blur
				return CFrame.lookAt(from, v.at) * CFrame.Angles(math.rad(math.noise(clock * 0.5, 3) * 0.3), math.rad(math.noise(clock * 0.4, 9) * 0.3), 0), v.fov
			end,
			onStop = function()
				filming = false
				depth.Enabled = false
				Screen.say(nil, nil)
				Screen.bars(false)
				for _, mark in marks do
					mark.Enabled = true
				end
			end,
		})
		if not started then
			for _, mark in marks do
				mark.Enabled = true
			end
			film = nil
			return
		end
		filming = true
		Screen.bars(true)
	end
	local f = mine :: any
	f.count += 1
	local me, them = realHead(character), realHead(npc)
	if me and them then
		local ignore: { Instance } = { character, npc }
		local toward = ((me.eyes - them.eyes) * Vector3.new(1, 0, 1))
		-- (turned to face whoever they're talking to)
		if toward.Magnitude > 0.5 then
			them.facing = toward.Unit
		end
		local turn = f.count % 4
		local view = if f.count == 1 then Framing.over(me, them, 1)
			elseif turn == 0 then Framing.two(me, them, 1)
			elseif turn == 2 then Framing.close(them, 26)
			elseif turn == 3 then Framing.close(them, -20, 4)
			else Framing.over(me, them, -1)
		f.view = Framing.clear(view, ignore)
		f.at, f.push = os.clock(), if turn == 0 then 0.03 else 0.1
	end
	if f.face then
		f.face:talk(Scenes.lineSeconds(line) * 0.8)
	end
end

function SceneController.endFilm()
	if filming then
		filming = false
		Stage.stop()
	end
	if film and film.face then
		film.face:clear()
	end
	film = nil
end

function SceneController.init()
	Screen.init()
	PagePuzzle.init()
	-- a memory's own night (server: Story/TaleSets), out of black and back
	local function memory()
		LightingController.hold("set", player:GetAttribute("TaleClock"))
		WeatherController.hold("set", player:GetAttribute("TaleWeather"))
		if not playing then
			Screen.fade("black", 0)
			task.delay(1.4, Screen.fade, "clear", 0.9)
		end
	end
	player:GetAttributeChangedSignal("TaleClock"):Connect(memory)
	color = Instance.new("ColorCorrectionEffect")
	color.Name = "SceneColor"
	color.Enabled = false
	color.Parent = Lighting
	depth = Instance.new("DepthOfFieldEffect")
	depth.Name = "SceneFocus"
	depth.Enabled = false
	depth.Parent = Lighting

	local done = Remotes.event("SceneDone")
	Remotes.event("SceneStart").OnClientEvent:Connect(function(start: any)
		local scene = Scenes.get(start.id)
		local ok, answer = false, nil
		if scene then
			local whose: Player = start.owner or player
			scene = Scenes.cut(scene, function(tale)
				return whose:GetAttribute(`Ending_{tale}`)
			end)
			ok, answer = pcall(SceneController.play, scene, start.places, start.owner, start.options)
			if not ok then
				warn(`[Scene] {start.id}: {answer}`)
				playing = nil
				Stage.stop()
				Screen.clear()
				Screen.bars(false, true)
			end
		end
		done:FireServer(start.key, if ok then answer else nil)
	end)
	-- (the one whose story it is has answered)
	Remotes.event("SceneOver").OnClientEvent:Connect(function()
		Screen.unask()
	end)
	Remotes.event("TaleTitle").OnClientEvent:Connect(function(title: any)
		Screen.title(title.number, title.name, title.line, title.color)
	end)
	-- a line said on the way (somebody driving with you, or a thought), over the game
	local token = 0
	Remotes.event("TaleSay").OnClientEvent:Connect(function(name: any, text: any, tint: any)
		if playing or filming or typeof(text) ~= "string" then
			return
		end
		token += 1
		local mine = token
		Screen.lift(34)
		Screen.say(name, text, tint)
		task.delay(Scenes.lineSeconds(text) + 0.4, function()
			if token == mine and not playing and not filming then
				Screen.say(nil, nil)
				Screen.lift(0)
			end
		end)
	end)
end

return SceneController
