--!strict
-- What the jobs on the side want now (server: SideService): the train, the casino and whoever's at the
-- roadside. A line at the top, a place on the GPS and a yes-or-no card. Also the ride through a smuggling
-- route (RouteService): the screen goes dark, somebody says something, and you're out the other end.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AskCard = require(script.Parent.Parent.UI.AskCard)
local GpsApp = require(script.Parent.Parent.UI.GpsApp)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)

local FADE = 0.6

type View = { line: string, target: Vector3?, name: string?, color: Color3, endsAt: number? }

local SideController = {}

local views: { [string]: View } = {}

local function paint(group: string)
	local view = views[group]
	if not view then
		HudController.setEventLine(nil, group)
		return
	end
	local line = view.line
	if view.endsAt then
		local left = math.max(0, math.ceil(view.endsAt - workspace:GetServerTimeNow()))
		line ..= string.format(" · %d:%02d", left // 60, left % 60)
	end
	HudController.setEventLine(line, group)
end

local function show(group: string, view: View?)
	views[group] = view :: any
	paint(group)
	if view and view.target then
		GpsApp.setMarks({ { position = view.target, color = view.color, size = 16 } } :: any, group)
		GpsApp.setEventTarget(view.target, view.name or "", view.color, group)
	else
		GpsApp.setMarks({}, group)
		GpsApp.setEventTarget(nil, nil, nil, group)
	end
end

local function ask(id: string, info: any?)
	if not info then
		AskCard.hide(id)
		return
	end
	info.onAnswer = function(accept: boolean, alt: boolean?)
		AskCard.hide(id)
		pcall(function()
			Remotes.func("SideAnswer"):InvokeServer(id, accept, alt)
		end)
	end
	AskCard.show(id, info)
end

---------------------------------------------------------------------------------------------------
-- Through a smuggling route
---------------------------------------------------------------------------------------------------

local function ride(info: { name: string, line: string, color: Color3, seconds: number })
	local gui = Theme.new("ScreenGui", {
		Name = "RouteRide",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 60,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local dark = Theme.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(12, 11, 16),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
		Parent = gui,
	})
	local function words(text: string, y: number, size: number, color: Color3, font: Enum.Font): TextLabel
		return Theme.new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, y),
			Size = UDim2.new(0.8, 0, 0, size * 2),
			BackgroundTransparency = 1,
			Text = text,
			TextSize = size,
			TextColor3 = color,
			TextTransparency = 1,
			TextWrapped = true,
			Font = font,
			Parent = dark,
		}) :: any
	end
	local title = words(info.name, -22, 34, info.color, Theme.Fonts.Bold)
	local line = words(`"{info.line}"`, 24, 18, Theme.Colors.Text, Theme.Fonts.Body)
	local track = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 66),
		Size = UDim2.fromOffset(220, 4),
		BackgroundColor3 = Color3.fromRGB(56, 54, 66),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = dark,
	})
	local bar = Theme.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = info.color,
		BorderSizePixel = 0,
		Parent = track,
	})
	local function fade(to: number)
		local how = TweenInfo.new(FADE, Enum.EasingStyle.Sine)
		TweenService:Create(dark, how, { BackgroundTransparency = to }):Play()
		TweenService:Create(track, how, { BackgroundTransparency = to }):Play()
		for _, label in { title, line } do
			TweenService:Create(label, how, { TextTransparency = to }):Play()
		end
	end
	fade(0)
	TweenService:Create(bar, TweenInfo.new(info.seconds, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) }):Play()
	task.wait(info.seconds)
	bar.Visible = false
	fade(1)
	task.wait(FADE + 0.1)
	gui:Destroy()
end

function SideController.init()
	Remotes.event("SideUpdate").OnClientEvent:Connect(show)
	Remotes.event("SideAsk").OnClientEvent:Connect(ask)
	Remotes.event("RouteRide").OnClientEvent:Connect(ride)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for group, view in views do
				if view.endsAt then
					paint(group)
				end
			end
		end
	end)
end

return SideController
