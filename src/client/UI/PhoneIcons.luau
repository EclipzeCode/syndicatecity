--!strict
-- v0.6 the phone's app icons, drawn from plain shapes (no images, no emoji: the emoji looked
-- different on every device and some didn't draw at all). Each is drawn in white on its app's
-- tile, in a 28 x 28 box, with cut-outs in the tile's own color.

local Theme = require(script.Parent.Theme)

local PhoneIcons = {}

local SIZE = 28

type Draw = (holder: Frame, ink: Color3, hole: Color3) -> ()

local function shape(holder: Frame, color: Color3, x: number, y: number, w: number, h: number, radius: number?, rotation: number?): Frame
	return Theme.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2),
		Size = UDim2.fromOffset(w, h),
		Rotation = rotation or 0,
		ZIndex = holder.ZIndex,
		Parent = holder,
	}, if radius then { Theme.corner(radius) } else nil)
end

local function ring(holder: Frame, color: Color3, x: number, y: number, d: number, thickness: number): Frame
	local frame = Theme.new("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(d, d),
		ZIndex = holder.ZIndex,
		Parent = holder,
	}, { Theme.corner(math.ceil(d / 2)) })
	Theme.new("UIStroke", { Color = color, Thickness = thickness, Parent = frame })
	return frame
end

