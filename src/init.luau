--!strict
-- ReplicatedStorage/RhoTeX/init.luau
-- Public API: draws a subset of LaTeX math with ordinary Roblox UI objects.

local MathParser = require("@self/MathParser")
local MathLayout = require("@self/MathLayout")
local MathRenderer = require("@self/MathRenderer")

export type Box = MathLayout.Box
export type Fonts = MathLayout.Fonts
export type FontSpec = MathLayout.FontSpec
export type MeasureFn = MathLayout.MeasureFn
export type MeasureFallbackFn = MathLayout.MeasureFallbackFn
export type FallbackMetrics = MathLayout.FallbackMetrics
export type RenderContext = MathRenderer.RenderContext
export type RenderHandler = MathRenderer.RenderHandler

-- Handlers by the kind of box they draw.
export type Renderers = {
	Text: RenderHandler?,
	Rule: RenderHandler?,
	Path: RenderHandler?,
	Group: RenderHandler?,
	Fallback: RenderHandler?,
}

export type RenderOptions = MathLayout.LayoutOptions & MathParser.ParseOptions & {
	color: Color3?, -- black if left out
	renderers: Renderers?, -- for this formula only, instead of the registered ones
}

export type View = {
	root: GuiObject, -- the formula, to move or anchor as you like
	box: Box, -- its layout: width, ascent and descent help to line it up with other text
	errors: { string }, -- what the parser couldn't read, empty when all is well
	unmount: (self: View) -> (),
}

-- Roblox smooths no lines in a SurfaceGui. As thin as on a screen, they would drop out a few steps away from it.
local BOARD_LINE_THICKNESS = 0.06

local RhoTeX = {}
local fallbackMeasure: MeasureFallbackFn? = nil

-- SliceGlyph is reserved: layout makes no such boxes yet.
local KINDS: { [string]: boolean } =
	{ Text = true, Rule = true, Path = true, Group = true, Fallback = true, SliceGlyph = true }

-- A misspelled kind would be a handler that never runs.
local function unknownKind(kind: string): string
	return `Unknown box kind "{kind}": use Text, Rule, Path, Group or Fallback`
end

local function isOnBoard(container: Instance): boolean
	return container:IsA("SurfaceGuiBase") or container:FindFirstAncestorWhichIsA("SurfaceGuiBase") ~= nil
end

local function unmount(self: View)
	self.root:Destroy()
end

-- Draws `tex` in `container`. Broken TeX isn't an error: what could be read is drawn, and the rest is listed in
-- the view's `errors`. The first call may yield for a moment while a font loads.
function RhoTeX.render(container: Instance, tex: string, options: RenderOptions?): View
	-- Read before measuring, which can yield: a change made meanwhile is for later formulas.
	local color = if options and options.color then options.color else Color3.new(0, 0, 0)
	local handlers = MathRenderer.getHandlers()
	local own = if options then options.renderers else nil
	if own then
		handlers = table.clone(handlers)
		for kind, handler in pairs(own :: { [string]: RenderHandler }) do
			if not KINDS[kind] then
				error(unknownKind(kind), 2)
			end
			handlers[kind] = handler
		end
	end
	local result = MathParser.parse(tex, options)
	local layoutOptions: MathLayout.LayoutOptions = if options then table.clone(options) else {}
	-- A registered measure function belongs to the registered handler.
	if fallbackMeasure and not layoutOptions.measureFallback and not (own and own.Fallback) then
		layoutOptions.measureFallback = fallbackMeasure
	end
	if layoutOptions.lineThickness == nil and isOnBoard(container) then
		layoutOptions.lineThickness = BOARD_LINE_THICKNESS
	end
	local box = MathLayout.layout(result.ast, layoutOptions)
	local root = MathRenderer.render(box, color, handlers)
	root.Parent = container
	return { root = root, box = box, errors = result.errors, unmount = unmount }
end

-- Changes how later calls to render draw one kind of box, in the whole game. A nil handler puts the built-in
-- one back. `measure` goes with a Fallback handler and gives the size of its drawing for a TeX string. Both can
-- return nil for a formula they don't know, and it's then drawn as if they weren't there.
function RhoTeX.registerRenderer(kind: string, handler: RenderHandler?, measure: MeasureFallbackFn?)
	if not KINDS[kind] then
		error(unknownKind(kind), 2)
	elseif kind == "Fallback" then
		fallbackMeasure = if handler then measure else nil
	elseif measure then
		error("Only Fallback accepts a measure function", 2)
	end
	MathRenderer.register(kind, handler)
end

return RhoTeX
