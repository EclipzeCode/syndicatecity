--!strict
-- The look of each time of day, for the polished-stylized lighting (v0.5): warm sun and soft
-- neutral shadows by day, a golden hour, a violet twilight and a readable moonlit blue night.
-- MapBuilder.applyLighting bakes the day preset into the place; the client's LightingController
-- blends between the presets as Lighting.ClockTime moves.

export type Preset = {
	Brightness: number,
	ExposureCompensation: number,
	ColorShiftTop: Color3,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	-- Atmosphere
	AtmosphereColor: Color3,
	AtmosphereDecay: Color3,
	AtmosphereDensity: number,
	Glare: number,
	Haze: number,
	-- ColorCorrectionEffect
	Saturation: number,
	Contrast: number,
	Tint: Color3,
	-- BloomEffect and SunRaysEffect
	BloomIntensity: number,
	BloomThreshold: number,
	SunRays: number,
}

local rgb = Color3.fromRGB

local LightingPresets = {}

LightingPresets.Day = {
	Brightness = 3.4,
	ExposureCompensation = 0,
	ColorShiftTop = rgb(255, 226, 186),
	Ambient = rgb(92, 90, 104),
	OutdoorAmbient = rgb(150, 148, 162),
	AtmosphereColor = rgb(198, 222, 240),
	AtmosphereDecay = rgb(100, 128, 172),
	AtmosphereDensity = 0.3,
	Glare = 0.3,
	Haze = 1.1,
	Saturation = 0.12,
	Contrast = 0.1,
	Tint = rgb(255, 244, 230),
	BloomIntensity = 0.5,
	BloomThreshold = 1.3,
	SunRays = 0.05,
} :: Preset

LightingPresets.Dawn = {
	Brightness = 2.6,
	ExposureCompensation = 0.05,
	ColorShiftTop = rgb(255, 190, 160),
	Ambient = rgb(84, 76, 100),
	OutdoorAmbient = rgb(140, 126, 150),
	AtmosphereColor = rgb(255, 206, 190),
	AtmosphereDecay = rgb(140, 110, 140),
	AtmosphereDensity = 0.33,
	Glare = 0.6,
	Haze = 1.7,
	Saturation = 0.15,
	Contrast = 0.1,
	Tint = rgb(255, 234, 226),
	BloomIntensity = 0.6,
	BloomThreshold = 1.2,
	SunRays = 0.08,
} :: Preset

LightingPresets.Golden = {
	Brightness = 3.0,
	ExposureCompensation = 0,
	ColorShiftTop = rgb(255, 172, 110),
	Ambient = rgb(96, 82, 100),
	OutdoorAmbient = rgb(150, 124, 140),
	AtmosphereColor = rgb(255, 196, 160),
	AtmosphereDecay = rgb(150, 96, 120),
	AtmosphereDensity = 0.32,
	Glare = 0.9,
	Haze = 1.8,
	Saturation = 0.22,
	Contrast = 0.12,
	Tint = rgb(255, 228, 206),
	BloomIntensity = 0.6,
	BloomThreshold = 1.2,
	SunRays = 0.1,
} :: Preset

LightingPresets.Twilight = {
	Brightness = 2.0,
	ExposureCompensation = 0.12,
	ColorShiftTop = rgb(200, 150, 190),
	Ambient = rgb(70, 62, 96),
	OutdoorAmbient = rgb(110, 100, 150),
	AtmosphereColor = rgb(150, 130, 190),
	AtmosphereDecay = rgb(70, 60, 110),
	AtmosphereDensity = 0.33,
	Glare = 0.3,
	Haze = 1.6,
	Saturation = 0.12,
	Contrast = 0.12,
	Tint = rgb(230, 214, 255),
	BloomIntensity = 0.55,
	BloomThreshold = 1.3,
	SunRays = 0,
} :: Preset

