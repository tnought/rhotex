--!strict
-- ReplicatedStorage/RhoTeX/MathLayout.luau
-- Layer 2: AST -> coordinate-space BoxTree (Text, Row, Frac, Script, Fallback rules).

local MathParser = require("./MathParser")

type AstNode = MathParser.AstNode
type GlyphStyle = MathParser.GlyphStyle

export type BoxKind = "Group" | "Text" | "Rule" | "SliceGlyph" | "Path" | "Fallback"

export type Box = {
	kind: BoxKind,
	x: number,
	y: number,
	width: number,
	ascent: number,
	descent: number,
	payload: { [string]: any },
	children: { Box }?,
}

export type TextMetrics = {
	width: number,
	height: number,
}

export type FontSpec = {
	family: string,
	weight: Enum.FontWeight?,
	style: Enum.FontStyle?,
	fontFace: Font?,
}

export type MeasureFn = (text: string, font: FontSpec, fontSize: number) -> TextMetrics

export type FallbackMetrics = {
	width: number,
	ascent: number,
	descent: number,
}

-- Gives the size of whatever a custom renderer draws for unsupported TeX. Return nil to keep the size of
-- the TeX source written out as text.
export type MeasureFallbackFn = (rawTex: string, fontSize: number) -> FallbackMetrics?

export type LayoutOptions = {
	fontSize: number?,
	minFontSize: number?,
	fracScale: number?,
	scriptScale: number?,
	ascentRatio: number?,
	mathAxisRatio: number?,
	fonts: {
		normal: FontSpec?,
		italic: FontSpec?,
		op: FontSpec?,
		mono: FontSpec?,
	}?,
	measureText: MeasureFn?,
	measureFallback: MeasureFallbackFn?,
}

type FontTable = {
	normal: FontSpec,
	italic: FontSpec,
	op: FontSpec,
	mono: FontSpec,
}

type ResolvedConfig = {
	fontSize: number,
	minFontSize: number,
	fracScale: number,
	scriptScale: number,
	ascentRatio: number,
	mathAxisRatio: number,
	fonts: FontTable,
	measureText: MeasureFn,
	measureFallback: MeasureFallbackFn?,
}

local DEFAULT_FONT_SIZE = 24
local DEFAULT_MIN_FONT_SIZE = 8
local DEFAULT_FRAC_SCALE = 0.85
local DEFAULT_SCRIPT_SCALE = 0.70
local DEFAULT_ASCENT_RATIO = 0.78
local DEFAULT_MATH_AXIS_RATIO = 0.25 -- the middle of + and = in the default font

local BINARY_RELATIONS: { [string]: boolean } = {
	["+"] = true,
	["−"] = true,
	["="] = true,
	["±"] = true,
	["∓"] = true,
	["×"] = true,
	["÷"] = true,
	["·"] = true,
	["<"] = true,
	[">"] = true,
	["≤"] = true,
	["≥"] = true,
	["≠"] = true,
	["≈"] = true,
	["≡"] = true,
	["~"] = true,
	["→"] = true,
	["←"] = true,
	["⇒"] = true,
	["⇐"] = true,
	["⇔"] = true,
	["∈"] = true,
	["∉"] = true,
	["⊂"] = true,
	["⊆"] = true,
	["∪"] = true,
	["∩"] = true,
}

local boundsCache: { [string]: TextMetrics } = {}
local sharedTextService: TextService? = nil
local sharedBoundsParams: GetTextBoundsParams? = nil

local function resolveFontFace(spec: FontSpec): Font
	if spec.fontFace ~= nil then
		return spec.fontFace
	end
	return Font.new(spec.family, spec.weight or Enum.FontWeight.Regular, spec.style or Enum.FontStyle.Normal)
end

local function makeCacheKey(text: string, spec: FontSpec, fontSize: number): string
	local weightName = if spec.weight then spec.weight.Name else "Regular"
	local styleName = if spec.style then spec.style.Name else "Normal"
	return string.format("%s|%s|%s|%d|%s", spec.family, weightName, styleName, fontSize, text)
end

