--!strict
-- The showroom: a full-screen look at a vehicle before you pay for it. It turns under studio lights
-- on the right (UI/ShowroomStage; drag to turn it, scroll or pinch to zoom, arrows for the next
-- one) with what it's like on the left: a name, a line about it and its stats as bars out of five
-- (Shared/VehicleStats; more is always better), and one big button that does the thing.
--
-- It opens from the prompts of:
--   dealer  Pinehaven Motors and Joule Exotics (Tags.Dealer): cars and paint, for clean money.
--           Tapping a paint shows it on the car before it's bought. For one you own, it's where
--           its looks are changed (Shared/Looks): finish, livery, wheels, glow and horn
--   garage  the back-lot garage (Tags.ChopShop): the boost, tires and parts for the cars you own,
--           for dirty cash. Tapping one shows what it does to the bars
--   craft   a boat or plane office (Tags.CraftDealer): buy, repair, take out
--   guns    Dead Reckoning Arms (Tags.GunCounter): every gun there is, for dirty cash, what each
--           is like (Shared/GunStats), its finishes, and a go on the range (GunShopService)
--   body    Midnight Body Shop (Tags.BodyCounter): paint, and looks sold nowhere else, for dirty cash,
--           on the cars, boats and planes the player owns (BodyShopService), and on its other side
--           (Upgrades) everything the garage fits
-- What's theirs already has a green outline: the vehicle or gun (the panel's), and each part, look and
-- finish. What takes a higher rank has a padlock, the rank, and how much Street Rep that's off.
--   kiosk   a parking lot's car kiosk (Tags.CarKiosk): bring out any car you own
-- The server decides everything (DealershipService and VehicleService check the player is standing
-- there); this only shows what they say.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VehicleStats = require(ReplicatedStorage.Shared.VehicleStats)
local GunFinishes = require(ReplicatedStorage.Shared.GunFinishes)
local GunStats = require(ReplicatedStorage.Shared.GunStats)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Looks = require(ReplicatedStorage.Shared.Looks)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local HornController = require(script.Parent.HornController)
local HudController = require(script.Parent.HudController)
local ShowroomStage = require(script.Parent.Parent.UI.ShowroomStage)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts

