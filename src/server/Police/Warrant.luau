--!strict
-- The rules for a patrol recognising someone with a warrant out for them, as pure functions
-- (PoliceService runs them). Recognition builds while a patrol can see the player, faster the
-- easier they are to place, and fades when nobody can; when it fills up, the patrol moves in to
-- arrest them, whatever their heat.

local Warrant = {}

export type Config = {
	-- seconds of a clear look (factor 1) to be sure
	RecognizeSeconds: number,
	-- how fast it fades, per second, with nobody looking
	DecayPerSecond: number,
	-- how well a face is seen through a car's windows
	InCarFace: number,
	-- what fake plates and a disguise leave of it (Config.Evidence)
	FakePlatesFactor: number,
	DisguiseFactor: number,
}

-- How easy the player is to recognise right now (0 = not at all, 1 = at a glance). On foot their
-- face gives them away (less in disguise). In a car the police know from the file, the car does
-- (less with fake plates); in any other car, all they have is a face behind glass.
function Warrant.factor(onFoot: boolean, disguised: boolean, knownCar: boolean, fakePlates: boolean, cfg: Config): number
	local face = if disguised then cfg.DisguiseFactor else 1
	if onFoot then
		return face
	end
	local car = if knownCar then (if fakePlates then cfg.FakePlatesFactor else 1) else 0
	return math.max(car, face * cfg.InCarFace)
end

-- Recognition after `dt` seconds of being seen with `factor` (0 when nobody can see them).
function Warrant.step(value: number, factor: number, dt: number, cfg: Config): number
	if factor > 0 then
		return math.min(1, value + factor * dt / cfg.RecognizeSeconds)
	end
	return math.max(0, value - cfg.DecayPerSecond * dt)
end

-- The position of the band called `name` in `bands` (Config.Evidence.Bands), 0 if there's none.
function Warrant.bandIndex(bands: { { Name: string, Min: number } }, name: string): number
	for i, band in bands do
		if band.Name == name then
			return i
		end
	end
	return 0
end

return Warrant
