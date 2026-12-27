--!strict
-- The phone's Market app: the black market's items with their current prices (they drift up as
-- people buy and with your heat), what you own, and Buy / Use buttons. Buying places an order
-- you collect in person from a vendor; orders waiting to be picked up are listed at the top,
-- with directions on the GPS. Under the items, the fence,
-- which buys the stolen goods some jobs pay with. The server decides
-- everything (server: MarketService); this only shows what it says and asks it to act.
-- PhoneController builds it into a page, calls shown() when the app opens and update() while
-- it's showing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local HudController = require(script.Parent.Parent.Controllers.HudController)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone

local getMarket = Remotes.func("GetMarket")
local buyItem = Remotes.func("BuyItem")
local useItem = Remotes.func("UseItem")
local getGuns = Remotes.func("GetGuns")
local carryGun = Remotes.func("CarryGun")
local sellGoods = Remotes.func("SellGoods")

local MarketApp = {}

-- how often an open Market re-reads prices (they move with heat and other players' buying)
local REFRESH_SECONDS = 3
local KIND_TEXT = { keep = "KEEP", use = "SINGLE USE", upgrade = "CAR UPGRADE", gear = "GEAR" }

type ItemView = {
	id: string,
	name: string,
	blurb: string,
	kind: string,
	icon: string,
	color: Color3,
	price: number,
	basePrice: number,
	owned: number,
	ordered: number,
	maxOwned: number,
	needsRank: string?,
}

type OrderView = { item: string, name: string, count: number, vendor: string, position: Vector3? }
type VendorView = { name: string, position: Vector3, rumor: string, history: string, nearest: boolean }

-- v0.4 vendor trust: who the next order goes to (nil: the nearest), and their rows
local chosenVendor: string? = nil
local vendorRows: { Frame } = {}
local vendorsHeader: Frame

type GoodsView = {
	id: string,
	name: string,
	icon: string,
	color: Color3,
	variant: string,
	count: number,
	offer: number,
}

type Card = {
	frame: Frame,
	price: TextLabel,
	markup: TextLabel,
	owned: TextLabel,
	buy: TextButton,
	use: TextButton,
	item: ItemView,
}

local list: ScrollingFrame
local cashLabel: TextLabel
local statusLabel: TextLabel
local cards: { [string]: Card } = {}
-- the fence section: its heading, the empty-state line and one row per kind of goods
local fenceHeader: Frame
local fenceEmpty: TextLabel
local fenceRows: { [string]: Frame } = {}
-- the orders section: heading and one row per order waiting with a vendor
local ordersHeader: Frame
local orderRows: { Frame } = {}
local selling = false
local busy = false
local sinceRefresh = 0
local statusToken = 0

local function setStatus(text: string, color: Color3?)
	statusToken += 1
	local token = statusToken
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.TextDim
	if color then
		task.delay(3, function()
			if statusToken == token then
				statusLabel.Text = "Prices rise with your heat"
				statusLabel.TextColor3 = C.TextDim
			end
		end)
	end
end

local function disguiseLeft(): number
	local untilTime = player:GetAttribute("DisguiseUntil")
	if typeof(untilTime) ~= "number" then
		return 0
	end
	return math.max(0, untilTime - workspace:GetServerTimeNow())
end

local function cash(): number
	return (player:GetAttribute("DirtyCash") :: number?) or 0
end

-- Buttons and labels from the card's last known item state.
local function paint(card: Card)
	local item = card.item
	card.price.Text = Theme.money(item.price)
	-- (theirs, and there's only the one to have: its price in green says so)
	local got = item.maxOwned == 1 and item.owned > 0
	card.price.TextColor3 = if got then C.Cash else C.Text
	Theme.owned(card.frame, item.owned > 0)
	local markup = math.floor((item.price / item.basePrice - 1) * 100 + 0.5)
	card.markup.Text = if markup > 0 then `+{markup}%` else ""

	local ordered = item.ordered or 0
	local maxed = item.owned + ordered >= item.maxOwned
	local affordable = cash() >= item.price
	if ordered > 0 and item.owned == 0 then
		card.owned.Text = `On order ×{ordered}`
		card.owned.TextColor3 = P.Accent
	elseif item.kind == "use" then
		local left = if item.id == "disguise" then disguiseLeft() else 0
		if left > 0 then
			card.owned.Text = string.format("Active · %d:%02d", left // 60, left % 60)
			card.owned.TextColor3 = item.color
		else
			card.owned.Text = `{item.owned} of {item.maxOwned}`
			card.owned.TextColor3 = if item.owned > 0 then C.Text else C.TextDim
		end
	elseif item.kind == "gear" and item.owned > 0 then
		card.owned.Text = if item.maxOwned > 1 then `{item.owned}/{item.maxOwned} in your backpack` else "In your backpack"
		card.owned.TextColor3 = C.Cash
	elseif item.kind == "gadget" then
		card.owned.Text = `{item.owned} of {item.maxOwned}`
		card.owned.TextColor3 = if item.owned > 0 then C.Cash else C.TextDim
	elseif item.owned > 0 then
		card.owned.Text = if item.kind == "upgrade" then "Fitted to your car" else "Always on"
		card.owned.TextColor3 = C.Cash
	else
		card.owned.Text = ""
		card.owned.TextColor3 = C.TextDim
	end

	if item.needsRank and item.owned == 0 then
		card.owned.Text = `{item.needsRank} needed`
		for _, rank in Config.Progression.Ranks do
			if rank.Name == item.needsRank then
				card.owned.TextColor3 = rank.Color
			end
		end
	end
	local canBuy = not maxed and affordable and not busy and not item.needsRank
	card.buy.Visible = not got
	card.buy.Text = if item.needsRank then "Locked" elseif maxed then "Full" elseif not affordable then "Can't afford" else "Buy"
	card.buy.BackgroundColor3 = if canBuy then P.Accent else P.Hairline
	card.buy.TextColor3 = if canBuy then P.OnAccent else C.TextDim
	card.buy.AutoButtonColor = canBuy
	card.buy.Active = canBuy

	card.use.Visible = item.kind == "use"
	-- without a Use button the owned line can run up to Buy
	card.owned.Size = UDim2.new(1, if card.use.Visible then -128 else -68, 0, 26)
	local canUse = item.owned > 0 and not busy
	card.use.BackgroundColor3 = if canUse then P.Raised else P.Card
	card.use.TextColor3 = if canUse then C.Text else C.TextDim
	card.use.AutoButtonColor = canUse
	card.use.Active = canUse
end

local refresh: () -> ()

local function act(card: Card, action: "buy" | "use")
	if busy then
		return
	end
	local item = card.item
	if action == "buy" and (item.needsRank or item.owned + (item.ordered or 0) >= item.maxOwned or cash() < item.price) then
		return
	end
	if action == "use" and item.owned < 1 then
		return
	end
	busy = true
	for _, other in cards do
		paint(other)
	end
	setStatus(if action == "buy" then "Buying…" else "Using…")
	local ok, result, err = pcall(function()
		if action == "buy" then
			return buyItem:InvokeServer(item.id, 1, item.price, chosenVendor)
		end
		return useItem:InvokeServer(item.id)
	end)
	busy = false
	if ok and result then
		if action == "buy" then
			local vendor = if typeof(err) == "string" then err else "a vendor"
			HudController.notify("cash", `Ordered {item.name}`, `-{Theme.money(item.price)} · pick it up at {vendor}`, 5)
		elseif item.id == "plates" then
			HudController.notify("police", "Plates swapped", "Your heat is gone. Drive clean.", 4)
		elseif item.id == "disguise" then
			HudController.notify("info", "Disguise on", item.blurb, 4)
		elseif item.id == "jerrycan" then
			HudController.notify("danger", "Car torched", "The evidence on it is gone. Get away from the fire.", 5)
		elseif item.id == "vest" then
			HudController.notify("info", "Vest on", item.blurb, 4)
		elseif item.id == "burner" then
			HudController.notify("info", "New burner", "Your old number is dead. Witnesses and contacts lose the trail.", 5)
		end
		setStatus("Done", C.Cash)
	else
		setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
end

local function makeCard(item: ItemView, order: number): Card
	local frame = Theme.new("Frame", {
		Name = item.id,
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 112),
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })

	local chip = Theme.new("Frame", {
		BackgroundColor3 = item.color,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(30, 30),
		Parent = frame,
	}, { Theme.corner(8) })
	Theme.label({
		Text = item.icon,
		Font = F.Heavy,
		TextSize = 17,
		TextColor3 = item.color,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = chip,
	})
	local nameLabel = Theme.label({
		Text = item.name,
		Font = F.Bold,
		-- long names shrink to fit beside the price
		TextScaled = true,
		Size = UDim2.new(1, -108, 0, 17),
		Position = UDim2.fromOffset(38, 0),
		Parent = frame,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 15, Parent = nameLabel })
	Theme.caption(KIND_TEXT[item.kind] or "", {
		TextSize = 10,
		Size = UDim2.new(1, -118, 0, 12),
		Position = UDim2.fromOffset(38, 18),
		Parent = frame,
	})
	local price = Theme.label({
		Font = F.Bold,
		TextSize = 17,
		TextColor3 = C.Cash,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 76, 0, 18),
		Position = UDim2.new(1, -76, 0, 0),
		Parent = frame,
	})
	local markup = Theme.label({
		TextSize = 11,
		Font = F.Bold,
		TextColor3 = C.HeatLow,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 76, 0, 12),
		Position = UDim2.new(1, -76, 0, 18),
		Parent = frame,
	})
	Theme.label({
		Text = item.blurb,
		TextSize = 12,
		TextColor3 = C.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 36),
		Parent = frame,
	})
	local owned = Theme.label({
		TextSize = 12,
		Font = F.Bold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -128, 0, 26),
		Position = UDim2.fromOffset(0, 66),
		Parent = frame,
	})
	local buy = Theme.button({
		Text = "Buy",
		TextSize = 13,
		Size = UDim2.fromOffset(62, 26),
		Position = UDim2.new(1, -62, 0, 66),
		Parent = frame,
	})
	local use = Theme.button({
		Text = "Use",
		TextSize = 13,
		Size = UDim2.fromOffset(56, 26),
		Position = UDim2.new(1, -124, 0, 66),
		Parent = frame,
	})
	Theme.stroke(0.8).Parent = use

	local card: Card = { frame = frame, price = price, markup = markup, owned = owned, buy = buy, use = use, item = item }
	buy.Activated:Connect(function()
		act(card, "buy")
	end)
	use.Activated:Connect(function()
		act(card, "use")
	end)
	return card
