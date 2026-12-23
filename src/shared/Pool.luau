--!strict
-- Pool on a small table with seven balls: three gold, three navy and the black. Pot your three, then
-- the black. The sums only, shared by the server (which decides) and the clients (which work the
-- same shot out for themselves to show it): the same shot from the same balls always goes the same way.
-- Positions are studs from the table's middle: x along it, z across it.
--
-- Balls: 1 is the cue ball, 2-4 gold, 5-7 navy, 8 the black. A potted one is `false`.

local Pool = {}

export type Balls = { { x: number, z: number } | false }
export type Shot = {
	-- where every ball was, SAMPLE times a second
	frames: { Balls },
	seconds: number,
	potted: { number },
	-- the first ball the cue ball touched
	first: number?,
	-- when balls knocked together, and how hard (for the sounds)
	knocks: { { at: number, hard: number } },
}
export type Group = "gold" | "navy"
export type Verdict = { foul: string?, again: boolean, won: boolean?, group: Group? }

Pool.HalfX = 4.4
Pool.HalfZ = 2.2
Pool.Radius = 0.16
Pool.Sample = 30
Pool.MaxSpeed = 24
Pool.Head = -2.4

local HX, HZ, R = Pool.HalfX, Pool.HalfZ, Pool.Radius
local STEP = 1 / 240
local SLOW, DRAG = 1.5, 0.42
local POCKET = 0.33
local LONGEST = 14
local POCKETS = {
	{ -HX, -HZ }, { HX, -HZ }, { -HX, HZ }, { HX, HZ }, { 0, -HZ - 0.04 }, { 0, HZ + 0.04 },
}
Pool.Pockets = POCKETS

function Pool.groupOf(ball: number): Group?
	return if ball >= 2 and ball <= 4 then "gold" elseif ball >= 5 and ball <= 7 then "navy" else nil
end

function Pool.rack(): Balls
	local gap = R * 2 + 0.012
	local down = gap * math.sqrt(3) / 2
	local x = 1.7
	return {
		{ x = Pool.Head, z = 0 },
		{ x = x, z = 0 },
		{ x = x + down, z = gap / 2 },
		{ x = x + down * 2, z = -gap },
		{ x = x + down, z = -gap / 2 },
		{ x = x + down * 2, z = gap },
		{ x = x + down * 3, z = gap / 2 },
		{ x = x + down * 2, z = 0 },
	}
end

local function copy(balls: Balls): Balls
	local out: Balls = {}
	for i = 1, 8 do
		local b = balls[i]
		out[i] = if b then { x = b.x, z = b.z } else false
	end
	return out
end
Pool.copy = copy

function Pool.left(balls: Balls, group: Group): number
	local n = 0
	for i = 2, 7 do
		if balls[i] and Pool.groupOf(i) == group then
			n += 1
		end
	end
	return n
end

-- Puts the cue ball back on its spot, or as near as there's room.
function Pool.respot(balls: Balls)
	for try = 0, 40 do
		local z = (if try % 2 == 0 then 1 else -1) * math.ceil(try / 2) * 0.1
		local free = true
		for i = 2, 8 do
			local b = balls[i]
			if b and math.sqrt((b.x - Pool.Head) ^ 2 + (b.z - z) ^ 2) < R * 2.1 then
				free = false
			end
		end
		if free then
			balls[1] = { x = Pool.Head, z = z }
			return
		end
	end
	balls[1] = { x = Pool.Head, z = 0 }
end

