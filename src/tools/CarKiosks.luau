--!strict
-- v0.10 Car kiosks: a call point in every parking lot (each visible part named "Lot" on the map
-- that's big enough, and the motel's), where a player takes out any car they own onto one of the kiosk's bays.
-- The kiosk's screen is tagged Config.Tags.CarKiosk; its bays are children named "Bay" (painted
-- pads on the lot, which the car is set down on). VehicleService gives the screen its prompt and
-- does the taking out (Remotes "KioskTakeOut"); the client opens the picker (DealerController).
--
-- Bays and the kiosk go where the lot is clear: nothing solid stands in a car-sized box there
-- (stripes and paint don't count), so parked trailers, crates and planters are stepped round.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CarKiosks = {}

-- a lot needs to be at least this big (studs, both ways) to get a kiosk
local MIN_LOT = 44
-- the box a bay has to have clear over it (a sedan with room round it), and the kiosk's
local BAY_CLEAR = Vector3.new(10, 7, 19)
local KIOSK_CLEAR = Vector3.new(3.5, 7, 3.5)
-- how far apart two bays' centers are, and the kiosk from its first bay
local BAY_GAP = 11
local KIOSK_SIDE = 9.5
local STEP = 6

local rgb = Color3.fromRGB
local BODY = rgb(44, 48, 60)
local TRIM = rgb(236, 186, 72)
local SCREEN = rgb(70, 170, 220)
local BAY = rgb(236, 186, 72)

-- the lots' folders, named for the people reading the prompt
local AREA_NAMES: { [string]: string } = {
	Downtown = "Downtown parking",
	CityBlocks = "City parking",
	Industrial = "Industrial yard",
	TimberCove = "Timber Cove parking",
	Slackwater = "Slackwater parking",
	Pinehaven = "Pinehaven parking",
	JouleJunction = "Joule Junction parking",
	Outskirts = "Roadside parking",
}

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- Whether a box over the lot (its underside at `floor`) is clear: nothing in it that a car or a
-- player would bump into. Flat things on the ground (stripes, paint, the lot itself) don't count.
local function clear(cf: CFrame, size: Vector3, floor: number, ignore: { Instance }): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local box = cf * CFrame.new(0, size.Y / 2 + 0.6, 0)
	for _, hit in workspace:GetPartBoundsInBox(box, size, params) do
		if hit.Transparency >= 1 and not hit.CanCollide then
			continue
		end
		local top = hit.Position.Y + hit.Size.Y / 2
		if top <= floor + 0.7 then
			continue
		end
		return false
	end
	return true
end

-- The area a lot is in, for the prompt: the place it belongs to when that's named (the Old
-- Airstrip's lot), else its top-level folder under the map.
local function areaOf(lot: Instance, map: Instance): string
	local owner = lot.Parent
	if owner and owner:IsA("Model") and string.find(owner.Name, " ") then
		return `{owner.Name} parking`
	end
	local node: Instance = lot
	while node.Parent and node.Parent ~= map do
		node = node.Parent
	end
	return AREA_NAMES[node.Name] or "Parking"
end

-- The kiosk itself: a post on a plinth with a lit screen and a cap, facing -Z of `cf`.
local function kiosk(parent: Instance, cf: CFrame, name: string): BasePart
	local model = Instance.new("Model")
	model.Name = "CarKiosk"
	part(model, { Name = "Plinth", Size = Vector3.new(2.8, 0.4, 2.8), CFrame = cf * CFrame.new(0, 0.2, 0), Color = rgb(206, 202, 194) })
	part(model, { Name = "Post", Size = Vector3.new(1.6, 5.2, 1.1), CFrame = cf * CFrame.new(0, 3, 0), Color = BODY })
	part(model, { Name = "Stripe", Size = Vector3.new(1.65, 0.25, 1.15), CFrame = cf * CFrame.new(0, 1.4, 0), Color = TRIM })
	part(model, { Name = "Cap", Size = Vector3.new(2.6, 0.3, 1.9), CFrame = cf * CFrame.new(0, 7.35, -0.15), Color = BODY })
	part(model, { Name = "CapTrim", Size = Vector3.new(2.62, 0.1, 1.92), CFrame = cf * CFrame.new(0, 7.15, -0.15), Color = TRIM })
	-- a parking sign on top, to find it by from across the lot
	part(model, { Name = "SignPost", Size = Vector3.new(0.35, 2.4, 0.35), CFrame = cf * CFrame.new(0, 8.7, 0), Color = BODY })
	local sign = part(model, { Name = "Sign", Size = Vector3.new(2.6, 2.6, 0.2), CFrame = cf * CFrame.new(0, 11, 0), Color = rgb(40, 104, 196) })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local signGui = Instance.new("SurfaceGui")
		signGui.Face = face
		signGui.CanvasSize = Vector2.new(100, 100)
		signGui.Parent = sign
		local letter = Instance.new("TextLabel")
		letter.BackgroundTransparency = 1
		letter.AnchorPoint = Vector2.new(0.5, 0.5)
		letter.Position = UDim2.fromScale(0.5, 0.5)
		letter.Size = UDim2.fromScale(0.86, 0.86)
		letter.Font = Enum.Font.GothamBlack
		letter.TextScaled = true
		letter.TextColor3 = Color3.new(1, 1, 1)
		letter.Text = "P"
		letter.Parent = signGui
		local edge = Instance.new("UIStroke")
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		edge.Color = Color3.new(1, 1, 1)
		edge.Thickness = 4
		edge.Parent = letter
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.12, 0)
		round.Parent = letter
	end
	part(model, { Name = "Housing", Size = Vector3.new(2.4, 2, 0.5), CFrame = cf * CFrame.new(0, 5.9, -0.55) * CFrame.Angles(math.rad(-10), 0, 0), Color = BODY })
	local screen = part(model, {
		Name = "Screen",
		Size = Vector3.new(2, 1.6, 0.1),
		CFrame = cf * CFrame.new(0, 5.92, -0.84) * CFrame.Angles(math.rad(-10), 0, 0),
		Color = SCREEN,
		Material = Enum.Material.Glass,
		CastShadow = false,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(200, 160)
	gui.LightInfluence = 0.4
	gui.Parent = screen
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = "CARS"
	label.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0.25, 0), UDim.new(0.25, 0)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0.1, 0), UDim.new(0.1, 0)
	padding.Parent = label
	screen:SetAttribute("Lot", name)
	CollectionService:AddTag(screen, Config.Tags.CarKiosk)
	model.PrimaryPart = screen
	model.Parent = parent
	return screen
