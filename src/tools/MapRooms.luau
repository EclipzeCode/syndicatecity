--!strict
-- The small rooms and doors MapBuilder puts in the map: the interview rooms under the police
-- station and the doors of the places a player can rent. They live here because MapBuilder is near
-- Studio's 200,000-character script limit. MapBuilder passes in its `part` helper.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)

type Props = { [string]: any }
type MakePart = (parent: Instance, props: Props) -> Part

-- the same heights as MapBuilder's
local ROAD_TOP = 0.4
local SIDEWALK_TOP = 1.2

local MapRooms = {}

-- The interview rooms where arrested players are questioned (InterrogationService): a row of
-- closed concrete rooms deep under the downtown police station, each with a table, a hanging
-- lamp, a mirror on the wall, the player's seat on one side and the detective's on the other
-- (parts tagged InterviewSeat and InterviewDetective, with their room number).
local INTERVIEW_FLOOR = -120
local INTERVIEW_SIZE = Vector3.new(30, 14, 24)

-- Builds (or rebuilds) Workspace.Map.InterviewRooms on its own; no random numbers.
function MapRooms.buildInterview(part: MakePart): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local old = map:FindFirstChild("InterviewRooms")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "InterviewRooms"
	local concrete = Color3.fromRGB(116, 118, 122)
	local w, h, d = INTERVIEW_SIZE.X, INTERVIEW_SIZE.Y, INTERVIEW_SIZE.Z
	for room = 1, Config.Interrogation.Rooms do
		local model = Instance.new("Model")
		model.Name = `InterviewRoom{room}`
		local c = Vector3.new(-454 + (room - 1) * (w + 6), INTERVIEW_FLOOR, -80)
		local function slab(name: string, size: Vector3, offset: Vector3, color: Color3?, props: Props?)
			local p: Props = {
				Name = name,
				Size = size,
				Position = c + offset,
				Color = color or concrete,
				Material = Enum.Material.Concrete,
			}
			for k, v in props or {} do
				p[k] = v
			end
			return part(model, p)
		end
		slab("Floor", Vector3.new(w, 1, d), Vector3.new(0, -0.5, 0), Color3.fromRGB(70, 72, 78))
		slab("Ceiling", Vector3.new(w, 1, d), Vector3.new(0, h + 0.5, 0))
		slab("Wall", Vector3.new(1, h, d), Vector3.new(-w / 2 - 0.5, h / 2, 0))
		slab("Wall", Vector3.new(1, h, d), Vector3.new(w / 2 + 0.5, h / 2, 0))
		slab("Wall", Vector3.new(w + 2, h, 1), Vector3.new(0, h / 2, -d / 2 - 0.5))
		slab("Wall", Vector3.new(w + 2, h, 1), Vector3.new(0, h / 2, d / 2 + 0.5))
		slab("Mirror", Vector3.new(0.2, 5, 12), Vector3.new(w / 2 - 0.1, 6, 0), Color3.fromRGB(30, 34, 42), { Material = Enum.Material.Glass, Reflectance = 0.35 })
		slab("Table", Vector3.new(10, 0.6, 6), Vector3.new(0, 3.2, 0), Color3.fromRGB(96, 82, 66), { Material = Enum.Material.Wood })
		for _, x in { -4.4, 4.4 } do
			for _, z in { -2.4, 2.4 } do
				slab("TableLeg", Vector3.new(0.4, 2.9, 0.4), Vector3.new(x, 1.45, z), Color3.fromRGB(60, 60, 64), { Material = Enum.Material.Metal })
			end
		end
		local lamp = slab("Lamp", Vector3.new(2.4, 0.6, 2.4), Vector3.new(0, h - 2, 0), Color3.fromRGB(255, 236, 190), { Material = Enum.Material.Neon, CastShadow = false })
		local light = Instance.new("PointLight")
		light.Range = 28
		light.Brightness = 1.6
		light.Color = Color3.fromRGB(255, 226, 180)
		light.Parent = lamp
		slab("LampCord", Vector3.new(0.15, 1.6, 0.15), Vector3.new(0, h - 0.9, 0), Color3.fromRGB(20, 20, 20))
		-- where each of them stands: facing each other across the table
		local seatAt = c + Vector3.new(0, 0.1, -6)
		local seat = part(model, {
			Name = "InterviewSeat",
			Size = Vector3.new(2, 0.2, 2),
			CFrame = CFrame.lookAt(seatAt, seatAt + Vector3.new(0, 0, 1)),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		seat:SetAttribute("Room", room)
		CollectionService:AddTag(seat, Config.Tags.InterviewSeat)
		local detectiveAt = c + Vector3.new(0, 0.1, 6)
		local detective = part(model, {
			Name = "InterviewDetective",
			Size = Vector3.new(2, 0.2, 2),
			CFrame = CFrame.lookAt(detectiveAt, detectiveAt + Vector3.new(0, 0, -1)),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		detective:SetAttribute("Room", room)
		CollectionService:AddTag(detective, Config.Tags.InterviewDetective)
		model.Parent = folder
	end
	folder.Parent = map
	return `Interview rooms built: {Config.Interrogation.Rooms}`
end

-- The doors of the places a player can rent (CrewService): a motel room on the Sunset Motel's
-- front and an apartment at the foot of a downtown tower. Each door is tagged CrashPad (Name =
-- its Config.Crew.CrashPads key) and faces out: the player spawns in front of it, and its
-- prompts work the stash.
local CRASH_PADS = {
	-- the motel mesh leaves this ground-floor doorway open (art/blender/buildings.py MOTEL_PAD_ROOM):
	-- the door fills it, flush with the wall (the motel stands on its lot, ROAD_TOP)
	{ id = "motel", name = "Sunset Motel room", sign = "ROOM 7", position = Vector3.new(60, ROAD_TOP + 0.6, 286.7), facing = Vector3.new(0, 0, -1), color = Color3.fromRGB(196, 92, 70), signLift = 0.9 },
	{ id = "apartment", name = "Downtown apartment", sign = "APARTMENTS", position = Vector3.new(-108, SIDEWALK_TOP, -26.1), facing = Vector3.new(0, 0, 1), color = Color3.fromRGB(70, 92, 150) },
}

-- Builds (or rebuilds) Workspace.Map.CrashPads on an existing map; no random numbers.
function MapRooms.buildCrashPads(part: MakePart): string
	local map = workspace:FindFirstChild("Map")
	assert(map, "Build the map first")
	local old = map:FindFirstChild("CrashPads")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "CrashPads"
	for _, def in CRASH_PADS do
		local holder = Instance.new("Model")
		holder.Name = def.name
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		local base = def.position + Vector3.new(0, 4, 0)
		local doorPart = part(holder, {
			Name = def.id,
			Size = Vector3.new(5, 8, 0.6),
			CFrame = CFrame.lookAt(base, base + def.facing),
			Color = def.color,
		})
		doorPart:SetAttribute("DisplayName", def.name)
		CollectionService:AddTag(doorPart, Config.Tags.CrashPad)
		part(holder, {
			Name = "Knob",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.5, 0.5, 0.5),
			CFrame = doorPart.CFrame * CFrame.new(1.7, -0.5, -0.45),
			Color = Palette.LineWhite,
			CanCollide = false,
		})
		part(holder, {
			Name = "Doormat",
			Size = Vector3.new(4, 0.1, 2.4),
			CFrame = CFrame.new(def.position + def.facing * 1.8 + Vector3.new(0, 0.05, 0)) * doorPart.CFrame.Rotation,
			Color = Color3.fromRGB(120, 92, 60),
			CanCollide = false,
			CastShadow = false,
		})
		local sign = part(holder, {
			Name = "Sign",
			Size = Vector3.new(6, 1.4, 0.3),
			-- signLift: clear of a door header the building has (the motel's)
			CFrame = doorPart.CFrame * CFrame.new(0, 4.9 + ((def :: any).signLift or 0), -0.2),
			Color = Color3.fromRGB(32, 28, 40),
		})
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.CanvasSize = Vector2.new(600, 140)
		gui.LightInfluence = 0
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 214, 92)
		label.Text = def.sign
		label.Parent = gui
		holder.Parent = folder
	end
	folder.Parent = map
	return `Crash pads built: {#CRASH_PADS}`
end

return MapRooms
