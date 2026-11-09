--!strict
-- The panel that opens at Pinehaven Motors (its counter's prompt) and at the back-lot garage next
-- door. The showroom sells cars and paint for clean money; the garage fits the boost mod for
-- dirty cash. The server decides everything (DealershipService checks the player is standing
-- there); this only shows what it says.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local getDealer = Remotes.func("GetDealer")
local buyCar = Remotes.func("BuyCar")
local buyPaint = Remotes.func("BuyPaint")
local buyMod = Remotes.func("BuyMod")

local DealerController = {}

type CarView = { type: string, price: number, owned: boolean, boost: boolean }
type DealerView = { cars: { CarView }, paint: number, paintPrice: number, boostPrice: number, clean: number, dirty: number }

local panel: Frame
local title: TextLabel
local subtitle: TextLabel
local body: Frame
local statusLabel: TextLabel
-- "dealer" (the showroom) or "garage" (the mods), or nil while closed
local mode: string? = nil
local busy = false

local function setStatus(text: string, color: Color3?)
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.TextDim
end

local function clear()
	for _, child in body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function button(parent: Instance, text: string, enabled: boolean, position: UDim2): TextButton
	return Theme.button({
		Text = text,
		TextSize = 12,
		Size = UDim2.fromOffset(110, 28),
		Position = position,
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = if enabled then P.Accent else P.Hairline,
		TextColor3 = if enabled then P.OnAccent else C.TextDim,
		AutoButtonColor = enabled,
		Parent = parent,
	})
end

local function row(order: number, height: number): Frame
	return Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height),
		Parent = body,
	}, { Theme.corner(12), Theme.padding(12, 8) })
end

local refresh: () -> ()

-- Runs a purchase on the server and reports how it went.
local function attempt(call: () -> (boolean, string?), success: () -> ())
	if busy then
		return
	end
	busy = true
	setStatus("…")
	local ok, result, err = pcall(call)
	busy = false
	if ok and result then
		success()
		setStatus("Done", C.Cash)
	else
		setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
end

local function paintShowroom(view: DealerView)
	for i, car in view.cars do
		local r = row(i, 52)
		Theme.label({ Text = car.type, Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -120, 0, 18), Parent = r })
		Theme.label({
			Text = if car.price <= 0 then "Free" else `{Theme.money(car.price)} clean`,
			TextSize = 12,
			TextColor3 = C.TextDim,
			Size = UDim2.new(1, -120, 0, 14),
			Position = UDim2.fromOffset(0, 19),
			Parent = r,
		})
		local canBuy = not car.owned and view.clean >= car.price
		local b = button(r, if car.owned then "Owned" elseif view.clean < car.price then "Can't afford" else "Buy", canBuy, UDim2.new(1, 0, 0, 4))
		b.Activated:Connect(function()
			if canBuy then
				attempt(function()
					return buyCar:InvokeServer(car.type)
				end, function()
					HudController.notify("cash", `Bought a {car.type}`, `-{Theme.money(car.price)} clean. Take it from the pads outside or the motel.`, 6)
				end)
			end
		end)
	end
	local paintRow = row(#view.cars + 1, 74)
	Theme.caption(`Paint job · {Theme.money(view.paintPrice)} clean`, { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Parent = paintRow })
	for i, color in Palette.CarColors do
		local chosen = view.paint == i
		local swatch = Theme.new("TextButton", {
			Text = if chosen then "✓" else "",
			Font = F.Heavy,
			TextSize = 14,
			TextColor3 = if color.R + color.G + color.B > 2.2 then P.Screen else Color3.new(1, 1, 1),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AutoButtonColor = not chosen,
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.fromOffset((i - 1) * 34, 22),
			Parent = paintRow,
		}, { Theme.corner(14), Theme.stroke(if chosen then 0 else 0.7) })
		swatch.Activated:Connect(function()
			if chosen then
				return
			end
			if view.clean < view.paintPrice then
				setStatus(`Paint costs {Theme.money(view.paintPrice)} clean`, C.Danger)
				return
			end
			attempt(function()
				return buyPaint:InvokeServer(i)
			end, function()
				HudController.notify("cash", "New paint", `-{Theme.money(view.paintPrice)} clean. Your next car comes in it.`, 5)
			end)
		end)
	end
end

local function paintGarage(view: DealerView)
	local B = Config.Dealership.Boost
	local info = row(1, 58)
	Theme.label({
		Text = `Boost: B at the wheel for {B.Seconds}s at {math.floor(B.SpeedMultiplier * 100 - 100)}% more top speed. Burns {B.FuelPerUse}% of the tank a go.`,
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromScale(1, 1),
		Parent = info,
	})
	local order = 1
	for _, car in view.cars do
		if not car.owned then
			continue
		end
		order += 1
		local r = row(order, 52)
		Theme.label({ Text = car.type, Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -120, 0, 18), Parent = r })
		Theme.label({
			Text = if car.boost then "Boost fitted" else `{Theme.money(view.boostPrice)} dirty`,
			TextSize = 12,
			TextColor3 = if car.boost then C.Cash else C.TextDim,
			Size = UDim2.new(1, -120, 0, 14),
			Position = UDim2.fromOffset(0, 19),
			Parent = r,
		})
		local canBuy = not car.boost and view.dirty >= view.boostPrice
		local b = button(r, if car.boost then "Fitted" elseif view.dirty < view.boostPrice then "Can't afford" else "Fit boost", canBuy, UDim2.new(1, 0, 0, 4))
		b.Activated:Connect(function()
			if canBuy then
				attempt(function()
					return buyMod:InvokeServer(car.type, "boost")
				end, function()
					HudController.notify("cash", `Boost fitted to your {car.type}`, `-{Theme.money(view.boostPrice)} dirty. Your next {car.type} has it.`, 6)
				end)
			end
		end)
	end
