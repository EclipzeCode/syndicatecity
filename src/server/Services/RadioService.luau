--!strict
-- Car radios (Shared/Radio): the station's the car's Radio attribute, so everyone in it hears the same
-- one, and anyone in it can change it. A driver's choice comes along to the next car they get into.
-- The Backlot's jukebox works the same way (BacklotProps tags it RadioSpeaker).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Radio = require(ReplicatedStorage.Shared.Radio)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehicleService = require(script.Parent.VehicleService)

local RadioService = {}

local EVERY = 0.2
local last: { [Player]: number } = {}
local chosen: { [Player]: string } = {}

-- Puts a station on ("" for off) in whatever they're riding in.
function RadioService.tune(player: Player, id: unknown): boolean
	local car = VehicleService.getOccupiedCar(player)
	if not car or typeof(id) ~= "string" or (id ~= "" and not Radio.get(id)) then
		return false
	end
	car:SetAttribute("Radio", id)
	chosen[player] = id
	return true
end

local function gotIn(player: Player)
	local car = VehicleService.getOccupiedCar(player)
	local favorite = chosen[player]
	if car and favorite and favorite ~= "" and car:GetAttribute("Radio") == nil and VehicleService.getDriver(car) == player then
		car:SetAttribute("Radio", favorite)
	end
end

function RadioService.init()
	Remotes.event("Radio").OnServerEvent:Connect(function(player: Player, id: unknown)
		if os.clock() - (last[player] or -1) >= EVERY then
			last[player] = os.clock()
			RadioService.tune(player, id)
		end
	end)
	local function watch(player: Player)
		local function onCharacter(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if humanoid then
				humanoid.Seated:Connect(function(seated)
					if seated then
						task.wait(0.2)
						gotIn(player)
					end
				end)
			end
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		last[player], chosen[player] = nil, nil
	end)
end

return RadioService
