--!nocheck
-- v0.8 Syndicate City's other skyscrapers: towers of eight different shapes put together from
-- plain parts, so the skyline isn't the same few building meshes over and over. Everything but the
-- trim is solid. Each is a Model named Building, like the mesh ones, and lights a few of its
-- windows at night the same way (tag NightWindow; server: WorldService).
--
-- Towers.build(part, parent, rng, style, base, facing, width, height, wall): `base` is the middle
-- of its footprint on the ground, `facing` the street its door is on, `width` both ways across.
-- `part` is MapBuilder's part helper; `rng` the caller's random numbers.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)

local Towers = {}

Towers.STYLES = { "setback", "round", "twist", "twin", "slant", "ziggurat", "terrace", "fins" }

local rgb = Color3.fromRGB
local FLOOR = 12
local LOBBY = 13

local GLASS = { rgb(54, 66, 84), rgb(58, 96, 112), rgb(84, 128, 146), rgb(96, 84, 78), rgb(48, 74, 104) }
local ACCENTS = { rgb(214, 170, 84), rgb(236, 232, 222), rgb(80, 150, 148), rgb(186, 88, 70), rgb(60, 66, 80) }
-- lit rooms: soft, so a wall of them doesn't glare
local LIT = { rgb(172, 126, 82), rgb(176, 142, 96), rgb(168, 150, 116), rgb(148, 146, 136), rgb(114, 128, 152) }