end

-- A bay painted on the lot: an outline round a car's space (unless it's `painted` already).
local function bay(screen: BasePart, cf: CFrame, painted: boolean?)
	local pad = part(screen, {
		Name = "Bay",
		Size = Vector3.new(9, 0.1, 17),
		CFrame = cf * CFrame.new(0, 0.05, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	if painted then
		return
	end
	for _, line in { { 4.4, 0, 0.3, 17 }, { -4.4, 0, 0.3, 17 }, { 0, 8.35, 9, 0.3 }, { 0, -8.35, 9, 0.3 } } do
		part(pad, {
			Name = "BayLine",
			Size = Vector3.new(line[3], 0.08, line[4]),
			CFrame = cf * CFrame.new(line[1], 0.07, line[2]),
			Color = BAY,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
	end
end

-- One put down by hand: the kiosk at `cf`, its screen to -Z, and its bays.
function CarKiosks.put(parent: Instance, cf: CFrame, name: string, bays: { CFrame }): BasePart
	local screen = kiosk(parent, cf, name)
	for _, at in bays do
		bay(screen, at)
	end
	return screen
end

-- Puts a kiosk and up to two bays on `lot`, if there's room. Returns whether it did.
local function onLot(parent: Instance, lot: BasePart, name: string): boolean
	local size = lot.Size
	local top = lot.Position.Y + size.Y / 2
	-- cars face along the lot's own Z, the way its stalls are painted (MapBuilder parkingBlock)
	local frame = lot.CFrame.Rotation + Vector3.new(lot.Position.X, top, lot.Position.Z)
	local across, along = size.X, size.Z
	local ignore = { lot }
	-- candidates on a grid, nearest the middle first
	local spots = {}
	local hx, hz = across / 2 - BAY_CLEAR.X / 2 - 1, along / 2 - BAY_CLEAR.Z / 2 - 1
	if hx < 0 or hz < 0 then
		return false
	end
	for x = -hx, hx + 0.01, STEP do
		for z = -hz, hz + 0.01, STEP do
			table.insert(spots, Vector3.new(x, 0, z))
		end
	end
	table.sort(spots, function(a, b)
		return a.Magnitude < b.Magnitude
	end)
	for _, spot in spots do
		local first = frame * CFrame.new(spot)
		if not clear(first, BAY_CLEAR, top, ignore) then
			continue
		end
		for _, side in { 1, -1 } do
			local kioskAt = first * CFrame.new(side * KIOSK_SIDE, 0, -5)
			if math.abs(spot.X + side * KIOSK_SIDE) > across / 2 - 2 or not clear(kioskAt, KIOSK_CLEAR, top, ignore) then
				continue
			end
			-- the screen faces the bay's front end, across from where the driver walks up
			local screen = kiosk(parent, kioskAt * CFrame.Angles(0, math.rad(side * 90), 0), name)
			bay(screen, first)
			-- a second bay on the far side, if that's clear too
			local second = first * CFrame.new(-side * BAY_GAP, 0, 0)
			if math.abs(spot.X - side * BAY_GAP) <= across / 2 - BAY_CLEAR.X / 2 and clear(second, BAY_CLEAR, top, ignore) then
				bay(screen, second)
			end
			return true
		end
	end
	return false
end

-- The motel's, where everyone starts: beside its three bays (MapBuilder paints them), its screen to
-- the door people come out of.
local MOTEL = CFrame.new(23, 0.4, 243)
local MOTEL_BAYS = { Vector3.new(34, 0.4, 232), Vector3.new(12, 0.4, 232), Vector3.new(-10, 0.4, 232) }

local function atMotel(parent: Instance)
	local screen = kiosk(parent, MOTEL * CFrame.Angles(0, math.pi, 0), "Motel parking")
	for _, at in MOTEL_BAYS do
		bay(screen, CFrame.new(at), true)
	end
end

-- Builds the kiosks into map.CarKiosks (replacing what's there). Returns how many went in and
-- the lots there was no room on.
function CarKiosks.build(map: Instance): (number, { string })
	local old = map:FindFirstChild("CarKiosks")
	if old then
		old:Destroy()
	end
	local holder = Instance.new("Folder")
	holder.Name = "CarKiosks"
	atMotel(holder)
	local count, skipped = 1, {}
	for _, lot in map:GetDescendants() do
		if lot.Name ~= "Lot" or not lot:IsA("BasePart") or lot.Transparency >= 1 then
			continue
		end
		if lot.Size.X < MIN_LOT or lot.Size.Z < MIN_LOT then
			continue
		end
		if onLot(holder, lot, areaOf(lot, map)) then
			count += 1
		else
			table.insert(skipped, lot:GetFullName() .. " " .. tostring(lot.Position))
		end
	end
	holder.Parent = map
	return count, skipped
end

return CarKiosks
