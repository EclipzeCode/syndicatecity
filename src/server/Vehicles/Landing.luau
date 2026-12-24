--!strict
-- Puts a player down in a room that may only just have been built (the vault, a headquarters, a memory):
-- their own client moves their character, so until the floor's reached it they'd drop straight through.
-- They're held still a moment first, and caught if they fall anyway.

local HOLD = 0.5
local WATCH = 5
local FALL = 22

local Landing = {}

-- the latest landing of each player's: an earlier one mustn't catch them once they've gone on
local latest: { [Player]: number } = {}

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- `still`: hold them for a moment. Waits for the ground, not for the hold.
function Landing.put(player: Player, to: CFrame, still: boolean?)
	local mine = (latest[player] or 0) + 1
	latest[player] = mine
	pcall(function()
		player:RequestStreamAroundAsync(to.Position, 4)
	end)
	local character, root = player.Character, rootOf(player)
	if not character or not character.Parent or not root or latest[player] ~= mine then
		return
	end
	local held = still == true and not root.Anchored
	character:PivotTo(to)
	root.Anchored = root.Anchored or held
	task.spawn(function()
		if held then
			task.wait(HOLD)
			root.Anchored = false
		end
		local over = os.clock() + WATCH
		while os.clock() < over and latest[player] == mine and root.Parent and rootOf(player) == root do
			local off = root.Position - to.Position
			if off.Y < -FALL and Vector2.new(off.X, off.Z).Magnitude < 60 then
				root.AssemblyLinearVelocity = Vector3.zero
				character:PivotTo(to)
				root.Anchored = true
				task.wait(HOLD * 2)
				root.Anchored = false
			end
			task.wait(0.1)
		end
	end)
end

game:GetService("Players").PlayerRemoving:Connect(function(player)
	latest[player] = nil
end)

return Landing
