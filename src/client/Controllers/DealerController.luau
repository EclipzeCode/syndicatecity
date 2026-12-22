--!strict
-- The panel that opens at Pinehaven Motors (its counter's prompt) and at the back-lot garage next
-- door. The showroom sells cars and paint for clean money; the garage fits the boost and (v0.6)
-- tires and brakes for dirty cash. The server decides everything (DealershipService checks the
-- player is standing there); this only shows what it says.
--
-- v0.6 the same panel opens at the boat and plane offices (parts tagged CraftDealer: the marinas
-- and the airstrip's hangar): buy the boat or plane (rank permitting), repair a wrecked one, and
-- take it out onto the office's own spot.
--
-- v0.10 and at the car kiosk in every parking lot (parts tagged CarKiosk): pick any car you own
-- and it's brought out onto one of the kiosk's bays.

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
local repairCraft = Remotes.func("RepairCraft")
local takeOutCraft = Remotes.func("TakeOutCraft")
local kioskTakeOut = Remotes.func("KioskTakeOut")

local DealerController = {}

type CarView = {
	type: string,
	price: number,
	owned: boolean,
	boost: boolean,
	mods: { [string]: boolean }?,
	shop: string?,
	blurb: string?,
	class: string?,
}
type CraftView = { type: string, price: number, owned: boolean, rankName: string, rankOk: boolean, wrecked: boolean, repairPrice: number }
type DealerView = { shop: string?, cars: { CarView }, craft: { CraftView }, paint: number, paintPrice: number, boostPrice: number, clean: number, dirty: number }

local panel: Frame
local title: TextLabel
local subtitle: TextLabel
local body: Frame
local statusLabel: TextLabel
-- "dealer" (the showroom), "garage" (the mods), "craft" (a boat or plane office) or "kiosk" (a
-- parking lot's car kiosk), or nil while closed
local mode: string? = nil
-- at a boat or plane office: the office part (its VehicleType and Lot)
local office: BasePart? = nil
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
	-- (v0.10 only the cars this showroom sells: Pinehaven Motors, or Joule Exotics' supercars)
	local here = view.shop or Config.Dealership.DefaultShop
	local i = 0
	for _, car in view.cars do
		if (car.shop or Config.Dealership.DefaultShop) ~= here then
			continue
		end
		i += 1
		local r = row(i, if car.blurb then 66 else 52)
		Theme.label({ Text = car.type, Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -120, 0, 18), Parent = r })
		Theme.label({
			Text = if car.price <= 0 then "Free" else `{Theme.money(car.price)} clean`,
			TextSize = 12,
			TextColor3 = C.TextDim,
			Size = UDim2.new(1, -120, 0, 14),
			Position = UDim2.fromOffset(0, 19),
			Parent = r,
		})
		if car.blurb then
			Theme.label({
				Text = car.blurb,
				TextSize = 11,
				TextColor3 = C.TextDim,
				TextWrapped = true,
				Size = UDim2.new(1, -120, 0, 14),
				Position = UDim2.fromOffset(0, 35),
				Parent = r,
			})
		end
		local canBuy = not car.owned and view.clean >= car.price
		local b = button(r, if car.owned then "Owned" elseif view.clean < car.price then "Can't afford" else "Buy", canBuy, UDim2.new(1, 0, 0, 4))
		b.Activated:Connect(function()
			if canBuy then
				attempt(function()
					return buyCar:InvokeServer(car.type)
				end, function()
					HudController.notify("cash", `Bought a {car.type}`, `-{Theme.money(car.price)} clean. Bring it out at any parking lot's car kiosk.`, 6)
				end)
			end
		end)
	end
	local paintRow = row(i + 1, 74)
	Theme.caption(`Paint job · {Theme.money(view.paintPrice)} clean`, { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Parent = paintRow })
	for i, color in Palette.CarColors do
		local chosen = view.paint == i
		local swatch = Theme.new("TextButton", {
			Text = "",
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AutoButtonColor = not chosen,
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.fromOffset((i - 1) * 34, 22),
			Parent = paintRow,
		}, { Theme.corner(14), Theme.stroke(if chosen then 0 else 0.7) })
		if chosen then
			local mark = Theme.new("Frame", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(14, 14),
				Parent = swatch,
			})
			Theme.check(mark, if color.R + color.G + color.B > 2.2 then P.Screen else Color3.new(1, 1, 1))
		end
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

-- What the garage fits, in the order it lists them, and what each does in a line.
local GARAGE_MODS: { { id: string, name: string, blurb: string } } = {
	{
		id = "boost",
		name = "Boost",
		blurb = `B at the wheel: {math.floor(Config.Dealership.Boost.SpeedMultiplier * 100 - 100)}% more top speed for {Config.Dealership.Boost.Seconds}s`,
	},
	{ id = "offroad", name = Config.Dealership.Parts.offroad.Name, blurb = "Much faster on grass and sand, a little slower on the road" },
	{ id = "sports", name = Config.Dealership.Parts.sports.Name, blurb = "Sharper turns and more grip, but bogs down off-road" },
	{ id = "brakes", name = Config.Dealership.Parts.brakes.Name, blurb = "Stops in much less distance" },
	-- v0.10 supercars only (the part's Class)
	{ id = "tune", name = Config.Dealership.Parts.tune.Name, blurb = "More top speed and much harder acceleration" },
	{ id = "aero", name = Config.Dealership.Parts.aero.Name, blurb = "A rear wing: more grip and sharper turns at speed" },
}
local function modPrice(id: string): number
	return if id == "boost" then Config.Dealership.Boost.Price else (Config.Dealership.Parts :: any)[id].Price
end

local function paintGarage(view: DealerView)
	local order = 0
	for _, car in view.cars do
		if not car.owned then
			continue
		end
		local fitted = car.mods or {}
		order += 1
		Theme.label({
			LayoutOrder = order,
			Text = `Your {car.type}`,
			Font = F.Bold,
			TextSize = 15,
			Size = UDim2.new(1, 0, 0, 20),
			Parent = body,
		})
		for _, mod in GARAGE_MODS do
			local only = (Config.Dealership.Parts :: any)[mod.id]
			if only and only.Class and only.Class ~= car.class then
				continue
			end
			order += 1
			local price = modPrice(mod.id)
			local has = fitted[mod.id] == true
			-- new tires replace the other set
			local swap = (mod.id == "offroad" and fitted.sports == true) or (mod.id == "sports" and fitted.offroad == true)
			local r = row(order, 62)
			Theme.label({ Text = mod.name, Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -116, 0, 16), Parent = r })
			Theme.label({
				Text = mod.blurb,
				TextSize = 11,
				TextColor3 = C.TextDim,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, -116, 0, 28),
				Position = UDim2.fromOffset(0, 17),
				Parent = r,
			})
			local canBuy = not has and view.dirty >= price
			local b = button(
				r,
				if has then "Fitted" elseif view.dirty < price then "Can't afford" elseif swap then `Swap · {Theme.money(price)}` else `Fit · {Theme.money(price)}`,
				canBuy,
				UDim2.new(1, 0, 0, 6)
			)
			if has then
				b.TextColor3 = C.Cash
			end
			b.Activated:Connect(function()
				if canBuy then
					attempt(function()
						return buyMod:InvokeServer(car.type, mod.id)
					end, function()
						HudController.notify("cash", `{mod.name} fitted to your {car.type}`, `-{Theme.money(price)} dirty. Your {car.type} has it from now on.`, 6)
					end)
				end
			end)
		end
	end
	if order == 0 then
		Theme.label({
			Text = "You don't own a car they'll work on. Buy one at Pinehaven Motors next door.",
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextWrapped = true,
			Size = UDim2.new(1, 0, 0, 40),
			Parent = body,
		})
	end
end

-- A boat or plane office: the one type it deals in, what it costs, and buy, repair or take out.
local CRAFT_BLURB = {
	Boat = "Fast hull, big hold. Runs on water only: boat contracts pay well over a van.",
	Plane = "Bush plane with a cargo hatch. Plane drops pay the most of any contract.",
}
local function paintCraft(view: DealerView)
	local vehicleType = office and office:GetAttribute("VehicleType")
	local craft: CraftView? = nil
	for _, c in view.craft or {} do
		if c.type == vehicleType then
			craft = c
		end
	end
	if not craft then
		setStatus("Closed", C.Danger)
		return
	end
	local c = craft :: CraftView
	local what = string.lower(c.type)
	local info = row(1, 92)
	Theme.label({ Text = c.type, Font = F.Bold, TextSize = 17, Size = UDim2.new(1, 0, 0, 20), Parent = info })
	Theme.label({
		Text = CRAFT_BLURB[c.type] or "",
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 32),
		Position = UDim2.fromOffset(0, 22),
		Parent = info,
	})
	Theme.label({
		Text = if c.owned then "You own one" else `{Theme.money(c.price)} clean · {c.rankName}s only`,
		TextSize = 12,
		Font = F.Bold,
		TextColor3 = if c.owned then C.Cash elseif c.rankOk then C.Text else C.Danger,
		Size = UDim2.new(1, 0, 0, 14),
		Position = UDim2.fromOffset(0, 60),
		Parent = info,
	})

	local actions = row(2, 44)
	if not c.owned then
		local canBuy = c.rankOk and view.clean >= c.price
		local label = if not c.rankOk then `{c.rankName}s only` elseif view.clean < c.price then "Can't afford" else `Buy · {Theme.money(c.price)}`
		local b = button(actions, label, canBuy, UDim2.new(1, 0, 0, 0))
		b.Size = UDim2.new(1, 0, 0, 28)
		b.Activated:Connect(function()
			if canBuy then
				attempt(function()
					return buyCar:InvokeServer(c.type)
				end, function()
					HudController.notify("cash", `Bought a {what}`, `-{Theme.money(c.price)} clean. Take it out right here whenever you need it.`, 6)
				end)
			end
		end)
	elseif c.wrecked then
		local canRepair = view.clean >= c.repairPrice
		local b = button(actions, if canRepair then `Repair · {Theme.money(c.repairPrice)}` else `Repair costs {Theme.money(c.repairPrice)}`, canRepair, UDim2.new(1, 0, 0, 0))
		b.Size = UDim2.new(1, 0, 0, 28)
		b.Activated:Connect(function()
			if canRepair then
				attempt(function()
					return repairCraft:InvokeServer(c.type)
				end, function()
					HudController.notify("cash", `{c.type} repaired`, `-{Theme.money(c.repairPrice)} clean. It's ready to go out.`, 5)
				end)
			end
		end)
	else
		local b = button(actions, `Take the {what} out`, c.rankOk, UDim2.new(1, 0, 0, 0))
		b.Size = UDim2.new(1, 0, 0, 28)
		b.Activated:Connect(function()
			if c.rankOk then
				attempt(function()
					return takeOutCraft:InvokeServer(c.type)
				end, function()
					DealerController.close()
				end)
			end
		end)
	end
