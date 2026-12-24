--!strict
-- The cutscenes: who's in each, where they stand, and what the camera sees, shot by shot. Each module
-- under here gives a list of them. SceneController (client) plays them; SceneService (server) says when,
-- works out where the places in them are, and keeps whoever's watching out of harm.
--
-- A place is { "cottage:Shore", x, y, z, yaw }: a spot (Server/Tales/Pieces), then an offset from it that
-- way round (x right, y up, z behind). One of the story's own places (Missions.Places) has no colon. "set:..." is a spot on a memory's own set, "here:" is where the
-- scene's played (whoever's at the middle of it), facing the way they do.
--
-- A shot looks at people by who they are, so it's right wherever they stand:
--   close = who        their face; `angle` degrees round from the front, `dist`, `up`
--   over = { a, b }    past a's shoulder at b
--   two = { a, b }     both of them from the side
--   on = prop          something small, close up; `angle`, `dist`, `up`
--   wide = { place, place or who }   from a place, looking at another
-- `push` closes in by that share over the shot (under 0: backs off), `drift` and `rise` slide it.
-- It lasts `seconds`, or as long as what's said in it.

local Scenes = {}

export type Place = { any }
-- who, what ("" for nobody in sight: a thought), and maybe only for whoever ended a tale that way:
-- "<tale>=<ending>", or a few with "&" between them (Scenes.cut)
export type Say = { string }
-- When (seconds into the shot), who or what, and what they do:
--   { 0, "marina", pose = "crossed", face = "worry", look = "voss" or place, move = place, over = seconds, hold = "box", hand = "Left" }
--   { 0, "box", show = true, move = place, over = 1, to = "voss" (into their hand), turn = degrees (about its hinge) }
--   { 0, "sound", play = "Name" }, { 0, "light", on = false }: `light` is any lamp in the scene's `lights`
--   { 0, "beam", on = false }: the harbor light's; { 0, "box", letters = { spot, text, wide, high } }: words on it
export type Act = { [any]: any }
export type Shot = {
	seconds: number?,
	close: string?,
	over: { string }?,
	two: { string }?,
	on: string?,
	wide: { any }?,
	angle: number?,
	dist: number?,
	up: number?,
	side: number?,
	fov: number?,
	push: number?,
	drift: number?,
	rise: number?,
	roll: number?,
	sway: number?,
	says: { Say }?,
	acts: { Act }?,
	-- "in" or "out" of black, "white" to it, "clear" back from it
	fade: string?,
	sharp: boolean?,
}
export type Cast = { kind: string, at: Place, pose: string?, face: string?, look: any?, hold: string?, hand: string?, hidden: boolean? }
export type Prop = { prop: string, at: Place?, hidden: boolean?, scale: number?, words: { [string]: string }? }
export type Light = { at: Place, color: Color3?, range: number?, bright: number?, on: boolean? }
export type Scene = {
	id: string,
	-- its name in the Tales app, and whose tale it's in
	name: string,
	tale: string?,
	-- how it's colored: "cold", "lamp", "dusk", "memory", or "plain"
	look: string,
	-- a time of day and weather of its own
	clock: number?,
	weather: string?,
	-- a memory's own place, if that's where it is (Server/Story/TaleSets)
	set: string?,
	-- with the mill alight
	burning: boolean?,
	-- a looping sound under it all, by name (Shared/Sounds)
	under: { string }?,
	-- the card at its start: the chapter's number, name and line
	title: { any }?,
	cast: { [string]: Cast },
	props: { [string]: Prop }?,
	lights: { [string]: Light }?,
	shots: { Shot },
	-- parts of the set to hide while it plays (names in workspace the client can see)
	hides: { string }?,
}

local byId: { [string]: Scene } = {}
Scenes.List = {} :: { Scene }
for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		for _, scene in (require :: any)(module) :: { Scene } do
			assert(not byId[scene.id], `two scenes called {scene.id}`)
			byId[scene.id] = scene
			table.insert(Scenes.List, scene)
		end
	end
end

function Scenes.get(id: unknown): Scene?
	return if typeof(id) == "string" then byId[id] else nil
end

-- A scene with only the lines that go with how their tales ended (`ending`: a tale's, by its id). A shot
-- that was only there for one of the others goes too.
function Scenes.cut(scene: Scene, ending: (tale: string) -> any): Scene
	local shots: { Shot } = {}
	local changed = false
	for _, shot in scene.shots do
		local says: { Say } = {}
		for _, say in shot.says or {} do
			local on = true
			for _, one in if say[3] then string.split(say[3], "&") else {} do
				local tale, how = string.match(one, "^(%w+)=(%w+)$")
				on = on and tale ~= nil and ending(tale :: string) == how
			end
			if on then
				table.insert(says, say)
			end
		end
		if #says == #(shot.says or {}) then
			table.insert(shots, shot)
		else
			changed = true
			if #says > 0 or shot.seconds then
				local copy = table.clone(shot)
				copy.says = says
				table.insert(shots, copy)
			end
		end
	end
	if not changed then
		return scene
	end
	local copy = table.clone(scene)
	copy.shots = shots
	return copy
end

-- How long a line stays up.
function Scenes.lineSeconds(text: string): number
	return math.clamp(1.3 + #text * 0.056, 2, 8.5)
end

function Scenes.shotSeconds(shot: Shot): number
	local said = 0
	for _, say in shot.says or {} do
		said += Scenes.lineSeconds(say[2])
	end
	return math.max(shot.seconds or 0, said, 0.5)
end

function Scenes.seconds(scene: Scene): number
	local total = 0
	for _, shot in scene.shots do
		total += Scenes.shotSeconds(shot)
	end
	return total
end

-- Every place a scene names, by its spot ("cottage:Shore").
function Scenes.spots(scene: Scene): { string }
	local seen, list = {}, {}
	local function add(place: any)
		if typeof(place) == "table" and typeof(place[1]) == "string" and not seen[place[1]] then
			seen[place[1]] = true
			table.insert(list, place[1])
		end
	end
	for _, one in scene.cast do
		add(one.at)
		add(one.look)
	end
	for _, one in scene.props or {} do
		add(one.at)
	end
	for _, one in scene.lights or {} do
		add(one.at)
	end
	for _, shot in scene.shots do
		for _, place in shot.wide or {} do
			add(place)
		end
		for _, act in shot.acts or {} do
			add(act.move)
			add(act.look)
		end
	end
	return list
end

return Scenes
