--!strict
-- The Bank app's wire transfer: clean money from your account to someone else's in the server, from
-- anywhere. Pick who, type how much, and tap Send twice. The server decides (BankService.wire),
-- and there's a daily cap on sending and a lower one on receiving, by rank.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone
local BANK = Config.Bank

local wire = Remotes.func("Wire")
local player = Players.LocalPlayer

local WireCard = {}

export type Caps = { sendCap: number, sendLeft: number, receiveCap: number, receiveLeft: number, resetsIn: number }

local caps: Caps? = nil
local repaint: (() -> ())? = nil

-- What's left of today's caps (BankView.wires).
function WireCard.update(now: Caps)
	caps = now
	if repaint then
		repaint()
	end
end

-- Builds it into `list` at `order`; `say` shows a line in the app's header, and `sent` is called
-- after a try, to get the caps again.
function WireCard.build(list: Instance, order: number, say: (text: string, color: Color3?) -> (), sent: () -> ())
	local card = Theme.new("Frame", {
		Name = "Wire",
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = card })

	local people = Theme.new("Frame", { LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = people })

	local box = Theme.new("TextBox", {
		Name = "Amount",
		Text = "",
		PlaceholderText = "Amount",
		PlaceholderColor3 = C.TextDim,
		Font = F.Body,
		TextSize = 14,
		TextColor3 = C.Text,
		ClearTextOnFocus = false,
		BackgroundColor3 = P.Hairline,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 32),
		LayoutOrder = 2,
		Parent = card,
	}, { Theme.corner(8) }) :: TextBox
	local send = Theme.button({ Name = "Send", TextSize = 13, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 3, Parent = card })
	local hint = Theme.label({
		Name = "Caps",
		Text = "",
		TextSize = 11,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 4,
		Parent = card,
	}) :: TextLabel

	local chosen: Player? = nil
	local asking, busy = false, false
	local asked = 0

	local function amount(): number?
		-- ("$1,500" is fine too)
		local digits = string.gsub(box.Text, "[$,%s]", "")
		return if string.match(digits, "^%d+$") then tonumber(digits) else nil
	end

	local function paintSend()
		local to, value = chosen, amount()
		local clean = (player:GetAttribute("CleanCash") :: number?) or 0
		local left = math.min(BANK.MaxWire, if caps then caps.sendLeft else BANK.MaxWire)
		local ready = to ~= nil and value ~= nil and value >= BANK.MinWire and value <= left and value <= clean and not busy
		send.Text = if busy
			then "Sending…"
			elseif left < BANK.MinWire then "That's all you can send today"
			elseif not to then "Pick who it's for"
			elseif not value then "Type an amount"
			elseif value < BANK.MinWire then `At least {Theme.money(BANK.MinWire)}`
			elseif value > left then `{Theme.money(left)} at most today`
			elseif value > clean then "Not enough in the bank"
			elseif asking then "Sure? Tap again to send"
			else `Send {Theme.money(value)} to {to.DisplayName}`
		send.BackgroundColor3 = if not ready then P.Hairline elseif asking then C.Danger else P.Accent
		send.TextColor3 = if ready then P.OnAccent else C.TextDim
		send.AutoButtonColor, send.Active = ready, ready
		return ready
	end

	-- anything changing takes back the first tap
	local function changed()
		asking = false
		paintSend()
	end

	local paintPeople: () -> ()
	local function pick(who: Player?)
		chosen = who
		paintPeople()
		changed()
	end
	paintPeople = function()
		for _, child in people:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local function row(text: string, accent: boolean, onClick: (() -> ())?)
			local b = Theme.button({
				Text = text,
				TextSize = 13,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.new(1, 0, 0, 28),
				BackgroundColor3 = P.Hairline,
				TextColor3 = if accent then C.Text else C.TextDim,
				AutoButtonColor = onClick ~= nil,
				LayoutOrder = #people:GetChildren(),
				Parent = people,
			})
			if onClick then
				b.Activated:Connect(onClick)
			end
		end
		local function named(p: Player): string
			return if p.DisplayName == p.Name then p.Name else `{p.DisplayName} (@{p.Name})`
		end
		if chosen then
			row(`To {named(chosen)} · change`, true, function()
				pick(nil)
			end)
			return
		end
		local others = {}
		for _, p in Players:GetPlayers() do
			if p ~= player then
				table.insert(others, p)
			end
		end
		table.sort(others, function(a, b)
			return string.lower(a.DisplayName) < string.lower(b.DisplayName)
		end)
		for _, p in others do
			row(named(p), true, function()
				pick(p)
			end)
		end
		if #others == 0 then
			row("Nobody else is in this server", false)
		end
	end

	Players.PlayerAdded:Connect(function()
		if not chosen then
			paintPeople()
		end
	end)
	Players.PlayerRemoving:Connect(function(gone)
		-- (they're still in the list while this runs)
		task.defer(function()
			if chosen == gone then
				pick(nil)
			elseif not chosen then
				paintPeople()
			end
		end)
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if #box.Text > 12 then
			box.Text = string.sub(box.Text, 1, 12)
		end
		changed()
	end)
	player:GetAttributeChangedSignal("CleanCash"):Connect(paintSend)

	send.Activated:Connect(function()
		local to, value = chosen, amount()
		if not paintSend() or not to or not value then
			return
		end
		if not asking then
			asking = true
			asked += 1
			local mine = asked
			paintSend()
			task.delay(4, function()
				if asking and asked == mine then
					changed()
				end
			end)
			return
		end
		asking, busy = false, true
		paintSend()
		local ok, result, err = pcall(function()
			return wire:InvokeServer(to.UserId, value)
		end)
		busy = false
		if ok and result then
			box.Text = ""
			say(`Sent {Theme.money(value)} to {to.DisplayName}`, C.Cash)
		else
			say(if ok then (if typeof(err) == "string" then err else "Didn't go through") else "No signal. Try again.", C.Danger)
		end
		paintSend()
		sent()
	end)

	repaint = function()
		if caps then
			local hours = math.ceil(caps.resetsIn / 3600)
			hint.Text = `Left today: send {Theme.money(caps.sendLeft)} of {Theme.money(caps.sendCap)}, receive {Theme.money(caps.receiveLeft)} of {Theme.money(caps.receiveCap)}. Resets in {hours}h, and goes up with your rank. A wire can't be taken back.`
		end
		paintSend()
	end

	paintPeople()
	repaint()
end

return WireCard
