-- Tests for police shifts and breaking out of jail (PatrolService, JailbreakService, Shared/Patrol).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Patrol = require(ReplicatedStorage.Shared.Patrol)

return function(helpers)
	local check, teleport, waitFor = helpers.check, helpers.teleport, helpers.waitFor
	local CFG = Config.Patrol

	local function ruleTests()
		check("one officer to begin with", Patrol.places(1) == 1 and Patrol.places(5) == 1)
		check("more with more about, but never many", Patrol.places(6) == 2 and Patrol.places(100) == CFG.Most)
		check("an arrest pays by how wanted they were", Patrol.arrestPay(100) > Patrol.arrestPay(50) and Patrol.arrestPay(0) == CFG.ArrestPay)
		check("staying on their tail wears them down", Patrol.pressure(0, 10, CFG.TailSeconds) == 1 and Patrol.pressure(0.5, CFG.TailStuds + 1, 1) < 0.5)
		check("losing them doesn't lose it all at once", Patrol.pressure(1, 500, 1) > 0.9 and Patrol.pressure(0, 500, 1) == 0)
		check("the clock reads right", Patrol.clock(605) == "10:05")
	end

	local function liveTests(services, player)
		local Shifts, Jails, Breaks = services.PatrolService, services.JailService, services.JailbreakService
		local Jobs, Heat, Economy, Vehicles = services.JobService, services.HeatService, services.EconomyService, services.VehicleService
		local data = services.PlayerDataService.get(player)
		services.GuideService.skip(player)
		Jobs.debugFail(player)
		Heat.clear(player)
		Jails.debugReset(player)
		services.PoliceService.releaseFrom(player)
		Shifts.debugReset(player)

		-- a shift
		local desk = Shifts.desk()
		check("there's a stand to sign on at", desk ~= nil)
		teleport(player, desk + Vector3.new(0, 3, -6))
		Heat.raiseTo(player, 60)
		check("not with the police after them", not Shifts.signOn(player))
		Heat.clear(player)
		check("not in the middle of a job", Jobs.debugAccept(player) == true and not Shifts.signOn(player))
		Jobs.debugFail(player)
		Heat.clear(player)
		local ok, why = Shifts.signOn(player)
		check("signed on", ok, why)
		local shift = Shifts.debugShift(player)
		if shift then
			check("with a patrol car", shift.car and shift.car:GetAttribute("VehicleType") == "Police" and Vehicles.getPlayerCar(player) == shift.car)
			check("not far off", (shift.car:GetPivot().Position - desk).Magnitude < 260)
			check("and a cap", shift.cap ~= nil and shift.cap.Parent == player.Character)
			check("spikes in the trunk", player:GetAttribute("Spikes") == CFG.Spikes)
			check("only once", not Shifts.signOn(player))
			local accepted, reason = Jobs.debugAccept(player)
			check("no smuggling on duty", not accepted and reason == "Not while you're on patrol", reason)
			check("no jobs to hurt anyone", services.PvpService.canHurt(player, player) == false)
			for _ = 1, 20 do
				local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
				if shift.car.DriverSeat.Occupant == humanoid then
					break
				end
				shift.car.DriverSeat:Sit(humanoid)
				task.wait(0.2)
			end
			check("they can drive it", Vehicles.getDriver(shift.car) == player)
			local call = Shifts.debugCall(player)
			check("a call comes in", call ~= nil and call.car.Parent ~= nil)
			if call then
				local from = call.chassis.Position
				check("they make a run for it", waitFor(12, function()
					return (call.chassis.Position - from).Magnitude > 40
				end), (call.chassis.Position - from).Magnitude)
				check("nobody's under arrest yet", not Shifts.arrestCall(player))
				local gave = waitFor(20, function()
					if not call.stopped and call.car.Parent then
						shift.car.PrimaryPart:SetNetworkOwner(nil)
						shift.car:PivotTo(call.chassis.CFrame * CFrame.new(0, 1, 24))
						shift.car.PrimaryPart.AssemblyLinearVelocity = call.chassis.AssemblyLinearVelocity
					end
					return call.stopped
				end)
				check("they pull over in the end", gave, call.pressure)
				local before = Economy.balance(player, "clean")
				check("under arrest", Shifts.arrestCall(player))
				check("and paid for", Economy.balance(player, "clean") == before + CFG.CallPay and shift.arrests == 1)
				check("only once each", not Shifts.arrestCall(player))
			end
			call = Shifts.debugCall(player)
			if call then
				call.driver.needsRespawn = true
				check("one that gets away is gone", waitFor(3, function()
					return shift.call ~= call
				end))
			end
			local car = shift.car
			Heat.raiseTo(player, 70)
			check("an officer who's wanted isn't one", waitFor(3, function()
				return not Shifts.isOn(player) and player:GetAttribute("OnDuty") == nil
			end))
			Heat.clear(player)
			check("the car goes back", waitFor(6, function()
				return car.Parent == nil
			end))
			check("so does the cap", player.Character:FindFirstChild("PoliceCap") == nil)
			check("and a rest before the next", not Shifts.signOn(player))
		end
		Shifts.debugReset(player)

		-- out of jail
		Breaks.debugReset()
		check("nobody to break out", not Breaks.plant(player))
		local function lockUp()
			Jails.debugReset(player)
			data.sentence = 200
			Jails.jail(player)
			task.wait(0.3)
		end
		lockUp()
		Breaks.debugLook(true)
		local owed = Jails.left(player)
		check("the tower sees them dig", Breaks.dig(player) == "caught" and Jails.left(player) > owed)
		Breaks.debugLook(false)
		local dug = true
		for _ = 1, Config.Jail.Dig.Goes do
			dug = dug and Breaks.dig(player) == "dug"
		end
		check("a tunnel, a spoonful at a time", dug and Breaks.debugState().open)
		check("there's a hole to show for it", Breaks.debugState().spot.model ~= nil)
		check("out through it", Breaks.dig(player) == "out" and not Jails.isJailed(player) and Jails.isEscaped(player))
		check("and wanted", Heat.isWanted(player))
		check("not from outside", Breaks.dig(player) == nil)
		Heat.clear(player)
		Breaks.debugReset()
		lockUp()
		check("no hole, no climbing", not Breaks.climb(player))
		check("not from the inside", not Breaks.plant(player))
		Breaks.debugBreach(nil)
		check("the wall's down", Breaks.debugState().wall.model ~= nil and Breaks.debugState().wall.climb.Enabled)
		check("over it", Breaks.climb(player) and Jails.isEscaped(player))
		Jails.debugReset(player)
		Breaks.debugReset()
		check("the wall's back up", waitFor(2, function()
			return Breaks.debugState().wall.model == nil
		end))
		Heat.clear(player)
		services.EvidenceService.debugClear(player)
		services.PoliceService.debugReset(player)
		teleport(player, desk + Vector3.new(0, 3, -6))
	end

	return { ruleTests = ruleTests, liveTests = liveTests }
end
