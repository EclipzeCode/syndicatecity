--!strict
-- Smuggling routes of a player's own (Shared/Routes): paid for by the trip, in dirty cash. Whoever's
-- driving goes in at one end with everyone in the car and comes out at the other. Not with the police
-- looking, and it takes some heat off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Routes = require(ReplicatedStorage.Shared.Routes)
local Analytics = require(script.Parent.Parent.Analytics)
local PropKit = require(script.Parent.Parent.Vehicles.PropKit)
local SideProps = require(script.Parent.Parent.Vehicles.SideProps)
local EconomyService = require(script.Parent.EconomyService)
local FeatService = require(script.Parent.FeatService)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PoliceService = require(script.Parent.PoliceService)
local ProgressionService = require(script.Parent.ProgressionService)
local SideService = require(script.Parent.SideService)
local VehicleService = require(script.Parent.VehicleService)

local FADE = 0.7

local RouteService = {}

local notice = Remotes.event("Notice")
local rideEvent = Remotes.event("RouteRide")
local rng = Random.new()
-- where a car comes out at each end, by route
local outs: { [string]: { CFrame } } = {}
local riding: { [Player]: boolean } = {}

local function hasRank(player: Player, route: Routes.Route): boolean
	return Goals.index(ProgressionService.rank(player).Id) >= Goals.index(route.rank)
end

local function rankName(id: string): string
	return (Config.Progression.Ranks :: any)[Goals.index(id)].Name
end

function RouteService.trips(player: Player, id: string): number
	local data = PlayerDataService.get(player)
	return if data then data.routes[id] or 0 else 0
end

function RouteService.pay(player: Player, id: unknown): (boolean, string?)
	local route, data = Routes.get(id), PlayerDataService.get(player)
	if not route or not data then
		return false, "Bad request"
	elseif not hasRank(player, route) then
		return false, `That's for {string.lower(rankName(route.rank))}s and up`
	elseif (data.routes[route.id] or 0) + route.trips > Routes.Most then
		return false, "That's plenty of trips for now"
	elseif not EconomyService.spend(player, "dirty", route.price, "route") then
		return false, `It's {SideService.money(route.price)} in dirty cash`
	end
	data.routes[route.id] = (data.routes[route.id] or 0) + route.trips
	local all = true
	for _, one in Routes.List do
		all = all and data.routes[one.id] ~= nil
	end
	if all then
		FeatService.reach(player, "routes", 1)
	end
	Analytics.event(player, "RoutePaid", route.price, { route.id })
	notice:FireClient(player, "route", `{route.name} is open to you for {data.routes[route.id]} trips.`)
	return true, nil
end

-- Everyone in the car, or just them.
local function party(player: Player): ({ Player }, Model?)
	local car = VehicleService.getOccupiedCar(player)
	if not car then
		return { player }, nil
	end
	local list = {}
	for _, seat in car:GetDescendants() do
		if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant then
			local who = Players:GetPlayerFromCharacter(seat.Occupant.Parent)
			if who then
				table.insert(list, who)
			end
		end
	end
	return list, car
end

