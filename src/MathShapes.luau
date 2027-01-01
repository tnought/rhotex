--!strict
-- ReplicatedStorage/RhoTeX/MathShapes.luau
-- Outlines of what no font draws at every size: root signs and tall brackets. Positions are pixels inside a box of
-- the given width and height, and the middle of the stroke runs through them.

export type Point = {
	x: number,
	y: number,
	-- The handles that bend the line before and after the point, seen from the point.
	inX: number,
	inY: number,
	outX: number,
	outY: number,
}

export type Line = { points: { Point }, thickness: number }

-- `t` is the thickness of the line.
type Outline = (width: number, height: number, t: number, em: number) -> { Point }

local MathShapes = {}

local function at(x: number, y: number, inX: number?, inY: number?, outX: number?, outY: number?): Point
	return { x = x, y = y, inX = inX or 0, inY = inY or 0, outX = outX or 0, outY = outY or 0 }
end

-- The sign without its bar, and the width it takes up: a line from the hook at the left over the foot to the bar, and a
-- heavier one where it goes down. The proportions are LaTeX's. The hook keeps its size however tall the root gets.
function MathShapes.root(em: number, height: number, thickness: number): ({ Line }, number)
	local width = math.round(em * 0.72)
	local hook, foot = height - math.min(height * 0.5, em * 0.415), height - thickness
	return {
		{
			points = {
				at(em * 0.073, hook + em * 0.078),
				at(em * 0.175, hook),
				at(em * 0.325, foot),
				at(width, thickness / 2),
			},
			thickness = thickness,
		},
		{
			points = { at(em * 0.19, hook + em * 0.02), at(em * 0.318, foot - em * 0.02) },
			thickness = math.max(thickness, em * 0.078),
		},
	},
		width
end

-- Brackets that open to the right. The width is a share of the text size plus a share of the height.
local BRACKETS: { [string]: { em: number, height: number, outline: Outline } } = {
	["("] = {
		em = 0.10,
		height = 0.12,
		outline = function(width, height, t)
			-- One bend. Its middle gets three quarters of the way to the handles, which puts it at the left edge.
			local right, pull = width - t / 2, (width - t) * 4 / 3
			return {
				at(right, t / 2, 0, 0, -pull, height * 0.2),
				at(right, height - t / 2, -pull, -height * 0.2),
			}
		end,
	},
	["{"] = {
		em = 0.28,
		height = 0.06,
		outline = function(width, height, t, em)
			local middle, half = width / 2, height / 2
			local bend = math.min(height / 4, em * 0.32)
			local reach, pull = (middle - t / 2) * 0.6, bend * 0.6
			return {
				at(width - t / 2, t / 2, 0, 0, -reach, 0),
				at(middle, bend, 0, -pull, 0, 0),
				at(middle, half - bend, 0, 0, 0, pull),
				at(t / 2, half, reach, 0, reach, 0),
				at(middle, half + bend, 0, -pull, 0, 0),
				at(middle, height - bend, 0, 0, 0, pull),
				at(width - t / 2, height - t / 2, -reach, 0),
			}
		end,
	},
	["⟨"] = {
		em = 0.18,
		height = 0.08,
		outline = function(width, height, t)
			return { at(width - t / 2, t / 2), at(t / 2, height / 2), at(width - t / 2, height - t / 2) }
		end,
	},
	["/"] = {
		em = 0.10,
		height = 0.35,
		outline = function(width, height, t)
			return { at(width - t / 2, t / 2), at(t / 2, height - t / 2) }
		end,
	},
}
local MIRRORED: { [string]: string } = { [")"] = "(", ["}"] = "{", ["⟩"] = "⟨" }

-- The line of a bracket of any height, and the width it takes up. nil for a character that has no outline here.
function MathShapes.bracket(
	symbol: string,
	em: number,
	height: number,
	thickness: number
): ({ Point }?, number)
	local bracket = BRACKETS[MIRRORED[symbol] or symbol]
	if bracket == nil then
		return nil, 0
	end
	local width = math.max(2, math.round(em * bracket.em + height * bracket.height))
	local points = bracket.outline(width, height, thickness, em)
	if MIRRORED[symbol] == nil then
		return points, width
	end
	local mirrored: { Point } = {}
	for i = #points, 1, -1 do
		local p = points[i]
		table.insert(mirrored, at(width - p.x, p.y, -p.outX, p.outY, -p.inX, p.inY))
	end
	return mirrored, width
end

return MathShapes
