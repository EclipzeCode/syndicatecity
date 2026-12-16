--!strict
-- Turns the farm's windmill: every model tagged "Windmill" goes around its Axle (the frame it was
-- built in, set by Tools.Farmstead) while it's near enough to see. Local to each client.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local WindmillController = {}

local SIGHT = 900
-- radians a second, with a slow gust in it
local SPEED, GUST = 0.9, 0.5

function WindmillController.init()
	local angle = 0
	RunService.PreRender:Connect(function(dt)
		angle = (angle + dt * (SPEED + GUST * math.sin(os.clock() * 0.35))) % (math.pi * 2)
		local camera = workspace.CurrentCamera
		for _, wheel in CollectionService:GetTagged("Windmill") do
			local axle = wheel:GetAttribute("Axle")
			if wheel:IsA("Model") and typeof(axle) == "CFrame" and (axle.Position - camera.CFrame.Position).Magnitude < SIGHT then
				wheel:PivotTo(axle * CFrame.Angles(0, 0, angle))
			end
		end
	end)
end

return WindmillController
