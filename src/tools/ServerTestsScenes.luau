--!strict
-- Tests for the cutscenes and the tales' kinds of step: that every scene's people, props, places and
-- poses exist, then each kind of step played through on the map with missions made up for it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local Missions = require(ReplicatedStorage.Shared.Missions)
local Scenes = require(ReplicatedStorage.Shared.Scenes)
local Tales = require(ReplicatedStorage.Shared.Tales)
local Avatars = require(ServerScriptService.Server.Jobs.Avatars)
local TaleSets = require(ServerScriptService.Server.Story.TaleSets)
local TaleSteps = require(ServerScriptService.Server.Story.TaleSteps)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor

	local function ruleTests()
		local cinema = StarterPlayer:FindFirstChild("Cinema", true) :: Instance
		local Poses = (require :: any)(cinema:FindFirstChild("Poses"))
		local Face = (require :: any)(cinema:FindFirstChild("Face"))
		local props = ReplicatedStorage:WaitForChild("TaleProps")
		local TaleService = require(ServerScriptService.Server.Services.TaleService) :: any
		local bad, long = {}, {}
		for _, scene in Scenes.List do
			local function expect(ok: any, what: string)
				if not ok then
					table.insert(bad, `{scene.id}: {what}`)
				end
			end
			local named: { [string]: any } = {}
			for name, one in scene.cast do
				named[name] = one
				expect(one.kind == "you" or Avatars.known(one.kind), `nobody called {one.kind}`)
				expect(Poses[one.pose or "stand"], `pose {one.pose}`)
				expect(Face.Looks[one.face or "neutral"], `face {one.face}`)
				expect(not one.hold or (scene.props or {})[one.hold], `holds {one.hold}`)
			end
			for name, one in scene.props or {} do
				named[name] = one
				local prop = props:FindFirstChild(one.prop)
				expect(prop, `prop {one.prop}`)
				for spot in one.words or {} do
					expect(prop and (prop :: any).PrimaryPart:FindFirstChild(spot), `{one.prop} has no {spot}`)
				end
			end
			for name, one in scene.lights or {} do
				named[name] = one
			end
			for _, spot in Scenes.spots(scene) do
				local id, name = string.match(spot, "^(%a+):(.*)$")
				if id == "set" then
					expect(scene.set and TaleSets.List[scene.set], `{spot} needs a set`)
				elseif not id then
					expect((Missions.Places :: any)[spot], `{spot} isn't a place`)
				elseif id ~= "here" then
					expect(pcall(TaleService.spot, id, name), spot)
				end
			end
			for i, shot in scene.shots do
				expect(shot.close or shot.over or shot.two or shot.on or shot.wide, `shot {i} of nothing`)
				for _, who in { shot.close or "", shot.on or "", unpack(shot.over or {}), unpack(shot.two or {}) } do
					expect(who == "" or named[who], `shot {i}: {who}`)
				end
				for _, say in shot.says or {} do
					expect(say[1] == "" or named[say[1]] or (Missions.People :: any)[say[1]], `shot {i}: {say[1]} speaks`)
				end
				for _, act in shot.acts or {} do
					expect(act[2] == "sound" or act[2] == "beam" or named[act[2]], `shot {i}: {act[2]} acts`)
					expect(not act.pose or Poses[act.pose], `shot {i}: pose {act.pose}`)
					expect(not act.face or Face.Looks[act.face], `shot {i}: face {act.face}`)
					expect(typeof(act.look) ~= "string" or named[act.look], `shot {i}: looks at {act.look}`)
					expect(not act.hold or named[act.hold], `shot {i}: holds {act.hold}`)
					expect(not act.to or named[act.to], `shot {i}: to {act.to}`)
				end
			end
			if Scenes.seconds(scene) > 95 then
				table.insert(long, `{scene.id} {math.floor(Scenes.seconds(scene))}s`)
			end
		end
		check(`{#Scenes.List} scenes, and everything in them's there`, #bad == 0, table.concat(bad, "; "))
		check("none of them goes on too long", #long == 0, table.concat(long, "; "))
		-- the tales' chapters: everything their steps name is there
		local lost = {}
		for _, tale in Tales.List do
			for n in tale.chapters do
				local mission = Tales.mission(tale.id, n)
				for i, base in if mission then mission.steps else {} do
					local versions = { base }
					for _, other in base.variants or {} do
						local copy = table.clone(base) :: any
						for key, value in other do
							copy[key] = value
						end
						table.insert(versions, copy)
					end
					for _, step in versions :: { any } do
						local function expect(ok: any, what: string)
							if not ok then
								table.insert(lost, `{(mission :: any).id} {i}: {what}`)
							end
						end
						local function spot(name: any)
							if not name or name == "car" or (Missions.Places :: any)[name] then
								return
							end
							local id, at = string.match(name, "^(%a+):(.*)$")
							if id == "set" then
								expect(step.set and TaleSets.List[step.set], `{name} needs a set`)
							else
								expect(id and pcall(TaleService.spot, id, at), `place {name}`)
							end
						end
						local function person(who: any)
							expect(who == nil or who == "" or who == "you" or (Missions.People :: any)[who], `person {who}`)
						end
						local function prop(name: any)
							expect(name == nil or props:FindFirstChild(name), `prop {name}`)
						end
						local function clue(id: any)
							local found = id == nil
							for _, chapter in tale.chapters do
								found = found or (chapter.clue ~= nil and chapter.clue.id == id)
							end
							expect(found, `clue {id}`)
						end
						spot(step.at)
						spot(step.to)
						spot(step.after)
						person(step.rider)
						person(step.call and step.call[1])
						clue(step.clue)
						if step.kind == "talk" or step.kind == "shadow" then
							person(step.who or "nobody")
						elseif step.kind == "scene" then
							expect(Scenes.get(step.scene), `scene {step.scene}`)
						end
						for _, list in { step.course or {}, step.sweep or {}, step.ambush or {}, step.spots or {} } do
							for _, name in list do
								spot(name)
							end
						end
						for _, one in step.look or {} do
							spot(one.at)
							prop(one.prop)
							clue(one.clue)
							person(one.say and one.say[1])
						end
						for _, one in step.path or {} do
							spot(one.at)
							person(one.say and one.say[1])
						end
						for _, one in step.posts or {} do
							spot(one[1])
							spot(one[2])
						end
						for _, one in step.people or {} do
							person(one[1])
							spot(one[2])
						end
						for _, one in step.hear or {} do
							spot(one.at)
							for _, line in one.says do
								person(line[1])
							end
						end
						for _, line in step.says or {} do
							person(line[1])
						end
						spot(step.lend and step.lend.at)
						prop(step.take and step.take.prop)
						prop(step.wear)
					end
				end
			end
		end
		check("every chapter's places, people, props, clues and scenes are there", #lost == 0, table.concat(lost, "; "))
		-- a page always has exactly one right line
		local wrong = 0
		for kind, make in TaleSteps.puzzles do
			for round = 1, 3 do
				for _ = 1, 40 do
					local page = make(round)
					local right = 0
					for _, row in page.rows do
						if kind == "ledger" then
							right += if row[1] ~= row[2] then 1 else 0
						else
							local a, b = string.match(page.ask, "(%d+) %+ (%d+)")
							right += if tonumber(row[1]) == tonumber(a) + tonumber(b) then 1 else 0
						end
					end
					wrong += if right == 1 and page.rows[page.right] then 0 else 1
				end
			end
		end
		check("a puzzle has one answer", wrong == 0, wrong)
	end

	local function liveTests(services, player)
		local Story, Scene = services.StoryService, services.SceneService
		services.TaleBook.debugQuiet(player, 900)
		check("their looks are ready", waitFor(40, function()
			return Avatars.readyCount("marina") > 0 and Avatars.readyCount("cutter") > 0 and services.TaleService.ready()
		end))
		local cast = ReplicatedStorage:WaitForChild("TaleCast")
		local marina = cast:FindFirstChild("marina")
		check("dressed", marina ~= nil and marina:FindFirstChild("Raincoat") ~= nil and marina:FindFirstChild("MarinaHair") ~= nil)
		-- (hair and hats sit where they were drawn to, however tall whoever's wearing them is)
		local slipped = {}
		for _, model in cast:GetChildren() do
			local head = model:FindFirstChild("Head")
			for _, piece in model:GetChildren() do
				local weld = piece:GetAttribute("TaleWear") and piece.PrimaryPart and piece.PrimaryPart:FindFirstChild("Worn")
				if piece:GetAttribute("TaleWear") and not (weld and weld.Part0 and (weld.C0.Position - Vector3.yAxis * (Avatars.Lift[piece.Name] or 0)).Magnitude < 0.02) then
					table.insert(slipped, `{model.Name} {piece.Name}`)
				elseif weld and weld.Part0 == head and weld.Part1 ~= piece.PrimaryPart then
					table.insert(slipped, `{model.Name} {piece.Name} (loose)`)
				end
			end
		end
		check("hair and hats are on straight", #slipped == 0, table.concat(slipped, "; "))
		check("gloves on both hands", #cast:WaitForChild("cutter"):QueryDescendants("Model") >= 4)

		-- everybody in every scene has their feet on the floor, and nothing solid where they are
		local SITS = { sit = true, sitcup = true, sittable = true, sitread = true, sithands = true, crouch = true, kneel = true }
		local held: { [string]: string } = {}
		for _, tale in Tales.List do
			for n in tale.chapters do
				local mission = Tales.mission(tale.id, n)
				for _, step in if mission then mission.steps else {} do
					if step.scene and step.at then
						held[step.scene] = step.at
					end
				end
			end
		end
		local ignore: { Instance } = {}
		for _, name in { "Story", "Vehicles" } do
			table.insert(ignore, workspace:FindFirstChild(name) :: Instance)
		end
		table.insert(ignore, player.Character)
		local ray, box = RaycastParams.new(), OverlapParams.new()
		ray.FilterDescendantsInstances, box.FilterDescendantsInstances = ignore, ignore
		ray.IgnoreWater = true
		local wrong = {}
		for _, scene in Scenes.List do
			if scene.tale == nil then
				continue
			end
			local set = if scene.set then TaleSets.make(scene.set, 30) else nil
			local here = if held[scene.id] and not string.find(held[scene.id], "^set") then Scene.place(held[scene.id]) else CFrame.identity
			local function stand(who: string, at: any, sits: boolean)
				if at[1] == "here:" and not held[scene.id] then
					return
				end
				local feet = Scene.place(at[1], set and set.spots, here) * CFrame.new(at[2] or 0, at[3] or 0, at[4] or 0)
				local hit = workspace:Raycast(feet.Position + Vector3.new(0, 2.2, 0), Vector3.new(0, -8, 0), ray)
				local off = if hit then hit.Position.Y - feet.Position.Y else -99
				-- (the top of what they're sitting on)
				if sits and off > 1 and off < 2.4 then
					off = 0
				end
				if math.abs(off) > 0.7 and not (at[1] :: string):find("Boat") then
					table.insert(wrong, `{scene.id}: {who} at {at[1]} {string.format("%.1f", off)}`)
				end
				if not sits then
					for _, p in workspace:GetPartBoundsInBox(CFrame.new(feet.Position + Vector3.new(0, 3.3, 0)), Vector3.new(1.1, 3.4, 1.1), box) do
						if p.CanCollide and p.Transparency < 0.95 then
							table.insert(wrong, `{scene.id}: {who} at {at[1]} is in {p.Name}`)
							break
						end
					end
				end
			end
			for who, one in scene.cast do
				stand(who, one.at, SITS[one.pose or ""] == true)
			end
			for _, shot in scene.shots do
				for _, act in shot.acts or {} do
					if act.move and scene.cast[act[2]] then
						local later = false
						for _, more in shot.acts or {} do
							later = later or (more[2] == act[2] and SITS[more.pose or ""] == true)
						end
						stand(`{act[2]} later`, act.move, later or SITS[(scene.cast[act[2]] or {}).pose or ""] == true)
					end
				end
			end
			if set then
				set.model:Destroy()
			end
			task.wait()
		end
		check("everybody in the scenes is standing on something, and not in anything", #wrong == 0, table.concat(wrong, "; "))

		local number, finished = 0, {}
		local function play(steps: { any }): string
			number += 1
			local id = `sceneTest{number}`
			Missions.register({ id = id, side = true, name = "Test", about = "", who = "mags", rank = "courier", pay = 1, rep = 0, intro = {}, steps = steps, outro = "Done." } :: any)
			Story.onSpecial(id, function()
				finished[id] = true
			end)
			Story.debugStart(player, id)
			return id
		end
		local function step(): number
			local r = Story.debugRun(player)
			return if r then r.index else 0
		end
		local function own(): any
			local r = Story.debugRun(player)
			return if r then r.own else {}
		end
		local function done(id: string, seconds: number): boolean
			return waitFor(seconds, function()
				return finished[id] == true
			end)
		end
		local function root(): BasePart
			return player.Character:WaitForChild("HumanoidRootPart")
		end

		-- a scene, and what it does to whoever's watching
		teleport(player, Vector3.new(108, 4, 252))
		local id = play({ { kind = "scene", text = "Scene", at = "motel", scene = "magsFriends", within = 40 } })
		check("a scene starts when they get there", waitFor(8, function()
			return Scene.watching(player)
		end))
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		local before = humanoid.Health
		humanoid:TakeDamage(30)
		check("nobody's hurt in one", humanoid.Health == before and player:GetAttribute("InScene") == true)
		check("it plays through, and lets go", done(id, 70) and not player:GetAttribute("InScene") and player.Character:FindFirstChild("SceneShield") == nil)
		check("they can watch it again", (services.PlayerDataService.get(player)).tales.seen.magsFriends == true)
		check("and not one they haven't seen", not Scene.again(player, "nothing"))

		-- things to look at
		teleport(player, TaleSets and services.TaleService.spot("cottage", "Porch").Position + Vector3.new(0, 4, 0))
		id = play({ { kind = "search", text = "Search", ordered = true, look = {
			{ at = "cottage:Table", action = "Read", name = "One" }, { at = "cottage:Desk", action = "Pull", name = "Two", times = 3, prop = "Envelope" },
		} } })
		waitFor(5, function()
			return own().ready
		end)
		local r = Story.debugRun(player)
		TaleSteps.lookAt(player, r, r.mission.steps[1], 2)
		check("in turn", own().count == 0)
		TaleSteps.lookAt(player, r, r.mission.steps[1], 1)
		for _ = 1, 2 do
			TaleSteps.lookAt(player, r, r.mission.steps[1], 2)
		end
		check("some take a few goes", own().count == 1 and not finished[id])
		TaleSteps.lookAt(player, r, r.mission.steps[1], 2)
		check("found it all", done(id, 5))

		-- following on foot
		local a, b = services.TaleService.spot("speedway", "Pits"), services.TaleService.spot("speedway", "Score")
		teleport(player, (a * CFrame.new(0, 4, 30)).Position)
		id = play({ { kind = "shadow", text = "Follow", who = "lou", at = "speedway:Pits", pace = 12, path = { { at = "speedway:Pits" }, { at = "speedway:Bench", wait = 0.5 }, { at = "speedway:Pits" } } } })
		check("they set off", waitFor(8, function()
			return own().walker ~= nil and own().going
		end))
		local walker = own().walker
		local ahead = walker.at * CFrame.new(0, 3, -8)
		root().CFrame = ahead
		check("seen, if you stand in front of them", waitFor(8, function()
			root().CFrame = if own().walker then own().walker.at * CFrame.new(0, 3, -8) else ahead
			return own().walker ~= walker
		end))
		local quit = os.clock() + 60
		while not finished[id] and os.clock() < quit do
			if own().walker then
				root().CFrame = own().walker.at * CFrame.new(0, 3, 22)
			end
			task.wait(0.1)
		end
		check("not from behind", finished[id] == true, b.Position)

		-- past the guards
		teleport(player, services.TaleService.spot("marlow", "Gate").Position + Vector3.new(0, 4, 0))
		id = play({ { kind = "sneak", text = "Sneak", at = "marlow:Drive", to = "marlow:Garden", posts = { { "marlow:Guard1", "marlow:Guard2" }, { "marlow:Guard3" } }, wear = "WaiterJacket" } })
		check("guards about", waitFor(8, function()
			return own().guards and #own().guards == 2
		end))
		check("dressed for it", player.Character:FindFirstChild("WaiterJacket") ~= nil)
		root().CFrame = services.TaleService.spot("marlow", "Garden") * CFrame.new(0, 3, 0)
		check("and in", done(id, 6))
		check("back in their own clothes", player.Character:FindFirstChild("WaiterJacket") == nil)

		-- listening
		id = play({ { kind = "listen", text = "Listen", people = { { "sal", "marlow:Garden" } }, hear = { { at = "marlow:Garden", says = { { "mags", "One." }, { "mags", "Two." } } } } } })
		check("they hear it out", done(id, 12))

		-- a page of numbers
		id = play({ { kind = "puzzle", text = "Match", puzzle = "ledger", rounds = 2 } })
		waitFor(5, function()
			return own().page ~= nil
		end)
		r = Story.debugRun(player)
		local now = r.mission.steps[1]
		check("a wrong line's wrong", not TaleSteps.answer(player, r, now, own().page.right % 7 + 1))
		for _ = 1, 2 do
			TaleSteps.answer(player, r, now, own().page.right)
		end
		check("matched", done(id, 3))

		-- a memory
		local from = root().Position
		id = play({ { kind = "search", text = "Light it", set = "storm", look = { { at = "set:Lamp", action = "Light", name = "The lamp" } } } })
		check("somewhere else, as somebody else", waitFor(20, function()
			return own().ready and TaleSets.of(player) ~= nil and (root().Position - from).Magnitude > 3000
		end) and player:GetAttribute("TaleWeather") == "rain" and player.Character:FindFirstChild("Raincoat") ~= nil)
		task.wait(1.5)
		local floor = TaleSets.of(player).spots.Start.Position.Y
		check("on solid ground", math.abs(root().Position.Y - floor) < 6, root().Position.Y - floor)
		r = Story.debugRun(player)
		TaleSteps.lookAt(player, r, r.mission.steps[1], 1)
		check("and back again", done(id, 5) and waitFor(12, function()
			return (root().Position - from).Magnitude < 60
		end) and player.Character:FindFirstChild("Raincoat") == nil and player:GetAttribute("TaleClock") == nil)

		-- somebody to drive, a load to look after, and a boat to chase
		services.VehicleService.debugClearCooldown(player)
		local layby = Missions.Places.layby.at
		teleport(player, layby + Vector3.new(0, 5, 0))
		id = play({ { kind = "ride", text = "Drive", rider = "lou", at = "layby", to = "truckstop", says = { { "lou", "Nice day." } } } })
		waitFor(5, function()
			return own().ready
		end)
		local car = services.VehicleService.debugGive(player, "Sedan", CFrame.new(layby + Vector3.new(0, 4, 0)))
		task.wait(1)
		local wheel = car:WaitForChild("DriverSeat") :: VehicleSeat
		wheel:Sit(player.Character.Humanoid)
		check("they get in", waitFor(12, function()
			return own().aboard == car
		end))
		check("and sit there", waitFor(3, function()
			return own().rider and (own().rider:GetPivot().Position - car:GetPivot().Position).Magnitude < 10
		end))
		car:PivotTo(CFrame.new(Missions.Places.truckstop.at + Vector3.new(0, 4, 0)))
		check("dropped off", done(id, 10))
		player.Character.Humanoid.Sit = false
		task.wait(0.5)

		teleport(player, layby + Vector3.new(8, 5, 0))
		id = play({ { kind = "protect", text = "Guard it", at = "layby", to = "railyard", ambush = { "truckstop" }, count = 2 } })
		check("a truck of their own", waitFor(8, function()
			local run = Story.debugRun(player)
			return run and run.loan ~= nil
		end))
		r = Story.debugRun(player)
		local truck = r.loan
		truck:PivotTo(CFrame.new(Missions.Places.truckstop.at + Vector3.new(0, 4, 0)))
		check("an ambush", waitFor(6, function()
			return r.spots[1].awake and #r.spots[1].crew == 2
		end))
		task.wait(1.5)
		check("the load suffers", own().load < 1, own().load)
		for _, fighter in r.spots[1].crew do
			fighter.humanoid.Health = 0
		end
		check("seen off", waitFor(8, function()
			return r.spots[1].got
		end))
		Story.pause(player, true)

		local dock = services.TaleService.spot("cottage", "Float")
		teleport(player, dock.Position + Vector3.new(0, 5, 0))
		id = play({ { kind = "chase", text = "After them", at = "cottage:Float", course = { "skerry:Boat" }, seconds = 6, who = "voss" } })
		check("a boat to chase", waitFor(8, function()
			return own().boat ~= nil and own().going
		end))
		local boat = own().boat
		local set = boat:GetPivot().Position
		local quick = os.clock() + 25
		while not finished[id] and os.clock() < quick do
			if own().boat and own().boat.PrimaryPart then
				root().CFrame = CFrame.new(own().boat:GetPivot().Position + Vector3.new(0, 12, 0))
				root().AssemblyLinearVelocity = Vector3.zero
				boat = own().boat
				set = if own().meter then set else set
			end
			task.wait(0.05)
		end
		check("caught up with it", finished[id] == true)
		Story.pause(player, true)
		teleport(player, Vector3.new(108, 4, 252))
	end

	-- One player's scene, with everybody else there to see it (two or three players: "partners").
	local function groupTests(services, players: { Player })
		local Scene = services.SceneService
		local host = players[1]
		for i, player in players do
			services.StoryService.pause(player, true)
			services.HeatService.clear(player)
			teleport(player, Vector3.new(104 + i * 5, 4, 252))
		end
		local here = CFrame.new(110, 0.4, 262)
		local answer, over = nil, false
		Scene.play(host, "magsLedger", { here = here, friends = players }, function(_, played)
			answer, over = played, true
		end)
		local all = true
		for _, player in players do
			all = all and Scene.watching(player) and player:GetAttribute("InScene") == true
		end
		check(`all {#players} see it`, all)
		check("nobody can start on them", not services.PvpService.canHurt(players[2], host))
		check("it ends for whoever's it is", waitFor(70, function()
			return over
		end) and answer == true)
		check("and for everybody else", waitFor(20, function()
			for _, player in players do
				if Scene.watching(player) or player:GetAttribute("InScene") then
					return false
				end
			end
			return true
		end))
		local seen = true
		for i, player in players do
			seen = seen and ((services.PlayerDataService.get(player).tales.seen.magsLedger == true) == (i == 1))
		end
		check("it's only theirs to watch again", seen)
		-- somebody leaving halfway (or a client that never answers) doesn't hold it up
		over = false
		Scene.play(host, "magsLedger", { here = here, friends = players }, function()
			over = true
		end)
		task.wait(1)
		Scene.stop(players[#players])
		check("one can go without the others", not Scene.watching(players[#players]) and Scene.watching(host))
		Scene.stop(host)
		check("putting it down lets go", not host:GetAttribute("InScene") and not over)
		waitFor(45, function()
			return not Scene.watching(players[2])
		end)
	end

	return { ruleTests = ruleTests, liveTests = liveTests, groupTests = groupTests }
end
