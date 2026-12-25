--!strict
-- Midnight Body Shop in Slackwater (a part tagged Tags.BodyCounter): the looks sold nowhere else
-- (Shared/Looks, the ones with shop = "body") and paint, for dirty cash, on the cars, boats and planes
-- the player owns. They won't touch anything while the police are after its owner.
--
-- What's owned and worn is LooksService's, and the paint DealershipService's; this is the counter.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DealershipService = require(script.Parent.DealershipService)
local HeatService = require(script.Parent.HeatService)
local LooksService = require(script.Parent.LooksService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local CFG = Config.BodyShop

local BodyShopService = {}

local last: { [Player]: number } = {}

local function isAt(player: Player): boolean
	local character = player.Character
	local at = character and character:GetPivot().Position
	for _, counter in CollectionService:GetTagged(Config.Tags.BodyCounter) do
		if at and counter:IsA("BasePart") and (counter.Position - at).Magnitude <= CFG.Reach then
			return true
		end
	end
	return false
end

-- What stops them doing business, if anything does.
local function refused(player: Player): string?
	if player:GetAttribute("Jailed") then
		return "Not from a jail cell"
	elseif not PlayerDataService.get(player) then
		return "Still loading your save"
	end
	local attention = player:GetAttribute("PoliceAttention")
	if HeatService.isWanted(player) or (typeof(attention) == "string" and attention ~= "") then
		return "Not with the police on you"
	end
	local now = os.clock()
	if now - (last[player] or -math.huge) < CFG.Cooldown then
		return "Slow down"
	end
	last[player] = now
	return nil
end

-- Puts a look on (buying it first): LooksService.set, with this shop's own on sale.
function BodyShopService.look(player: Player, vehicleType: unknown, id: unknown, price: unknown): (boolean, string?)
	local why = refused(player)
	if why then
		return false, why
	end
	return LooksService.set(player, vehicleType, id, price, "body")
end

function BodyShopService.paint(player: Player, index: unknown, vehicleType: unknown): (boolean, string?)
	local why = refused(player)
	if why then
		return false, why
	end
	return DealershipService.buyPaint(player, index, vehicleType, CFG.PaintPrice)
end

function BodyShopService.plate(player: Player, vehicleType: unknown, text: unknown, price: unknown): (boolean, string?)
	local why = refused(player)
	if why then
		return false, why
	end
	return LooksService.setPlate(player, vehicleType, text, price)
end

function BodyShopService.init()
	for name, run in { BodyLook = BodyShopService.look, BodyPaint = BodyShopService.paint, SetPlate = BodyShopService.plate } :: { [string]: any } do
		Remotes.func(name).OnServerInvoke = function(player: Player, ...: unknown)
			if not isAt(player) then
				return false, `That's done at {CFG.Name}`
			end
			return run(player, ...)
		end
	end
	PlayerDataService.onLeft(function(player)
		last[player] = nil
	end)
end

function BodyShopService.debugReset(player: Player)
	last[player] = nil
	DealershipService.debugReset(player)
	LooksService.debugPlateReset(player)
end

function BodyShopService.debugIsAt(player: Player): boolean
	return isAt(player)
end

return BodyShopService
