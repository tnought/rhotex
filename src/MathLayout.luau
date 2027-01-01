--!strict
-- ReplicatedStorage/RhoTeX/MathLayout.luau
-- Layer 2: AST -> coordinate-space BoxTree with one rule for each kind of node.

local MathParser = require("./MathParser")
local MathShapes = require("./MathShapes")
local MathSigns = require("./MathSigns")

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

-- Returns nil when the text couldn't be measured.
export type RawMeasureFn = (text: string, font: Font, fontSize: number) -> TextMetrics?

export type FallbackMetrics = {
	width: number,
	ascent: number,
	descent: number,
}

-- Gives the size of whatever a custom renderer draws for unsupported TeX. Return nil to keep the size of
-- the TeX source written out as text.
export type MeasureFallbackFn = (rawTex: string, fontSize: number) -> FallbackMetrics?

export type Fonts = {
	normal: FontSpec?,
	italic: FontSpec?,
	op: FontSpec?,
	mono: FontSpec?,
	digit: FontSpec?, -- numbers, in the normal font if only that one is given
	symbol: FontSpec?, -- Greek letters and the signs most text fonts lack
}

export type LayoutOptions = {
	fontSize: number?,
	minFontSize: number?,
	fracScale: number?,
	scriptScale: number?,
	ascentRatio: number?,
	mathAxisRatio: number?,
	lineThickness: number?,
	fonts: Fonts?,
	measureText: MeasureFn?,
	measureFallback: MeasureFallbackFn?,
}

type FontTable = {
	normal: FontSpec,
	italic: FontSpec,
	op: FontSpec,
	mono: FontSpec,
	digit: FontSpec,
	symbol: FontSpec,
}

type ResolvedConfig = {
	fontSize: number,
	minFontSize: number,
	fracScale: number,
	scriptScale: number,
	ascentRatio: number,
	mathAxisRatio: number,
	lineThickness: number,
	fonts: FontTable,
	greek: FontSpec,
	ownNormal: boolean, -- whether the caller gave these fonts
	ownSymbol: boolean,
	measureText: MeasureFn,
	measureFallback: MeasureFallbackFn?,
}

local DEFAULT_FONT_SIZE = 24
local DEFAULT_MIN_FONT_SIZE = 8
local DEFAULT_FRAC_SCALE = 0.85
local DEFAULT_SCRIPT_SCALE = 0.70
local DEFAULT_ASCENT_RATIO = 0.78
local DEFAULT_MATH_AXIS_RATIO = 0.25 -- the middle of + and = in the default font
local DEFAULT_LINE_THICKNESS = 0.0346 -- the same as in LaTeX, and close to the strokes of the signs

type AtomClass = "ord" | "op" | "bin" | "rel" | "open" | "close" | "punct" | "inner"

local GLYPH_CLASSES: { [string]: AtomClass } = {
	["+"] = "bin",
	["−"] = "bin",
	["±"] = "bin",
	["∓"] = "bin",
	["×"] = "bin",
	["÷"] = "bin",
	["·"] = "bin",
	["*"] = "bin",
	["∪"] = "bin",
	["∩"] = "bin",
	["∘"] = "bin",
	["∧"] = "bin",
	["∨"] = "bin",
	["∖"] = "bin",
	["∗"] = "bin",
	["•"] = "bin",
	["="] = "rel",
	["<"] = "rel",
	[">"] = "rel",
	["≤"] = "rel",
	["≥"] = "rel",
	["≠"] = "rel",
	["≈"] = "rel",
	["≡"] = "rel",
	["∼"] = "rel",
	["≃"] = "rel",
	["≅"] = "rel",
	["∝"] = "rel",
	["≪"] = "rel",
	["≫"] = "rel",
	["∣"] = "rel",
	["∥"] = "rel",
	["⊥"] = "rel",
	["∴"] = "rel",
	["∵"] = "rel",
	["→"] = "rel",
	["←"] = "rel",
	["↔"] = "rel",
	["↑"] = "rel",
	["↓"] = "rel",
	["⇒"] = "rel",
	["⇐"] = "rel",
	["⇔"] = "rel",
	["∈"] = "rel",
	["∉"] = "rel",
	["∋"] = "rel",
	["⊂"] = "rel",
	["⊆"] = "rel",
	["⊃"] = "rel",
	["⊇"] = "rel",
	[":"] = "rel",
	["("] = "open",
	["["] = "open",
	["{"] = "open",
	[")"] = "close",
	["]"] = "close",
	["}"] = "close",
	["!"] = "close",
	["?"] = "close",
	[","] = "punct",
	[";"] = "punct",
	["…"] = "inner", -- TeX's class for dots
	["⋯"] = "inner",
	["⋱"] = "inner",
}

-- TeX's table of gaps between two neighbours, first by the left one and then by the right one. In scripts only
-- the "always" gaps stay, which are thin ones.
local GAPS: { [string]: { [string]: "thin" | "wide" | "always" } } = {
	ord = { op = "always", bin = "wide", rel = "wide", inner = "thin" },
	op = { ord = "always", op = "always", rel = "wide", inner = "thin" },
	bin = { ord = "wide", op = "wide", open = "wide", inner = "wide" },
	rel = { ord = "wide", op = "wide", open = "wide", inner = "wide" },
	open = {},
	close = { op = "always", bin = "wide", rel = "wide", inner = "thin" },
	punct = {
		ord = "thin",
		op = "thin",
		rel = "thin",
		open = "thin",
		close = "thin",
		punct = "thin",
		inner = "thin",
	},
	inner = {
		ord = "thin",
		op = "always",
		bin = "wide",
		rel = "wide",
		open = "thin",
		punct = "thin",
		inner = "thin",
	},
}

