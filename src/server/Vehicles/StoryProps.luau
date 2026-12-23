--!strict
-- Things put down for the story (StoryService) and the ducks (DuckService): models from
-- art/blender/story.py when they've been imported, plain ones otherwise.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PropKit = require(script.Parent.PropKit)

local rgb = Color3.fromRGB
local part = PropKit.part

local StoryProps = {}

local MODELS: { [string]: string } = {
	strongbox = "StoryBox",
	parts = "StoryParts",
	case = "StoryCase",
	ledger = "StoryLedger",
	phone = "StoryPhone",
	photo = "StoryPhoto",
	drill = "SideDrill",
}
-- (the small ones sit on a crate, or nobody'd ever see them)
local SMALL = { ledger = true, phone = true, photo = true }
StoryProps.Names = {
	strongbox = "Strongbox",
	parts = "Car parts",
	case = "Case",
	ledger = "Purple ledger",
	phone = "Dropped phone",
	photo = "Photograph",
	drill = "Big drill",
} :: { [string]: string }

local PLAIN: { [string]: (Model) -> () } = {
	StoryBox = function(m)
		part(m, "Body", Vector3.new(2.6, 1.7, 1.8), CFrame.new(0, 0.85, 0), rgb(74, 96, 122))
		part(m, "Trim", Vector3.new(2.8, 0.25, 2), CFrame.new(0, 1.7, 0), rgb(48, 60, 80))
		part(m, "Brass", Vector3.new(0.5, 0.5, 0.2), CFrame.new(0, 1.1, -0.95), rgb(240, 192, 88))
	end,
	StoryParts = function(m)
		part(m, "Wood", Vector3.new(3, 1.6, 2.2), CFrame.new(0, 0.8, 0), rgb(196, 146, 98))
		part(m, "Steel", Vector3.new(1.2, 0.9, 1), CFrame.new(-0.6, 2, 0), rgb(168, 174, 186))
		part(m, "Red", Vector3.new(0.8, 1.3, 0.8), CFrame.new(0.8, 2.1, 0.2), rgb(226, 92, 78))
	end,
	StoryCase = function(m)
		part(m, "Body", Vector3.new(2.6, 1.7, 0.8), CFrame.new(0, 0.95, 0), rgb(92, 62, 132))
		part(m, "Dark", Vector3.new(0.9, 0.3, 0.3), CFrame.new(0, 1.95, 0), rgb(40, 38, 50))
	end,
	StoryLedger = function(m)
		part(m, "Cover", Vector3.new(1.1, 0.3, 1.5), CFrame.new(0, 0.15, 0), rgb(118, 78, 168))
	end,
	StoryPhone = function(m)
		part(m, "Dark", Vector3.new(0.6, 0.16, 1.1), CFrame.new(0, 0.08, 0), rgb(40, 40, 50))
	end,
	StoryPhoto = function(m)
		part(m, "Frame", Vector3.new(1.5, 1.2, 0.16), CFrame.new(0, 0.6, 0) * CFrame.Angles(math.rad(-12), 0, 0), rgb(240, 196, 92))
	end,
	SideDrill = function(m)
		part(m, "Body", Vector3.new(1.6, 1.4, 2.2), CFrame.new(0, 1, 0), rgb(240, 176, 72))
		part(m, "Steel", Vector3.new(2, 0.5, 0.5), CFrame.new(0, 1, -2) * CFrame.Angles(0, math.rad(90), 0), rgb(168, 174, 186), Enum.PartType.Cylinder)
		part(m, "Dark", Vector3.new(2, 0.3, 2.4), CFrame.new(0, 0.15, 0), rgb(46, 46, 56))
	end,
	StoryDuck = function(m)
		local yellow, orange, dark = rgb(255, 208, 58), rgb(244, 132, 44), rgb(34, 34, 42)
		part(m, "Body", Vector3.new(1.5, 1.1, 1.9), CFrame.new(0, 0.55, 0.1), yellow, Enum.PartType.Block)
		part(m, "Head", Vector3.new(1.05, 1.05, 1.05), CFrame.new(0, 1.5, -0.45), yellow, Enum.PartType.Ball)
		part(m, "Beak", Vector3.new(0.5, 0.18, 0.4), CFrame.new(0, 1.36, -1.08), orange)
		part(m, "Shades", Vector3.new(1, 0.28, 0.16), CFrame.new(0, 1.64, -0.93), dark)
	end,
}

local function put(parent: Instance, name: string, at: CFrame): Model
	return PropKit.put(parent, name, at, nil, function(model)
		PLAIN[name](model)
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				p.CFrame = at * p.CFrame
			end
		end
	end)
end

-- One of the things to fetch, with its foot at `at`. Returns it and where its prompt goes.
function StoryProps.item(parent: Instance, item: string, at: CFrame): (Model, Attachment)
	local base = at
	local holder = Instance.new("Model")
	holder.Name = "StoryItem"
	holder.Parent = parent
	if SMALL[item] then
		part(holder, "Crate", Vector3.new(2.4, 2.2, 2.4), at * CFrame.new(0, 1.1, 0), rgb(190, 140, 94), nil, Enum.Material.Wood)
		part(holder, "Lid", Vector3.new(2.6, 0.2, 2.6), at * CFrame.new(0, 2.3, 0), rgb(150, 106, 70), nil, Enum.Material.Wood)
		base = at * CFrame.new(0, 2.4, 0)
	end
	put(holder, MODELS[item], base)
	for _, p in holder:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanTouch = false, false
		end
	end
	local anchor = PropKit.hidden(holder, "Handle", Vector3.new(0.4, 0.4, 0.4), base * CFrame.new(0, 1, 0))
	local point = Instance.new("Attachment")
	point.Parent = anchor
	return holder, point
end

-- The duck clients copy (ReplicatedStorage.LuckyDuck).
function StoryProps.publishDuck()
	local duck = put(ReplicatedStorage, "StoryDuck", CFrame.new())
	duck.Name = "LuckyDuck"
	for _, p in duck:GetChildren() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		end
	end
	local anchor = PropKit.hidden(duck, "Middle", Vector3.new(0.2, 0.2, 0.2), CFrame.new())
	duck.PrimaryPart = anchor
	return duck
end

return StoryProps