local function defaultRobloxMeasure(text: string, spec: FontSpec, fontSize: number): TextMetrics
	if text == "" then
		return { width = 0, height = fontSize }
	end

	local key = makeCacheKey(text, spec, fontSize)
	local cached = boundsCache[key]
	if cached ~= nil then
		return cached
	end

	if sharedTextService == nil then
		sharedTextService = game:GetService("TextService")
	end
	if sharedBoundsParams == nil then
		local p = Instance.new("GetTextBoundsParams")
		p.Width = 0
		p.RichText = false
		sharedBoundsParams = p
	end

	local params = sharedBoundsParams :: GetTextBoundsParams
	params.Text = text
	params.Font = resolveFontFace(spec)
	params.Size = fontSize

	local ok, bounds = pcall(function()
		return (sharedTextService :: TextService):GetTextBoundsAsync(params)
	end)

	local metrics: TextMetrics
	if ok then
		metrics = {
			width = math.ceil(bounds.X),
			height = math.ceil(bounds.Y),
		}
	else
		metrics = {
			width = math.ceil(#text * fontSize * 0.55),
			height = fontSize,
		}
	end

	boundsCache[key] = metrics
	return metrics
end

local function makeDefaultFonts(): FontTable
	local serifFamily = "rbxasset://fonts/families/Merriweather.json"
	local monoFamily = "rbxasset://fonts/families/RobotoMono.json"
	return {
		normal = { family = serifFamily, weight = Enum.FontWeight.Regular, style = Enum.FontStyle.Normal },
		italic = { family = serifFamily, weight = Enum.FontWeight.Regular, style = Enum.FontStyle.Italic },
		op = { family = serifFamily, weight = Enum.FontWeight.Regular, style = Enum.FontStyle.Normal },
		mono = { family = monoFamily, weight = Enum.FontWeight.Regular, style = Enum.FontStyle.Normal },
	}
end

local function resolveConfig(options: LayoutOptions?): ResolvedConfig
	local userFonts = if options then options.fonts else nil
	local defaults: FontTable? = nil
	local function getDefaults(): FontTable
		if defaults == nil then
			defaults = makeDefaultFonts()
		end
		return defaults :: FontTable
	end

	return {
		fontSize = if options and options.fontSize then options.fontSize else DEFAULT_FONT_SIZE,
		minFontSize = if options and options.minFontSize then options.minFontSize else DEFAULT_MIN_FONT_SIZE,
		fracScale = if options and options.fracScale then options.fracScale else DEFAULT_FRAC_SCALE,
		scriptScale = if options and options.scriptScale then options.scriptScale else DEFAULT_SCRIPT_SCALE,
		ascentRatio = if options and options.ascentRatio then options.ascentRatio else DEFAULT_ASCENT_RATIO,
		mathAxisRatio = if options and options.mathAxisRatio
			then options.mathAxisRatio
			else DEFAULT_MATH_AXIS_RATIO,
		fonts = {
			normal = if userFonts and userFonts.normal then userFonts.normal else getDefaults().normal,
			italic = if userFonts and userFonts.italic then userFonts.italic else getDefaults().italic,
			op = if userFonts and userFonts.op then userFonts.op else getDefaults().op,
			mono = if userFonts and userFonts.mono then userFonts.mono else getDefaults().mono,
		},
		measureText = if options and options.measureText then options.measureText else defaultRobloxMeasure,
		measureFallback = if options then options.measureFallback else nil,
	}
end

local function pickFont(config: ResolvedConfig, style: GlyphStyle): FontSpec
	if style == "italic" then
		return config.fonts.italic
	elseif style == "op" then
		return config.fonts.op
	end
	return config.fonts.normal
end

local function clampFontSize(size: number, minSize: number): number
	return math.max(minSize, math.round(size))
end

local layoutNode: (node: AstNode, fontSize: number, config: ResolvedConfig) -> Box

local function layoutGlyph(node: MathParser.GlyphNode, fontSize: number, config: ResolvedConfig): Box
	local fontSpec = pickFont(config, node.style)
	local metrics = config.measureText(node.text, fontSpec, fontSize)
	local ascent = math.round(metrics.height * config.ascentRatio)
	local descent = math.max(0, metrics.height - ascent)

	return {
		kind = "Text",
		x = 0,
		y = 0,
		width = metrics.width,
		ascent = ascent,
		descent = descent,
		payload = {
			text = node.text,
			style = node.style,
			font = fontSpec,
			fontSize = fontSize,
		},
		children = nil,
	}
end

local function layoutFallback(rawTex: string, reason: string, fontSize: number, config: ResolvedConfig): Box
	local fontSpec = config.fonts.mono
	-- One line, whatever the source looks like: a line break would make the label two lines tall.
	local displayText = if rawTex ~= "" then (string.gsub(rawTex, "%s+", " ")) else "?"

	local size: FallbackMetrics? = if config.measureFallback ~= nil
		then config.measureFallback(rawTex, fontSize)
		else nil
	if size == nil then
		local metrics = config.measureText(displayText, fontSpec, fontSize)
		local ascent = math.round(metrics.height * config.ascentRatio)
		size = { width = metrics.width, ascent = ascent, descent = math.max(0, metrics.height - ascent) }
	end
	local resolved = size :: FallbackMetrics

	return {
		kind = "Fallback",
		x = 0,
		y = 0,
		width = resolved.width,
		ascent = resolved.ascent,
		descent = resolved.descent,
		payload = {
			text = displayText,
			rawTex = rawTex,
			reason = reason,
			font = fontSpec,
			fontSize = fontSize,
		},
		children = nil,
	}
end

local function getHorizontalGap(prevNode: AstNode?, nextNode: AstNode, fontSize: number): number
	if prevNode == nil then
		return 0
	end

	local prevIsRel = prevNode.kind == "Glyph" and BINARY_RELATIONS[prevNode.text] == true
	local nextIsRel = nextNode.kind == "Glyph" and BINARY_RELATIONS[nextNode.text] == true
	if prevIsRel or nextIsRel then
		return math.max(2, math.round(fontSize * 0.2))
	end

	if prevNode.kind == "Glyph" and prevNode.style == "op" then
		return math.max(2, math.round(fontSize * 0.14))
	end

	return 0
end

local function layoutRow(node: MathParser.RowNode, fontSize: number, config: ResolvedConfig): Box
	local children = node.children
	if #children == 0 then
		local ascent = math.round(fontSize * config.ascentRatio)
		return {
			kind = "Group",
			x = 0,
			y = 0,
			width = 0,
			ascent = ascent,
			descent = fontSize - ascent,
			payload = {},
			children = {},
		}
	end

	local childBoxes: { Box } = {}
	local maxAscent = 0
	local maxDescent = 0
	local cursorX = 0
	local prevAst: AstNode? = nil

	for _, childAst in ipairs(children) do
		cursorX += getHorizontalGap(prevAst, childAst, fontSize)
		local box = layoutNode(childAst, fontSize, config)
		box.x = cursorX
		cursorX += box.width
		if box.ascent > maxAscent then
			maxAscent = box.ascent
		end
		if box.descent > maxDescent then
			maxDescent = box.descent
		end
		table.insert(childBoxes, box)
		prevAst = childAst
	end

	for _, box in ipairs(childBoxes) do
		box.y = maxAscent - box.ascent
	end

	return {
		kind = "Group",
		x = 0,
		y = 0,
		width = cursorX,
		ascent = maxAscent,
		descent = maxDescent,
		payload = {},
		children = childBoxes,
	}
end

local function layoutFrac(node: MathParser.FracNode, fontSize: number, config: ResolvedConfig): Box
	local childSize = clampFontSize(fontSize * config.fracScale, config.minFontSize)
	local numBox = layoutNode(node.num, childSize, config)
	local denBox = layoutNode(node.den, childSize, config)

	local numHeight = numBox.ascent + numBox.descent
	local denHeight = denBox.ascent + denBox.descent

	local ruleThickness = math.max(1, math.round(fontSize * 0.06))
	local ruleGap = math.max(2, math.round(fontSize * 0.14))
	local horizPad = math.max(2, math.round(fontSize * 0.12))
	local axisHeight = math.round(fontSize * config.mathAxisRatio)

	local innerWidth = math.max(numBox.width, denBox.width)
	local totalWidth = innerWidth + horizPad * 2

	numBox.x = math.round((totalWidth - numBox.width) * 0.5)
	numBox.y = 0

	local ruleY = numHeight + ruleGap
	local ruleBox: Box = {
		kind = "Rule",
		x = 0,
		y = ruleY,
		width = totalWidth,
		ascent = ruleThickness,
		descent = 0,
		payload = { thickness = ruleThickness },
		children = nil,
	}

	local denY = ruleY + ruleThickness + ruleGap
	denBox.x = math.round((totalWidth - denBox.width) * 0.5)
	denBox.y = denY

	local totalHeight = denY + denHeight
	local ruleCenterY = ruleY + ruleThickness * 0.5

	local ascent = math.round(ruleCenterY + axisHeight)
	local descent = math.max(0, totalHeight - ascent)

	return {
		kind = "Group",
		x = 0,
		y = 0,
		width = totalWidth,
		ascent = ascent,
		descent = descent,
		payload = { ruleY = ruleY },
		children = { numBox, ruleBox, denBox },
	}
end

local function layoutScript(node: MathParser.ScriptNode, fontSize: number, config: ResolvedConfig): Box
	local baseBox = layoutNode(node.base, fontSize, config)
	local scriptSize = clampFontSize(fontSize * config.scriptScale, config.minFontSize)

	local supBox: Box? = if node.sup ~= nil then layoutNode(node.sup, scriptSize, config) else nil
	local subBox: Box? = if node.sub ~= nil then layoutNode(node.sub, scriptSize, config) else nil

	local scriptGap = math.max(1, math.round(fontSize * 0.04))
	local italicCorrection = if node.base.kind == "Glyph" and node.base.style == "italic"
		then math.max(1, math.round(fontSize * 0.06))
		else 0

	local supTopRel: number? = nil
	local supBottomRel: number? = nil
	if supBox ~= nil then
		local supShift = math.max(math.round(fontSize * 0.42), baseBox.ascent - math.round(scriptSize * 0.55))
		local supBaselineRel = -supShift
		supTopRel = supBaselineRel - supBox.ascent
		supBottomRel = supBaselineRel + supBox.descent
	end

	local subTopRel: number? = nil
	local subBottomRel: number? = nil
	if subBox ~= nil then
		local subShift =
			math.max(math.round(fontSize * 0.24), baseBox.descent - math.round(scriptSize * 0.15))
		local subBaselineRel = subShift
		subTopRel = subBaselineRel - subBox.ascent
		subBottomRel = subBaselineRel + subBox.descent
	end

	if supTopRel ~= nil and supBottomRel ~= nil and subTopRel ~= nil and subBottomRel ~= nil then
		local minGap = math.max(2, math.round(fontSize * 0.1))
		local overlap = (supBottomRel + minGap) - subTopRel
		if overlap > 0 then
			local pushUp = math.ceil(overlap * 0.5)
			local pushDown = overlap - pushUp
			supTopRel -= pushUp
			supBottomRel -= pushUp
			subTopRel += pushDown
			subBottomRel += pushDown
		end
	end

	local groupAscent = baseBox.ascent
	local groupDescent = baseBox.descent

	if supTopRel ~= nil and supBottomRel ~= nil then
		groupAscent = math.max(groupAscent, -supTopRel)
		groupDescent = math.max(groupDescent, supBottomRel)
	end
	if subTopRel ~= nil and subBottomRel ~= nil then
		groupAscent = math.max(groupAscent, -subTopRel)
		groupDescent = math.max(groupDescent, subBottomRel)
	end

	baseBox.x = 0
	baseBox.y = groupAscent - baseBox.ascent

	local children: { Box } = { baseBox }
	local totalWidth = baseBox.width

	if supBox ~= nil and supTopRel ~= nil then
		supBox.x = baseBox.width + scriptGap + italicCorrection
		supBox.y = groupAscent + supTopRel
		totalWidth = math.max(totalWidth, supBox.x + supBox.width)
		table.insert(children, supBox)
	end

	if subBox ~= nil and subTopRel ~= nil then
		subBox.x = baseBox.width + scriptGap
		subBox.y = groupAscent + subTopRel
		totalWidth = math.max(totalWidth, subBox.x + subBox.width)
		table.insert(children, subBox)
	end

	return {
		kind = "Group",
		x = 0,
		y = 0,
		width = totalWidth,
		ascent = groupAscent,
		descent = groupDescent,
		payload = {},
		children = children,
	}
end

layoutNode = function(node: AstNode, fontSize: number, config: ResolvedConfig): Box
	if node.kind == "Glyph" then
		return layoutGlyph(node, fontSize, config)
	elseif node.kind == "Row" then
		return layoutRow(node, fontSize, config)
	elseif node.kind == "Frac" then
		return layoutFrac(node, fontSize, config)
	elseif node.kind == "Script" then
		return layoutScript(node, fontSize, config)
	elseif node.kind == "Fallback" then
		return layoutFallback(node.rawTex, node.reason, fontSize, config)
	end

	return layoutFallback(
		"[" .. node.kind .. "]",
		"Layout not yet implemented: " .. node.kind,
		fontSize,
		config
	)
end

local MathLayout = {}

function MathLayout.layout(ast: AstNode, options: LayoutOptions?): Box
	local config = resolveConfig(options)
	return layoutNode(ast, config.fontSize, config)
end

-- The Font a FontSpec stands for. Renderers use it so they draw with the font that was measured.
MathLayout.resolveFontFace = resolveFontFace

function MathLayout.clearCache()
	table.clear(boundsCache)
end

return MathLayout