local getDealer = Remotes.func("GetDealer")
local buyCar = Remotes.func("BuyCar")
local buyPaint = Remotes.func("BuyPaint")
local getLooks = Remotes.func("GetLooks")
local setLook = Remotes.func("SetLook")
local buyMod = Remotes.func("BuyMod")
local repairCraft = Remotes.func("RepairCraft")
local takeOutCraft = Remotes.func("TakeOutCraft")
local kioskTakeOut = Remotes.func("KioskTakeOut")
local getGuns = Remotes.func("GetGuns")
local buyGun = Remotes.func("BuyGun")
local setFinish = Remotes.func("SetFinish")
local carryGun = Remotes.func("CarryGun")
local tryGun = Remotes.func("TryGun")
local bodyLook = Remotes.func("BodyLook")
local bodyPaint = Remotes.func("BodyPaint")
local setPlate = Remotes.func("SetPlate")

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
	paint: number,
	color: Color3,
}
type LooksView = {
	enabled: boolean,
	available: { [string]: boolean },
	wraps: boolean,
	plates: { [string]: string },
	unlocked: { [string]: boolean },
	progress: { [string]: number },
	worn: { [string]: Looks.Worn },
}
type CraftView = { type: string, price: number, owned: boolean, rankName: string, rankOk: boolean, wrecked: boolean, repairPrice: number, paint: number, color: Color3 }
type DealerView = {
	shop: string?,
	cars: { CarView },
	craft: { CraftView },
	paint: number,
	paintPrice: number,
	boostPrice: number,
	discount: number?,
	color: Color3,
	clean: number,
	dirty: number,
}
type GunView = { id: string, name: string, blurb: string, price: number, owned: boolean, needsRank: string?, rank: string?, carried: boolean, finish: string }
type GunShopView = { guns: { GunView }, finishes: { [string]: boolean }, dirty: number, carrying: number, limit: number, range: boolean }
-- a vehicle on show, or a gun (`type` is its name)
-- (`owned`: its tag is what it cost, in green. `need`: the rank it takes, if that's above theirs)
type Item = { type: string, tag: string, owned: boolean?, need: string?, blurb: string, mods: { [string]: boolean }, car: CarView?, craft: CraftView?, gun: GunView? }
type Mode = "dealer" | "garage" | "craft" | "kiosk" | "guns" | "body"

local CRAFT_BLURB: { [string]: string } = {
	Boat = "Fast hull, big hold. Water only, and boat contracts pay well over a van's.",
	Plane = "Bush plane with a cargo hatch. Plane drops pay the most of any contract.",
}
local ACCENT: { [string]: Color3 } = {
	dealer = Color3.fromRGB(255, 188, 66),
	exotics = Color3.fromRGB(96, 214, 255),
	garage = Color3.fromRGB(255, 122, 66),
	craft = Color3.fromRGB(88, 190, 255),
	kiosk = Color3.fromRGB(120, 226, 150),
	guns = Color3.fromRGB(255, 150, 72),
	body = Color3.fromRGB(110, 214, 255),
}

-- What the garage fits, in the order it lists them, and what each does in a line.
local PARTS = Config.Dealership.Parts
local BLURBS: { [string]: string } = {
	boost = `Press B at the wheel for {math.floor(Config.Dealership.Boost.SpeedMultiplier * 100 - 100)}% more top speed, {Config.Dealership.Boost.Seconds} seconds at a time.`,
	offroad = "Much faster on grass and sand, a little slower on the road.",
	sports = "Sharper turns and more grip, but they bog down off-road.",
	runflat = "Spikes can't stop them. A little less grip and speed.",
	brakes = "Stops in much less distance.",
	tune = "More top speed and much harder acceleration, for more fuel.",
	aero = "A rear wing: more grip and sharper turns at speed.",
	race = "Quicker, with a higher top speed. It drinks fuel.",
	torque = "Pulls away hard, but gives up some top speed.",
	low = "Sits low and holds the road. Hates grass and sand.",
	high = "Sits high and shrugs off rough ground. Rolls more in turns.",
	plates = "Takes far more shots to stop. Heavy, so it's slower.",
	tank = "Goes twice as far on a tank of gas.",
	light = "Quicker and nimbler, and much easier to shoot up.",
}
local GARAGE_MODS: { { id: string, name: string, blurb: string, slot: string } } = {}
for _, slot in Config.Dealership.Slots do
	for _, id in slot.Parts do
		table.insert(GARAGE_MODS, { id = id, name = if id == "boost" then "Boost" else (PARTS :: any)[id].Name, blurb = BLURBS[id], slot = slot.Id })
	end
end
-- what's taken off at the syndicate's workshop, if it has one
local discount = 0
local function modPrice(id: string): number
	return math.floor((if id == "boost" then Config.Dealership.Boost.Price else (PARTS :: any)[id].Price) * (1 - discount))
end

-- the panel's own size: everything's laid out in it, and it's scaled to the screen
-- (it's shorter where there's no paint or parts to pick)
local WIDTH, TALL, SHORT = 368, 540, 424
-- the body shop's row of looks or upgrades
local SIDES = 40
local height = TALL
local INNER = WIDTH - 36

local gui: ScreenGui
local panel: Frame
local panelScale: UIScale
local shopLabel: TextLabel
local wallet: TextLabel
local nameLabel: TextLabel
local tagChip: TextLabel
local blurbLabel: TextLabel
local extras: Frame
local statsPane: Frame
local sides: Frame
local sideButtons: { [string]: TextButton } = {}
local action: TextButton
local actionLock: Frame
local statusLabel: TextLabel
local nav: Frame
local navScale: UIScale
local navName: TextLabel
local navCount: TextLabel
local arrows: { TextButton } = {}
local hint: TextLabel
local close: TextButton
type StatRow = { frame: Frame, name: TextLabel, text: TextLabel, segments: { Frame } }
local statRows: { StatRow } = {}

local mode: Mode? = nil
-- the part whose prompt opened it (its Shop, or VehicleType and Lot)
local place: BasePart? = nil
local busy = false
local latest: DealerView? = nil
local items: { Item } = {}
local index = 1
-- what's being tried on: a paint (Palette.CarColors index) or a garage part
local tryPaint: number? = nil
local tryMod: string? = nil
-- the gun shop: what it says, and the finish tried on
local gunsView: GunShopView? = nil
local tryFinish: string? = nil
-- the looks: what the server says is theirs, the tab open ("paint" or a slot) and the one tried on
local looksView: LooksView? = nil
local lookTab = "paint"
local tryLook: string? = nil
-- what's been typed for a plate, and where the list of looks was scrolled to
local typed: string? = nil
local scrolled = 0
-- puts back what opening hid
local putBack: (() -> ())? = nil

local function setStatus(text: string, color: Color3?)
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.TextDim
end

local refresh: () -> ()
local paint: () -> ()

-- Runs a purchase on the server and reports how it went.
local function attempt(call: () -> (boolean, string?), success: () -> string?)
	if busy then
		return
	end
	busy = true
	setStatus("One moment...")
	local ok, result, err = pcall(call)
	busy = false
	if not mode then
		return
	end
	if ok and result then
		local said = success()
		if mode then
			setStatus(said or "Done", C.Cash)
		end
	else
		setStatus(if ok then (err or "Didn't go through") else "No signal. Try again.", C.Danger)
	end
	refresh()
end

---------------------------------------------------------------------------------------------------
-- What's on the panel
---------------------------------------------------------------------------------------------------

local function clearExtras()
	for _, child in extras:GetChildren() do
		child:Destroy()
	end
end

-- The big button: what it says and does. `ready` false: it says why not, and does nothing.
local onAction: (() -> ())? = nil
-- What something costs. Shown in green (OWNED on a lit tile), it's theirs.
local OWNED = Color3.fromRGB(0, 104, 52)
local function priced(price: number?): string
	return if price and price > 0 then Theme.money(price) else "Free"
end

local function setAction(text: string, ready: boolean, run: (() -> ())?)
	action.Text = text
	action.BackgroundColor3 = if ready then C.Cash else C.PanelRaised
	action.TextColor3 = if ready then C.OnAccent else C.TextDim
	action.AutoButtonColor = ready
	onAction = if ready then run else nil
	actionLock.Visible = false
end

-- The button with a padlock on it, in `color`, and why underneath the rest.
local function setLocked(text: string, color: Color3, why: string)
	setAction(text, false)
	action.TextColor3 = color
	for _, piece in actionLock:GetChildren() do
		piece:Destroy()
	end
	Theme.lock(actionLock, color)
	-- (just left of the words, which are centered; they're measured as big as the panel's drawn)
	actionLock.Position = UDim2.new(0.5, -(action.TextBounds.X / panelScale.Scale / 2) - 10, 0.5, -1)
	actionLock.Visible = true
	setStatus(why, C.Text)
end

-- What takes a higher rank than theirs: says so and returns true, or false if it doesn't.
local function needsRank(need: string?): boolean
	local rank = player:GetAttribute("Rank")
	if not need or Unlocks.allows(rank, need) then
		return false
	end
	setLocked(`{Unlocks.name(need)} needed`, Unlocks.color(need), Unlocks.gap(rank, player:GetAttribute("StreetRep"), need))
	return true
end
-- The same for a list's tag: the rank's id, if it's above theirs.
local function lockOf(need: string?): string?
	return if need and not Unlocks.allows(player:GetAttribute("Rank"), need) then need else nil
end

local function paintStats(item: Item)
	local before = if item.gun then GunStats.of(item.gun.id) else VehicleStats.of(item.type, item.mods)
	local after = if tryMod and not item.gun then VehicleStats.of(item.type, VehicleStats.with(item.mods, tryMod)) else before
	for i, row in statRows do
		local was, now = before[i], after[i]
		row.frame.Visible = now ~= nil
		if not now then
			continue
		end
		row.name.Text = now.name
		row.text.Text = now.text
		local change = now.value - was.value
		row.text.TextColor3 = if change > 1e-3 then C.Cash elseif change < -1e-3 then C.Danger else C.Text
		for k, segment in row.segments do
			local on, had = k <= now.bars, k <= was.bars
			segment.BackgroundColor3 = if on and not had then C.Cash elseif had and not on then C.Danger elseif on then C.Accent else C.Track
			segment.BackgroundTransparency = if had and not on then 0.45 else 0
		end
	end
end

-- The colors, a tap each. The one tried on shows on the car; a button beside them buys it.
-- One they don't own yet only shows what it'd look like.
local function paintColors(view: DealerView, car: CarView, top: number)
	Theme.caption(if car.owned then "Paint" else "See it in a color", { TextSize = 12, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, top), Parent = extras })
	local gap = math.min(38, (INNER - 30) / math.max(#Palette.CarColors - 1, 1))
	for i, color in Palette.CarColors do
		local owned = car.owned and car.color == color
		local chosen = if tryPaint then tryPaint == i else owned
		local swatch = Theme.new("TextButton", {
			Name = `Paint{i}`,
			Text = "",
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.fromOffset((i - 1) * gap, top + 21),
			Parent = extras,
		}, { Theme.corner(15), Theme.ink(if chosen then 0 else 2) })
		if chosen then
			Theme.stroke(0, Color3.new(1, 1, 1)).Parent = swatch
			local ring = swatch:FindFirstChild("UIStroke") :: UIStroke
			ring.Thickness = 3
		end
		if owned then
			Theme.owned(swatch)
			local mark = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(15, 15), Parent = swatch })
			Theme.check(mark, if color.R + color.G + color.B > 2.2 then C.Ink else Color3.new(1, 1, 1))
		end
		swatch.Activated:Connect(function()
			tryPaint = if owned then nil else i
			setStatus("")
			paint()
		end)
	end
end

-- What a car they own has on, with the one being tried.
local function wornNow(item: Item): Looks.Worn
	local worn = table.clone(looksView and looksView.worn[item.type] or {})
	local look = Looks.get(tryLook)
	if look then
		worn[look.slot] = look.id
	end
	if typed then
		worn.plate = "plate.custom"
	end
	return worn
end
local function wordsNow(item: Item): string?
	return typed or (looksView and looksView.plates[item.type])
end
-- Puts all of it on the one on show.
local function dressStage(view: DealerView, item: Item)
	local color = if tryPaint then Palette.CarColors[tryPaint] elseif item.car then item.car.color else view.color
	local aero = if tryMod == "aero" then item.mods.aero ~= true else item.mods.aero == true
	ShowroomStage.dress(color, aero, if item.car then wornNow(item) else nil, wordsNow(item), if mode == "body" then lookTab else nil)
end

local TAB_NAMES: { [string]: string } = { paint = "Paint", finish = "Finish", livery = "Livery", wheels = "Wheels", glow = "Glow", horn = "Horn", tint = "Tint", smoke = "Smoke", flame = "Flames", plate = "Plate" }
-- what each shop does, in the order it lists them
local SHOWROOM_TABS = { "finish", "livery", "wheels", "glow", "horn" }
local BODY_TABS = { "finish", "livery", "tint", "glow", "smoke", "flame", "plate" }

-- What this shop has for a slot: what it sells, and whatever's theirs already. (Feats' are shown at a
-- showroom.)
local function offers(l: LooksView, slot: string, carType: string): { Looks.Look }
	local list = {}
	for _, look in Looks.List do
		local here = look.shop == (if mode == "body" then "body" else nil) or l.unlocked[look.id]
		if look.slot == slot and here and Looks.fitsLook(look, carType) and (l.wraps or not look.wrap) then
			table.insert(list, look)
		end
	end
	return list
end

