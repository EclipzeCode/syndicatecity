--!strict
-- The rules for a player's investigation file, as pure functions (EvidenceService keeps the file
-- itself in the save and runs these on it). A file is a list of pieces of evidence; each one is a
-- trace that points at the player, with a strength that fades over time. The file's strength is
-- the sum of its pieces, and that total decides the band the phone shows (Config.Evidence.Bands).

local Evidence = {}

-- One piece of evidence. `kind` says what it is ("camera", "witness", "car", ...), `strength` is
-- what it's worth now (it fades), `createdAt` is os.time() when it was found. The rest says what
-- it points at, so later evidence can be matched with it and some of it destroyed: the job it came
-- from, the car (Evidence.carKey), a place (a pickup, dropoff or landmark name), a route
-- ("pickup>dropoff") and its source (which camera, say), so it can be destroyed at the source.
export type Piece = {
	kind: string,
	strength: number,
	createdAt: number,
	job: string?,
	car: string?,
	place: string?,
	route: string?,
	source: string?,
}

export type Band = { Name: string, Min: number }

-- What `strength` is worth after `seconds` with the given half-life.
function Evidence.fade(strength: number, seconds: number, halfLife: number): number
	if seconds <= 0 then
		return strength
	end
	return strength * 0.5 ^ (seconds / halfLife)
end

-- Fades every piece by `seconds` and forgets the ones that drop below `dropBelow`. Changes the
-- list in place and returns it.
function Evidence.fadeAll(pieces: { Piece }, seconds: number, halfLife: number, dropBelow: number): { Piece }
	for i = #pieces, 1, -1 do
		local piece = pieces[i]
		piece.strength = Evidence.fade(piece.strength, seconds, halfLife)
		if piece.strength < dropBelow then
			table.remove(pieces, i)
		end
	end
	return pieces
end

function Evidence.total(pieces: { Piece }): number
	local sum = 0
	for _, piece in pieces do
		sum += piece.strength
	end
	return sum
end

-- The band a file of this strength falls in, and its position in `bands` (1 is the weakest).
function Evidence.band(total: number, bands: { Band }): (string, number)
	for i = #bands, 1, -1 do
		if total >= bands[i].Min then
			return bands[i].Name, i
		end
	end
	return bands[1].Name, 1
end

-- Adds a piece to the file, then drops the weakest pieces past `maxPieces`. Returns false when the
-- new piece was itself the weakest and didn't make the cut.
function Evidence.insert(pieces: { Piece }, piece: Piece, maxPieces: number): boolean
	table.insert(pieces, piece)
	if #pieces <= maxPieces then
		return true
	end
	-- strongest first; equal strengths keep the newer piece
	table.sort(pieces, function(a, b)
		if a.strength ~= b.strength then
			return a.strength > b.strength
		end
		return a.createdAt > b.createdAt
	end)
	local kept = true
	while #pieces > maxPieces do
		if table.remove(pieces) == piece then
			kept = false
		end
	end
	return kept
end

-- Removes every piece `matches` picks; returns how much strength went with them.
function Evidence.remove(pieces: { Piece }, matches: (Piece) -> boolean): number
	local removed = 0
	for i = #pieces, 1, -1 do
		if matches(pieces[i]) then
			removed += pieces[i].strength
			table.remove(pieces, i)
		end
	end
	return removed
end

-- How a car is told apart in the file: its model and paint. Fake plates don't change it (they
-- only weaken what's recorded); repainting does.
function Evidence.carKey(vehicleType: string, paint: number): string
	return `{vehicleType}:{paint}`
end

-- What's left of `strength` after fake plates (on the car it describes) and a disguise (when it
-- describes the player's face).
function Evidence.cut(strength: number, fakePlates: boolean, disguised: boolean, plateFactor: number, disguiseFactor: number): number
	return strength * (if fakePlates then plateFactor else 1) * (if disguised then disguiseFactor else 1)
end

type DepositRules = { Deposit: number, DepositPerThousand: number, MaxDeposit: number }

-- The evidence a flagged bank deposit of `amount` leaves.
function Evidence.depositStrength(amount: number, rules: DepositRules): number
	return math.min(rules.Deposit + rules.DepositPerThousand * math.max(0, amount) / 1000, rules.MaxDeposit)
