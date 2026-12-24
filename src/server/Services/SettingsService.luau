--!strict
-- The phone's settings (wallpaper, case, ringtone, and switches for the scanner, the hidden
-- compartment, the waypoint pin and showing your stats to others; Shared/PhoneStyles), saved in the player's
-- profile under `phone`. The client asks for them when the phone is built and changes one at a
-- time; every change is checked here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PhoneStyles = require(ReplicatedStorage.Shared.PhoneStyles)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local PlayerDataService = require(script.Parent.PlayerDataService)

local SettingsService = {}

-- Whether the player has `key` ("scanner", "compartment") switched on (on unless they turned it off).
function SettingsService.enabled(player: Player, key: string): boolean
	local data = PlayerDataService.get(player)
	return not data or (data.phone :: any)[key] ~= false
end

function SettingsService.get(player: Player): PhoneStyles.Settings
	local data = PlayerDataService.get(player)
	return if data then table.clone(data.phone) else PhoneStyles.defaults()
end

-- Changes one setting. Returns whether it was a valid change.
function SettingsService.set(player: Player, key: unknown, value: unknown): boolean
	local data = PlayerDataService.get(player)
	if not data then
		return false
	end
	local function whole(n: unknown, max: number): boolean
		return typeof(n) == "number" and n == n and n % 1 == 0 and n >= 1 and n <= max
	end
	if key == "wallpaper" and whole(value, #PhoneStyles.Wallpapers) then
		data.phone.wallpaper = value :: number
	elseif key == "case" and whole(value, #PhoneStyles.Cases) then
		data.phone.case = value :: number
	elseif key == "speedFx" and whole(value, 3) then
		data.phone.speedFx = value :: number
	elseif (key == "ringtone" or key == "scanner" or key == "compartment" or key == "waypoint" or key == "listed" or key == "partners" or key == "events" or key == "shareMap" or key == "subtitles") and typeof(value) == "boolean" then
		(data.phone :: any)[key] = value
	else
		return false
	end
	return true
end

function SettingsService.init()
	Remotes.func("GetPhoneSettings").OnServerInvoke = function(player: Player)
		-- the phone is built as soon as the player joins, maybe before their save has loaded
		local started = os.clock()
		while not PlayerDataService.get(player) and os.clock() - started < 15 and player.Parent do
			task.wait(0.25)
		end
		return SettingsService.get(player)
	end
	Remotes.func("SetPhoneSetting").OnServerInvoke = function(player: Player, key: unknown, value: unknown)
		return SettingsService.set(player, key, value)
	end
end

return SettingsService
