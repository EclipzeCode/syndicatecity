--!strict
-- What the phone, the status panel and the van's own marker say about somebody's convoy
-- (HuntController, RivalsApp, Ideas, TargetController). Stopping one means shooting it, so it says so.

local Types = require(script.Parent.Types)

local ConvoyText = {}

-- "The Rooks'", "Marlow Family's"
function ConvoyText.their(name: string?): string
	local who = name or "Somebody"
	return if string.sub(who, -1) == "s" then who .. "'" else who .. "'s"
end

-- "The Rooks are", "Marlow Family is"
function ConvoyText.are(name: string?): string
	local who = name or "Somebody"
	return `{who} {if string.sub(who, 1, 4) == "The " and string.sub(who, -1) == "s" then "are" else "is"}`
end

local function ride(hunt: Types.HuntView): string
	return hunt.ride or "van"
end

function ConvoyText.title(hunt: Types.HuntView): string
	return `Shoot up {ConvoyText.their(hunt.name)} {ride(hunt)}`
end

-- What to do next, on the status panel.
function ConvoyText.line(hunt: Types.HuntView): string
	if not hunt.stopped then
		return `Shoot {ConvoyText.their(hunt.name)} {ride(hunt)} until it breaks down`
	elseif hunt.left == nil then
		return `Knock out {ConvoyText.their(hunt.name)} crew and take the load from the {ride(hunt)}`
	elseif hunt.left > 0 then
		return `Knock out {ConvoyText.their(hunt.name)} crew · {hunt.left} left`
	end
	return `Take the load from the back of the {ride(hunt)}`
end

-- The question on the phone.
function ConvoyText.ask(hunt: Types.HuntView, money: string): string
	local extra = if hunt.escort then " There's a second car guarding it." elseif hunt.ride == "armored van" then " It's armored, so it takes more hits." elseif hunt.ride == "getaway car" then " It's quick, but it won't take many hits." else ""
	return `{ConvoyText.are(hunt.name)} moving a load worth {money}. Shoot the {ride(hunt)} until it breaks down, knock out the crew and take it.{extra}`
end

-- How, the first time they get near it.
ConvoyText.How = "Get ahead of it, hop out and shoot it until it breaks down. Blocking it in with your car works too."

return ConvoyText