end

-- v0.10 a parking lot's kiosk: the cars you own, each a tap away
local function paintKiosk(view: DealerView)
	local order = 0
	for _, car in view.cars do
		if not car.owned then
			continue
		end
		order += 1
		local r = row(order, 52)
		Theme.label({ Text = car.type, Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -120, 0, 18), Parent = r })
		local fitted = {}
		for _, mod in { "boost", "offroad", "sports", "brakes" } do
			if (car.mods and car.mods[mod]) or (mod == "boost" and car.boost) then
				table.insert(fitted, mod)
			end
		end
		Theme.label({
			Text = if #fitted > 0 then `Fitted: {table.concat(fitted, ", ")}` else "Stock",
			TextSize = 12,
			TextColor3 = C.TextDim,
			Size = UDim2.new(1, -120, 0, 14),
			Position = UDim2.fromOffset(0, 19),
			Parent = r,
		})
		local b = button(r, "Bring it out", true, UDim2.new(1, 0, 0, 4))
		b.Activated:Connect(function()
			attempt(function()
				return kioskTakeOut:InvokeServer(car.type)
			end, function()
				DealerController.close()
			end)
		end)
	end
	if order == 0 then
		Theme.label({ LayoutOrder = 1, Text = "You don't own a car yet. Buy one at Pinehaven Motors.", TextWrapped = true, TextSize = 13, Size = UDim2.new(1, 0, 0, 40), Parent = body })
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
		elseif current == "kiosk" then "Pick a car. It's brought to a bay here."
		else `Clean money {Theme.money(v.clean)}`
	if current == "kiosk" then
		paintKiosk(v)
	elseif current == "garage" then
		paintGarage(v)
	elseif current == "craft" then
		paintCraft(v)
	else
		paintShowroom(v)
	end
