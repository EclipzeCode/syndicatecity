--!strict
-- Bail: paying to get someone out of Ironhold (JailService) before their time's up.
--
--   at the jail      the window by the gate (the BailDesk tag) lists everyone inside; anyone
--                    standing at it can pay for any of them, from the bank
--   for your own     when someone in a player syndicate goes in, the members who are here are
--                    asked (the "BailAsk" event): from the syndicate's treasury, or their own bank,
--                    from wherever they are
--
-- The price goes by the time they have left (Jail.bail), so it falls as they serve it. Whoever's
-- let out walks out of the front with nothing owed. The client is BailController.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)
local Jail = require(script.Parent.Parent.Police.Jail)
local EconomyService = require(script.Parent.EconomyService)
local JailService = require(script.Parent.JailService)
local OutfitService = require(script.Parent.OutfitService)

local CFG = Config.Jail.Bail

export type Row = { userId: number, name: string, seconds: number, price: number, yours: boolean }
export type View = { inmates: { Row }, treasury: number? }

local BailService = {}

local askEvent = Remotes.event("BailAsk")
local notice = Remotes.event("Notice")
-- whose bail is being paid right now
local paying: { [Player]: boolean } = {}
local lastAct: { [Player]: number } = {}

function BailService.price(inmate: Player): number
	return Jail.bail(JailService.left(inmate), CFG)
end

local function sameOutfit(a: Player, b: Player): boolean
	local outfit = OutfitService.of(a)
	return outfit ~= nil and OutfitService.of(b) == outfit
end

function BailService.atDesk(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end
	local at = character:GetPivot().Position
	for _, part in CollectionService:GetTagged(Config.Tags.BailDesk) do
		if part:IsA("BasePart") and (part.Position - at).Magnitude <= CFG.Reach then
			return true
		end
	end
	return false
end

function BailService.view(player: Player): View
	local rows = {}
	for _, inmate in Players:GetPlayers() do
		if inmate ~= player and JailService.isJailed(inmate) then
			table.insert(rows, {
				userId = inmate.UserId,
				name = inmate.DisplayName,
				seconds = JailService.left(inmate),
				price = BailService.price(inmate),
				yours = sameOutfit(player, inmate),
			})
		end
	end
	table.sort(rows, function(a, b)
		if a.yours ~= b.yours then
			return a.yours
		end
		return string.lower(a.name) < string.lower(b.name)
	end)
	local outfit = OutfitService.of(player)
	return { inmates = rows, treasury = if outfit then outfit.treasury else nil }
end

-- Pays `userId`'s bail, from the player's bank ("own") or their syndicate's treasury
-- ("syndicate"). `most`: the price they were shown; it's never more than that. Yields.
function BailService.pay(player: Player, userId: unknown, from: unknown, most: unknown): (boolean, string?)
	if typeof(userId) ~= "number" or userId ~= userId or typeof(most) ~= "number" or most ~= most or (from ~= "own" and from ~= "syndicate") then
		return false, "Bad request"
	end
	local inmate = Players:GetPlayerByUserId(userId)
	if JailService.isJailed(player) then
		return false, "Not from a jail cell"
	elseif not inmate or inmate == player or not JailService.isJailed(inmate) then
		return false, "They're already out"
	end
	local family = sameOutfit(player, inmate)
	if from == "syndicate" and not family then
		return false, "They're not in your syndicate"
	elseif not family and not BailService.atDesk(player) then
		return false, "Pay at the window outside the jail"
	elseif paying[inmate] then
		return false, "Somebody's paying it right now"
	end
	local price = BailService.price(inmate)
	if price > most then
		return false, "Their bail just went up"
	end
	paying[inmate] = true
	-- (the money leaves first; it goes back if they got out some other way meanwhile)
	local ok, why = true, nil :: string?
	if from == "own" then
		if not EconomyService.spend(player, "clean", price, "bail") then
			ok, why = false, "Not enough in the bank"
		end
	else
		ok, why = OutfitService.payBail(player, inmate, price)
	end
	paying[inmate] = nil
	if not ok then
		return false, why
	end
	if inmate.Parent ~= Players or not JailService.isJailed(inmate) then
		if from == "own" then
			EconomyService.grant(player, "clean", price, "bail")
		else
			OutfitService.returnBail(player, price)
		end
		return false, "They're already out"
	end
	Analytics.event(player, "Bail", price, { from :: string })
	JailService.bailOut(inmate, `{player.DisplayName} posted your bail{if from == "syndicate" then " with the syndicate's money" else ""}. You owe them one.`)
	notice:FireClient(player, "free", `{inmate.DisplayName} is out.`)
	return true, nil
end

-- Someone's gone in: the members of their syndicate who are here are asked.
local function ask(inmate: Player)
	task.wait(CFG.AskDelay)
	local outfit = OutfitService.of(inmate)
	if not outfit or not JailService.isJailed(inmate) then
		return
	end
	local now = workspace:GetServerTimeNow()
	for _, member in OutfitService.members(inmate) do
		if member ~= inmate and not JailService.isJailed(member) then
			askEvent:FireClient(member, {
				userId = inmate.UserId,
				name = inmate.DisplayName,
				price = BailService.price(inmate),
				syndicate = outfit.name,
				treasury = outfit.treasury,
				expiresAt = now + CFG.AskSeconds,
				seconds = CFG.AskSeconds,
			})
		end
	end
end

function BailService.init()
	Remotes.func("Bail").OnServerInvoke = function(player: Player, action: unknown, userId: unknown, from: unknown, most: unknown): (any, string?)
		if action ~= "pay" then
			return BailService.view(player)
		end
		local now = os.clock()
		if now - (lastAct[player] or -math.huge) < 0.4 then
			return false, "One thing at a time"
		end
		lastAct[player] = now
		return BailService.pay(player, userId, from, most)
	end
	JailService.onJailed(ask)
	-- out again: nothing left to ask about
	JailService.onReleased(function(inmate)
		askEvent:FireAllClients({ userId = inmate.UserId, out = true })
	end)
	Players.PlayerRemoving:Connect(function(player)
		paying[player], lastAct[player] = nil, nil
		if JailService.isJailed(player) then
			askEvent:FireAllClients({ userId = player.UserId, out = true })
		end
	end)
end

return BailService