local DRAW: { [string]: Draw } = {
	-- a clipboard with three lines of text
	contracts = function(h, ink, hole)
		shape(h, ink, 5, 4, 18, 22, 4)
		shape(h, hole, 10, 2, 8, 5, 2)
		shape(h, ink, 11, 3, 6, 2.5, 1)
		for i = 0, 2 do
			shape(h, hole, 9, 11 + i * 4.5, if i == 2 then 6 else 10, 2, 1)
		end
	end,
	-- a location pin with a hole
	gps = function(h, ink, hole)
		shape(h, ink, 9, 13, 10, 10, 2, 45)
		shape(h, ink, 6, 2, 16, 16, 8)
		shape(h, hole, 11, 7, 6, 6, 3)
	end,
	-- a folded map in three panels with a route across it
	map = function(h, ink, hole)
		for i = 0, 2 do
			local frame = shape(h, ink, 3 + i * 7.5, if i == 1 then 6 else 4, 7, 18, 1)
			frame.BackgroundTransparency = if i == 1 then 0.25 else 0
		end
		shape(h, hole, 8, 12, 12, 2.5, 1, -25)
		shape(h, hole, 18, 8, 4, 4, 2)
	end,
	-- a shopping bag
	market = function(h, ink, _hole)
		ring(h, ink, 9, 3, 10, 2.5)
		shape(h, ink, 4, 9, 20, 16, 4)
	end,
	-- a bank: a stepped pediment over three columns on a base
	bank = function(h, ink, _hole)
		shape(h, ink, 9, 3, 10, 3, 1)
		shape(h, ink, 4, 6, 20, 3.5, 1)
		for i = 0, 2 do
			shape(h, ink, 6 + i * 6.5, 10.5, 3.5, 9, 1)
		end
		shape(h, ink, 3, 21, 22, 3.5, 1)
	end,
	-- two people, one behind the other
	crew = function(h, ink, _hole)
		local back = shape(h, ink, 15, 4, 8, 8, 4)
		back.BackgroundTransparency = 0.4
		local backBody = shape(h, ink, 13, 13, 12, 10, 5)
		backBody.BackgroundTransparency = 0.4
		shape(h, ink, 6, 6, 9, 9, 5)
		shape(h, ink, 3, 16, 15, 10, 6)
	end,
	-- three people who know each other: a boss over two others
	outfit = function(h, ink, _hole)
		shape(h, ink, 8, 11, 2.5, 9, 1, 35)
		shape(h, ink, 17.5, 11, 2.5, 9, 1, -35)
		shape(h, ink, 9.5, 3, 9, 9, 5)
		shape(h, ink, 3, 17, 8, 8, 4)
		shape(h, ink, 17, 17, 8, 8, 4)
	end,
	-- a cabin with its door
	hideouts = function(h, ink, hole)
		shape(h, ink, 6.5, 4.5, 15, 15, 2, 45)
		shape(h, ink, 5, 13, 18, 12, 1.5)
		shape(h, hole, 11.5, 17, 5, 8, 1)
	end,
	-- a police badge
	insider = function(h, ink, hole)
		shape(h, ink, 6, 4, 16, 13, 3)
		shape(h, ink, 8.5, 9, 11, 11, 2, 45)
		shape(h, hole, 11.5, 9, 5, 5, 3)
	end,
	-- a winners' podium with a ball over the middle step
	ranks = function(h, ink, _hole)
		shape(h, ink, 11, 2, 6, 6, 3)
		shape(h, ink, 10, 10, 8, 15, 1.5)
		shape(h, ink, 2, 15, 7, 10, 1.5)
		shape(h, ink, 19, 18, 7, 7, 1.5)
	end,
	-- crosshairs
	rivals = function(h, ink, hole)
		shape(h, ink, 4, 4, 20, 20, 10)
		shape(h, hole, 7, 7, 14, 14, 7)
		shape(h, ink, 12.5, 1, 3, 8, 1)
		shape(h, ink, 12.5, 19, 3, 8, 1)
		shape(h, ink, 1, 12.5, 8, 3, 1)
		shape(h, ink, 19, 12.5, 8, 3, 1)
		shape(h, ink, 12, 12, 4, 4, 2)
	end,
	-- a checkered flag
	street = function(h, ink, hole)
		shape(h, ink, 4, 3, 2.5, 23, 1)
		shape(h, ink, 7.5, 4, 17, 13, 1.5)
		for x = 0, 3 do
			for y = 0, 2 do
				if (x + y) % 2 == 1 then
					shape(h, hole, 8 + x * 4, 4.6 + y * 4, 4, 4, 0)
				end
			end
		end
	end,
	-- two notes on a beam
	hangout = function(h, ink)
		shape(h, ink, 9, 4, 14, 4, 1)
		shape(h, ink, 9, 5, 2.6, 16, 1)
		shape(h, ink, 20.4, 5, 2.6, 14, 1)
		shape(h, ink, 4.5, 18, 7, 5.5, 3)
		shape(h, ink, 16, 16, 7, 5.5, 3)
	end,
	-- an open book
	tales = function(h, ink, hole)
		shape(h, ink, 2.5, 6, 11, 16, 2)
		shape(h, ink, 14.5, 6, 11, 16, 2)
		for i = 0, 2 do
			shape(h, hole, 5, 9.5 + i * 3.6, 6, 1.6, 0.8)
			shape(h, hole, 17, 9.5 + i * 3.6, 6, 1.6, 0.8)
		end
	end,
	-- a trophy cup
	feats = function(h, ink, hole)
		shape(h, ink, 3, 5, 22, 9, 4)
		shape(h, hole, 5.5, 7.5, 17, 4, 2)
		shape(h, ink, 7, 3, 14, 13, 4)
		shape(h, ink, 12, 15, 4, 6, 1)
		shape(h, ink, 8, 21, 12, 4, 1.5)
	end,
	-- a crown
	admin = function(h, ink, hole)
		shape(h, ink, 4, 20, 20, 5, 1.5)
		shape(h, ink, 5, 13, 18, 8, 1)
		for i = 0, 2 do
			shape(h, ink, 4 + i * 7, if i == 1 then 6 else 9, 6, 6, 1, 45)
		end
		shape(h, hole, 12.5, 15, 3, 3, 1.5)
	end,
	-- a gear
	settings = function(h, ink, hole)
		for i = 0, 3 do
			shape(h, ink, 11.5, 2, 5, 24, 1.5, i * 45)
		end
		shape(h, ink, 5, 5, 18, 18, 9)
		shape(h, hole, 10, 10, 8, 8, 4)
	end,
}

-- Draws app `id`'s icon into `holder`, `pixels` across. `hole` is the tile's color, for the
-- cut-outs.
function PhoneIcons.draw(id: string, holder: GuiObject, ink: Color3, hole: Color3, pixels: number)
	local draw = DRAW[id]
	if not draw then
		return
	end
	local box = Theme.new("Frame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SIZE, SIZE),
		ZIndex = holder.ZIndex,
		Parent = holder,
	})
	Theme.new("UIScale", { Scale = pixels / SIZE, Parent = box })
	draw(box, ink, hole)
end

return PhoneIcons
