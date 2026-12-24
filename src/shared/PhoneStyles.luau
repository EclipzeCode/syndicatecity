--!strict
-- The looks a player can pick for their phone in its Settings app: the wallpaper (the home
-- screen's two-color gradient; apps draw on their own dark background) and the case (the body
-- and its edge). The first of each is the default: a white wallpaper in a black case.
-- Shared: the server checks choices against these lists (SettingsService), the client draws them.
-- Saves keep the choices as positions in these lists, so a reorder needs a save migration
-- (PlayerDataService, schema 3 moved White and Black to the front).

export type Wallpaper = { name: string, top: Color3, bottom: Color3 }
export type Case = { name: string, body: Color3, edge: Color3 }

local PhoneStyles = {}

PhoneStyles.Wallpapers = {
	{ name = "White", top = Color3.fromRGB(252, 252, 254), bottom = Color3.fromRGB(222, 226, 236) },
	{ name = "Night", top = Color3.fromRGB(34, 46, 80), bottom = Color3.fromRGB(22, 30, 54) },
	{ name = "Ink", top = Color3.fromRGB(38, 38, 44), bottom = Color3.fromRGB(16, 16, 20) },
	{ name = "Moss", top = Color3.fromRGB(34, 66, 56), bottom = Color3.fromRGB(18, 38, 34) },
	{ name = "Plum", top = Color3.fromRGB(70, 40, 76), bottom = Color3.fromRGB(36, 22, 46) },
} :: { Wallpaper }

PhoneStyles.Cases = {
	{ name = "Black", body = Color3.fromRGB(26, 26, 28), edge = Color3.fromRGB(58, 58, 62) },
	{ name = "Road yellow", body = Color3.fromRGB(244, 196, 58), edge = Color3.fromRGB(206, 154, 38) },
	{ name = "Red", body = Color3.fromRGB(214, 64, 58), edge = Color3.fromRGB(160, 40, 36) },
	{ name = "Teal", body = Color3.fromRGB(64, 170, 180), edge = Color3.fromRGB(40, 124, 132) },
} :: { Case }

-- The settings a player has, and the defaults. `scanner` and `compartment` switch the black
-- market's police scanner (patrols on the GPS) and hidden compartment off without selling them.
-- `waypoint` (v0.6) is the pin in the world over the GPS's destination (missing on older saves:
-- on). `listed` lets other players find the player's stats in search and the top 100 (missing on
-- older saves: on). `events` is the server's events (EventService; missing: on).
-- `shareMap` puts the player on their syndicate's and partners' maps (MatesService; missing: on).
-- `subtitles`: large ones in the cutscenes (missing: off).
-- `speedFx`: the effects at speed (SpeedController): 1 full, 2 light, 3 off (missing: light on a
-- phone, full on anything else).
export type Settings = { wallpaper: number, case: number, ringtone: boolean, scanner: boolean, compartment: boolean, waypoint: boolean?, listed: boolean?, partners: boolean?, events: boolean?, shareMap: boolean?, speedFx: number?, subtitles: boolean? }

function PhoneStyles.defaults(): Settings
	return { wallpaper = 1, case = 1, ringtone = true, scanner = true, compartment = true, waypoint = true, listed = true, partners = true, events = true, shareMap = true, subtitles = false }
end

-- Whether a wallpaper is light enough that text on it should be dark (the home screen's labels
-- and the status bar).
function PhoneStyles.isLight(wallpaper: Wallpaper): boolean
	local c = wallpaper.top:Lerp(wallpaper.bottom, 0.5)
	return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B > 0.6
end

-- A save from before schema 3: White was added to the front of the wallpapers and Black moved to
-- the front of the cases. A phone still on the old defaults (the first of each) gets the new
-- ones; any other choice keeps the same look at its new position.
function PhoneStyles.migrate(settings: Settings)
	if settings.wallpaper == 1 and settings.case == 1 then
		return
	end
	settings.wallpaper += 1
	settings.case = if settings.case == 1 then 2 elseif settings.case == 2 then 1 else settings.case
end

return PhoneStyles
