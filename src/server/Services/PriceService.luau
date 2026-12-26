--!strict
-- A price on somebody's head (Config.Pvp.Price). Rob another player's load, or win a few fights in a
-- row, and there's money in knocking you out: any other player can, wherever they find you (but not
-- at a safe place). They only know roughly where you are. Last long enough and part of it's yours.
--
-- The clock stops while they're somewhere nobody can touch them, so it can't be waited out at the
-- motel. If the police get them first, or they leave, nobody's paid.
--
-- For the client: the attributes Price (how much) and PriceLeft (seconds to go).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local PvpRules = require(script.Parent.Parent.Combat.PvpRules)
local EconomyService = require(script.Parent.EconomyService)
local HuntService = require(script.Parent.HuntService)
local JobService = require(script.Parent.JobService)
local PvpService = require(script.Parent.PvpService)

local CFG = Config.Pvp.Price

export type Price = {
	amount: number,
	-- seconds still to last, and os.clock() it's dropped whatever happens
	left: number,
	lapsesAt: number,
	-- the circle hunters are shown, and when it was drawn (os.clock())
	area: Vector3,
	drawnAt: number,
}

local PriceService = {}

local notice = Remotes.event("Notice")
local rng = Random.new()
local prices: { [Player]: Price } = {}
-- os.clock() of each player's latest fair knockouts
local wins: { [Player]: { number } } = {}

local function idOf(player: Player): string
	return `price:{player.UserId}`
end

local function positionOf(player: Player): Vector3?
	local character = player.Character
	return if character then character:GetPivot().Position else nil
end

local function money(amount: number): string
	local text = tostring(math.floor(amount))
	local shown = string.gsub(string.reverse(text), "(%d%d%d)", "%1,")
	return "$" .. string.gsub(string.reverse(shown), "^,", "")
end

-- Somewhere near them, with them always inside the circle.
local function drawArea(position: Vector3): Vector3
	local angle, away = rng:NextNumber(0, math.pi * 2), math.sqrt(rng:NextNumber()) * CFG.AreaRadius * 0.8
	return Vector3.new(position.X + math.cos(angle) * away, position.Y, position.Z + math.sin(angle) * away)
end

local function show(player: Player, price: Price)
	HuntService.show(player, {
		id = idOf(player),
		kind = "price",
		name = player.DisplayName,
		userId = player.UserId,
		amount = price.amount,
		position = price.area,
		radius = CFG.AreaRadius,
		endsAt = workspace:GetServerTimeNow() + price.left,
	})
end

local function clear(player: Player, how: string, text: string?)
	local price = prices[player]
	if not price then
		return
	end
	prices[player] = nil
	wins[player] = nil
	if player.Parent == Players then
		player:SetAttribute("Price", nil)
		player:SetAttribute("PriceLeft", nil)
	end
	HuntService.close(idOf(player), text)
	Analytics.event(player, "PriceOver", price.amount, { how })
end

function PriceService.of(player: Player): Price?
	return prices[player]
end

-- Puts one on them, or makes it bigger. Returns whether there's one now.
function PriceService.raise(player: Player, why: string): boolean
	local price = prices[player]
	local position = positionOf(player)
	if not position or player:GetAttribute("Jailed") or player:GetAttribute("Arena") then
		return false
	end
	if not price then
		local count = 0
		for _ in prices do
			count += 1
		end
		-- (with nobody about to come after them there'd be nothing to outlast)
		if count >= CFG.AtOnce or #HuntService.hunters(player) == 0 then
			return false
		end
		price = { amount = 0, left = CFG.Seconds, lapsesAt = os.clock() + CFG.LapseSeconds, area = drawArea(position), drawnAt = os.clock() }
		prices[player] = price
	end
	local mine = price :: Price
	mine.amount = PvpRules.price(mine.amount)
	player:SetAttribute("Price", mine.amount)
	player:SetAttribute("PriceLeft", math.ceil(mine.left))
	notice:FireClient(player, "price", `{why} There's {money(mine.amount)} on your head. Stay out of reach for {math.ceil(mine.left / 60)} minutes and {money(mine.amount * CFG.SurviveShare)} is yours.`)
	Analytics.event(player, "PriceSet", mine.amount)
	show(player, mine)
	return true
end

local function step(dt: number)
	for player, price in table.clone(prices) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local position = positionOf(player)
		if player:GetAttribute("Jailed") then
			clear(player, "jailed", `The police got to {player.DisplayName} first.`)
			continue
		elseif os.clock() > price.lapsesAt then
			notice:FireClient(player, "priceOver", "They've lost interest in you. Nobody pays for hiding.")
			clear(player, "lapsed", `The price on {player.DisplayName} has been dropped.`)
			continue
		elseif not humanoid or humanoid.Health <= 0 or not position then
			continue
		end
		if not PvpService.isSafe(position) then
			price.left -= dt
		end
		player:SetAttribute("PriceLeft", math.max(0, math.ceil(price.left)))
		if price.left <= 0 then
			local share = math.floor(price.amount * CFG.SurviveShare)
			EconomyService.grant(player, "dirty", share, "price")
			notice:FireClient(player, "priceWon", `Nobody could touch you. {money(share)} is yours.`)
			clear(player, "survived", `{player.DisplayName} got away with it.`)
		elseif os.clock() - price.drawnAt >= CFG.AreaSeconds then
			price.area, price.drawnAt = drawArea(position), os.clock()
			show(player, price)
		end
	end
end

local function onKnockout(attacker: Player, victim: Player, won: number, fair: boolean)
	local price = prices[victim]
	if price then
		if fair then
			-- (with what the knockout paid, it stops at TotalMax)
			local paid = math.clamp(Config.Pvp.TotalMax - won, 0, price.amount)
			if paid > 0 then
				EconomyService.grant(attacker, "dirty", paid, "price")
				notice:FireClient(attacker, "priceWon", `The price on {victim.DisplayName} is yours: {money(paid)}.`)
			end
			Analytics.event(attacker, "PriceClaimed", paid)
		end
		notice:FireClient(victim, "priceOver", if fair then `{attacker.DisplayName} collected on you.` else "The price on you is gone.")
		clear(victim, if fair then "claimed" else "void", if fair then `{attacker.DisplayName} collected {money(price.amount)} for {victim.DisplayName}.` else nil)
	end
	if not fair or prices[attacker] then
		return
	end
	-- a run of wins gets noticed
	local now = os.clock()
	local recent = {}
	for _, at in wins[attacker] or {} do
		if now - at < CFG.KnockoutSeconds then
			table.insert(recent, at)
		end
	end
	table.insert(recent, now)
	wins[attacker] = recent
	if #recent >= CFG.Knockouts and PriceService.raise(attacker, "You've been winning too many fights.") then
		wins[attacker] = nil
	end
end

function PriceService.init()
	PvpService.onKnockout(onKnockout)
	JobService.onStatus(function(player, status, _, details)
		if status == "pickedUp" and details and (details :: any).robbedFrom then
			PriceService.raise(player, `{(details :: any).robbedFrom} wants their load back.`)
		end
	end)
	-- knocked out by anyone else
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			clear(player, "down", `{player.DisplayName} is off the streets.`)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		clear(player, "left", `{player.DisplayName} has left town.`)
		wins[player] = nil
	end)
	task.spawn(function()
		while true do
			step(task.wait(1))
		end
	end)
end

-- Tests only: as if that many seconds had gone by; and whoever's marked isn't any more.
function PriceService.debugStep(seconds: number)
	step(seconds)
end

function PriceService.debugClear(player: Player)
	clear(player, "debug")
	wins[player] = nil
end

return PriceService