end

-- A fence row: the goods, how many, the offer, and Sell all.
local function fenceRow(goods: GoodsView, order: number): Frame
	local row = Theme.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = P.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 58),
		Parent = list,
	}, { Theme.corner(14), Theme.padding(12, 10) })
	local chip = Theme.new("Frame", {
		BackgroundColor3 = goods.color,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.fromOffset(0, 4),
		Parent = row,
	}, { Theme.corner(8) })
	Theme.label({ Text = goods.icon, Font = F.Heavy, TextSize = 17, TextColor3 = goods.color, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = chip })
	local hot = goods.variant == "hot"
	Theme.label({
		Text = `{goods.count}× {goods.name}`,
		Font = F.Bold,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -112, 0, 18),
		Position = UDim2.fromOffset(38, 2),
		Parent = row,
	})
	Theme.label({
		Text = if hot
			then `<font color="#{C.Danger:ToHex()}"><b>HOT</b></font>  {Theme.money(goods.offer)} each`
			else `{Theme.money(goods.offer)} each`,
		RichText = true,
		TextSize = 12,
		TextColor3 = C.TextDim,
		Size = UDim2.new(1, -112, 0, 14),
		Position = UDim2.fromOffset(38, 21),
		Parent = row,
	})
	local sell = Theme.button({
		Text = "Sell all",
		TextSize = 13,
		Size = UDim2.fromOffset(66, 26),
		Position = UDim2.new(1, -66, 0, 6),
		Parent = row,
	})
	sell.Activated:Connect(function()
		if selling or busy then
			return
		end
		selling = true
		setStatus("Selling…")
		local ok, result, info = pcall(function()
			return sellGoods:InvokeServer(goods.id, goods.variant)
		end)
		selling = false
		if ok and result and typeof(info) == "table" then
			local fakes = info.fakes or 0
			local fakeText = if fakes > 0 then ` · {fakes} {if fakes == 1 then "was a fake" else "were fakes"}` else ""
			HudController.notify(if fakes > 0 then "danger" else "cash", `+{Theme.money(info.paid or 0)}`, `Fenced {info.sold}× {goods.name}{fakeText}`, 5, true)
			setStatus("Sold", C.Cash)
		else
			setStatus(if ok then (if typeof(info) == "string" then info else "Didn't go through") else "No signal. Try again.", C.Danger)
		end
		refresh()
	end)
	return row