-- The words on a plate: a box to type in, and the big button to have it made (the server filters them).
local function paintPlate(view: DealerView, item: Item, car: CarView, top: number, note: TextLabel)
	local l = looksView :: LooksView
	local look = Looks.get("plate.custom") :: Looks.Look
	local price = look.price :: number
	local mine = l.unlocked[look.id]
	local craft = car.class == "craft"
	local most = if craft then Config.BodyShop.NameLength else Config.BodyShop.PlateLength
	local now = l.plates[item.type]
	local on = Looks.on(l.worn[item.type], "plate") == look and now ~= nil
	Theme.caption(if craft then "Its name" else "What it says", { TextSize = 12, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, top), Parent = extras })
	local box = Theme.new("TextBox", {
		Name = "PlateBox",
		BackgroundColor3 = Color3.fromRGB(238, 238, 232),
		BorderSizePixel = 0,
		Font = F.Display,
		TextSize = 30,
		TextColor3 = Color3.fromRGB(30, 36, 60),
		PlaceholderText = if craft then "NAME IT" else "ABC 123",
		PlaceholderColor3 = Color3.fromRGB(160, 162, 168),
		ClearTextOnFocus = false,
		Text = typed or now or "",
		Size = UDim2.new(1, 0, 0, 54),
		Position = UDim2.fromOffset(0, top + 21),
		Parent = extras,
	}, { Theme.corner(10), Theme.ink(2) }) :: TextBox
	note.Text = `Up to {most} letters and numbers. Buy it once, then change it whenever you like.`
	local function button()
		local words = string.gsub(string.gsub(box.Text, "%s+", " "), "^%s*(.-)%s*$", "%1")
		if words == "" or (on and words == now) then
			if on then
				setAction("Take it off", true, function()
					attempt(function()
						return bodyLook:InvokeServer(item.type, "plate.blank")
					end, function()
						typed = nil
						return "Blank again"
					end)
				end)
			else
				setAction("Type something", false)
			end
		elseif not mine and view.dirty < price then
			setAction(`{Theme.money(price)} · {Theme.money(price - view.dirty)} short`, false)
		else
			setAction(if mine then "Put it on" else `Buy · {Theme.money(price)}`, true, function()
				attempt(function()
					return setPlate:InvokeServer(item.type, words, if mine then nil else price)
				end, function()
					typed = nil
					return "It's on"
				end)
			end)
		end
	end
	box:GetPropertyChangedSignal("Text"):Connect(function()
		-- (only what can go on one, in capitals)
		local clean = string.sub(string.gsub(string.upper(box.Text), "[^A-Z0-9 ]", ""), 1, most)
		if clean ~= box.Text then
			box.Text = clean
			return
		end
		typed = if clean == (now or "") then nil else clean
		setStatus("")
		button()
		dressStage(view, item)
	end)
	button()
end

