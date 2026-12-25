--!strict
-- Lanes in the finished map that MapBuilder's straight driveways don't do well: where several cabins share
-- a corner of the woods, they branch off one lane instead of fanning out of the junction.
--   require(game.ServerStorage.Tools.Lanes).fix(workspace.Map)

local ServerScriptService = game:GetService("ServerScriptService")

local Lanes = {}

local function v(x: number, z: number): Vector3
	return Vector3.new(x, 0, z)
end

-- `clear`: where the old driveways were (a box: from, to)
local LIST = {
	{
		clear = { v(-2975, -760), v(-2795, -555) },
		lanes = {
			{ points = { v(-2850.9, -564.3), v(-2805, -717) }, road = 0.4, flare = 6 },
			{ points = { v(-2843, -592), v(-2900, -640), v(-2900, -754) }, lift = -0.03 },
			{ points = { v(-2899, -648), v(-2934, -662), v(-2967, -731) }, lift = -0.05 },
		},
	},
	{
		clear = { v(-2262, -1616), v(-2190, -1514) },
		lanes = {
			{ points = { v(-2226, -1501), v(-2229, -1560), v(-2256, -1611) }, lift = -0.04 },
		},
	},
}

function Lanes.fix(map: Instance): string
	local Approach = require((ServerScriptService :: any).Server.Vehicles.Approach) :: any
	local folder = map:FindFirstChild("Driveways") :: Instance
	local gone, laid = 0, 0
	for _, place in LIST do
		local a, b = place.clear[1], place.clear[2]
		for _, p in folder:GetChildren() do
			if p:IsA("BasePart") and p.Position.X > a.X and p.Position.X < b.X and p.Position.Z > a.Z and p.Position.Z < b.Z then
				p:Destroy()
				gone += 1
			end
		end
		for _, lane in place.lanes :: { any } do
			Approach.lay(folder, lane.points, { wide = 12, flare = lane.flare, roadTop = lane.road, under = if lane.road then 2 else nil, lift = lane.lift, name = "Driveway" })
			laid += 1
		end
	end
	return `{gone} old pieces out, {laid} lanes laid`
end

return Lanes
