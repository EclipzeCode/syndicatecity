-- Tests for hideouts, small stashes and the front business (Jobs/Hideouts, HideoutService).
-- ServerTests passes in its helpers; Debug:Invoke("hideout tests") runs these alone.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Hideouts = require(ServerScriptService.Server.Jobs.Hideouts)

return function(helpers)
	local check, teleport = helpers.check, helpers.teleport
	local CFG = Config.Hideouts
	local FRONT = CFG.Front

	local function near(a, b)
		return math.abs(a - b) < 0.001
	end

	local function ruleTests()
		local place = Hideouts.new()
		local cash, slots = Hideouts.room("warehouse", place)
		check("a warehouse holds the most", cash > (Hideouts.room("office", place)) and (Hideouts.room("office", place)) > (Hideouts.room("cabin", place)))
		place.upgrades.vault = true
		local more, moreSlots = Hideouts.room("warehouse", place)
		check("a vault makes room", more == math.floor(cash * CFG.VaultRoom) and moreSlots == math.floor(slots * CFG.VaultRoom))
		check("the same visit is noticed most at a warehouse, least at a cabin", Hideouts.noticed("warehouse", place, 10) > Hideouts.noticed("office", place, 10)
			and Hideouts.noticed("office", place, 10) > Hideouts.noticed("cabin", place, 10))
		local before = Hideouts.noticed("warehouse", place, 10)
		place.upgrades.lookout = true
		check("a lookout cuts it, and warns earlier", near(Hideouts.noticed("warehouse", place, 10), before * CFG.LookoutFactor) and Hideouts.warning(place) > Hideouts.warning(Hideouts.new()))
		check("a quiet visit draws nothing", Hideouts.visit(0, false, false) == 0 and Hideouts.visit(0, true, false) == CFG.WantedAdd)

		place = Hideouts.new()
		place.suspicion = 50
		check("suspicion fades", near(Hideouts.drift("warehouse", place, 3600), 50 - CFG.FadePerHour))
		place.stash.dirty = CFG.Kinds.warehouse.StashCash
		place.suspicion = 0
		check("but a full warehouse is never forgotten", Hideouts.drift("warehouse", place, 3600 * 10) == CFG.Kinds.warehouse.Floor)
		check("and never raided for being full alone", CFG.Kinds.warehouse.Floor < 100)
		check("nothing happens in no time, and little in little", Hideouts.chance(0.5, 0) == 0 and near(Hideouts.chance(0.5, 3600), 0.5) and Hideouts.chance(0.5, 60) < 0.02)
		check("time away counts for less, up to a point", Hideouts.awayRisk(3600) == 3600 * CFG.OfflineRisk and Hideouts.awayRisk(1e9) == CFG.OfflineMaxHours * 3600)

		local stash = { dirty = 1001, goods = { ["watch:hot"] = 3 }, items = { plates = 1 } }
		local gone, units = Hideouts.seize(stash, 0.5)
		check("half a stash", gone == 500 and units == 3 and stash.dirty == 501 and stash.goods["watch:hot"] == 1 and stash.items.plates == nil, `{gone} {units}`)
		Hideouts.seize(stash, 1)
		check("then all of it", stash.dirty == 0 and next(stash.goods) == nil)

		place = Hideouts.new()
		place.till = 10_000
		local clean, seen = Hideouts.launder(place, 60)
		check("the till runs at its pace, less a cut", clean == math.floor(FRONT.Paces.quiet.PerMinute * (1 - FRONT.Paces.quiet.Cut)) and place.till == 10_000 - FRONT.Paces.quiet.PerMinute and seen == 0, clean)
		Hideouts.launder(place, 1e6)
		check("until it's empty", place.till == 0 and (Hideouts.launder(place, 60)) == 0)
		place.pace, place.till = "busy", FRONT.Till
		clean, seen = Hideouts.launder(place, 60)
		check("busy is faster, dearer and noticed", clean == math.floor(FRONT.Paces.busy.PerMinute * (1 - FRONT.Paces.busy.Cut)) and seen > 0 and FRONT.Paces.busy.Cut > FRONT.Paces.quiet.Cut)
		local total = Hideouts.noticed("office", place, FRONT.Till / 1000 * FRONT.Paces.busy.Suspicion)
		check("one busy till isn't a raid on its own", total < 100, total)
		place.upgrades.vault = true
		check("selling gives back a share", Hideouts.sellPrice("office", place) == math.floor((CFG.Kinds.office.Price + CFG.Kinds.office.Upgrades.vault) * CFG.SellShare))
	end

	local function liveTests(services, player)
		local H, Economy, Evidence, Heat = services.HideoutService, services.EconomyService, services.EvidenceService, services.HeatService
		local data = services.PlayerDataService.get(player)
		local saved = { hideouts = data.hideouts, goods = table.clone(data.goods), inventory = table.clone(data.inventory) }
		data.hideouts = { owned = {}, home = "", caches = {}, at = os.time(), alibiAt = 0 }
		table.clear(data.goods)
		table.clear(data.inventory)
		Evidence.debugClear(player)
		Heat.clear(player)
		services.PoliceService.debugReset(player)

		local function at(part)
			teleport(player, part.Position + part.CFrame.LookVector * 5 + Vector3.new(0, 1, 0))
			task.wait(0.2)
		end
		local function away(part)
			teleport(player, part.Position + part.CFrame.LookVector * 45 + Vector3.new(0, 3, 0))
			task.wait(0.2)
		end

		-- the map
		local doors, names = { cabin = 0, warehouse = 0, office = 0, compound = 0, stronghold = 0 }, {}
		for _, part in CollectionService:GetTagged(Config.Tags.HideoutDoor) do
			doors[part:GetAttribute("Kind")] += 1
			names[part.Name] = true
		end
		check("the map has hideouts of every kind", doors.cabin >= 6 and doors.warehouse >= 6 and doors.office >= 6, `{doors.cabin} {doors.warehouse} {doors.office}`)
		check("and a lot for five compounds, with the gatehouse", doors.compound == 6 and doors.stronghold == 6, `{doors.compound} {doors.stronghold}`)
		local spots, unique = { locker = {}, buried = {}, trunk = {} }, true
		for _, part in CollectionService:GetTagged(Config.Tags.StashSpot) do
			table.insert(spots[part:GetAttribute("Kind")], part)
			unique = unique and not names[part.Name]
			names[part.Name] = true
		end
		check("and small stashes of every kind, each with its own name", #spots.locker >= 4 and #spots.buried >= 4 and #spots.trunk >= 3 and unique)

		-- buying
		Economy.take(player, "clean", Economy.balance(player, "clean"), "test")
		local ok, err = H.buy(player, "warehouse")
		check("no money, no warehouse", not ok, err)
		Economy.grant(player, "clean", 1_000_000, "test")
		check("a place that doesn't exist is refused", not (H.buy(player, "castle")) and not (H.buy(player, nil)))
		ok, err = H.buy(player, "warehouse")
		check("buying a warehouse", ok and Economy.balance(player, "clean") == 1_000_000 - CFG.Kinds.warehouse.Price, err)
		check("only once", not (H.buy(player, "warehouse")))
		local door = H.debugLot(player, "warehouse")
		check("it has a door in this server", door ~= nil and H.debugLot(player, "warehouse") == door)

		-- the stash
		local place = data.hideouts.owned.warehouse
		Economy.take(player, "dirty", Economy.balance(player, "dirty"), "test")
		Economy.grant(player, "dirty", 50_000, "test")
		services.GoodsService.add(player, "watch:hot", 2)
		away(door)
		ok = H.stash(player, "warehouse", "put")
		check("its stash is at the door", not ok and place.stash.dirty == 0)
		at(door)
		ok, err = H.stash(player, "warehouse", "put")
		check("stashing cash and goods", ok and place.stash.dirty == 50_000 and place.stash.goods["watch:hot"] == 2 and Economy.balance(player, "dirty") == 0, err)
		check("someone else's stash isn't yours", not (H.stash(player, "office", "take")))
		ok = H.stash(player, "warehouse", "take")
		check("and taking it back", ok and Economy.balance(player, "dirty") == 50_000 and place.stash.dirty == 0 and data.goods["watch:hot"] == 2)
		H.stash(player, "warehouse", "put")

		-- upgrades
		ok = H.upgrade(player, "warehouse", "vault")
		check("fitting a vault", ok and place.upgrades.vault == true)
		check("one of each, and only real ones", not (H.upgrade(player, "warehouse", "vault")) and not (H.upgrade(player, "warehouse", "moat")) and not (H.upgrade(player, "cabin", "vault")))
		check("a full place can't be sold", not (H.sell(player, "warehouse")))

		-- suspicion and raids
		place.suspicion = 0
		Heat.add(player, 50)
		H.stash(player, "warehouse", "put")
		check("a visit with heat on you is noticed", place.suspicion > 0, place.suspicion)
		Heat.clear(player)
		place.suspicion = 99
		Heat.add(player, 50)
		H.stash(player, "warehouse", "put")
		check("too much brings the police", place.raidAt > os.time() and place.raidAt <= os.time() + CFG.Warning)
		Heat.clear(player)
		check("nobody buys it then", not (H.sell(player, "warehouse")))
		local due = place.raidAt
		H.debugStep(player, 1)
		check("they don't come early", place.raidAt == due and place.stash.dirty == 50_000)
		place.raidAt = os.time() - 1
		H.debugStep(player, 1)
		check("a raid with a vault takes half", place.stash.dirty == 25_000 and place.stash.goods["watch:hot"] == 1 and place.raidAt == 0, place.stash.dirty)
		local pieces = Evidence.pieces(player)
		check("and goes on the file", #pieces == 1 and pieces[1].kind == "raid")
		at(door)
		H.stash(player, "warehouse", "take")
		Evidence.debugClear(player)
		place.suspicion, place.raidAt = 100, os.time() - 1
		H.debugStep(player, 1)
		check("an empty place has nothing to find", place.suspicion == 0 and #Evidence.pieces(player) == 0)

		-- spawning there
		check("you can't live somewhere you don't own", not (H.setHome(player, "office")))
		ok = H.setHome(player, "warehouse")
		away(door)
		teleport(player, door.Position + door.CFrame.LookVector * 200 + Vector3.new(0, 4, 0))
		services.CrewService.debugCharacter(player)
		local root = player.Character.HumanoidRootPart
		check("you spawn at your hideout", ok and (root.Position - door.Position).Magnitude < 12, (root.Position - door.Position).Magnitude)

		-- the front
		check("no office, no till", not (H.fillTill(player, 1000)))
		H.buy(player, "office")
		local office = data.hideouts.owned.office
		local officeDoor = H.debugLot(player, "office")
		check("the till is at the office", not (H.fillTill(player, 1000)))
		at(officeDoor)
		local dirty = Economy.balance(player, "dirty")
		check("bad amounts are refused", not (H.fillTill(player, -5)) and not (H.fillTill(player, 0 / 0)) and not (H.fillTill(player, 1.5)) and not (H.fillTill(player, "all")) and office.till == 0)
		ok, err = H.fillTill(player, 1000)
		check("filling the till", ok and office.till == 1000 and Economy.balance(player, "dirty") == dirty - 1000, err)
		local clean = Economy.balance(player, "clean")
		office.till = 10_000
		H.debugStep(player, 60)
		local earned = math.floor(FRONT.Paces.quiet.PerMinute * (1 - FRONT.Paces.quiet.Cut))
		check("clean money comes out in the bank", Economy.balance(player, "clean") == clean + earned and office.till == 10_000 - FRONT.Paces.quiet.PerMinute, Economy.balance(player, "clean") - clean)
		check("changing the pace", H.setPace(player, "busy") and office.pace == "busy" and not (H.setPace(player, "warp")))
		office.suspicion = 0
		H.debugStep(player, 60)
		check("busy draws suspicion", office.suspicion > 0)
		office.till = 100_000
		clean = Economy.balance(player, "clean")
		H.debugAway(player, 3600)
		local quiet = math.floor(FRONT.Paces.quiet.PerMinute * 60 * FRONT.OfflineShare)
		check("it runs on slowly while you're away", office.till == 100_000 - quiet and Economy.balance(player, "clean") == clean + math.floor(quiet * (1 - FRONT.Paces.quiet.Cut)) and office.pace == "busy", office.till)
		office.till = FRONT.Till
		Economy.grant(player, "dirty", 5000, "test")
		check("a full till takes no more", not (H.fillTill(player, 1000)))
		office.till = 0

		-- alibis
		check("no alibi without a sighting", not (H.alibi(player)))
		Evidence.add(player, { kind = "camera", strength = 9 })
		Evidence.add(player, { kind = "witness", strength = 20 })
		Evidence.add(player, { kind = "deposit", strength = 30 })
		ok, err = H.alibi(player)
		pieces = Evidence.pieces(player)
		local kinds = {}
		for _, piece in pieces do
			kinds[piece.kind] = true
		end
		check("an alibi drops the strongest sighting", ok and #pieces == 2 and kinds.camera and kinds.deposit, err)
		check("not again so soon", not (H.alibi(player)))
		Evidence.debugClear(player)

		-- selling
		clean = Economy.balance(player, "clean")
		local price = Hideouts.sellPrice("warehouse", place)
		at(door)
		H.stash(player, "warehouse", "take")
		ok, err = H.sell(player, "warehouse")
		check("selling an empty place", ok and Economy.balance(player, "clean") == clean + price and data.hideouts.owned.warehouse == nil and data.hideouts.home == "", err)

		-- a compound, on a lot of its own
		local Forts = services.CompoundService
		local kind = CFG.Kinds.compound
		Economy.grant(player, "clean", 1_000_000, "test")
		ok, err = H.buy(player, "compound")
		check("buying a compound", ok, err)
		H.upgrade(player, "compound", "vault")
		local fort = data.hideouts.owned.compound
		local gate = H.debugLot(player, "compound")
		local lotIndex = tonumber(string.match(gate.Name, "%d+$"))
		check("it has a lot of its own", lotIndex ~= nil and gate:GetAttribute("Kind") == "compound", gate.Name)
		away(gate)
		task.wait(0.3)
		Forts.debugSettle()
		local lot = Forts.debugLot(lotIndex)
		check("their name's over the gate", lot.sign.Text == string.upper(`{player.DisplayName}'s compound`), lot.sign.Text)
		check("the house is up, with the vault but no tower", lot.parts.House.Parent == lot.model and lot.parts.Vault.Parent == lot.model and lot.parts.Tower.Parent ~= lot.model and lot.parts.Hall.Parent ~= lot.model)
		H.upgrade(player, "compound", "lookout")
		Forts.debugSettle()
		check("the lookout's tower goes up", lot.parts.Tower.Parent == lot.model)
		task.wait(Config.Compounds.GateHold + Config.Compounds.GateSeconds + 0.8)
		check("the gate's shut with nobody there", not lot.open and (lot.leaf.Position - lot.shut.Position).Magnitude < 0.2)
		teleport(player, (lot.frame * CFrame.new(0, 3, -9)).Position)
		task.wait(Config.Compounds.GateSeconds + 0.8)
		check("it opens for its owner", lot.open and (lot.leaf.Position - lot.shut.Position).Magnitude > 20, (lot.leaf.Position - lot.shut.Position).Magnitude)
		at(gate)
		Economy.grant(player, "dirty", 5000, "test")
		check("its stash is at the door", H.stash(player, "compound", "put") and fort.stash.dirty > 0)
		H.stash(player, "compound", "take")
		-- the lots are one each, and whoever's left shares the gatehouse until one's free
		local Compounds = require(game:GetService("ServerScriptService").Server.Jobs.Compounds)
		local given = {}
		for i = 1, 6 do
			table.insert(given, Compounds.claim(`test{i}`))
		end
		local seen, shared = {}, 0
		for _, n in given do
			if n == 0 then
				shared += 1
			else
				check("nobody's put on a lot that's taken", not seen[n] and n ~= lotIndex, n)
				seen[n] = true
			end
		end
		check("the rest are at the gatehouse", shared >= 2 and Compounds.doorName("compound", 0) == "compoundShared", shared)
		Compounds.release("test1")
		check("a free lot's taken up", Compounds.claim("test6") == given[1] and given[1] > 0)
		Forts.debugSettle()
		check("and theirs come free once they've gone", Compounds.claim("test7") > 0)
		Compounds.release("test7")
		clean = Economy.balance(player, "clean")
		check("selling it", H.sell(player, "compound") and Economy.balance(player, "clean") > clean and data.hideouts.owned.compound == nil)
		Forts.debugSettle()
		check("the lot's for sale again, with its gate open", string.find(lot.sign.Text, "FOR SALE", 1, true) ~= nil and lot.open and lot.parts.Tower.Parent ~= lot.model, lot.sign.Text)
		check("its price is the config's", kind.Price == 600_000 and string.find(lot.sign.Text, "600,000", 1, true) ~= nil)

		-- small stashes
		local locker = spots.locker[1]
		check("you take a spot standing at it", not (H.rentSpot(player, locker.Name)))
		at(locker)
		dirty = Economy.balance(player, "dirty")
		ok, err = H.rentSpot(player, locker.Name)
		check("taking a locker", ok and Economy.balance(player, "dirty") == dirty - CFG.Caches.locker.Price, err)
		check("not twice", not (H.rentSpot(player, locker.Name)) and not (H.rentSpot(player, "nowhere")))
		ok = H.useSpot(player, locker.Name, "put")
		local cache = data.hideouts.caches[locker.Name]
		check("it holds what it holds", ok and cache.stash.dirty == math.min(dirty - CFG.Caches.locker.Price, CFG.Caches.locker.Cash))
		check("it's not given up full", not (H.dropSpot(player, locker.Name)))
		H.debugFound(player, locker.Name)
		check("found by the police: gone, and on the file", data.hideouts.caches[locker.Name] == nil and #Evidence.pieces(player) == 1)
		Evidence.debugClear(player)
		for i = 1, CFG.MaxCaches do
			data.hideouts.caches["x" .. i] = { kind = "buried", stash = { dirty = 0, items = {}, goods = {} } }
		end
		Economy.grant(player, "dirty", 5000, "test")
		check("only so many at a time", not (H.rentSpot(player, locker.Name)))
		check("an empty one can be given up", H.dropSpot(player, "x1") == true)

		-- the phone's view, and the front door for clients
		local view = H.view(player)
		check("the phone sees it all", #view.places == #CFG.Order and view.places[3].owned and view.places[3].till == 0 and not view.places[1].owned and #view.caches == CFG.MaxCaches - 1 and view.spot ~= nil and view.spot.near)

		-- put it all back
		data.hideouts = saved.hideouts
		for name, list in { goods = data.goods, inventory = data.inventory } do
			table.clear(list)
			for key, count in saved[name] do
				list[key] = count
			end
		end
		services.GoodsService.take(player, "watch:hot", 0)
		Evidence.debugClear(player)
		Heat.clear(player)
		services.PoliceService.debugReset(player)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