local function send(route: Routes.Route, side: number, who: { Player }, car: Model?)
	local out = outs[route.id][side]
	local line = route.lines[rng:NextInteger(1, #route.lines)]
	for _, player in who do
		riding[player] = true
		rideEvent:FireClient(player, { name = route.name, line = line, color = route.color, seconds = route.seconds })
	end
	local chassis = car and car.PrimaryPart
	task.wait(FADE)
	if chassis then
		pcall(function()
			chassis:SetNetworkOwner(nil)
		end)
		chassis.Anchored = true
		chassis.AssemblyLinearVelocity, chassis.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	end
	for _, player in who do
		task.spawn(function()
			pcall(function()
				player:RequestStreamAroundAsync(out.Position, 5)
			end)
		end)
	end
	task.wait(route.seconds - FADE * 2)
	if car and chassis and car.Parent then
		local tuning: any = Config.Vehicles.Types[car:GetAttribute("VehicleType") :: string]
		local lift = if tuning and tuning.RideHeight then tuning.RideHeight + tuning.Size.Y / 2 + 0.4 else 4
		car:PivotTo(out * CFrame.new(0, lift, 0))
		task.wait(0.5)
		chassis.Anchored = false
		local driver = VehicleService.getDriver(car)
		if driver then
			pcall(function()
				chassis:SetNetworkOwner(driver)
			end)
		end
	elseif not car then
		local character = who[1].Character
		if character then
			character:PivotTo(out * CFrame.new(0, 3.2, 0))
		end
	end
	for _, player in who do
		riding[player] = nil
		if player.Parent then
			PoliceService.releaseFrom(player)
			HeatService.add(player, -Routes.Cooling)
			FeatService.count(player, "backways")
		end
	end
end

-- Goes in at end `side` of a route.
function RouteService.go(player: Player, id: string, side: number): (boolean, string?)
	local route, data = Routes.get(id), PlayerDataService.get(player)
	local character = player.Character
	local from = outs[id] and outs[id][side]
	if not route or not data or not character or not from or riding[player] then
		return false, "Not right now"
	elseif SideService.busy(player) then
		return false, "Not right now"
	elseif (character:GetPivot().Position - from.Position).Magnitude > Routes.Reach + 12 then
		return false, "Get closer"
	elseif not hasRank(player, route) then
		return false, `That's for {string.lower(rankName(route.rank))}s and up`
	end
	local who, car = party(player)
	if car and VehicleService.getDriver(car) ~= player then
		return false, "That's up to whoever's driving"
	elseif car and car.PrimaryPart and car.PrimaryPart.AssemblyLinearVelocity.Magnitude > 14 then
		return false, "Slow down first"
	elseif HeatService.isWanted(player) and PoliceService.canSee(player) then
		return false, "They're right behind you. Lose them first"
	end
	local trips = data.routes[id] or 0
	if trips <= 0 then
		SideService.ask(player, "route", {
			title = route.name,
			color = route.color,
			body = `{route.about} {SideService.money(route.price)} in dirty cash keeps it open for {route.trips} trips.`,
			accept = "Pay",
			decline = "Not now",
			seconds = 20,
		}, function(accept)
			if accept then
				local ok, why = RouteService.pay(player, id)
				if ok then
					ok, why = RouteService.go(player, id, side)
				end
				if not ok then
					notice:FireClient(player, "info", why or "Not right now")
				end
			end
		end)
		return true, nil
	end
	data.routes[id] = trips - 1
	Analytics.event(player, "RouteUsed", 1, { id })
	task.spawn(send, route, if side == 1 then 2 else 1, who, car)
	return true, nil
end

function RouteService.view(player: Player): { any }
	local list = {}
	for _, route in Routes.List do
		table.insert(list, {
			id = route.id,
			trips = RouteService.trips(player, route.id),
			locked = if hasRank(player, route) then nil else rankName(route.rank),
		})
	end
	return list
end

function RouteService.init()
	local home = Instance.new("Folder")
	home.Name = "Routes"
	home.Parent = workspace
	for _, route in Routes.List do
		outs[route.id] = {}
		for i, spot in route.ends do
			local base, point = SideProps.routeEnd(home, route, spot)
			outs[route.id][i] = base
			local prompt = PropKit.prompt(point, "RoutePrompt", "Go through", route.name, { hold = 0.5, reach = 20 })
			prompt.Triggered:Connect(function(player)
				local ok, why = RouteService.go(player, route.id, i)
				if not ok then
					notice:FireClient(player, "info", why or "Not right now")
				end
			end)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		riding[player] = nil
	end)
end

-- Studio test hook: where a car comes out at each end.
function RouteService.debugOuts(id: string): { CFrame }
	return outs[id]
end

function RouteService.debugRiding(player: Player): boolean
	return riding[player] == true
end

return RouteService
