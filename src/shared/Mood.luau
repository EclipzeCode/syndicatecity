--!strict
-- How gloomy a place is, by where it is: Slackwater and the fen round it ("gloom"), and the docks'
-- cinders ("smog"). 0 out in the green, 1 right in it. The ground is painted by it (Tools.Moorland),
-- and the light and the air follow the camera through it (LightingController, AmbientController).

local Mood = {}

-- { x0, z0, x1, z1 }, all the way gloomy inside it and not at all `fade` studs outside
local PLACES: { [string]: { box: { number }, fade: number } } = {
	gloom = { box = { 3080, 830, 3900, 1640 }, fade = 640 },
	smog = { box = { 1960, -1190, 3760, 290 }, fade = 330 },
}
-- from this high up it starts to clear, and by the second it's gone
local LOW, HIGH = 140, 420

function Mood.at(kind: string, x: number, z: number): number
	local place = PLACES[kind]
	local b = place.box
	local dx, dz = math.max(b[1] - x, 0, x - b[3]), math.max(b[2] - z, 0, z - b[4])
	return math.clamp(1 - math.sqrt(dx * dx + dz * dz) / place.fade, 0, 1)
end

-- What the light's to be colored by there (Weather.grade).
function Mood.amounts(position: Vector3): { [string]: number }
	local low = 1 - math.clamp((position.Y - LOW) / (HIGH - LOW), 0, 1)
	local out = {}
	for kind in PLACES do
		local t = Mood.at(kind, position.X, position.Z)
		out[kind] = t * t * (3 - 2 * t) * low
	end
	-- (where they meet, whichever's stronger has it)
	if out.gloom > out.smog then
		out.smog *= 1 - out.gloom
	else
		out.gloom *= 1 - out.smog
	end
	return out
end

return Mood