end

refresh = function()
	local current = mode
	if not current then
		return
	end
	local ok, view = pcall(function()
		return getDealer:InvokeServer()
	end)
	if mode ~= current then
		return
	end
	clear()
	if not ok or typeof(view) ~= "table" then
		setStatus("No signal. Try again.", C.Danger)
		return
	end
	local v = view :: any
	subtitle.Text = if current == "garage"
		then `Dirty cash {Theme.money(v.dirty)} · no questions asked`
		else `Clean money {Theme.money(v.clean)}`
	if current == "garage" then
		paintGarage(v)
	else
		paintShowroom(v)
	end
end

function DealerController.open(which: string)
	mode = which
	title.Text = if which == "garage" then "Back-lot garage" else "Pinehaven Motors"
	setStatus("")
	panel.Visible = true
	task.spawn(refresh)
end

function DealerController.close()
	mode = nil
	panel.Visible = false
end

function DealerController.init()
	local gui = Theme.new("ScreenGui", {
		Name = "Dealer",
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	panel = Theme.panel({
		Name = "Panel",
		Visible = false,
		Size = UDim2.fromOffset(340, 400),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = gui,
	})
	Theme.padding(16).Parent = panel
	title = Theme.label({ Font = F.Bold, TextSize = 22, Size = UDim2.new(1, -40, 0, 26), Parent = panel })
	subtitle = Theme.label({ TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -40, 0, 16), Position = UDim2.fromOffset(0, 28), Parent = panel })
	local close = Theme.button({
		Text = "✕",
		TextSize = 16,
		Size = UDim2.fromOffset(30, 30),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = panel,
	})
	close.Activated:Connect(DealerController.close)
	body = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -76),
		Position = UDim2.fromOffset(0, 54),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 3,
		Parent = panel,
	})
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = body })
	statusLabel = Theme.label({ TextSize = 12, Size = UDim2.new(1, 0, 0, 16), AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Parent = panel })

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local parent = prompt.Parent
		if parent and CollectionService:HasTag(parent, Config.Tags.Dealer) then
			DealerController.open("dealer")
		elseif parent and CollectionService:HasTag(parent, Config.Tags.ChopShop) then
			DealerController.open("garage")
		end
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.Escape and mode then
			DealerController.close()
		end
	end)
	-- walking away closes it
	task.spawn(function()
		while true do
			task.wait(0.5)
			if mode then
				local character = player.Character
				local tag = if mode == "garage" then Config.Tags.ChopShop else Config.Tags.Dealer
				local near = false
				for _, part in CollectionService:GetTagged(tag) do
					if character and part:IsA("BasePart") and (part.Position - character:GetPivot().Position).Magnitude <= Config.Dealership.Reach + 6 then
						near = true
					end
				end
				if not near then
					DealerController.close()
				end
			end
		end
	end)
end

return DealerController
