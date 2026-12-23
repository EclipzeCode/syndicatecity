-- Tests for the Backlot and what goes with it: emotes, the radio, pool, darts, the arcade machines and
-- car meets.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arcade = require(ReplicatedStorage.Shared.Arcade)
local Config = require(ReplicatedStorage.Shared.Config)
local Emotes = require(ReplicatedStorage.Shared.Emotes)
local Pool = require(ReplicatedStorage.Shared.Pool)
local Radio = require(ReplicatedStorage.Shared.Radio)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Backlot

	local function ruleTests()
		local seen, bad = {}, nil
		for _, emote in Emotes.List do
			if seen[emote.id] or #emote.keys == 0 or emote.keys[1].at ~= 0 or emote.keys[#emote.keys].at >= emote.seconds then
				bad = emote.id
			end
			seen[emote.id] = true
		end
		check("every emote's its own, and loops", bad == nil, bad)
		local robot = Emotes.get("robot") :: any
		local a, b, mix = Emotes.at(robot, robot.seconds * 3 + 0.56)
		check("an emote goes round and round", a == robot.keys[2].pose and b == robot.keys[3].pose and math.abs(mix - 0.5) < 0.05, mix)
		check("no such emote", Emotes.get("floss") == nil and Emotes.get(3) == nil)

		local first = Radio.Stations[1]
		local track, at = Radio.now(first, first.tracks[1].seconds + 5)
		check("the radio moves on to the next song", track == first.tracks[2] and math.abs(at - 5) < 0.01)
		check("everyone's at the same place in it", select(2, Radio.now(first, 1e9)) == select(2, Radio.now(first, 1e9)))
		local id: string? = nil
		for _ = 1, #Radio.Stations + 1 do
			id = Radio.after(id)
		end
		check("round the dial and off", id == "" and Radio.after("") == first.id)

		check("darts: the bull, a triple twenty, a double three", Arcade.dart(0, 0) == 50 and Arcade.dart(0, 0.6) == 60 and Arcade.dart(0, -0.96) == 6)
		check("a plain six, off to the right", Arcade.dart(0.8, 0) == 6 and Arcade.dart(-0.8, 0) == 11)
		check("off the board's nothing", Arcade.dart(0.9, 0.9) == 0)
		local loose, steady = 0, 0
		for i = 1, 200 do
			loose += Vector2.new(Arcade.wander(i / 9, 0)).Magnitude
			steady += Vector2.new(Arcade.wander(i / 9, 1)).Magnitude
		end
		check("holding still steadies the hand", steady < loose * 0.5)
		check("a crate dropped straight keeps its width", select(2, Arcade.drop(0.51, 0.4, 0.5, 0.4)) == 0.4)
		local x, w = Arcade.drop(0.6, 0.4, 0.5, 0.4)
		check("what hangs over's lost", math.abs(w - 0.3) < 1e-6 and math.abs(x - 0.55) < 1e-6, w)
		check("missing it altogether", select(2, Arcade.drop(1, 0.4, 0.5, 0.4)) == 0)
		check("a score has to fit the time", Arcade.fair("stack", 10, 20) and not Arcade.fair("stack", 500, 20) and not Arcade.fair("stack", 0 / 0, 20)
			and not Arcade.fair("stack", 1.5, 20) and not Arcade.fair("nope", 1, 20))

		local rack = Pool.rack()
		local apart = true
		for i = 1, 8 do
			for j = i + 1, 8 do
				local p, q = rack[i] :: any, rack[j] :: any
				apart = apart and math.sqrt((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2) >= Pool.Radius * 2 - 1e-4
			end
		end
		check("the rack's set with no balls overlapping", apart)
		local one, two = Pool.shoot(rack, 0.01, 1), Pool.shoot(rack, 0.01, 1)
		local same = #one.frames == #two.frames
		for i, ball in one.frames[#one.frames] do
			local other = two.frames[#two.frames][i] :: any
			same = same and (ball == false) == (other == false) and (ball == false or ((ball :: any).x == other.x and (ball :: any).z == other.z))
		end
		check("the same break always goes the same way", same)
		check("it's over in good time, and on the table", one.seconds < 14 and one.seconds > 1, one.seconds)
		check("a break hits the front ball first", one.first == 2)
		local function table_(cue: any, others: { [number]: any }): any
			local balls = { cue, false, false, false, false, false, false, false } :: any
			for i, b in others do
				balls[i] = b
			end
			return balls
		end
		-- a gold ball hanging over the corner, the cue ball in line with it
		local before = table_({ x = 2.4, z = 0.2 }, { [2] = { x = 3.9, z = 1.7 }, [3] = { x = -2, z = 1 }, [5] = { x = 0, z = -1 }, [8] = { x = -3, z = -1 } })
		local shot = Pool.shoot(before, math.rad(45), 0.35)
		check("a straight pot goes down", table.find(shot.potted, 2) ~= nil and table.find(shot.potted, 1) == nil, table.concat(shot.potted, ","))
		local verdict = Pool.judge(before, shot, nil)
		check("the first one down settles the colors, and you go again", verdict.group == "gold" and verdict.again and not verdict.foul)
		check("hitting the other side's ball first is a foul", Pool.judge(before, shot, "navy").foul ~= nil)
		local alone = Pool.shoot(before, math.rad(-90), 0.05)
		check("touching nothing's a foul", Pool.judge(before, alone, "gold").foul ~= nil)
		local last = table_({ x = 2.4, z = 0.2 }, { [8] = { x = 3.9, z = 1.7 }, [5] = { x = 0, z = -1 } })
		local win = Pool.shoot(last, math.rad(45), 0.35)
		check("the black wins it with your colors gone", Pool.judge(last, win, "gold").won == true)
		check("and loses it with some left", Pool.judge(last, win, "navy").won == false)
		local far, met = Pool.aim(before, math.rad(45))
		check("the guide line stops at the ball it'll meet", met == 2 and far > 1.5 and far < 2.1, far)
		local crowded = table_(false, { [2] = { x = Pool.Head, z = 0 } })
		Pool.respot(crowded)
		check("the cue ball goes back where there's room", crowded[1] ~= false and math.abs(crowded[1].z) >= Pool.Radius * 2)
	end

	local function liveTests(services, player)
		local Props = require(game:GetService("ServerScriptService").Server.Vehicles.BacklotProps)
		local built = Props.build()
		local data = services.PlayerDataService.get(player)
		local hadGames, hadFeats = table.clone(data.games), table.clone(data.feats.progress)
		services.PoliceService.leaveAlone(player, true)
		teleport(player, (built.base * CFrame.new(-11, 3, -14)).Position)
		task.wait(0.6)

		check("the Backlot's up", #built.tables == 2 and #built.boards == 2 and #built.machines == 4)
		local clash = nil
		for _, model in built.folder:GetChildren() do
			for _, part in (if model:IsA("Model") then model:GetDescendants() else {}) do
				if part:IsA("BasePart") and part.Position.Y < -1 then
					clash = part.Name
				end
			end
		end
		check("nothing's sunk in the ground", clash == nil, clash)

		local character = player.Character
		check("a dance", services.EmoteService.play(player, "robot") and character:GetAttribute("Emote") == "robot")
		check("stops when they say", not services.EmoteService.play(player, "") and character:GetAttribute("Emote") == nil)
		check("a wave", services.EmoteService.play(player, "wave"))
		check("ends by itself", waitFor(5, function()
			return character:GetAttribute("Emote") == nil
		end))

		check("no radio on foot", not services.RadioService.tune(player, "corner"))

		-- pool, on your own
		local PoolS = services.PoolService
		check("sitting down at a table", PoolS.join(player, 1) and not PoolS.join(player, 2))
		check("busy while they play", player:GetAttribute("Playing") == "pool" and not services.ArcadeService.darts(player, 1))
		local game1 = PoolS.debugGame(1)
		check("not a shot from nowhere", not PoolS.shoot(player, 0 / 0, 1) and not PoolS.shoot(player, "x", 1))
		check("a break", PoolS.shoot(player, 0.01, 0.9))
		check("one at a time", not PoolS.shoot(player, 0.01, 0.9))
		local start = game1.balls
		check("the balls come to rest, moved", waitFor(16, function()
			return game1.balls ~= start
		end))
		task.wait(0.3)
		local part, spot = game1.table.balls[2], game1.balls[2]
		check("and lie where the server has them", spot == false or (part.Position - (game1.table.cloth * CFrame.new((spot :: any).x, Pool.Radius, (spot :: any).z)).Position).Magnitude < 0.05)
		PoolS.leave(player)
		check("up from the table", player:GetAttribute("Playing") == nil and #game1.players == 0)

		-- darts
		local A = services.ArcadeService
		data.games = {}
		teleport(player, built.boards[1].stand.Position)
		task.wait(0.4)
		check("stepping up to the board", A.darts(player, 1))
		check("a bullseye", A.throw(player, 0, 0) == 50)
		check("not two at once", A.throw(player, 0, 0) == nil)
		for _ = 2, Arcade.Darts do
			task.wait(0.4)
			A.throw(player, 0, 0.6)
		end
		check("nine darts, and that's it", data.games.darts == 50 + 60 * 8 and A.throw(player, 0, 0) == nil, data.games.darts)
		check("the best is up on the board", A.records().darts ~= nil)
		check("a feat for steady hands", services.FeatService.isDone(player, "darts"))
		A.stop(player)
		teleport(player, built.machines[2].spot.Position)
		task.wait(0.4)
		check("a machine", A.machine(player, 2))
		check("no made-up scores", not A.score(player, 9000) and data.games.stack == nil)
		task.wait(1.2)
		check("a fair one's kept", A.score(player, 3) and data.games.stack == 3)
		A.stop(player)

		-- the car meet
		local Meets, Vehicles = services.MeetService, services.VehicleService
		Meets.debug().clear()
		local ok = Meets.enter(player)
		check("no car, no meet", not ok)
		local car = Vehicles.debugGive(player, "Sedan", built.lot * CFrame.new(0, 4, 0))
		task.wait(1)
		check("the lot's clear to park on", car.PrimaryPart ~= nil and (car.PrimaryPart.Position - built.lot.Position).Magnitude < 12)
		local why
		ok, why = Meets.enter(player)
		check("a car in the line-up", ok, why)
		check("only the once", not Meets.enter(player))
		check("and the phone says so", services.HangoutService.view(player).cars == 1)
		check("no voting for yourself", not Meets.vote(player, player.UserId))
		local seat = car:FindFirstChildWhichIsA("VehicleSeat", true)
		teleport(player, (built.lot * CFrame.new(8, 4, 0)).Position)
		if seat then
			seat:Sit(character:FindFirstChildOfClass("Humanoid"))
			task.wait(0.6)
			check("the radio's on", services.RadioService.tune(player, "dusty") and car:GetAttribute("Radio") == "dusty")
			check("no such station", not services.RadioService.tune(player, "nope"))
			check("and off", services.RadioService.tune(player, "") and car:GetAttribute("Radio") == "")
			character:FindFirstChildOfClass("Humanoid").Sit = false
			task.wait(0.5)
		end
		car:Destroy()
		check("driving off takes it out", waitFor(3, function()
			return Meets.cars() == 0
		end))
		Meets.debug().clear()
		data.games = hadGames
		data.feats.progress = hadFeats
		data.feats.done.darts = nil
		services.PoliceService.leaveAlone(player, false)
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
