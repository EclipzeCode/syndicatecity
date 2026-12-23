--!strict
-- The radio: what each station plays, and where in it everyone is. Stations never stop: what's on
-- comes from the server's clock, so everybody in a car hears the same bar of the same song, and
-- changing back to a station finds it further on.
--
-- The music's Roblox's own licensed library (APM, on the Creator Store), instrumental.

export type Track = { name: string, id: string, seconds: number }
export type Station = { id: string, name: string, tag: string, tracks: { Track } }

local Radio = {}

local function track(name: string, id: number, seconds: number): Track
	return { name = name, id = `rbxassetid://{id}`, seconds = seconds }
end

Radio.Stations = {
	{ id = "corner", name = "Corner 95", tag = "Hip hop", tracks = {
		track("Best Times", 9039459593, 148.6),
		track("City Rap", 1846119645, 174.1),
		track("Drop It", 1842020737, 224.5),
		track("Power House", 1840044773, 150.7),
	} },
	{ id = "redline", name = "Redline FM", tag = "Loud guitars", tracks = {
		track("Gasoline", 1838981316, 169.8),
		track("Rock Force", 1845775520, 186.5),
		track("Rock 'n' Rule", 1842217974, 224.3),
		track("Rock Solid", 1845249141, 176),
	} },
	{ id = "dusty", name = "Dusty Dial", tag = "Country", tracks = {
		track("Way Out West", 1840347412, 191.4),
		track("Cowgirl Cadillac", 9045103129, 102.2),
		track("Countryville", 1836339825, 127.1),
		track("Southern Comfort", 1840916729, 150.5),
	} },
	{ id = "velvet", name = "Velvet 101", tag = "Late-night jazz", tracks = {
		track("Pacific Breeze", 9045469754, 141.9),
		track("Heat of the Night", 1840788844, 133.5),
		track("Release", 1839850592, 231.8),
		track("Steam Bass Blues", 1840792876, 99.7),
	} },
	{ id = "strut", name = "Strut Radio", tag = "Something to move to", tracks = {
		track("Strut!", 1840660434, 164.8),
		track("Shuffle Mood", 1835884976, 187.4),
		track("Pump It", 1837545452, 107),
		track("Boogie Wookie", 1838871681, 79.9),
	} },
} :: { Station }

function Radio.get(id: unknown): Station?
	for _, station in Radio.Stations do
		if station.id == id then
			return station
		end
	end
	return nil
end

-- The station after `id`, round to off ("") after the last; from off, the first.
function Radio.after(id: string?): string
	for i, station in Radio.Stations do
		if station.id == id then
			local follows = Radio.Stations[i + 1]
			return if follows then follows.id else ""
		end
	end
	return Radio.Stations[1].id
end

-- What a station's playing at `now` (the server's clock), and how many seconds into it.
function Radio.now(station: Station, now: number): (Track, number)
	local round = 0
	for _, t in station.tracks do
		round += t.seconds
	end
	local at = now % round
	for _, t in station.tracks do
		if at < t.seconds then
			return t, at
		end
		at -= t.seconds
	end
	return station.tracks[1], 0
end

return Radio
