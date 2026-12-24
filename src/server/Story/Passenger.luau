--!strict
-- Somebody who isn't a player, sat in a car or a boat.

local SIT_ANIMATION = "rbxassetid://2506281703"

local Passenger = {}

-- Sits them in a seat nobody's in (the driver's, if `driver`), which nobody else can have till they're
-- out. Returns it, or nil if there isn't one.
function Passenger.board(npc: Model, car: Model, driver: boolean?): BasePart?
	local root = npc.PrimaryPart or npc:FindFirstChild("HumanoidRootPart") :: BasePart?
	local seat: any = nil
	for _, one in car:GetDescendants() do
		if one:IsA(if driver then "VehicleSeat" else "Seat") and not (one :: any).Occupant and not (one :: any).Disabled and not seat then
			seat = one
		end
	end
	if not root or not seat then
		return nil
	end
	seat.Disabled = true
	for _, p in npc:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
		elseif p:IsA("ProximityPrompt") then
			p:Destroy()
		end
	end
	npc:PivotTo(seat.CFrame * CFrame.new(0, 1.6, 0.2))
	local weld = Instance.new("WeldConstraint")
	weld.Name = "Riding"
	weld.Part0, weld.Part1 = seat, root
	weld.Parent = root
	-- (the seat's anybody's again once they've gone)
	npc.Destroying:Connect(function()
		seat.Disabled = false
	end)
	for _, p in npc:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	local humanoid = npc:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.EvaluateStateMachine = false
	end
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = SIT_ANIMATION
		pcall(function()
			local track = animator:LoadAnimation(animation)
			track.Looped = true
			track:Play(0)
		end)
	end
	return seat
end

return Passenger
