--!strict
-- Every sound effect in the game: Creator Store audio (all public, free, checked to load in
-- Studio) with its volume and how far it carries. Sounds parented to a part play in 3D from it;
-- parented to SoundService or a GUI they play flat (the phone ringer).
--
-- Rolloff is InverseTapered: full volume within `near` studs, fading to silence at `far`.

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Sounds = {}

export type Def = {
	id: string,
	volume: number,
	near: number?,
	far: number?,
	looped: boolean?,
	-- one-shots: cut off after this many seconds (with a short fade), for clips with long tails
	length: number?,
	-- where in the clip to start, past any silence before the sound
	start: number?,
}

-- the fade at the end of a cut-off one-shot
local CUT_FADE = 0.35

local DEFS: { [string]: Def } = {
	-- engine loop (Roblox Resources "Car-Engine-Loop"); pitch follows speed and throttle
	Engine = { id = "rbxassetid://80317022777602", volume = 0.45, near = 12, far = 220, looped = true },
	-- tires on the ground, one loop per kind of surface
	RollPaved = { id = "rbxassetid://6560398360", volume = 0.25, near = 10, far = 120, looped = true },
	RollDirt = { id = "rbxassetid://9126157444", volume = 0.45, near = 10, far = 140, looped = true },
	RollGrass = { id = "rbxassetid://100303349931924", volume = 0.5, near = 10, far = 110, looped = true },
	RollSand = { id = "rbxassetid://9118029227", volume = 0.5, near = 10, far = 110, looped = true },
	-- braking hard or skidding
	Screech = { id = "rbxassetid://109487442763183", volume = 0.6, near = 15, far = 260, looped = true },
	-- police wail, carries a long way
	Siren = { id = "rbxassetid://4832498807", volume = 0.6, near = 30, far = 600, looped = true },
	-- v0.7 a robbed place's alarm: the siren again, quicker (RobberyService sets the pitch)
	Alarm = { id = "rbxassetid://4832498807", volume = 0.35, near = 20, far = 260, looped = true },
	-- crashes: one for hitting another car, one for anything else solid (buildings, trees, rocks).
	-- Both ring out to their own end (Sounds.hit plays them)
	CrashCar = { id = "rbxassetid://7340406550", volume = 1.1, near = 20, far = 350 },
	CrashBuilding = { id = "rbxassetid://102683443968763", volume = 0.8, near = 20, far = 350, start = 0.05 },
	-- cargo: a box slid into the boot at the pickup, set down at the dropoff
	CargoLoad = { id = "rbxassetid://9113721416", volume = 0.9, near = 10, far = 90 },
	CargoUnload = { id = "rbxassetid://9117939398", volume = 0.9, near = 10, far = 90 },
	-- surf on the beach
	Waves = { id = "rbxassetid://9119677305", volume = 0.7, near = 40, far = 300, looped = true },
	-- the pistol, and a bullet striking a car's bodywork
	Gunshot = { id = "rbxassetid://127604219525464", volume = 0.8, near = 15, far = 400, length = 1.2 },
	BulletHitMetal = { id = "rbxassetid://7046481261", volume = 0.8, near = 8, far = 160, start = 0.04 },
	-- what else a bullet does to a car: singing off the metal, a window going, the light bar
	-- shorting out, and the last one that finishes it
	Ricochet = { id = "rbxassetid://9118168612", volume = 0.55, near = 10, far = 180, start = 0.18 },
	BulletHitGlass = { id = "rbxassetid://9114614607", volume = 0.7, near = 10, far = 180 },
	BulletHitLights = { id = "rbxassetid://9116279560", volume = 0.6, near = 10, far = 160 },
	CarWrecked = { id = "rbxassetid://9120369181", volume = 0.9, near = 20, far = 350, start = 0.24 },
	-- a car horn, and a truck's (Shared/Looks makes tunes of them)
	Horn = { id = "rbxassetid://9114402619", volume = 1.3, near = 14, far = 260, start = 0.42 },
	HornTruck = { id = "rbxassetid://9114075649", volume = 0.7, near = 16, far = 260, start = 0.95 },
	-- pool: two balls knocking, and one going down
	PoolHit = { id = "rbxassetid://9120797834", volume = 0.7, near = 8, far = 70, length = 0.4 },
	PoolPot = { id = "rbxassetid://117731873975344", volume = 0.7, near = 8, far = 70 },
	-- a stun baton through the air
	Swing = { id = "rbxasset://sounds/swordslash.wav", volume = 0.5, near = 6, far = 70, start = 0.42 },
	-- a new magazine, and the slide
	Reload = { id = "rbxassetid://9113104509", volume = 0.7, near = 6, far = 60 },
	-- a car breaking down (a police car shot out of action): the engine dying, then a hiss from
	-- under the hood for as long as it's out
	EngineDie = { id = "rbxassetid://4690541787", volume = 0.8, near = 12, far = 220 },
	SteamHiss = { id = "rbxassetid://4772620521", volume = 0.35, near = 8, far = 120, looped = true },
	-- the weather (flat), the police helicopter, and a goat
	Rain = { id = "rbxassetid://5911952995", volume = 0.45, looped = true },
	Wind = { id = "rbxassetid://102354126031648", volume = 0.6, looped = true },
	-- the freight train: rolling along, and its horn (TrainController); and a drill on a vault door (CasinoService)
	Train = { id = "rbxassetid://9113119293", volume = 1.1, near = 40, far = 620, looped = true },
	TrainHorn = { id = "rbxassetid://138837778626202", volume = 0.8, near = 80, far = 1100, length = 5 },
	Drill = { id = "rbxassetid://9114242640", volume = 0.5, near = 12, far = 120, looped = true },
	Helicopter = { id = "rbxassetid://18630771616", volume = 0.7, near = 50, far = 520, looped = true },
	Goat = { id = "rbxassetid://9113443288", volume = 0.9, near = 10, far = 140 },
	-- a rubber duck, stepped on
	Squeak = { id = "rbxassetid://9125994570", volume = 0.8, near = 8, far = 120 },
	-- phone notification ringer (flat, not 3D)
	PhoneRing = { id = "rbxassetid://127205266270030", volume = 0.5 },
}
Sounds.Defs = DEFS