-- The looks of a car they own: a tab for each kind, what there is in it, and the big button puts the
-- one tapped on (or buys it).
local function paintLooks(view: DealerView, item: Item, car: CarView)
	local looks = looksView
	local body = mode == "body"
	local tabs = { "paint" }
	for _, slot in if body then BODY_TABS else SHOWROOM_TABS do
		if looks and looks.enabled and looks.available[slot] and Looks.fits(slot, item.type) and #offers(looks, slot, item.type) > 1 then
			table.insert(tabs, slot)
		end
	end
	if not table.find(tabs, lookTab) then
		lookTab = "paint"
	end
	-- (in one row, or two of four)
	local across = if #tabs > 6 then 4 else #tabs
	local wide = (INNER - (across - 1) * 4) / across
	local under = math.ceil(#tabs / across) * 34 - 4
	for i, tab in tabs do
		local on = tab == lookTab
		local button = Theme.button({
			Name = `Tab_{tab}`,
			Text = if tab == "plate" and car.class == "craft" then "Name" else TAB_NAMES[tab],
			TextSize = 13,
			Size = UDim2.fromOffset(wide, 30),
			Position = UDim2.fromOffset(((i - 1) % across) * (wide + 4), ((i - 1) // across) * 34),
			BackgroundColor3 = if on then C.Accent else C.PanelRaised,
			TextColor3 = if on then C.OnAccent else C.Text,
			Parent = extras,
		})
		button.Activated:Connect(function()
			lookTab, tryLook, tryPaint, typed, scrolled = tab, nil, nil, nil, 0
			setStatus("")
			paint()
		end)
	end
	local note = Theme.label({ Name = "Note", TextSize = 13, TextColor3 = C.TextDim, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 268), Parent = extras })

	if lookTab == "paint" then
		paintColors(view, car, under + 16)
		local pick = tryPaint
		local price, money = if body then Config.BodyShop.PaintPrice else view.paintPrice, if body then "dirty" else "clean"
		note.Text = "Police who saw it in the old color won't know it in the new one."
		if not pick then
			setAction("Tap a color to see it", false)
		elseif (if body then view.dirty else view.clean) < price then
			setAction(`Paint costs {Theme.money(price)} {money}`, false)
		else
			setAction(`Paint it · {Theme.money(price)}`, true, function()
				attempt(function()
					return (if body then bodyPaint else buyPaint):InvokeServer(pick, car.type)
				end, function()
					tryPaint = nil
					HudController.notify("cash", "New paint", `-{Theme.money(price)} {money}. Your {car.type} comes in it next time you bring it out.`, 5)
					return "Painted, for next time you bring it out"
				end)
			end)
		end
		return
	elseif lookTab == "plate" then
		paintPlate(view, item, car, under + 16, note)
		return
	end
	local l = looks :: LooksView
	local on = Looks.on(l.worn[item.type], lookTab)
	local chosen = Looks.get(tryLook) or on
	local offered = offers(l, lookTab, item.type)
	local list = Theme.new("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(-3, under + 8),
		Size = UDim2.fromOffset(INNER + 14, 264 - under),
		CanvasSize = UDim2.fromOffset(0, math.ceil(#offered / 2) * 49 + 2),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = C.TextDim,
		Parent = extras,
	}) :: ScrollingFrame
	list.CanvasPosition = Vector2.new(0, scrolled)
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		scrolled = list.CanvasPosition.Y
	end)
	local cell = (INNER - 8) / 2
	local i = 0
	for _, look in offered do
		local mine = l.unlocked[look.id]
		local feat = Feats.forLook(look.id)
		local picked = chosen == look
		local tile = Theme.button({
			Name = look.id,
			Text = "",
			Size = UDim2.fromOffset(cell, 42),
			Position = UDim2.fromOffset(3 + (i % 2) * (cell + 8), 3 + (i // 2) * 49),
			BackgroundColor3 = if picked then C.Accent else C.PanelRaised,
			Parent = list,
		})
		i += 1
		Theme.owned(tile, mine)
		local left = 10
		if look.color then
			local dot = Theme.new("Frame", { BackgroundColor3 = look.color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(16, 16), Parent = tile }, { Theme.corner(8), Theme.ink(2) })
			local other = look.second or look.pulse
			if other or look.cycle then
				-- (both its colors, or all of them)
				dot.BackgroundColor3 = Color3.new(1, 1, 1)
				local keys = {}
				if look.cycle then
					for k = 0, 6 do
						table.insert(keys, ColorSequenceKeypoint.new(k / 6, Color3.fromHSV(k / 6 % 1, 0.7, 1)))
					end
				else
					keys = { ColorSequenceKeypoint.new(0, look.color), ColorSequenceKeypoint.new(0.49, look.color), ColorSequenceKeypoint.new(0.51, other :: Color3), ColorSequenceKeypoint.new(1, other :: Color3) }
				end
				Theme.new("UIGradient", { Color = ColorSequence.new(keys), Parent = dot })
			end
			left = 34
		end
		Theme.label({ Text = look.name, TextSize = 14, TextColor3 = if picked then C.OnAccent else C.Text, Size = UDim2.new(1, -left - 6, 0, 18), Position = UDim2.fromOffset(left, 4), Parent = tile })
		Theme.label({
			-- (one that's theirs keeps its price, or its feat, and turns green)
			Text = (if not mine and lockOf(look.rank) then `{Theme.money(look.price or 0)} · {Unlocks.name(look.rank)}` elseif look.price or not feat then priced(look.price)
				elseif mine then `{feat.goal}/{feat.goal} · {feat.name}`
				else `{l.progress[look.id] or 0}/{feat.goal} · {feat.name}`) .. (if look == on then " · on" else ""),
			TextSize = 11,
			TextColor3 = if picked then (if mine then OWNED else C.OnAccent) elseif mine then C.Cash else C.TextDim,
			Size = UDim2.new(1, -left - 6, 0, 14),
			Position = UDim2.fromOffset(left, 22),
			Parent = tile,
		})
		tile.Activated:Connect(function()
			tryLook = if look == on then nil else look.id
			setStatus("")
			if look.slot == "horn" then
				HornController.play(look.id)
			end
			paint()
		end)
	end
	local feat = Feats.forLook(chosen.id)
	local mine = l.unlocked[chosen.id]
	note.Text = if not mine and feat then `{feat.text} to earn it. It's never sold.` elseif lookTab == "flame" then (if chosen.color then "Shows on a boost, and when you lift off the gas at speed." else "What it comes with. Shows on a boost.") elseif lookTab == "smoke" then (if car.class == "craft" then "Trails off the wingtips whenever you bank." else "Off the back tires whenever they slide.") elseif body then "Just for looks. Once it's yours, it goes on everything you own that takes it." else "Just for looks. Once it's yours, it goes on every car you own."
	if chosen == on then
		setAction("It's on", false)
	elseif not mine and needsRank(chosen.rank) then
		return
	elseif not mine and not chosen.price then
		setAction("Not yours yet", false)
	elseif not mine and (if body then view.dirty else view.clean) < chosen.price :: number then
		setAction(`{Theme.money(chosen.price :: number)} · {Theme.money(chosen.price :: number - (if body then view.dirty else view.clean))} short`, false)
	else
		setAction(if mine then "Put it on" else `Buy · {Theme.money(chosen.price :: number)}`, true, function()
			attempt(function()
				return (if body then bodyLook else setLook):InvokeServer(item.type, chosen.id, if mine then nil else chosen.price)
			end, function()
				tryLook = nil
				return if mine then "It's on" else `{chosen.name} is yours, and on your {item.type}`
			end)
		end)
	end
end

-- The garage's parts: a tab for each place on the car, and what goes there. The one tapped shows in
-- the bars; the big button fits it, or takes it off.
local garageTab = "engine"
-- at the body shop: whether it's the upgrades that are open, rather than the looks
local upgrading = false
local function paintMods(view: DealerView, item: Item)
	local car = item.car :: CarView
	discount = view.discount or 0
	local function fits(id: string): boolean
		local part = (PARTS :: any)[id]
		return not part or ((not part.Class or part.Class == car.class) and not (part.NotBike and car.class == "bike"))
	end
	local tabs = {}
	for _, slot in Config.Dealership.Slots do
		for _, id in slot.Parts do
			if fits(id) then
				table.insert(tabs, slot)
				break
			end
		end
	end
	local found = false
	for _, slot in tabs do
		found = found or slot.Id == garageTab
	end
	if not found then
		garageTab = tabs[1].Id
	end
	local wide = (INNER - (#tabs - 1) * 4) / #tabs
	for i, slot in tabs do
		local on = slot.Id == garageTab
		local button = Theme.button({
			Name = `Tab_{slot.Id}`,
			Text = slot.Name,
			TextSize = 12,
			Size = UDim2.fromOffset(wide, 28),
			Position = UDim2.fromOffset((i - 1) * (wide + 4), 0),
			BackgroundColor3 = if on then C.Accent else C.PanelRaised,
			TextColor3 = if on then C.OnAccent else C.Text,
			Parent = extras,
		})
		button.Activated:Connect(function()
			garageTab, tryMod = slot.Id, nil
			setStatus("")
			paint()
		end)
	end
	local i = 0
	local cell = (INNER - 8) / 2
	local pick
	for _, mod in GARAGE_MODS do
		if mod.slot ~= garageTab or not fits(mod.id) then
			continue
		end
		local has, kept = item.mods[mod.id] == true, item.mods[mod.id] == false
		local chosen = tryMod == mod.id
		local lock = if has or kept then nil else lockOf(Unlocks.part(mod.id))
		pick = if chosen then mod else pick
		local tile = Theme.button({
			Name = `Mod_{mod.id}`,
			Text = "",
			Size = UDim2.fromOffset(cell, 36),
			Position = UDim2.fromOffset((i % 2) * (cell + 8), 36 + (i // 2) * 42),
			BackgroundColor3 = if chosen then C.Accent elseif has then C.PanelRaised:Lerp(C.Cash, 0.28) else C.PanelRaised,
			Parent = extras,
		})
		i += 1
		-- (theirs, on the car or off it; tinted too while it's on)
		Theme.owned(tile, has or kept)
		Theme.label({ Text = mod.name, TextSize = 13, TextColor3 = if chosen then C.OnAccent else C.Text, Size = UDim2.new(1, -62, 1, 0), Position = UDim2.fromOffset(10, 0), Parent = tile })
		Theme.label({
			Text = if lock then Unlocks.name(lock) else Theme.money(modPrice(mod.id)),
			TextSize = 12,
			TextColor3 = if lock then (if chosen then C.OnAccent else Unlocks.color(lock)) elseif chosen then (if has or kept then OWNED else C.OnAccent) elseif has or kept then C.Cash else C.TextDim,
			TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.fromOffset(56, 36),
			Position = UDim2.new(1, -64, 0, 0),
			Parent = tile,
		})
		tile.Activated:Connect(function()
			tryMod = if chosen then nil else mod.id
			setStatus("")
			paint()
		end)
	end
	if not pick then
		blurbLabel.Text = if discount > 0 then `Your syndicate's workshop takes {math.floor(discount * 100 + 0.5)}% off parts.` else "Every part gives something up. The bars show what."
		setAction("Pick a part", false)
		return
	end
	local id, name = pick.id, pick.name
	local on, kept = item.mods[id] == true, item.mods[id] == false
	blurbLabel.Text = pick.blurb
	local price = modPrice(id)
	if not on and not kept and needsRank(Unlocks.part(id)) then
		return
	end
	if not on and not kept and view.dirty < price then
		setAction(`Costs {Theme.money(price)} dirty`, false)
		return
	end
	setAction(if on then "Take it off" elseif kept then "Put it back on" else `Fit it · {Theme.money(price)}`, true, function()
		attempt(function()
			return buyMod:InvokeServer(item.type, id)
		end, function()
			tryMod = nil
			if not on and not kept then
				HudController.notify("cash", `{name} fitted to your {item.type}`, `-{Theme.money(price)} dirty. It's yours to swap from now on.`, 6)
			end
			return if on then `{name} off. It's here when you want it.` else `{name} fitted`
		end)
	end)
end

local function paintBuying(view: DealerView, item: Item)
	local car = item.car :: CarView
	if car.owned then
		paintLooks(view, item, car)
		return
	end
	paintColors(view, car, 0)
	Theme.label({ Text = "Once it's yours you can paint it and change its looks here.", TextSize = 13, TextColor3 = C.TextDim, TextWrapped = true, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 60), Parent = extras })
	if needsRank(Unlocks.car(car.type)) then
		return
	elseif view.clean < car.price then
		setAction(`{Theme.money(car.price)} · {Theme.money(car.price - view.clean)} short`, false)
	else
		setAction(`Buy · {Theme.money(car.price)}`, true, function()
			attempt(function()
				return buyCar:InvokeServer(car.type)
			end, function()
				HudController.notify("cash", `Bought a {car.type}`, `-{Theme.money(car.price)} clean. Bring it out at any parking lot's car kiosk.`, 6)
				return `The {car.type} is yours. Bring it out at any car kiosk.`
			end)
		end)
	end
end

local function paintCraft(view: DealerView, item: Item)
	local c = item.craft :: CraftView
	local what = string.lower(c.type)
	if not c.owned and needsRank(Unlocks.car(c.type)) then
		return
	elseif not c.owned and view.clean < c.price then
		setAction(`{Theme.money(c.price)} · {Theme.money(c.price - view.clean)} short`, false)
	elseif not c.owned then
		setAction(`Buy · {Theme.money(c.price)}`, true, function()
			attempt(function()
				return buyCar:InvokeServer(c.type)
			end, function()
				HudController.notify("cash", `Bought a {what}`, `-{Theme.money(c.price)} clean. Take it out right here whenever you need it.`, 6)
				return `The {what} is yours. Take it out right here.`
			end)
		end)
	elseif c.wrecked then
		setStatus(`Your {what} is wrecked.`, C.Danger)
		setAction(`Repair · {Theme.money(c.repairPrice)}`, view.clean >= c.repairPrice, function()
			attempt(function()
				return repairCraft:InvokeServer(c.type)
			end, function()
				HudController.notify("cash", `{c.type} repaired`, `-{Theme.money(c.repairPrice)} clean. It's ready to go out.`, 5)
				return "Good as new"
			end)
		end)
	else
		setAction(`Take the {what} out`, true, function()
			attempt(function()
				return takeOutCraft:InvokeServer(c.type)
			end, function()
				DealerController.close()
				return nil
			end)
		end)
	end
end

local function paintKiosk(item: Item)
	setAction("Bring it out", true, function()
		attempt(function()
			return kioskTakeOut:InvokeServer(item.type)
		end, function()
			DealerController.close()
			return nil
		end)
	end)
end

-- A gun: its finishes, a tap each to see one on it, a go on the range, and the big button to buy the
-- gun or (once it's theirs) the finish.
local function paintGun(view: GunShopView, item: Item)
	local gun = item.gun :: GunView
	local chosen = GunFinishes.get(tryFinish or gun.finish) or GunFinishes.List[1]
	local mine = view.finishes[chosen.id] == true
	Theme.caption("Finish", { TextSize = 12, Size = UDim2.fromOffset(70, 14), Parent = extras })
	Theme.label({
		Name = "FinishName",
		Text = if chosen.price == 0 then chosen.name else `{chosen.name} · {Theme.money(chosen.price)}`,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = if mine then C.Cash else C.TextDim,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(1, -74, 0, 14),
		Parent = extras,
	})
	local wide = (INNER - (#GunFinishes.List - 1) * 6) / #GunFinishes.List
	for i, finish in GunFinishes.List do
		local swatch = Theme.new("TextButton", {
			Name = `Finish_{finish.id}`,
			Text = "",
			BackgroundColor3 = finish.body or C.PanelRaised,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(wide, 30),
			Position = UDim2.fromOffset((i - 1) * (wide + 6), 19),
			Parent = extras,
		}, { Theme.corner(9), Theme.ink(if finish == chosen then 0 else 2) })
		if finish == chosen then
			local ring = swatch:FindFirstChildOfClass("UIStroke") :: UIStroke
			ring.Color, ring.Thickness, ring.Transparency = Color3.new(1, 1, 1), 3, 0
		end
		if view.finishes[finish.id] then
			local edge = swatch:FindFirstChildOfClass("UIStroke") :: UIStroke
			edge.Color, edge.Thickness = C.Cash, if finish == chosen then 4 else 2.5
		end
		-- its stripe and its wood, in a corner each; plain gunmetal has an amber one
		for k, color in { finish.stripe or Color3.fromRGB(255, 184, 76), finish.wood or Color3.fromRGB(150, 100, 64) } do
			Theme.new("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, if k == 1 then -7 else 7, 1, -6), Size = UDim2.fromOffset(12, 6), Parent = swatch }, { Theme.corner(3) })
		end
		swatch.Activated:Connect(function()
			tryFinish = if finish.id == gun.finish then nil else finish.id
			setStatus("")
			paint()
		end)
	end
	if view.range then
		local range = Theme.button({ Name = "Try", Text = "Try it on the range", TextSize = 16, BackgroundColor3 = C.PanelRaised, TextColor3 = C.Text, Position = UDim2.fromOffset(0, 57), Size = UDim2.new(1, 0, 0, 32), Parent = extras })
		range.Activated:Connect(function()
			attempt(function()
				return tryGun:InvokeServer(gun.id)
			end, function()
				DealerController.close()
				-- (looking down the lane)
				local character, camera = player.Character, workspace.CurrentCamera
				if character and camera then
					task.wait()
					camera.CFrame = character:GetPivot() * CFrame.new(0, 3, 12)
				end
				HudController.notify("info", `The {string.lower(gun.name)}, on the range`, if gun.owned then "Shoot all you like. Nobody hears it in here." else "It's a loan. It goes back when you walk off the range.", 6)
				return nil
			end)
		end)
	end

	-- how many they've got on them, and when that goes up
	local more, count = Unlocks.moreGuns(player:GetAttribute("Rank"))
	Theme.label({
		Name = "Carrying",
		Text = `Carrying {view.carrying} of {view.limit}{if more then ` · {more}s carry {count}` else ""}`,
		TextSize = 13,
		TextColor3 = C.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 94),
		Size = UDim2.new(1, 0, 0, 16),
		Parent = extras,
	})

	if not gun.owned then
		if needsRank(gun.rank) then
			return
		elseif view.dirty < gun.price then
			setAction(`{Theme.money(gun.price)} · {Theme.money(gun.price - view.dirty)} short`, false)
		else
			setAction(`Buy · {Theme.money(gun.price)}`, true, function()
				-- (as the server does it: with no room it takes the pistol's place, or it's put away)
				local fits = view.carrying < view.limit
				for _, other in view.guns do
					fits = fits or (other.id == "Pistol" and other.carried)
				end
				local where = if fits then "It's in your backpack" else "It's put away, since you can't carry any more"
				attempt(function()
					return buyGun:InvokeServer(gun.id, gun.price)
				end, function()
					HudController.notify("cash", `Bought: {gun.name}`, `-{Theme.money(gun.price)} dirty. {where}.`, 6)
					return if fits then "It's yours, and in your backpack" else "It's yours. Put one away to carry it."
				end)
			end)
		end
	elseif chosen.id == gun.finish then
		-- the finish that's on it: the button takes the gun along, or puts it away
		if not gun.carried and view.carrying >= view.limit then
			setLocked(`Carrying {view.carrying} of {view.limit}`, C.HeatLow, `Put one away first{if more then `. {more}s carry {count}.` else "."}`)
			return
		end
		setAction(if gun.carried then "Put it away" else "Carry it", true, function()
			attempt(function()
				return carryGun:InvokeServer(gun.id, not gun.carried)
			end, function()
				return if gun.carried then "Put away. It's still yours." else "It's in your backpack"
			end)
		end)
		if gun.carried then
			action.BackgroundColor3, action.TextColor3 = C.PanelRaised, C.Text
		end
	elseif not mine and view.dirty < chosen.price then
		setAction(`{Theme.money(chosen.price)} · {Theme.money(chosen.price - view.dirty)} short`, false)
	else
		setAction(if mine then "Put it on" else `Buy finish · {Theme.money(chosen.price)}`, true, function()
			attempt(function()
				return setFinish:InvokeServer(gun.id, chosen.id, if mine then nil else chosen.price)
			end, function()
				tryFinish = nil
				return if mine then "It's on" else `{chosen.name} is yours, for every gun you own`
			end)
		end)
	end
end

local function listGuns(view: GunShopView): { Item }
	local list: { Item } = {}
	for _, gun in view.guns do
		local tag = if gun.owned then priced(gun.price) elseif gun.needsRank then gun.needsRank else "For sale"
		table.insert(list, { type = gun.name, tag = tag, owned = gun.owned, need = if gun.owned then nil else lockOf(gun.rank), blurb = gun.blurb, mods = {}, gun = gun })
	end
	return list
end

-- What the mods fitted are called, for a kiosk's blurb.
local function fittedLine(mods: { [string]: boolean }): string
	local names = {}
	for _, mod in GARAGE_MODS do
		if mods[mod.id] then
			table.insert(names, string.lower(mod.name))
		end
	end
	return if #names > 0 then `Fitted: {table.concat(names, ", ")}` else ""
end

local function listItems(view: DealerView): { Item }
	local list: { Item } = {}
	if mode == "craft" then
		local vehicleType = place and place:GetAttribute("VehicleType")
		for _, c in view.craft or {} do
			if c.type == vehicleType then
				table.insert(list, { type = c.type, tag = if c.owned then priced(c.price) elseif c.rankOk then "For sale" else c.rankName, owned = c.owned, need = if c.owned then nil else lockOf(Unlocks.car(c.type)), blurb = CRAFT_BLURB[c.type] or "", mods = {}, craft = c })
			end
		end
		return list
	end
	if mode == "body" then
		for _, c in view.craft or {} do
			if c.owned then
				local car: CarView = { type = c.type, price = c.price, owned = true, boost = false, class = "craft", paint = c.paint, color = c.color }
				table.insert(list, { type = c.type, tag = priced(c.price), owned = true, blurb = "Paint, wraps, glass and a name on the side.", mods = {}, car = car })
			end
		end
	end
	local here = view.shop or Config.Dealership.DefaultShop
	for _, car in view.cars do
		-- (v0.10 a showroom sells only its own cars: Pinehaven Motors, or Joule Exotics' supercars)
		local shown = if mode == "dealer" then (car.shop or Config.Dealership.DefaultShop) == here else car.owned
		if shown then
			local mods = table.clone(car.mods or {})
			if car.boost then
				mods.boost = true
			end
			local fitted = fittedLine(mods)
			local need = if car.owned then nil else lockOf(Unlocks.car(car.type))
			-- (cars before craft)
			local at = #list + 1
			while mode == "body" and at > 1 and (list[at - 1].car :: CarView).class == "craft" do
				at -= 1
			end
			table.insert(list, at, {
				type = car.type,
				owned = car.owned and (mode == "dealer" or mode == "body"),
				need = need,
				tag = if car.owned and (mode == "dealer" or mode == "body") then priced(car.price) elseif need then Unlocks.name(need) elseif car.class == "supercar" then "Supercar" elseif car.class == "bike" then "Two wheels" elseif car.type == "Van" then "Hauler" else "Everyday",
				blurb = if mode == "body" then "Looks you won't find at a showroom. Dirty cash only." elseif mode ~= "dealer" and fitted ~= "" then fitted else (car.blurb or ""),
				-- a new one comes stock
				mods = if mode == "dealer" then {} else mods,
				car = car,
			})
		end
	end
	return list
end

local function carColor(view: DealerView, item: Item): Color3
	return if tryPaint then Palette.CarColors[tryPaint] elseif item.car then item.car.color else view.color
end

-- Fills the panel in for the vehicle on show.
paint = function()
	local view, item = latest, items[index]
	if not view or not item or not mode then
		return
	end
	nameLabel.Text = item.type
	navName.Text = item.type
	navCount.Text = if #items > 1 then `{index} of {#items}` else ""
	tagChip.Text = string.upper(item.tag)
	tagChip.TextColor3 = if item.owned then C.Cash elseif item.need then Unlocks.color(item.need) else C.TextDim
	Theme.owned(panel, item.owned == true or (item.car ~= nil and item.car.owned))
	blurbLabel.Text = item.blurb
	local dirty = mode == "garage" or mode == "guns" or mode == "body"
	wallet.Text = if dirty then `{Theme.money(view.dirty)} dirty` else `{Theme.money(view.clean)} clean`
	wallet.TextColor3 = if dirty then C.HeatLow else C.Cash
	for _, arrow in arrows do
		arrow.Visible = #items > 1
	end
	-- (a car they own shows its looks where the stats go)
	local fits = mode == "body" and item.car ~= nil and item.car.class ~= "craft"
	local parts = mode == "garage" or (fits and upgrading)
	local dressing = (mode == "dealer" or mode == "body") and item.car ~= nil and item.car.owned and not parts
	local down = if mode == "body" then SIDES else 0
	statsPane.Visible = not dressing
	statsPane.Position = UDim2.fromOffset(0, 110 + down)
	-- (a gun has one more stat than anything on wheels)
	local gun = item.gun ~= nil
	statsPane.Size = UDim2.new(1, 0, 0, if gun then 192 else 186)
	for _, row in statRows do
		row.frame.Size = UDim2.new(1, 0, 0, if gun then 21 else 24)
	end
	extras.Position = UDim2.fromOffset(0, (if dressing then 106 elseif gun then 311 else 308) + down)
	sides.Visible = mode == "body"
	for id, button in sideButtons do
		local on = (id == "parts") == parts
		button.BackgroundColor3 = if on then C.Accent else C.PanelRaised
		button.TextColor3 = if on then C.OnAccent elseif id == "parts" and not fits then C.TextDim else C.Text
	end
	extras.Size = UDim2.new(1, 0, 0, if dressing then 306 else 118)
	paintStats(item)
	clearExtras()
	if item.gun and gunsView then
		paintGun(gunsView, item)
		ShowroomStage.dressGun(item.gun.id, tryFinish or item.gun.finish)
		return
	end
	if parts then
		paintMods(view, item)
	elseif mode == "craft" then
		paintCraft(view, item)
	elseif mode == "kiosk" then
		paintKiosk(item)
	else
		paintBuying(view, item)
	end
	dressStage(view, item)
end

local function show(at: number, from: number)
	local view = latest
	if #items == 0 or not view then
		return
	end
	index = (at - 1) % #items + 1
	tryMod, tryLook, tryPaint, tryFinish = nil, nil, nil, nil
	typed, scrolled = nil, 0
	setStatus("")
	local item = items[index]
	if item.gun then
		ShowroomStage.showGun(item.gun.id, item.gun.finish, from)
		paint()
		return
	end
	ShowroomStage.show(item.type, carColor(view, item), item.mods.aero == true, from, if item.car then wornNow(item) else nil, wordsNow(item))
	paint()
end

local function turnTo(by: number)
	if mode and #items > 1 and not busy then
		show(index + by, by)
	end
end

refresh = function()
	local current = mode
	if not current then
		return
	end
	local ok, view, looks = pcall(function()
		if current == "guns" then
			return getGuns:InvokeServer(), nil
		end
		return getDealer:InvokeServer(), getLooks:InvokeServer()
	end)
	if mode ~= current then
		return
	end
	if not ok or typeof(view) ~= "table" then
		setStatus("No signal. Try again.", C.Danger)
		return
	end
	local first = latest == nil
	local held = items[index] and items[index].type
	latest, looksView = view :: any, looks :: any
	gunsView = if current == "guns" then view :: any else nil
	items = if gunsView then listGuns(gunsView) else listItems(view :: any)
	if #items == 0 then
		nameLabel.Text = "Nothing here"
		blurbLabel.Text = if current == "craft" then "The office is closed." else "You don't own a car yet. Buy one at Pinehaven Motors."
		setAction("Close", true, DealerController.close)
		return
	end
	index = 1
	for i, item in items do
		index = if item.type == held then i else index
	end
	if first then
		show(index, 1)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = action
		end
	else
		paint()
	end
end

---------------------------------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------------------------------

-- Fits the panel and the vehicle to the screen: side by side, or one over the other on a tall one.
local function layout()
	local space = gui.AbsoluteSize
	if space.X < 1 or space.Y < 1 then
		return
	end
	if space.X > space.Y * 1.1 then
		local scale = math.clamp(math.min((space.Y - 32) / height, space.X * 0.42 / WIDTH), 0.5, 1.25)
		panelScale.Scale = scale
		panel.AnchorPoint = Vector2.new(0, 0.5)
		panel.Position = UDim2.new(0, math.max(16, space.X * 0.03), 0.5, 0)
		local taken = (math.max(16, space.X * 0.03) + WIDTH * scale + 12) / space.X
		nav.Position = UDim2.new(taken + (1 - taken) / 2, 0, 1, -18)
		navScale.Scale = math.clamp(scale, 0.7, 1.15)
		-- (a little over the middle, clear of its name)
		ShowroomStage.frame(taken, 0.1, 1 - taken, 0.72)
	else
		local scale = math.clamp(math.min((space.X - 24) / WIDTH, space.Y * 0.56 / height), 0.5, 1.4)
		panelScale.Scale = scale
		panel.AnchorPoint = Vector2.new(0.5, 1)
		panel.Position = UDim2.new(0.5, 0, 1, -12)
		local taken = (height * scale + 24) / space.Y
		nav.Position = UDim2.new(0.5, 0, 1 - taken, -4)
		navScale.Scale = math.clamp(scale, 0.7, 1)
		ShowroomStage.frame(0, taken + 0.07, 0.94, (1 - taken) * 0.8)
	end
end

-- Clears the screen of the rest of the game and holds the character still. Returns what undoes it.
local function clearScreen(): () -> ()
	local hidden: { ScreenGui } = {}
	for _, other in player:WaitForChild("PlayerGui"):GetChildren() do
		if other:IsA("ScreenGui") and other ~= gui and other.Enabled then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	local core: { Enum.CoreGuiType } = {}
	for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat, Enum.CoreGuiType.Backpack } do
		if StarterGui:GetCoreGuiEnabled(kind) then
			table.insert(core, kind)
			StarterGui:SetCoreGuiEnabled(kind, false)
		end
	end
	local prompts = ProximityPromptService.Enabled
	ProximityPromptService.Enabled = false
	local touch = GuiService.TouchControlsEnabled
	GuiService.TouchControlsEnabled = false
	-- (held on this client only; the server still sees where it stands)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and root.Anchored then
		root = nil
	end
	if root then
		root.Anchored = true
	end
	return function()
		for _, other in hidden do
			other.Enabled = true
		end
		for _, kind in core do
			StarterGui:SetCoreGuiEnabled(kind, true)
		end
		ProximityPromptService.Enabled = prompts
		GuiService.TouchControlsEnabled = touch
		if root then
			root.Anchored = false
		end
	end
end

function DealerController.open(which: Mode, at: BasePart?)
	if mode then
		return
	end
	mode, place = which, at
	latest, items, index = nil, {}, 1
	tryPaint, tryMod, tryLook, lookTab = nil, nil, nil, "paint"
	tryFinish, gunsView = nil, nil
	typed, scrolled = nil, 0
	local shop = at and (at:GetAttribute("Shop") :: string?)
	local lot = at and (at:GetAttribute("Lot") :: string?)
	shopLabel.Text = string.upper(
		if which == "garage" then "Auto repair"
			elseif which == "guns" then Config.GunShop.Name
			elseif which == "body" then Config.BodyShop.Name
			elseif which == "craft" then lot or "Office"
			elseif which == "kiosk" then lot or "Parking"
			else shop or Config.Dealership.DefaultShop
	)
	nameLabel.Text, navName.Text, navCount.Text, tagChip.Text, blurbLabel.Text, wallet.Text = "", "", "", "", "", ""
	for _, row in statRows do
		row.frame.Visible = false
	end
	clearExtras()
	setAction("...", false)
	setStatus("")
	hint.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "Right stick to turn it" elseif which == "guns" or which == "body" then "Swipe for the next, drag to turn it" else "Drag to turn it"
	putBack = clearScreen()
	height = if which == "body" then TALL + SIDES elseif which == "dealer" or which == "garage" or which == "guns" then TALL else SHORT
	sides.Visible, upgrading = false, false
	statsPane.Position = UDim2.fromOffset(0, 110)
	Theme.owned(panel, false)
	panel.Size = UDim2.fromOffset(WIDTH, height)
	extras.Visible = height >= TALL
	layout()
	gui.Enabled = true
	local exotics = shop ~= nil and shop ~= Config.Dealership.DefaultShop
	ShowroomStage.open({
		accent = ACCENT[if which == "dealer" and exotics then "exotics" else which],
		den = which == "guns" or which == "body",
		water = which == "craft" and at ~= nil and at:GetAttribute("VehicleType") == "Boat",
	})
	task.spawn(refresh)
end

function DealerController.close()
	if not mode then
		return
	end
	mode, place, latest = nil, nil, nil
	gui.Enabled = false
	GuiService.SelectedObject = nil
	ShowroomStage.close()
	if putBack then
		putBack()
		putBack = nil
	end
end

function DealerController.isOpen(): boolean
	return mode ~= nil
end

---------------------------------------------------------------------------------------------------
-- Building it
---------------------------------------------------------------------------------------------------

-- A fat arrowhead of two bars pointing right (1) or left (-1).
local function chevron(parent: GuiObject, side: number)
	for _, up in { -1, 1 } do
		Theme.new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, side * 1, 0.5, up * 5.5),
			Size = UDim2.fromOffset(18, 6),
			Rotation = -45 * up * side,
			Parent = parent,
		}, { Theme.corner(3) })
	end
end

local function buildPanel()
	panel = Theme.panel({ Name = "Panel", Active = true, Size = UDim2.fromOffset(WIDTH, TALL), BackgroundTransparency = 0.06, Parent = gui })
	panelScale = Theme.new("UIScale", { Parent = panel })
	Theme.padding(18, 16).Parent = panel
	shopLabel = Theme.caption("", { TextSize = 13, Size = UDim2.new(1, -130, 0, 16), Parent = panel })
	wallet = Theme.label({ TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(150, 16), Parent = panel })
	-- (long names shrink to fit, here and under the stage)
	nameLabel = Theme.label({ Font = F.Display, TextScaled = true, Size = UDim2.new(1, -96, 0, 40), Position = UDim2.fromOffset(0, 24), Parent = panel })
	Theme.new("UITextSizeConstraint", { MaxTextSize = 38, Parent = nameLabel })
	tagChip = Theme.label({
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Track,
		AutomaticSize = Enum.AutomaticSize.X,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 33),
		Size = UDim2.fromOffset(0, 22),
		Parent = panel,
	})
	Theme.corner(11).Parent = tagChip
	Theme.padding(10, 0).Parent = tagChip
	blurbLabel = Theme.label({ TextSize = 14, TextColor3 = C.TextDim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 68), Parent = panel })

	-- the stats: a name, five segments and the figure
	local stats: Frame = Theme.new("Frame", { Name = "Stats", BackgroundColor3 = C.Ink, BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 186), Position = UDim2.fromOffset(0, 110), Parent = panel }, { Theme.corner(12), Theme.padding(12, 9) })
	statsPane = stats
	Theme.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, VerticalFlex = Enum.UIFlexAlignment.SpaceBetween, Parent = stats })
	for i = 1, 8 do
		local frame = Theme.new("Frame", { Name = `Stat{i}`, LayoutOrder = i, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), Parent = stats })
		local name = Theme.label({ TextSize = 15, Size = UDim2.new(0, 104, 1, 0), Parent = frame })
		local segments = {}
		for k = 1, 5 do
			table.insert(segments, Theme.new("Frame", { Name = `Bar{k}`, BorderSizePixel = 0, BackgroundColor3 = C.Track, Size = UDim2.fromOffset(18, 13), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 106 + (k - 1) * 21, 0.5, 0), Parent = frame }, { Theme.corner(4) }))
		end
		local text = Theme.label({ TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 96, 1, 0), Parent = frame })
		table.insert(statRows, { frame = frame, name = name, text = text, segments = segments })
	end

	-- the body shop: its looks, or what the garage fits
	sides = Theme.new("Frame", { Name = "Sides", BackgroundTransparency = 1, Visible = false, Size = UDim2.new(1, 0, 0, 32), Position = UDim2.fromOffset(0, 106), Parent = panel })
	for i, side in { { "looks", "Looks" }, { "parts", "Upgrades" } } do
		local button = Theme.button({ Name = side[1], Text = side[2], TextSize = 15, Size = UDim2.new(0.5, -3, 1, 0), Position = UDim2.new((i - 1) * 0.5, if i == 1 then 0 else 3, 0, 0), Parent = sides })
		sideButtons[side[1]] = button
		button.Activated:Connect(function()
			local item = items[index]
			if busy or not item then
				return
			elseif side[1] == "parts" and item.car and item.car.class == "craft" then
				setStatus("Upgrades are for cars.")
				return
			end
			upgrading = side[1] == "parts"
			tryMod, tryLook, tryPaint = nil, nil, nil
			setStatus("")
			paint()
		end)
	end

	extras = Theme.new("Frame", { Name = "Extras", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 118), Position = UDim2.fromOffset(0, 308), Parent = panel })
	statusLabel = Theme.label({ TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -56), Size = UDim2.new(1, 0, 0, 16), Parent = panel })
	action = Theme.button({ Name = "Action", TextSize = 21, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 50), Parent = panel })
	actionLock = Theme.new("Frame", { Name = "Lock", BackgroundTransparency = 1, Visible = false, AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(22, 22), Parent = action })
	action.Activated:Connect(function()
		if onAction and not busy then
			onAction()
		end
	end)