LightingPresets.Night = {
	Brightness = 2.3,
	ExposureCompensation = 0.35,
	ColorShiftTop = rgb(160, 174, 220),
	Ambient = rgb(98, 102, 126),
	OutdoorAmbient = rgb(132, 140, 172),
	AtmosphereColor = rgb(76, 90, 132),
	AtmosphereDecay = rgb(38, 46, 84),
	AtmosphereDensity = 0.34,
	Glare = 0,
	Haze = 1.4,
	-- low bloom over a high threshold and gentle contrast: lamps and windows read as lit without
	-- glaring
	Saturation = -0.06,
	Contrast = 0.04,
	Tint = rgb(226, 232, 250),
	BloomIntensity = 0.5,
	BloomThreshold = 1.35,
	SunRays = 0,
} :: Preset

-- Keyframes through the day (ClockTime hours, in order). Between two keys the look blends
-- smoothly; the list wraps from the last key back round to the first.
LightingPresets.Keys = {
	{ time = 4.8, preset = LightingPresets.Night },
	{ time = 5.9, preset = LightingPresets.Dawn },
	{ time = 7.6, preset = LightingPresets.Day },
	{ time = 16.2, preset = LightingPresets.Day },
	{ time = 17.4, preset = LightingPresets.Golden },
	{ time = 18.4, preset = LightingPresets.Twilight },
	{ time = 19.6, preset = LightingPresets.Night },
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- The look at `clock` (0-24), blended between the keyframes either side of it.
function LightingPresets.at(clock: number): Preset
	local keys = LightingPresets.Keys
	local prev, nextKey = keys[#keys], keys[1]
	for i, key in keys do
		if clock < key.time then
			nextKey = key
			prev = keys[if i == 1 then #keys else i - 1]
			break
		end
		prev = key
		nextKey = keys[i % #keys + 1]
	end
	local span = (nextKey.time - prev.time) % 24
	local t = if span > 0 then ((clock - prev.time) % 24) / span else 0
	t = t * t * (3 - 2 * t) -- ease in and out
	local a, b = prev.preset, nextKey.preset
	return {
		Brightness = lerp(a.Brightness, b.Brightness, t),
		ExposureCompensation = lerp(a.ExposureCompensation, b.ExposureCompensation, t),
		ColorShiftTop = a.ColorShiftTop:Lerp(b.ColorShiftTop, t),
		Ambient = a.Ambient:Lerp(b.Ambient, t),
		OutdoorAmbient = a.OutdoorAmbient:Lerp(b.OutdoorAmbient, t),
		AtmosphereColor = a.AtmosphereColor:Lerp(b.AtmosphereColor, t),
		AtmosphereDecay = a.AtmosphereDecay:Lerp(b.AtmosphereDecay, t),
		AtmosphereDensity = lerp(a.AtmosphereDensity, b.AtmosphereDensity, t),
		Glare = lerp(a.Glare, b.Glare, t),
		Haze = lerp(a.Haze, b.Haze, t),
		Saturation = lerp(a.Saturation, b.Saturation, t),
		Contrast = lerp(a.Contrast, b.Contrast, t),
		Tint = a.Tint:Lerp(b.Tint, t),
		BloomIntensity = lerp(a.BloomIntensity, b.BloomIntensity, t),
		BloomThreshold = lerp(a.BloomThreshold, b.BloomThreshold, t),
		SunRays = lerp(a.SunRays, b.SunRays, t),
	}
end

-- Sets Lighting and its effects (found by class) to a preset. Effects that aren't there are
-- skipped, so this is safe before MapBuilder has made them.
function LightingPresets.apply(lighting: Lighting, p: Preset)
	lighting.Brightness = p.Brightness
	lighting.ExposureCompensation = p.ExposureCompensation
	lighting.ColorShift_Top = p.ColorShiftTop
	lighting.Ambient = p.Ambient
	lighting.OutdoorAmbient = p.OutdoorAmbient
	local atmosphere = lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Color = p.AtmosphereColor
		atmosphere.Decay = p.AtmosphereDecay
		atmosphere.Density = p.AtmosphereDensity
		atmosphere.Glare = p.Glare
		atmosphere.Haze = p.Haze
	end
	local color = lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if color then
		color.Saturation = p.Saturation
		color.Contrast = p.Contrast
		color.TintColor = p.Tint
	end
	local bloom = lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = p.BloomIntensity
		bloom.Threshold = p.BloomThreshold
	end
	local rays = lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Intensity = p.SunRays
	end
end

return LightingPresets
