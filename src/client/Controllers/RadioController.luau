--!strict
-- Hears the radio (Shared/Radio; server: RadioService): the car you're in plays flat, from its Radio
-- attribute, and it's at the same place in the same song for everyone aboard. The nearest other one
-- turned on (a parked car at a meet, the Backlot's jukebox) plays from where it is. The station's
-- name shows for a moment when it changes.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Radio = require(ReplicatedStorage.Shared.Radio)
local Theme = require(script.Parent.Parent.UI.Theme)
local VehicleController = require(script.Parent.VehicleController)

local player = Players.LocalPlayer

local RadioController = {}

local OWN_VOLUME, NEAR_VOLUME = 0.34, 0.5
local NEAR = 90
-- further out than this from where the song should be, and it's put right
local DRIFT = 1.2

type Set = { sound: Sound, id: string, station: string }

local gui: ScreenGui
local pill: Frame
local label: TextLabel
local shownUntil = 0

local function make(volume: number): Set
	local sound = Instance.new("Sound")
	sound.Name = "Radio"
	sound.Volume = volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 14
	sound.RollOffMaxDistance = NEAR
	sound.Parent = SoundService
	return { sound = sound, id = "", station = "" }
end

local function announce(text: string)
	label.Text = text
	pill.Visible = true
	shownUntil = os.clock() + 3
end

local function run(set: Set, station: Radio.Station?, parent: Instance, own: boolean)
	local sound = set.sound
	if not station then
		if set.id ~= "" then
			set.id, set.station = "", ""
			sound:Stop()
			sound.Parent = SoundService
		end
		return
	end
	local track, at = Radio.now(station, workspace:GetServerTimeNow())
	if sound.Parent ~= parent then
		sound.Parent = parent
	end
	if set.id ~= track.id then
		set.id = track.id
		sound.SoundId = track.id
		sound:Play()
		if own then
			announce(`{station.name}  ·  {track.name}`)
		end
	end
	set.station = station.id
	if sound.IsLoaded then
		if not sound.IsPlaying then
			sound:Play()
		end
		if math.abs(sound.TimePosition - at) > DRIFT and at < sound.TimeLength then
			sound.TimePosition = at
		end
	end
end

-- The nearest radio that's on, apart from the car we're in.
local function nearest(own: Model?): (Instance?, Radio.Station?)
	local eye = workspace.CurrentCamera.CFrame.Position
	local best: Instance?, bestStation: Radio.Station?, bestGap = nil, nil, NEAR
	local function look(part: BasePart?, holder: Instance)
		local station = Radio.get(holder:GetAttribute("Radio"))
		local gap = if part and station then (part.Position - eye).Magnitude else math.huge
		if gap < bestGap then
			best, bestStation, bestGap = part, station, gap
		end
	end
	for _, speaker in CollectionService:GetTagged("RadioSpeaker") do
		look(speaker :: BasePart, speaker)
	end
	for _, car in CollectionService:GetTagged("Vehicle") do
		if car ~= own and car:IsA("Model") then
			look(car.PrimaryPart, car)
		end
	end
	return best, bestStation
end

function RadioController.init()
	gui = Theme.new("ScreenGui", { Name = "Radio", ResetOnSpawn = false, DisplayOrder = 3, Parent = player:WaitForChild("PlayerGui") })
	pill = Theme.panel({ Name = "Station", Visible = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 132), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 34), Parent = gui })
	Theme.padding(16, 0).Parent = pill
	label = Theme.label({ Font = Theme.Fonts.Bold, TextSize = 14, TextTruncate = Enum.TextTruncate.None, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, Parent = pill })
	local own, near = make(OWN_VOLUME), make(NEAR_VOLUME)
	-- (parented to SoundService it plays flat)
	local before: string? = nil
	task.spawn(function()
		while true do
			task.wait(0.25)
			local state = VehicleController.getState()
			local car = state and state.car
			local id = car and car:GetAttribute("Radio") :: string?
			local station = Radio.get(id)
			run(own, station, SoundService, true)
			if car and before ~= nil and before ~= "" and id == "" then
				announce("Radio off")
			end
			before = if car then id else nil
			local part, other: Radio.Station? = nil, nil
			if not station then
				part, other = nearest(car)
			end
			run(near, other, part or SoundService, false)
			-- quieter while a siren's on you
			local want = if player:GetAttribute("Wanted") then OWN_VOLUME * 0.55 else OWN_VOLUME
			if math.abs(own.sound.Volume - want) > 0.01 then
				TweenService:Create(own.sound, TweenInfo.new(0.6), { Volume = want }):Play()
			end
			if pill.Visible and os.clock() > shownUntil then
				pill.Visible = false
			end
		end
	end)
end

return RadioController
