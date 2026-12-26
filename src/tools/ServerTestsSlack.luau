-- Tests for business in Slackwater (SlackwaterService): the bar, the pawn shop and the night market.
-- Debug:Invoke("slack tests"); one player.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Missions = require(ReplicatedStorage.Shared.Missions)

return function(helpers)
	local check, teleport = helpers.check, helpers.teleport
	local CFG = Config.Slackwater

	local function ruleTests()
		check("the bar pays more than it risks", CFG.Bar.PayScale > CFG.Bar.RiskScale)
		check("a tip costs far less than a convoy carries", CFG.Bar.TipPrice * 4 < Config.Rooks.Convoy.Pay[1])
		check("the night market's cheaper, its deal more so", CFG.NightMarket.Off > 0 and CFG.NightMarket.DealOff > CFG.NightMarket.Off)
		check("Hester pays more than the phone", CFG.Pawn.Scale > 1)
	end

	local function liveTests(services, player)
		local Slack, Market, Goods, Job, Economy, Rook = services.SlackwaterService, services.MarketService, services.GoodsService, services.JobService, services.EconomyService, services.RookService
		local data = services.PlayerDataService.get(player)
		local savedRank, savedRep, savedGoods, savedItems = data.rank, data.streetRep, table.clone(data.goods), table.clone(data.inventory)
		services.GuideService.skip(player)
		services.HeatService.clear(player)
		services.PoliceService.debugReset(player)
		Job.debugFail(player)
		Slack.debugReset(player)
		services.ProgressionService.debugSet(player, 900, "kingpin")
		Economy.grant(player, "dirty", 50000, "test")
		local function dirty(): number
			return Economy.balance(player, "dirty")
		end

		-- everybody's where they should be, indoors
		for _, who in { "gil", "hester" } do
			local place = (Missions.Places :: any)[(Missions.People :: any)[who].place]
			teleport(player, Vector3.new(place.at.X, 5, place.at.Z) + place.look * 7.5)
			local npc = services.StoryService.debugPerson(who)
			local y = npc and npc:GetPivot().Position.Y or 0
			check(`{who}'s behind the counter`, npc ~= nil and y > 1 and y < 8, y)
			services.StoryService.talkTo(player, who)
			local talk = services.StoryService.debugTalk(player)
			check(`{who} has something to say`, talk ~= nil and #talk.last >= 1)
			services.StoryService.answer(player, 0)
		end

		-- the bar
		local offer = Job.makeBarJob(player, CFG.Bar.PayScale, CFG.Bar.RiskScale)
		check("a load, high-risk, with nothing hidden about it", offer ~= nil and offer.highRisk == true and offer.terms == "disclosed" and offer.payout > 0)
		if offer then
			Slack.debugTakeJob(player, offer)
			check("taken", Job.hasJob(player))
			check("one at a time", not (Job.takeBarJob(player, offer)))
			Job.debugFail(player)
			local other = Job.makeBarJob(player, CFG.Bar.PayScale, CFG.Bar.RiskScale)
			Slack.debugTakeJob(player, other)
			check("and not another straight after", not Job.hasJob(player))
		end
		Rook.debugPause(false)
		local before = dirty()
		local told, text = Slack.tip(player)
		check("word of a convoy, and there it is", told and Rook.isOut() and dirty() == before - CFG.Bar.TipPrice, text)
		check("told once", not (Slack.tip(player)) and dirty() == before - CFG.Bar.TipPrice)
		Slack.debugReset(player)
		check("nothing to pay for one that's out already", not (Slack.tip(player)) and dirty() == before - CFG.Bar.TipPrice)
		Rook.debugPause(true)

		-- the pawn shop
		table.clear(data.goods)
		check("nothing to pawn", not (Market.pawn(player)))
		Goods.add(player, "watch", 2)
		Goods.add(player, "watch:fake", 1)
		local units, worth = Market.pawnQuote(player)
		check("a quote for the lot", units == 3 and worth > 0, worth)
		before = dirty()
		local ok, sale = Market.pawn(player)
		check("the fake shows once it's sold", ok and sale.sold == 3 and sale.fakes == 1 and sale.paid < worth, ok and sale.paid or sale)
		check("paid what she said", ok and dirty() == before + sale.paid)
		check("nothing left", (Market.pawnQuote(player)) == 0)

		-- the night market
		check("four stalls", #CollectionService:GetTagged(Config.Tags.NightStall) == 4, #CollectionService:GetTagged(Config.Tags.NightStall))
		Slack.debugMarket(false)
		check("shut by day", workspace:FindFirstChild("NightMarket") == nil and not (Slack.buy(player, 1, 1)))
		Slack.debugMarket(true)
		local offers = Slack.debugOffers()
		check("open", offers ~= nil and #offers == 4 and workspace:FindFirstChild("NightMarket") ~= nil)
		local seen, twice, deals = {}, false, 0
		for _, stall in offers or {} do
			for _, one in stall do
				twice = twice or seen[one.item] == true
				seen[one.item] = true
				deals += if one.deal then 1 else 0
			end
		end
		check("nothing twice, and one deal", not twice and deals == 1, deals)
		table.clear(data.inventory)
		local one = offers[1][1]
		before = dirty()
		local bought, why = Slack.buy(player, 1, 1)
		check("bought, and in hand", bought and data.inventory[one.item] == 1 and dirty() == before - one.price, why)
		services.ProgressionService.debugSet(player, 0, "courier")
		local Items = require(game:GetService("ServerScriptService"):FindFirstChild("Items", true))
		local refused = true
		table.clear(data.inventory)
		for i, stall in offers do
			for k, each in stall do
				if Items.get(each.item).rank then
					refused = refused and not (Slack.buy(player, i, k))
				end
			end
		end
		check("not above your rank", refused)
		Slack.debugMarket(false)
		check("gone by morning", workspace:FindFirstChild("NightMarket") == nil)
		Slack.debugMarket(nil)

		data.goods, data.inventory = savedGoods, savedItems
		Slack.debugReset(player)
		services.ProgressionService.debugSet(player, savedRep, savedRank)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