-- What happens when the cue ball's hit at `angle` (radians, from +x toward +z) with `power` 0 to 1.
function Pool.shoot(from: Balls, angle: number, power: number): Shot
	local px, pz, vx, vz, live = {}, {}, {}, {}, {}
	for i = 1, 8 do
		local b = from[i]
		live[i] = b ~= false
		px[i], pz[i] = if b then b.x else 0, if b then b.z else 0
		vx[i], vz[i] = 0, 0
	end
	local speed = Pool.MaxSpeed * math.clamp(power, 0.04, 1)
	vx[1], vz[1] = math.cos(angle) * speed, math.sin(angle) * speed
	local shot: Shot = { frames = {}, seconds = 0, potted = {}, first = nil, knocks = {} }
	local function snap()
		local frame: Balls = {}
		for i = 1, 8 do
			frame[i] = if live[i] then { x = px[i], z = pz[i] } else false
		end
		table.insert(shot.frames, frame)
	end
	snap()
	local steps, every = 0, math.floor(1 / STEP / Pool.Sample + 0.5)
	while steps < LONGEST / STEP do
		steps += 1
		local moving = false
		for i = 1, 8 do
			if live[i] then
				local s = math.sqrt(vx[i] * vx[i] + vz[i] * vz[i])
				if s > 0 then
					local after = math.max(0, s - (SLOW + s * DRAG) * STEP)
					vx[i], vz[i] = vx[i] * after / s, vz[i] * after / s
					px[i] += vx[i] * STEP
					pz[i] += vz[i] * STEP
					moving = moving or after > 0
				end
			end
		end
		for i = 1, 8 do
			if live[i] then
				for _, p in POCKETS do
					if (px[i] - p[1]) ^ 2 + (pz[i] - p[2]) ^ 2 < POCKET * POCKET then
						live[i] = false
						vx[i], vz[i] = 0, 0
						table.insert(shot.potted, i)
						break
					end
				end
			end
		end
		for i = 1, 7 do
			if live[i] then
				for j = i + 1, 8 do
					if live[j] then
						local dx, dz = px[j] - px[i], pz[j] - pz[i]
						local d2 = dx * dx + dz * dz
						if d2 < 4 * R * R and d2 > 0 then
							local d = math.sqrt(d2)
							local nx, nz = dx / d, dz / d
							local push = (2 * R - d) / 2
							px[i] -= nx * push
							pz[i] -= nz * push
							px[j] += nx * push
							pz[j] += nz * push
							local along = (vx[i] - vx[j]) * nx + (vz[i] - vz[j]) * nz
							if along > 0 then
								local give = along * 0.965
								vx[i] -= nx * give
								vz[i] -= nz * give
								vx[j] += nx * give
								vz[j] += nz * give
								if i == 1 and not shot.first then
									shot.first = j
								end
								if along > 0.5 then
									table.insert(shot.knocks, { at = steps * STEP, hard = along / Pool.MaxSpeed })
								end
							end
						end
					end
				end
			end
		end
		for i = 1, 8 do
			if live[i] then
				if math.abs(px[i]) > HX - R then
					px[i] = math.sign(px[i]) * (HX - R)
					vx[i] *= -0.78
				end
				if math.abs(pz[i]) > HZ - R then
					pz[i] = math.sign(pz[i]) * (HZ - R)
					vz[i] *= -0.78
				end
			end
		end
		if steps % every == 0 then
			snap()
		end
		if not moving then
			break
		end
	end
	snap()
	shot.seconds = steps * STEP
	return shot
end

-- How a shot counts for whoever took it, playing `group` (nil: not decided yet).
function Pool.judge(before: Balls, shot: Shot, group: Group?): Verdict
	local function down(ball: number): boolean
		return table.find(shot.potted, ball) ~= nil
	end
	local foul: string? = nil
	if down(1) then
		foul = "The cue ball went in"
	elseif not shot.first then
		foul = "Didn't touch a ball"
	elseif group and Pool.left(before, group) > 0 and Pool.groupOf(shot.first) ~= group then
		foul = "Hit the wrong ball first"
	elseif group and Pool.left(before, group) == 0 and shot.first ~= 8 then
		foul = "Hit the wrong ball first"
	end
	if down(8) then
		return { foul = foul, again = false, won = foul == nil and group ~= nil and Pool.left(before, group) == 0, group = group }
	end
	local mine = group
	local again = false
	for _, ball in shot.potted do
		local color = Pool.groupOf(ball)
		if color and not mine and not foul then
			mine = color
		end
		again = again or (color ~= nil and color == mine)
	end
	return { foul = foul, again = again and foul == nil, won = nil, group = mine }
end

-- Along a cue ball sent at `angle`: how far it gets, and the ball it meets (and which way that goes).
function Pool.aim(balls: Balls, angle: number): (number, number?, number?)
	local cue = balls[1]
	if not cue then
		return 0, nil, nil
	end
	local dx, dz = math.cos(angle), math.sin(angle)
	local best, hit: number?, away: number? = math.huge, nil, nil
	if dx ~= 0 then
		best = math.min(best, ((if dx > 0 then HX - R else R - HX) - cue.x) / dx)
	end
	if dz ~= 0 then
		best = math.min(best, ((if dz > 0 then HZ - R else R - HZ) - cue.z) / dz)
	end
	for i = 2, 8 do
		local b = balls[i]
		if b then
			local tx, tz = b.x - cue.x, b.z - cue.z
			local along = tx * dx + tz * dz
			local off = tx * tx + tz * tz - along * along
			local reach = 4 * R * R - off
			if along > 0 and reach > 0 then
				local at = along - math.sqrt(reach)
				if at < best then
					best, hit = at, i
					away = math.atan2(b.z - (cue.z + dz * at), b.x - (cue.x + dx * at))
				end
			end
		end
	end
	return math.max(best, 0), hit, away
end

return Pool
