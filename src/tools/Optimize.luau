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
	"Cushion", "Sign",
} do
	NO_SHADOW[name] = true
end
-- anything smaller than this each way
local SMALL = 4

local function named(p: BasePart, prefixes: { string }): boolean
	local model = p.Parent and p.Parent.Name or ""
	for _, prefix in prefixes do
		if string.sub(model, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function setDetail(root: Instance)
	for i, d in root:GetDescendants() do
		if d:IsA("MeshPart") then
			local want = if named(d, FLAT)
				then Enum.RenderFidelity.Precise
				elseif named(d, PLANTS) then Enum.RenderFidelity.Performance
				else Enum.RenderFidelity.Automatic
			if d.RenderFidelity ~= want then
				d.RenderFidelity = want
			end
		end
		if i % 8000 == 0 then
			task.wait()
		end
	end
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
			local s = d.Size
			if d.CastShadow then
				local parent = d.Parent.Name
				-- (a bush or a round tree is two shells, one inside the other's shadow)
				local doubled = d.Name == "LeavesShade" and (parent == "Bush" or parent == "TreeRound")
				if NO_SHADOW[d.Name] or doubled or math.max(s.X, s.Y, s.Z) < SMALL then
					d.CastShadow = false
					shadows += 1
				end
			end
		elseif d:IsA("Model") and d:FindFirstChildWhichIsA("MeshPart") then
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
	return `Optimize: {shadows} shadows dropped, {tall} tall buildings always loaded`
end

return Optimize
