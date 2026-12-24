--!strict
-- Plays the tales through, chapter by chapter, as somebody who's good at it: goes where each step says,
-- does what it asks, and watches every scene (sped up: the SceneRate attribute). "chapter tests".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Tales = require(ReplicatedStorage.Shared.Tales)
local TaleSets = require(ServerScriptService.Server.Story.TaleSets)
local TaleSteps = require(ServerScriptService.Server.Story.TaleSteps)

local UP = Vector3.new(0, 4, 0)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor

	-- Plays one chapter. Returns where it stuck, or nil.
	local function chapter(services, player: Player, tale: string, n: number, answer: number): string?
		local Story, Scene, Vehicles = services.StoryService, services.SceneService, services.VehicleService
		local mission = Tales.mission(tale, n) :: any
		player:SetAttribute("SceneAnswer", answer)
		Story.debugStart(player, mission.id)
		local run = Story.debugRun(player)
		local function root(): BasePart
			return player.Character:WaitForChild("HumanoidRootPart")
		end
		local function live(): boolean
			return Story.debugRun(player) == run
		end
		local function place(name: string): CFrame
			local set = TaleSets.of(player)
			return Scene.place(name, set and set.spots)
		end
		local function go(at: Vector3)
			if player.Character.Humanoid.SeatPart then
				player.Character.Humanoid.Sit = false
				task.wait(0.3)
			end
			root().AssemblyLinearVelocity = Vector3.zero
			teleport(player, at + UP)
		end
		-- into whatever's been lent, or somebody's own
		local function aboard(car: Model)
			local seat = car:FindFirstChild("DriverSeat") :: VehicleSeat
			if seat and seat.Occupant == nil then
				seat:Sit(player.Character.Humanoid)
			end
		end
		while live() do
			local index = run.index
			local step = run.step or mission.steps[index]
			if not waitFor(25, function()
				return not live() or run.index ~= index or run.own.ready == true
			end) then
				return `{mission.id} {index} never got ready`
			end
			local own = run.own
			local limit = if step.kind == "shadow" then 150 elseif step.kind == "chase" then 90 else 60
			local quit = os.clock() + limit
			if step.at and not step.set and step.at ~= "car" and step.kind ~= "ride" then
				local at = place(step.at)
				go(if step.kind == "shadow" then (at * CFrame.new(0, 0, 24)).Position else at.Position)
			end
			while live() and run.index == index do
				if os.clock() > quit then
					Story.pause(player, true)
					return `{mission.id} {index} ({step.kind}): {run.hint or step.text}`
				end
				own = run.own
				local kind = step.kind
				if kind == "talk" then
					local npc = run.npc or Story.debugPerson(step.who)
					if npc then
						go((npc:GetPivot() * CFrame.new(0, 0, -5)).Position - UP / 2)
						task.wait(0.2)
						Story.talkTo(player, step.who)
						for _ = 1, #step.lines + 1 do
							if live() and run.index == index then
								Story.answer(player, if step.choice and Story.debugTalk(player) and Story.debugTalk(player).at == #step.lines then answer else 1)
							end
						end
						task.wait(if step.choice then 6.5 else 0.2)
					end
				elseif kind == "go" then
					go(place(step.at).Position)
				elseif kind == "search" then
					for i in step.look do
						if live() and run.index == index and not own.done[i] then
							TaleSteps.lookAt(player, run, step, i)
						end
					end
				elseif kind == "scene" then
					if step.at and not Scene.watching(player) and not step.set then
						go(place(step.at).Position)
					end
				elseif kind == "shadow" then
					local w = own.walker
					if w then
						root().CFrame = w.at * CFrame.new(0, 3, 24)
						root().AssemblyLinearVelocity = Vector3.zero
					end
				elseif kind == "sneak" or kind == "protect" and own.load and run.loan then
					if kind == "sneak" then
						if own.guards and #own.guards > 0 then
							go(place(step.to).Position - UP / 2)
						end
					else
						aboard(run.loan)
						local left: any = nil
						for _, spot in run.spots do
							left = left or (not spot.got and spot or nil)
							for _, fighter in spot.crew do
								fighter.humanoid.Health = 0
							end
						end
						run.loan:PivotTo(CFrame.new((if left then left.at else place(step.to).Position) + Vector3.new(0, 4, 0)))
						run.loan.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
					end
				elseif kind == "listen" then
					for i, one in step.hear do
						if (own.said[i] or 0) < #one.says then
							go(place(one.at).Position)
							break
						end
					end
				elseif kind == "puzzle" then
					if own.page then
						TaleSteps.answer(player, run, step, own.page.right)
					end
				elseif kind == "chase" then
					if own.stopped then
						own.grab()
					elseif own.boat and own.boat.PrimaryPart then
						root().CFrame = CFrame.new(own.boat:GetPivot().Position + Vector3.new(0, 14, 0))
						root().AssemblyLinearVelocity = Vector3.zero
					end
				elseif kind == "ride" then
					local car = own.lent or Vehicles.getPlayerCar(player)
					if not own.aboard then
						if not own.lent and step.lend then
							go(place(step.lend.at).Position + Vector3.new(0, 8, 0))
						elseif car then
							aboard(car)
							local at = place(step.at).Position
							if (car:GetPivot().Position - at).Magnitude > 30 and not (step.lend and step.lend.must) then
								local near = if step.lend then place(step.lend.at).Position + Vector3.new(0, 2, 0) else at + Vector3.new(0, 4, 0)
								car:PivotTo(CFrame.new(near))
							end
						elseif not step.lend then
							go(place(step.at).Position)
							Vehicles.debugClearCooldown(player)
							Vehicles.debugGive(player, "Sedan", CFrame.new(place(step.at).Position + Vector3.new(0, 4, 0)))
							task.wait(1)
						end
					else
						local to = place(step.to).Position
						own.aboard:PivotTo(CFrame.new(to.X, if step.boat then -6 else to.Y + 4, to.Z))
						own.aboard.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
					end
				elseif kind == "fight" or kind == "fetch" then
					for _, spot in run.spots do
						for _, fighter in spot.crew do
							fighter.humanoid.Health = 0
						end
					end
					if kind == "fetch" then
						task.wait(0.3)
						for _, spot in run.spots do
							if not spot.got then
								go(spot.at)
								break
							end
						end
						if live() then
							Story.debugPick(player)
						end
					end
				elseif (kind == "tail" or kind == "stop") and run.car and run.chassis then
					if not run.going then
						go((run.chassis.CFrame * CFrame.new(12, 0, 60)).Position)
					elseif kind == "stop" then
						go(run.chassis.Position + Vector3.new(12, 0, 12))
						run.health = 0
					else
						-- (all the way there, with them a way behind)
						local to = place(step.to).Position
						run.car:PivotTo(CFrame.new(to + Vector3.new(0, 4, 0)))
						go(to + Vector3.new(70, 0, 0))
					end
				elseif kind == "lap" and run.loan then
					aboard(run.loan)
					if own.ghost then
						local goal = if own.began then place(`speedway:Gate{own.gate % 8 + 1}`) else place(step.at)
						run.loan:PivotTo(goal * CFrame.new(0, 3, 0))
						run.loan.PrimaryPart.AssemblyLinearVelocity = goal.LookVector * 20
					end
				elseif kind == "race" and run.loan and not run.going then
					aboard(run.loan)
				elseif kind == "lose" then
					services.HeatService.clear(player)
				elseif (kind == "drive" or kind == "race" and run.going) and run.loan then
					aboard(run.loan)
					run.loan:PivotTo(CFrame.new(place(step.to).Position + Vector3.new(0, 4, 0)))
					run.loan.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
				end
				if live() and services.HeatService.isWanted(player) and kind ~= "lose" then
					services.HeatService.clear(player)
				end
				task.wait(if kind == "shadow" or kind == "chase" then 0.05 else 0.3)
			end
		end
		return nil
	end

	local function liveTests(services, player: Player)
		local data = services.PlayerDataService.get(player)
		services.TaleBook.debugQuiet(player, 3000)
		services.StoryService.pause(player, true)
		player:SetAttribute("SceneRate", 0.06)
		waitFor(40, services.TaleService.ready)
		-- (their own tales, put back at the end: a finished one changes what jobs pay)
		local kept = table.clone(data.tales.list)
		services.TaleBook.mark(player)
		local function endings(): string
			local all = {}
			for _, tale in Tales.List do
				table.insert(all, tostring(player:GetAttribute(`Ending_{tale.id}`)))
			end
			return table.concat(all, " ")
		end
		local endedBefore = endings()
		local only = game:GetService("ServerStorage"):GetAttribute("OnlyTale")
		for _, tale in Tales.List do
			if not Tales.isReady(tale.id) or (only and only ~= tale.id) then
				continue
			end
			data.tales.list[tale.id] = nil
			local stuck = {}
			for n in tale.chapters do
				local ok, why = pcall(chapter, services, player, tale.id, n, 1)
				if not ok or why then
					services.StoryService.pause(player, true)
					table.insert(stuck, tostring(why))
				end
				player.Character.Humanoid.Sit = false
			end
			local p = data.tales.list[tale.id]
			check(`{tale.name}, from start to finish`, #stuck == 0 and p.done == #tale.chapters, table.concat(stuck, "; "))
			local missing = {}
			for _, one in tale.chapters do
				if one.clue and not (p and p.clues[one.clue.id]) then
					table.insert(missing, one.clue.id)
				end
			end
			check(`{tale.name}: every clue turns up on the way`, #missing == 0, table.concat(missing, ", "))
			check(`{tale.name}: it's remembered how it ended`, tale.endings[p.choice] ~= nil and player:GetAttribute(`Ending_{tale.id}`) == p.choice, p.choice)
			-- and the other ways it can end
			local seen = { [p.choice] = true }
			for other = 2, 3 do
				local count = 0
				for _ in tale.endings do
					count += 1
				end
				if other <= count then
					local ok, why = pcall(chapter, services, player, tale.id, #tale.chapters, other)
					seen[p.choice] = true
					check(`{tale.name}: ending {other}`, ok and why == nil, why)
				end
			end
			local all = true
			for key in tale.endings do
				all = all and seen[key] == true
			end
			check(`{tale.name}: every ending can be got to`, all)
			if tale.wear then
				services.StoryService.pause(player, true)
				local Keepsakes = (require :: any)(ServerScriptService.Server.Story.Keepsakes)
				check(`{tale.name}: its clothes go on and come off`, Keepsakes.wear(player, tale.id) and player.Character:FindFirstChild(tale.wear.pieces[1]) ~= nil and Keepsakes.wear(player, "") and player.Character:FindFirstChild(tale.wear.pieces[1]) == nil)
			end
		end
		-- what the endings go on doing
		local Endings = (require :: any)(ServerScriptService.Server.Jobs.Endings)
		local before = player:GetAttribute("Ending_saltline")
		player:SetAttribute("Ending_saltline", "dark")
		check("left dark: Saltline pays more, and draws more police", Endings.pay(player, "saltline", 1000) == 1150 and Endings.risk(player, "saltline", 1) == 1.2)
		player:SetAttribute("Ending_saltline", "light")
		check("lit: the same pay, and fewer", Endings.pay(player, "saltline", 1000) == 1000 and Endings.risk(player, "saltline", 1) == 0.8)
		check("nobody else's business", Endings.pay(player, "nobody", 1000) == 1000 and Endings.pay(player, nil, 1000) == 1000)
		player:SetAttribute("Ending_saltline", before)
		local was = player:GetAttribute("Ending_marlow")
		local rng = Random.new(4)
		player:SetAttribute("Ending_marlow", "frame")
		check("Nadia in his chair: more pay, and mistakes cost double", Endings.pay(player, "marlow", 1000) == 1150 and Endings.loss(player, "marlow", -5) == -10)
		player:SetAttribute("Ending_marlow", "confess")
		check("the family's word: never cheated, and mistakes cost half", not Endings.scam(player, "marlow", true, 0.5, rng) and Endings.loss(player, "marlow", -6) == -3)
		check("a small loss is still one", Endings.loss(player, "marlow", -1) == -1 and Endings.loss(player, "saltline", -5) == -5)
		player:SetAttribute("Ending_marlow", was)
		-- a keepsake by the hideout's door
		if not only then
			local Keepsakes = (require :: any)(ServerScriptService.Server.Story.Keepsakes)
			local Hideouts = (require :: any)(ServerScriptService.Server.Jobs.Hideouts)
			local owned = data.hideouts.owned
			local had = owned.warehouse
			owned.warehouse = had or Hideouts.new()
			Keepsakes.place(player)
			check("something to remember it by, at the hideout", Keepsakes.debugPlaced(player) >= 1, Keepsakes.debugPlaced(player))
			owned.warehouse = had
			Keepsakes.place(player)
		end
		player:SetAttribute("SceneRate", nil)
		player:SetAttribute("SceneAnswer", nil)
		data.tales.list = kept
		services.TaleBook.mark(player)
		check("the player's own tales are back as they were", endings() == endedBefore, `{endedBefore} / {endings()}`)
	end

	return { ruleTests = function() end, liveTests = liveTests }
end
