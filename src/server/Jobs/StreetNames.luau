--!strict
-- Names for the people at pickups and dropoffs who aren't anybody in the story. Each is out with one person
-- at a time, and none is shared with Shared/Missions' People, the syndicates' contacts or the racers
-- (ServerTestsStory checks): there's one Mags, and she's at the motel.

local StreetNames = {}

StreetNames.List = {
	"Vinnie", "Dee", "Nico", "Kit", "Joey", "Paulie", "Renny", "Oz", "Tess", "Marv", "Ritchie", "Bea",
	"Sonny", "Carla", "Mo", "Enzo", "Fitz", "Gloria", "Hal", "Inez", "Jax", "Lenny", "Lottie", "Manny",
	"Nora", "Otis", "Perry", "Quinn", "Russ", "Roxy", "Stan", "Tommy", "Uma", "Val", "Walt", "Yolanda",
	"Zeke", "Archie", "Bruno", "Connie", "Dominic", "Edie", "Felix", "Greta", "Howie", "Irma", "Jerome", "Kiki",
	"Leon", "Mabel", "Ned", "Olive", "Porter", "Ramona", "Silas", "Trixie", "Vera", "Wendell", "Ximena", "Zelda",
}

local rng = Random.new()
local left = table.clone(StreetNames.List)

-- A name nobody's using. Give it back once they've gone.
function StreetNames.take(): string
	if #left == 0 then
		return "Nobody"
	end
	return table.remove(left, rng:NextInteger(1, #left)) :: string
end

function StreetNames.give(name: string)
	if table.find(StreetNames.List, name) and not table.find(left, name) then
		table.insert(left, name)
	end
end

return StreetNames
