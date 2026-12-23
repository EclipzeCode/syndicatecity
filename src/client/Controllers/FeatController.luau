--!strict
-- Feats on screen (server: FeatService): a note when one's done, and the titles players wear, under
-- the names over their heads. (In chat they follow the rank: ChatRankController.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(255, 200, 80)

local FeatController = {}

local function show(other: Player)
	local character = other.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local tag = head:FindFirstChild("TitleTag") :: BillboardGui?
	local title = other:GetAttribute("Title") :: string?
	if not title then
		if tag then
			tag:Destroy()
		end
		return
	end
	if not tag then
		tag = Theme.new("BillboardGui", {
			Name = "TitleTag",
			Size = UDim2.fromOffset(200, 18),
			StudsOffsetWorldSpace = Vector3.new(0, 1.55, 0),
			MaxDistance = 70,
			LightInfluence = 0,
			Parent = head,
		})
		local label = Theme.label({
			Name = "Title",
			Font = Theme.Fonts.Bold,
			TextSize = 13,
			TextColor3 = GOLD,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			Parent = tag,
		})
		Theme.new("UIStroke", { Color = Theme.Colors.Ink, Thickness = 1.5, Parent = label })
	end
	local text = (tag :: BillboardGui):FindFirstChild("Title") :: TextLabel
	text.Text = title
end

function FeatController.init()
	Remotes.event("FeatDone").OnClientEvent:Connect(function(feat: { name: string, reward: string, title: string? })
		HudController.notify("cash", `Feat: {feat.name}`, if feat.title
			then `You can wear "{feat.reward}" now. It's in the Feats app.`
			else `{feat.reward} for your cars. Put it on at a car showroom.`, 7, true)
	end)
	local function watch(other: Player)
		-- (your own name isn't over your head either)
		if other == player then
			return
		end
		other:GetAttributeChangedSignal("Title"):Connect(function()
			show(other)
		end)
		local function onCharacter(character: Model)
			if character:WaitForChild("Head", 10) then
				show(other)
			end
		end
		other.CharacterAdded:Connect(onCharacter)
		if other.Character then
			task.spawn(onCharacter, other.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, other in Players:GetPlayers() do
		watch(other)
	end
end

return FeatController
