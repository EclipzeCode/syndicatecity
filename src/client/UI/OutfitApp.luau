--!strict
-- The phone's Syndicate app (server: OutfitService): found a player syndicate or answer an offer
-- to join one, then run it from four tabs: Work (the big job and who's on it), Money (the treasury
-- and headquarters), People (members, roles and offers) and Heat (what the police know, and the
-- log). The server decides everything; this only shows what it says, and only the buttons the
-- player's role can use.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local AppKit = require(script.Parent.AppKit)
local GpsApp = require(script.Parent.GpsApp)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local C = Theme.Colors
local F = Theme.Fonts
local P = Theme.Phone
local CFG = Config.Outfits

local getOutfit = Remotes.func("GetOutfit")
local outfitAction = Remotes.func("OutfitAction")

local TABS = { "Work", "Money", "People", "Heat" }
local tab = "Work"
-- the member whose buttons are open, and the color picked for a new syndicate
local opened: string? = nil
local color = 1

local app: any

local function act(doing: string, action: string, a: any, b: any, done: string?): boolean
	local said: string? = nil
	local ok = app.act(doing, function()
		local went, why = outfitAction:InvokeServer(action, a, b)
		said = why
		return went, why
	end, done)
	-- (some things go through with something to say about it)
	if ok and said then
		app.status(said, C.HeatLow)
	end
	return ok
end

local function hex(value: Color3, text: string): string
	return `<font color="#{value:ToHex()}">{text}</font>`
end

local function percent(share: number): string
	return `{math.floor(share * 100 + 0.5)}%`
end

local function ago(seconds: number): string
	if seconds < 60 then
		return "now"
	elseif seconds < 3600 then
		return `{seconds // 60}m`
	elseif seconds < 86400 then
		return `{seconds // 3600}h`
	end
	return `{seconds // 86400}d`
end

-- A row of small choices, the picked one lit.
local function choices(parent: Instance, height: number, count: number, paint: (number, TextButton) -> (), pick: (number) -> ())
	local row = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height), LayoutOrder = #parent:GetChildren(), Parent = parent })
	Theme.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
	for i = 1, count do
		local b = Theme.button({ Text = "", TextSize = 12, Size = UDim2.new(1 / count, -4, 1, 0), LayoutOrder = i, Parent = row })
		paint(i, b)
		b.Activated:Connect(function()
			pick(i)
		end)
	end
end

---------------------------------------------------------------------------------------------------

local function paintRating(view: any)
	if not view.rate then
		return
	end
	local card = app.card(1, "Your last outside job")
	app.text(card, `Did <b>{view.rate}</b> pay what they promised?`, 13)
	app.button(card, "They did", true, function()
		act("Passing it on…", "rate", true)
	end)
	app.button(card, "They cheated me", true, function()
		act("Passing it on…", "rate", false)
	end, true)
end

