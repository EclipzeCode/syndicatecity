--!strict
-- The looks a player can pick for their phone in its Settings app: the wallpaper (the screen's
-- two-colour gradient) and the case (the body and its edge). The first of each is the default.
-- Shared: the server checks choices against these lists (SettingsService), the client draws them.

export type Wallpaper = { name: string, top: Color3, bottom: Color3 }
export type Case = { name: string, body: Color3, edge: Color3 }

local PhoneStyles = {}

PhoneStyles.Wallpapers = {
	{ name = "Night", top = Color3.fromRGB(34, 46, 80), bottom = Color3.fromRGB(22, 30, 54) },
	{ name = "Ink", top = Color3.fromRGB(38, 38, 44), bottom = Color3.fromRGB(16, 16, 20) },
	{ name = "Moss", top = Color3.fromRGB(34, 66, 56), bottom = Color3.fromRGB(18, 38, 34) },
	{ name = "Plum", top = Color3.fromRGB(70, 40, 76), bottom = Color3.fromRGB(36, 22, 46) },
} :: { Wallpaper }

PhoneStyles.Cases = {
	{ name = "Road yellow", body = Color3.fromRGB(244, 196, 58), edge = Color3.fromRGB(206, 154, 38) },
	{ name = "Black", body = Color3.fromRGB(40, 40, 44), edge = Color3.fromRGB(20, 20, 24) },
	{ name = "Red", body = Color3.fromRGB(214, 64, 58), edge = Color3.fromRGB(160, 40, 36) },
	{ name = "Teal", body = Color3.fromRGB(64, 170, 180), edge = Color3.fromRGB(40, 124, 132) },
} :: { Case }

-- The settings a player has, and the defaults.
export type Settings = { wallpaper: number, case: number, ringtone: boolean }

function PhoneStyles.defaults(): Settings
	return { wallpaper = 1, case = 1, ringtone = true }
end

return PhoneStyles
