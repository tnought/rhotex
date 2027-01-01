--!strict
-- A place for one formula that changes, such as the question of a quiz or a preview.
-- Drawing a formula can wait for a font. Two changes right after each other can therefore finish in any order, and
-- without the counter here, both formulas could stay on screen.

local RhoTeX = require("../src")
local fitFormula = require("./FitFormula")

export type FormulaSlot = {
	show: (tex: string) -> RhoTeX.View?, -- nil if it was replaced or cleared before it was drawn
	clear: () -> (),
}

local function formulaSlot(stage: GuiObject, options: RhoTeX.RenderOptions): FormulaSlot
	local current: RhoTeX.View? = nil
	local newest = 0

	local function clear()
		newest += 1
		if current then
			current:unmount()
			current = nil
		end
	end

	-- The formula before it stays until this one is ready.
	local function show(tex: string): RhoTeX.View?
		newest += 1
		local call = newest
		local view = RhoTeX.render(stage, tex, options)
		if call ~= newest then
			view:unmount()
			return nil
		end

		if current then
			current:unmount()
		end
		current = view
		fitFormula(view)
		return view
	end

	return { show = show, clear = clear }
end

return formulaSlot