-- TeX's styles: a formula of its own, one inside a fraction or a matrix, and a script or limit.
type Style = "display" | "text" | "script"

local SERIF_FAMILY = MathSigns.MERRIWEATHER
local SYMBOL_FAMILY = MathSigns.GURU
local MONO_FAMILY = "rbxasset://fonts/families/RobotoMono.json"

local function setOf(characters: string): { [string]: boolean }
	local set = {}
	for _, code in utf8.codes(characters) do
		set[utf8.char(code)] = true
	end
	return set
end

-- MathSigns has a font for each sign of a formula. In a word, or if the caller gives fonts of their own, signs are text
-- like the letters: these are in fonts.symbol. Merriweather has only μ, π, Δ and Ω of them, and Guru has them all.
local GREEK = "αβγδϵεζηθϑικλμνξπρστυϕφχψω"
local SYMBOLS = setOf(
	GREEK
		.. "ΓΔΘΛΞΠΣΦΨΩ∓≡∼≃≅∝⇒⇐⇔∇∀∃∈∉∋⊂⊃∪∩∧∨∖∗∘•∣∥‖⊥∴∵∠△′ℏ∑∏∫∬∭"
)
-- The other signs the parser gives out. Merriweather has them in every weight.
local SERIF_SIGNS = setOf("−±×÷·≤≥≠≈→←↔↑↓∞∂∅¬ℓ…°")

-- Signs that many fonts lack, put together from ones that they do have. The offsets are shares of the text size.
local COMPOSED: { [string]: { { text: string, x: number, y: number } } } = {
	["⋯"] = { { text = "…", x = 0, y = -0.2 } },
	["⋮"] = {
		{ text = ".", x = 0, y = -0.5 },
		{ text = ".", x = 0, y = -0.25 },
		{ text = ".", x = 0, y = 0 },
	},
	["⋱"] = {
		{ text = ".", x = 0, y = -0.5 },
		{ text = ".", x = 0.27, y = -0.25 },
		{ text = ".", x = 0.54, y = 0 },
	},
	["≪"] = { { text = "<", x = 0, y = 0 }, { text = "<", x = 0.3, y = 0 } },
	["≫"] = { { text = ">", x = 0, y = 0 }, { text = ">", x = 0.3, y = 0 } },
	["⊆"] = { { text = "⊂", x = 0, y = -0.06 } }, -- and a rule below it
	["⊇"] = { { text = "⊃", x = 0, y = -0.06 } }, -- the same
}

-- Brackets made of straight rules: whether the upright is at the right, and where it has an arm.
local SQUARE_BRACKETS: { [string]: { right: boolean, top: boolean, bottom: boolean } } = {
	["["] = { right = false, top = true, bottom = true },
	["]"] = { right = true, top = true, bottom = true },
	["⌊"] = { right = false, top = false, bottom = true },
	["⌋"] = { right = true, top = false, bottom = true },
	["⌈"] = { right = false, top = true, bottom = false },
	["⌉"] = { right = true, top = true, bottom = false },
}
-- Brackets that the fonts have, for content no taller than a line of text.
local FONT_BRACKETS = setOf("()[]{}|‖/")

local MathLayout = {}
local CACHE_LIMIT = 4096

local function resolveFontFace(spec: FontSpec): Font
	if spec.fontFace ~= nil then
		return spec.fontFace
	end
	return Font.new(spec.family, spec.weight or Enum.FontWeight.Regular, spec.style or Enum.FontStyle.Normal)
end

local signFonts: { [MathSigns.Face]: FontSpec } = {}

local function signFont(face: MathSigns.Face): FontSpec
	local font = signFonts[face]
	if font == nil then
		local made: FontSpec = {
			family = face.family,
			weight = (Enum.FontWeight :: any)[face.weight or "Regular"],
			style = (Enum.FontStyle :: any)[face.style or "Normal"],
		}
		signFonts[face] = made
		return made
	end
	return font
end

-- Returns a cached measureText function and a function to clear its cache.
-- Failed measurements yield an estimate, which isn't cached. Neither is a width that `mayChange` says can still change.
function MathLayout.newCachedMeasure(
	measure: RawMeasureFn,
	mayChange: ((text: string, font: Font) -> boolean)?
): (MeasureFn, () -> ())
	local cache: { [string]: TextMetrics } = {}
	local count = 0

	local function clear()
		table.clear(cache)
		count = 0
	end

	local function cachedMeasure(text: string, spec: FontSpec, fontSize: number): TextMetrics
		if text == "" then
			return { width = 0, height = fontSize }
		end

		local font = resolveFontFace(spec)
		local key = string.format(
			"%d:%s|%s|%s|%s|%s",
			#font.Family,
			font.Family,
			font.Weight.Name,
			font.Style.Name,
			tostring(fontSize),
			text
		)
		local cached = cache[key]
		if cached then
			return cached
		end

		local metrics = measure(text, font, fontSize)
		if metrics == nil then
			-- Multiplying by 0.55 can put an integral width just above the next pixel boundary.
			local length = utf8.len(text) or #text
			return { width = math.ceil(length * fontSize * 55 / 100), height = fontSize }
		elseif mayChange ~= nil and mayChange(text, font) then
			return metrics
		end

		if count >= CACHE_LIMIT then
			clear()
		end
		cache[key] = metrics
		count += 1
		return metrics
	end

	return cachedMeasure, clear
end

-- The signs that each font is known to have.
local KNOWN: { [string]: { [string]: boolean } } = {
	[SYMBOL_FAMILY] = table.clone(SYMBOLS),
	[SERIF_FAMILY] = table.clone(SERIF_SIGNS),
	[MathSigns.greek.family] = setOf(GREEK),
}
local function addKnown(marks: { MathSigns.Mark })
	for _, mark in ipairs(marks) do
		local known = KNOWN[mark.face.family] or {}
		known[mark.text] = true
		KNOWN[mark.face.family] = known
	end
