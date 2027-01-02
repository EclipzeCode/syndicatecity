--!nocheck
-- What keeps the map cheap to draw and simulate (v0.9). MapBuilder runs this last, over everything it
-- built: how far the world streams in, how detailed things are with distance, what casts a shadow and
-- what physics has to watch. None of it should be visible from where a player stands.

local ServerStorage = game:GetService("ServerStorage")

local Optimize = {}

-- Parts stream in out to TARGET and are kept until memory runs short or they're far off; MIN is
-- always there. Each doubling of TARGET is four times as much to hold and to draw.
Optimize.StreamingTarget = 1200
Optimize.StreamingMin = 256
-- buildings this tall stay loaded wherever the player is, so the city's skyline never goes...
local SKYLINE = 140
-- ...except for these parts of them, too small to make out from far off, which stream like
-- everything else
local STREET_LEVEL = {}
for _, name in {
	"Sash", "RoofUnits", "Plinth", "Frame", "Blinds", "Door", "Lamp", "LobbyCore", "WindowsShop", "Accent",
	"Trunk", "Leaves", "Lawn",
} do
	STREET_LEVEL[name] = true
end

-- Thin, flat pieces that break up or vanish in the simpler shapes Roblox swaps in with distance
-- (asset names start with these): always drawn as modeled. Everything else is simplified far off.
local FLAT = { "Road", "Sand", "Shore", "Beach", "Water", "Wave", "Starfish", "GrassTuft" }

-- Plants and rocks: thousands of them, and rounded or jagged enough that nobody sees them
-- simplified, so they're simplified soonest.
local PLANTS = { "Bush", "Tree", "Hedge", "Fern", "Flowers", "Rock", "Fir", "Palm", "Crop", "AppleTree", "Cactus", "Desert" }

-- Parts whose shadow nobody would miss: trim lying on something that casts the same one, and
-- what's next to the ground.
local NO_SHADOW = {}
for _, name in {
	"Blades", "BladesTip", "Flowers", "Hearts", "Petals", "Moss", "Nuts", "LogEnds", "Gold", "Frame",
	"Plinth", "RoofUnits", "Sash", "Mullions", "AwningStripe", "Stripe", "Strap", "Chrome", "Ring", "Soil",
	"Cushion", "Sign", "Blinds",
} do
	NO_SHADOW[name] = true
end
-- ...and the same in just these models: a building's trim lies on the walls that cast its shadow, and a
-- parked car's body covers everything else on it.
local function covered(d: BasePart): boolean
	local model = d.Parent and d.Parent.Name or ""
	return (model == "Building" and d.Name == "Trim") or (model == "DisplayCar" and d.Name ~= "Body")
end
-- anything smaller than this each way
local SMALL = 6.5

