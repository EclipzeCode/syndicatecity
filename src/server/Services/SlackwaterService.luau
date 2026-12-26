--!strict
-- Business in Slackwater, in person (Config.Slackwater):
--   the Drowned Anchor   Gil, behind the bar, has a load nobody sensible would carry (high-risk, and it
--                        pays for it), and for a price he knows whose convoy is about to set off
--   Last Chance Pawn     Hester buys everything you're carrying in one go, for more than the phone's fence
--   the night market     stalls on the quay from dusk to dawn (Models tagged Tags.NightStall, attribute
--                        Index). What's on them is new every night, a little cheaper than on the phone, and
--                        yours there and then: nothing to wait for, and nobody to short you
--
-- Gil and Hester are the story's people (Shared/Missions); they talk business when there's nothing of a
-- tale's to talk about (StoryService.setTrade).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Avatars = require(script.Parent.Parent.Jobs.Avatars)
local Items = require(script.Parent.Parent.Market.Items)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local EconomyService = require(script.Parent.EconomyService)
local HuntService = require(script.Parent.HuntService)
local JobService = require(script.Parent.JobService)
local MarketService = require(script.Parent.MarketService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local RookService = require(script.Parent.RookService)
local SideService = require(script.Parent.SideService)
local StoryService = require(script.Parent.StoryService)
local WorldService = require(script.Parent.WorldService)

local BAR, PAWN, NIGHT = Config.Slackwater.Bar, Config.Slackwater.Pawn, Config.Slackwater.NightMarket
local money = SideService.money

type Offer = { item: string, price: number, deal: boolean }

local SlackwaterService = {}

local notice = Remotes.event("Notice")
local rng = Random.new()
-- when each player can next have a job, and a tip (os.clock())
local jobAt: { [Player]: number } = {}
local tipAt: { [Player]: number } = {}
-- what's on the stalls tonight, by stall; nil by day
local tonight: { { Offer } }? = nil
local market: Folder? = nil
-- the tests hold it open or shut
local forced: boolean? = nil

local function hasRank(player: Player, id: string): boolean
	return Goals.index(ProgressionService.rank(player).Id) >= Goals.index(id)
end

local function minutes(untilAt: number?): number
	return math.max(0, math.ceil(((untilAt or 0) - os.clock()) / 60))
end

---------------------------------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------------------------------

local function takeJob(player: Player, contract: any): string
	if minutes(jobAt[player]) > 0 then
		return "One at a time."
	end
	local ok, why = JobService.takeBarJob(player, contract)
	if not ok then
		return `{why}.`
	end
	jobAt[player] = os.clock() + BAR.JobSeconds
	Analytics.event(player, "BarJob", contract.payout)
	return `{contract.pickupName}. They're expecting you. So is everybody else, probably.`
end

-- Pays for word of a convoy, which is on the road by the time they're out of the door.
function SlackwaterService.tip(player: Player): (boolean, string)
	local wait = minutes(tipAt[player])
	if wait > 0 then
		return false, `I've told you all I know. Give it {wait} minutes.`
	elseif not table.find(HuntService.hunters(nil), player) then
		return false, "Tips are for people who can use them. Runners and up, with server events on."
	elseif RookService.isOut() then
		return false, "There's one out right now. Look at your phone. That one's free."
	elseif EconomyService.balance(player, "dirty") < BAR.TipPrice then
		return false, `It's {money(BAR.TipPrice)}, in cash. I've got a family. Of umbrellas.`
	end
	local text = RookService.tip()
	if not text then
		return false, "Quiet night. Nobody's moving anything. Try me later."
	elseif not EconomyService.spend(player, "dirty", BAR.TipPrice, "tip") then
		return false, "Not right now."
	end
	tipAt[player] = os.clock() + BAR.TipSeconds
	Analytics.event(player, "BarTip", BAR.TipPrice)
	return true, text
end

local function bar(player: Player, npc: Model)
	if not hasRank(player, BAR.Rank) then
		StoryService.deal(player, "gil", npc, "I might have work for you. When you're a Runner, and I've heard of you.", { "See you" }, function()
			return nil
		end)
		return
	end
	local options, does = {}, {}
	local contract = if minutes(jobAt[player]) == 0 and not JobService.hasJob(player) then JobService.makeBarJob(player, BAR.PayScale, BAR.RiskScale) else nil
	local line = if contract
		then `There's a load of {string.lower(contract.cargo)} nobody else will touch. {money(contract.payout)} when it lands. The police want it, and anybody can take it off you.`
		elseif JobService.hasJob(player) then "Finish what you've got. Then we'll talk about work."
		else `No work for {minutes(jobAt[player])} minutes. I do hear things, though.`
	if contract then
		table.insert(options, "I'll take it")
		table.insert(does, function()
			return takeJob(player, contract)
		end)
	end
	table.insert(options, `Any convoys? ({money(BAR.TipPrice)})`)
	table.insert(does, function()
		local _, text = SlackwaterService.tip(player)
		return text
	end)
	table.insert(options, "Not today")
	StoryService.deal(player, "gil", npc, line, options, function(index)
		local act = does[index]
		return if act then act() else nil
	end)
end

---------------------------------------------------------------------------------------------------
-- The pawn shop
---------------------------------------------------------------------------------------------------

local function pawn(player: Player, npc: Model)
	local units, worth = MarketService.pawnQuote(player)
	if units == 0 then
		StoryService.deal(player, "hester", npc, "You haven't got anything I want. Bring me watches, jewels, paintings, whatever fell off the back of whatever.", { "See you" }, function()
			return nil
		end)
		return
	end
	StoryService.deal(player, "hester", npc, `Let's see. {units} {if units == 1 then "piece" else "pieces"}. {money(worth)} for the lot, if it's all what it looks like. That's more than your phone would give you.`, { "Sell it all", "Keep it" }, function(index)
		if index ~= 1 then
			return nil
		end
		local ok, result = MarketService.pawn(player)
		if not ok then
			return `{result}.`
		end
		local sale = result :: MarketService.SaleResult
		Analytics.event(player, "Pawned", sale.paid)
		return if sale.fakes > 0
			then `{money(sale.paid)}. {sale.fakes} of those {if sale.fakes == 1 then "was" else "were"} fake, love. You want to pick better friends.`
			else `{money(sale.paid)}. Pleasure. No refunds, no memories.`
	end)
end

---------------------------------------------------------------------------------------------------
-- The night market
---------------------------------------------------------------------------------------------------

local function restock(count: number): { { Offer } }
	local pool = {}
	for _, item in Items.List do
		if not item.shop then
			table.insert(pool, item)
		end
	end
	rng:Shuffle(pool)
	local deal = rng:NextInteger(1, math.min(#pool, count * NIGHT.EachStall))
	local stalls = {}
	for i = 1, count do
		local offers = {}
		for k = 1, NIGHT.EachStall do
			local n = (i - 1) * NIGHT.EachStall + k
			local item = pool[n]
			if item then
				local off = if n == deal then NIGHT.DealOff else NIGHT.Off
				table.insert(offers, { item = item.id, price = math.floor(item.price * (1 - off) / 10 + 0.5) * 10, deal = n == deal })
			end
		end
		table.insert(stalls, offers)
	end
	return stalls
end

-- What's in the crate, or a plain one if the models aren't in (art/blender/slacknight.py).
local function goods(parent: Instance, item: Items.Item, at: CFrame)
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Buildings")
	local template = folder and folder:FindFirstChild(`Night_{item.id}`)
	local model = Instance.new("Model")
	model.Name = `Night_{item.id}`
	for _, child in if template then template:GetChildren() else {} do
		if child:IsA("BasePart") then
			local copy = child:Clone()
			copy.CFrame = at * child.CFrame
			copy.Anchored, copy.CanCollide, copy.CanQuery, copy.CanTouch, copy.CastShadow = true, false, false, false, false
			copy.Parent = model
		end
	end
	if not template then
		local box = PropKit.part(model, "Crate", Vector3.new(1.5, 0.9, 1.1), at * CFrame.new(0, 0.45, 0), item.color)
		box.CanCollide, box.CanQuery = false, false
	end
	model.Parent = parent
end

-- Buys the `k`th thing on stall `i`.
function SlackwaterService.buy(player: Player, i: number, k: number): (boolean, string)
	local offer = tonight and tonight[i] and tonight[i][k]
	if not offer then
		return false, "They've packed up for the night"
	end
	local ok, why = MarketService.buyHere(player, offer.item, offer.price)
	if not ok then
		return false, why or "Not right now"
	end
	local item = Items.get(offer.item) :: Items.Item
	return true, `{item.name}, {money(offer.price)}. It's yours: no waiting, and it does what it says.`
end

local function openUp(stalls: { Model })
	local offers = restock(#stalls)
	local folder = Instance.new("Folder")
	folder.Name = "NightMarket"
	for i, stall in stalls do
		local base = stall:GetPivot()
		local seller = Avatars.make("collector", base * CFrame.new(0, 0, NIGHT.SellerBack), folder)
		seller.Name = "Stallholder"
		-- (not one to go telling the police)
		CollectionService:RemoveTag(seller, "Witness")
		for k, offer in offers[i] do
			local item = Items.get(offer.item) :: Items.Item
			local at = base * CFrame.new((k - (#offers[i] + 1) / 2) * NIGHT.Gap, NIGHT.TableHigh, -0.35)
			goods(folder, item, at)
			-- (on the front of the table, for whoever's in front of it)
			local card = CFrame.new((k - (#offers[i] + 1) / 2) * NIGHT.Gap, NIGHT.TableHigh - 0.95, -NIGHT.TableDeep / 2 - 0.14)
			PropKit.words(folder, Vector3.new(3.1, 0.62, 0.05), base * card * CFrame.new(0, 0.36, 0), string.upper(item.name), Color3.fromRGB(244, 236, 214))
			PropKit.words(folder, Vector3.new(3.1, 0.72, 0.05), base * card * CFrame.new(0, -0.32, 0), if offer.deal then `{money(offer.price)} TONIGHT` else money(offer.price), if offer.deal then Color3.fromRGB(255, 196, 88) else Color3.fromRGB(150, 226, 160))
			local point = PropKit.hidden(folder, "Buy", Vector3.one * 0.4, at * CFrame.new(0, 0.6, -0.6))
			local prompt = PropKit.prompt(point, "NightBuy", `Buy for {money(offer.price)}`, item.name, { hold = 0.5, reach = NIGHT.Reach })
			prompt.Triggered:Connect(function(player)
				local ok, text = SlackwaterService.buy(player, i, k)
				notice:FireClient(player, if ok then "nightMarket" else "info", text)
			end)
		end
	end
	folder.Parent = workspace
	tonight, market = offers, folder
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and (character:GetPivot().Position - stalls[1]:GetPivot().Position).Magnitude < NIGHT.TellReach then
			notice:FireClient(player, "nightMarket", "The night market's open on the quay, until dawn.")
		end
	end
end

local function packUp()
	if market then
		market:Destroy()
	end
	tonight, market = nil, nil
end

local function look()
	local open = if forced ~= nil then forced else WorldService.isNight()
	if open and not tonight then
		local stalls = {}
		for _, stall in CollectionService:GetTagged(Config.Tags.NightStall) do
			if stall:IsA("Model") and stall:IsDescendantOf(workspace) then
				table.insert(stalls, stall)
			end
		end
		table.sort(stalls, function(a, b)
			return (a:GetAttribute("Index") :: number? or 0) < (b:GetAttribute("Index") :: number? or 0)
		end)
		if #stalls > 0 then
			openUp(stalls)
		end
	elseif not open and tonight then
		packUp()
	end
end

function SlackwaterService.init()
	StoryService.setTrade("gil", "I'm after work", bar)
	StoryService.setTrade("hester", "I've got things to sell", pawn)
	Players.PlayerRemoving:Connect(function(player)
		jobAt[player], tipAt[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			look()
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Studio test hooks (Tools.ServerTestsSlack)
---------------------------------------------------------------------------------------------------

-- Open (true), shut (false), or as the clock has it (nil).
function SlackwaterService.debugMarket(open: boolean?)
	forced = open
	look()
end

function SlackwaterService.debugOffers(): { { Offer } }?
	return tonight
end

function SlackwaterService.debugReset(player: Player)
	jobAt[player], tipAt[player] = nil, nil
end

SlackwaterService.debugTakeJob = takeJob

return SlackwaterService