end
for _, sign in MathSigns.signs do
	addKnown(sign.marks)
end
for _, operator in MathSigns.operators do
	addKnown(operator.marks)
end

-- Roblox draws a sign that a font lacks in a stand-in font. Until that one has loaded, it gives a wrong width
-- and nothing tells when the right one is there.
local function mayNeedStandIn(text: string, font: Font): boolean
	if not string.find(text, "[\128-\255]") then
		return false
	end
	local known = KNOWN[font.Family] or {}
	for sign in string.gmatch(text, "[\194-\253][\128-\191]*") do
		if not known[sign] then
			return true
		end
	end
	return false
end

local function measureRobloxText(text: string, font: Font, fontSize: number): TextMetrics?
	local ok, bounds = pcall(function()
		local params = Instance.new("GetTextBoundsParams")
		params.Width = 0
		params.RichText = false
		params.Text = text
		params.Font = font
		params.Size = fontSize
		return game:GetService("TextService"):GetTextBoundsAsync(params)
	end)
	if not ok then
		return nil
	end
	return { width = math.ceil(bounds.X), height = math.ceil(bounds.Y) }
end

local defaultRobloxMeasure, clearDefaultCache = MathLayout.newCachedMeasure(measureRobloxText, mayNeedStandIn)

-- Light, because Guru is thinner than Merriweather's regular weight. Guru's digits stand on the line and are all
-- equally wide, so a number that counts up doesn't shake.
local function makeDefaultFonts(): FontTable
	local light = Enum.FontWeight.Light
	return {
		normal = { family = SERIF_FAMILY, weight = light },
		italic = { family = SERIF_FAMILY, weight = light, style = Enum.FontStyle.Italic },
		op = { family = SERIF_FAMILY, weight = light },
		mono = { family = MONO_FAMILY },
		digit = { family = SYMBOL_FAMILY },
		symbol = { family = SYMBOL_FAMILY },
	}
end

local MAX_TEXT_SIZE = 100 -- the largest text that Roblox draws

local function fontSizeInPixels(size: number): number
	return math.clamp(math.round(size), 1, MAX_TEXT_SIZE)
end

-- The default stands in for an option that is left out, or that is NaN or infinite after a division by zero.
local function numberOr(value: number?, default: number): number
	return if value and math.abs(value) < math.huge then value else default
end

