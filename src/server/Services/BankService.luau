--!strict
-- The bank downtown: the only way to turn dirty cash into clean money for now. Deposits are made
-- in person, at the teller (a part tagged Config.Tags.Bank, built by MapBuilder across the street
-- from the police station), through the phone's Bank app. The bank watches the account
-- (Shared/BankRules): a deposit that's too big, or one too many lately, is flagged, adds heat,
-- stays on record in the player's save (deposits) and goes into their police file as evidence
-- (EvidenceService; bigger deposits are stronger evidence).
--
-- v0.6 withdrawals: clean money comes back out at the same teller as cash on you, the cash a
-- bust can take and the black market takes. Nobody looks twice at money leaving a bank.
--
-- Wire transfers: clean money from one player's account to another's in the same server, from the
-- phone, wherever they are. Never flagged, and it can't be taken back.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BankRules = require(ReplicatedStorage.Shared.BankRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Evidence = require(script.Parent.Parent.Police.Evidence)
local EconomyService = require(script.Parent.EconomyService)
local EvidenceService = require(script.Parent.EvidenceService)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local BANK = Config.Bank

export type BankView = {
	dirty: number,
	clean: number,
	-- the account's suspicion now, and what's gone through it in the window
	suspicion: number,
	windowTotal: number,
	windowCount: number,
	-- seconds until the oldest deposit in the window drops out (0 if none)
	clearsIn: number,
	nearBank: boolean,
	flaggedOnRecord: number,
}

export type DepositResult = { amount: number, flagged: boolean, heat: number, reason: string?, suspicion: number }

local BankService = {}

local lastDeposit: { [Player]: number } = {}
local lastWithdrawal: { [Player]: number } = {}
local lastWire: { [Player]: number } = {}

local notice = Remotes.event("Notice")
-- seconds added to os.time() (tests move the clock forward instead of waiting half an hour)
local clockOffset = 0

local function now(): number
	return os.time() + clockOffset
end

local function tellers(): { BasePart }
	local parts = {}
	for _, p in CollectionService:GetTagged(Config.Tags.Bank) do
		if p:IsA("BasePart") then
			table.insert(parts, p)
		end
	end
	return parts
end

