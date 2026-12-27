--!strict
-- What a list-style phone app is made of: a header with a status line, and a scrolling column of
-- cards that's painted afresh from whatever the server says. The Hideouts and Syndicate apps use
-- it; each gives it how to fetch its view and how to paint it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer

local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local AppKit = {}

export type Spec = {
	title: string,
	-- the line under the title when there's nothing to say
	idle: string,
	-- how often it asks the server again while it's open
	seconds: number,
	fetch: () -> any,
	paint: (view: any) -> (),
}

function AppKit.new(spec: Spec)
	local app = {}
	local list: ScrollingFrame
	local statusLabel: TextLabel
	local rows: { GuiObject } = {}
	local busy, refreshing = false, false
	local since = 0
	local statusToken = 0
	-- what a button that needs a second press is waiting on
	local armed: string? = nil

	function app.status(message: string, color: Color3?)
		statusToken += 1
		local token = statusToken
		statusLabel.Text = message
		statusLabel.TextColor3 = color or C.TextDim
		if color then
			task.delay(3.5, function()
				if statusToken == token then
					statusLabel.Text = spec.idle
					statusLabel.TextColor3 = C.TextDim
				end
			end)
		end
	end

	-- A card that grows to fit what's in it, with a caption.
	function app.card(order: number, caption: string?): Frame
		local frame = Theme.new("Frame", {
			LayoutOrder = order,
			BackgroundColor3 = P.Card,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = list,
		}, { Theme.corner(14), Theme.padding(12, 10) })
		Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = frame })
		if caption then
			Theme.caption(caption, { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 0, Parent = frame })
		end
		table.insert(rows, frame)
		return frame
	end

	local function nextOrder(parent: Instance): number
		return #parent:GetChildren()
	end

	function app.text(parent: Instance, value: string, size: number?, color: Color3?, font: Enum.Font?): TextLabel
		return Theme.label({
			Text = value,
			Font = font or F.Body,
			TextSize = size or 12,
			TextColor3 = color or C.Text,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			RichText = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 14),
			LayoutOrder = nextOrder(parent),
			Parent = parent,
		})
	end

	-- A meter from 0 to 1.
	-- something that's theirs already: a line in a box with the green outline
	function app.owned(parent: Instance, value: string): Frame
		local box = Theme.new("Frame", {
			BackgroundColor3 = P.Raised,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = nextOrder(parent),
			Parent = parent,
		}, { Theme.corner(10), Theme.padding(10, 6) })
		Theme.owned(box)
		app.text(box, value, 12)
		return box
	end

	function app.meter(parent: Instance, share: number, color: Color3)
		local _, fill = Theme.bar({ Size = UDim2.new(1, 0, 0, 6), LayoutOrder = nextOrder(parent), Parent = parent }, color)
		fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	end

	function app.button(parent: Instance, label: string, enabled: boolean, onClick: () -> (), quiet: boolean?): TextButton
		local b = Theme.button({
			Text = label,
			TextSize = 13,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = if enabled and not quiet then P.Accent else P.Hairline,
			TextColor3 = if not enabled then C.TextDim elseif quiet then C.Text else P.OnAccent,
			AutoButtonColor = enabled,
			LayoutOrder = nextOrder(parent),
			Parent = parent,
		})
		Theme.new("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), Parent = b })
		b.Activated:Connect(function()
			if enabled and not busy then
				onClick()
			end
		end)
		return b
	end

	-- If `need` (a rank's id) is above the player's: a padlock with the rank it takes and how far off
	-- they are, in place of the button that'd buy it. Returns whether it is.
	function app.locked(parent: Instance, need: string?): boolean
		local rank = player:GetAttribute("Rank")
		if not need or Unlocks.allows(rank, need) then
			return false
		end
		local color = Unlocks.color(need)
		local box = Theme.new("Frame", { Name = "Locked", BackgroundColor3 = P.Raised, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = nextOrder(parent), Parent = parent }, { Theme.corner(10) })
		local holder = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(18, 18), Parent = box })
		Theme.lock(holder, color)
		Theme.label({ Text = `{Unlocks.name(need)} needed`, Font = F.Bold, TextSize = 14, TextColor3 = color, Size = UDim2.new(1, -50, 0, 16), Position = UDim2.fromOffset(42, 5), Parent = box })
		Theme.label({ Text = Unlocks.gap(rank, player:GetAttribute("StreetRep"), need, true), TextSize = 11, TextColor3 = C.TextDim, Size = UDim2.new(1, -50, 0, 14), Position = UDim2.fromOffset(42, 22), Parent = box })
		return true
	end

	-- A button for something that can't be undone: the first press only asks.
	function app.confirm(parent: Instance, id: string, label: string, sure: string, enabled: boolean, onClick: () -> ())
		app.button(parent, if armed == id then sure else label, enabled, function()
			if armed == id then
				armed = nil
				onClick()
				return
			end
			armed = id
			app.repaint()
			task.delay(4, function()
				if armed == id then
					armed = nil
					app.repaint()
				end
			end)
		end, true)
	end

	-- A text box for the player to type in; what's typed is kept across repaints under `id`.
	local typed: { [string]: string } = {}
	function app.input(parent: Instance, id: string, placeholder: string, limit: number): TextBox
		local box = Theme.new("TextBox", {
			Text = typed[id] or "",
			PlaceholderText = placeholder,
			PlaceholderColor3 = C.TextDim,
			Font = F.Body,
			TextSize = 14,
			TextColor3 = C.Text,
			ClearTextOnFocus = false,
			BackgroundColor3 = P.Hairline,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 32),
			LayoutOrder = nextOrder(parent),
			Parent = parent,
		}, { Theme.corner(8) }) :: TextBox
		box:GetPropertyChangedSignal("Text"):Connect(function()
			if #box.Text > limit then
				box.Text = string.sub(box.Text, 1, limit)
			end
			typed[id] = box.Text
		end)
		return box
	end
	function app.typed(id: string): string
		return typed[id] or ""
	end
	function app.clearTyped(id: string)
		typed[id] = nil
	end

	local view: any = nil

	function app.repaint()
		if not view then
			return
		end
		local at = list.CanvasPosition
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		spec.paint(view)
		list.CanvasPosition = at
	end

	-- Whether the player is typing: a repaint would take the box away.
	local function typing(): boolean
		local focused = game:GetService("UserInputService"):GetFocusedTextBox()
		return focused ~= nil and focused:IsDescendantOf(list)
	end

	function app.refresh()
		if refreshing then
			return
		end
		refreshing = true
		since = 0
		local ok, result = pcall(spec.fetch)
		refreshing = false
		if ok and typeof(result) == "table" then
			view = result
			if not typing() then
				app.repaint()
			end
		else
			app.status("No signal. Try again.", C.Danger)
		end
	end

	-- Asks the server for something (`call`) and shows how it went. Returns whether it worked.
	function app.act(doing: string, call: () -> (boolean, string?), done: string?): boolean
		busy = true
		app.status(doing)
		local ok, result, err = pcall(call)
		busy = false
		if ok and result then
			app.status(done or "Done", C.Cash)
		else
			app.status(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
		end
		app.refresh()
		return ok and result == true
	end

	function app.build(page: Frame)
		local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
		Theme.label({ Text = spec.title, Font = F.Bold, TextSize = 24, Size = UDim2.new(1, 0, 0, 28), Parent = header })
		statusLabel = Theme.label({ Text = spec.idle, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })
		list = Theme.new("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -20, 1, -62),
			Position = UDim2.fromOffset(14, 62),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(),
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = C.TextDim,
			Parent = page,
		})
		Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = list })
		Theme.new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = list })
	end

	function app.shown()
		task.spawn(app.refresh)
	end

	function app.update(dt: number)
		since += dt
		if since >= spec.seconds and not busy and not typing() then
			task.spawn(app.refresh)
		end
	end

	return app
end

return AppKit
