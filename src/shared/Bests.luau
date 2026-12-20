--!strict
-- Personal bests (BestsService), pure so both sides and ServerTests can use it: how a route is
-- named, which ordered data store its friends' times live in, and how a time reads. Times are kept
-- in tenths of a second, whole numbers, the way ordered data stores want them.

local Bests = {}

-- A route: its kind of job (JobKinds' Id: backpack, car, van, boat or plane) and its two ends.
function Bests.routeKey(kind: string, pickup: string, dropoff: string): string
	return `{kind}|{pickup}|{dropoff}`
end

-- The route's kind and ends again (nil for a key that isn't one).
function Bests.parse(key: string): (string?, string?, string?)
	local kind, pickup, dropoff = string.match(key, "^([^|]+)|([^|]+)|([^|]+)$")
	return kind, pickup, dropoff
end

-- The ordered data store a route's times are in, by a short hash of its key (store names are kept
-- short and plain, whatever the places are called).
function Bests.storeName(key: string, prefix: string): string
	local hash = 5381
	for i = 1, #key do
		hash = (hash * 33 + string.byte(key, i)) % 4294967296
	end
	return `{prefix}{string.format("%08x", hash)}`
end

function Bests.tenths(seconds: number): number
	return math.max(1, math.round(seconds * 10))
end

-- "1:42.3", or "48.0" under a minute.
function Bests.format(tenths: number): string
	local seconds = tenths / 10
	local minutes = math.floor(seconds / 60)
	local rest = seconds - minutes * 60
	if minutes == 0 then
		return string.format("%.1f", rest)
	end
	return string.format("%d:%04.1f", minutes, rest)
end

-- Whether `new` beats `old` (nil or 0: nothing yet). Times are better lower, the rest higher.
function Bests.beats(new: number, old: number?, lowerIsBetter: boolean): boolean
	if not old or old <= 0 then
		return new > 0
	end
	return if lowerIsBetter then new < old else new > old
end

-- The routes the player drove last, newest first, with `key` added (at most `size` of them).
function Bests.remember(recent: { string }, key: string, size: number): { string }
	local list = { key }
	for _, other in recent do
		if other ~= key and #list < size then
			table.insert(list, other)
		end
	end
	return list
end

return Bests