function BankService.isNearBank(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, teller in tellers() do
		if (teller.Position - root.Position).Magnitude <= BANK.Reach then
			return true
		end
	end
	return false
end

function BankService.view(player: Player): BankView
	local data = PlayerDataService.get(player)
	local deposits = if data then data.deposits else {}
	local t = now()
	local total, count = BankRules.window(deposits, t)
	local clearsIn, flagged = 0, 0
	for _, d in deposits do
		if t - d.at < BANK.WindowSeconds and clearsIn == 0 then
			clearsIn = BANK.WindowSeconds - (t - d.at)
		end
		flagged += if d.flagged then 1 else 0
	end
	return {
		dirty = EconomyService.balance(player, "dirty"),
		clean = EconomyService.balance(player, "clean"),
		suspicion = BankRules.suspicion(total, count),
		windowTotal = total,
		windowCount = count,
		clearsIn = clearsIn,
		nearBank = BankService.isNearBank(player),
		flaggedOnRecord = flagged,
	}
end

-- Deposits `amount` of dirty cash as clean money.
function BankService.deposit(player: Player, amount: unknown): (boolean, DepositResult | string)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < BANK.MinDeposit or amount > 1e9 then
		return false, `Deposits start at {BANK.MinDeposit}`
	end
	local data = PlayerDataService.get(player)
	if not data then
		return false, "Still loading your save"
	end
	if not BankService.isNearBank(player) then
		return false, "Deposits are made at the bank, downtown"
	end
	if HeatService.isWanted(player) then
		return false, "The teller won't serve you with the police after you"
	end
	local clock = os.clock()
	if clock - (lastDeposit[player] or -math.huge) < BANK.Cooldown then
		return false, "Slow down"
	end
	local value = amount :: number
	if EconomyService.balance(player, "dirty") < value then
		return false, "You don't have that much dirty cash"
	end
	local t = now()
	local assessment = BankRules.assess(data.deposits, t, value)
	if not EconomyService.convert(player, "dirty", "clean", value, "deposit") then
		return false, "You don't have that much dirty cash"
	end
	lastDeposit[player] = clock
	table.insert(data.deposits, { at = t, amount = value, flagged = assessment.flagged })
	data.deposits = BankRules.prune(data.deposits, t)
	if assessment.flagged then
		HeatService.add(player, assessment.heat)
		EvidenceService.add(player, {
			kind = "deposit",
			strength = Evidence.depositStrength(value, Config.Evidence.Strength),
			place = "Island Savings Bank",
		})
	end
	return true, {
		amount = value,
		flagged = assessment.flagged,
		heat = assessment.heat,
		reason = assessment.reason,
		suspicion = assessment.suspicion,
	}
end

-- Takes `amount` of clean money out as cash on the player (v0.6).
function BankService.withdraw(player: Player, amount: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < BANK.MinWithdrawal or amount > 1e9 then
		return false, `Withdrawals start at {BANK.MinWithdrawal}`
	end
	if not PlayerDataService.get(player) then
		return false, "Still loading your save"
	end
	if not BankService.isNearBank(player) then
		return false, "Withdrawals are made at the bank, downtown"
	end
	if HeatService.isWanted(player) then
		return false, "The teller won't serve you with the police after you"
	end
	local clock = os.clock()
	if clock - (lastWithdrawal[player] or -math.huge) < BANK.Cooldown then
		return false, "Slow down"
	end
	if not EconomyService.convert(player, "clean", "dirty", amount :: number, "withdrawal") then
		return false, "You don't have that much in the bank"
	end
	lastWithdrawal[player] = clock
	return true, nil
end

local function money(amount: number): string
	local text = string.reverse(string.format("%d", amount))
	return "$" .. (string.gsub(string.reverse((string.gsub(text, "(%d%d%d)", "%1,"))), "^,", ""))
end

-- Sends `amount` of clean money to the player with `userId`, who has to be in the server.
function BankService.wire(player: Player, userId: unknown, amount: unknown): (boolean, string?)
	if player:GetAttribute("Jailed") then
		return false, "Not from a jail cell"
	end
	if typeof(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < BANK.MinWire or amount > BANK.MaxWire then
		return false, `Between {money(BANK.MinWire)} and {money(BANK.MaxWire)} at a time`
	end
	local to = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if not to then
		return false, "They've left"
	end
	if to == player then
		return false, "That's your own account"
	end
	if not PlayerDataService.get(player) or not PlayerDataService.get(to) then
		return false, "Still loading. Try again in a moment."
	end
	local clock = os.clock()
	if clock - (lastWire[player] or -math.huge) < BANK.WireCooldown then
		return false, "Wait a few seconds between wires"
	end
	if not EconomyService.transfer(player, to, "clean", amount, "wire") then
		return false, "You don't have that much in the bank"
	end
	lastWire[player] = clock
	notice:FireClient(to, "wire", `{player.DisplayName} wired you {money(amount)}. It's in your bank.`)
	return true, nil
end

function BankService.init()
	Remotes.func("GetBank").OnServerInvoke = function(player: Player)
		return BankService.view(player)
	end
	Remotes.func("Deposit").OnServerInvoke = function(player: Player, amount: unknown)
		return BankService.deposit(player, amount)
	end
	Remotes.func("Withdraw").OnServerInvoke = function(player: Player, amount: unknown)
		return BankService.withdraw(player, amount)
	end
	Remotes.func("Wire").OnServerInvoke = function(player: Player, userId: unknown, amount: unknown)
		return BankService.wire(player, userId, amount)
	end
	PlayerDataService.onLeft(function(player)
		lastDeposit[player] = nil
		lastWithdrawal[player] = nil
		lastWire[player] = nil
	end)
end

-- Studio test hooks (see Tools.ServerTests).
function BankService.debugReset(player: Player)
	lastDeposit[player] = nil
	lastWithdrawal[player] = nil
	lastWire[player] = nil
end

-- Moves the bank's clock forward, as if `seconds` had passed.
function BankService.debugAdvance(seconds: number)
	clockOffset += seconds
end

return BankService
