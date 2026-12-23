--!strict
-- Under the phone's current-job card: asking someone close by along on the job, or who the player is
-- riding with and a way to end it, for all of them and between jobs too. A host with a crew can ask
-- more, up to what the job has room for (server: PartnerService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local CFG = Config.Partners
local MOST_LISTED = 4

local PartnerRow = {}

local player = Players.LocalPlayer
local row: Frame
local main: TextButton
local more: TextButton
local hint: TextLabel
local names: { TextButton } = {}
local own = false
local riding = false
local listing = false

local function say(text: string?)
	hint.Visible = text ~= nil
	hint.Text = text or ""
end

local function clearNames()
	listing = false
	for _, button in names do
		button:Destroy()
	end
	table.clear(names)
end

local function refresh()
	local partner = player:GetAttribute("Partner")
	-- (riding along on a job, the job's card has the button to leave it)
	row.Visible = CFG.Enabled and not riding and (own or partner ~= nil)
	clearNames()
	say(nil)
	main.Text = if partner then `With {partner} · tap to split up` else "Bring someone along"
	-- (the host, on their own job: room for more is the server's call)
	more.Visible = own and partner ~= nil
end

local function rootOf(who: Player): BasePart?
	local root = who.Character and who.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The players close enough to ask, nearest first.
local function closeBy(): { Player }
	local mine = rootOf(player)
	local found: { { who: Player, distance: number } } = {}
	for _, who in Players:GetPlayers() do
		local root = rootOf(who)
		-- (not anyone already riding with them)
		if who ~= player and mine and root and who:GetAttribute("PartnerId") ~= player.UserId then
			local distance = (root.Position - mine.Position).Magnitude
			if distance <= CFG.InviteDistance then
				table.insert(found, { who = who, distance = distance })
			end
		end
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)
	local out = {}
	for i = 1, math.min(MOST_LISTED, #found) do
		out[i] = found[i].who
	end
	return out
end

local function button(name: string, text: string, order: number): TextButton
	return Theme.new("TextButton", {
		Name = name,
		Text = text,
		Font = F.Bold,
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = C.Accent,
		BackgroundColor3 = C.Accent,
		BackgroundTransparency = 0.85,
		AutoButtonColor = true,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = order,
		Parent = row,
	}, { Theme.corner(9) })
end

local function ask(who: Player)
	clearNames()
	say(`Asking {who.DisplayName}…`)
	local ok, sent, err = pcall(function()
		return Remotes.func("InvitePartner"):InvokeServer(who.UserId)
	end)
	say(if not ok then "No signal. Try again." elseif sent then `Waiting for {who.DisplayName}…` else `{err or "Couldn't ask them"}.`)
end

-- Builds it into the Contracts page's column, at `order` in its layout.
function PartnerRow.build(parent: Instance, order: number)
	row = Theme.new("Frame", {
		Name = "Partner",
		Visible = false,
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -8, 0, 0),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5), Parent = row })
	main = button("Ask", "", 1)
	more = button("More", "Bring someone else", 2)
	more.Visible = false
	hint = Theme.label({
		Name = "Hint",
		Visible = false,
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 3,
		Parent = row,
	})
	local function list()
		if listing then
			clearNames()
			say(nil)
			return
		end
		local found = closeBy()
		if #found == 0 then
			say("Nobody's close enough. Stand next to them, or have them get in your car.")
			return
		end
		say(nil)
		listing = true
		for i, who in found do
			local pick = button("Pick", who.DisplayName, 3 + i)
			pick.Activated:Connect(function()
				ask(who)
			end)
			table.insert(names, pick)
		end
	end
	main.Activated:Connect(function()
		if player:GetAttribute("Partner") then
			pcall(function()
				Remotes.func("LeavePartner"):InvokeServer()
			end)
			return
		end
		list()
	end)
	more.Activated:Connect(list)
	player:GetAttributeChangedSignal("Partner"):Connect(refresh)
	refresh()
end

-- Whether the job on the card is the player's own, or one they're riding along on (neither: none).
function PartnerRow.setOwn(isOwn: boolean, isRiding: boolean)
	if isOwn ~= own or isRiding ~= riding then
		own, riding = isOwn, isRiding
		refresh()
	end
end

return PartnerRow
