--!strict
-- What the jobs on the side have in common (TrainService, CasinoService, RouteService, RoadsideService):
-- a line at the top of the screen with a place on the map, and a yes-or-no card. Client: SideController.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

export type View = { line: string, target: Vector3?, name: string?, color: Color3, endsAt: number? }
export type Ask = { title: string, color: Color3, body: string, accept: string, decline: string, alt: string?, seconds: number }
type Waiting = { expires: number, onAnswer: (accept: boolean, alt: boolean) -> () }

local SideService = {}

local updateEvent = Remotes.event("SideUpdate")
local askEvent = Remotes.event("SideAsk")
local shown: { [Player]: { [string]: string } } = {}
local waiting: { [Player]: { [string]: Waiting } } = {}

function SideService.money(n: number): string
	local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. text:gsub("^,", "")
end

-- What `player` is doing for `group` (nil: nothing any more). Safe to call as often as you like.
function SideService.show(player: Player, group: string, view: View?)
	local mine = shown[player]
	if not mine then
		mine = {}
		shown[player] = mine
	end
	local at = view and view.target
	local key = if view then `{view.line}|{view.name or ""}|{if at then `{at.X // 20},{at.Z // 20}` else ""}|{math.floor(view.endsAt or 0)}` else ""
	if (mine[group] or "") == key then
		return
	end
	mine[group] = key
	if player.Parent == Players then
		updateEvent:FireClient(player, group, view)
	end
end

function SideService.line(player: Player, group: string): string
	return shown[player] and shown[player][group] or ""
end

-- Asks them something. Not answering in time is a no, and `onAnswer` isn't called for it.
function SideService.ask(player: Player, id: string, ask: Ask, onAnswer: (accept: boolean, alt: boolean) -> ())
	waiting[player] = waiting[player] or {}
	waiting[player][id] = { expires = os.clock() + ask.seconds + 1, onAnswer = onAnswer }
	local sent = table.clone(ask) :: any
	sent.expiresAt = workspace:GetServerTimeNow() + ask.seconds
	askEvent:FireClient(player, id, sent)
end

function SideService.unask(player: Player, id: string)
	if waiting[player] and waiting[player][id] then
		waiting[player][id] = nil
		if player.Parent == Players then
			askEvent:FireClient(player, id, nil)
		end
	end
end

function SideService.answer(player: Player, id: unknown, accept: unknown, alt: unknown): boolean
	local mine = waiting[player]
	local one = if mine and typeof(id) == "string" then mine[id] else nil
	if not one then
		return false
	end
	mine[id :: string] = nil
	if os.clock() > one.expires then
		return false
	end
	one.onAnswer(accept == true, alt == true)
	return true
end

-- Whether they're free for something new: on their feet or in a car, and not in the middle of anything
-- that keeps them somewhere.
function SideService.busy(player: Player): boolean
	for _, name in { "Jailed", "OnDuty", "Arena", "Heist", "Racing", "InHq" } do
		if player:GetAttribute(name) then
			return true
		end
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return not humanoid or humanoid.Health <= 0
end

function SideService.init()
	Remotes.func("SideAnswer").OnServerInvoke = SideService.answer
	Players.PlayerRemoving:Connect(function(player)
		shown[player] = nil
		waiting[player] = nil
	end)
end

return SideService
