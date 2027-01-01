--!strict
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

-- What `layout` gives: a formula's boxes and errors, with nothing drawn.
export type Layout = {
	box: Box, -- the box that render would draw, with its width, ascent and descent
	-- What the parser couldn't read, and where a formula went over a limit. A command that RhoTeX doesn't support
	-- isn't listed: it is a Fallback box, drawn as its source. A few things are listed all the same, because no box
	-- stands in for them: such a command or a $ inside \text or \operatorname, an unknown bracket after \left, \middle,
	-- \right or \big, and \limits or \nolimits after an operator that isn't supported.
	errors: { string },
}

export type View = {
	root: GuiObject, -- the formula, to move or anchor as you like
	box: Box, -- its layout: width, ascent and descent help to line it up with other text
	errors: { string }, -- the list that Layout describes
	unmount: (self: View) -> (),
}

-- Roblox smooths no lines in a SurfaceGui. As thin as on a screen, they would drop out a few steps away from it.
local BOARD_LINE_THICKNESS = 0.06

local RhoTeX = {}
local fallbackMeasure: MeasureFallbackFn? = nil

local KINDS: { [string]: boolean } = { Text = true, Rule = true, Path = true, Group = true, Fallback = true }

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

-- Reads and measures `tex` without drawing it: to check a formula, to learn its size, or to read the text in it.
-- With the same options, the box is the one render draws on a screen. On a SurfaceGui, render makes lines thicker
-- unless `lineThickness` is given. It may yield like render, unless `measureText` is given.
function RhoTeX.layout(tex: string, options: RenderOptions?): Layout
	local result = MathParser.parse(tex, options)
	local layoutOptions: MathLayout.LayoutOptions = options or {}
	local own = if options then options.renderers else nil
	-- A registered measure function belongs to the registered handler.
	if fallbackMeasure and not layoutOptions.measureFallback and not (own and own.Fallback) then
		layoutOptions = table.clone(layoutOptions)
		layoutOptions.measureFallback = fallbackMeasure
	end
	return { box = MathLayout.layout(result.ast, layoutOptions), errors = result.errors }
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
	local layoutOptions = options
	local thickness = if options then options.lineThickness else nil
	-- NaN and infinite count as left out, as they do in MathLayout.
	if isOnBoard(container) and not (thickness and math.abs(thickness) < math.huge) then
		local onBoard: RenderOptions = if options then table.clone(options) else {}
		onBoard.lineThickness = BOARD_LINE_THICKNESS
		layoutOptions = onBoard
	end
	local result = RhoTeX.layout(tex, layoutOptions)
	local root = MathRenderer.render(result.box, color, handlers)
	root.Parent = container
	return { root = root, box = result.box, errors = result.errors, unmount = unmount }
end

-- The Font that a box's `payload.font` stands for. A Text or Fallback handler of your own draws with it, so that
-- the text is as wide as it was measured.
RhoTeX.resolveFontFace = MathLayout.resolveFontFace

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