local function paintNone(view: any)
	if view.loading then
		app.text(app.card(2), "Finding your syndicate…", 13, C.TextDim)
		return
	end
	for i, offer in view.offers do
		local card = app.card(10 + i, "An offer")
		app.text(card, hex(offer.color, "●") .. ` <b>{offer.name}</b>`, 16, C.Text, F.Bold)
		app.text(card, `From {offer.by}. {if offer.formal then "You'd be a full member straight away." else `You'd be on probation for your first {CFG.ProbationLoads} loads.`}`, 12, C.TextDim)
		app.button(card, "Join", true, function()
			act("Shaking hands…", "accept", offer.id, nil, "You're in")
		end)
		app.button(card, "No thanks", true, function()
			act("Turning them down…", "decline", offer.id)
		end, true)
	end
	local clean = (player:GetAttribute("CleanCash") :: number?) or 0
	local card = app.card(50, "Start your own")
	app.text(card, "Take on big jobs, split the loads between your people, people for hire and anyone who wants the work, and keep what's left.", 12, C.TextDim)
	if app.locked(card, CFG.Rank) then
		app.text(card, "Anyone can join one that's already going.", 12, C.TextDim)
		return
	end
	app.input(card, "name", "Name it", CFG.NameLength[2])
	choices(card, 26, #CFG.Colors, function(i, b)
		b.BackgroundColor3 = CFG.Colors[i]
		b.Text = if i == color then "✓" else ""
	end, function(i)
		color = i
		app.repaint()
	end)
	app.button(card, `Found it · {Theme.money(CFG.Fee)} from the bank`, clean >= CFG.Fee, function()
		if act("Putting the word out…", "found", app.typed("name"), color, "You're the boss now") then
			app.clearTyped("name")
			tab = "Work"
		end
	end)
end

local function paintHead(o: any)
	local card = app.card(2)
	app.text(card, hex(o.color, "●") .. ` <b>{o.name}</b>`, 18, C.Text, F.Bold)
	local probation = if o.probation then ` · {o.probation} loads to go` else ""
	app.text(card, `{o.role}{probation} · {hex(C.Cash, Theme.money(o.treasury))} in the treasury`, 12, C.TextDim)
	choices(card, 28, #TABS, function(i, b)
		local on = TABS[i] == tab
		b.Text = TABS[i]
		b.BackgroundColor3 = if on then P.Accent else P.Hairline
		b.TextColor3 = if on then P.OnAccent else C.Text
	end, function(i)
		tab = TABS[i]
		app.repaint()
	end)
	-- a second leader's word is worth seeing on any tab
	for i, request in o.pending do
		local ask = app.card(3 + i, "Needs a second leader")
		app.text(ask, request.text, 13)
		if request.mine then
			app.button(ask, "Call it off", true, function()
				act("Calling it off…", "answer", request.id, false)
			end, true)
		else
			app.button(ask, "Agree", true, function()
				act("Signing off…", "answer", request.id, true)
			end)
			app.button(ask, "Refuse", true, function()
				act("Refusing…", "answer", request.id, false)
			end, true)
		end
	end
	if o.vote then
		local ask = app.card(9, "Nobody's in charge")
		app.text(ask, "The leaders are gone. Open People and vote for a new boss.", 13)
	end
end

---------------------------------------------------------------------------------------------------

local function paintWork(o: any)
	local op = o.op
	local card = app.card(20, "The job")
	if op then
		local s = op.states
		app.text(card, op.org, 16, C.Text, F.Bold)
		app.text(card, `{op.name} · worth {Theme.money(op.value)} if every load arrives`, 12, C.TextDim)
		app.meter(card, (s.done + s.lost) / op.total, C.Cash)
		local parts = { `{s.done} of {op.total} delivered` }
		if s.taken + s.hired > 0 then
			table.insert(parts, `{s.taken + s.hired} on the road`)
		end
		if s.lost > 0 then
			table.insert(parts, hex(C.Danger, `{s.lost} lost`))
		end
		app.text(card, table.concat(parts, " · "), 13)
		if s.open > 0 then
			app.text(card, `{s.open} up for grabs in the Contracts app. Whoever takes one, every member who's on gets paid.`, 12, C.TextDim)
		end
		if o.perms.post then
			app.button(card, `Everyone on gets {percent(op.share)} of a load`, true, function()
				act("Changing the terms…", "terms", "share")
			end, true)
			app.button(card, if op.public then "Open to anyone" else "Members only", true, function()
				act("Changing the terms…", "terms", "public")
			end, true)
			if op.public then
				app.button(card, if op.stiff then "Outsiders get cheated" else "Outsiders get paid in full", true, function()
					act("Changing the terms…", "terms", "stiff")
				end, true)
				if op.stiff then
					app.text(card, "They'll tell people, and it gets you noticed.", 12, C.HeatLow)
				end
			end
			if s.taken + s.hired == 0 then
				app.confirm(card, "abandon", "Walk away from it", "Sure? Tap again to walk away", true, function()
					act("Walking away…", "abandon")
				end)
			end
		end
	elseif o.perms.post then
		app.text(card, "The city's organizations have loads to move. Take one on, then hand the loads out.", 12, C.TextDim)
		for _, kind in CFG.Ops do
			local enough = o.count >= kind.Members
			app.button(card, `{kind.Name} · {kind.Loads} loads{if enough then "" else ` · needs {kind.Members} members`}`, enough, function()
				act("Making the call…", "start", kind.Id, nil, "The loads are on your board")
			end)
		end
	else
		app.text(card, "Nothing on right now. A leader has to take on a job first.", 12, C.TextDim)
	end

	if not o.perms.hire then
		return
	end
	local people = app.card(21, `For hire {#o.hires}/{CFG.Hires.Max}`)
	app.text(people, `They run a load by themselves in {CFG.Hires.RunSeconds // 60} minutes. If they're caught, the load's gone and so are they.`, 12, C.TextDim)
	local open = op and op.states.open > 0
	for _, hire in o.hires do
		app.text(people, `<b>{hire.name}</b> · skill {hire.skill}/5 · {Theme.money(hire.wage)} a load · {hire.jobs} done`, 13)
		if hire.loyalty then
			app.text(people, `Loyalty {math.floor(hire.loyalty)}/5 · greed {hire.greed}/5 · nerve {hire.nerve}/5`, 12, C.TextDim)
		end
		if hire.back then
			app.text(people, `Back in about {math.max(1, math.ceil(hire.back / 60))} minutes`, 12, C.TextDim)
			continue
		end
		app.button(people, `Send {hire.name} on a load`, open == true and o.treasury >= hire.wage, function()
			act("Handing over the keys…", "send", hire.id)
		end)
		if not hire.loyalty then
			app.button(people, `Look into them · {Theme.money(CFG.Hires.CheckPrice)}`, o.treasury >= CFG.Hires.CheckPrice, function()
				act("Asking around…", "check", hire.id)
			end, true)
		end
		app.confirm(people, "letGo" .. hire.id, "Let them go", "Sure? Tap again to let them go", true, function()
			act("Letting them go…", "letGo", hire.id)
		end)
	end
	for _, hire in o.candidates do
		app.button(people, `Hire {hire.name} · skill {hire.skill}/5 · {Theme.money(hire.wage)} a load`, true, function()
			act("Making an offer…", "hire", hire.id)
		end, true)
	end
end

local function paintMoney(o: any)
	local dirty = (player:GetAttribute("DirtyCash") :: number?) or 0
	local card = app.card(20, "Treasury")
	app.text(card, Theme.money(o.treasury), 20, C.Cash, F.Bold)
	app.text(card, `Cash. {percent(o.upkeep)} of what a load brings in goes on running costs, more as you grow and get noticed.`, 12, C.TextDim)
	for _, amount in CFG.Puts do
		app.button(card, `Put in {Theme.money(amount)}`, dirty >= amount, function()
			act("Counting it…", "put", amount)
		end, true)
	end
	if o.limit > 0 then
		local left = math.max(0, o.limit - o.taken)
		app.text(card, if o.alone
			then "It's only you, so take what you like."
			elseif o.leader then `You can take {Theme.money(left)} more today. Past that, a second leader has to agree.`
			else `You can take {Theme.money(left)} more today.`, 12, C.TextDim)
		for _, amount in CFG.Takes do
			app.button(card, `Take out {Theme.money(amount)}`, o.treasury >= amount and (o.leader or amount <= left), function()
				act("Counting it…", "take", amount)
			end)
		end
		if o.leader and o.treasury > 0 then
			app.confirm(card, "takeAll", `Take out all of it · {Theme.money(o.treasury)}`, "Sure? Tap again to take it all", true, function()
				act("Counting it…", "take", o.treasury)
			end)
		end
	end

	local base = app.card(21, "Headquarters")
	local hq = o.hq
	if hq then
		Theme.owned(base)
		app.text(base, hq.where, 16, C.Text, F.Bold)
		if hq.raidIn then
			app.text(base, hex(C.Danger, `<b>The police get there in {math.max(1, math.ceil(hq.raidIn / 60))} minutes.</b> Clear the vault.`), 13)
		end
		app.text(base, `Vault: {hq.goods} of {hq.slots} goods`, 13)
		if o.perms.vault and hq.near then
			app.button(base, "Put your goods in", hq.goods < hq.slots, function()
				act("Stacking it up…", "store")
			end)
			app.button(base, "Take everything out", hq.goods > 0, function()
				act("Loading up…", "empty")
			end)
		elseif o.perms.vault then
			app.text(base, "Go there to use the vault.", 12, C.TextDim)
		end
		if hq.position then
			app.button(base, "Directions", true, function()
				GpsApp.choosePlace({ name = hq.where, kind = "hideout", position = hq.position })
				app.status("Route on your GPS", C.Cash)
			end, true)
		end
		app.button(base, if hq.spawn then "You spawn here · stop" else "Spawn here", true, function()
			act("Sorting out a bed…", "spawn")
		end, true)
		app.text(base, "Members can go in at the door.", 12, C.TextDim)
		for _, upgrade in (CFG.HQ :: any).Upgrades do
			if hq.up[upgrade.Id] then
				app.owned(base, `<b>{upgrade.Name}</b>  {hex(C.Cash, Theme.money(upgrade.Price))}`)
			else
				app.text(base, `<b>{upgrade.Name}</b> · {upgrade.Text}`, 12, C.TextDim)
				if o.leader then
					app.button(base, `Build it · {Theme.money(upgrade.Price)}`, o.treasury >= upgrade.Price, function()
						act("Getting the builders in…", "upgradeHq", upgrade.Id)
					end)
				end
			end
		end
		if o.leader then
			app.confirm(base, "sellHq", `Sell it for {Theme.money(hq.worth)}`, "Sure? Tap again to sell", hq.goods == 0, function()
				act("Finding a buyer…", "sellHq")
			end)
		end
	else
		app.text(base, "Somewhere for everyone to spawn, with a vault for goods. It comes out of the treasury.", 12, C.TextDim)
		if o.leader then
			for _, kind in { "cabin", "warehouse", "office", "stronghold" } do
				local place = (CFG.HQ :: any)[kind]
				local what = `{place.Name or (Config.Hideouts.Kinds :: any)[kind].Name} · {Theme.money(place.Price)} · holds {place.Slots}`
				if place.Rank and not Unlocks.allows(player:GetAttribute("Rank"), place.Rank) then
					app.text(base, what, 13, C.TextDim)
					app.locked(base, place.Rank)
					continue
				end
				app.button(base, what, o.treasury >= place.Price, function()
					act("Signing the papers…", "buyHq", kind)
				end)
			end
		end
	end
end

local function paintMember(o: any, card: Frame, member: any)
	if o.vote and member.away < CFG.InactiveDays then
		app.button(card, `Vote for {member.name}`, true, function()
			act("Casting your vote…", "vote", member.uid)
		end)
	end
	if member.uid == o.me or not o.leader or member.roleId == "boss" then
		return
	end
	local mayChange = o.boss or member.roleId ~= "under"
	app.button(card, if opened == member.uid then "Close" else "Manage", true, function()
		opened = if opened == member.uid then nil else member.uid
		app.repaint()
	end, true)
	if opened ~= member.uid then
		return
	end
	if mayChange and member.roleId ~= "member" then
		app.button(card, "Make a full member", true, function()
			act("Spreading the word…", "role", member.uid, "member")
		end, true)
	end
	if mayChange then
		for _, role in o.roles do
			if role.id ~= member.roleId then
				app.button(card, `Make {role.name}`, true, function()
					act("Spreading the word…", "role", member.uid, role.id)
				end, true)
			end
		end
	end
	if o.boss then
		if member.roleId ~= "under" then
			app.confirm(card, "under" .. member.uid, "Make an underboss", "They can do almost anything. Tap again", true, function()
				act("Spreading the word…", "role", member.uid, "under")
			end)
		end
		app.button(card, if member.heir then `Next in line: number {member.heir} · take off` else "Put next in line", true, function()
			act("Writing it down…", "heir", member.uid)
		end, true)
		app.confirm(card, "transfer" .. member.uid, "Hand them the syndicate", "You'd step down. Tap again to do it", true, function()
			act("Handing it over…", "transfer", member.uid)
		end)
	end
	app.confirm(card, "kick" .. member.uid, "Throw them out", if member.roleId == "prospect" then "Sure? Tap again" else "Needs a second leader. Tap again to ask", true, function()
		act("Putting it to them…", "kick", member.uid)
	end)
end

local function paintPeople(o: any)
	local card = app.card(20, `Members {o.count}/{CFG.MaxMembers}`)
	for _, member in o.members do
		local where = if member.here then hex(C.Cash, "here") elseif member.away > 0 then `{member.away}d away` else "elsewhere"
		app.text(card, `<b>{member.name}</b> · {member.role} · {member.loads} loads · {where}`, 13)
		if member.suspect then
			app.text(card, hex(C.HeatLow, "Your questions led back to them"), 12)
		end
		paintMember(o, card, member)
	end
	if o.perms.invite then
		local ask = app.card(21, "Bring someone in")
		if #o.invitable == 0 then
			app.text(ask, "Everyone here is spoken for.", 12, C.TextDim)
		end
		for _, other in o.invitable do
			app.button(ask, `Invite {other.name}`, true, function()
				act("Sending word…", "invite", other.id, false, "They've got your offer")
			end, true)
			if o.leader then
				app.button(ask, `Offer {other.name} full membership`, true, function()
					act("Sending word…", "invite", other.id, true, "They've got your offer")
				end, true)
			end
		end
	end
	if o.leader then
		local roles = app.card(22, `Roles {#o.roles}/{CFG.MaxRoles}`)
		app.text(roles, "What someone who isn't a leader may do. Tap to switch things on and off.", 12, C.TextDim)
		for _, role in o.roles do
			app.text(roles, role.name, 15, C.Text, F.Bold)
			for _, perm in CFG.Perms do
				app.button(roles, `{if role.perms[perm.Id] then "✓ " else ""}{perm.Name}`, true, function()
					act("Changing it…", "editRole", role.id, perm.Id)
				end, true)
			end
			app.button(roles, if role.limit > 0 then `Takes out up to {Theme.money(role.limit)} a day` else "Can't take money out", true, function()
				act("Changing it…", "editRole", role.id, "limit")
			end, true)
			app.confirm(roles, "drop" .. role.id, "Scrap this role", "Sure? Tap again", true, function()
				act("Scrapping it…", "dropRole", role.id)
			end)
		end
		if #o.roles < CFG.MaxRoles then
			app.input(roles, "role", "Name a new role", CFG.NameLength[2])
			app.button(roles, "Add it", true, function()
				if act("Adding it…", "addRole", app.typed("role")) then
					app.clearTyped("role")
				end
			end)
		end
	end
	local out = app.card(23)
	if o.boss then
		app.confirm(out, "dissolve", "Dissolve the syndicate", if o.hq then "This can't be undone, and the headquarters goes too. Tap again" else "This can't be undone. Tap again", true, function()
			act("Going your separate ways…", "dissolve")
		end)
	else
		app.confirm(out, "leave", "Leave the syndicate", "Sure? Tap again to leave", true, function()
			act("Slipping away…", "leave")
		end)
	end
end

local function paintHeat(o: any)
	local card = app.card(20, "What the police know")
	local t = o.tier
	local shade = C.Cash:Lerp(C.HeatHigh, math.clamp((t.at - 1) / (t.of - 1), 0, 1))
	app.text(card, t.name, 20, shade, F.Bold)
	app.meter(card, t.share, shade)
	app.text(card, t.text, 12, C.TextDim)
	app.text(card, "It fades when things are quiet. Outside drivers and people for hire draw less of it than members do.", 12, C.TextDim)
	app.text(card, if o.links == 0
		then "Nothing ties you to anyone here."
		else `You can be tied to {o.links} {if o.links == 1 then "member" else "members"}, from riding along and signing for money. If one talks, it goes on your file.`, 12)
	if o.rating then
		app.text(card, `{o.rating.up} of {o.rating.of} outside drivers say you paid what you promised.`, 12, C.TextDim)
	end
	if o.leader and not o.alone then
		app.button(card, `Find out who's talking · {Theme.money(CFG.Investigate.Price)}`, o.treasury >= CFG.Investigate.Price, function()
			act("Asking around…", "investigate")
		end)
	end
	local log = app.card(21, "Lately")
	for _, entry in o.log do
		app.text(log, `{hex(C.TextDim, ago(entry.ago))}  {entry.text}`, 12)
	end
end

app = AppKit.new({
	title = "Syndicate",
	idle = "Your own people",
	seconds = 6,
	fetch = function()
		return getOutfit:InvokeServer()
	end,
	paint = function(view)
		paintRating(view)
		local o = view.outfit
		if not o then
			paintNone(view)
			return
		end
		paintHead(o)
		if tab == "Work" then
			paintWork(o)
		elseif tab == "Money" then
			paintMoney(o)
		elseif tab == "People" then
			paintPeople(o)
		else
			paintHeat(o)
		end
	end,
})

return app
