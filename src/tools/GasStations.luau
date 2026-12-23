--!nocheck
-- v0.11 The island's three gas stations, all Sundial's: South Strip, the highway rest stop and
-- Pinehaven (whose canopy is a shingled timber one over the town's own GAS & GROCERY).
--
-- The models are from art/blender/gas.py (the GasStations bundle; Tools.Meshes). They stand in for
-- what MapBuilder built there, which is taken away; until they're imported it all stays as it was.
-- MapBuilder.rebuildGasStations redoes just this.

local CollectionService = game:GetService("CollectionService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Meshes = require(script.Parent.Meshes)

local GasStations = {}

local NAMES = { "FuelCanopy", "FuelIsland", "FuelShop", "FuelSign", "FuelAir", "FuelCanopyTown" }
local CREAM = Color3.fromRGB(255, 244, 218)
local PRICES = { "REGULAR  2.89", "PLUS  3.19", "DIESEL  3.45" }
-- light panels by day, before they come on
local PANEL = Color3.fromRGB(212, 208, 195)

-- `center` is the middle of the canopy, whose islands stand `spread` either side of it; everything
-- faces -Z, but the road sign, which is read from both ends of the road. The rest are offsets.
local SITES = {
	{ name = "GasStation", folder = "SouthStrip", center = Vector3.new(-330, 0.4, 240), spread = 20, canopy = "FuelCanopy", shop = 50, sign = Vector3.new(-42, 0, -40), air = Vector3.new(42, 0, 18) },
	{ name = "RestStopStation", folder = "SouthStrip", center = Vector3.new(-1950, 0.4, 585), spread = 20, canopy = "FuelCanopy", shop = 45, sign = Vector3.new(-56, 0, -23), air = Vector3.new(44, 0, 21) },
	{ name = "PinehavenStation", folder = "Pinehaven", center = Vector3.new(-2470, 1.4, 160), spread = 18, canopy = "FuelCanopyTown", sign = Vector3.new(-60, 0, -48), signYaw = 0, signScale = 0.75, air = Vector3.new(46, 0, 10) },
}

-- what MapBuilder leaves on a station's forecourt
local PLAIN = { Canopy = true, CanopyTrim = true, CanopyPanel = true, CanopyLight = true, Pillar = true, DoorLight = true, FuelPump = true, PumpIsland = true, PumpScreen = true, PumpHose = true }

local function clear(map: Instance, folder: Instance, site)
	local function near(p: Vector3, reach: number): boolean
		return (Vector3.new(p.X, 0, p.Z) - Vector3.new(site.center.X, 0, site.center.Z)).Magnitude < reach
	end
	for _, home in { folder, map:FindFirstChild("Services") } do
		for _, d in home:GetChildren() do
			if d:IsA("BasePart") and PLAIN[d.Name] and near(d.Position, 62) then
				d:Destroy()
			elseif d:IsA("Model") and d.Name == site.name then
				d:Destroy()
			elseif site.shop and d:IsA("Model") and d.Name == "Building" and near(d:GetPivot().Position, site.shop + 5) then
				d:Destroy() -- (the rest stop's old shop)
			end
		end
	end
end

-- Whether the models are all there to be placed.
function GasStations.ready(kit): boolean
	for _, name in NAMES do
		if not kit.buildingTemplate(name) then
			return false
		end
	end
	return true
end

function GasStations.build(map: Instance, kit): string
	if not GasStations.ready(kit) then
		return "Gas stations: the models aren't imported yet, so the plain ones stay"
	end

	local function letter(model: Model, name: string, text: string, back: boolean?)
		local board = model:FindFirstChild(name) :: BasePart?
		if board then
			local canvas = Vector2.new(board.Size.X, board.Size.Y) * 30
			for _, side in if back then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Front } do
				kit.letterSign(board, side, canvas, text, Enum.Font.FredokaOne, CREAM, 0.3)
			end
		end
	end
	-- its Lamp comes on at dusk and is plain by day
	local function lamps(model: Model)
		local lamp = model:FindFirstChild("Lamp") :: BasePart?
		if lamp then
			lamp.Material, lamp.Color = Enum.Material.SmoothPlastic, PANEL
			CollectionService:AddTag(lamp, "StreetLight")
		end
	end

	for _, site in SITES do
		local folder = map:FindFirstChild(site.folder)
		clear(map, folder, site)
		local station = Instance.new("Model")
		station.Name = site.name
		local base = CFrame.new(site.center)

		local canopy = Meshes.place(station, site.canopy, base)
		letter(canopy, "Face", "SUNDIAL", true)
		lamps(canopy)
		kit.canopyGlow(station, base * CFrame.new(0, if site.shop then 16 else 14.3, 0), Vector2.new(56, if site.shop then 32 else 24))

		for _, s in { -1, 1 } do
			local at = base * CFrame.new(s * site.spread, 0, 0)
			Meshes.place(station, "FuelIsland", at)
			-- the Refuel prompt: one to an island, where either pump is in reach
			local marker = kit.part(station, {
				Name = "FuelPump",
				Size = Vector3.new(3, 6, 2),
				CFrame = at * CFrame.new(0, 3.6, 0),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			})
			CollectionService:AddTag(marker, Config.Tags.FuelPump)
		end

		if site.shop then
			local shop = Meshes.place(station, "FuelShop", base * CFrame.new(0, 0, site.shop))
			letter(shop, "Face", "SUNDIAL MART")
			lamps(shop)
			kit.doorLight(station, (base * CFrame.new(0, 9.4, site.shop - 15)).Position)
		end

		local k = site.signScale or 1
		local sign = Meshes.place(station, "FuelSign", base * CFrame.new(site.sign) * CFrame.Angles(0, math.rad(site.signYaw or 90), 0), { scale = Vector3.one * k })
		letter(sign, "Face", "SUNDIAL", true)
		for i, price in PRICES do
			letter(sign, `Price{i}`, price, true)
		end
		lamps(sign)
		Meshes.place(station, "FuelAir", base * CFrame.new(site.air))
		station.Parent = folder
	end
	return `Gas stations: {#SITES} built`
end

return GasStations
