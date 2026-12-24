--!strict
-- What the tales leave behind in the city: people who've moved on, a stand that's opened, somebody behind
-- the glass. They're laid out in ReplicatedStorage.TaleAfter and each player's own screen shows the ones
-- that go with how their tales ended (client: AfterController).
--
-- An item's a model of what stands there, with a Configuration for each person: Kind (Avatars), At, Pose,
-- Face, Greets. `When` is "<tale>=<ending>", "<name>=<value>" (Tale_<name>, for now) or "<tale>><chapters
-- done>", or a few of those with "|" between them; `Stage` the stage of it (Stage_<tale>); `Hides` the place's
-- piece it stands in for.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Pieces = require(script.Parent.Parent.Tales.Pieces)
local TalePlaces = require(script.Parent.Parent.Tales.TalePlaces)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)

local Aftermath = {}
local rgb = Color3.fromRGB
local folder: Folder

type Person = { kind: string, at: CFrame, pose: string?, face: string?, greets: boolean? }
local function item(name: string, when: string, people: { Person }, more: { [string]: any }?): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("When", when)
	for key, value in more or {} do
		model:SetAttribute(key, value)
	end
	for _, one in people do
		local who = Instance.new("Configuration")
		who.Name = one.kind
		who:SetAttribute("Kind", one.kind)
		who:SetAttribute("At", one.at)
		who:SetAttribute("Pose", one.pose or "stand")
		who:SetAttribute("Face", one.face or "soft")
		who:SetAttribute("Greets", one.greets)
		who.Parent = model
	end
	return model
end

function Aftermath.build()
	folder = Instance.new("Folder")
	folder.Name = "TaleAfter"
	-- Rosa's flowers, on the corner across from the motel
	local at = CFrame.new(56, 1.2, 122) * CFrame.Angles(0, math.pi, 0)
	local spots = Pieces.spots("RosaStand", at)
	local stand = item("RosaStand", "marlow=confess", { { kind = "rosa", at = spots.Rosa, pose = "hat", face = "smile", greets = true } })
	Pieces.make("RosaStand", at, stand, { nightGlow = true })
	PropKit.words(stand, Vector3.new(7, 1, 0.1), spots.Sign, "ROSA'S FLOWERS", rgb(52, 92, 56), "BoardWords")
	stand.Parent = folder
	-- and who's behind the glass now
	item("Inside", "marlow=frame", { { kind = "vincent", at = TalePlaces.spot("visitors", "Inmate2"), pose = "sit", face = "sad" } }).Parent = folder
	-- June, at Mags' desk
	item("Desk", "desk=june", { { kind = "june", at = CFrame.lookAlong(Missions.Places.motel.at, Vector3.new(0.44, 0, -0.9)), pose = "hips", face = "smile", greets = true } }).Parent = folder
	-- Cutter's camp, once it's been wrecked
	local function piece(name: string, place: string, when: string, people: { Person }, more: { [string]: any }): Model
		local stand = TalePlaces.List[place].stands[1]
		local model = item(name, when, people, more)
		Pieces.make(name, CFrame.new(stand.at) * CFrame.Angles(0, math.rad(stand.yaw), 0), model, { nightGlow = true })
		model.Parent = folder
		return model
	end
	piece("CampWrecked", "camp", "ridgeback>0|Camp=wrecked", {}, { Hides = "CutterCamp" })
	-- the mill going up again, and the two who aren't talking about it
	local mill = TalePlaces.List.mill.stands[1]
	local mat = CFrame.new(mill.at) * CFrame.Angles(0, math.rad(mill.yaw), 0)
	for stage = 1, 3 do
		local name = `MillStage{stage}`
		local spot = Pieces.spots(name, mat)
		local model = piece(name, "mill", "ridgeback=tell", {
			{ kind = "cutter", at = spot.Cutter, pose = if stage == 3 then "twocup" else "point", face = "soft", greets = stage == 3 },
			{ kind = "jolene", at = spot.Boone, pose = "hips", face = "smile" },
		}, { Hides = "MillBurned", Stage = stage })
		if spot.Sign then
			PropKit.words(model, Vector3.new(16, 1.9, 0.1), spot.Sign, "ADA'S MILL", rgb(112, 76, 54), "BoardWords")
		end
	end
	-- or two cups on the rail, and nobody to say anything about them
	local rail = item("Cups", "ridgeback=keep", {})
	for spot, name in { RailA = "BooneMug", RailB = "AdaMug" } do
		Pieces.make(name, TalePlaces.spot("cabin", spot), rail, { ghost = true })
	end
	rail.Parent = folder
	folder.Parent = ReplicatedStorage
end

return Aftermath