end

-- The orders waiting with vendors, above the items: what, how many, where, and a route there.
local function paintOrders(orders: { OrderView })
	for _, row in orderRows do
		row:Destroy()
	end
	table.clear(orderRows)
	ordersHeader.Visible = #orders > 0
	for i, order in orders do
		local row = Theme.new("Frame", {
			LayoutOrder = -100 + i,
			BackgroundColor3 = P.Card,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 52),
			Parent = list,
		}, { Theme.corner(14), Theme.padding(12, 8) })
		Theme.label({
			Text = `{order.count}× {order.name}`,
			Font = F.Bold,
			TextSize = 14,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, -78, 0, 18),
			Parent = row,
		})
		Theme.label({
			Text = `Waiting at {order.vendor}`,
			TextSize = 12,
			TextColor3 = C.TextDim,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, -78, 0, 14),
			Position = UDim2.fromOffset(0, 19),
			Parent = row,
		})
		local route = Theme.button({
			Text = "Route",
			TextSize = 13,
			Size = UDim2.fromOffset(70, 26),
			Position = UDim2.new(1, -70, 0, 5),
			Parent = row,
		})
		route.Activated:Connect(function()
			if order.position then
				GpsApp.setDestination(order.position, order.vendor, P.Accent)
				setStatus(`Route to {order.vendor} on your GPS`, C.Cash)
			end
		end)
		table.insert(orderRows, row)
	end
