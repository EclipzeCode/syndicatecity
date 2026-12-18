-- Times real contract routes, to tune the target times (Config.Runs.Target): AI cars drive a
-- spread of pickup -> dropoff routes at once, through live traffic, just under the speed limit and
-- slowing for corners. In a playtest: game.ServerStorage.Debug:Invoke("routes", 10)
-- Returns a line per route: the estimate the board shows, what the drive took, and the target.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local RunRules = require(ReplicatedStorage.Shared.RunRules)
local Driver = require(ServerScriptService.Server.Navigation.Driver)
local RoadGraph = require(ServerScriptService.Server.Navigation.RoadGraph)
local VehicleService = require(ServerScriptService.Server.Services.VehicleService)

local CRUISE = Config.Heat.SpeedingThreshold - 4
local CORNER = 34
local CORNER_DISTANCE = 75
local LIMIT_SECONDS = 270

local function roadPoints(tag)
	local list = {}
	for _, part in CollectionService:GetTagged(tag) do
		if part:GetAttribute("Kind") == nil then
			table.insert(list, part)
		end
	end
	return list
end

local function speedOver(a, b)
	return (b.position - a.position).Magnitude / (Config.Jobs.RouteSpeeds[a.kinds[b.id]] or Config.Jobs.RouteSpeeds.street)
end

return function(count: number?): string
	local routes = {}
	for _, pickup in roadPoints(Config.Tags.Pickup) do
		for _, dropoff in roadPoints(Config.Tags.Dropoff) do
			local seconds = RoadGraph.routeTime(pickup.Position, dropoff.Position, Config.Jobs.RouteSpeeds)
			if seconds >= Config.Jobs.MinRouteSeconds and (dropoff.Position - pickup.Position).Magnitude >= Config.Jobs.MinRouteDistance then
				table.insert(routes, { pickup = pickup, dropoff = dropoff, seconds = seconds })
			end
		end
	end
	table.sort(routes, function(a, b)
		return a.seconds < b.seconds
	end)

	-- an even spread from the shortest to the longest, each from its own pickup where it can
	local runs, used = {}, {}
	local wanted = count or 10
	for i = 1, wanted do
		local from = math.floor((i - 0.5) / wanted * #routes) + 1
		for j = from, #routes do
			local route = routes[j]
			if not used[route.pickup] then
				used[route.pickup] = true
				local a, b = RoadGraph.nearest(route.pickup.Position), RoadGraph.nearest(route.dropoff.Position)
				local path = RoadGraph.findPath(a, b, speedOver)
				if #path > 0 then
					local start, after = RoadGraph.nodes[a].position, RoadGraph.nodes[path[1]].position
					local lane = Driver.laneTarget(after, start) - start
					local at = start - lane + Vector3.new(0, 4, 0)
					local car = VehicleService.spawn("Sedan", Color3.new(1, 1, 1), CFrame.lookAt(at, Vector3.new(after.X, at.Y, after.Z)))
					table.insert(runs, { route = route, car = car, path = path, index = 1, state = Driver.new(car, a, path[1]), startedAt = os.clock(), took = nil })
				end
				break
			end
		end
	end

	local running = #runs
	local began = os.clock()
	while running > 0 and os.clock() - began < LIMIT_SECONDS do
		local dt = RunService.Heartbeat:Wait()
		local now = os.clock()
		for _, run in runs do
			if run.took or not run.car.Parent then
				continue
			end
			local nodes = RoadGraph.nodes
			local here, nextId = nodes[run.path[run.index]], run.path[run.index + 1]
			local position = run.state.chassis.Position
			local distance = (Vector3.new(here.position.X, position.Y, here.position.Z) - position).Magnitude
			if not nextId and distance < 40 then
				run.took = now - run.startedAt
				running -= 1
				run.car:Destroy()
				continue
			end
			local speed = CRUISE
			if nextId and run.state.from and distance < CORNER_DISTANCE then
				local into = (here.position - nodes[run.state.from].position).Unit
				local out = (nodes[nextId].position - here.position).Unit
				speed = if into:Dot(out) < 0.85 then CORNER else CRUISE
			elseif not nextId and distance < CORNER_DISTANCE then
				speed = CORNER
			end
			if Driver.advance(run.state, function()
				return nextId or run.path[run.index]
			end) and nextId then
				run.index += 1
			end
			Driver.cruise(run.state, speed, dt, now)
		end
	end

	local lines, ratios = {}, {}
	for _, run in runs do
		local route = run.route
		local estimate, target = math.round(route.seconds), RunRules.targetSeconds("car", route.seconds)
		if run.took then
			table.insert(ratios, run.took / route.seconds)
		elseif run.car.Parent then
			run.car:Destroy()
		end
		table.insert(lines, `{route.pickup.Name} -> {route.dropoff.Name}: estimate {estimate}s, drove {if run.took then math.round(run.took) .. "s" else "didn't finish"}, target {target}s`)
	end
	table.sort(ratios)
	if #ratios > 0 then
		table.insert(lines, string.format("drove/estimate: %.2f best, %.2f middle, %.2f worst", ratios[1], ratios[math.ceil(#ratios / 2)], ratios[#ratios]))
	end
	return table.concat(lines, "\n")
end