end

function DealerController.open(which: string, at: BasePart?)
	mode = which
	office = at
	title.Text = if which == "garage"
		then "Back-lot garage"
		elseif which == "craft" and at then `{(at:GetAttribute("Lot") :: string?) or at.Name} office`
		elseif which == "kiosk" and at then (at:GetAttribute("Lot") :: string?) or "Parking"
		elseif at then (at:GetAttribute("Shop") :: string?) or Config.Dealership.DefaultShop
		else Config.Dealership.DefaultShop
	setStatus("")
	-- (a kiosk lists only the few cars you own)
	panel.Size = UDim2.fromOffset(340, if which == "kiosk" then 250 else 400)
	panel.Visible = true
	task.spawn(refresh)
end

function DealerController.close()
	mode = nil
	office = nil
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
	local close = Theme.closeButton({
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
		if parent and parent:IsA("BasePart") and CollectionService:HasTag(parent, Config.Tags.Dealer) then
			DealerController.open("dealer", parent)
		elseif parent and CollectionService:HasTag(parent, Config.Tags.ChopShop) then
			DealerController.open("garage")
		elseif parent and parent:IsA("BasePart") and CollectionService:HasTag(parent, Config.Tags.CraftDealer) then
			DealerController.open("craft", parent)
		elseif parent and parent:IsA("BasePart") and CollectionService:HasTag(parent, Config.Tags.CarKiosk) then
			DealerController.open("kiosk", parent)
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
				local tag = if mode == "garage"
					then Config.Tags.ChopShop
					elseif mode == "craft" then Config.Tags.CraftDealer
					elseif mode == "kiosk" then Config.Tags.CarKiosk
					else Config.Tags.Dealer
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
