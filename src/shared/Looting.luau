--!strict
-- How robbing or looting something looks: which moves go with which prompt. LootService (server) and
-- LootController (client) both ask, so the looter sees it at once and everyone else right after.

local Looting = {}

-- smash: break the glass and grab    cut: a knife round a frame     sweep: armfuls into the bag
-- dial: an ear to a safe             drill: a drill, with sparks    wires: at a panel with pliers
-- pry: a crowbar                     grab: pick something up        reach: hands on it, nothing taken
export type Style = "smash" | "cut" | "sweep" | "dial" | "drill" | "wires" | "pry" | "grab" | "reach" | "dig"

local SPOTS: { [string]: Style } = {
	display = "smash",
	painting = "cut",
	jewelbox = "sweep",
	cash = "sweep",
	deposit = "drill",
	safe = "dial",
	vault = "sweep",
}

local PROMPTS: { [string]: Style } = {
	CutPrompt = "wires",
	OpenStash = "pry",
	GrabPrompt = "grab",
	TakePrompt = "grab",
	SwitchPrompt = "wires",
	TakeLoad = "grab",
	TakeCargo = "grab",
	StashPut = "reach",
	StashTake = "grab",
	StoryItem = "grab",
	TaleTake = "grab",
	TaleLook = "reach",
	TrainOpen = "pry",
	Break = "pry",
	DrillSpot = "drill",
	Dig = "dig",
	Plant = "wires",
}

-- the ones worth something, so there's something to see going in the bag
local TAKEN: { [string]: boolean } = {
	RobPrompt = true,
	OpenStash = true,
	Break = true,
}

function Looting.styleOf(prompt: ProximityPrompt): Style?
	local name = prompt.Name
	if name == "RobPrompt" then
		local kind = prompt.Parent and prompt.Parent:GetAttribute("Kind")
		return if typeof(kind) == "string" then SPOTS[kind] or "sweep" else "sweep"
	elseif string.match(name, "^Bag%d") then
		return "grab"
	elseif string.match(name, "^Lock%d") then
		return "reach"
	end
	return PROMPTS[name]
end

function Looting.pays(prompt: ProximityPrompt): boolean
	return TAKEN[prompt.Name] == true or string.match(prompt.Name, "^Bag%d") ~= nil
end

-- Where the prompt's at.
function Looting.placeOf(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if parent and parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent and parent:IsA("PVInstance") then
		return parent:GetPivot().Position
	end
	return nil
end

return Looting