end

-- The vendors, between the orders and the items: what the street says about each one, how it's
-- gone for the player there, and which one the next order goes to (tap to pick).
local function paintVendors(vendors: { VendorView })
	for _, row in vendorRows do
		row:Destroy()
	end
	table.clear(vendorRows)
	vendorsHeader.Visible = #vendors > 0
	local chosen = chosenVendor
	if not chosen then
		for _, v in vendors do
			if v.nearest then
				chosen = v.name
			end
		end
	end
	for i, vendor in vendors do
		local picked = vendor.name == chosen
		local row = Theme.button({
			Name = vendor.name,
			Text = "",
			AutoButtonColor = true,
			LayoutOrder = -50 + i,
			BackgroundColor3 = if picked then P.Raised else P.Card,
			Size = UDim2.new(1, 0, 0, 66),
			Parent = list,
		})
		local ink = row:FindFirstChild("Ink") :: UIStroke?
		if ink and picked then
			ink.Color = C.Accent
		end
		Theme.label({
			Text = (if picked then "● " else "") .. vendor.name .. (if vendor.nearest then "  · nearest" else ""),
			Font = F.Bold,
			TextSize = 14,
			Size = UDim2.new(1, -20, 0, 18),
			Position = UDim2.fromOffset(10, 6),
			Parent = row,
		})
		Theme.label({
			Text = `"{vendor.rumor}"`,
			TextSize = 11,
			TextColor3 = C.TextDim,
			Size = UDim2.new(1, -20, 0, 14),
			Position = UDim2.fromOffset(10, 26),
			Parent = row,
		})
		Theme.label({
			Text = vendor.history,
			TextSize = 11,
			TextColor3 = if string.find(vendor.history, "short") or string.find(vendor.history, "dud") or string.find(vendor.history, "no-show") or string.find(vendor.history, "money") or string.find(vendor.history, "owe you") then C.Danger else C.TextDim,
			Size = UDim2.new(1, -20, 0, 14),
			Position = UDim2.fromOffset(10, 44),
			Parent = row,
		})
		row.Activated:Connect(function()
			chosenVendor = vendor.name
			setStatus(`Orders go to {vendor.name}`, C.Cash)
			paintVendors(vendors)
		end)
		table.insert(vendorRows, row)
	end
end