local function resolveConfig(options: LayoutOptions?): ResolvedConfig
	local given: LayoutOptions = options or {}
	local userFonts = given.fonts
	local defaults: FontTable? = nil
	local function getDefaults(): FontTable
		if defaults == nil then
			defaults = makeDefaultFonts()
		end
		return defaults :: FontTable
	end

	return {
		fontSize = fontSizeInPixels(numberOr(given.fontSize, DEFAULT_FONT_SIZE)),
		minFontSize = fontSizeInPixels(numberOr(given.minFontSize, DEFAULT_MIN_FONT_SIZE)),
		fracScale = numberOr(given.fracScale, DEFAULT_FRAC_SCALE),
		scriptScale = numberOr(given.scriptScale, DEFAULT_SCRIPT_SCALE),
		ascentRatio = numberOr(given.ascentRatio, DEFAULT_ASCENT_RATIO),
		mathAxisRatio = numberOr(given.mathAxisRatio, DEFAULT_MATH_AXIS_RATIO),
		lineThickness = numberOr(given.lineThickness, DEFAULT_LINE_THICKNESS),
		fonts = {
			normal = if userFonts and userFonts.normal then userFonts.normal else getDefaults().normal,
			italic = if userFonts and userFonts.italic then userFonts.italic else getDefaults().italic,
			op = if userFonts and userFonts.op then userFonts.op else getDefaults().op,
			mono = if userFonts and userFonts.mono then userFonts.mono else getDefaults().mono,
			digit = if userFonts and (userFonts.digit or userFonts.normal)
				then (userFonts.digit or userFonts.normal) :: FontSpec
				else getDefaults().digit,
			symbol = if userFonts and userFonts.symbol then userFonts.symbol else getDefaults().symbol,
		},
		greek = if userFonts and userFonts.symbol then userFonts.symbol else signFont(MathSigns.greek),
		ownNormal = userFonts ~= nil and userFonts.normal ~= nil,
		ownSymbol = userFonts ~= nil and userFonts.symbol ~= nil,
		measureText = given.measureText or defaultRobloxMeasure,
		measureFallback = given.measureFallback,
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

local function childFontSize(parent: number, scale: number, minimum: number): number
	return math.min(parent, math.max(minimum, math.round(parent * scale)))
end

-- A share of the text size in whole pixels.
local function em(fontSize: number, share: number, minimum: number?): number
	return math.max(minimum or 0, math.round(fontSize * share))
end

local function groupBox(width: number, ascent: number, descent: number, children: { Box }): Box
	return {
		kind = "Group",
		x = 0,
		y = 0,
		width = width,
		ascent = ascent,
		descent = descent,
		payload = {},
		children = children,
	}
end

local function ruleBox(x: number, y: number, width: number, height: number): Box
	return {
		kind = "Rule",
		x = x,
		y = y,
		width = width,
		ascent = height,
		descent = 0,
		payload = { thickness = math.min(width, height) },
		children = nil,
	}
end

-- `text` is the character that the lines stand for.
local function pathBox(lines: { MathShapes.Line }, width: number, height: number, text: string): Box
	return {
		kind = "Path",
		x = 0,
		y = 0,
		width = width,
		ascent = height,
		descent = 0,
		payload = { lines = lines, text = text },
		children = nil,
	}
end

local layoutNode: (node: AstNode, fontSize: number, config: ResolvedConfig, style: Style) -> Box

-- Moves boxes that stand beside each other onto one baseline and returns how far they reach above and below it.
local function alignBaselines(boxes: { Box }): (number, number)
	local ascent, descent = 0, 0
	for _, box in ipairs(boxes) do
		ascent = math.max(ascent, box.ascent)
		descent = math.max(descent, box.descent)
	end
	for _, box in ipairs(boxes) do
		box.y = ascent - box.ascent
	end
	return ascent, descent
end

type Run = { text: string, font: FontSpec }

-- Numbers and symbols have fonts of their own, so a word like "CO2" is drawn in pieces.
local function splitByFont(text: string, letters: FontSpec, fonts: FontTable): { Run }
	if string.find(text, "^[%d%.,]+$") then
		return { { text = text, font = fonts.digit } }
	elseif not string.find(text, "[%d\128-\255]") then
		return { { text = text, font = letters } }
	end

	local runs: { Run } = {}
	local position = 1
	while position <= #text do
		-- A dot or comma belongs to a number only between two digits.
		local number = string.match(text, "^%d[%d%.,]*%d", position) or string.match(text, "^%d", position)
		local piece = number
			or string.match(text, "^" .. utf8.charpattern, position)
			or string.sub(text, position, position)
		local font = if number then fonts.digit elseif SYMBOLS[piece] then fonts.symbol else letters
		local last = runs[#runs]
		if last ~= nil and last.font == font then
			last.text ..= piece
		else
			table.insert(runs, { text = piece, font = font })
		end
		position += #piece
	end
	return runs
end

-- Signs and primes can be larger than the text beside them, and so larger than Roblox draws text. The renderer enlarges
-- those.
local function textBox(run: Run, style: GlyphStyle, fontSize: number, config: ResolvedConfig): Box
	local measured = math.min(fontSize, MAX_TEXT_SIZE)
	local metrics = config.measureText(run.text, run.font, measured)
	local width, height = metrics.width, metrics.height
	if fontSize > measured then
		width = math.ceil(width * fontSize / measured)
		height = math.ceil(height * fontSize / measured)
	end
	local ascent = math.round(height * config.ascentRatio)
	return {
		kind = "Text",
		x = 0,
		y = 0,
		width = width,
		ascent = ascent,
		descent = math.max(0, height - ascent),
		payload = { text = run.text, style = style, font = run.font, fontSize = fontSize },
		children = nil,
	}
end

-- The labels of a sign whose middle is at `x`, `y`. `scale` is the text size that its numbers are shares of.
local function layoutMarks(
	marks: { MathSigns.Mark },
	style: GlyphStyle,
	scale: number,
	x: number,
	y: number,
	config: ResolvedConfig
): { Box }
	local labels: { Box } = {}
	for i, mark in ipairs(marks) do
		local size = math.max(1, math.round(mark.size * scale))
		local label = textBox({ text = mark.text, font = signFont(mark.face) }, style, size, config)
		label.x = math.round(x + mark.x * scale - mark.inkX * size)
		label.y = math.round(y - mark.y * scale - mark.inkY * size)
		labels[i] = label
	end
	return labels
end

-- As tall as a line of text. The labels are larger and stick out.
local function layoutSign(text: string, sign: MathSigns.Sign, fontSize: number, config: ResolvedConfig): Box
	local width = em(fontSize, sign.width, 1)
	local ascent = math.round(fontSize * config.ascentRatio)
	local y = if sign.kind == "level" then ascent - fontSize * config.mathAxisRatio else ascent
	local labels = layoutMarks(sign.marks, "normal", fontSize, width / 2, y, config)
	-- Thicker bars need thicker signs beside them. Playfair's are equally thin in every weight, so an outline does it.
	local missing = fontSize * (config.lineThickness - DEFAULT_LINE_THICKNESS)
	if sign.kind ~= "letter" and missing > 0 then
		for _, label in ipairs(labels) do
			label.payload.stroke = missing / 2 -- on both sides of a line
		end
	end
	local box = groupBox(width, ascent, math.max(0, fontSize - ascent), labels)
	box.payload.text = text
	return box
end

-- Whether a sign is drawn in a font that the caller gave.
local function hasOwnFont(sign: string, config: ResolvedConfig): boolean
	local parts = COMPOSED[sign]
	local text = if parts then parts[1].text else sign
	return if SYMBOLS[text] then config.ownSymbol else config.ownNormal
end

local function layoutComposed(sign: string, fontSize: number, config: ResolvedConfig): Box
	local boxes: { Box } = {}
	local width = 0
	for i, part in ipairs(COMPOSED[sign]) do
		local font = if SYMBOLS[part.text] then config.fonts.symbol else config.fonts.normal
		local box = textBox({ text = part.text, font = font }, "normal", fontSize, config)
		box.x, box.y = em(fontSize, part.x), math.round(fontSize * part.y)
		width = math.max(width, box.x + box.width)
		boxes[i] = box
	end
	local ascent, descent = boxes[1].ascent, boxes[1].descent
	if sign == "⊆" or sign == "⊇" then
		local inset = em(fontSize, 0.08)
		-- At least a pixel, because a game's own measureText can say that text has no width.
		local ruleWidth = math.max(1, width - 2 * inset)
		table.insert(boxes, ruleBox(inset, em(fontSize, 0.8), ruleWidth, em(fontSize, 0.06, 1)))
	end
	local box = groupBox(width, ascent, descent, boxes)
	box.payload.text = sign
	return box
end

-- A prime is a superscript, but as large as the text beside it. It's the ' of the letters, which leans like them. The
-- group is as tall as its ink, so that it neither makes the line taller nor pushes a subscript down.
local function layoutPrime(fontSize: number, config: ResolvedConfig): Box
	local size = math.round(fontSize * 1.4)
	local label = textBox({ text = "'", font = config.fonts.italic }, "italic", size, config)
	local ascent = em(fontSize, 0.4)
	label.x = -em(fontSize, 0.1)
	label.y = ascent + em(fontSize, 0.53) - label.ascent
	local box = groupBox(math.max(0, label.width - em(fontSize, 0.03)), ascent, 0, { label })
	box.payload.text = "′"
	return box
end

local function layoutGlyph(node: MathParser.GlyphNode, fontSize: number, config: ResolvedConfig): Box
	local sign = MathSigns.signs[node.text]
	if node.text == "′" then
		return layoutPrime(fontSize, config)
	elseif sign ~= nil and not hasOwnFont(node.text, config) then
		return layoutSign(node.text, sign, fontSize, config)
	elseif COMPOSED[node.text] then
		return layoutComposed(node.text, fontSize, config)
	elseif node.style == "italic" and SYMBOLS[node.text] then
		-- Greek letters slant in a formula, but not in a word.
		return textBox({ text = node.text, font = config.greek }, "italic", fontSize, config)
	end
	local runs = splitByFont(node.text, pickFont(config, node.style), config.fonts)
	if #runs == 1 then
		return textBox(runs[1], node.style, fontSize, config)
	end

	local boxes: { Box } = {}
	local width = 0
	for i, run in ipairs(runs) do
		local box = textBox(run, node.style, fontSize, config)
		box.x = width
		width += box.width
		boxes[i] = box
	end
	local ascent, descent = alignBaselines(boxes)
	return groupBox(width, ascent, descent, boxes)
end

-- A bracket of any height without space around it, or nil for a character that has no shape here.
local function drawBracket(symbol: string, height: number, fontSize: number): Box?
	local thickness = em(fontSize, 0.06, 1) -- thicker than a fraction's rule, as in LaTeX
	local square = SQUARE_BRACKETS[symbol]
	local rules: { Box } = {}
	local width = thickness
	if symbol == "|" or symbol == "‖" then
		table.insert(rules, ruleBox(0, 0, thickness, height))
		if symbol == "‖" then
			local second = thickness + em(fontSize, 0.12, 2)
			table.insert(rules, ruleBox(second, 0, thickness, height))
			width += second
		end
	elseif square ~= nil then
		-- The arms start beside the upright, so nothing overlaps if a game makes the formula see-through.
		local arm = em(fontSize, 0.18, 2)
		local armX = if square.right then 0 else thickness
		table.insert(rules, ruleBox(if square.right then arm else 0, 0, thickness, height))
		if square.top then
			table.insert(rules, ruleBox(armX, 0, arm, thickness))
		end
		if square.bottom then
			table.insert(rules, ruleBox(armX, height - thickness, arm, thickness))
		end
		width += arm
	else
		local weight = math.max(1, fontSize * 0.07)
		local points, pathWidth = MathShapes.bracket(symbol, fontSize, height, weight)
		if points == nil then
			return nil
		end
		return pathBox({ { points = points, thickness = weight } }, pathWidth, height, symbol)
	end
	local box = groupBox(width, height, 0, rules)
	box.payload.text = symbol -- the character that the rules stand for
	return box
end

-- A bracket with the room it needs, centred on the middle of a plus sign. `side` says what it stands beside.
local function layoutBracket(
	symbol: string,
	height: number,
	side: MathParser.BracketSide | "middle",
	fontSize: number,
	config: ResolvedConfig
): Box
	if symbol == "" then
		return groupBox(0, 0, 0, {})
	end
	local inText = height <= fontSize and FONT_BRACKETS[symbol]
	height = math.max(height, em(fontSize, 0.95)) -- as tall as one in the text
	local bracket = if inText then nil else drawBracket(symbol, height, fontSize)
	if bracket == nil then
		return layoutGlyph({ kind = "Glyph", text = symbol, style = "normal" }, fontSize, config)
	end

	local isBar = symbol == "|" or symbol == "‖"
	local outside, inside = em(fontSize, 0.08, 1), em(fontSize, if isBar then 0.18 else 0.11, 2)
	bracket.x = if side == "close" or side == "middle" then inside else outside
	local right = if side == "open" or side == "middle" then inside else outside
	local ascent = math.round(height / 2) + em(fontSize, config.mathAxisRatio)
	return groupBox(bracket.x + bracket.width + right, ascent, height - ascent, { bracket })
end

-- Puts bodies between brackets, all as tall as the tallest body needs. There is one more bracket than bodies.
local function layoutFence(
	symbols: { string },
	bodies: { Box },
	fontSize: number,
	config: ResolvedConfig
): Box
	local axis = em(fontSize, config.mathAxisRatio)
	local reach = 0
	for _, body in ipairs(bodies) do
		reach = math.max(reach, body.ascent - axis, body.descent + axis)
	end
	-- A little short of the body, as in TeX.
	local height = math.round(2 * reach - fontSize * 0.2)

	local boxes: { Box } = {}
	for i, symbol in ipairs(symbols) do
		if symbol ~= "" then
			local side: MathParser.BracketSide | "middle" = if i == 1
				then "open"
				elseif i == #symbols then "close"
				else "middle"
			table.insert(boxes, layoutBracket(symbol, height, side, fontSize, config))
		end
		if bodies[i] ~= nil then
			table.insert(boxes, bodies[i])
		end
	end
	local width = 0
	for _, box in ipairs(boxes) do
		box.x = width
		width += box.width
	end
	local ascent, descent = alignBaselines(boxes)
	return groupBox(width, ascent, descent, boxes)
end

local function layoutDelim(
	node: MathParser.DelimNode,
	fontSize: number,
	config: ResolvedConfig,
	style: Style
): Box
	local symbols = { node.left }
	local bodies = { layoutNode(node.body, fontSize, config, style) }
	for _, part in ipairs(node.rest or {}) do
		table.insert(symbols, part.symbol)
		table.insert(bodies, layoutNode(part.body, fontSize, config, style))
	end
	table.insert(symbols, node.right)
	return layoutFence(symbols, bodies, fontSize, config)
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

local function atomClass(node: AstNode): AtomClass?
	if node.kind == "Script" then
		return atomClass(node.base)
	elseif node.kind == "Delim" then
		return "inner"
	elseif node.kind == "Matrix" then
		return if node.delim ~= nil then "inner" else "ord"
	elseif node.kind == "Bracket" then
		return node.side
	elseif node.kind == "BigOp" then
		return "op"
	elseif node.kind == "Style" then
		return nil
	elseif node.kind ~= "Glyph" then
		return "ord"
	elseif node.style == "op" then
		return "op"
	elseif not string.find(node.text, "[^ ]") then
		return nil
	end
	return GLYPH_CLASSES[node.text] or "ord"
end

-- A following atom can turn a binary operator into an ordinary symbol, changing the gap before it.
local function classifyRow(children: { AstNode }): { [number]: AtomClass? }
	local classes: { [number]: AtomClass? } = {}
	local previousIndex = 0
	for i, child in ipairs(children) do
		local current: AtomClass? = atomClass(child)
		if current == nil then
			continue
		end
		local previous = classes[previousIndex]
		if current == "bin" and previous ~= "ord" and previous ~= "close" and previous ~= "inner" then
			current = "ord"
		end
		if previous == "bin" and (current == "rel" or current == "close" or current == "punct") then
			classes[previousIndex] = "ord"
		end
		classes[i] = current
		previousIndex = i
	end
	if classes[previousIndex] == "bin" then
		classes[previousIndex] = "ord"
	end
	return classes
end

local function atomGap(left: AtomClass, right: AtomClass, fontSize: number, style: Style): number
	local gap = GAPS[left][right]
	if gap == nil or (style == "script" and gap ~= "always") then
		return 0
	end
	return math.max(2, math.round(fontSize * (if gap == "wide" then 0.2 else 0.14)))
end

local function layoutRow(
	node: MathParser.RowNode,
	fontSize: number,
	config: ResolvedConfig,
	style: Style
): Box
	local children = node.children
	local childBoxes: { Box } = {}
	local cursorX = 0
	local classes = classifyRow(children)
	local previous: AtomClass? = nil

	for i, childAst in ipairs(children) do
		if childAst.kind == "Style" then
			style = childAst.style
			continue
		end
		local current: AtomClass? = classes[i]
		if current ~= nil then
			if previous ~= nil then
				cursorX += atomGap(previous, current, fontSize, style)
			end
			previous = current
		end
		local box = layoutNode(childAst, fontSize, config, style)
		box.x = cursorX
		cursorX += box.width
		table.insert(childBoxes, box)
	end

	if #childBoxes == 0 then
		local lineAscent = math.round(fontSize * config.ascentRatio)
		return groupBox(0, lineAscent, fontSize - lineAscent, {})
	end
	local ascent, descent = alignBaselines(childBoxes)
	return groupBox(cursorX, ascent, descent, childBoxes)
end

local function layoutFrac(
	node: MathParser.FracNode,
	fontSize: number,
	config: ResolvedConfig,
	style: Style
): Box
	local childSize = childFontSize(fontSize, config.fracScale, config.minFontSize)
	local childStyle: Style = if style == "display" then "text" else style
	local numBox = layoutNode(node.num, childSize, config, childStyle)
	local denBox = layoutNode(node.den, childSize, config, childStyle)

	local numHeight = numBox.ascent + numBox.descent
	local denHeight = denBox.ascent + denBox.descent

	-- Without a bar, the two parts need no room for one.
	local hasBar = node.bar ~= false
	local ruleThickness = em(fontSize, config.lineThickness, 1)
	local ruleGap = if hasBar then math.max(2, math.round(fontSize * 0.14)) else 0
	local horizPad = if hasBar then math.max(2, math.round(fontSize * 0.12)) else 0
	local sideGap = if hasBar then math.max(2, math.round(fontSize * 0.1)) else 0

	local innerWidth = math.max(numBox.width, denBox.width)
	local ruleWidth = innerWidth + horizPad * 2
	local totalWidth = ruleWidth + sideGap * 2

	numBox.x = math.round((totalWidth - numBox.width) * 0.5)
	numBox.y = 0

	local ruleY = numHeight + ruleGap
	local bar = ruleBox(sideGap, ruleY, ruleWidth, ruleThickness)

	local denY = ruleY + ruleThickness + ruleGap
	denBox.x = math.round((totalWidth - denBox.width) * 0.5)
	denBox.y = denY

	local totalHeight = denY + denHeight

	-- Roblox moves text down to the next row of pixels, half a pixel on average. This puts the bar as low as the signs
	-- beside it.
	local ascent = math.round(ruleY + ruleThickness / 2 + fontSize * config.mathAxisRatio - 0.5)
	local descent = math.max(0, totalHeight - ascent)

	return {
		kind = "Group",
		x = 0,
		y = 0,
		width = totalWidth,
		ascent = ascent,
		descent = descent,
		payload = if hasBar then { ruleY = ruleY } else {},
		children = if hasBar then { numBox, bar, denBox } else { numBox, denBox },
	}
end

-- Puts scripts at the right of a box. The drops say how far the baseline of a script is from the top and bottom of a
-- tall one, towards its middle.
local function attachScripts(
	baseBox: Box,
	supBox: Box?,
	subBox: Box?,
	place: { supX: number, subX: number, supDrop: number, subDrop: number },
	fontSize: number
): Box
	local supTopRel: number? = nil
	local supBottomRel: number? = nil
	if supBox ~= nil then
		local supShift = math.max(math.round(fontSize * 0.42), baseBox.ascent - place.supDrop)
		local supBaselineRel = -supShift
		supTopRel = supBaselineRel - supBox.ascent
		supBottomRel = supBaselineRel + supBox.descent
	end

	local subTopRel: number? = nil
	local subBottomRel: number? = nil
	if subBox ~= nil then
		local subShift = math.max(math.round(fontSize * 0.24), baseBox.descent - place.subDrop)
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
		supBox.x = place.supX
		supBox.y = groupAscent + supTopRel
		totalWidth = math.max(totalWidth, supBox.x + supBox.width)
		table.insert(children, supBox)
	end

	if subBox ~= nil and subTopRel ~= nil then
		subBox.x = place.subX
		subBox.y = groupAscent + subTopRel
		totalWidth = math.max(totalWidth, subBox.x + subBox.width)
		table.insert(children, subBox)
	end

	return groupBox(totalWidth, groupAscent, groupDescent, children)
end

-- Puts scripts above and below an operator, centred on it. `lean` is how far its top is to the right of its bottom.
local function stackLimits(base: Box, upper: Box?, lower: Box?, gap: number, lean: number): Box
	local children = { base }
	local ascent, descent = base.ascent, base.descent
	if upper ~= nil then
		upper.x = math.round((base.width - upper.width + lean) / 2)
		ascent += gap + upper.ascent + upper.descent
		table.insert(children, upper)
	end
	base.y = ascent - base.ascent
	if lower ~= nil then
		lower.x = math.round((base.width - lower.width - lean) / 2)
		lower.y = ascent + descent + gap
		descent += gap + lower.ascent + lower.descent
		table.insert(children, lower)
	end

	-- Scripts that are wider than the operator move all of it to the right.
	local left, right = 0, 0
	for _, child in ipairs(children) do
		left = math.min(left, child.x)
		right = math.max(right, child.x + child.width)
	end
	for _, child in ipairs(children) do
		child.x -= left
	end
	return groupBox(right - left, ascent, descent, children)
end

local function isStacked(limits: MathParser.Limits?, style: Style): boolean
	return limits == "always" or (limits == "auto" and style == "display")
end

-- Lays out a pair of scripts, either of which can be missing.
local function layoutScripts(
	sup: AstNode?,
	sub: AstNode?,
	fontSize: number,
	config: ResolvedConfig
): (Box?, Box?, number)
	local size = childFontSize(fontSize, config.scriptScale, config.minFontSize)
	local supBox = if sup ~= nil then layoutNode(sup, size, config, "script") else nil
	local subBox = if sub ~= nil then layoutNode(sub, size, config, "script") else nil
	return supBox, subBox, size
end

-- Italic letters that lean over their right edge, so a superscript needs more room.
local LEANING = { f = true, F = true, T = true, U = true, V = true, W = true, X = true, Y = true }

local function layoutScript(
	node: MathParser.ScriptNode,
	fontSize: number,
	config: ResolvedConfig,
	style: Style
): Box
	local base = node.base
	local baseBox = layoutNode(base, fontSize, config, style)
	local supBox, subBox, scriptSize = layoutScripts(node.sup, node.sub, fontSize, config)
	if base.kind == "Glyph" and isStacked(base.limits, style) then
		return stackLimits(baseBox, supBox, subBox, 0, 0)
	end

	local x = baseBox.width + em(fontSize, 0.04, 1)
	local leans = base.kind == "Glyph" and base.style == "italic" and LEANING[base.text]
	return attachScripts(baseBox, supBox, subBox, {
		supX = x + (if leans then em(fontSize, 0.06, 1) else 0),
		subX = x,
		supDrop = math.round(scriptSize * 0.55),
		subDrop = math.round(scriptSize * 0.15),
	}, fontSize)
end

local function layoutBigOp(
	node: MathParser.BigOpNode,
	fontSize: number,
	config: ResolvedConfig,
	style: Style
): Box
	local upper, lower, scriptSize = layoutScripts(node.upper, node.lower, fontSize, config)
	local operator = MathSigns.operators[node.symbol]
	if operator == nil then
		-- Only in a tree made by hand.
		local label = layoutGlyph({ kind = "Glyph", text = node.symbol, style = "op" }, fontSize, config)
		return stackLimits(label, upper, lower, 0, 0)
	end

	-- The group is as large as the ink, plus the room that LaTeX leaves at both sides. The labels stick out.
	local scale = fontSize * (if style == "display" then 1 else operator.small)
	local room = em(fontSize, 0.048)
	local width, height = em(scale, operator.width, 1) + 2 * room, em(scale, operator.height, 1)
	local labels = layoutMarks(operator.marks, "op", scale, width / 2, height / 2, config)
	local ascent = math.round(height / 2) + em(fontSize, config.mathAxisRatio)
	local base = groupBox(width, ascent, height - ascent, labels)
	base.payload.text = node.symbol
	if upper == nil and lower == nil then
		return base
	end

	local lean = math.round(operator.lean * scale)
	if isStacked(node.limits or operator.limits, style) then
		if upper ~= nil then
			-- A prime ends at its baseline and would touch the sign.
			upper.descent = math.max(upper.descent, em(scriptSize, 0.2))
		end
		return stackLimits(base, upper, lower, em(fontSize, 0.03, 1), lean)
	end
	local x = width - room + em(fontSize, 0.06, 1)
	return attachScripts(base, upper, lower, {
		supX = x,
		subX = x - lean,
		supDrop = math.round(scriptSize * 0.42),
		subDrop = -math.round(scriptSize * 0.05),
	}, fontSize)
end

local function layoutSqrt(
	node: MathParser.SqrtNode,
	fontSize: number,
	config: ResolvedConfig,
	style: Style
): Box
	local body = layoutNode(node.body, fontSize, config, style)
	local thickness = em(fontSize, config.lineThickness, 1)
	local gap = em(fontSize, if style == "display" then 0.06 else 0.03, 1)
	local pad = em(fontSize, 0.06, 1)
	local height = thickness + gap + body.ascent + body.descent
	local lines, signWidth = MathShapes.root(fontSize, height, thickness)

	-- An index sits on the hook and ends just before the long stroke. What sticks out moves the root right or down.
	local index: Box? = nil
	local left, top = 0, 0
	if node.index ~= nil then
		local indexSize = childFontSize(fontSize, 0.55, config.minFontSize)
		local box = layoutNode(node.index, indexSize, config, "script")
		local hook, foot, tip = lines[1].points[2], lines[1].points[3], lines[1].points[4]
		local bottom = math.round(hook.y - fontSize * 0.02)
		local stroke = foot.x + (tip.x - foot.x) * (foot.y - bottom) / (foot.y - tip.y)
		local reach = math.floor(stroke - fontSize * 0.02)
		left = math.max(0, box.width - reach)
		top = math.max(0, box.ascent + box.descent - bottom)
		box.x = left + reach - box.width
		box.y = top + bottom - box.ascent - box.descent
		index = box
	end

	local sign = pathBox(lines, signWidth, height, "√")
	sign.x, sign.y = left, top
	-- The bar starts inside the end of the sign, so there's no gap between them.
	local overlap = math.floor(thickness / 2)
	local bar = ruleBox(left + signWidth - overlap, top, overlap + pad + body.width + pad, thickness)
	body.x, body.y = left + signWidth + pad, top + thickness + gap

	local children = { sign, bar, body }
	if index ~= nil then
		table.insert(children, 1, index)
	end
	return groupBox(bar.x + bar.width, body.y + body.ascent, body.descent, children)
end

local function layoutMatrix(
	node: MathParser.MatrixNode,
	fontSize: number,
	config: ResolvedConfig,
	style: Style
): Box
	local cellStyle: Style = if style == "display" then "text" else style
	local rowGap, columnGap = em(fontSize, 0.25, 2), em(fontSize, 1, 4)
	local lineAscent = math.round(fontSize * config.ascentRatio)

	local grid: { { Box } } = {}
	local widths: { number } = {}
	for r, row in ipairs(node.rows) do
		grid[r] = {}
		for c, cell in ipairs(row) do
			grid[r][c] = layoutNode(cell, fontSize, config, cellStyle)
			widths[c] = math.max(widths[c] or 0, grid[r][c].width)
		end
	end

	local boxes: { Box } = {}
	local width, height = 0, 0
	for r, row in ipairs(grid) do
		if r > 1 then
			height += rowGap
		end
		local ascent, descent = alignBaselines(row)
		-- A row of small letters is as tall as any other.
		local top = height + math.max(0, lineAscent - ascent)
		local x = 0
		for c, box in ipairs(row) do
			box.x = x + (if node.align == "left" then 0 else math.round((widths[c] - box.width) / 2))
			box.y += top
			x += widths[c] + columnGap
			table.insert(boxes, box)
		end
		width = math.max(width, x - columnGap)
		height = top + ascent + math.max(descent, fontSize - lineAscent)
	end

	local ascent = math.round(height / 2) + em(fontSize, config.mathAxisRatio)
	local body = groupBox(width, ascent, height - ascent, boxes)
	local left, right = string.match(node.delim or "", "^(" .. utf8.charpattern .. ")(.*)$")
	return layoutFence({ left or "", right or "" }, { body }, fontSize, config)
end

layoutNode = function(node: AstNode, fontSize: number, config: ResolvedConfig, style: Style): Box
	if node.kind == "Glyph" then
		return layoutGlyph(node, fontSize, config)
	elseif node.kind == "Row" then
		return layoutRow(node, fontSize, config, style)
	elseif node.kind == "Frac" then
		return layoutFrac(node, fontSize, config, style)
	elseif node.kind == "Script" then
		return layoutScript(node, fontSize, config, style)
	elseif node.kind == "Sqrt" then
		return layoutSqrt(node, fontSize, config, style)
	elseif node.kind == "Delim" then
		return layoutDelim(node, fontSize, config, style)
	elseif node.kind == "Bracket" then
		return layoutBracket(
			node.symbol,
			math.round(node.size * fontSize * 0.95),
			node.side,
			fontSize,
			config
		)
	elseif node.kind == "BigOp" then
		return layoutBigOp(node, fontSize, config, style)
	elseif node.kind == "Style" then
		return layoutRow({ kind = "Row", children = {} }, fontSize, config, style)
	elseif node.kind == "Matrix" then
		return layoutMatrix(node, fontSize, config, style)
	end
	return layoutFallback(node.rawTex, node.reason, fontSize, config)
end

function MathLayout.layout(ast: AstNode, options: LayoutOptions?): Box
	local config = resolveConfig(options)
	return layoutNode(ast, config.fontSize, config, "display")
end

-- The Font a FontSpec stands for. Renderers use it so they draw with the font that was measured.
MathLayout.resolveFontFace = resolveFontFace

-- For the spec that looks for symbols that are missing from the lists above.
MathLayout.mayNeedStandIn = mayNeedStandIn

MathLayout.clearCache = clearDefaultCache

return MathLayout
