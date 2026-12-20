--!strict
-- Jobs with a friend (server: PartnerService): the invite card, the question when someone gets in
-- the player's car, and news about a partner. Asking someone along is on the phone's current job
-- (UI/PartnerRow); the job itself reaches the partner as ordinary job updates (PhoneController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local C = Theme.Colors

local PartnerController = {}

local busy = false

-- Sends an answer, and says why if it came to nothing.
local function send(remote: string, argument: any)
	if busy then
		return
	end
	busy = true
	local ok, done, err = pcall(function()
		return Remotes.func(remote):InvokeServer(argument)
	end)
	busy = false
	if not ok then
		HudController.notify("info", "No signal", "Try again.", 4)
	elseif not done and typeof(err) == "string" then
		HudController.notify("info", "No partner", `{err}.`, 5)
	end
end

local function onUpdate(update: Types.PartnerUpdate)
	if update.kind == "clear" then
		AskCard.hide("invite")
	elseif update.kind == "note" then
		HudController.notify("info", update.title or "", update.text, 6)
	elseif update.kind == "invite" then
		local pay = if update.pay then ` You'd make about {Theme.money(update.pay)}.` else ""
		AskCard.show("invite", {
			title = `{update.name} wants you along`,
			color = C.Accent,
			body = `Ride with them: {update.cargo} to {update.place}.{pay}`,
			accept = "I'm in",
			decline = "Not now",
			expiresAt = workspace:GetServerTimeNow() + (update.seconds or 20),
			seconds = update.seconds or 20,
			onAnswer = function(accept)
				send("AnswerInvite", accept)
			end,
		})
	elseif update.kind == "rider" then
		AskCard.show("rider", {
			title = `{update.name} got in your car`,
			color = C.Accent,
			body = "Bring them along on this job? They're paid on top of you, and you make a little more.",
			accept = "Ask them",
			decline = "No",
			expiresAt = workspace:GetServerTimeNow() + (update.seconds or 20),
			seconds = update.seconds or 20,
			onAnswer = function(accept)
				AskCard.hide("rider")
				if accept then
					send("InvitePartner", update.userId)
				end
			end,
		})
	end
end

function PartnerController.init()
	Remotes.event("PartnerUpdate").OnClientEvent:Connect(onUpdate)
end

return PartnerController
