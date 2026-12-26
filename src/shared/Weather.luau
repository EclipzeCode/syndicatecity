--!strict
-- The weather's rules (Config.Weather), pure: what it is where, what it does to the roads and to how
-- far the police can see, and how it colors the light. WeatherService decides what's on (the
-- workspace's Weather attribute); WeatherController shows it.
--
--   rain  the roads are slick, and the police see a little less far. It never reaches the desert
--   fog   the police see half as far
--   dust  a storm in the desert only: hardly anyone can see anything

local Config = require(script.Parent.Config)
local LightingPresets = require(script.Parent.LightingPresets)

local CFG = Config.Weather

export type Kind = "clear" | "rain" | "fog" | "dust"

local Weather = {}

function Weather.inDesert(position: Vector3): boolean
	local D = CFG.Desert
	return position.X > D.Min.X and position.X < D.Max.X and position.Z > D.Min.Y and position.Z < D.Max.Y
end

-- What `kind` of weather comes to at `position`.
function Weather.at(kind: unknown, position: Vector3): Kind
	local desert = Weather.inDesert(position)
	if kind == "rain" and not desert then
		return "rain"
	elseif kind == "dust" and desert then
		return "dust"
	elseif kind == "fog" then
		return "fog"
	end
	return "clear"
end

local function effect(kind: Kind): any
	return (CFG.Kinds :: any)[kind] or { Sight = 1, Grip = 1, Brake = 1 }
end

-- How far the police see in it, as a share of what they usually do.
function Weather.sight(kind: Kind): number
	return effect(kind).Sight
end

-- What's left of a car's grip and brakes on the road.
function Weather.road(kind: Kind): (number, number)
	local e = effect(kind)
	return e.Grip, e.Brake
end

-- What comes next: `roll` from 0 to 1. Never the same twice running, and a dust storm only when
-- there's someone out there to be in it.
function Weather.pick(roll: number, last: Kind, desert: boolean): Kind
	local options, total = {}, 0
	for _, kind in { "rain", "fog", "dust" } do
		if kind ~= last and (kind ~= "dust" or desert) then
			local weight = (CFG.Weights :: any)[kind]
			total += weight
			table.insert(options, { kind = kind, weight = weight })
		end
	end
	local at = roll * total
	for _, option in options do
		at -= option.weight
		if at <= 0 then
			return option.kind :: any
		end
	end
	return options[#options].kind :: any
end

local rgb = Color3.fromRGB
-- what each does to the light: [1] how much of its own color it brings, and where it takes the rest
local LOOKS: { [string]: any } = {
	rain = { color = rgb(196, 204, 214), decay = rgb(168, 178, 192), density = 0.46, haze = 3.2, bright = 0.5, saturation = -0.12, contrast = 0.04, exposure = 0.16, tint = rgb(234, 240, 246), glare = 0, rays = 0 },
	fog = { color = rgb(222, 226, 232), decay = rgb(204, 210, 220), density = 0.68, haze = 6, bright = 0.55, saturation = -0.16, contrast = 0.03, exposure = 0.18, tint = rgb(238, 240, 246), glare = 0, rays = 0 },
	-- (these two aren't weather: how Slackwater and the docks always are, Shared/Mood)
	gloom = { color = rgb(190, 197, 201), decay = rgb(164, 170, 174), density = 0.44, haze = 3.6, bright = 0.76, saturation = -0.18, contrast = 0.12, exposure = 0.3, tint = rgb(224, 233, 238), glare = 0, rays = 0 },
	smog = { color = rgb(204, 196, 184), decay = rgb(150, 142, 140), density = 0.36, haze = 2.3, bright = 0.82, saturation = -0.06, contrast = 0.14, exposure = 0.02, tint = rgb(246, 238, 226), glare = 0.2, rays = 0.02 },
	dust = { color = rgb(222, 168, 108), decay = rgb(214, 156, 98), density = 0.72, haze = 6, bright = 0.72, saturation = 0.04, contrast = 0.06, exposure = 0.12, tint = rgb(255, 226, 184), glare = 0, rays = 0 },
}

-- The look of `preset` with this much of each weather over it (0 to 1). By night the weather's own
-- color is as dark as the sky's.
function Weather.grade(preset: LightingPresets.Preset, amounts: { [string]: number }): LightingPresets.Preset
	local p = preset
	for kind, look in LOOKS do
		local t = amounts[kind] or 0
		if t > 0.001 then
			local sky = p.AtmosphereColor
			local dark = math.clamp(math.max(sky.R, sky.G, sky.B) * 1.1, 0.3, 1)
			local function dim(c: Color3): Color3
				return Color3.new(c.R * dark, c.G * dark, c.B * dark)
			end
			local function mix(a: number, b: number): number
				return a + (b - a) * t
			end
			p = table.clone(p)
			p.AtmosphereColor = p.AtmosphereColor:Lerp(dim(look.color), t)
			p.AtmosphereDecay = p.AtmosphereDecay:Lerp(dim(look.decay), t)
			p.AtmosphereDensity = mix(p.AtmosphereDensity, math.max(p.AtmosphereDensity, look.density))
			p.Haze = mix(p.Haze, math.max(p.Haze, look.haze))
			p.Glare = mix(p.Glare, look.glare)
			p.SunRays = mix(p.SunRays, look.rays)
			p.Brightness = mix(p.Brightness, p.Brightness * look.bright)
			p.Saturation = mix(p.Saturation, look.saturation)
			p.Contrast = mix(p.Contrast, math.min(p.Contrast, look.contrast))
			p.ExposureCompensation = mix(p.ExposureCompensation, p.ExposureCompensation + look.exposure)
			p.Tint = p.Tint:Lerp(look.tint, t)
		end
	end
	return p
end

return Weather
