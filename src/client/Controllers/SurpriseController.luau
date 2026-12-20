--!strict
-- A rival buyer's offer for the load (server: SurpriseService), on the yes-or-no card (UI/AskCard):
-- who's asking, the price, where to take it, and what it costs with the syndicate.
--
-- (The other surprises need no screen of their own: a moved dropoff arrives as a job update, and a
-- rival's car as a notice.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local SurpriseController = {}

local answerOffer = Remotes.func("AnswerOffer")
local busy = false

local function answer(accept: boolean)
	if busy then
		return
	end
	busy = true
	local ok, done, err = pcall(function()
		return answerOffer:InvokeServer(accept)
	end)
	busy = false
	if not ok then
		HudController.notify("info", "No signal", "Try again.", 4)
	elseif not done and typeof(err) == "string" then
		HudController.notify("info", "No deal", err, 5)
	end
end

local function setOffer(offer: Types.BuyerOffer?)
	if not offer then
		AskCard.hide("offer")
		return
	end
	local owed = if offer.owed > 0 then ` You'd owe them the {Theme.money(offer.owed)} they paid.` else ""
	AskCard.show("offer", {
		title = `{offer.buyer} will buy the load`,
		color = offer.color:Lerp(Color3.new(1, 1, 1), 0.25),
		body = `{Theme.money(offer.price)} in cash at {offer.place}. {offer.syndicate} won't forgive it.{owed}`,
		accept = "Sell it",
		decline = "No deal",
		expiresAt = offer.expiresAt,
		seconds = Config.Runs.Surprises.OfferSeconds,
		onAnswer = answer,
	})
end

function SurpriseController.init()
	Remotes.event("BuyerOffer").OnClientEvent:Connect(setOffer)
end

return SurpriseController
