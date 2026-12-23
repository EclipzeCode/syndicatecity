--!strict
-- Convoys (Config.Pvp.Convoy): one big van load for a player syndicate. Whoever starts it drives; the
-- moment it's loaded, everyone who isn't with them hears about it and can come and take it, like any
-- high-risk load (JobService). Members who bring it in with them are paid as well.
--
-- Started from the Rivals app by anyone allowed to run the syndicate's jobs, once every so often.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Analytics = require(script.Parent.Parent.Analytics)
local JobKinds = require(script.Parent.Parent.Jobs.JobKinds)
local Outfits = require(script.Parent.Parent.Jobs.Outfits)
local EconomyService = require(script.Parent.EconomyService)
local HuntService = require(script.Parent.HuntService)
local JobService = require(script.Parent.JobService)
local OutfitService = require(script.Parent.OutfitService)
local PartnerService = require(script.Parent.PartnerService)
local ProgressionService = require(script.Parent.ProgressionService)

local CFG = Config.Pvp.Convoy

type Convoy = { driver: Player, outfit: string, name: string, color: Color3, contract: Types.Contract, loaded: boolean, toldAt: number }

local ConvoyService = {}

local notice = Remotes.event("Notice")
-- by syndicate id: the one that's on, and when they can next have one (os.clock())
local convoys: { [string]: Convoy } = {}
local readyAt: { [string]: number } = {}

local function idOf(convoy: Convoy): string
	return `convoy:{convoy.outfit}`
end

local function tell(convoy: Convoy, text: string, except: Player?)
	for _, member in Players:GetPlayers() do
		if member ~= except and OutfitService.idOf(member) == convoy.outfit then
			notice:FireClient(member, "convoy", text)
		end
	end
end

local function show(convoy: Convoy)
	local character = convoy.driver.Character
	if not character then
		return
	end
	convoy.toldAt = os.clock()
	HuntService.show(convoy.driver, {
		id = idOf(convoy),
		kind = "convoy",
		name = convoy.name,
		userId = convoy.driver.UserId,
		amount = math.round(convoy.contract.payout * Config.Pvp.StolenShare / 10) * 10,
		position = character:GetPivot().Position,
		color = convoy.color,
	})
end

local function finish(convoy: Convoy, text: string?)
	if convoys[convoy.outfit] == convoy then
		convoys[convoy.outfit] = nil
	end
	HuntService.close(idOf(convoy), text)
end

-- Whether the player could start one, and if not, why.
function ConvoyService.mayStart(player: Player): (boolean, string?)
	local outfit = OutfitService.of(player)
	if not outfit then
		return false, "Convoys are for syndicates"
	elseif not Outfits.can(outfit, tostring(player.UserId), "post") then
		return false, "You're not allowed to run jobs for them"
	elseif not JobKinds.allows(ProgressionService.rank(player).Id, "van") then
		return false, "Get your van license first: that's a Hauler's job"
	elseif convoys[outfit.id] then
		return false, `{convoys[outfit.id].driver.DisplayName} is already driving one`
	elseif #OutfitService.members(player) < CFG.Members then
		return false, "You need another member here to escort it"
	end
	local left = (readyAt[outfit.id] or 0) - os.clock()
	if left > 0 then
		return false, `Next one in {math.ceil(left / 60)} min`
	end
	return true, nil
end

function ConvoyService.start(player: Player): (boolean, string?)
	local ok, why = ConvoyService.mayStart(player)
	local outfit = OutfitService.of(player)
	if not ok or not outfit then
		return false, why
	end
	local color = Config.Outfits.Colors[outfit.color] or Config.Outfits.Colors[1]
	-- (being on it before the job's taken, for the job's own updates)
	local contract, refused = JobService.startConvoy(player, outfit.name, color, CFG.PayScale)
	if not contract then
		return false, refused
	end
	local convoy: Convoy = { driver = player, outfit = outfit.id, name = outfit.name, color = color, contract = contract, loaded = false, toldAt = 0 }
	convoys[outfit.id] = convoy
	readyAt[outfit.id] = os.clock() + CFG.CooldownSeconds
	tell(convoy, `{player.DisplayName} is driving a convoy from {contract.pickupName} to {contract.dropoffName}. Ride along: you're paid if you're there when it arrives.`, player)
	Analytics.event(player, "ConvoyStart", contract.payout)
	return true, nil
end

function ConvoyService.of(player: Player): Convoy?
	return convoys[OutfitService.idOf(player)]
end

local function arrived(convoy: Convoy, paid: number)
	local character = convoy.driver.Character
	local here = if character then character:GetPivot().Position else nil
	local count = 0
	for _, member in OutfitService.members(convoy.driver) do
		local theirs = member.Character
		local humanoid = theirs and theirs:FindFirstChildOfClass("Humanoid")
		if member == convoy.driver or not here or not theirs or not humanoid or humanoid.Health <= 0 or count >= CFG.Escorts then
			continue
		end
		if ((theirs :: Model):GetPivot().Position - here).Magnitude <= CFG.EscortReach then
			count += 1
			-- (someone on the job itself has their cut already)
			local share = if PartnerService.hostOf(member) == convoy.driver then 0 else math.round(paid * CFG.EscortShare / 10) * 10
			if share > 0 then
				EconomyService.grant(member, "dirty", share, "convoy")
			end
			notice:FireClient(member, "convoyPaid", if share > 0 then `The convoy made it. ${share} for the escort.` else "The convoy made it.")
			Analytics.event(member, "ConvoyEscort", share)
		end
	end
	finish(convoy, `{convoy.name}'s convoy got through.`)
end

function ConvoyService.init()
	JobService.onStatus(function(player, status, contract, details)
		for _, convoy in table.clone(convoys) do
			if convoy.driver ~= player or not contract or contract.id ~= convoy.contract.id then
				continue
			end
			if status == "pickedUp" and not convoy.loaded then
				convoy.loaded = true
				show(convoy)
			elseif status == "delivered" then
				arrived(convoy, if details and (details :: any).paid then (details :: any).paid else 0)
			elseif status == "failed" or status == "canceled" or status == "busted" then
				tell(convoy, "The convoy's lost.", player)
				finish(convoy, `{convoy.name}'s convoy is finished.`)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for _, convoy in table.clone(convoys) do
			if convoy.driver == player then
				finish(convoy, `{convoy.name}'s convoy is finished.`)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, convoy in table.clone(convoys) do
				local driver = convoy.driver
				if not JobService.isOnJob(driver) then
					finish(convoy, `{convoy.name}'s convoy is finished.`)
				elseif convoy.loaded and driver:GetAttribute("TakeBackBy") then
					-- somebody has it. From here on it's between them
					HuntService.close(idOf(convoy), "Somebody got to the convoy first.")
				elseif convoy.loaded and driver:GetAttribute("HasCargo") and os.clock() - convoy.toldAt >= CFG.TellSeconds then
					show(convoy)
				end
			end
		end
	end)
end

-- Tests only: they can have another one straight away.
function ConvoyService.debugReady(player: Player)
	readyAt[OutfitService.idOf(player)] = nil
end

return ConvoyService
