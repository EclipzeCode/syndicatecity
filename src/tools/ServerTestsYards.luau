-- Tests for the rivals' yards in Slackwater (RivalYardService) and Slackwater as a turf district.
-- Debug:Invoke("rivals tests"); one player.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG, TURF = Config.RivalYards, Config.Pvp.Turf

	local function ruleTests()
		check("three yards", #CFG.Yards == 3)
		for _, def in CFG.Yards do
			for i, at in def.Posts do
				check(`{def.Id}'s post {i} is inside its walls`, at.X > def.Low.X and at.X < def.High.X and at.Z > def.Low.Z and at.Z < def.High.Z)
			end
		end
		check("someone who's told to leave has time to", CFG.WarnSeconds >= 5)
		check("they shoot as far as the gate", CFG.Range > 90)
	end

	local function liveTests(services, player)
		local Yards, Turf, Combat, Economy = services.RivalYardService, services.TurfService, services.CombatService, services.EconomyService
		local data = services.PlayerDataService.get(player)
		local savedRank, savedRep, savedYards, savedOutfit = data.rank, data.streetRep, table.clone(data.yards), data.outfit
		local savedSalt = data.reputation.saltline
		services.GuideService.skip(player)
		services.HeatService.clear(player)
		services.JobService.debugFail(player)
		table.clear(data.yards)
		Yards.debugReset()
		Turf.debugReset()
		local function heal()
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Health = humanoid.MaxHealth
			end
		end
		local function knockOut(yard)
			for _, post in yard.posts do
				if post.guard then
					Combat.debugFoeHit(post.guard.model, player, 1000)
				end
			end
		end

		local stashes = CollectionService:GetTagged(Config.Tags.YardStash)
		check("a stash in each", #stashes == 3, #stashes)
		for _, def in CFG.Yards do
			local yard = Yards.debugYard(def.Id)
			local stash = yard.stash
			check(`{def.Id} has one`, stash ~= nil and stash.lid ~= nil and stash.loot ~= nil)
			if not stash then
				continue
			end
			heal()
			services.ProgressionService.debugSet(player, 400, "hauler")
			-- outside the gate: they're there, and leave you be
			local street = if def.Id == "Saltline" then def.Low.X - 16 else def.High.X + 16
			teleport(player, Vector3.new(street, 5, (def.Low.Z + def.High.Z) / 2))
			check(`{def.Id}'s guards are at their posts`, waitFor(5, function()
				return Yards.debugStanding(def.Id) == #def.Posts
			end), Yards.debugStanding(def.Id))
			for i, post in yard.posts do
				local feet = post.guard and post.guard.ground.Position
				check(`{def.Id}'s guard {i} is on the ground`, feet ~= nil and feet.Y > 0.5 and feet.Y < 2.6, feet)
			end
			task.wait(1.2)
			check("nobody minds the street", yard.warned[player] == nil and yard.hostile[player] == nil)
			-- inside: told, then shot at
			teleport(player, stash.at + Vector3.new(0, 3, if def.Id == "Saltline" then -6 else 6))
			check(`{def.Id} tell you to leave`, waitFor(3, function()
				return yard.warned[player] ~= nil
			end) and yard.hostile[player] == nil)
			check("what goes on in there is nobody else's business", player:GetAttribute("RivalYard") == def.Id)
			local ok, why = Yards.debugOpen(player, def.Id)
			check("not with them standing", not ok and why == "Deal with the guards first", why)
			if def.Id == "Rooks" then
				check("and shoot if you don't", waitFor(CFG.WarnSeconds + 3, function()
					return yard.hostile[player] ~= nil
				end))
			else
				local guard
				for _, post in yard.posts do
					guard = guard or post.guard
				end
				Combat.debugFoeHit(guard.model, player, 5)
				check("hurting one starts it at once", yard.hostile[player] ~= nil)
			end
			knockOut(yard)
			check(`{def.Id}'s can all be knocked out`, waitFor(3, function()
				return Yards.debugStanding(def.Id) == 0
			end))
			heal()
			services.ProgressionService.debugSet(player, 60, "runner")
			ok, why = Yards.debugOpen(player, def.Id)
			check("a runner can't open it", not ok and why == "That's a hauler's job", why)
			services.ProgressionService.debugSet(player, 400, "hauler")
			local before, salt = Economy.balance(player, "dirty"), data.reputation.saltline or 0
			ok, why = Yards.debugOpen(player, def.Id)
			local got = Economy.balance(player, "dirty") - before
			check(`{def.Id}'s stash pays`, ok and got >= def.Pay[1] and got <= def.Pay[2], why or got)
			check("and then it's empty", stash.model:GetAttribute("Empty") == true and not stash.prompt.Enabled and not Yards.debugOpen(player, def.Id))
			if def.Id == "Saltline" then
				check("the Saltline Crew think less of you", (data.reputation.saltline or 0) < salt or salt <= -100, data.reputation.saltline)
			end
			task.wait(1)
			check("nobody's back yet", Yards.debugStanding(def.Id) == 0)
			-- full again for everyone, but not for whoever just had it
			yard.emptyUntil = os.clock()
			check("it fills up, and they're back", waitFor(5, function()
				return Yards.debugStanding(def.Id) == #def.Posts and stash.prompt.Enabled
			end))
			knockOut(yard)
			waitFor(3, function()
				return Yards.debugStanding(def.Id) == 0
			end)
			heal()
			ok, why = Yards.debugOpen(player, def.Id)
			check("not twice in a row, even somewhere else", not ok and string.find(why or "", "minutes") ~= nil, why)
		end

		-- the district
		local town = Turf.debugDistrict("Slackwater")
		check("Slackwater's a district nobody holds", town ~= nil and town.holder == nil and town.center ~= nil)
		check("fought over on the quay", town ~= nil and town.spot.X > 3600 and town.spot.Magnitude > 0, town and town.spot)
		data.outfit = { id = "", spawn = true }
		player:SetAttribute("Outfit", nil)
		Economy.grant(player, "clean", Config.Outfits.Fee, "test")
		services.OutfitService.debugName(player)
		check("a syndicate", (services.OutfitService.act(player, "found", "Yard Testers", 2)))
		Turf.award(player, "Slackwater", CFG.TurfPoints)
		check("a stash is a foothold", town.points[services.OutfitService.idOf(player)] == CFG.TurfPoints)
		Turf.award(player, "Slackwater", TURF.Need)
		check("and enough of them take it", town.holder ~= nil and town.holder.name == "Yard Testers")
		local held = 0
		for _, part in CollectionService:GetTagged(Config.Tags.Dropoff) do
			held += if part:GetAttribute("District") == "Slackwater" then 1 else 0
		end
		check("two places to deliver to there", held == 2, held)

		Turf.debugReset()
		services.OutfitService.act(player, "leave")
		data.outfit = savedOutfit
		player:SetAttribute("Outfit", if savedOutfit.id ~= "" then savedOutfit.id else nil)
		services.ProgressionService.debugSet(player, savedRep, savedRank)
		data.yards, data.reputation.saltline = savedYards, savedSalt
		Yards.debugReset()
		heal()
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
