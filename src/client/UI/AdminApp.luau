--!strict
-- The phone's Admin app, for the game's owner only (server: AdminService, which checks who's asking
-- every time). Pick someone in the server, then set their rank or give them money.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AppKit = require(script.Parent.AppKit)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local F = Theme.Fonts
local MAX_GIVE = Config.Admin.MaxGive

local getAdmin = Remotes.func("GetAdmin")
local adminAction = Remotes.func("AdminAction")

local app: any
local chosen: number? = nil

local function rankName(id: string): string
	for _, rank in Config.Progression.Ranks do
		if rank.Id == id then
			return rank.Name
		end
	end
	return id
end

local function who(row: any): string
	return if row.displayName == row.name then row.name else `{row.displayName} (@{row.name})`
end

local function act(done: string, ...: any)
	local args = table.pack(...)
	app.act("Working…", function()
		return adminAction:InvokeServer(table.unpack(args, 1, args.n))
	end, done)
end

local function paintPlayer(row: any)
	local card = app.card(1)
	app.text(card, who(row), 16, C.Text, F.Bold)
	app.text(card, `{rankName(row.rank)} · {row.streetRep} Street Rep\nBank {Theme.money(row.clean)} · Cash {Theme.money(row.dirty)}`, 12, C.TextDim)
	app.button(card, "Someone else", true, function()
		chosen = nil
		app.repaint()
	end, true)

	local ranks = app.card(2, "Rank")
	for _, rank in Config.Progression.Ranks do
		if rank.Id == row.rank then
			app.button(ranks, `{rank.Name} · now`, false, function() end)
		else
			app.confirm(ranks, "rank" .. rank.Id, `{rank.Name} · {rank.StreetRep} Street Rep`, `Make them {rank.Name}? Tap again`, true, function()
				act(`{row.displayName} is {rank.Name}`, "rank", row.userId, rank.Id)
			end)
		end
	end
	app.text(ranks, "Their Street Rep is set to the start of the rank.", 11, C.TextDim)

	local give = app.card(3, "Give money")
	app.input(give, "amount", "Amount", 10)
	local function send(currency: string, where: string)
		-- ("$1,500" is fine too)
		local digits = string.gsub(app.typed("amount"), "[$,%s]", "")
		local amount = if string.match(digits, "^%d+$") then tonumber(digits) else nil
		if not amount or amount < 1 or amount > MAX_GIVE then
			app.status(`Type an amount, up to {Theme.money(MAX_GIVE)}`, C.Danger)
			return
		end
		act(`Gave {row.displayName} {Theme.money(amount)} {where}`, "money", row.userId, amount, currency)
	end
	app.button(give, "Put it in their bank (clean)", true, function()
		send("clean", "in the bank")
	end)
	app.button(give, "Give it as cash (dirty)", true, function()
		send("dirty", "in cash")
	end, true)
end

app = AppKit.new({
	title = "Admin",
	idle = "Only you can see this",
	-- (not often: a tap is lost if the buttons are redrawn in the middle of it)
	seconds = 10,
	fetch = function()
		return getAdmin:InvokeServer()
	end,
	paint = function(view)
		for _, row in view.players do
			if row.userId == chosen then
				paintPlayer(row)
				return
			end
		end
		chosen = nil
		local card = app.card(1, `In this server · {#view.players}`)
		for _, row in view.players do
			app.button(card, `{who(row)}\n{rankName(row.rank)}`, true, function()
				chosen = row.userId
				app.clearTyped("amount")
				app.repaint()
			end, true)
		end
	end,
})

-- Whether the player gets the app at all. Yields.
function app.allowed(): boolean
	local ok, view = pcall(function()
		return getAdmin:InvokeServer()
	end)
	return ok and typeof(view) == "table"
end

return app