local function named(p: BasePart, prefixes: { string }): boolean
	local model = p.Parent and p.Parent.Name or ""
	for _, prefix in prefixes do
		if string.sub(model, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function detailPart(d: MeshPart)
	local want = if named(d, FLAT)
		then Enum.RenderFidelity.Precise
		elseif named(d, PLANTS) then Enum.RenderFidelity.Performance
		else Enum.RenderFidelity.Automatic
	if d.RenderFidelity ~= want then
		d.RenderFidelity = want
	end
end

local function setDetail(root: Instance)
	for i, d in root:GetDescendants() do
		if d:IsA("MeshPart") then
			detailPart(d)
		end
		if i % 8000 == 0 then
			task.wait()
		end
	end
end

-- Whether a part's shadow goes unseen.
local function shadowless(d: BasePart): boolean
	-- (leaves are two shells, one inside the other's shadow; and what stands on a floor
	-- inside a building is in the building's)
	local doubled = d.Name == "LeavesShade" and d.Parent:FindFirstChild("Leaves") ~= nil
	return NO_SHADOW[d.Name] or doubled or covered(d) or d.Transparency >= 1 or math.max(d.Size.X, d.Size.Y, d.Size.Z) < SMALL
end

-- The same for one part put on the map later (Tools.Refresh). `shadowSet`: its shadow's been seen to.
function Optimize.trim(d: BasePart, shadowSet: boolean?)
	if d:IsA("MeshPart") then
		detailPart(d)
	end
	if d.CastShadow and not shadowSet and shadowless(d) then
		d.CastShadow = false
	end
end

function Optimize.isStreetLevel(name: string): boolean
	return STREET_LEVEL[name] == true
end

-- Areas whose scenery is grouped, square by square, into models Roblox makes light stand-ins of (SLIM):
-- up close it draws each group in one go, and past where the parts have streamed out the stand-in is
-- still there, so the distance isn't empty. The stand-ins are made by Roblox when the place is
-- published, and need Team Create on; without them everything looks as it did.
-- Each stand-in is drawn on its own, several draws apiece however little is in it: hundreds of small
-- squares cost far more than they saved (2,000 draws looking over the city from Joule Heights). So the
-- squares are big, and hold only what can be made out from past where parts stream out.
local SCENERY = {
	"Beach", "Downtown", "Industrial", "SouthStrip", "Outskirts", "Pinehaven", "CityBlocks", "TimberCove", "DocksDetail",
	"Mountains", "Riverbanks", "HarborShore", "Forecourts", "Greenery", "JouleHeights", "Farmstead", "Drylands", "Moorland",
	"PinehavenDetail", "JouleJunction",
}
local SQUARE = 1260
-- how tall something has to be to be seen from that far, or how wide if it's flat (a lot, from a plane)
local SEEN_TALL = 14
local SEEN_WIDE = 60
-- A sign's writing stops being drawn this many times its own height away, when it's a few pixels tall.
local SIGN_REACH = 90
local SIGN_NEAR, SIGN_FAR = 250, 2000
local CollectionService = game:GetService("CollectionService")

-- A colliding part drawn with an empty mesh (Tools.Meshes.unseen). Roblox makes a stand-in of one as a
-- gray block hundreds of studs high, so none may be in a square.
local function isUnseen(d: Instance): boolean
	local mesh = d:IsA("BasePart") and d:FindFirstChildOfClass("SpecialMesh")
	return mesh and mesh.MeshId == "" and mesh.Scale.Magnitude < 0.01 or false
end

-- Takes those out of what's in `root`, into a folder of the area's own; they stay where they are, and
-- as solid. Returns how many.
function Optimize.freeUnseen(root: Instance, area: Instance): number
	local count = 0
	for _, d in root:GetDescendants() do
		if isUnseen(d) then
			local folder = area:FindFirstChild("Unseen")
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "Unseen"
				folder.Parent = area
			end
			d.Parent = folder
			count += 1
		end
	end
	return count
end

-- Whether anything in it changes while the game runs (or has to be found where it is): a stand-in is a
-- picture of how it was made.
local function changes(d: Instance): boolean
	if #CollectionService:GetTags(d) > 0 or d:GetAttribute("Cuttable") or d:GetAttribute("Open") or d:GetAttribute("Axle") or isUnseen(d) then
		return true
	elseif d:IsA("BasePart") then
		return not d.Anchored or d.Transparency >= 1
	end
	return d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("Light") or d:IsA("ValueBase") or d:IsA("Constraint")
end

local function still(root: Instance): boolean
	if changes(root) then
		return false
	end
	for _, d in root:GetDescendants() do
		if changes(d) then
			return false
		end
	end
	return true
end

-- Whether something can be made out from past the streaming distance.
local function seenFar(child: PVInstance): boolean
	local size = if child:IsA("Model") then select(2, child:GetBoundingBox()) else (child :: BasePart).ExtentsSize
	return size.Y >= SEEN_TALL or math.max(size.X, size.Z) >= SEEN_WIDE
end

-- Every sign's writing is a draw of its own, at any distance unless it's told otherwise.
local function signs(map: Instance): number
	local count = 0
	for _, d in map:GetDescendants() do
		local board = d:IsA("SurfaceGui") and (d.Adornee or d.Parent)
		if board and board:IsA("BasePart") and d.MaxDistance == 0 then
			local sides = { board.Size.X, board.Size.Y, board.Size.Z }
			table.sort(sides)
			-- (the thinnest side is its thickness)
			d.MaxDistance = math.clamp(sides[2] * SIGN_REACH, SIGN_NEAR, SIGN_FAR)
			count += 1
		end
	end
	return count
end

-- Undoes `group`, so it can be run again.
function Optimize.ungroup(map: Instance)
	for _, area in map:GetChildren() do
		for _, square in area:GetChildren() do
			if square:IsA("Model") and square:GetAttribute("Square") then
				for i, child in square:GetChildren() do
					child.Parent = area
					if i % 1000 == 0 then
						task.wait()
					end
				end
				square:Destroy()
			end
		end
	end
end

function Optimize.group(map: Instance): string
	Optimize.ungroup(map)
	local squares, held = 0, 0
	for _, name in SCENERY do
		local area = map:FindFirstChild(name)
		if not area then
			continue
		end
		local byPlace: { [string]: { Instance } } = {}
		for i, child in area:GetChildren() do
			if child:IsA("Model") and child.ModelStreamingMode ~= Enum.ModelStreamingMode.Persistent then
				Optimize.freeUnseen(child, area)
			end
			local fits = (child:IsA("Model") or child:IsA("BasePart")) and still(child)
			if fits and child:IsA("Model") then
				fits = child:FindFirstChildWhichIsA("BasePart", true) ~= nil and child.ModelStreamingMode ~= Enum.ModelStreamingMode.Persistent
			end
			fits = fits and seenFar(child :: PVInstance)
			if fits then
				local at = (child :: PVInstance):GetPivot().Position
				if child:IsA("Model") then
					at = child:GetBoundingBox().Position
				end
				local key = `{math.floor(at.X / SQUARE)},{math.floor(at.Z / SQUARE)}`
				byPlace[key] = byPlace[key] or {}
				table.insert(byPlace[key], child)
			end
			if i % 500 == 0 then
				task.wait()
			end
		end
		for key, list in byPlace do
			local square = Instance.new("Model")
			square.Name = `Square {key}`
			square:SetAttribute("Square", true)
			for _, child in list do
				child.Parent = square
			end
			square.LevelOfDetail = Enum.ModelLevelOfDetail.SLIM
			square.Parent = area
			squares += 1
			held += #list
			task.wait()
		end
	end
	return `{held} pieces of scenery in {squares} squares`
end

function Optimize.run(map: Instance): string
	workspace.StreamingEnabled = true
	workspace.StreamingTargetRadius = Optimize.StreamingTarget
	workspace.StreamingMinRadius = Optimize.StreamingMin
	workspace.StreamingIntegrityMode = Enum.StreamingIntegrityMode.PauseOutsideLoadedArea
	-- what's fallen behind is let go of, rather than piling up over a long drive
	workspace.StreamOutBehavior = Enum.StreamOutBehavior.Opportunistic

	setDetail(workspace)
	-- (cars and props are cloned from these while the game runs)
	local assets = ServerStorage:FindFirstChild("Assets")
	if assets then
		setDetail(assets)
	end

	local shadows, tall = 0, 0
	for i, d in map:GetDescendants() do
		if d:IsA("BasePart") then
			-- nothing in the game listens for touches, and checking for them costs every moving car
			d.CanTouch = false
			if d.CastShadow and shadowless(d) then
				d.CastShadow = false
				shadows += 1
			end
		elseif d:IsA("Model") and string.sub(d.Name, -6) ~= "Detail" and d:FindFirstChildWhichIsA("MeshPart") then
			-- (not what an earlier run already took off a tall building)
			local _, size = d:GetBoundingBox()
			if size.Y >= SKYLINE and d.ModelStreamingMode ~= Enum.ModelStreamingMode.Persistent then
				local detail = Instance.new("Model")
				detail.Name = `{d.Name}Detail`
				for _, part in d:GetChildren() do
					if STREET_LEVEL[part.Name] and part ~= d.PrimaryPart then
						part.Parent = detail
					end
				end
				detail.Parent = d.Parent
				d.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
				tall += 1
			end
		end
		if i % 8000 == 0 then
			task.wait()
		end
	end
	local grouped = Optimize.group(map)
	local lettered = signs(map)
	return `Optimize: {shadows} shadows dropped, {tall} tall buildings always loaded, {grouped}, {lettered} signs`
end

return Optimize