end

local function buildStageControls()
	-- the whole screen behind the panel turns the vehicle
	local pad = Theme.new("TextButton", { Name = "TurnPad", Text = "", AutoButtonColor = false, Selectable = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = gui })
	local dragging: InputObject? = nil
	local last = Vector3.zero
	local began, beganAt = Vector3.zero, 0
	pad.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, last = input, input.Position
			began, beganAt = input.Position, 0
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local held = dragging
		if not mode then
			return
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			ShowroomStage.zoom(if input.Position.Z > 0 then 0.9 else 1.1)
		elseif held and (input == held or (held.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			local moved = input.Position - last
			last = input.Position
			beganAt = if beganAt == 0 and moved.Magnitude > 1 then os.clock() else beganAt
			ShowroomStage.turn(moved.X, moved.Y)
			hint.Visible = false
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == dragging or input.UserInputType == Enum.UserInputType.MouseButton1 then
			-- a quick flick across goes to the next gun, or car at the body shop (a slower drag turned it)
			local flick = last - began
			if dragging and (mode == "guns" or mode == "body") and os.clock() - beganAt < 0.45 and math.abs(flick.X) > 60 and math.abs(flick.X) > math.abs(flick.Y) * 2 then
				turnTo(if flick.X < 0 then 1 else -1)
			end
			dragging = nil
		end
	end)
	local pinched = 1
	pad.TouchPinch:Connect(function(_, scale: number, _, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			pinched = 1
		end
		dragging = nil
		ShowroomStage.zoom(pinched / math.max(scale, 0.01))
		pinched = scale
	end)
	-- a gamepad's right stick
	RunService.Heartbeat:Connect(function(dt)
		if not mode or UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
			return
		end
		for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if input.KeyCode == Enum.KeyCode.Thumbstick2 and input.Position.Magnitude > 0.2 then
				ShowroomStage.turn(input.Position.X * dt * 320, -input.Position.Y * dt * 320)
			end
		end
	end)

	-- under it: the arrows with its name between them
	nav = Theme.new("Frame", { Name = "Nav", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(340, 72), Parent = gui })
	navScale = Theme.new("UIScale", { Parent = nav })
	navName = Theme.label({ Font = F.Display, TextScaled = true, TextStrokeTransparency = 0, TextStrokeColor3 = C.Ink, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -120, 0, 34), Position = UDim2.fromOffset(60, 0), Parent = nav })
	Theme.new("UITextSizeConstraint", { MaxTextSize = 32, Parent = navName })
	navCount = Theme.label({ TextSize = 14, TextStrokeTransparency = 0.4, TextStrokeColor3 = C.Ink, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -120, 0, 16), Position = UDim2.fromOffset(60, 34), Parent = nav })
	hint = Theme.label({ TextSize = 13, TextColor3 = C.TextDim, TextStrokeTransparency = 0.5, TextStrokeColor3 = C.Ink, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -120, 0, 16), Position = UDim2.fromOffset(60, 53), Parent = nav })
	for _, side in { -1, 1 } do
		local arrow = Theme.button({
			Name = if side == 1 then "Next" else "Previous",
			Text = "",
			BackgroundColor3 = C.Police,
			AnchorPoint = Vector2.new(if side == 1 then 1 else 0, 0),
			Position = UDim2.fromScale(if side == 1 then 1 else 0, 0),
			Size = UDim2.fromOffset(54, 54),
			Parent = nav,
		})
		chevron(arrow, side)
		arrow.Activated:Connect(function()
			turnTo(side)
		end)
		table.insert(arrows, arrow)
	end

	close = Theme.button({
		Name = "Close",
		Text = "Close",
		TextSize = 18,
		BackgroundColor3 = C.HeatHigh,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 16),
		Size = UDim2.fromOffset(92, 42),
		Parent = gui,
	})
	close.Activated:Connect(DealerController.close)
