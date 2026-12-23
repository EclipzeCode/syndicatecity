--!strict
-- Car horns: H (or the left stick in) at the wheel. Which one a car has is its Horn attribute
-- (Shared/Looks; server: LooksService). The driver's plays at once; the others' come from the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Looks = require(ReplicatedStorage.Shared.Looks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local FADE = 0.05

local hornEvent = Remotes.event("Horn")
local HornController = {}

local last = -math.huge

-- Plays a horn from `parent` (from nowhere in particular without one).
function HornController.play(id: string?, parent: Instance?)
	local notes = Looks.Horns[id or ""] or Looks.Horns["horn.basic"]
	for _, note in notes do
		task.delay(note.at, function()
			local from = parent or SoundService
			if parent and not parent.Parent then
				return
			end
			local sound = Sounds.make(note.sound, from)
			sound.PlaybackSpeed = note.pitch
			sound.TimePosition = Sounds.Defs[note.sound].start or 0
			sound:Play()
			task.wait(math.max(0, note.length - FADE))
			TweenService:Create(sound, TweenInfo.new(FADE), { Volume = 0 }):Play()
			task.wait(FADE + 0.02)
			sound:Destroy()
		end)
	end
end

-- The local player at the wheel of `car` sounds it.
function HornController.sound(car: Model)
	local chassis = car.PrimaryPart
	if not chassis or os.clock() - last < Config.Looks.HornCooldown then
		return
	end
	last = os.clock()
	HornController.play(car:GetAttribute("Horn") :: string?, chassis)
	hornEvent:FireServer()
end

function HornController.init()
	hornEvent.OnClientEvent:Connect(function(car: Model?)
		local chassis = car and car.PrimaryPart
		if car and chassis then
			HornController.play(car:GetAttribute("Horn") :: string?, chassis)
		end
	end)
end

return HornController