function Towers.build(part, parent: Instance, rng: Random, style: string, base: Vector3, facing: Vector3, width: number, height: number, wall: Color3): Model
	local model = Instance.new("Model")
	model.Name = "Building"
	model:SetAttribute("Style", style)
	local home = CFrame.lookAt(base, base + facing)
	local glass = GLASS[rng:NextInteger(1, #GLASS)]
	local accent = ACCENTS[rng:NextInteger(1, #ACCENTS)]
	local dark = wall:Lerp(Color3.new(), 0.28)

	-- A box whose underside is centered on `at`, in the tower's own frame or `frame`.
	local function box(name: string, at: Vector3, size: Vector3, color: Color3, props, frame: CFrame?)
		local p = { Name = name, Size = size, CFrame = (frame or home) * CFrame.new(at + Vector3.new(0, size.Y / 2, 0)), Color = color }
		for key, value in props or {} do
			p[key] = value
		end
		return part(model, p)
	end
	local function drum(name: string, at: Vector3, tall: number, across: number, color: Color3, props)
		local p = {
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(tall, across, across),
			CFrame = home * CFrame.new(at + Vector3.new(0, tall / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
		}
		for key, value in props or {} do
			p[key] = value
		end
		return part(model, p)
	end
	local PANE = { Reflectance = 0.08 }
	-- trim stands proud of a solid wall, so it needn't collide
	local TRIM = { CanCollide = false, CastShadow = false }

	local MULLION = dark:Lerp(glass, 0.35)
	-- by day a lit room's pane is the same glass as the rest
	local ROOM = { CanCollide = false, CastShadow = false, Reflectance = 0.08 }

	-- Makes a window one of those that come on at night.
	local function lit(pane: BasePart)
		pane:SetAttribute("DayColor", pane.Color)
		pane:SetAttribute("NightColor", LIT[rng:NextInteger(1, #LIT)])
		pane:SetAttribute("NightTransparency", 0)
		pane:SetAttribute("OnAt", 17.9 + rng:NextNumber() * 1.8)
		pane:SetAttribute("OffAt", if rng:NextNumber() < 0.3 then 0.5 + rng:NextNumber() * 3 else 5.3 + rng:NextNumber() * 1.2)
		CollectionService:AddTag(pane, "NightWindow")
	end
	-- Scattered lit windows on a box of a tower: each runs right through, so it shows on two sides.
	local function rooms(at: Vector3, w: number, d: number, h: number, count: number, frame: CFrame?)
		local floors = math.max(1, math.floor(h / FLOOR))
		for i = 1, count do
			local y = at.Y + (rng:NextInteger(0, floors - 1) + 0.3) * h / floors
			local across = i % 2 == 0
			local span = (if across then w else d) - 8
			local slot = (rng:NextInteger(0, 5) + 0.5) / 6 - 0.5
			local size = if across then Vector3.new(span / 7, 5, d + 0.9) else Vector3.new(w + 0.9, 5, span / 7)
			local off = if across then Vector3.new(slot * span, 0, 0) else Vector3.new(0, 0, slot * span)
			lit(box("LitRoom", Vector3.new(at.X, y, at.Z) + off, size, glass, ROOM, frame))
		end
	end

	-- Glass with a slab showing at every other floor and a pier up each corner.
	local function curtain(at: Vector3, w: number, d: number, h: number, frame: CFrame?)
		box("Body", at, Vector3.new(w, h, d), glass, PANE, frame)
		-- thin uprights, so the glass has some scale to it close up
		for _, way in { { w, d, Vector3.xAxis }, { d, w, Vector3.zAxis } } do
			local count = math.max(1, math.round(way[1] / 17) - 1)
			for i = 1, count do
				local off = way[3] * (i / (count + 1) - 0.5) * way[1]
				box("Mullion", at + off, if way[3].X > 0 then Vector3.new(0.7, h, d + 1.1) else Vector3.new(w + 1.1, h, 0.7), MULLION, TRIM, frame)
			end
		end
		local bands = math.max(1, math.round(h / (FLOOR * 2)))
		for i = 1, bands do
			box("Slab", at + Vector3.new(0, i * h / bands - 2.4, 0), Vector3.new(w + 1.2, 2.4, d + 1.2), wall, TRIM, frame)
		end
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				box("Pier", at + Vector3.new(sx * (w / 2 - 1.4), 0, sz * (d / 2 - 1.4)), Vector3.new(4, h, 4), wall, nil, frame)
			end
		end
		rooms(at, w, d, h, math.round(h / 9), frame)
	end
	-- Solid wall with tall strips of window, crossed by a ledge here and there.
	local function strips(at: Vector3, w: number, d: number, h: number)
		box("Body", at, Vector3.new(w, h, d), wall)
		local n = if w > 60 then 5 else 3
		for i = 1, n do
			local t = (i - 0.5) / n - 0.5
			box("Strip", at + Vector3.new(t * (w - 5), 2, 0), Vector3.new(w / n * 0.52, h - 6, d + 0.5), glass, TRIM)
			box("Strip", at + Vector3.new(0, 2, t * (d - 5)), Vector3.new(w + 0.5, h - 6, d / n * 0.52), glass, TRIM)
		end
		local ledges = math.max(1, math.floor(h / 34))
		for i = 1, ledges do
			box("Ledge", at + Vector3.new(0, i * h / (ledges + 1), 0), Vector3.new(w + 0.9, 2, d + 0.9), dark, TRIM)
		end
		rooms(at, w, d, h, math.round(h / 8))
	end
	local function cornice(y: number, w: number, d: number, x: number?, z: number?)
		box("Cornice", Vector3.new(x or 0, y, z or 0), Vector3.new(w + 2, 1.8, d + 2), dark)
	end

	-- the ground floor every one of them has: a solid base with shop glass, and a canopy over the
	-- door (toward -Z)
	local function lobby(w: number, d: number)
		box("Body", Vector3.zero, Vector3.new(w, LOBBY, d), wall)
		box("Plinth", Vector3.zero, Vector3.new(w + 1, 1.4, d + 1), dark)
		box("ShopGlass", Vector3.new(0, 1.6, 0), Vector3.new(w * 0.84, 7.6, d + 0.5), glass, TRIM)
		box("ShopGlass", Vector3.new(0, 1.6, 0), Vector3.new(w + 0.5, 7.6, d * 0.84), glass, TRIM)
		for i = -2, 2 do
			box("Mullion", Vector3.new(i * w * 0.14, 1.6, 0), Vector3.new(0.8, 7.6, d + 1.1), MULLION, TRIM)
			box("Mullion", Vector3.new(0, 1.6, i * d * 0.14), Vector3.new(w + 1.1, 7.6, 0.8), MULLION, TRIM)
		end
		box("Cornice", Vector3.new(0, LOBBY - 1.6, 0), Vector3.new(w + 1.6, 1.6, d + 1.6), accent, TRIM)
		for _, dx in { -0.28, 0.28 } do
			lit(box("ShopLit", Vector3.new(dx * w, 2, 0), Vector3.new(w * 0.2, 6.6, d + 0.9), glass, ROOM))
		end
		box("DoorFrame", Vector3.new(0, 0, -d / 2), Vector3.new(11, 9.4, 1.6), accent, TRIM)
		box("Door", Vector3.new(0, 0, -d / 2 - 0.15), Vector3.new(8.6, 8.2, 1.8), glass:Lerp(Color3.new(), 0.3), TRIM)
		box("Canopy", Vector3.new(0, 9.6, -d / 2 - 2.4), Vector3.new(17, 0.8, 6), accent, { CanCollide = false })
	end
	-- plant on a flat roof, so it isn't bare from above
	local function plant(y: number, w: number, x: number?, z: number?)
		box("RoofUnit", Vector3.new((x or 0) - w * 0.16, y, (z or 0) + w * 0.12), Vector3.new(w * 0.3, 5, w * 0.24), Palette.Curb)
		box("RoofUnit", Vector3.new((x or 0) + w * 0.2, y, (z or 0) - w * 0.14), Vector3.new(w * 0.2, 3.4, w * 0.2), Palette.Roof)
	end
	local function spire(y: number, tall: number)
		box("Spire", Vector3.new(0, y, 0), Vector3.new(2.4, tall * 0.6, 2.4), accent, { CanCollide = false })
		box("Spire", Vector3.new(0, y + tall * 0.6, 0), Vector3.new(1, tall * 0.4, 1), accent, { CanCollide = false })
		drum("MastLight", Vector3.new(0, y + tall, 0), 1.6, 1.6, rgb(206, 60, 56), { Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	end

	local w = width
	local up = height - LOBBY
	if style == "setback" then
		-- an old-money tower stepping in as it climbs
		lobby(w, w)
		local y = LOBBY
		for _, step in { { 1, 0.42 }, { 0.78, 0.34 }, { 0.54, 0.24 } } do
			local s, h = w * step[1], up * step[2]
			strips(Vector3.new(0, y, 0), s, s, h)
			y += h
			cornice(y, s, s)
			y += 1.8
		end
		box("Crown", Vector3.new(0, y, 0), Vector3.new(w * 0.3, 7, w * 0.3), accent)
		spire(y + 7, height * 0.16)
	elseif style == "round" then
		-- a glass drum ringed with floors, under a dome
		lobby(w, w)
		local across = w * 0.94
		drum("Body", Vector3.new(0, LOBBY, 0), up, across, glass, PANE)
		local rings = math.max(3, math.round(up / 15))
		for i = 1, rings do
			drum("Slab", Vector3.new(0, LOBBY + i * up / rings - 3, 0), 3, across + 1.6, wall, TRIM)
		end
		for i = 0, 5 do
			local turn = home * CFrame.new(0, LOBBY, 0) * CFrame.Angles(0, i * math.pi / 6, 0)
			box("Rib", Vector3.zero, Vector3.new(1.6, up, across + 1.2), wall, TRIM, turn)
		end
		drum("Cornice", Vector3.new(0, height, 0), 2, across * 0.86, dark)
		part(model, { Name = "Dome", Shape = Enum.PartType.Ball, Size = Vector3.one * across * 0.74, CFrame = home * CFrame.new(0, height + 1, 0), Color = accent })
		spire(height + across * 0.36, 12)
	elseif style == "twist" then
		-- square floors, each turned a little further than the one below
		lobby(w, w)
		local floors = math.max(5, math.round(up / 13))
		local h = up / floors
		local s = w * 0.76
		local turn = (if rng:NextNumber() < 0.5 then -1 else 1) * math.rad(math.min(90 / floors, 7))
		for i = 0, floors - 1 do
			local frame = home * CFrame.new(0, LOBBY + i * h, 0) * CFrame.Angles(0, i * turn, 0)
			box("Body", Vector3.zero, Vector3.new(s, h, s), glass, PANE, frame)
			box("Slab", Vector3.new(0, h - 3, 0), Vector3.new(s + 2.4, 3, s + 2.4), wall, nil, frame)
			if rng:NextNumber() < 0.7 then
				rooms(Vector3.zero, s, s, h - 2, 2, frame)
			end
		end
		plant(height, s)
	elseif style == "twin" then
		-- two slim towers, one taller, with a bridge between
		lobby(w, w)
		local slim, deep = w * 0.37, w * 0.8
		local short = up * 0.8
		curtain(Vector3.new(-w * 0.28, LOBBY, 0), slim, deep, up)
		curtain(Vector3.new(w * 0.28, LOBBY, 0), slim, deep, short)
		cornice(height, slim, deep, -w * 0.28)
		cornice(LOBBY + short, slim, deep, w * 0.28)
		box("Bridge", Vector3.new(0, LOBBY + short * 0.62, 0), Vector3.new(w * 0.3, 9, deep * 0.34), glass, PANE)
		for _, dy in { -1.4, 9 } do
			box("BridgeTrim", Vector3.new(0, LOBBY + short * 0.62 + dy, 0), Vector3.new(w * 0.22, 1.6, deep * 0.4), accent)
		end
		box("Crown", Vector3.new(-w * 0.28, height + 1.8, 0), Vector3.new(slim * 0.5, 8, deep * 0.5), accent)
	elseif style == "slant" then
		-- sliced off at an angle
		lobby(w, w)
		local s, cap = w * 0.9, w * 0.55
		curtain(Vector3.new(0, LOBBY, 0), s, s, up - cap)
		local turn = home * CFrame.new(0, height - cap / 2, 0) * CFrame.Angles(0, rng:NextInteger(0, 3) * math.pi / 2, 0)
		local function slice(name: string, size: Vector3, lift: number, color: Color3)
			local wedge = Instance.new("WedgePart")
			wedge.Name = name
			wedge.Anchored = true
			wedge.Material = Enum.Material.SmoothPlastic
			wedge.TopSurface, wedge.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			wedge.Size = size
			wedge.CFrame = turn * CFrame.new(0, lift, 0)
			wedge.Color = color
			wedge.Parent = model
		end
		slice("Roof", Vector3.new(s, cap, s), 0, wall)
		for _, t in { -0.3, 0, 0.3 } do
			slice("RoofGlass", Vector3.new(s * 0.2, cap, s), 0.5, glass)
			model:GetChildren()[#model:GetChildren()].CFrame *= CFrame.new(t * s, 0, 0)
		end
	elseif style == "ziggurat" then
		-- brick-solid, with a stepped copper roof
		lobby(w, w)
		strips(Vector3.new(0, LOBBY, 0), w * 0.92, w * 0.92, up)
		cornice(height, w * 0.92, w * 0.92)
		local copper = if rng:NextNumber() < 0.5 then rgb(92, 158, 138) else rgb(188, 110, 74)
		local y = height + 1.8
		for i = 0, 4 do
			local s = w * (0.82 - i * 0.16)
			box("Roof", Vector3.new(0, y, 0), Vector3.new(s, w * 0.09, s), if i % 2 == 0 then copper else copper:Lerp(Color3.new(), 0.14))
			y += w * 0.09
		end
		spire(y, 14)
	elseif style == "terrace" then
		-- blocks stacked back from the street, with gardens on the roofs they leave
		lobby(w, w)
		local y = LOBBY
		for i, step in { { 1, 0.36, 0 }, { 0.72, 0.36, 0.14 }, { 0.46, 0.28, 0.27 } } do
			local s, h = w * step[1], up * step[2]
			local off = w * step[3]
			curtain(Vector3.new(off, y, off), s, s, h)
			y += h
			box("Lawn", Vector3.new(off, y, off), Vector3.new(s - 2, 0.6, s - 2), Palette.Grass, { CastShadow = false })
			for _, e in { { 0, -1 }, { -1, 0 }, { 0, 1 }, { 1, 0 } } do
				box("Parapet", Vector3.new(off + e[1] * (s / 2 - 0.5), y, off + e[2] * (s / 2 - 0.5)), Vector3.new(if e[1] == 0 then s else 1, 2.6, if e[2] == 0 then s else 1), wall)
			end
			-- shrubs along the two open sides
			local edge = -s / 2 + w * (if i == 3 then 0.1 else 0.08)
			for k = 0, 2 do
				local along = -s * 0.3 + k * s * 0.28
				local size = rng:NextNumber(0.07, 0.11) * w
				for _, at in { Vector3.new(off + along, y + size * 0.4, off + edge), Vector3.new(off + edge, y + size * 0.4, off + along + s * 0.12) } do
					part(model, { Name = "Shrub", Shape = Enum.PartType.Ball, Size = Vector3.one * size, CFrame = home * CFrame.new(at), Color = Palette.Leaves[rng:NextInteger(1, #Palette.Leaves)], CanCollide = false })
				end
			end
		end
	else
		-- "fins": glass with blades all the way up, and an open frame on top
		lobby(w, w)
		local s = w * 0.86
		box("Body", Vector3.new(0, LOBBY, 0), Vector3.new(s, up, s), glass, PANE)
		for i = 0, 5 do
			local t = (i / 5 - 0.5) * (s - 2)
			box("Fin", Vector3.new(t, LOBBY, 0), Vector3.new(1.5, up, s + 3.4), wall, { CanCollide = false })
			box("Fin", Vector3.new(0, LOBBY, t), Vector3.new(s + 3.4, up, 1.5), wall, { CanCollide = false })
		end
		rooms(Vector3.new(0, LOBBY, 0), s, s, up, math.round(up / 7))
		cornice(height, s, s)
		local crown = w * 0.2
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				box("CrownPost", Vector3.new(sx * (s / 2 - 1.5), height + 1.8, sz * (s / 2 - 1.5)), Vector3.new(3, crown, 3), accent)
			end
			box("CrownBeam", Vector3.new(0, height + 1.8 + crown, sx * (s / 2 - 1.5)), Vector3.new(s, 2.6, 3), accent)
			box("CrownBeam", Vector3.new(sx * (s / 2 - 1.5), height + 1.8 + crown, 0), Vector3.new(3, 2.6, s - 6), accent)
		end
		plant(height + 1.8, s)
	end
	model.Parent = parent
	return model
end

-- Deals out the styles in a shuffled order, so neighbors never match. `rng`: the caller can share it.
function Towers.dealer(part, seed: number | Random)
	local rng = if typeof(seed) == "Random" then seed else Random.new(seed)
	local deck = {}
	return {
		rng = rng,
		build = function(parent: Instance, base: Vector3, width: number, height: number, wall: Color3, facing: Vector3): Model
			if #deck == 0 then
				deck = table.clone(Towers.STYLES)
				rng:Shuffle(deck)
			end
			return Towers.build(part, parent, rng, table.remove(deck), base, facing, width, height, wall)
		end,
	}
end

return Towers