local function paintFence(goods: { GoodsView }, firstOrder: number)
	for _, row in fenceRows do
		row:Destroy()
	end
	table.clear(fenceRows)
	fenceHeader.LayoutOrder = firstOrder
	fenceEmpty.LayoutOrder = firstOrder + 1
	fenceEmpty.Visible = #goods == 0
	for i, g in goods do
		fenceRows[`{g.id}:{g.variant}`] = fenceRow(g, firstOrder + 1 + i)
	end
end

-- Over the items: where guns are sold, with a route there (`at` nil: nowhere yet).
local gunsRow: Frame? = nil
local function paintGuns(at: Vector3?)
	if gunsRow then
		gunsRow:Destroy()
		gunsRow = nil
	end
	if not at then
		return
	end
	local row = Theme.new("Frame", { Name = "Guns", LayoutOrder = 0, BackgroundColor3 = P.Card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 52), Parent = list }, { Theme.corner(14), Theme.padding(12, 8) })
	Theme.label({ Text = "Guns", Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -78, 0, 18), Parent = row })
	Theme.label({ Text = `{Config.GunShop.Name}, Slackwater`, TextSize = 12, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -78, 0, 14), Position = UDim2.fromOffset(0, 19), Parent = row })
	local route = Theme.button({ Text = "Route", TextSize = 13, Size = UDim2.fromOffset(70, 26), Position = UDim2.new(1, -70, 0, 5), Parent = row })
	route.Activated:Connect(function()
		GpsApp.setDestination(at, Config.GunShop.Name, P.Accent)
		setStatus("Route to the gun shop on your GPS", C.Cash)
	end)
	gunsRow = row
end

-- Their guns, each with a button to take it along or put it away, up to as many as their rank carries.
local mineCard: Frame? = nil
local swapping = false
local function paintMine(view: any)
	if mineCard then
		mineCard:Destroy()
		mineCard = nil
	end
	if typeof(view) ~= "table" then
		return
	end
	local card = Theme.new("Frame", { Name = "Mine", LayoutOrder = -1, BackgroundColor3 = P.Card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = list }, { Theme.corner(14), Theme.padding(12, 10) })
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = card })
	local full = view.carrying >= view.limit
	local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), Parent = card })
	Theme.label({ Text = "Your guns", Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -100, 0, 18), Parent = head })
	Theme.label({ Name = "Count", Text = `Carrying {view.carrying} of {view.limit}`, Font = F.Bold, TextSize = 12, TextColor3 = if full then C.HeatLow else C.Cash, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(110, 18), Parent = head })
	local more, count = Unlocks.moreGuns(player:GetAttribute("Rank"))
	Theme.label({ Text = if more then `{more}s carry {count}` else "The most anyone carries", TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 19), Parent = head })
	for i, gun in view.guns do
		if not gun.owned then
			continue
		end
		local able = gun.carried or not full
		local row = Theme.new("Frame", { Name = gun.id, LayoutOrder = i, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), Parent = card })
		Theme.label({ Text = gun.name, TextSize = 13, TextColor3 = if gun.carried then C.Text else C.TextDim, Size = UDim2.new(1, -90, 1, 0), Parent = row })
		local swap = Theme.button({
			Name = "Swap",
			Text = if gun.carried then "Put away" elseif full then "Full" else "Carry",
			TextSize = 13,
			AutoButtonColor = able,
			BackgroundColor3 = if gun.carried then P.Raised elseif able then P.Accent else P.Hairline,
			TextColor3 = if gun.carried then C.Text elseif able then P.OnAccent else C.TextDim,
			Position = UDim2.new(1, -80, 0, 1),
			Size = UDim2.fromOffset(78, 26),
			Parent = row,
		})
		swap.Activated:Connect(function()
			if swapping then
				return
			elseif not able then
				setStatus("Put one away first", C.HeatLow)
				return
			end
			swapping = true
			local ok, result, err = pcall(function()
				return carryGun:InvokeServer(gun.id, not gun.carried)
			end)
			swapping = false
			if ok and result then
				setStatus(if gun.carried then `{gun.name} put away` else `{gun.name} is on you`, C.Cash)
			else
				setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
			end
			refresh()
		end)
	end
	mineCard = card
end

