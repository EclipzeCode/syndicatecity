--!strict
-- The business part of the phone's Hideouts app (server: FrontService): what's for sale, and the till,
-- the pace, the staff and the looks of the one you have.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local CFG = Config.Fronts
local frontAction = Remotes.func("FrontAction")

local FrontCard = {}

local function hex(color: Color3, text: string): string
	return `<font color="#{color:ToHex()}">{text}</font>`
end

local function swatches(parent: Instance, chosen: number, pick: (number) -> ())
	local row = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = #parent:GetChildren() + 1, Parent = parent })
	for i, color in CFG.Colors do
		local swatch = Theme.new("TextButton", {
			Name = `Color{i}`,
			Text = "",
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(22, 22),
			Position = UDim2.new((i - 0.5) / #CFG.Colors, 0, 0.5, 0),
			Parent = row,
		}, { Theme.corner(11), Theme.ink(if i == chosen then 0 else 2) })
		if i == chosen then
			local mark = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 12), Parent = swatch })
			Theme.check(mark, C.Ink)
		end
		swatch.Activated:Connect(function()
			if i ~= chosen then
				pick(i)
			end
		end)
	end
end

function FrontCard.paint(app: any, view: any, order: number)
	if not view then
		return
	end
	local function act(doing: string, action: string, arg: any?): boolean
		return app.act(doing, function()
			return frontAction:InvokeServer(action, arg)
		end)
	end
	local clean = (player:GetAttribute("CleanCash") :: number?) or 0
	local dirty = (player:GetAttribute("DirtyCash") :: number?) or 0
	local mine = view.mine
	if not mine then
		local card = app.card(order + 150, "Open a business")
		app.text(card, "It cleans your cash and brings in customers. It goes up on a lot of its own wherever you play, and rivals can come after the till while you're on.", 12, C.TextDim)
		for _, id in CFG.Order do
			local kind = (CFG.Kinds :: any)[id]
			app.text(card, `<b>{kind.Name}</b> · {kind.Text}`, 12)
			app.text(card, `{Theme.money(kind.PerMinute)} a minute through a {Theme.money(kind.Till)} till`, 12, C.TextDim)
			if not app.locked(card, kind.Rank) then
				app.button(card, `Buy · {Theme.money(kind.Price)} from the bank`, clean >= kind.Price, function()
					act("Signing the papers…", "buy", id)
				end)
			end
		end
		return
	end
	local kind = (CFG.Kinds :: any)[mine.kind]
	local card = app.card(order, "Your business")
	app.text(card, mine.name, 17, C.Text, F.Bold)
	app.text(card, `{kind.Name} · {mine.where or "every lot here is taken, so it's run from the back room"}`, 12, C.TextDim)
	if mine.trouble then
		app.text(card, hex(C.Danger, "<b>There's trouble at the till. Get over there!</b>"), 13)
	elseif mine.shut > 0 then
		app.text(card, hex(C.Danger, `<b>The tax inspector has it shut for {math.ceil(mine.shut / 60)} more minutes.</b>`), 13)
	end
	Theme.owned(card)
	app.text(card, `{Theme.money(mine.till)} of {Theme.money(kind.Till)} in the till`, 14, C.Text, F.Bold)
	app.meter(card, mine.till / kind.Till, C.Cash)
	if mine.near then
		for _, amount in CFG.Amounts do
			app.button(card, `Put in {Theme.money(amount)}`, dirty >= amount and mine.till < kind.Till, function()
				act("Ringing it up…", "till", amount)
			end)
		end
		local all = math.min(dirty, kind.Till - mine.till)
		app.button(card, `Put in all you can · {Theme.money(all)}`, all >= CFG.MinDrop, function()
			act("Ringing it up…", "till", all)
		end)
		app.button(card, `Pick up {Theme.money(mine.takings)} from customers`, mine.takings > 0, function()
			act("Counting it…", "collect")
		end)
	else
		app.text(card, `{Theme.money(mine.takings)} from customers is waiting. Bring dirty cash to the door to put it in the till.`, 12, C.TextDim)
		if mine.position then
			app.button(card, "Directions", true, function()
				GpsApp.choosePlace({ name = mine.name, kind = "hideout", position = mine.position })
				app.status("Route on your GPS", C.Cash)
			end, true)
		end
	end
	for _, id in { "steady", "hard" } do
		local pace = (CFG.Paces :: any)[id]
		local risk = if pace.Notice > 0 then ", gets noticed" else ", nobody notices"
		app.button(card, `{if mine.pace == id then "✓ " else ""}{pace.Name} · {math.floor(pace.Cut * 100 + 0.5)}% cut{risk}`, mine.pace ~= id, function()
			act("Changing the books…", "pace", id)
		end, true)
	end
	app.text(card, `{Theme.money(mine.perMinute)} a minute now, and {Theme.money(mine.takingsPerMinute)} from customers.`, 12, C.TextDim)
	if mine.notice >= 1 or mine.pace == "hard" then
		app.text(card, `Tax inspector: {math.floor(mine.notice)}% interested. At 100% they shut it.`, 12, C.TextDim)
		app.meter(card, mine.notice / 100, C.Cash:Lerp(C.HeatHigh, math.clamp(mine.notice / 100, 0, 1)))
	end
	for _, upgrade in CFG.Upgrades do
		local price = math.floor(kind.Price * upgrade.Share)
		if mine.up[upgrade.Id] then
			app.owned(card, `<b>{upgrade.Name}</b>  {hex(C.Cash, Theme.money(price))}`)
		else
			app.text(card, `<b>{upgrade.Name}</b> · {upgrade.Text}`, 12, C.TextDim)
			app.button(card, `Add it · {Theme.money(price)}`, clean >= price, function()
				act("Getting it set up…", "upgrade", upgrade.Id)
			end)
		end
	end

	local looks = app.card(order + 1, "How it looks")
	app.text(looks, `Style {mine.style}: {math.floor(mine.style * CFG.StyleEach * 100 + 0.5)}% more custom. Everything you put outside adds to it.`, 12, C.TextDim)
	for _, thing in CFG.Decor do
		local has = mine.decor[thing.Id]
		local label = if has ~= nil then `{thing.Name} · {hex(C.Cash, Theme.money(thing.Price))} · put it {if has then "away" else "out"}` else `{thing.Name} · +{thing.Style} style · {Theme.money(thing.Price)}`
		app.button(looks, label, has ~= nil or clean >= thing.Price, function()
			act("Moving things around…", "decor", thing.Id)
		end, true).RichText = true
	end
	app.text(looks, `Walls · {Theme.money(CFG.PaintPrice)} a color`, 12, C.TextDim)
	swatches(looks, mine.paint, function(i)
		act("Painting…", "paint", i)
	end)
	app.text(looks, `Sign and trim · {Theme.money(CFG.PaintPrice)} a color`, 12, C.TextDim)
	swatches(looks, mine.sign, function(i)
		act("Painting…", "sign", i)
	end)
	app.button(looks, "Change the name", true, function()
		act("Changing the sign…", "name")
	end, true)
	app.confirm(looks, "sellFront", `Sell for {Theme.money(mine.sells)}{if mine.till > 0 then " (let the till run out first)" else ""}`, "Sure? What's outside goes too. Tap again", mine.till == 0, function()
		act("Handing over the keys…", "sell")
	end)
end

return FrontCard
