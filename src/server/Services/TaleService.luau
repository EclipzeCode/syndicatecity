--!strict
-- The tales: the places they happen in, put up when the server starts, and the props and clothes their
-- scenes are played with, where clients can copy them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pieces = require(script.Parent.Parent.Tales.Pieces)
local TalePlaces = require(script.Parent.Parent.Tales.TalePlaces)
local TalesParts = require(script.Parent.Parent.Tales.TalesParts)
local CastParts = require(script.Parent.Parent.Tales.CastParts)

local TaleService = {}

local ready = false

function TaleService.ready(): boolean
	return ready
end

TaleService.spot = TalePlaces.spot
TaleService.piece = TalePlaces.piece

function TaleService.init()
	local props = Instance.new("Folder")
	props.Name = "TaleProps"
	for _, list in { TalesParts, CastParts } :: { any } do
		for name in list do
			Pieces.prop(name, props)
		end
	end
	props.Parent = ReplicatedStorage
	task.spawn(function()
		TalePlaces.build()
		ready = true
	end)
end

return TaleService