local refreshing = false

refresh = function()
	if refreshing then
		return
	end
	refreshing = true
	sinceRefresh = 0
	local ok, view = pcall(function()
		return getMarket:InvokeServer()
	end)
	refreshing = false
	if not ok or typeof(view) ~= "table" then
		setStatus("No signal. Try again.", C.Danger)
		return
	end
	local items = (view :: any).items :: { ItemView }
	for order, item in items do
		local card = cards[item.id]
		if card then
			card.item = item
		else
			card = makeCard(item, order)
			cards[item.id] = card
		end
		paint(card)
	end
	local gotGuns, guns = pcall(function()
		return getGuns:InvokeServer()
	end)
	paintMine(if gotGuns then guns else nil)
	paintGuns((view :: any).guns)
	paintOrders(((view :: any).orders or {}) :: { OrderView })
	paintVendors(((view :: any).vendors or {}) :: { VendorView })
	paintFence(((view :: any).goods or {}) :: { GoodsView }, #items + 1)
end

function MarketApp.build(page: Frame)
	local header = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 48), Position = UDim2.fromOffset(14, 4), Parent = page })
	Theme.label({ Text = "Market", Font = F.Bold, TextSize = 24, Size = UDim2.new(1, -100, 0, 28), Parent = header })
	statusLabel = Theme.label({ Text = "Prices rise with your heat", TextSize = 13, TextColor3 = C.TextDim, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 30), Parent = header })
	Theme.caption("Dirty cash", {
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(96, 12),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Parent = header,
	})
	cashLabel = Theme.label({
		Font = F.Bold,
		TextSize = 15,
		TextColor3 = C.Cash,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(96, 16),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 14),
		Parent = header,
	})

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

	ordersHeader = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = -100, Visible = false, Parent = list })
	Theme.label({ Text = "To collect", Font = F.Bold, TextSize = 18, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 4), Parent = ordersHeader })
	Theme.caption("Paid for. Pick it up from the vendor in person.", { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 26), Parent = ordersHeader })
	vendorsHeader = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = -50, Visible = false, Parent = list })
	Theme.label({ Text = "Vendors", Font = F.Bold, TextSize = 18, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 4), Parent = vendorsHeader })
	Theme.caption("Pick who your orders go to. Ask around first.", { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 26), Parent = vendorsHeader })
	fenceHeader = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = list })
	Theme.label({ Text = "Fence", Font = F.Bold, TextSize = 18, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 8), Parent = fenceHeader })
	Theme.caption("Buys your goods. Hot ones fetch less.", { TextSize = 10, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 28), Parent = fenceHeader })
	fenceEmpty = Theme.label({
		Text = "Nothing to sell. Some jobs pay in goods.",
		TextSize = 12,
		TextColor3 = C.TextDim,
		Size = UDim2.new(1, 0, 0, 20),
		Parent = list,
	})
end

-- The app came on screen.
function MarketApp.shown()
	task.spawn(refresh)
end

-- Every half second or so while the app is showing: live cash and countdowns, fresh prices
-- now and then.
function MarketApp.update(dt: number)
	cashLabel.Text = Theme.money(cash())
	for _, card in cards do
		paint(card)
	end
	sinceRefresh += dt
	if sinceRefresh >= REFRESH_SECONDS then
		task.spawn(refresh)
	end
end

-- The tab icon, drawn from plain shapes inside `holder` (20 x 18): a briefcase. Returns the
-- shapes PhoneController recolors.
function MarketApp.drawIcon(holder: Frame): { GuiObject }
	local shapes: { GuiObject } = {}
	local function shape(size: UDim2, position: UDim2, radius: number): Frame
		local frame = Theme.new("Frame", { BorderSizePixel = 0, Size = size, Position = position, Parent = holder }, { Theme.corner(radius) })
		table.insert(shapes, frame)
		return frame
	end
	local handle = shape(UDim2.fromOffset(8, 5), UDim2.fromOffset(6, 1), 2)
	handle.BackgroundTransparency = 1
	Theme.new("UIStroke", { Thickness = 2, Parent = handle })
	shape(UDim2.fromOffset(18, 11), UDim2.fromOffset(1, 6), 3)
	return shapes
end

return MarketApp