end

-- Its keys: the arrows for the next and last one, and out.
local KEYS: { [Enum.KeyCode]: () -> () } = {
	[Enum.KeyCode.Right] = function()
		turnTo(1)
	end,
	[Enum.KeyCode.D] = function()
		turnTo(1)
	end,
	[Enum.KeyCode.ButtonR1] = function()
		turnTo(1)
	end,
	[Enum.KeyCode.Left] = function()
		turnTo(-1)
	end,
	[Enum.KeyCode.A] = function()
		turnTo(-1)
	end,
	[Enum.KeyCode.ButtonL1] = function()
		turnTo(-1)
	end,
	[Enum.KeyCode.Escape] = function()
		DealerController.close()
	end,
	[Enum.KeyCode.Backspace] = function()
		DealerController.close()
	end,
	[Enum.KeyCode.ButtonB] = function()
		DealerController.close()
	end,
}

local TAG_OF: { [string]: string } = {
	dealer = Config.Tags.Dealer,
	garage = Config.Tags.ChopShop,
	craft = Config.Tags.CraftDealer,
	kiosk = Config.Tags.CarKiosk,
	guns = Config.Tags.GunCounter,
	body = Config.Tags.BodyCounter,
}

-- Anything that happens to the player while they look puts them back in the street.
local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 20) :: Humanoid?
	if not humanoid then
		return
	end
	local health = humanoid.Health
	humanoid.HealthChanged:Connect(function(now)
		if now < health - 0.5 then
			DealerController.close()
		end
		health = now
	end)
	humanoid.Died:Connect(DealerController.close)
end

function DealerController.init()
	gui = Theme.new("ScreenGui", {
		Name = "Dealer",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 15,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	buildStageControls()
	buildPanel()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if mode then
			layout()
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local parent = prompt.Parent
		if not parent or not parent:IsA("BasePart") then
			return
		end
		for which, tag in TAG_OF do
			if CollectionService:HasTag(parent, tag) then
				DealerController.open(which :: Mode, parent)
				return
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		-- (not while a plate's being typed)
		local run = if mode and not UserInputService:GetFocusedTextBox() then KEYS[input.KeyCode] else nil
		if run then
			run()
		end
	end)
	player:GetAttributeChangedSignal("JailSeconds"):Connect(DealerController.close)
	player.CharacterAdded:Connect(watch)
	player.CharacterRemoving:Connect(DealerController.close)
	if player.Character then
		task.spawn(watch, player.Character)
	end
	-- being taken away from the counter closes it
	task.spawn(function()
		while true do
			task.wait(0.5)
			local here = place
			if mode and here then
				local character = player.Character
				if not character or (here.Position - character:GetPivot().Position).Magnitude > Config.Dealership.Reach + 6 then
					DealerController.close()
				end
			end
		end
	end)
end

return DealerController