end

type InformantRules = { InformantChance: number, InformantBaseChance: number }

-- The chance a contact or collector from a syndicate this honest (0..1) talks to the police.
function Evidence.informantChance(honesty: number, rules: InformantRules): number
	return math.clamp(rules.InformantBaseChance + rules.InformantChance * (1 - honesty), 0, 1)
end

-- One job the player ran: when (os.time()), in which car (Evidence.carKey; nil on foot), from
-- where to where. Kept in the save for a while to spot habits.
export type Run = { at: number, car: string?, pickup: string, dropoff: string }

-- Forgets runs older than `window` seconds (in place).
function Evidence.pruneRuns(runs: { Run }, window: number, now: number)
	for i = #runs, 1, -1 do
		if now - runs[i].at > window then
			table.remove(runs, i)
		end
	end
end

-- How often `run` repeats earlier runs within `window` seconds: earlier runs in the same car, and
-- how many of their ends it shares (one for the same pickup, one for the same dropoff). Each is
-- capped at `maxRepeats` runs.
function Evidence.repeats(runs: { Run }, run: Run, window: number, now: number, maxRepeats: number): (number, number)
	local sameCar, samePlaces = 0, 0
	local placeRuns = 0
	for _, earlier in runs do
		if earlier ~= run and now - earlier.at <= window then
			if run.car and earlier.car == run.car and sameCar < maxRepeats then
				sameCar += 1
			end
			local shared = (if earlier.pickup == run.pickup then 1 else 0) + (if earlier.dropoff == run.dropoff then 1 else 0)
			if shared > 0 and placeRuns < maxRepeats then
				placeRuns += 1
				samePlaces += shared
			end
		end
	end
	return sameCar, samePlaces
end

-- What a piece of evidence is, in a sentence a bent cop (or a detective) would say. Never says
-- how strong it is.
function Evidence.describe(piece: Piece): string
	local kind = piece.kind
	local yourCar = if piece.car then "your car" else "you"
	if kind == "camera" then
		return `A camera at {piece.place or "a junction"} caught {yourCar}.`
	elseif kind == "witness:shooting" then
		return "Somebody saw you shooting and gave a description."
	elseif kind == "witness:crash" then
		return `A driver you hit described {yourCar}.`
	elseif kind == "witness:arson" then
		return "Somebody saw you set a car on fire."
	elseif kind == "witness:robbery" then
		return "Somebody saw you robbing a place in Joule Junction."
	elseif string.sub(kind, 1, 8) == "witness:" then
		return "A witness gave the police a description."
	elseif kind == "informant" then
		return `Somebody you dealt with at {piece.place or "a handover"} is talking.`
	elseif kind == "car" then
		return "They found a car you left behind and traced it."
	elseif kind == "cargo" then
		return "They found a crate you dropped."
	elseif kind == "escape" then
		return if piece.car then "Patrols have a description of the car you got away in." else "Patrols have a description of you from a chase."
	elseif kind == "deposit" then
		return "The bank reported one of your deposits."
	elseif kind == "sameCar" then
		return "They've noticed you keep using the same car."
	elseif kind == "samePlace" then
		return `They've noticed you keep turning up at {piece.place or "the same places"}.`
	elseif kind == "link" then
		return "Somebody told them who you work with."
	elseif kind == "sting" then
		return `You handed cargo to an officer at {piece.place or "a drop"}. It's on tape.`
	elseif kind == "bribery" then
		return "A cop you paid off was caught, and talked."
	end
	return "There's something on file about you."
end

-- Whether a camera at `eye` (looking along its LookVector) can see `point`: in range and inside
-- its field of view (degrees, the full width of the cone). Line of sight is checked separately.
function Evidence.inView(eye: CFrame, point: Vector3, range: number, fieldOfView: number): boolean
	local offset = point - eye.Position
	local distance = offset.Magnitude
	if distance > range then
		return false
	end
	if distance < 1 then
		return true
	end
	return eye.LookVector:Dot(offset / distance) >= math.cos(math.rad(fieldOfView / 2))
end

return Evidence