-- A Sound set up from its definition, not playing yet.
function Sounds.make(name: string, parent: Instance): Sound
	local def = DEFS[name]
	assert(def, `unknown sound {name}`)
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.Looped = def.looped == true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = def.near or 10
	sound.RollOffMaxDistance = def.far or 200
	sound.Parent = parent
	return sound
end

-- Plays a one-shot sound from `parent` and cleans it up afterwards. `loudness` scales the
-- volume and `pitch` sets the playback speed (a little variety stops repeats sounding canned).
function Sounds.play(name: string, parent: Instance, loudness: number?, pitch: number?): Sound
	local sound = Sounds.make(name, parent)
	sound.Volume *= loudness or 1
	sound.PlaybackSpeed = pitch or 1
	sound.TimePosition = DEFS[name].start or 0
	sound:Play()
	local length = DEFS[name].length
	if length then
		local seconds = length / sound.PlaybackSpeed
		task.delay(math.max(0, seconds - CUT_FADE), function()
			if sound.Parent then
				TweenService:Create(sound, TweenInfo.new(CUT_FADE), { Volume = 0 }):Play()
			end
		end)
		Debris:AddItem(sound, seconds + 0.05)
	end
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	-- in case it never loads or ends
	Debris:AddItem(sound, 15)
	return sound
end

-- Impacts have to sound on the frame they happen. A new Sound takes a moment to get its clip
-- ready, so each kind keeps a few that already have, on points of their own in the world: they
-- play where the knock was and ring out even if the car that made it is gone.
local HITS = 5
local hits: { [string]: { Sound } } = {}

local function hitPool(name: string): { Sound }
	local pool = hits[name]
	if not pool then
		pool = {}
		for i = 1, HITS do
			local point = Instance.new("Attachment")
			point.Name = "Hit"
			point.Parent = workspace.Terrain
			pool[i] = Sounds.make(name, point)
		end
		hits[name] = pool
	end
	return pool
end

-- Plays `name` at `position`, at once (client). Returns the Sound, which belongs to the pool.
function Sounds.hit(name: string, position: Vector3, loudness: number?, pitch: number?): Sound
	local pool = hitPool(name)
	-- one that's free, or else the one that's furthest through
	local best = pool[1]
	for _, sound in pool do
		if not sound.Playing then
			best = sound
			break
		elseif sound.TimePosition > best.TimePosition then
			best = sound
		end
	end
	(best.Parent :: Attachment).WorldPosition = position
	best.Volume = DEFS[name].volume * (loudness or 1)
	best.PlaybackSpeed = pitch or 1
	best.TimePosition = DEFS[name].start or 0
	best:Play()
	return best
end

-- Loads every sound up front so the first crash or ring plays the moment it happens instead of
-- waiting for the download. The copies it loads are kept: with none left in the game Roblox lets go
-- of the clip, and the next one to play it is a quarter of a second late. Yields; call it from a
-- spawned thread.
function Sounds.preload()
	if SoundService:FindFirstChild("LoadedSounds") then
		return
	end
	local holder = Instance.new("Folder")
	holder.Name = "LoadedSounds"
	holder.Parent = SoundService
	local list = {}
	for name in DEFS do
		local sound = Sounds.make(name, holder)
		table.insert(list, sound)
	end
	for _, name in { "CrashCar", "CrashBuilding", "BulletHitMetal", "BulletHitGlass", "BulletHitLights", "Ricochet", "CarWrecked" } do
		table.move(hitPool(name), 1, HITS, #list + 1, list)
	end
	ContentProvider:PreloadAsync(list)
end

return Sounds
