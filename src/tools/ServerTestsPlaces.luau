-- Tests for the tales' places (Server/Tales): what's built, whether it can be walked into, and what it
-- costs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local Pieces = require(ServerScriptService.Server.Tales.Pieces)
	local TalePlaces = require(ServerScriptService.Server.Tales.TalePlaces)

	local function ruleTests()
		local names = Pieces.names()
		check("every tale model's listed", #names == 114, #names)
		local spots = Pieces.spots("BooneCabin", CFrame.new(10, 0, 0) * CFrame.Angles(0, math.rad(180), 0))
		check("spots turn with the place", (spots.Porch.Position - Vector3.new(10, 1.4, 16.6)).Magnitude < 0.05, spots.Porch.Position)
		check("a missing spot's an error", not pcall(TalePlaces.spot, "cabin", "Moon"))
	end

	-- the ground under a place, if somebody could stand there: nothing solid through their chest
	local function standable(at: Vector3): (boolean, string)
		local params = OverlapParams.new()
		local mine = {}
		for _, p in game:GetService("Players"):GetPlayers() do
			table.insert(mine, p.Character)
		end
		params.FilterDescendantsInstances = mine
		params.RespectCanCollide = true
		local blocked = workspace:GetPartBoundsInBox(CFrame.new(at + Vector3.new(0, 3.2, 0)), Vector3.new(1.2, 3, 1.2), params)
		if #blocked > 0 then
			return false, `in {blocked[1]:GetFullName()}`
		end
		local cast = RaycastParams.new()
		cast.FilterDescendantsInstances = mine
		cast.RespectCanCollide = true
		local hit = workspace:Raycast(at + Vector3.new(0, 2.5, 0), Vector3.new(0, -5, 0), cast)
		return hit ~= nil, if hit then "" else "nothing underfoot"
	end

	local STAND = {
		light = { "Door", "Outside", "Keeper", "Top", "Sea" },
		cottage = { "Porch", "Steps", "Room", "Danny", "Stand", "End", "Shore" },
		boathouse = { "Front", "Inside", "Bay", "Office", "StairTop", "Post1", "Post2", "Post3", "Paint" },
		skerry = { "Landing", "Rocks" },
		marlow = { "Steps", "Porch", "Hall", "HallLeft", "HallRight", "Foot", "DiningDoor", "SideTable", "Study", "StudyDoor", "Pantry", "CellarTop", "CellarFoot", "Ledgers", "Gallery", "VincentRoom", "Drive", "Fountain", "Parking", "Terrace", "Garden", "Back" },
		visitors = { "Lot", "Door", "Clerk", "BoothDoor", "Watch" },
		mill = { "Outside", "Door", "Middle", "Generator", "Jolene", "Boone" },
		lookout = { "Foot", "Deck", "Inside", "Cutter", "Window" },
		cabin = { "Porch", "Steps", "Boone", "Inside" },
		camp = { "Tent", "Fire", "Canoe", "Trail" },
		speedway = { "Pits", "Way", "Gate1", "Gate3", "Gate5" },
		hives = { "Shed", "Door", "Keeper", "Gate" },
	}

	local function liveTests(services, player)
		check("the places go up", waitFor(40, services.TaleService.ready))
		for id, names in STAND do
			for _, name in names do
				local ok, why = standable(TalePlaces.spot(id, name).Position)
				check(`somebody can stand at {id} {name}`, ok, why)
			end
		end
		-- nothing's built across the railroad
		local inTheWay = OverlapParams.new()
		inTheWay.FilterType = Enum.RaycastFilterType.Include
		inTheWay.FilterDescendantsInstances = { TalePlaces.folder() }
		local across: { [string]: boolean } = {}
		local sleepers = 0
		for _, d in workspace:GetDescendants() do
			if d.Name == "Sleeper" and d:IsA("BasePart") and d.Parent and (d.Parent.Name == "SideTrack" or d.Parent.Name == "RailTrack") then
				sleepers += 1
				for _, hit in workspace:GetPartBoundsInBox(d.CFrame + Vector3.new(0, 7, 0), Vector3.new(14, 14, 6), inTheWay) do
					across[hit.Name] = true
				end
			end
		end
		check("the train has a clear run past the places", sleepers > 50 and next(across) == nil, { sleepers, next(across) })
		local count = #TalePlaces.folder():GetDescendants()
		check("the places aren't too much for a phone", count < 9000, count)
		-- every prop and piece of clothing, the boat, Rosa's desk, a hive and the kettle
		local props = 4
		for _, list in { "TalesParts", "CastParts" } do
			for _ in (require :: any)(ServerScriptService.Server.Tales:FindFirstChild(list)) do
				props += 1
			end
		end
		check("the props are there to copy", #ReplicatedStorage.TaleProps:GetChildren() == props, #ReplicatedStorage.TaleProps:GetChildren())
		-- up the stairs, on foot: the tower, the lookout and down to the ledgers
		local root = player.Character.HumanoidRootPart
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		local before = root.CFrame
		teleport(player, TalePlaces.spot("marlow", "CellarTop").Position + Vector3.new(0, 3, 0))
		task.wait(1.5)
		humanoid:MoveTo(TalePlaces.spot("marlow", "CellarFoot").Position)
		check("the cellar stairs go down", waitFor(8, function()
			return root.Position.Y < -7
		end), root.Position)
		teleport(player, before.Position)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
