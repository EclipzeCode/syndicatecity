--!strict
-- The vault under the Golden Volt (server: CasinoService; the room: Vehicles/VaultRooms). Two to four go
-- in together, once whoever's leading has done the groundwork: small jobs of their own, in any order
-- (they're missions, in Shared/Missions). Going in quietly takes the uniforms and the keycard, and going in
-- loud takes the drill; either way it has to be looked over first. Pure, so ServerTests can check it.

local Casino = {}

export type State = { prep: { [string]: boolean }, doneAt: number }
export type Way = "quiet" | "loud"

Casino.Rank = "captain"
Casino.MinCrew, Casino.MaxCrew = 2, 4
-- the lift, behind the cashiers
Casino.Door = CFrame.lookAlong(Vector3.new(-3465, 1.5, 1632.6), Vector3.new(0, 0, -1))
Casino.JoinReach, Casino.JoinSeconds = 45, 15
-- before the same player can lead another
Casino.RestSeconds = 40 * 60

Casino.Prep = {
	{ id = "case", mission = "casinoCase", name = "Look it over", needs = "Either way" },
	{ id = "uniforms", mission = "casinoUniforms", name = "Uniforms", needs = "For going in quietly" },
	{ id = "keycard", mission = "casinoKeycard", name = "Keycard", needs = "For going in quietly" },
	{ id = "drill", mission = "casinoDrill", name = "The drill", needs = "For going in loud" },
}
Casino.Ways = {
	quiet = { name = "Quiet", needs = { "case", "uniforms", "keycard" } },
	loud = { name = "Loud", needs = { "case", "drill" } },
}

-- the bags in the vault, what's in each, how many one person can carry and how that slows them
Casino.Bags = 10
Casino.BagWorth = 13000
Casino.Carry = 3
Casino.CarrySpeed = { 15, 13, 11 }
-- nobody ever knew: a bit more for it
Casino.QuietShare = 0.15
-- how long there is once the vault's open, or once the alarm's gone
Casino.OpenSeconds = 110
Casino.AlarmSeconds = 170
Casino.DrillSeconds = 45
-- the drill sticks this far through
Casino.Jams = { 0.35, 0.72 }
-- the two locks have to go within this long of each other
Casino.LockSeconds = 6
Casino.Wave = { Every = 16, Count = 2, Most = 5, Health = 90 }
Casino.Heat = { quiet = 40, loud = 85 }
-- then the money has to get here before they stop looking
Casino.AwaySeconds = 12 * 60

-- noticed by a guard: how far and how wide they see, and how long it takes them to be sure
Casino.Sight = { Range = 34, Width = 100, Seconds = 1.3 }

function Casino.new(): State
	return { prep = {}, doneAt = 0 }
end

-- What's still to do before going in this way: nil if nothing is.
function Casino.missing(state: State, way: Way): string?
	for _, id in Casino.Ways[way].needs do
		if not state.prep[id] then
			for _, prep in Casino.Prep do
				if prep.id == id then
					return prep.name
				end
			end
		end
	end
	return nil
end

function Casino.rest(state: State, now: number): number
	return math.max(0, state.doneAt + Casino.RestSeconds - now)
end

-- What each of `crew` gets for `bags`.
function Casino.share(bags: number, crew: number, alarm: boolean): number
	local all = bags * Casino.BagWorth * (if alarm then 1 else 1 + Casino.QuietShare)
	return math.floor(all / math.max(1, crew) / 10) * 10
end

-- Whether somebody at `position` is in front of `eye`, near enough to be seen.
function Casino.sees(eye: CFrame, position: Vector3): boolean
	local offset = (position - eye.Position) * Vector3.new(1, 0, 1)
	if offset.Magnitude > Casino.Sight.Range then
		return false
	end
	return offset.Magnitude < 3 or offset.Unit:Dot((eye.LookVector * Vector3.new(1, 0, 1)).Unit) > math.cos(math.rad(Casino.Sight.Width / 2))
end

return Casino
