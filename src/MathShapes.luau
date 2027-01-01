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

local MathShapes = {}

local function corner(x: number, y: number): Point
	return { x = x, y = y, inX = 0, inY = 0, outX = 0, outY = 0 }
end

-- The sign without its bar. The hook at the left keeps its size however tall the root gets.
function MathShapes.root(em: number, height: number, thickness: number): { Point }
	local hook = math.min(height * 0.45, em * 0.55)
	return {
		corner(em * 0.03, height - hook + em * 0.07),
		corner(em * 0.14, height - hook),
		corner(em * 0.30, height - thickness),
		corner(em * 0.54, thickness / 2),
	}
end

return MathShapes
